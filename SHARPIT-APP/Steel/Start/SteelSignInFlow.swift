import AuthenticationServices
import ClerkKit
import Foundation
import Observation

/// Signing in and signing up, apart from what draws them: Apple, Google, or an e-mail and what proves it.
@MainActor
@Observable
final class SteelSignInFlow {
    enum Step: Equatable {
        case start
        case code(email: String)
        case password(email: String)
    }

    private(set) var step: Step = .start
    private(set) var isBusy = false
    private(set) var error: String?
    /// Something said that went well: a code sent again.
    private(set) var note: String?
    /// Codes refused so far: each shakes the slots.
    private(set) var refusals = 0
    /// The code was right: the slots take their colour before the page goes.
    private(set) var isProven = false
    /// The session is open, the page may go.
    private(set) var isDone = false

    var email = ""
    var code = "" { didSet { if !code.isEmpty { error = nil } } }
    var password = "" { didSet { if !password.isEmpty { error = nil } } }

    private let clerk: Clerk
    private var signIn: SignIn?
    private var signUp: SignUp?

    init(clerk: Clerk = .shared, step: Step = .start) {
        self.clerk = clerk
        self.step = step
    }

    var canUsePassword: Bool {
        signIn?.status.awaitsClientTrustCode != true && signIn?.supportedFirstFactors?.contains { $0.strategy == .password } == true
    }

    // MARK: - Ways in

    func apple() async {
        await attempt(failure: String(localized: "La connexion Apple n'a pas abouti. Réessaie, ou passe par l'e-mail.")) {
            try await self.clerk.auth.signInWithApple()
            self.isDone = true
        }
    }

    func google() async {
        await attempt(failure: String(localized: "La connexion Google n'a pas abouti. Réessaie, ou passe par l'e-mail.")) {
            try await self.clerk.auth.signInWithOAuth(provider: .google)
            self.isDone = true
        }
    }

    func sendEmail() async {
        let address = email.trimmingCharacters(in: .whitespacesAndNewlines)
        guard address.contains("@"), address.contains(".") else {
            error = String(localized: "Adresse e-mail invalide.")
            return
        }
        await attempt(failure: String(localized: "Impossible de créer le compte avec cette adresse. Vérifie-la et réessaie.")) {
            do {
                try await self.begin(try await self.clerk.auth.signIn(address), address)
            } catch {
                // No account under this address yet: it is made.
                self.signUp = try await self.clerk.auth.signUp(emailAddress: address).sendEmailCode()
                self.signIn = nil
                self.ask(.code(email: address))
            }
        }
    }

    private func begin(_ attempt: SignIn, _ address: String) async throws {
        signUp = nil
        if attempt.status == .complete { return try await open(attempt.createdSessionId) }
        // A password first when there is one: App Review signs in with it.
        if attempt.status == .needsFirstFactor, attempt.supportedFirstFactors?.contains(where: { $0.strategy == .password }) == true {
            signIn = attempt
            ask(.password(email: address))
        } else {
            signIn = try await attempt.sendEmailCode()
            ask(.code(email: address))
        }
    }

    // MARK: - Proof

    func checkCode() async {
        guard SharpitOTPReadout.isComplete(code), !isBusy else { return }
        (isBusy, error, note) = (true, nil, nil)
        defer { isBusy = false }
        do {
            let answer: (isComplete: Bool, isMissing: Bool, session: String?)
            if let signIn {
                let result = signIn.status.awaitsClientTrustCode
                    ? try await signIn.verifyMfaCode(code, type: .emailCode)
                    : try await signIn.verifyCode(code)
                self.signIn = result
                answer = (result.status == .complete, result.status.rawValue == "missing_requirements", result.createdSessionId)
            } else if let signUp {
                let result = try await signUp.verifyEmailCode(code)
                self.signUp = result
                answer = (result.status == .complete, result.status.rawValue == "missing_requirements", result.createdSessionId)
            } else {
                return
            }
            guard answer.isComplete else {
                error = answer.isMissing
                    ? String(localized: "Inscription incomplète : des informations complémentaires sont requises.")
                    : String(localized: "Vérification incomplète. Demande un nouveau code et réessaie.")
                return
            }
            isProven = true
            try await open(answer.session, after: SharpitWinTiming.seal)
        } catch {
            isProven = false
            code = ""
            refusals += 1
            self.error = error.localizedDescription.lowercased().contains("already been verified")
                ? String(localized: "Ce code a déjà été validé. Demande un nouveau code pour continuer.")
                : Self.words(error, fallback: String(localized: "Code incorrect. Vérifie-le, ou demande un nouveau code."))
        }
    }

    func checkPassword() async {
        guard let signIn, !password.isEmpty, !isBusy, case .password(let address) = step else { return }
        (isBusy, error, note) = (true, nil, nil)
        defer { isBusy = false }
        do {
            let result = try await signIn.authenticateWithPassword(password)
            self.signIn = result
            if result.status.awaitsClientTrustCode {
                self.signIn = try await result.sendMfaEmailCode()
                ask(.code(email: address))
                return
            }
            guard result.status == .complete, let session = result.createdSessionId else {
                error = String(localized: "Connexion incomplète. Réessaie, ou passe par Apple ou Google.")
                return
            }
            try await open(session)
        } catch is URLError {
            error = String(localized: "Connexion impossible. Vérifie ton réseau et réessaie.")
        } catch {
            password = ""
            self.error = String(localized: "Mot de passe incorrect, ou compte introuvable. Réessaie.")
        }
    }

    func sendAgain() async {
        await attempt(failure: String(localized: "Impossible de renvoyer le code. Réessaie dans un instant.")) {
            if let signIn = self.signIn {
                self.signIn = signIn.status.awaitsClientTrustCode ? try await signIn.sendMfaEmailCode() : try await signIn.sendEmailCode()
            } else if let signUp = self.signUp {
                self.signUp = try await signUp.sendEmailCode()
            }
            self.note = String(localized: "Un nouveau code a été envoyé !")
        }
    }

    /// From the password to a code sent by e-mail.
    func useCode() async {
        guard case .password(let address) = step else { return }
        await attempt(failure: String(localized: "Impossible d'envoyer le code. Vérifie l'adresse et réessaie.")) {
            let attempt = if let signIn = self.signIn { signIn } else { try await self.clerk.auth.signIn(address) }
            self.signIn = try await attempt.sendEmailCode()
            self.ask(.code(email: address))
        }
    }

    func usePassword() {
        if case .code(let address) = step { ask(.password(email: address)) }
    }

    func changeEmail() { ask(.start) }

    // MARK: - Pieces

    private func ask(_ next: Step) {
        (code, password, error, note) = ("", "", nil, nil)
        step = next
    }

    private func open(_ session: String?, after delay: Duration = .zero) async throws {
        if let session { try await clerk.auth.setActive(sessionId: session) }
        if delay > .zero { try? await Task.sleep(for: delay) }
        isDone = true
    }

    private func attempt(failure: String, _ work: @escaping () async throws -> Void) async {
        guard !isBusy else { return }
        (isBusy, error, note) = (true, nil, nil)
        defer { isBusy = false }
        do { try await work() } catch { self.error = Self.words(error, fallback: failure) }
    }

    /// Nothing when the athlete closed the sheet, the network when it is the network, else the step's own
    /// sentence, never the library's.
    static func words(_ error: any Error, fallback: String) -> String? {
        if error is CancellationError { return nil }
        if (error as? ASAuthorizationError)?.code == .canceled { return nil }
        if (error as NSError).domain == NSURLErrorDomain { return String(localized: "Pas de connexion. Vérifie ton réseau et réessaie.") }
        return fallback
    }
}

extension SignIn.Status {
    /// Clerk accepted the password on a device it has never seen and wants an e-mailed code as a
    /// second factor. Left unhandled, this is the sign-in error App Review met on a fresh iPad.
    /// A reviewer cannot read that code: Device Trust must be off in Clerk before every review
    /// submission and back on once approved (docs/app-store-submission.md).
    var awaitsClientTrustCode: Bool { self == .needsClientTrust }
}
