import Testing
@testable import RecordingCore

// Boss-written, 2026-12-12. Direct Typing posts text 20 UTF-16 units per key event; a split
// surrogate pair or a stray control character would put garbage or a command in the field.

private func text(of chunks: [[UInt16]]) -> String {
    String(decoding: chunks.flatMap { $0 }, as: UTF16.self)
}

@Test func noPieceIsLongerThanTwentyUnits() throws {
    let japanese = "日本語と English が混ざった、かなり長い一文をそのまま打ち込めるか確かめる。"
    let chunks = try #require(DirectTypingChunks.chunks(for: japanese))
    #expect(chunks.allSatisfy { $0.count <= DirectTypingChunks.chunkSize })
    #expect(text(of: chunks) == japanese)
}

@Test func anEmojiIsNeverSplitBetweenPieces() throws {
    // 19 units, then an emoji of two units: the emoji must start the next piece whole.
    let input = String(repeating: "あ", count: 19) + "😀" + "い"
    let chunks = try #require(DirectTypingChunks.chunks(for: input))
    #expect(chunks.count == 2)
    #expect(chunks[0].count == 19)
    #expect(text(of: [chunks[1]]) == "😀い")
    #expect(text(of: chunks) == input)
}

@Test func lineBreaksBecomeOneCarriageReturnPieceEach() throws {
    let chunks = try #require(DirectTypingChunks.chunks(for: "一行目\r\n二行目\n三行目"))
    #expect(chunks == [Array("一行目".utf16), [0x0D], Array("二行目".utf16), [0x0D], Array("三行目".utf16)])
}

@Test func aTabStandsAlone() throws {
    let chunks = try #require(DirectTypingChunks.chunks(for: "A\tB"))
    #expect(chunks == [[0x41], [0x09], [0x42]])
}

@Test func otherControlCharactersRefuseTheWholeText() {
    #expect(DirectTypingChunks.chunks(for: "ok\u{1B}[2J") == nil)
    #expect(DirectTypingChunks.chunks(for: "ok\u{7F}") == nil)
}

@Test func emptyTextGivesNoPieces() throws {
    #expect(try #require(DirectTypingChunks.chunks(for: "")).isEmpty)
}
