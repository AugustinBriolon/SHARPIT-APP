import SwiftUI

/// The first week, its sessions taking their seats as the coach writes them.
struct SteelFirstWeekPage: View {
    let store: OnboardingStore
    @State private var opened: V1GeneratedSession?

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            switch store.firstWeek {
            case .idle, .generating:
                SteelQuestion(title: String(localized: "J’écris ta semaine."))
                rail(store.firstWeekDrafts).padding(.top, SharpitSpacing.xl)
                rows(store.firstWeekDrafts).padding(.top, SharpitSpacing.lg)
                if store.firstWeekDrafts.isEmpty { SteelReading(since: store.firstWeekStartedAt).padding(.top, SharpitSpacing.xs) }
            case .ready(let summary, let sessions):
                SteelQuestion(title: SteelFirstWords.week(sessions) + "\n" + String(localized: "ça te va ?"))
                rail(sessions).padding(.top, SharpitSpacing.xl)
                rows(sessions).padding(.top, SharpitSpacing.lg)
                if !summary.isEmpty { Text(summary).steelProse().padding(.top, SharpitSpacing.md) }
                aside
            case .unavailable:
                SteelQuestion(title: String(localized: "Pas de semaine sans le coach IA"), note: String(localized: "Active-le dans Paramètres › Confidentialité, puis demande ta semaine depuis le Plan."))
            case .failed(let message):
                SteelQuestion(title: String(localized: "Pas de séance cette semaine"))
                Text(message).font(SteelType.row).lineSpacing(3).fixedSize(horizontal: false, vertical: true).padding(.top, SharpitSpacing.md)
                SteelButtonFlow {
                    SteelSoftButton(String(localized: "Corriger mes réponses"), symbol: "figure.stand") { store.revise(.injuries) }
                    SteelSoftButton(String(localized: "Réessayer"), symbol: "arrow.clockwise") { store.startFirstWeek() }
                }
                .padding(.top, SharpitSpacing.lg)
            }
        }
        .animation(.spring(duration: 0.5, bounce: 0.2), value: store.firstWeekDrafts.count)
        .steelSheet(item: $opened) { session in
            SteelWrittenPage(session: session)
        }
    }

    /// The seven days that begin tomorrow.
    private var first: String { TrainingDayId.today(now: Calendar.current.date(byAdding: .day, value: 1, to: store.firstWeekStartedAt ?? .now) ?? .now) }

    private func rail(_ sessions: [V1GeneratedSession]) -> some View {
        // A week written another day keeps its own first day.
        let start = min(first, sessions.map(\.date).min() ?? first)
        let begins = TrainingDayId.date(start) ?? .now
        let names = (0..<7).map { offset in
            (Calendar.current.date(byAdding: .day, value: offset, to: begins) ?? begins)
                .formatted(.dateTime.weekday(.abbreviated).locale(AppLanguage.locale)).replacingOccurrences(of: ".", with: "")
        }
        return SteelSevenSeats(labels: names) { place in
            let here = sessions.filter { SteelFirstWords.day(of: $0, from: start) == place }
            ZStack {
                ForEach(Array(here.enumerated()), id: \.element.id) { index, session in
                    SteelKnob(symbol: session.type.steelSymbol, diameter: 42)
                        .offset(x: here.count > 1 ? CGFloat(index) * 16 - 8 : 0)
                        .transition(.scale(scale: 0.3).combined(with: .opacity))
                }
            }
        }
        .accessibilityHidden(true)
    }

    private func rows(_ sessions: [V1GeneratedSession]) -> some View {
        VStack(spacing: 2) {
            ForEach(sessions) { session in
                Button { opened = session } label: {
                    SteelItem(
                        SteelSessionReading.titled(session.title, sport: session.type).name, SteelWords.duration(Int(session.durationMin.rounded())),
                        note: SteelWrittenPage.day(session), mark: .init(mark: .symbol(session.type.steelSymbol), ink: session.type.steelInk, isLit: true, size: 26), isStrong: session.isKey
                    )
                }
                .buttonStyle(.plain)
                .transition(.opacity)
            }
        }
    }

    /// What the safety check refused: never offered, always said.
    @ViewBuilder
    private var aside: some View {
        if !store.firstWeekSetAside.isEmpty {
            SteelHead(title: String(localized: "Écartées")).padding(.top, SharpitSpacing.lg)
            ForEach(Array(store.firstWeekSetAside.enumerated()), id: \.offset) { _, entry in
                SteelItem(entry.session.title, note: entry.reason ?? String(localized: "Écartée par le contrôle de sécurité."))
            }
        }
    }
}

/// What the coach reads before it writes, lit one after the other.
struct SteelReading: View {
    typealias Line = (symbol: String, ink: SteelInk, name: String)
    let since: Date?
    var lines = Self.week
    var pace = 0.62
    @State private var reached = 0
    static let week: [Line] = [
        ("flag.checkered", .indigo, String(localized: "Ton objectif")), ("calendar", .copper, String(localized: "Ta semaine type")),
        ("figure.stand", .rose, String(localized: "Ton corps")), ("checkmark.shield.fill", .moss, String(localized: "Séances écrites et vérifiées")),
    ]

    var body: some View {
        VStack(spacing: 4) {
            ForEach(Array(lines.enumerated()), id: \.offset) { index, line in
                SteelItem(line.name, mark: .init(mark: .symbol(line.symbol), ink: line.ink, isLit: index < reached, size: 28)).opacity(index <= reached ? 1 : 0.55)
            }
        }
        .animation(.smooth, value: reached)
        .task {
            // Left and come back to, it resumes where the wait stands.
            if let since { reached = min(lines.count - 1, max(0, Int(Date.now.timeIntervalSince(since) / pace))) }
            while reached < lines.count - 1 {
                try? await Task.sleep(for: .seconds(pace))
                guard !Task.isCancelled else { return }
                reached += 1
            }
        }
    }
}

/// A session the coach has just written: its line, its steps, and why.
struct SteelWrittenPage: View {
    let session: V1GeneratedSession

    static func day(_ session: V1GeneratedSession) -> String {
        let day = TrainingDayId.date(session.date).map { $0.formatted(.dateTime.weekday(.wide).locale(AppLanguage.locale)).capitalizedStart } ?? session.date
        return [day, SteelSessionReading.clock(session.startTime).map(SteelWords.clock)].compactMap(\.self).joined(separator: ", ")
    }

    var body: some View {
        let steps = session.breakdown?.steps ?? []
        let item = V1PlannedSessionItem(id: session.id, date: TrainingDayId.date(session.date) ?? .now, title: session.title, type: session.type.rawValue, durationMin: Int(session.durationMin), intensity: session.intensity, breakdown: session.breakdown)
        SteelLeaf(small: Self.day(session)) {
            SteelTitle(sport: session.type) { SteelSentence(SteelSessionReading.titled(session.title, sport: session.type).name, size: 26) }.padding(.top, SharpitSpacing.sm)
            SteelSentence(SteelWords.longDuration(Int(session.durationMin.rounded())), size: 34).padding(.top, SharpitSpacing.md)
            if let shape = SteelLegReading.shape(of: SteelLegReading.legs(of: item)) { SteelLine(shape: shape, height: 96).padding(.top, SharpitSpacing.md) }
            if !session.description.isEmpty { Text(session.description).steelProse().padding(.top, SharpitSpacing.lg) }
            VStack(spacing: 2) {
                ForEach(steps, id: \.key) { step in
                    SteelItem((step.repeatCount > 1 ? "\(step.repeatCount) × " : "") + step.label, step.target ?? "", note: step.detail)
                }
            }
            .padding(.top, SharpitSpacing.md)
            if let why = session.rationale, !why.isEmpty {
                SteelHead(title: String(localized: "Pourquoi")).padding(.top, SharpitSpacing.lg)
                Text(why).steelProse().padding(.top, SharpitSpacing.xxs)
            }
        }
    }
}
