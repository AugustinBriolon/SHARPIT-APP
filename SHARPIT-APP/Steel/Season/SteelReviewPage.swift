import StoreKit
import SwiftUI

/// The week that has just been: how it stands, its days on the rail, the hours by sport, and what to keep
/// of it.
struct SteelReviewPage: View {
    @State var store: WeeklyReviewStore
    /// The sessions read lately, to set the week's on its days.
    let activities: [V1ActivityListItem]
    let prepare: () -> Void

    @State private var showsPaywall = false
    /// Read ahead by the shell, then again on opening, behind what is already shown.
    @State private var isReading = true
    @State private var kept: V1WeeklyReview?
    @Environment(ProStore.self) private var pro: ProStore?
    @Environment(\.dismiss) private var dismiss
    @Environment(\.requestReview) private var requestReview

    /// A second read that fails leaves the review where it is.
    private var review: V1WeeklyReview? {
        switch store.phase {
        case .loaded(let review): review
        case .failed: kept
        default: nil
        }
    }

    var body: some View {
        SteelLeaf(small: small, width: .wide) {
            switch store.phase {
            case .loading: SteelSentence(String(localized: "Je lis ton bilan"), size: 26).padding(.top, SharpitSpacing.xs)
            case .loaded(let review): said(review)
            case .empty:
                ask(String(localized: "Pas encore de bilan,"), store.isWriting ? String(localized: "je l’écris…") : String(localized: "écris-le.")) { Task { await store.write() } }
                Text("Ton coach relit ta semaine et prépare la suivante.").font(SteelType.label).foregroundStyle(SharpitColor.slate).padding(.top, SharpitSpacing.sm)
            case .proRequired:
                ask(String(localized: "Ton coach relit ta semaine avec"), "SharpIt Pro.") { showsPaywall = true }
            case .failed where review != nil: if let review { said(review) }
            case .failed where isReading: SteelSentence(String(localized: "Je lis ton bilan"), size: 26).padding(.top, SharpitSpacing.xs)
            case .failed(let message):
                ask(String(localized: "Je n’arrive pas à le lire,"), String(localized: "réessayer ?")) { Task { await store.load() } }
                Text(message).font(SteelType.label).foregroundStyle(SharpitColor.slate).padding(.top, SharpitSpacing.sm)
            }
            if let error = store.writeError { Text(error).font(SteelType.note).foregroundStyle(SharpitColor.slate).padding(.top, SharpitSpacing.md) }
        } action: {
            Button("Préparer la suivante") {
                dismiss()
                prepare()
            }
            .buttonStyle(.steelTempered)
        }
        .task {
            await store.load()
            isReading = false
        }
        .onChange(of: store.phase, initial: true) { _, phase in if case .loaded(let review) = phase { kept = review } }
        // A full week is a win the page already says: the one moment here to ask for a rating.
        .onChange(of: WeeklyReviewReadout.isFull(review?.stats)) { _, isFull in
            if isFull { ReviewPrompt.askAfterWin(requestReview) }
        }
        .sheet(isPresented: $showsPaywall) { if let pro { SteelProPage(store: pro) } }
    }

    private func ask(_ lead: String, _ word: String, action: @escaping () -> Void) -> some View {
        SteelWordFlow {
            SteelSentence(lead)
            GlassWord(word, size: 26, action: action).disabled(store.isWriting)
        }
        .padding(.top, SharpitSpacing.xs)
    }

    private var start: Date? { review.flatMap { TrainingDayId.date($0.weekStart) } }
    private var small: String { start.map { SteelWeekReading.title(from: $0) } ?? String(localized: "Bilan de la semaine") }

    // MARK: - The week

    @ViewBuilder
    private func said(_ review: V1WeeklyReview) -> some View {
        let sections = WeeklyReviewSections(markdown: review.content)
        sentence(review, sections: sections).padding(.top, SharpitSpacing.xs)
        SteelSides(lift: 4) {
        if let start { SteelPastRail(balls: Self.balls(activities, from: start), start: start).padding(.top, SharpitSpacing.lg) }
        if let stats = review.stats {
            sums(stats).padding(.top, SharpitSpacing.lg)
            let facts = Self.facts(stats)
            if !facts.isEmpty { SteelFacts(facts: facts).padding(.top, SharpitSpacing.lg) }
        }
        } trailing: {
        findings(sections).padding(.top, SharpitSpacing.lg)
        if review.computedReason == .pro {
            ask(String(localized: "Ce que ton coach en pense,"), String(localized: "avec Pro.")) { showsPaywall = true }.padding(.top, SharpitSpacing.md)
        }
        if !sections.narrative.isEmpty {
            SteelFoldedItem(name: String(localized: "Le bilan en entier")) {
                VStack(alignment: .leading, spacing: 14) {
                    ForEach(sections.narrative, id: \.title) { part in
                        VStack(alignment: .leading, spacing: 2) {
                            Text(part.title).font(SteelType.font(16, weight: .medium))
                            Text(part.text.replacingOccurrences(of: "**", with: ""))
                        }
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .padding(.top, SharpitSpacing.sm)
        }
        if review.computedReason == nil {
            SteelSoftButton(store.isWriting ? String(localized: "Ton coach relit ta semaine") : String(localized: "Refaire le bilan")) { Task { await store.write() } }
                .disabled(store.isWriting).opacity(store.isWriting ? 0.6 : 1).padding(.top, SharpitSpacing.md)
        }
        }
    }

    /// The word opens the one thing to carry into the next week.
    @ViewBuilder
    private func sentence(_ review: V1WeeklyReview, sections: WeeklyReviewSections) -> some View {
        let count = WeeklyReviewReadout.sessions(review.stats)
        let lead = count.map { $0.planned > 0 ? String(localized: "\($0.done) sur \($0.planned),") : String(localized: "\($0.done) séances,") }
        let word = Self.word(review.stats)
        let advice = sections.actions + sections.nextWeek
        if let lead, let word {
            if advice.isEmpty {
                SteelSentence("\(lead) \(word)")
            } else {
                SteelAdvice(lead: lead, word: word, advice: advice)
            }
        } else {
            SteelSentence(String(localized: "Ta semaine."))
        }
    }

    static func word(_ stats: V1WeeklyStats?) -> String? {
        guard let (done, planned) = WeeklyReviewReadout.sessions(stats) else { return nil }
        if WeeklyReviewReadout.isFull(stats) { return String(localized: "bonne semaine.") }
        guard planned > 0 else { return nil }
        return Double(done) / Double(planned) >= 0.5 ? String(localized: "presque pleine.") : String(localized: "semaine légère.")
    }

    /// The load against the week before, and how the body lived this one.
    static func facts(_ stats: V1WeeklyStats) -> [(value: String, name: String)] {
        var facts: [(value: String, name: String)] = []
        if let load = stats.totalLoad, let before = stats.prevTotalLoad, before > 0 {
            let change = Int(((load - before) / before * 100).rounded())
            facts.append(("\(change > 0 ? "+" : change < 0 ? "−" : "")\(abs(change)) %", String(localized: "de charge, sur la semaine d’avant")))
        }
        if let sleep = stats.sleep?.avgDurationMin, sleep > 0 { facts.append((SteelBodyWords.minutes(sleep), String(localized: "de sommeil par nuit"))) }
        if let form = stats.recovery?.avgReadiness { facts.append((String(localized: "\(Int(form.rounded())) sur 100"), String(localized: "de récupération"))) }
        return facts
    }

    @ViewBuilder
    private func sums(_ stats: V1WeeklyStats) -> some View {
        let shares = (stats.byType ?? []).filter { $0.durationMin > 0 }.sorted { $0.durationMin > $1.durationMin }
        VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .firstTextBaseline, spacing: 10) {
                if let minutes = stats.totalDurationMin, minutes > 0 { SteelSentence(SteelWords.duration(Int(minutes.rounded())), size: 48).lineLimit(1).minimumScaleFactor(0.6) }
                Spacer(minLength: 0)
                if let load = stats.totalLoad { Text("\(Int(load.rounded())) de charge").font(SteelType.label).foregroundStyle(SharpitColor.slate) }
            }
            .dynamicTypeSize(...DynamicTypeSize.accessibility1)
            if !shares.isEmpty {
                SteelTrack(parts: shares.map { .init(amount: $0.durationMin, color: Self.ink($0).color) }, height: 34).padding(.top, SharpitSpacing.xs)
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 74), spacing: 0)], spacing: 12) {
                    ForEach(shares, id: \.type) { share in
                        VStack(spacing: 3) {
                            SteelEngraving(mark: .symbol(Self.sport(share).steelSymbol), ink: Self.ink(share), isLit: true, size: 26)
                            Text(SteelWords.duration(Int(share.durationMin.rounded()))).font(SteelType.font(14, weight: .medium, relativeTo: .subheadline)).tracking(-0.3)
                        }
                        .accessibilityElement(children: .ignore)
                        .accessibilityLabel(Self.sport(share).label)
                        .accessibilityValue(SteelWords.duration(Int(share.durationMin.rounded())))
                    }
                }
                .padding(.top, SharpitSpacing.md)
            }
        }
    }

    @ViewBuilder
    private func findings(_ sections: WeeklyReviewSections) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            ForEach(sections.wins, id: \.self) { finding($0, "checkmark", .moss) }
            ForEach(sections.watch, id: \.self) { finding($0, "eye.fill", .copper) }
            ForEach(sections.mixed, id: \.self) { finding($0, "circle.fill", .azure) }
        }
    }

    private func finding(_ text: String, _ symbol: String, _ ink: SteelInk) -> some View {
        HStack(alignment: .top, spacing: 14) {
            SteelEngraving(mark: .symbol(symbol), ink: ink, isLit: true, size: 24).frame(width: 30)
            Text(text).font(SteelType.row).tracking(-0.4).fixedSize(horizontal: false, vertical: true)
        }
        .padding(.vertical, 6)
        .accessibilityElement(children: .combine)
    }

    private static func sport(_ share: V1WeeklyStats.SportShare) -> V1ActivityType { WeeklyReviewReadout.sport(share.type) ?? .other }
    private static func ink(_ share: V1WeeklyStats.SportShare) -> SteelInk { sport(share).steelInk }

    /// What was done each day of a week, 0 for Monday.
    static func balls(_ activities: [V1ActivityListItem], from start: Date, calendar: Calendar = .current) -> [SteelPastRail.Ball] {
        let end = calendar.date(byAdding: .day, value: 7, to: start) ?? start
        let week = activities.filter { $0.date >= start && $0.date < end }.sorted { $0.date < $1.date }
        return week.map { activity in
            let day = SteelSessionReading.weekday(activity.date, calendar)
            let mates = week.filter { SteelSessionReading.weekday($0.date, calendar) == day }
            let rank = mates.firstIndex { $0.id == activity.id } ?? 0
            return SteelPastRail.Ball(
                id: activity.id, name: activity.face.label, symbol: activity.face.symbol, ink: activity.face.ink,
                day: day, aside: (Double(rank) - Double(mates.count - 1) / 2) * 20
            )
        }
    }
}

private struct SteelAdvice: View {
    let lead: String
    let word: String
    let advice: [String]
    @State private var isOpen = false

    var body: some View {
        SteelWordFlow {
            SteelSentence(lead)
            GlassWord(word, size: 26) { isOpen = true }.steelPopover(isPresented: $isOpen, width: 330) {
                VStack(alignment: .leading, spacing: 10) {
                    Text("Pour la suivante").font(SteelType.note).foregroundStyle(SharpitColor.slate)
                    ForEach(advice, id: \.self) { Text($0).font(SteelType.label).fixedSize(horizontal: false, vertical: true) }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(20)
            }
        }
    }
}

/// A week that is over: its bare rail and the sessions done on their days.
struct SteelPastRail: View {
    struct Ball: Identifiable, Equatable {
        var id: String
        var name: String
        var symbol: String
        var ink: SteelInk
        var day: Int
        var aside: Double
    }

    let balls: [Ball]
    let start: Date

    var body: some View {
        VStack(spacing: 4) {
            GeometryReader { proxy in
                ZStack(alignment: .topLeading) {
                    SteelTrack(total: 1).frame(maxHeight: .infinity)
                    ForEach(balls) { ball in
                        SteelKnob(symbol: ball.symbol, tint: ball.ink.color, diameter: 36)
                            .position(x: SteelTrackGeometry.seat(ofDay: ball.day, contentWidth: proxy.size.width) + ball.aside, y: proxy.size.height / 2)
                    }
                }
            }
            .frame(height: 48)
            HStack(spacing: 0) {
                ForEach(0..<7, id: \.self) { day in
                    let date = Calendar.current.date(byAdding: .day, value: day, to: start) ?? start
                    Text(date.formatted(.dateTime.weekday(.abbreviated).locale(AppLanguage.locale)).replacingOccurrences(of: ".", with: ""))
                        .font(SteelType.font(12, relativeTo: .caption)).foregroundStyle(SharpitColor.slate).lineLimit(1).minimumScaleFactor(0.6).frame(maxWidth: .infinity)
                }
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Tes séances de la semaine")
        .accessibilityValue(balls.map(\.name).joined(separator: ", "))
    }
}
