import SwiftUI
import UIKit

/// What a day carries in the month view — shape as well as colour, as on the strips.
nonisolated enum SharpitCalendarMark: Equatable, Sendable {
    /// Something happened: an activity recorded, a day with data.
    case filled
    /// Something is expected: a session planned.
    case ring
    /// Expected and not done, or read and empty.
    case muted

    /// A history calendar's marks, today back to the first selectable day: filled where the day
    /// holds data, muted where it was read and holds none, nothing while unknown.
    @MainActor static func dataMarks(in weeks: SharpitWeeks, now: Date = .now, hasData: (Date) -> Bool?) -> [Date: SharpitCalendarMark] {
        let calendar = weeks.calendar
        let today = calendar.startOfDay(for: now)
        var marks: [Date: SharpitCalendarMark] = [:]
        var day = calendar.startOfDay(for: weeks.selectableDates.lowerBound)
        while day <= today {
            switch hasData(day) {
            case true?: marks[day] = .filled
            case false?: marks[day] = .muted
            case nil: break
            }
            guard let next = calendar.date(byAdding: .day, value: 1, to: day) else { break }
            day = next
        }
        return marks
    }
}

/// The legend's sample of a mark, drawn the way the calendar draws it.
struct SharpitCalendarMarkSwatch: View {
    let mark: SharpitCalendarMark

    var body: some View {
        Group {
            switch mark {
            case .filled: Circle().fill(SharpitColor.primary)
            case .ring: Circle().strokeBorder(SharpitColor.primary, lineWidth: 1.25)
            case .muted: Circle().fill(SharpitColor.slate)
            }
        }
        .frame(width: 7, height: 7)
    }
}

/// `UICalendarView` for SwiftUI: one selectable date, and a decoration under each marked day.
/// Marks can arrive after the sheet opens; only the days whose mark changed are redrawn.
struct SharpitCalendarView: UIViewRepresentable {
    let calendar: Calendar
    let range: ClosedRange<Date>
    let selected: Date
    let marks: [Date: SharpitCalendarMark]
    let onPick: (Date) -> Void

    private static let components: Set<Calendar.Component> = [.calendar, .era, .year, .month, .day]

    func makeCoordinator() -> Coordinator { Coordinator(self) }

    func makeUIView(context: Context) -> UICalendarView {
        let view = UICalendarView()
        view.calendar = calendar
        view.locale = SharpitLocale.current
        view.fontDesign = .rounded
        view.tintColor = UIColor(SharpitColor.primary)
        view.availableDateRange = DateInterval(start: range.lowerBound, end: range.upperBound)
        view.delegate = context.coordinator

        let selection = UICalendarSelectionSingleDate(delegate: context.coordinator)
        selection.setSelected(calendar.dateComponents(Self.components, from: selected), animated: false)
        view.selectionBehavior = selection
        view.setVisibleDateComponents(calendar.dateComponents(Self.components, from: selected), animated: false)
        view.setContentCompressionResistancePriority(.required, for: .vertical)
        return view
    }

    func updateUIView(_ view: UICalendarView, context: Context) {
        let previous = context.coordinator.parent.marks
        context.coordinator.parent = self
        let changed = Set(previous.keys).union(marks.keys).filter { previous[$0] != marks[$0] }
        guard !changed.isEmpty else { return }
        view.reloadDecorations(
            forDateComponents: changed.map { calendar.dateComponents(Self.components, from: $0) },
            animated: true
        )
    }

    func sizeThatFits(_ proposal: ProposedViewSize, uiView: UICalendarView, context _: Context) -> CGSize? {
        let width = proposal.width ?? 360
        let fitted = uiView.systemLayoutSizeFitting(
            CGSize(width: width, height: UIView.layoutFittingCompressedSize.height),
            withHorizontalFittingPriority: .required,
            verticalFittingPriority: .fittingSizeLevel
        )
        return CGSize(width: width, height: fitted.height)
    }

    final class Coordinator: NSObject, UICalendarViewDelegate, UICalendarSelectionSingleDateDelegate {
        var parent: SharpitCalendarView

        init(_ parent: SharpitCalendarView) {
            self.parent = parent
        }

        /// A bold stroke, so the ring holds up at the decoration's small size.
        private static let ring = UIImage(
            systemName: "circle",
            withConfiguration: UIImage.SymbolConfiguration(weight: .semibold)
        )

        func calendarView(_: UICalendarView, decorationFor dateComponents: DateComponents) -> UICalendarView.Decoration? {
            guard let date = parent.calendar.date(from: dateComponents) else { return nil }
            switch parent.marks[parent.calendar.startOfDay(for: date)] {
            case .filled:
                return .default(color: UIColor(SharpitColor.primary), size: .small)
            case .ring:
                return .image(Self.ring, color: UIColor(SharpitColor.primary), size: .small)
            case .muted:
                // Shape as well as colour, as on the strip: a hollow ring reads as "nothing" next
                // to a filled dot even at a glance, where two dots only differ by their grey.
                return .image(Self.ring, color: UIColor(SharpitColor.slate), size: .small)
            case nil:
                return nil
            }
        }

        func dateSelection(_: UICalendarSelectionSingleDate, didSelectDate dateComponents: DateComponents?) {
            guard let dateComponents, let date = parent.calendar.date(from: dateComponents) else { return }
            parent.onPick(date)
        }

        func dateSelection(_: UICalendarSelectionSingleDate, canSelectDate dateComponents: DateComponents?) -> Bool {
            dateComponents != nil
        }
    }
}
