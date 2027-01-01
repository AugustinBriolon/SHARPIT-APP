import SwiftUI
import UniformTypeIdentifiers

/// A blood test: the ring of its results, what deserves a look first, one marker through time, then the rest. A marker touched is
/// explained in a sheet.
struct SteelBloodPage: View {
    let store: SteelBodyStore

    @State private var testId: String?
    @State private var picked: String?
    @State private var touched: SteelBloodTouched?
    @State private var reading: BloodTestReadingStore?
    @State private var isImporting = false
    @State private var isDeleting = false

    private var tests: [V1BloodTest] { store.blood.tests }
    private var test: V1BloodTest? { tests.first { $0.id == testId } ?? tests.first }

    var body: some View {
        SteelLeaf(small: test.map { String(localized: "Prise de sang du \(SteelSeasonWords.day($0.sampledAt))") } ?? String(localized: "Analyses de sang"), sky: .rose) {
            if let test {
                let results = Self.ordered(test.results), reading = SteelBloodReading(results)
                if reading.held > 0 { SteelBloodRing(reading: reading, isLarge: true).frame(width: 264, height: 264).frame(maxWidth: .infinity).padding(.top, SharpitSpacing.md).id(test.id) }
                // Its own width where it holds on one line, so that it stands under the ring.
                ViewThatFits(in: .horizontal) {
                    sentence(test).fixedSize()
                    sentence(test)
                }
                .frame(maxWidth: .infinity).steelHead(choices(test)).padding(.top, SharpitSpacing.md)
                if let caution = reading.caution { Text(caution).font(SteelType.note).foregroundStyle(SharpitColor.slate).multilineTextAlignment(.center).fixedSize(horizontal: false, vertical: true).frame(maxWidth: 330).frame(maxWidth: .infinity).padding(.top, SharpitSpacing.xs) }
                SteelPairs { ForEach(results.prefix(6), id: \.markerKey) { rule($0) } }.padding(.top, SharpitSpacing.lg)
                history(results).padding(.top, SharpitSpacing.xl)
                sport
                if results.count > 6 { rest(Array(results.dropFirst(6))).padding(.top, SharpitSpacing.lg) }
                others(than: results)
            } else if case .failed(let message) = store.blood.phase {
                SteelWordFlow {
                    SteelSentence(String(localized: "Je n’arrive pas à les lire,"), size: 26)
                    GlassWord(String(localized: "réessayer ?")) { Task { await store.blood.load() } }
                }
                .padding(.top, SharpitSpacing.xs)
                Text(message).font(SteelType.label).foregroundStyle(SharpitColor.slate).padding(.top, SharpitSpacing.sm)
            } else {
                SteelSentence(String(localized: "Aucune analyse gardée."), size: 26).padding(.top, SharpitSpacing.xs)
            }
            SteelSoftButton(String(localized: "Importer"), symbol: "plus") { isImporting = true }.padding(.top, SharpitSpacing.lg)
        }
        .steelSheet(item: $touched) { SteelBloodMarkerPage(store: store, touched: $0, findings: findings(of: $0.key)) }
        .steelSheet(isPresented: $isImporting) {
            SteelBloodImportPage(store: store)
        }
        .confirmationDialog("Supprimer cette analyse ?", isPresented: $isDeleting, titleVisibility: .visible) {
            Button("Supprimer", role: .destructive) {
                guard let id = test?.id else { return }
                testId = nil
                Task { await store.blood.delete(id) }
            }
        } message: {
            Text("Ses valeurs disparaissent de ton historique.")
        }
        .task { await store.blood.load() }
        .task(id: test?.id) {
            guard let id = test?.id else { return }
            let asked = store.readingStore()
            await asked.load(testId: id)
            reading = asked
        }
    }

    /// Outside the lab's own range first.
    static func ordered(_ results: [V1BloodTest.Result]) -> [V1BloodTest.Result] { SanteReadout.leading(results, limit: results.count) }

    private func sentence(_ test: V1BloodTest) -> some View {
        let outside = test.results.filter { BloodMarkerReadout.isOutOfRange($0.status) }
        return SteelWhy(
            lead: outside.isEmpty ? String(localized: "Tout est") : "",
            word: outside.isEmpty ? String(localized: "dans la plage.") : outside.count == 1 ? String(localized: "1 hors plage.") : String(localized: "\(outside.count) hors plage."),
            reasons: outside.map { (Self.name($0.markerKey), String(localized: "\(BloodMarkerReadout.value($0.value, unit: $0.unit)), le labo attend \(BloodMarkerReadout.reference(low: $0.refLow, high: $0.refHigh))")) }
        )
    }

    private func choices(_ test: V1BloodTest) -> [SteelChoice] {
        (tests.count > 1 ? tests.map { other in
            SteelChoice(title: SteelSeasonWords.day(other.sampledAt), isChosen: other.id == test.id) { withAnimation(.smooth) { (testId, picked) = (other.id, nil) } }
        } : []) + [SteelChoice(title: String(localized: "Supprimer cette analyse"), isDestructive: true) { isDeleting = true }]
    }

    static func name(_ key: String) -> String { BloodMarkerCatalog.marker(key)?.label ?? key }

    // MARK: - Markers

    private func rule(_ result: V1BloodTest.Result) -> some View {
        Button { touched = SteelBloodTouched(key: result.markerKey, result: result) } label: {
            if let seat = Self.seat(result) {
                SteelWideRule(name: Self.name(result.markerKey), value: result.value.formatted(), note: Self.note(result), place: seat.place, usual: seat.usual, ink: BloodMarkerReadout.isOutOfRange(result.status) ? .flame : .rose)
            } else {
                SteelFigure(name: Self.name(result.markerKey), value: result.value.formatted())
            }
        }
        .buttonStyle(.sharpitPressable)
        .contentShape(.rect)
        .accessibilityHint("Ce que ça veut dire")
    }

    private func findings(of key: String) -> [V1BloodTestReading.Finding] {
        guard case .loaded(let read) = reading?.phase else { return [] }
        return read.findings.filter { $0.markerKeys.contains(key) }
    }

    static func note(_ result: V1BloodTest.Result) -> String {
        switch result.status {
        case .low: String(localized: "sous la plage")
        case .high: String(localized: "au-dessus")
        default: String(localized: "dans la plage")
        }
    }

    /// Where a result stands against the lab's bounds; open on one side, the range runs to the end.
    static func seat(_ result: V1BloodTest.Result) -> (place: Double, usual: ClosedRange<Double>)? {
        switch (result.refLow, result.refHigh) {
        case let (low?, high?) where high > low: (SteelGauge.place(result.value, in: low...high), SteelGauge.band)
        case let (nil, high?) where high > 0: (min(0.98, max(0.02, result.value / high * 0.68)), 0...0.68)
        case let (low?, nil) where low > 0: (min(0.98, max(0.02, result.value / low * 0.32)), 0.32...1)
        default: nil
        }
    }

    @ViewBuilder
    private func history(_ results: [V1BloodTest.Result]) -> some View {
        let followed = store.blood.followedMarkers.map(\.markerKey)
        if let key = picked.flatMap({ followed.contains($0) ? $0 : nil }) ?? results.map(\.markerKey).first(where: followed.contains) {
            let points = store.blood.history(of: key).points
            VStack(alignment: .leading, spacing: 0) {
                // The glass is on what changes: the marker, never the words around it.
                SteelWordFlow {
                    GlassMenu(Self.name(key), size: 19, choices: followed.map { other in
                        SteelChoice(title: Self.name(other), isChosen: other == key) { withAnimation(.smooth) { picked = other } }
                    })
                    SteelSentence(String(localized: "dans le temps."), size: 19)
                }
                SteelCurve(values: points.map(\.value), ink: .rose, aim: points.last.flatMap { $0.refLow ?? $0.refHigh }).frame(height: 110).padding(.top, SharpitSpacing.md)
                if let first = points.first, let last = points.last {
                    SteelEnds(from: "\(first.value.formatted()), \(SteelBodyWords.shortDay(first.date))", to: "\(last.value.formatted()), \(SteelBodyWords.shortDay(last.date))").padding(.top, SharpitSpacing.xxs)
                }
            }
        }
    }

    /// What the training before the sample explains, and what goes to a doctor: the server's findings.
    @ViewBuilder
    private var sport: some View {
        if case .loaded(let read) = reading?.phase, !read.findings.isEmpty {
            VStack(alignment: .leading, spacing: 10) {
                SteelHead(title: String(localized: "Pour le sport"))
                ForEach(read.findings, id: \.key) { finding in
                    VStack(alignment: .leading, spacing: 2) {
                        Text(finding.text).font(SteelType.label).lineSpacing(2).foregroundStyle(SharpitColor.slate)
                        Text(finding.source).font(SteelType.caption).foregroundStyle(SharpitColor.slate)
                    }
                    .fixedSize(horizontal: false, vertical: true)
                }
            }
            .padding(.top, SharpitSpacing.xl)
        }
    }

    private func rest(_ results: [V1BloodTest.Result]) -> some View {
        SteelFoldedItem(name: String(localized: "Les \(results.count) autres marqueurs")) {
            VStack(spacing: 0) {
                ForEach(results, id: \.markerKey) { result in
                    Button { touched = SteelBloodTouched(key: result.markerKey, result: result) } label: {
                        SteelItem(Self.name(result.markerKey), BloodMarkerReadout.value(result.value, unit: result.unit), note: BloodMarkerReadout.reference(low: result.refLow, high: result.refHigh))
                    }
                    .buttonStyle(.sharpitPressable)
                    .accessibilityHint("Ce que ça veut dire")
                }
            }
        }
    }

    /// What this test does not hold, explained all the same: what to ask the next one for.
    @ViewBuilder
    private func others(than results: [V1BloodTest.Result]) -> some View {
        let missing = BloodMarkerCatalog.all.filter { marker in !results.contains { $0.markerKey == marker.key } }
        if !missing.isEmpty {
            SteelFoldedItem(name: String(localized: "Pas dans cette analyse")) {
                VStack(spacing: 0) {
                    ForEach(missing, id: \.key) { marker in
                        Button { touched = SteelBloodTouched(key: marker.key) } label: {
                            SteelItem(name: marker.label) { SteelPoint() }
                        }
                        .buttonStyle(.sharpitPressable)
                    }
                }
            }
        }
    }
}

/// A lab report read on the iPhone, each value checked before it is kept.
struct SteelBloodImportPage: View {
    let store: SteelBodyStore

    @State private var reader: BloodTestImportStore?
    @State private var isPicking = false
    @State private var isScanning = false
    @State private var isDating = false
    @State private var written: String?
    @State private var text = ""
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        SteelLeaf(small: String(localized: "Ta prise de sang")) {
            if let reader {
                switch reader.phase {
                case .reading: SteelSentence(String(localized: "Je lis ton compte rendu"), size: 26).padding(.top, SharpitSpacing.xs)
                case .review, .saving, .saved: if let draft = reader.draft { review(reader, draft) }
                case .idle:
                    SteelSentence(String(localized: "Donne-moi le compte rendu du labo."), size: 26).padding(.top, SharpitSpacing.xs)
                    Text("Il est lu sur ton appareil. Seules les valeurs que tu gardes sont envoyées.").font(SteelType.label).lineSpacing(2).foregroundStyle(SharpitColor.slate).padding(.top, SharpitSpacing.sm)
                }
                if let error = reader.errorMessage { Text(error).font(SteelType.note).foregroundStyle(SharpitColor.slate).padding(.top, SharpitSpacing.md) }
                HStack(spacing: 10) {
                    SteelSoftButton(String(localized: "Scanner"), symbol: "camera") { isScanning = true }
                    SteelSoftButton(String(localized: "Un fichier"), symbol: "doc") { isPicking = true }
                }
                .disabled(reader.phase == .reading || reader.phase == .saving)
                .padding(.top, SharpitSpacing.lg)
            }
        } action: {
            if reader?.draft != nil {
                Button("Garder") { keep() }.buttonStyle(.steelTempered).disabled(reader?.draft?.canSave != true || reader?.phase == .saving)
            } else {
                Spacer(minLength: 0)
            }
        }
        .task { if reader == nil { reader = store.importStore() } }
        .fileImporter(isPresented: $isPicking, allowedContentTypes: [.pdf, .image]) { result in
            if case .success(let url) = result { Task { await reader?.readFile(at: url) } }
        }
        .fullScreenCover(isPresented: $isScanning) {
            BloodReportScanner { pages in
                isScanning = false
                if !pages.isEmpty { Task { await reader?.readScan(pages) } }
            }
            .ignoresSafeArea()
        }
    }

    @ViewBuilder
    private func review(_ reader: BloodTestImportStore, _ draft: BloodTestDraft) -> some View {
        SteelSentence(String(localized: "J’ai lu \(draft.rows.count) valeurs."), size: 26).padding(.top, SharpitSpacing.xs)
        Text(draft.isRecognised ? "Lues sur une image : vérifie chaque chiffre." : "Sur ton appareil, le document ne part pas.").font(SteelType.label).foregroundStyle(SharpitColor.slate).padding(.top, SharpitSpacing.xxs)
        SteelWordFlow {
            SteelSentence(String(localized: "Prélevée"), size: 19)
            GlassWord(String(localized: "le \(SteelSeasonWords.day(draft.sampledAt))."), size: 19) { isDating = true }
                .steelPopover(isPresented: $isDating) {
                    DatePicker("Date du prélèvement", selection: Binding(get: { draft.sampledAt }, set: { reader.draft?.sampledAt = $0 }), in: ...Date.now, displayedComponents: .date)
                        .datePickerStyle(.graphical).labelsHidden().padding(12)
                }
        }
        .padding(.top, SharpitSpacing.md)
        ForEach(draft.rows) { row in value(row, reader) }.padding(.top, 2)
        if !draft.missingMarkers.isEmpty {
            SteelMenu(choices: draft.missingMarkers.map { marker in SteelChoice(title: marker.label) { reader.draft?.add(marker) } }) {
                SteelSoftLabel(title: String(localized: "Ajouter une valeur"), symbol: "plus").steelGlass()
            }
            .padding(.top, SharpitSpacing.md)
        }
    }

    /// A lab's figure has no scale of its own to slide on: it is typed, as printed.
    private func value(_ row: BloodTestDraft.Row, _ reader: BloodTestImportStore) -> some View {
        SteelItem(name: SteelBloodPage.name(row.markerKey), note: row.isPlausible ? nil : String(localized: "Ce chiffre est à vérifier")) {
            GlassWord(row.value.map { BloodMarkerReadout.value($0, unit: row.marker?.unit ?? "") } ?? String(localized: "à écrire"), size: 16) {
                text = row.value?.formatted(.number.grouping(.never).locale(AppLanguage.locale)) ?? ""
                written = row.id
            }
            .steelPopover(isPresented: Binding(get: { written == row.id }, set: { if !$0, written == row.id { written = nil } }), width: 220) {
                VStack(spacing: 0) {
                    SteelTextPanel(prompt: row.marker?.unit ?? "", text: $text, keyboard: .decimalPad)
                        .onChange(of: text) { _, typed in
                            guard let index = reader.draft?.rows.firstIndex(where: { $0.id == row.id }) else { return }
                            reader.draft?.rows[index].value = ProfileFieldFormat.parseDecimal(typed)
                        }
                    // Read by mistake, one line kept the whole test from being saved.
                    Button("Retirer cette ligne") {
                        written = nil
                        withAnimation(.snappy) { reader.draft?.rows.removeAll { $0.id == row.id } }
                    }
                    .font(SteelType.label).padding(.bottom, 16)
                }
            }
        }
    }

    private func keep() {
        guard let reader else { return }
        Task {
            await reader.save()
            guard reader.phase == .saved else { return }
            await store.blood.load()
            dismiss()
        }
    }
}
