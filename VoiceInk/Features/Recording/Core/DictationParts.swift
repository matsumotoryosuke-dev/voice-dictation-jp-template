import Foundation

/// The text of one dictation that is inserted in parts while recording goes on.
///
/// Each part is pasted on its own, so the parts have to join up the way one paste would
/// have: Japanese runs straight on, English needs a space between two words. Auto Learn
/// also needs everything this dictation inserted, exactly as pasted, so it can follow the
/// whole stretch rather than only the last part.
struct DictationParts {
    /// Everything inserted so far, exactly as pasted.
    private(set) var inserted = ""

    var isEmpty: Bool { inserted.isEmpty }

    /// The text to paste for the next part.
    func pasteText(for part: String, appendingTrailingSpace: Bool) -> String {
        Self.separator(after: inserted, before: part) + part + (appendingTrailingSpace ? " " : "")
    }

    mutating func record(_ pasted: String) {
        inserted += pasted
    }

    /// One space when both sides of the join are in a script written with spaces between
    /// words; nothing when either side is Japanese (or Chinese), or a space is already there.
    static func separator(after inserted: String, before next: String) -> String {
        guard let last = inserted.unicodeScalars.last,
            let first = next.unicodeScalars.first,
            isSpacedScript(last),
            isSpacedScript(first)
        else {
            return ""
        }
        return " "
    }

    /// Latin, Greek, Cyrillic, digits and their punctuation, but not whitespace. Everything
    /// from U+2E80 up is CJK: radicals, kana, kanji, full-width forms, 、 and 。.
    private static func isSpacedScript(_ scalar: Unicode.Scalar) -> Bool {
        scalar.value < 0x2E80 && !CharacterSet.whitespacesAndNewlines.contains(scalar)
    }
}
