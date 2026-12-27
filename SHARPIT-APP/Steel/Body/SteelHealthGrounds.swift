import SwiftUI

/// The conditions declared, each a line that opens its stages, and the menu that adds one. Shared by the
/// first questions and « Ta santé ».
struct SteelHealthGrounds: View {
    let grounds: [HealthGroundInput]
    let sex: AthleteSex?
    let save: (HealthGroundInput) -> Void
    let remove: (String) -> Void

    @State private var detailing = false
    @State private var details = ""

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            ForEach(grounds, id: \.key) { ground in
                if let entry = HealthGroundCatalog.entry(ground.key) {
                    SteelMenu(choices: choices(of: entry) + [SteelChoice(title: String(localized: "Retirer"), isDestructive: true) { withAnimation(.snappy) { remove(ground.key) } }]) {
                        SteelItem(entry.label, note: ground.details ?? entry.stage(ground.stage)?.label, mark: .init(mark: .symbol(entry.symbolName), ink: .rose, isLit: true, size: 26))
                    }
                }
            }
            if grounds.contains(where: HealthGroundCatalog.needsClearance) {
                Text("Demande l'avis de ton médecin avant les séances intenses. D'ici là, le coach reste sur une intensité modérée.")
                    .font(SteelType.label).foregroundStyle(SharpitColor.slate).fixedSize(horizontal: false, vertical: true).padding(.vertical, 8)
            }
            SteelMenu(choices: HealthGroundCatalog.entries(for: sex).map { entry in
                entry.asksDetails
                    ? SteelChoice(title: entry.label, effect: entry.question, action: detail)
                    : SteelChoice(title: entry.label, isChosen: grounds.contains { $0.key == entry.key }, children: choices(of: entry))
            }) {
                SteelSoftLabel(title: grounds.isEmpty ? String(localized: "Ma santé") : String(localized: "Ajouter"), symbol: grounds.isEmpty ? "heart" : "plus").steelGlass()
            }
            .steelPopover(isPresented: $detailing) { SteelTextPanel(prompt: String(localized: "Précise en quelques mots"), text: $details, isLong: true) }
            .onChange(of: detailing) { _, isOpen in
                let said = details.trimmingCharacters(in: .whitespacesAndNewlines)
                if !isOpen, !said.isEmpty { withAnimation(.snappy) { save(HealthGroundInput(key: "other", stage: "declared", details: said)) } }
            }
        }
    }

    private func detail() {
        details = grounds.first { $0.key == "other" }?.details ?? ""
        detailing = true
    }

    private func choices(of entry: HealthGroundCatalog.Entry) -> [SteelChoice] {
        if entry.asksDetails { return [SteelChoice(title: String(localized: "Corriger"), action: detail)] }
        return entry.stages.map { stage in
            SteelChoice(title: stage.label, isChosen: grounds.contains { $0.key == entry.key && $0.stage == stage.id }) {
                withAnimation(.snappy) { save(HealthGroundInput(key: entry.key, stage: stage.id, renewed: true)) }
            }
        }
    }
}
