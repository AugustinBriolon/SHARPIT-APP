import SwiftUI

/// The coach's questions with their answers to tap (SHARPIT ADR-154), so a week, a day off or a
/// pain is said in a tap rather than typed. One question: a tap sends its answer. Two: each tap
/// picks one, checked, and the last question answered sends both as the athlete's message.
///
/// Drawn as the follow-ups are — lines split by hairlines under the answer, no card — and
/// answerable on the thread's last answer only; an older one reads, its answers greyed.
struct CoachQuestionsCard: View {
    let id: String
    let questions: CoachQuestions
    /// Called once every question has its answer; nil where the card only reads.
    let onAnswer: (([Int: String]) -> Void)?

    @State private var answers: [Int: String] = [:]

    var body: some View {
        VStack(alignment: .leading, spacing: SharpitSpacing.md) {
            ForEach(Array(questions.questions.enumerated()), id: \.offset) { index, item in
                VStack(alignment: .leading, spacing: SharpitSpacing.xs) {
                    Text(item.question)
                        .font(SharpitTypography.system(size: 15, weight: .semibold, relativeTo: .subheadline))
                        .foregroundStyle(SharpitColor.foreground)
                        .fixedSize(horizontal: false, vertical: true)
                    choices(item.choices, of: index)
                }
            }
        }
        .padding(.top, SharpitSpacing.sm)
        .frame(maxWidth: .infinity, alignment: .leading)
        // A new card (another tool call) starts with nothing picked.
        .onChange(of: id) { answers = [:] }
    }

    /// The answers as lines split by hairlines, as the follow-ups are; the one picked is ink
    /// with a check.
    private func choices(_ choices: [String], of index: Int) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            ForEach(choices, id: \.self) { choice in
                let isChosen = answers[index] == choice
                CliniqueDivider()
                Button {
                    pick(choice, for: index)
                } label: {
                    HStack(alignment: .firstTextBaseline, spacing: SharpitSpacing.sm) {
                        Image(systemName: isChosen ? "checkmark" : "arrow.turn.down.right")
                            .font(.system(size: 13, weight: .semibold))
                            .foregroundStyle(isChosen ? SharpitColor.foreground : SharpitColor.pillarCoach)
                            .accessibilityHidden(true)
                        Text(choice)
                            .font(SharpitTypography.system(size: 15, weight: isChosen ? .semibold : .regular, relativeTo: .subheadline))
                            .foregroundStyle(SharpitColor.foreground)
                            .multilineTextAlignment(.leading)
                            .fixedSize(horizontal: false, vertical: true)
                        Spacer(minLength: 0)
                    }
                    .padding(.vertical, 12)
                    .frame(minHeight: SharpitSpacing.minimumTouchTarget)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.sharpitPressable)
                .disabled(onAnswer == nil)
                .opacity(onAnswer == nil && !isChosen ? 0.55 : 1)
                .accessibilityAddTraits(isChosen ? .isSelected : [])
                .accessibilityHint(String(localized: "Répond au coach"))
            }
        }
    }

    private func pick(_ choice: String, for index: Int) {
        guard let onAnswer else { return }
        withAnimation(SharpitMotion.selection) { answers[index] = choice }
        if answers.count == questions.questions.count { onAnswer(answers) }
    }
}
