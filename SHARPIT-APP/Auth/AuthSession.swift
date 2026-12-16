import ClerkKit
import Foundation
import SwiftData

/// Single place for 401 recovery: one Clerk token refresh, then purge + sign-out at most once.
@MainActor
@Observable
final class AuthSession {
    static let shared = AuthSession()

    /// Shown on the login screen after a hard session expiry — one line, no error codes.
    private(set) var expiredNotice = false

    private var modelContext: ModelContext?
    private var defaults: UserDefaults = .standard
    private var disk: ActivityDiskCache = .shared
    private var signOutTask: Task<Void, Never>?

    /// Injectable for tests.
    var refreshToken: () async throws -> String? = {
        try await Clerk.shared.auth.getToken(.init(skipCache: true))
    }
    var performSignOut: () async throws -> Void = {
        try await Clerk.shared.auth.signOut()
    }
    /// True while Clerk still holds the session — or has not loaded it yet, which says nothing.
    var clerkHoldsSession: () -> Bool = {
        !Clerk.shared.isLoaded || Clerk.shared.session != nil
    }

    func bind(
        context: ModelContext,
        defaults: UserDefaults = .standard,
        disk: ActivityDiskCache = .shared
    ) {
        modelContext = context
        self.defaults = defaults
        self.disk = disk
    }

    /// The athlete's token for a request. Without a network Clerk cannot renew it, every minute:
    /// said as the network's failure, not the server's, and a write being kept (`SharpitOutbox`)
    /// goes on far enough to be written down.
    static func liveToken() async throws -> String {
        do {
            guard let token = try await Clerk.shared.auth.getToken() else { throw SharpitAPIError.unauthorized }
            return token
        } catch let error as SharpitAPIError {
            throw error
        } catch {
            if error is CancellationError || (error as? URLError)?.code == .cancelled { throw CancellationError() }
            if SharpitOutboxCapture.current != nil { return SharpitOutboxCapture.offlineToken }
            throw SharpitAPIError.transport
        }
    }

    /// Soft recovery: ask Clerk for a fresh JWT. Does not purge.
    func refreshTokenOnce() async -> String? {
        guard let token = try? await refreshToken(), !token.isEmpty else { return nil }
        return token
    }

    /// A 401 the refresh did not mend. Clerk, not a 401, decides that a session is over: it
    /// re-syncs its client when its own API says the auth is invalid, and `clerk.user` goes nil.
    /// While it still holds the session, the 401 is the network, a cold start or the server
    /// refusing a valid token — signing out would erase the athlete's local data and fix none.
    func expireIfSessionGone(reason: String) async {
        guard clerkHoldsSession() else {
            await expireSession()
            return
        }
        CrashReporting.note("401 kept, Clerk still holds the session: \(reason)", category: "auth")
    }

    /// Hard expiry: purge local data, then sign out. Concurrent callers share one task;
    /// a second hard 401 after we're already expired is a no-op (client + store both call).
    func expireSession() async {
        if let signOutTask {
            await signOutTask.value
            return
        }
        guard !expiredNotice else { return }
        let task = Task { @MainActor in
            self.expiredNotice = true
            if let context = self.modelContext {
                LocalAccountData.erase(context: context, defaults: self.defaults, disk: self.disk)
            } else {
                LocalAccountData.eraseWithoutSwiftData(defaults: self.defaults, disk: self.disk)
            }
            try? await self.performSignOut()
        }
        signOutTask = task
        await task.value
        signOutTask = nil
    }

    func clearExpiredNotice() {
        expiredNotice = false
    }

    /// For tests: reset injectable state.
    func resetForTests() {
        signOutTask = nil
        expiredNotice = false
        modelContext = nil
        defaults = .standard
        disk = .shared
        refreshToken = {
            try await Clerk.shared.auth.getToken(.init(skipCache: true))
        }
        performSignOut = {
            try await Clerk.shared.auth.signOut()
        }
        clerkHoldsSession = {
            !Clerk.shared.isLoaded || Clerk.shared.session != nil
        }
    }
}
