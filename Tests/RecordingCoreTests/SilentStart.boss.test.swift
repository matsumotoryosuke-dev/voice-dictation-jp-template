import Foundation
import Testing
@testable import RecordingCore

// Boss-written, 2026-12-16. A Right Option part is inserted while the WAV is still being
// written, so the silent start must be read from a file whose header may say "0 bytes".

private func wav(silenceSeconds: Double, toneSeconds: Double, headerDataSize: UInt32? = nil) -> Data {
    let rate = 16000
    var samples: [Int16] = Array(repeating: 0, count: Int(silenceSeconds * Double(rate)))
    for i in 0..<Int(toneSeconds * Double(rate)) {
        samples.append(Int16(8000 * sin(2 * Double.pi * 440 * Double(i) / Double(rate))))
    }
    var pcm = Data(); for s in samples { pcm.append(contentsOf: withUnsafeBytes(of: s.littleEndian, Array.init)) }
    func le32(_ v: UInt32) -> [UInt8] { withUnsafeBytes(of: v.littleEndian, Array.init) }
    func le16(_ v: UInt16) -> [UInt8] { withUnsafeBytes(of: v.littleEndian, Array.init) }
    var d = Data("RIFF".utf8); d.append(contentsOf: le32(UInt32(36 + pcm.count))); d.append(Data("WAVE".utf8))
    d.append(Data("fmt ".utf8)); d.append(contentsOf: le32(16)); d.append(contentsOf: le16(1)); d.append(contentsOf: le16(1))
    d.append(contentsOf: le32(16000)); d.append(contentsOf: le32(32000)); d.append(contentsOf: le16(2)); d.append(contentsOf: le16(16))
    d.append(Data("data".utf8)); d.append(contentsOf: le32(headerDataSize ?? UInt32(pcm.count))); d.append(pcm)
    return d
}

@Test func silenceBeforeTheFirstSoundIsMeasured() throws {
    let seconds = try #require(SilentStart.seconds(wav: wav(silenceSeconds: 2.0, toneSeconds: 1.0)))
    #expect(abs(seconds - 2.0) <= 0.05)
}

@Test func aFileStillBeingWrittenIsReadAnyway() throws {
    // The recorder has not updated the header yet: it still says 0 bytes of audio.
    let seconds = try #require(SilentStart.seconds(wav: wav(silenceSeconds: 1.5, toneSeconds: 0.5, headerDataSize: 0)))
    #expect(abs(seconds - 1.5) <= 0.05)
}

@Test func aPromptStartIsShort() throws {
    let seconds = try #require(SilentStart.seconds(wav: wav(silenceSeconds: 0.0, toneSeconds: 1.0)))
    #expect(seconds <= 0.2)
}

@Test func notAWavGivesNothing() {
    #expect(SilentStart.seconds(wav: Data("hello".utf8)) == nil)
}
