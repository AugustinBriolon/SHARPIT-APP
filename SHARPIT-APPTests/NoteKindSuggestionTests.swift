import Testing
@testable import Sharpit

private let note = "Gêne au tendon d'Achille gauche depuis dimanche"

@Test func aFreeNoteIsReadOnlyWithTheAthletesYes() {
    #expect(NoteKindSuggestionPolicy.shouldRead(text: note, type: .note, isNew: true, preference: .on))
    #expect(NoteKindSuggestionPolicy.shouldRead(text: note, type: .preference, isNew: true, preference: .on))
    #expect(!NoteKindSuggestionPolicy.shouldRead(text: note, type: .note, isNew: true, preference: .undecided))
    #expect(!NoteKindSuggestionPolicy.shouldRead(text: note, type: .note, isNew: true, preference: .off))
    // An entry being edited, a structured kind, or a few words: nothing to read.
    #expect(!NoteKindSuggestionPolicy.shouldRead(text: note, type: .note, isNew: false, preference: .on))
    #expect(!NoteKindSuggestionPolicy.shouldRead(text: note, type: .injury, isNew: true, preference: .on))
    #expect(!NoteKindSuggestionPolicy.shouldRead(text: "genou   ", type: .note, isNew: true, preference: .on))
    #expect(NoteKindSuggestionPolicy.shouldRead(text: "douleur genou", type: .note, isNew: true, preference: .on))
}

@Test func theConsentIsAskedOnceAndOnlyWhereTheModelRuns() {
    #expect(NoteKindSuggestionPolicy.shouldAsk(text: note, type: .note, isNew: true, preference: .undecided, isAvailable: true))
    #expect(!NoteKindSuggestionPolicy.shouldAsk(text: note, type: .note, isNew: true, preference: .undecided, isAvailable: false))
    #expect(!NoteKindSuggestionPolicy.shouldAsk(text: note, type: .note, isNew: true, preference: .off, isAvailable: true))
    #expect(!NoteKindSuggestionPolicy.shouldAsk(text: note, type: .note, isNew: true, preference: .on, isAvailable: true))
}

/// An eligible iPhone with Apple Intelligence off is told how to turn it on; an iPhone without it is
/// promised nothing; a ready model shows the switch instead of a sentence.
@Test func appleIntelligenceOffIsOfferedOnlyWhereTheIPhoneCanRunIt() {
    #expect(OnDeviceSuggestionsCopy.pending(.notEnabled)?.contains("Réglages") == true)
    #expect(OnDeviceSuggestionsCopy.pending(.downloading) != nil)
    #expect(OnDeviceSuggestionsCopy.pending(.unsupported) == nil)
    #expect(OnDeviceSuggestionsCopy.pending(.ready) == nil)
}

@Test func onlyAKindWithItsOwnFormIsSuggested() {
    #expect(NoteKindSuggestionPolicy.accepted(.injury, from: .note) == .injury)
    #expect(NoteKindSuggestionPolicy.accepted(.travel, from: .preference) == .travel)
    #expect(NoteKindSuggestionPolicy.accepted(.constraint, from: .note) == .constraint)
    #expect(NoteKindSuggestionPolicy.accepted(.preference, from: .note) == nil)
    #expect(NoteKindSuggestionPolicy.accepted(.note, from: .preference) == nil)
    #expect(NoteKindSuggestionPolicy.accepted(nil, from: .note) == nil)
    for kind in NoteKindSuggestionPolicy.offered {
        #expect(!NoteKindSuggestionPolicy.headline(kind).isEmpty)
        #expect(!NoteKindSuggestionPolicy.action(kind).isEmpty)
    }
}

@Test func aReclassifiedNoteKeepsTheAthletesWords() {
    var source = MemoryEntryDraft(type: .note)
    source.note = note
    let moved = MemoryEntryDraft(reclassifying: source, as: .injury)
    #expect(moved.type == .injury)
    #expect(moved.note == note)
    #expect(moved.title.isEmpty)
}

/// Answers what it is told, slowly enough for notes to pile up, and counts what it was asked.
private actor CountingSuggester {
    var asked: [String] = []
    func ask(_ text: String) -> CoachMemoryType? {
        asked.append(text)
        return text.contains("genou") ? .injury : .note
    }
}

private struct SlowSuggester: NoteKindSuggesting {
    let counter = CountingSuggester()
    var modelState: OnDeviceModelState { .ready }
    func prewarm() {}
    func suggestKind(for text: String) async -> CoachMemoryType? {
        try? await Task.sleep(for: .milliseconds(30))
        return await counter.ask(text)
    }
}

@MainActor
@Test func aNoteTypedFastIsReadOnceForItsLatestWords() async {
    let suggester = SlowSuggester()
    let reader = NoteKindReader()
    // Three words typed faster than the model answers.
    reader.read("Douleur ", with: suggester)
    reader.read("Douleur au ", with: suggester)
    reader.read("Douleur au genou ", with: suggester)
    #expect(reader.isReading)
    await reader.settle()
    // Whether or not the first word was already being read, the middle one never is.
    let asked = await suggester.counter.asked
    #expect(asked.last == "Douleur au genou")
    #expect(!asked.contains("Douleur au"))
    #expect(asked.count <= 2)
    #expect(reader.kind == .injury)
    #expect(!reader.isReading)
}

@MainActor
@Test func aNoteAlreadyReadAnswersWithoutTheModel() async {
    let suggester = SlowSuggester()
    let reader = NoteKindReader()
    reader.read("Douleur au genou ", with: suggester)
    await reader.settle()
    // The pause after the finished word asks for the same note: no second reading.
    reader.read("Douleur au genou", with: suggester)
    #expect(!reader.isReading)
    #expect(reader.kind == .injury)
    #expect(await suggester.counter.asked.count == 1)
    reader.clear()
    #expect(reader.kind == nil)
}

@Test func aNoteIsReadAheadEveryCoupleOfWordsNotAtEachOne() {
    #expect(NoteKindReader.isWorthReadingAhead("Douleur au genou ", since: ""))
    #expect(NoteKindReader.isWorthReadingAhead("Douleur au genou droit en descente.", since: "Douleur au genou"))
    // One more word: the pause will read it, not a reading of its own.
    #expect(!NoteKindReader.isWorthReadingAhead("Douleur au genou droit ", since: "Douleur au genou"))
    // A word still being typed is never read ahead.
    #expect(!NoteKindReader.isWorthReadingAhead("Douleur au genou droit en desc", since: ""))
    #expect(!NoteKindReader.isWorthReadingAhead("", since: ""))
}

@MainActor
@Test func theWorkStaysShownBetweenReadingsAndRestsAfterThem() async {
    let suggester = SlowSuggester()
    let reader = NoteKindReader()
    reader.read("Douleur au genou ", with: suggester)
    #expect(reader.showsWork)
    await reader.settle()
    // The reading is over, the light is not: a second reading right after finds it still on.
    #expect(!reader.isReading)
    #expect(reader.showsWork)
    reader.read("Douleur au genou droit en descente ", with: suggester)
    await reader.settle()
    #expect(reader.showsWork)
    try? await Task.sleep(for: NoteKindReader.workHold + .milliseconds(300))
    #expect(!reader.showsWork)
}
