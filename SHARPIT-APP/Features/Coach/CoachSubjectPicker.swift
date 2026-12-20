import SwiftUI

/// The « + » card's second page: which session to talk about — planned for « Ajuster une
/// séance », done for « Je suis fatigué ou blessé ».
///
/// Sections in the order a session is most often meant (today's first), a line a session — its
/// sport's tile, title, day, hour and length — between hairlines, as the starting points are;
/// « Sans séance précise » last keeps the plain way in. The lines come from what the tab read on
/// opening, so they are there on the first frame; only a list never read is drawn redacted.
struct CoachSubjectPicker: View {
    let title: String
    /// Nil while never read.
    let sections: [CoachSubjectSection]?
    let onBack: () -> Void
    let onPick: (CoachSubject) -> Void
    /// « Sans séance précise »; nil leaves it out (the « + » joins a session or nothing).
    let onNone: (() -> Void)?
    /// In the panel that stands for the keyboard: the lines scroll in whatever height is left.
    var fillsHeight = false

    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            header
            CliniqueDivider()
            if fillsHeight {
                ScrollView { lines }
                    .scrollBounceBehavior(.basedOnSize)
            } else if typeSize.isAccessibilitySize || lineCount > 5 {
                ScrollView { lines }
                    .frame(maxHeight: 320)
                    .scrollBounceBehavior(.basedOnSize)
            } else {
                lines
            }
        }
    }

    private var lineCount: Int { sections?.reduce(0) { $0 + $1.subjects.count } ?? 3 }

    private var header: some View {
        Button(action: onBack) {
            HStack(spacing: SharpitSpacing.xs) {
                Image(systemName: "chevron.left")
                    .font(.system(size: 15, weight: .semibold))
                    .frame(width: 32, height: 32)
                Text(title)
                    .font(SharpitTypography.bodyEmphasis)
                Spacer(minLength: 0)
            }
            .foregroundStyle(SharpitColor.foreground)
            .padding(.horizontal, SharpitSpacing.md)
            .frame(minHeight: SharpitSpacing.minimumTouchTarget + 4)
            .contentShape(.rect)
        }
        .buttonStyle(.sharpitPressable)
        .accessibilityLabel("Retour aux demandes")
        .accessibilityHint(title)
    }

    private var lines: some View {
        VStack(alignment: .leading, spacing: 0) {
            if let sections {
                ForEach(sections) { section in
                    Text(section.title)
                        .font(SharpitTypography.meta.weight(.semibold))
                        .foregroundStyle(SharpitColor.slate)
                        .padding(.horizontal, SharpitSpacing.md)
                        .padding(.top, SharpitSpacing.sm)
                        .padding(.bottom, 2)
                        .accessibilityAddTraits(.isHeader)
                    ForEach(section.subjects) { subject in
                        line(subject)
                        CliniqueDivider().padding(.leading, SharpitSpacing.md + 44)
                    }
                }
                if sections.isEmpty {
                    Text("Aucune séance d'ici une semaine.")
                        .font(SharpitTypography.meta)
                        .foregroundStyle(SharpitColor.slate)
                        .padding(.horizontal, SharpitSpacing.md)
                        .padding(.vertical, SharpitSpacing.sm)
                }
            } else {
                ForEach(0..<3, id: \.self) { _ in
                    placeholderLine
                    CliniqueDivider().padding(.leading, SharpitSpacing.md + 44)
                }
            }
            if onNone != nil { noneLine }
        }
    }

    private func line(_ subject: CoachSubject) -> some View {
        Button { onPick(subject) } label: {
            HStack(spacing: SharpitSpacing.sm) {
                CliniqueSportTile(symbol: subject.sport.symbolName, size: 32, sport: subject.sport)
                VStack(alignment: .leading, spacing: 2) {
                    Text(subject.title)
                        .font(SharpitTypography.body)
                        .foregroundStyle(SharpitColor.foreground)
                        .lineLimit(1)
                    Text(subject.detail)
                        .font(SharpitTypography.meta)
                        .foregroundStyle(SharpitColor.slate)
                        .lineLimit(1)
                }
                Spacer(minLength: 0)
                if subject.isDone {
                    Image(systemName: "checkmark")
                        .font(SharpitTypography.meta.weight(.semibold))
                        .foregroundStyle(SharpitColor.slate)
                        .accessibilityLabel("Faite")
                }
            }
            .padding(.horizontal, SharpitSpacing.md)
            .padding(.vertical, SharpitSpacing.xs)
            .frame(maxWidth: .infinity, minHeight: SharpitSpacing.minimumTouchTarget + 8, alignment: .leading)
            .contentShape(.rect)
        }
        .buttonStyle(.sharpitPressable)
    }

    private var placeholderLine: some View {
        HStack(spacing: SharpitSpacing.sm) {
            CliniqueSportTile(symbol: "figure.run", size: 32)
            VStack(alignment: .leading, spacing: 2) {
                Text("Footing endurance").font(SharpitTypography.body)
                Text("Aujourd'hui · 18:00 · 45 min").font(SharpitTypography.meta)
            }
            Spacer(minLength: 0)
        }
        .padding(.horizontal, SharpitSpacing.md)
        .padding(.vertical, SharpitSpacing.xs)
        .frame(minHeight: SharpitSpacing.minimumTouchTarget + 8)
        .redacted(reason: .placeholder)
        .accessibilityHidden(true)
    }

    private var noneLine: some View {
        Button { onNone?() } label: {
            HStack(spacing: SharpitSpacing.sm) {
                Image(systemName: "text.bubble")
                    .font(.system(size: 15, weight: .medium))
                    .foregroundStyle(SharpitColor.slate)
                    .frame(width: 32, height: 32)
                    .background(SharpitColor.tile, in: Circle())
                    .accessibilityHidden(true)
                Text("Sans séance précise")
                    .font(SharpitTypography.body)
                    .foregroundStyle(SharpitColor.slate)
                Spacer(minLength: 0)
            }
            .padding(.horizontal, SharpitSpacing.md)
            .frame(maxWidth: .infinity, minHeight: SharpitSpacing.minimumTouchTarget + 4, alignment: .leading)
            .contentShape(.rect)
        }
        .buttonStyle(.sharpitPressable)
    }
}

/// The picker swiped back: the physics of a navigation step, from Apple's fluid-interface talk.
nonisolated enum CoachSwipe {
    /// Where a flick at `velocity` (pt/s) comes to rest, as a scroll view decelerates.
    static func projection(of velocity: Double, deceleration: Double = 0.998) -> Double {
        velocity / 1000 * deceleration / (1 - deceleration)
    }

    /// 1:1 to the right; to the left, resisting more the further it goes.
    static func offset(for translation: Double, dimension: Double = 300, constant: Double = 0.55) -> Double {
        guard translation < 0 else { return translation }
        let overshoot = -translation
        return -(overshoot * dimension * constant) / (dimension + constant * overshoot)
    }

    /// Back when the page, carried by its speed, would rest past a third of the card; a flick the
    /// other way never commits.
    static func commits(offset: Double, velocity: Double, width: Double) -> Bool {
        guard velocity > -300 else { return false }
        return offset + projection(of: velocity) > width / 3
    }

    /// The finger's speed as a spring's initial velocity toward home (distance left: `offset`).
    static func relativeVelocity(_ velocity: Double, from offset: Double) -> Double {
        guard abs(offset) > 0.5 else { return 0 }
        return -velocity / offset
    }
}

/// The « + »'s first page: what can be joined to the message, a line each, as the starting points
/// are drawn in the card.
struct CoachAttachmentList: View {
    let attachments: [CoachAttachment]
    let onPick: (CoachAttachment) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            ForEach(Array(attachments.enumerated()), id: \.element) { index, attachment in
                if index > 0 { CliniqueDivider().padding(.leading, SharpitSpacing.md + 44) }
                Button { onPick(attachment) } label: {
                    HStack(spacing: SharpitSpacing.sm) {
                        Image(systemName: attachment.symbol)
                            .font(.system(size: 15, weight: .medium))
                            .foregroundStyle(SharpitColor.foreground)
                            .frame(width: 32, height: 32)
                            .background(SharpitColor.tile, in: RoundedRectangle(cornerRadius: 9, style: .continuous))
                            .accessibilityHidden(true)
                        Text(attachment.panelLabel)
                            .font(SharpitTypography.body)
                            .foregroundStyle(SharpitColor.foreground)
                        Spacer(minLength: 0)
                        if attachment.asksWhich {
                            Image(systemName: "chevron.right")
                                .font(SharpitTypography.meta.weight(.semibold))
                                .foregroundStyle(SharpitColor.slate)
                                .accessibilityHidden(true)
                        }
                    }
                    .padding(.horizontal, SharpitSpacing.md)
                    .frame(maxWidth: .infinity, minHeight: SharpitSpacing.minimumTouchTarget + 4, alignment: .leading)
                    .contentShape(.rect)
                }
                .buttonStyle(.sharpitPressable)
            }
        }
    }
}
