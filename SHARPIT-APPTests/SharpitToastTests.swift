import Foundation
import Testing
@testable import Sharpit

@MainActor
@Suite struct SharpitToastCenterTests {
    /// A caller only clears the toast it put up — never one a later event already replaced
    /// it with, or the sync toast could eat the error toast that followed it.
    @Test func dismissOnlyClearsTheTokenThatShowedIt() {
        let center = SharpitToastCenter()
        let first = center.show("Synchronisation…", symbol: "arrow.triangle.2.circlepath", autoDismissAfter: nil)
        let second = center.show("Synchronisation impossible", symbol: "exclamationmark.triangle", tone: .error, autoDismissAfter: nil)

        center.dismiss(first)
        #expect(center.current?.id == second)

        center.dismiss(second)
        #expect(center.current == nil)
    }

    @Test func showingATwoReplacesTheFirstImmediately() {
        let center = SharpitToastCenter()
        center.show("Synchronisation…", symbol: "arrow.triangle.2.circlepath", autoDismissAfter: nil)
        center.show("Synchronisation impossible", symbol: "exclamationmark.triangle", tone: .error, autoDismissAfter: nil)

        #expect(center.current?.message == "Synchronisation impossible")
        #expect(center.current?.tone == .error)
    }

    @Test func dismissCurrentClearsWhoeverIsShowingRegardlessOfToken() {
        let center = SharpitToastCenter()
        center.show("Envoi vers Apple Santé…", symbol: "heart.text.square", autoDismissAfter: nil)

        center.dismissCurrent()

        #expect(center.current == nil)
    }

    @Test func aToastLeavesOnItsOwnAfterItsTime() async throws {
        let center = SharpitToastCenter()
        center.show("Ressenti noté", symbol: "checkmark.circle.fill", tone: .success, autoDismissAfter: 0.05)

        try await Task.sleep(for: .milliseconds(300))
        #expect(center.current == nil)
    }

    @Test func aLaterToastIsNotCutShortByTheTimerOfTheOneItReplaced() async throws {
        let center = SharpitToastCenter()
        center.show("Séance liée", symbol: "link", tone: .success, autoDismissAfter: 0.05)
        center.show("Synchronisation…", symbol: "arrow.triangle.2.circlepath", autoDismissAfter: nil)

        try await Task.sleep(for: .milliseconds(300))
        #expect(center.current?.message == "Synchronisation…")
    }
}

@MainActor
@Suite struct SharpitToastStoryTests {
    @Test func workEndsInTheToastItStartedIn() async throws {
        let center = SharpitToastCenter()
        let token = center.begin("Synchronisation…")
        center.settle(token, "Synchronisé", tone: .success)
        #expect(center.current?.tone == .syncing, "a ring closed at once reads as a flash")

        try await Task.sleep(for: SharpitToastCenter.shortestWork + .milliseconds(200))
        #expect(center.current?.message == "Synchronisé")
        #expect(center.current?.tone == .success)
    }

    @Test func aSuccessSweptAwayStaysUnsaidButAFailureIsSaid() {
        let center = SharpitToastCenter()
        let token = center.begin("Synchronisation…")
        center.dismissCurrent()
        center.settle(token, "Synchronisé", tone: .success)
        #expect(center.current == nil)

        center.settle(token, "Synchronisation impossible", tone: .error)
        #expect(center.current?.tone == .error)
    }

    @Test func aSuccessDoesNotTakeThePlaceOfSomethingNewer() {
        let center = SharpitToastCenter()
        let token = center.begin("Synchronisation…")
        center.show("Séance liée", symbol: "link", tone: .success, autoDismissAfter: nil)
        center.settle(token, "Synchronisé", tone: .success)
        #expect(center.current?.message == "Séance liée")
    }
}

@Suite struct SharpitToastBriefTests {
    @Test(arguments: [
        ("Pas de connexion internet. Vérifie ton réseau, puis réessaie.", "Pas de connexion internet"),
        ("Ta session a expiré. Reconnecte-toi depuis Paramètres › Compte.", "Ta session a expiré"),
        ("Séance liée", "Séance liée"),
        ("Synchronisation…", "Synchronisation…"),
        ("Envoyée · FTP inconnue.", "Envoyée · FTP inconnue"),
        ("  Nom non enregistré.\nRéessaie.  ", "Nom non enregistré"),
    ])
    func aToastSaysTheFactAMessageOpensOn(message: String, brief: String) {
        #expect(SharpitToastCenter.brief(message) == brief)
    }

    @MainActor @Test func whatIsShownIsTheBriefForm() {
        let center = SharpitToastCenter()
        center.show("Trop de demandes d'affilée. Réessaie dans une minute.", symbol: "clock", tone: .error, autoDismissAfter: nil)
        #expect(center.current?.message == "Trop de demandes d'affilée")
    }
}
