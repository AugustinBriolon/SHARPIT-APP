import SwiftUI

/// The meal photos left to the athlete — three a rolling week below Pro, twenty a rolling day
/// with it (`docs/adr/0080`). Read when the add sheet opens and again from every describe
/// answer, so the count is known before a photo is sent. Only the server counts: nothing is
/// taken off here, and a read that fails costs nothing.
@MainActor
@Observable
final class MealPhotoAllowance {
    private(set) var quota: V1MealPhotoQuota?

    @ObservationIgnored private let client: any FoodLogServing
    @ObservationIgnored private let tokenProvider: () async throws -> String

    init(client: any FoodLogServing, tokenProvider: @escaping () async throws -> String, quota: V1MealPhotoQuota? = nil) {
        self.client = client
        self.tokenProvider = tokenProvider
        self.quota = quota
    }

    /// A read that fails leaves the count unknown: the camera opens and the server decides.
    func load() async {
        guard let read = try? await client.photoQuota(token: try await tokenProvider()) else { return }
        quota = read
    }

    /// The tier changed (Pro bought from the cap's teaser): the count kept belongs to the other
    /// tier, so it is unknown again until read — the camera opens and the server decides.
    func reload() async {
        quota = nil
        await load()
    }

    /// The allowance as a describe answer, or its 429, states it.
    func update(_ quota: V1MealPhotoQuota?) {
        if let quota { self.quota = quota }
    }

    /// Nothing left, and the next photo has not opened yet.
    func isSpent(now: Date = .now) -> Bool {
        guard let quota, quota.remaining <= 0 else { return false }
        return quota.nextAt.map { $0 > now } ?? true
    }
}

/// How the allowance is worded.
nonisolated enum MealPhotoAllowanceReadout {
    /// The quiet count: always below Pro, with Pro only once three or fewer remain today. With
    /// none left it names when the next one opens.
    static func remainingLine(
        _ quota: V1MealPhotoQuota, now: Date = .now, calendar: Calendar = APIDate.localCalendar, locale: Locale = AppLanguage.locale
    ) -> String? {
        let remaining = quota.remaining
        if remaining <= 0 {
            return quota.nextAt.map { String(localized: "Prochaine photo \(nextDay($0, now: now, calendar: calendar, locale: locale))") }
        }
        if quota.isFree {
            // A count, not « dernière photo »: under a read just made that said the week was spent.
            return remaining == 1
                ? String(localized: "1 photo restante cette semaine")
                : String(localized: "\(remaining) photos restantes cette semaine")
        }
        guard remaining <= 3 else { return nil }
        return remaining == 1
            ? String(localized: "1 photo restante aujourd'hui")
            : String(localized: "\(remaining) photos restantes aujourd'hui")
    }

    /// The day the next photo opens, in the athlete's calendar: « aujourd'hui à 18:30 »,
    /// « demain », else the weekday — the window is a week at most, so a weekday names one day.
    static func nextDay(
        _ nextAt: Date, now: Date = .now, calendar: Calendar = APIDate.localCalendar, locale: Locale = AppLanguage.locale
    ) -> String {
        let days = calendar.dateComponents([.day], from: calendar.startOfDay(for: now), to: calendar.startOfDay(for: nextAt)).day ?? 0
        if days <= 0 {
            var time = Date.FormatStyle(date: .omitted, time: .shortened, locale: locale)
            time.timeZone = calendar.timeZone
            return String(localized: "aujourd'hui à \(nextAt.formatted(time))")
        }
        if days == 1 { return String(localized: "demain") }
        var weekday = Date.FormatStyle.dateTime.weekday(.wide).locale(locale)
        weekday.timeZone = calendar.timeZone
        return nextAt.formatted(weekday)
    }

    /// What the teaser says to a Free athlete whose week is spent.
    static func capMessage(
        _ quota: V1MealPhotoQuota, now: Date = .now, calendar: Calendar = APIDate.localCalendar, locale: Locale = AppLanguage.locale
    ) -> String {
        let pro = String(localized: "Avec Pro, le coach lit chaque repas photographié face à ta journée.")
        guard let nextAt = quota.nextAt else {
            return String(localized: "Tu as utilisé tes \(quota.limit) photos de la semaine.") + " " + pro
        }
        let day = nextDay(nextAt, now: now, calendar: calendar, locale: locale)
        return String(localized: "Tu as utilisé tes \(quota.limit) photos de la semaine, la prochaine s'ouvre \(day).") + " " + pro
    }
}

/// A Free athlete's week of photos is spent: the day the next one opens and the way to Pro,
/// never a camera that would send nothing.
struct MealPhotoCapTeaser: View {
    let quota: V1MealPhotoQuota

    var body: some View {
        List {
            Section {
                SharpitProTeaser(
                    title: String(localized: "Photographier mon repas"),
                    message: MealPhotoAllowanceReadout.capMessage(quota)
                )
                .listRowInsets(EdgeInsets(top: SharpitSpacing.sm, leading: 0, bottom: SharpitSpacing.sm, trailing: 0))
                .listRowBackground(Color.clear)
            }
            .sharpitListRows()
        }
        .sharpitGroupedList()
    }
}

/// The coach's reading of a photographed meal against the day (Pro): the server's computed
/// sentences in the bordered card a coach reading takes, led by the coach's quote tile.
struct MealPhotoCoachReading: View {
    let sentences: [String]

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("La lecture du coach")
                .font(SharpitTypography.system(size: 13, weight: .regular, relativeTo: .caption))
                .foregroundStyle(SharpitColor.slate)
            HStack(alignment: .top, spacing: 12) {
                CoachMemoryTile(look: ("quote.opening", SharpitColor.pillarCoach))
                Text(sentences.joined(separator: " "))
                    .font(SharpitTypography.system(size: 15, weight: .regular, relativeTo: .body))
                    .lineSpacing(4)
                    .foregroundStyle(SharpitColor.foreground)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .overlay(RoundedRectangle(cornerRadius: 20, style: .continuous).strokeBorder(SharpitColor.divider, lineWidth: 1))
        .accessibilityElement(children: .combine)
    }
}

/// What Pro adds to a photo's read, as one quiet line at the foot of a Free athlete's review:
/// it opens the paywall and blocks nothing.
struct MealPhotoProLine: View {
    @Environment(ProStore.self) private var pro: ProStore?
    @State private var isShowingPaywall = false

    var body: some View {
        Button { isShowingPaywall = true } label: {
            HStack(alignment: .firstTextBaseline, spacing: SharpitSpacing.sm) {
                Text("Avec Pro : la lecture du coach, la confiance par aliment, préciser à la voix")
                    .font(SharpitTypography.meta)
                    .foregroundStyle(SharpitColor.slate)
                    .multilineTextAlignment(.leading)
                    .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 0)
                CliniqueStatusPill("Pro", status: .pro)
            }
            .frame(maxWidth: .infinity, minHeight: SharpitSpacing.minimumTouchTarget, alignment: .leading)
            .contentShape(.rect)
        }
        .buttonStyle(.sharpitPressable)
        .disabled(pro == nil)
        .accessibilityHint("Ouvre SharpIt Pro")
        .sheet(isPresented: $isShowingPaywall) {
            if let pro { SharpitProPaywallSheet(store: pro) }
        }
    }
}

/// Where a described food's figures come from, in plain words (`docs/adr/0080`): shown to
/// everyone, on every food.
nonisolated enum DescribedFoodSource: String, Sendable {
    case ciqual, product, own, eaten, menu, estimate

    /// The words the `match` captions already use: a product is named by its catalogue (ODbL
    /// asks for Open Food Facts' name wherever its products are listed), never as « scanned ».
    var label: String {
        switch self {
        case .ciqual: String(localized: "Table Ciqual")
        case .product: String(localized: "Open Food Facts")
        case .own: String(localized: "Ton aliment")
        case .eaten: String(localized: "Déjà mangé")
        case .menu: String(localized: "Donnée de l’enseigne")
        case .estimate: String(localized: "Estimation")
        }
    }
}

/// When the coach's reading of a photographed meal still holds: the server computed it against
/// today's log, targets and sessions at the moment of the read, so it holds only for a meal
/// logged today, eaten within 90 minutes of now (ADR-216).
enum MealPhotoReadingRule {
    static let toleranceMinutes = 90

    static func applies(
        trainingDayId: String,
        eatenMinute: Int?,
        now: Date = .now,
        calendar: Calendar = .current
    ) -> Bool {
        guard trainingDayId == TrainingDayId.today(in: calendar, now: now) else { return false }
        guard let eatenMinute else { return true }
        let parts = calendar.dateComponents([.hour, .minute], from: now)
        let nowMinute = (parts.hour ?? 0) * 60 + (parts.minute ?? 0)
        return abs(eatenMinute - nowMinute) <= toleranceMinutes
    }
}

