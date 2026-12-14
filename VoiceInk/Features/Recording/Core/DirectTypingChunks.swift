import Foundation

/// The text Direct Typing sends, cut into the pieces it posts one key event at a time.
/// Ported from Beingpax/VoiceInk PR #1017 and f648d27 (`DirectTextTyper.unicodeChunks`),
/// moved here so the cutting can be tested without AppKit.
enum DirectTypingChunks {
    /// Several macOS text injectors use this limit: some receivers truncate a longer
    /// Unicode payload on one key event.
    static let chunkSize = 20

    static func normalizedText(_ text: String) -> String {
        text.replacingOccurrences(of: "\r\n", with: "\n")
            .replacingOccurrences(of: "\r", with: "\n")
    }

    /// UTF-16 pieces of at most `chunkSize` units. A line break becomes a lone CR piece and a
    /// tab a lone tab piece, because macOS can drop a payload that starts with either. Returns
    /// nil when the text holds another control character, which an editor could treat as a
    /// command.
    static func chunks(for text: String) -> [[UInt16]]? {
        var chunks: [[UInt16]] = []
        var buffer: [UInt16] = []
        buffer.reserveCapacity(chunkSize)

        for scalar in normalizedText(text).unicodeScalars {
            let value = scalar.value
            if (value < 0x20 || (0x7F...0x9F).contains(value)), value != 0x09, value != 0x0A {
                return nil
            }

            if value == 0x0A || value == 0x09 {
                if !buffer.isEmpty {
                    chunks.append(buffer)
                    buffer.removeAll(keepingCapacity: true)
                }
                chunks.append([value == 0x0A ? 0x0D : 0x09])
                continue
            }

            // A scalar is one or two UTF-16 units; its surrogate pair never splits.
            let units = Array(String(scalar).utf16)
            if buffer.count + units.count > chunkSize {
                chunks.append(buffer)
                buffer.removeAll(keepingCapacity: true)
            }
            buffer.append(contentsOf: units)
        }
        if !buffer.isEmpty { chunks.append(buffer) }
        return chunks
    }
}
