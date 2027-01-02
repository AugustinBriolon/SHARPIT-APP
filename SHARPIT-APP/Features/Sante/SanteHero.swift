import Foundation

/// What Santé may say of the biological age.
enum SanteHero {
    enum Mode: Equatable {
        case age(V1BiologicalAge)
        case locked
        case norms

        init(_ synthesis: V1HealthSynthesis) {
            // Locked first: below Pro nothing shows an age, whatever the payload holds.
            if synthesis.biologicalAgeRequiresPro {
                self = .locked
            } else if let age = synthesis.biologicalAge {
                self = .age(age)
            } else {
                self = .norms
            }
        }
    }
}

/// How Santé's opening and its tables read a tone: the pill's status and word, the age's ring.
enum SanteHeroReadout {
    /// « 3 ans de moins », « comme ton âge civil »: the gap, short enough for a column.
    static func ageNote(_ age: V1BiologicalAge) -> String? {
        guard let civil = age.chronologicalYears else { return nil }
        switch Int(civil.rounded()) - Int(age.years.rounded()) {
        case 0: return String(localized: "comme ton âge civil")
        case 1: return String(localized: "1 an de moins")
        case -1: return String(localized: "1 an de plus")
        case let years where years > 0: return String(localized: "\(years) ans de moins")
        case let years: return String(localized: "\(-years) ans de plus")
        }
    }
}
