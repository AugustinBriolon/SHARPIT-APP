import SwiftUI

/// A meal photographed into the coach, as the server read it (SHARPIT-WEBAPP ADR-219): the
/// `data-meal` part opens the answer, before the coach's words. Its payload is the food log's
/// own describe answer, so the card and « Décrire un repas » read the same figures.
nonisolated struct CoachMeal: Equatable {
    static let partType = "data-meal"

    let read: V1DescribedFoodList

    init(read: V1DescribedFoodList) {
        self.read = read
    }

    init?(part: JSONValue) {
        guard part["type"]?.string == Self.partType,
              let data = part["data"].flatMap({ try? JSONEncoder().encode($0) }),
              let read = try? JSONDecoder().decode(V1DescribedFoodList.self, from: data),
              read.asDishes.contains(where: { !$0.items.isEmpty })
        else { return nil }
        self.read = read
    }
}

/// What the card reads, in the food log review's own terms (main actor, as the review is).
extension CoachMeal {
    /// « Lentilles aux carottes », « Salade · Pâtes », or « Repas photographié » with no name.
    var title: String {
        let names = read.asDishes.map(\.name).filter { !$0.isEmpty }
        return names.isEmpty ? DescribedMealTotal.photoMealName : names.joined(separator: " · ")
    }

    /// The foods as the review reads them: weights rounded to 5 g, the source, « à vérifier ».
    var lines: [DescribedFoodLine] {
        read.asDishes.flatMap(\.items).map { DescribedFoodLine(from: $0, isPhotoEstimate: true) }
    }

    var total: FoodPortion.Nutrients {
        let total = DescribedMealTotal(lines)
        return .init(kcal: total.kcal, protein: total.protein, carbs: total.carbs, fat: total.fat)
    }
}

/// The meal's card in the thread: its name, the energy big over the macros, each food with its
/// weight and energy, then « Ajouter au journal », which opens the review to set the meal and the
/// grams before anything is written. Once logged it says where.
struct CoachMealCard: View {
    let meal: CoachMeal
    /// Nil once the meal is logged, or where nothing can be logged (a demo, no session).
    let onLog: (() -> Void)?
    /// The meal it was logged in, from this card.
    var loggedIn: FoodLogMeal?

    var body: some View {
        VStack(alignment: .leading, spacing: SharpitSpacing.md) {
            HStack(alignment: .firstTextBaseline, spacing: SharpitSpacing.sm) {
                Text(meal.title)
                    .font(SharpitTypography.cardTitle)
                    .foregroundStyle(SharpitColor.foreground)
                    .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: SharpitSpacing.sm)
                if meal.lines.contains(where: \.needsCheck) {
                    CliniqueStatusPill(String(localized: "À vérifier"), status: .watch)
                }
            }

            FoodPortionPreview(nutrients: meal.total, caption: String(localized: "estimé"))

            VStack(spacing: 0) {
                ForEach(Array(meal.lines.enumerated()), id: \.element.id) { index, line in
                    if index > 0 { CliniqueDivider() }
                    foodLine(line)
                }
            }

            footer
        }
        .padding(SharpitSpacing.cardPadding)
        .frame(maxWidth: .infinity, alignment: .leading)
        .sharpitSurface(.panel)
    }

    private func foodLine(_ line: DescribedFoodLine) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: SharpitSpacing.sm) {
            VStack(alignment: .leading, spacing: 2) {
                Text(line.name)
                    .font(SharpitTypography.body)
                    .foregroundStyle(SharpitColor.foreground)
                    .fixedSize(horizontal: false, vertical: true)
                if let caption = line.matchCaption {
                    Text(caption)
                        .font(SharpitTypography.meta)
                        .foregroundStyle(SharpitColor.slate)
                }
            }
            Spacer(minLength: SharpitSpacing.sm)
            Text(line.portionCaption)
                .font(SharpitTypography.meta.monospacedDigit())
                .foregroundStyle(SharpitColor.slate)
                .multilineTextAlignment(.trailing)
                .lineLimit(1)
                .layoutPriority(1)
        }
        .padding(.vertical, SharpitSpacing.sm)
        .accessibilityElement(children: .combine)
    }

    @ViewBuilder
    private var footer: some View {
        if let loggedIn {
            Label(String(localized: "Ajouté : \(loggedIn.label)"), systemImage: "checkmark.circle.fill")
                .font(SharpitTypography.bodyEmphasis)
                .foregroundStyle(SharpitColor.foreground)
        } else if let onLog {
            Button(action: onLog) {
                Text("Ajouter au journal")
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(CliniqueButtonStyle())
        }
    }
}

/// The card whose meal is being reviewed before it is logged.
struct CoachMealToLog: Identifiable {
    let key: String
    let meal: CoachMeal
    var id: String { key }
}

/// « Ajouter au journal » from a meal card: « Décrire un repas »'s own review, opened on the read
/// — the meal of the hour, the grams, the dishes' names, an unsure food's alternatives — so nothing
/// is written before the athlete says so, and through the same batch as the food log's.
struct CoachMealLogSheet: View {
    let item: CoachMealToLog
    let tokenProvider: () async throws -> String
    let onLogged: (FoodLogMeal) -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var store: FoodLogStore

    init(item: CoachMealToLog, tokenProvider: @escaping () async throws -> String, onLogged: @escaping (FoodLogMeal) -> Void) {
        self.item = item
        self.tokenProvider = tokenProvider
        self.onLogged = onLogged
        _store = State(initialValue: FoodLogStore(client: FoodLogClient(), tokenProvider: tokenProvider))
    }

    var body: some View {
        FoodDescribePage(
            trainingDayId: TrainingDayId.today(),
            meal: FoodLogMeal.suggested(at: .now),
            client: FoodLogClient(),
            tokenProvider: tokenProvider,
            // Only a Pro athlete reaches the coach (SHARPIT ADR-097): the review is theirs whole.
            isProOverride: true,
            initialRead: item.meal.read
        ) { dishes in
            let store = store
            Task { for dish in dishes { await store.add(dish.drafts, groupLabel: dish.name) } }
            onLogged(dishes.first?.drafts.first?.meal ?? .lunch)
        }
        .toolbar {
            ToolbarItem(placement: .cancellationAction) {
                Button("Annuler") { dismiss() }
            }
        }
    }
}
