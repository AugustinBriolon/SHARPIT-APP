import SwiftUI

extension SessionCardModel {
    static var placeholder: SessionCardModel {
        SessionCardModel(
            id: "skeleton",
            kind: .planned,
            title: String(localized: "Seuil 40 min"),
            subtitle: nil,
            metrics: [
                V1TodayMetric(label: String(localized: "Intensité"), value: String(localized: "Endurance"), unit: ""),
                V1TodayMetric(label: String(localized: "Durée"), value: "40", unit: "min"),
                V1TodayMetric(label: String(localized: "Charge"), value: "50", unit: "TSS"),
            ],
            sport: String(localized: "Course"),
            priority: true
        )
    }
}

extension OvernightGaugeModel {
    /// No score yet: each ring draws its track and « Pas encore ».
    static var placeholders: [OvernightGaugeModel] {
        [
            OvernightGaugeModel(key: .sleep, score: "—", caption: nil),
            OvernightGaugeModel(key: .recovery, score: "—", caption: nil),
        ]
    }
}
