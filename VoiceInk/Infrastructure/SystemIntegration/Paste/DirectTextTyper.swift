import AppKit
import ApplicationServices

/// Sends text, rather than keyboard-layout-dependent shortcuts. Posting events does not
/// establish that the receiving editor accepted them. Ported from Beingpax/VoiceInk PR #1017
/// and f648d27; the cutting into pieces lives in `DirectTypingChunks`.
@MainActor
enum DirectTextTyper {
    enum Result {
        case posted
        case notPosted
        case partiallyPosted
    }

    private static let interChunkDelayNanoseconds: UInt64 = 10_000_000

    static func normalizedText(_ text: String) -> String {
        DirectTypingChunks.normalizedText(text)
    }

    static func type(_ text: String) async -> Result {
        guard AXIsProcessTrusted(), let chunks = DirectTypingChunks.chunks(for: text), !chunks.isEmpty,
            let source = CGEventSource(stateID: .privateState)
        else { return .notPosted }

        var postedChunks = 0
        for chunk in chunks {
            guard !Task.isCancelled,
                let down = CGEvent(keyboardEventSource: source, virtualKey: 0x31, keyDown: true),
                let up = CGEvent(keyboardEventSource: source, virtualKey: 0x31, keyDown: false)
            else { return postedChunks == 0 ? .notPosted : .partiallyPosted }

            // A line break rather than a new paragraph in rich editors: still a Unicode
            // payload on the neutral key, not Return.
            down.flags = chunk == [0x0D] ? .maskShift : []
            up.flags = []
            chunk.withUnsafeBufferPointer { buffer in
                down.keyboardSetUnicodeString(stringLength: buffer.count, unicodeString: buffer.baseAddress)
            }
            down.post(tap: .cghidEventTap)
            up.post(tap: .cghidEventTap)
            postedChunks += 1

            if postedChunks < chunks.count {
                do {
                    try await Task.sleep(nanoseconds: interChunkDelayNanoseconds)
                } catch {
                    return .partiallyPosted
                }
            }
        }
        return .posted
    }
}
