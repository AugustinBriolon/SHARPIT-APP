import Foundation
import Testing
import UIKit
import SwiftUI
@testable import Sharpit

@Suite struct ActivityInteractiveMapTests {
    @Test func mapStyleOptionsProvideCorrectLabelsAndCases() {
        let options = MapStyleOption.allCases
        #expect(options.count == 3)
        #expect(options.map(\.rawValue) == ["Plan", "Satellite", "Mixte"])
    }

}
