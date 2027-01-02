import Foundation
import SwiftUI
import Testing
@testable import Sharpit

@Test func triathlonResolvesToTheCustomSymbol() {
    #expect(V1ActivityType.triathlon.symbolName == SharpitCustomSymbol.triathlon)
    #expect(SharpitCustomSymbol.accessibilityLabels[V1ActivityType.triathlon.symbolName] == "Triathlon")
    #expect(plannedSymbol("triathlon") == SharpitCustomSymbol.triathlon)
}

@Test func otherSportsStaySFSymbols() {
    for type in [V1ActivityType.run, .bike, .swim, .strength, .hike, .other] {
        #expect(SharpitCustomSymbol.accessibilityLabels[type.symbolName] == nil)
        #expect(UIImage(systemName: type.symbolName) != nil)
    }
    #expect(plannedSymbol("RUN") == "figure.run")
    #expect(plannedSymbol(nil) == V1ActivityType.other.symbolName)
}

@Test func triathlonSymbolShipsInTheBundle() {
    #expect(UIImage(named: SharpitCustomSymbol.triathlon) != nil)
}

private func plannedSymbol(_ type: String?) -> String {
    V1PlannedSessionItem(id: "p", date: .now, title: "Séance", type: type).symbolName
}
