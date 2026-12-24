import Foundation

/// Seconds of silence before the first sound in a 16-bit mono WAV that may still be being
/// written. Same rule as the stop path's file reader: 50 ms windows, the first 0.15 s skipped
/// (the key's own click), the first window louder than -45 dBFS ends the silence. Reads the
/// samples after the `data` chunk header directly, because a WAV still being recorded can
/// carry a size of zero in its header and then reads as empty.
enum SilentStart {
    static let loudDecibels = -45.0

    static func seconds(wav data: Data, sampleRate: Double = 16000) -> Double? {
        guard let start = dataChunkStart(in: data) else { return nil }
        let count = (data.count - start) / 2
        guard count > 0 else { return nil }
        let window = max(1, Int(sampleRate / 20))
        return data.withUnsafeBytes { raw -> Double in
            func sample(_ i: Int) -> Double {
                let low = UInt16(raw[start + 2 * i]), high = UInt16(raw[start + 2 * i + 1])
                return Double(Int16(bitPattern: low | high << 8)) / 32768.0
            }
            var first = window * 3
            while first + window <= count {
                var sum = 0.0
                for i in first..<(first + window) { let s = sample(i); sum += s * s }
                let rms = (sum / Double(window)).squareRoot()
                if (rms > 0 ? 20 * log10(rms) : -100) > loudDecibels { return Double(first) / sampleRate }
                first += window
            }
            return Double(count) / sampleRate
        }
    }

    /// Offset of the first sample: the byte after the `data` chunk's 8-byte header.
    private static func dataChunkStart(in data: Data) -> Int? {
        guard data.count >= 12, data.prefix(4) == Data("RIFF".utf8), data[8..<12] == Data("WAVE".utf8) else { return nil }
        var offset = 12
        while offset + 8 <= data.count {
            let id = data[offset..<(offset + 4)]
            let size = data[(offset + 4)..<(offset + 8)].enumerated()
                .reduce(0) { $0 | Int($1.element) << (8 * $1.offset) }
            if id == Data("data".utf8) { return offset + 8 }
            offset += 8 + size + (size & 1)
        }
        return nil
    }
}
