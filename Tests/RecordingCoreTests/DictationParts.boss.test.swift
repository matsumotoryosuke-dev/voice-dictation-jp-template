import Testing
@testable import RecordingCore

// Boss-written, 2026-11-03. Rio asked to insert what he has dictated so far and keep
// talking. The parts are pasted one by one, so they must join up as one paste would.

@Test func japanesePartsRunStraightOn() {
    #expect(DictationParts.separator(after: "打ち合わせは明日です。", before: "資料は") == "")
    #expect(DictationParts.separator(after: "B-roll は", before: "Remotion で作る") == "")
    #expect(DictationParts.separator(after: "まずは", before: "Claude Code に") == "")
    #expect(DictationParts.separator(after: "I wrote it in Remotion", before: "で作った") == "")
}

@Test func englishPartsGetOneSpace() {
    #expect(DictationParts.separator(after: "This is the first part.", before: "And this") == " ")
    #expect(DictationParts.separator(after: "launchd", before: "plist") == " ")
    #expect(DictationParts.separator(after: "version 2", before: "ships") == " ")
}

@Test func noSecondSpaceWhenOneIsAlreadyThere() {
    #expect(DictationParts.separator(after: "First part. ", before: "Second") == "")
    #expect(DictationParts.separator(after: "First part.", before: " Second") == "")
    #expect(DictationParts.separator(after: "First line\n", before: "Second") == "")
}

@Test func theFirstPartGetsNoSeparator() {
    #expect(DictationParts.separator(after: "", before: "Hello") == "")
    #expect(DictationParts.separator(after: "Hello", before: "") == "")
}

@Test func insertedTextIsExactlyWhatWasPasted() {
    var parts = DictationParts()

    let first = parts.pasteText(for: "Okay, first.", appendingTrailingSpace: false)
    parts.record(first)
    let second = parts.pasteText(for: "Second part", appendingTrailingSpace: false)
    parts.record(second)
    let third = parts.pasteText(for: "は日本語。", appendingTrailingSpace: false)
    parts.record(third)

    #expect(first == "Okay, first.")
    #expect(second == " Second part")
    #expect(third == "は日本語。")
    #expect(parts.inserted == "Okay, first. Second partは日本語。")
}

@Test func theTrailingSpaceSettingStillApplies() {
    var parts = DictationParts()

    let first = parts.pasteText(for: "One.", appendingTrailingSpace: true)
    parts.record(first)
    let second = parts.pasteText(for: "Two.", appendingTrailingSpace: true)
    parts.record(second)

    // The trailing space of the first part is the gap; no second one is added.
    #expect(first == "One. ")
    #expect(second == "Two. ")
    #expect(parts.inserted == "One. Two. ")
}
