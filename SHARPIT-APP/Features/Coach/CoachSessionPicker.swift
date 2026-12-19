import SwiftUI

/// « Ajuster une séance », second page of the « + » card: which session to talk about.
///
/// A line a session — its sport's tile, its title, its day, hour and length — between hairlines,
/// as the starting points are; « Sans séance précise » last keeps the old way in. While the plan is
/// read the lines are drawn redacted, never a spinner.
struct CoachSessionPicker: View {
    /// Nil while being read.
    let sessions: [V1PlannedSessionItem]?
    let onBack: () -> Void
    let onPick: (V1PlannedSessionItem) -> Void
    let onNone: () -> Void

    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            header
            CliniqueDivider()
            if typeSize.isAccessibilitySize || (sessions?.count ?? 0) > 5 {
                ScrollView { lines }
                    .frame(maxHeight: 300)
                    .scrollBounceBehavior(.basedOnSize)
            } else {
                lines
            }
        }
    }

    private var header: some View {
        Button(action: onBack) {
            HStack(spacing: SharpitSpacing.xs) {
                Image(systemName: "chevron.left")
                    .font(.system(size: 15, weight: .semibold))
                    .frame(width: 32, height: 32)
                Text("Quelle séance ?")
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
        .accessibilityHint("Quelle séance ?")
    }

    @ViewBuilder
    private var lines: some View {
        VStack(alignment: .leading, spacing: 0) {
            if let sessions {
                ForEach(sessions) { session in
                    line(session)
                    CliniqueDivider().padding(.leading, SharpitSpacing.md + 44)
                }
                if sessions.isEmpty {
                    Text("Aucune séance prévue d'ici une semaine.")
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
            noneLine
        }
    }

    private func line(_ session: V1PlannedSessionItem) -> some View {
        let sport = CoachSessionChoices.sport(of: session)
        return Button { onPick(session) } label: {
            HStack(spacing: SharpitSpacing.sm) {
                CliniqueSportTile(symbol: sport.symbolName, size: 32, isDimmed: session.completed == true, sport: sport)
                VStack(alignment: .leading, spacing: 2) {
                    Text(CoachSessionChoices.title(of: session))
                        .font(SharpitTypography.body)
                        .foregroundStyle(SharpitColor.foreground)
                        .lineLimit(1)
                    Text(CoachSessionChoices.detail(of: session))
                        .font(SharpitTypography.meta)
                        .foregroundStyle(SharpitColor.slate)
                        .lineLimit(1)
                }
                Spacer(minLength: 0)
                if session.completed == true {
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
        Button(action: onNone) {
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
