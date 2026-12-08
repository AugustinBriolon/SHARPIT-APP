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
}

@Test func theConsentIsAskedOnceAndOnlyWhereTheModelRuns() {
    #expect(NoteKindSuggestionPolicy.shouldAsk(text: note, type: .note, isNew: true, preference: .undecided, isAvailable: true))
    #expect(!NoteKindSuggestionPolicy.shouldAsk(text: note, type: .note, isNew: true, preference: .undecided, isAvailable: false))
    #expect(!NoteKindSuggestionPolicy.shouldAsk(text: note, type: .note, isNew: true, preference: .off, isAvailable: true))
    #expect(!NoteKindSuggestionPolicy.shouldAsk(text: note, type: .note, isNew: true, preference: .on, isAvailable: true))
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
