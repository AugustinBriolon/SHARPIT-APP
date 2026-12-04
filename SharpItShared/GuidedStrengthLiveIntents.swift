import AppIntents
import Foundation

/// What the guided-session Live Activity's buttons ask of the running session.
nonisolated enum GuidedStrengthLiveAction: Equatable, Sendable {
    case completeSet
    case skipSet
    case adjustRest(seconds: Int)
    case skipRest
    case resumeRest
}

/// Hands a button's action to the session on screen. Compiled into the app and the widget
/// extension; the intents run in the app (`LiveActivityIntent`), where the workout registers.
nonisolated enum GuidedStrengthLiveActions {
    @MainActor private static var handler: ((GuidedStrengthLiveAction) -> Void)?
    /// shortcut: an action sent before the workout registers (the app woken cold by the button)
    /// waits for it; only the last one is kept, as the athlete sees one state at a time.
    @MainActor private(set) static var pending: GuidedStrengthLiveAction?

    @MainActor static func send(_ action: GuidedStrengthLiveAction) {
        if let handler { handler(action) } else { pending = action }
    }

    @MainActor static func register(_ handler: @escaping (GuidedStrengthLiveAction) -> Void) {
        self.handler = handler
        if let pending {
            self.pending = nil
            handler(pending)
        }
    }

    @MainActor static func unregister() {
        handler = nil
    }
}

struct GuidedSetDoneIntent: LiveActivityIntent {
    static let title: LocalizedStringResource = "Série faite"
    static let isDiscoverable = false

    @MainActor
    func perform() async throws -> some IntentResult {
        GuidedStrengthLiveActions.send(.completeSet)
        return .result()
    }
}

struct GuidedSkipSetIntent: LiveActivityIntent {
    static let title: LocalizedStringResource = "Passer la série"
    static let isDiscoverable = false

    @MainActor
    func perform() async throws -> some IntentResult {
        GuidedStrengthLiveActions.send(.skipSet)
        return .result()
    }
}

struct GuidedRestAdjustIntent: LiveActivityIntent {
    static let title: LocalizedStringResource = "Ajuster le repos"
    static let isDiscoverable = false

    @Parameter(title: "Secondes")
    var seconds: Int

    init() {}

    init(seconds: Int) {
        self.seconds = seconds
    }

    @MainActor
    func perform() async throws -> some IntentResult {
        GuidedStrengthLiveActions.send(.adjustRest(seconds: seconds))
        return .result()
    }
}

struct GuidedSkipRestIntent: LiveActivityIntent {
    static let title: LocalizedStringResource = "Passer le repos"
    static let isDiscoverable = false

    @MainActor
    func perform() async throws -> some IntentResult {
        GuidedStrengthLiveActions.send(.skipRest)
        return .result()
    }
}

struct GuidedResumeRestIntent: LiveActivityIntent {
    static let title: LocalizedStringResource = "Reprendre le repos"
    static let isDiscoverable = false

    @MainActor
    func perform() async throws -> some IntentResult {
        GuidedStrengthLiveActions.send(.resumeRest)
        return .result()
    }
}
