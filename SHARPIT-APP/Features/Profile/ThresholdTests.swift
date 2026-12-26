import Foundation
import Observation
import SwiftData
import SwiftUI

// MARK: - Wire

/// `/api/v1/threshold-tests` (SHARPIT ADR-157): the sports owed a guided test, the tests in the
/// plan, and the results of the tests done, waiting to be applied. The server holds the protocols
/// and reads the results; the app offers them.
nonisolated struct V1ThresholdTestStatus: Codable, Equatable, Sendable {
    struct Due: Codable, Equatable, Sendable, Identifiable {
        let sport: String
        let testId: String
        let title: String
        let summary: String
        var id: String { testId }
    }

    struct Scheduled: Codable, Equatable, Sendable, Identifiable {
        let sessionId: String
        let testId: String
        let date: String
        var id: String { sessionId }
    }

    struct Values: Codable, Equatable, Sendable {
        var ftpW: Double?
        var runThresholdPaceSecPerKm: Double?
        var lthr: Double?
        var swimCssSecPer100m: Double?
    }

    struct Result: Codable, Equatable, Sendable, Identifiable {
        let sessionId: String
        let testId: String
        let date: String
        let measured: Values?
        let current: Values
        let needsSwimTimes: Bool
        var id: String { sessionId }
    }

    /// The one test worth doing now, on its day, in the place of a session (SHARPIT ADR-237).
    struct Proposal: Codable, Equatable, Sendable {
        struct Replaced: Codable, Equatable, Sendable {
            let sessionId: String
            let title: String?
        }

        let sport: String
        let testId: String
        /// `missing`, `estimated` or `stale`.
        let reason: String
        let date: String
        let replaces: Replaced
    }

    let due: [Due]
    let scheduled: [Scheduled]
    let results: [Result]
    /// Nil too from a server or a kept answer that does not know it.
    var proposal: Proposal?
}

nonisolated protocol ThresholdTestServing: Sendable {
    func status(token: String) async throws -> V1ThresholdTestStatus
    func schedule(testId: String, date: String, replacing sessionId: String?, token: String) async throws
    func apply(sessionId: String, seconds400: Int?, seconds200: Int?, token: String) async throws
}

actor ThresholdTestClient: ThresholdTestServing {
    private let session: URLSession
    private let baseURL: URL

    init(session: URLSession = .shared, baseURL: URL = APIConfiguration.baseURL) {
        self.session = session
        self.baseURL = baseURL
    }

    private func send(_ path: String, method: String = "GET", body: [String: Any]? = nil, token: String) async throws -> Data {
        var request = URLRequest(url: baseURL.appending(path: path))
        request.httpMethod = method
        request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        if let body {
            request.setValue("application/json", forHTTPHeaderField: "Content-Type")
            request.httpBody = try JSONSerialization.data(withJSONObject: body)
        }
        let (data, response) = try await session.sharpitData(for: request)
        let status = (response as? HTTPURLResponse)?.statusCode ?? 0
        if status == 401 { throw SharpitAPIError.unauthorized }
        if status == 422 { throw ThresholdTestFailure.unreadable }
        guard (200...299).contains(status) else { throw SharpitAPIError.server }
        return data
    }

    func status(token: String) async throws -> V1ThresholdTestStatus {
        try JSONDecoder().decode(V1ThresholdTestStatus.self, from: try await send("/api/v1/threshold-tests", token: token))
    }

    func schedule(testId: String, date: String, replacing sessionId: String?, token: String) async throws {
        var body: [String: Any] = ["testId": testId, "date": date]
        if let sessionId { body["replacesSessionId"] = sessionId }
        try await SharpitRetry.run { _ = try await send("/api/v1/threshold-tests", method: "POST", body: body, token: token) }
    }

    func apply(sessionId: String, seconds400: Int?, seconds200: Int?, token: String) async throws {
        var body: [String: Any] = [:]
        if let seconds400, let seconds200 {
            body = ["seconds400": seconds400, "seconds200": seconds200]
        }
        let path = "/api/v1/threshold-tests/\(sessionId)/apply"
        try await SharpitRetry.run { _ = try await send(path, method: "POST", body: body, token: token) }
    }
}

nonisolated enum ThresholdTestFailure: Error, Equatable {
    /// The recording cannot tell (no power meter, too short), or the swim times make no sense.
    case unreadable
}

// MARK: - Store

@Observable
@MainActor
final class ThresholdTestStore {
    private(set) var status: V1ThresholdTestStatus?
    private(set) var error: String?
    private(set) var busy: Set<String> = []

    private let client: any ThresholdTestServing
    private let tokenProvider: () async throws -> String
    private let modelContext: ModelContext?

    /// Opens on the answer kept on the iPhone, so the section paints with the page.
    init(
        client: any ThresholdTestServing = ThresholdTestClient(),
        tokenProvider: @escaping () async throws -> String,
        modelContext: ModelContext? = nil
    ) {
        self.client = client
        self.tokenProvider = tokenProvider
        self.modelContext = modelContext
        status = ResponseCache.read(V1ThresholdTestStatus.self, key: ResponseCacheKey.thresholdTests, context: modelContext)
    }

    var hasContent: Bool {
        guard let status else { return false }
        return !status.due.isEmpty || !status.scheduled.isEmpty || !status.results.isEmpty
    }

    func load() async {
        guard let fresh = try? await client.status(token: try await tokenProvider()) else { return }
        status = fresh
        ResponseCache.write(fresh, key: ResponseCacheKey.thresholdTests, context: modelContext)
    }

    /// True once the test is in the plan.
    func schedule(_ due: V1ThresholdTestStatus.Due, on day: String) async -> Bool {
        await schedule(due.testId, on: day, replacing: nil)
    }

    /// The session planned becomes the test. Read again either way: the plan may have moved since.
    func accept(_ proposal: V1ThresholdTestStatus.Proposal) async -> Bool {
        let isIn = await schedule(proposal.testId, on: proposal.date, replacing: proposal.replaces.sessionId)
        if !isIn { await load() }
        return isIn
    }

    private func schedule(_ testId: String, on day: String, replacing sessionId: String?) async -> Bool {
        busy.insert(testId)
        defer { busy.remove(testId) }
        do {
            try await client.schedule(testId: testId, date: day, replacing: sessionId, token: try await tokenProvider())
            error = nil
            await load()
            return true
        } catch {
            self.error = String(localized: "Le test n'a pas pu être ajouté à ton plan. Réessaie.")
            return false
        }
    }

    /// True once the result is written to the profile.
    func apply(_ result: V1ThresholdTestStatus.Result, seconds400: Int? = nil, seconds200: Int? = nil) async -> Bool {
        busy.insert(result.sessionId)
        defer { busy.remove(result.sessionId) }
        do {
            try await client.apply(
                sessionId: result.sessionId,
                seconds400: seconds400,
                seconds200: seconds200,
                token: try await tokenProvider()
            )
            error = nil
            await load()
            return true
        } catch ThresholdTestFailure.unreadable {
            error = result.needsSwimTimes
                ? String(localized: "Ces temps ne donnent pas de CSS : le 400 m doit être plus long que le 200 m.")
                : String(localized: "Ce test n'a pas pu être lu. Il faut l'enregistrement de la montre, avec la puissance pour le vélo.")
            return false
        } catch {
            self.error = String(localized: "Le résultat n'a pas pu être appliqué. Réessaie.")
            return false
        }
    }
}

// MARK: - Readout

enum ThresholdTestReadout {
    /// « 247 W », « 4:10 /km · 172 bpm », « 1:36 /100 m ».
    static func values(_ values: V1ThresholdTestStatus.Values) -> String? {
        var parts: [String] = []
        if let ftp = values.ftpW { parts.append("\(Int(ftp.rounded())) W") }
        if let pace = values.runThresholdPaceSecPerKm { parts.append("\(clock(pace)) /km") }
        if let lthr = values.lthr { parts.append("\(Int(lthr.rounded())) bpm") }
        if let css = values.swimCssSecPer100m { parts.append("\(clock(css)) /100 m") }
        return parts.isEmpty ? nil : parts.joined(separator: " · ")
    }

    static func clock(_ seconds: Double) -> String {
        let total = Int(seconds.rounded())
        return String(format: "%d:%02d", total / 60, total % 60)
    }

    /// « m:ss » typed by the athlete, in seconds; nil when it is not a time.
    static func seconds(from text: String) -> Int? {
        let parts = text.trimmingCharacters(in: .whitespaces).split(separator: ":")
        guard parts.count == 2, let minutes = Int(parts[0]), let seconds = Int(parts[1]), (0..<60).contains(seconds) else {
            return nil
        }
        return minutes * 60 + seconds
    }

    /// The next seven days, as the plan names them, from today.
    static func days(from now: Date = .now, calendar: Calendar = .current) -> [(id: String, label: String)] {
        (0..<7).compactMap { offset in
            guard let day = calendar.date(byAdding: .day, value: offset, to: now) else { return nil }
            let id = TrainingDayId.today(in: calendar, now: day)
            let label = offset == 0
                ? String(localized: "Aujourd'hui")
                : offset == 1 ? String(localized: "Demain")
                : day.sharpitFormatted(.dateTime.weekday(.wide).day().month(.wide)).capitalizedFirst
            return (id, label)
        }
    }

    static func dayLabel(_ trainingDayId: String) -> String {
        guard let date = TrainingDayId.date(trainingDayId) else { return trainingDayId }
        return date.sharpitFormatted(.dateTime.weekday(.wide).day().month(.wide))
    }
}

// MARK: - Section

/// « Tests guidés », in Seuils et repères: a test to plan for a threshold that is only estimated,
/// the tests planned, and the result of a test done — applied in one tap (a swim test with its
/// two times). Hidden when there is nothing to say.
struct ThresholdTestsSection: View {
    @Environment(ShellRouter.self) private var router: ShellRouter?
    @Bindable var store: ThresholdTestStore
    /// The profile's thresholds changed: the cards above read them again.
    var onApplied: () -> Void = {}

    @State private var planning: V1ThresholdTestStatus.Due?
    @State private var swimTimes: [String: (four: String, two: String)] = [:]

    var body: some View {
        if let status = store.status, store.hasContent {
            VStack(alignment: .leading, spacing: 2) {
                Text("Tests guidés")
                    .font(SharpitTypography.sectionTitle)
                    .tracking(SharpitTypography.sectionTitleTracking)
                    .foregroundStyle(SharpitColor.foreground)
                    .accessibilityAddTraits(.isHeader)
                VStack(alignment: .leading, spacing: 0) {
                    ForEach(status.results) { result in
                        resultRow(result)
                        CliniqueDivider()
                    }
                    ForEach(status.scheduled) { scheduled in
                        line(
                            title: Self.title(of: scheduled.testId),
                            detail: String(localized: "Prévu \(ThresholdTestReadout.dayLabel(scheduled.date))")
                        )
                        CliniqueDivider()
                    }
                    ForEach(status.due) { due in
                        Button { planning = due } label: {
                            line(title: due.title, detail: Self.reason(for: due.sport), chevron: true)
                        }
                        .buttonStyle(.sharpitPressable)
                        CliniqueDivider()
                    }
                }
                if let error = store.error {
                    Label(error, systemImage: "exclamationmark.triangle")
                        .font(SharpitTypography.meta)
                        .foregroundStyle(SharpitColor.signalRisk)
                        .padding(.top, SharpitSpacing.xs)
                }
            }
            .sheet(item: $planning) { due in
                ThresholdTestPlanSheet(due: due) { day in
                    if await store.schedule(due, on: day) {
                        router?.noteCalendarChanged()
                        planning = nil
                    }
                }
            }
        }
    }

    private static func title(of testId: String) -> String {
        switch testId {
        case "bike-ftp-20": String(localized: "Test FTP · 20 min")
        case "run-threshold-30": String(localized: "Test seuil · 30 min")
        default: String(localized: "Test CSS · 400 + 200 m")
        }
    }

    private static func reason(for sport: String) -> String {
        switch sport {
        case "BIKE": String(localized: "Ta FTP est estimée : mesure-la")
        case "RUN": String(localized: "Ton allure seuil est estimée : mesure-la")
        default: String(localized: "Ta CSS est estimée : mesure-la")
        }
    }

    private func line(title: String, detail: String, chevron: Bool = false) -> some View {
        HStack(spacing: SharpitSpacing.sm) {
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(SharpitTypography.system(size: 16, weight: .semibold, relativeTo: .callout))
                    .foregroundStyle(SharpitColor.foreground)
                Text(detail)
                    .font(SharpitTypography.system(size: 13, weight: .regular, relativeTo: .caption))
                    .foregroundStyle(SharpitColor.slate)
            }
            Spacer(minLength: SharpitSpacing.xs)
            if chevron {
                Image(systemName: "chevron.right")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(SharpitColor.slate)
            }
        }
        .padding(.vertical, 12)
        .frame(minHeight: SharpitSpacing.minimumTouchTarget)
        .contentShape(Rectangle())
    }

    @ViewBuilder
    private func resultRow(_ result: V1ThresholdTestStatus.Result) -> some View {
        VStack(alignment: .leading, spacing: SharpitSpacing.xs) {
            line(
                title: String(localized: "Résultat · \(Self.title(of: result.testId))"),
                detail: resultDetail(result)
            )
            if result.needsSwimTimes {
                HStack(spacing: SharpitSpacing.sm) {
                    timeField(String(localized: "400 m"), text: swimBinding(result.sessionId, \.four))
                    timeField(String(localized: "200 m"), text: swimBinding(result.sessionId, \.two))
                }
            }
            if result.measured != nil || result.needsSwimTimes {
                Button {
                    Task { await apply(result) }
                } label: {
                    Group {
                        if store.busy.contains(result.sessionId) { ProgressView() } else { Text("Appliquer à mes zones") }
                    }
                    .frame(maxWidth: .infinity)
                }
                .buttonStyle(CliniqueButtonStyle(kind: .primary))
                .disabled(store.busy.contains(result.sessionId) || !canApply(result))
                .padding(.bottom, SharpitSpacing.sm)
            }
        }
    }

    private func resultDetail(_ result: V1ThresholdTestStatus.Result) -> String {
        let current = ThresholdTestReadout.values(result.current)
        if result.needsSwimTimes {
            return current.map { String(localized: "Note tes deux temps · actuelle \($0)") }
                ?? String(localized: "Note tes deux temps")
        }
        guard let measured = result.measured.flatMap(ThresholdTestReadout.values) else {
            return String(localized: "Pas lisible : il faut la puissance (vélo) ou l'enregistrement complet (course)")
        }
        return current.map { String(localized: "\(measured) · actuelle \($0)") } ?? measured
    }

    private func swimBinding(_ id: String, _ key: WritableKeyPath<(four: String, two: String), String>) -> Binding<String> {
        Binding(
            get: { swimTimes[id, default: ("", "")][keyPath: key] },
            set: { swimTimes[id, default: ("", "")][keyPath: key] = $0 }
        )
    }

    private func timeField(_ label: String, text: Binding<String>) -> some View {
        SharpitFormField(label, placeholder: "m:ss", text: text)
            .sharpitKeyboard(.numbersAndPunctuation)
    }

    private func canApply(_ result: V1ThresholdTestStatus.Result) -> Bool {
        guard result.needsSwimTimes else { return true }
        let times = swimTimes[result.sessionId, default: ("", "")]
        return ThresholdTestReadout.seconds(from: times.four) != nil && ThresholdTestReadout.seconds(from: times.two) != nil
    }

    private func apply(_ result: V1ThresholdTestStatus.Result) async {
        let times = swimTimes[result.sessionId, default: ("", "")]
        let applied = await store.apply(
            result,
            seconds400: ThresholdTestReadout.seconds(from: times.four),
            seconds200: ThresholdTestReadout.seconds(from: times.two)
        )
        if applied { onApplied() }
    }
}

/// What the test is, then the day to put it on — one tap a day, the next seven.
private struct ThresholdTestPlanSheet: View {
    @Environment(\.dismiss) private var dismiss
    let due: V1ThresholdTestStatus.Due
    let onPlan: (String) async -> Void
    @State private var planningDay: String?

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: SharpitSpacing.md) {
                Text(due.title)
                    .font(SharpitTypography.system(size: 26, weight: .semibold, relativeTo: .title))
                    .foregroundStyle(SharpitColor.foreground)
                    .accessibilityAddTraits(.isHeader)
                Text(due.summary)
                    .font(SharpitTypography.system(size: 15, weight: .regular, relativeTo: .subheadline))
                    .foregroundStyle(SharpitColor.slate)
                    .fixedSize(horizontal: false, vertical: true)
                Text("Quel jour ?")
                    .font(SharpitTypography.sectionTitle)
                    .tracking(SharpitTypography.sectionTitleTracking)
                    .foregroundStyle(SharpitColor.foreground)
                    .padding(.top, SharpitSpacing.xs)
                VStack(spacing: 0) {
                    ForEach(ThresholdTestReadout.days(), id: \.id) { day in
                        if day.id != ThresholdTestReadout.days().first?.id { CliniqueDivider() }
                        Button {
                            planningDay = day.id
                            Task {
                                await onPlan(day.id)
                                planningDay = nil
                            }
                        } label: {
                            HStack {
                                Text(day.label)
                                    .font(SharpitTypography.system(size: 16, weight: .regular, relativeTo: .callout))
                                    .foregroundStyle(SharpitColor.foreground)
                                Spacer()
                                if planningDay == day.id { ProgressView() }
                            }
                            .padding(.vertical, 12)
                            .frame(minHeight: SharpitSpacing.minimumTouchTarget)
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.sharpitPressable)
                        .disabled(planningDay != nil)
                    }
                }
            }
            .padding(.horizontal, 24)
            .padding(.top, 34)
            .padding(.bottom, SharpitSpacing.md)
        }
        .background(SharpitColor.card)
        .cliniqueSheetCross { dismiss() }
        .presentationDetents([.large])
        .presentationDragIndicator(.visible)
        .sharpitSheet()
    }
}
