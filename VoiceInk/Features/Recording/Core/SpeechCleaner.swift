import CoreFoundation
import Foundation

/// Repairs what speaking does to a sentence and the transcriber writes down faithfully:
/// false starts (な、何 / 終わっ、終わってる / pro- product), hesitations FillerStripper leaves
/// (なんか、 こう、 ま、), and a period put where the speaker only paused (「実際に、記事を。 書いた」).
///
/// Every rule only deletes or changes punctuation. None picks a different word, so a wrong
/// rule can cost a hedge but never put a word in the speaker's mouth. Soniox has no setting
/// for any of this (checked 2026-12-24).
enum SpeechCleaner {
    static func clean(_ text: String) -> String {
        var result = dropHedges(text)
        result = dropFalseStarts(result)
        result = joinPausePeriods(result)
        result = cleanEnglish(result)
        return tidy(result)
    }

    private static let boundary = #"(?:(?<=^)|(?<=[。、？！?!\n])|(?<=[。、？！?!] ))"#

    // MARK: Hedges

    /// なんか is also "something" (なんかあった), so without a comma it goes only at the start of
    /// a phrase and before a noun-like word, never before the verbs and adjectives it can govern.
    static func dropHedges(_ text: String) -> String {
        var t = text
        t = t.replace(#"なんか、?こう、\s?"#, "")
        t = t.replace(#"(?<!どう)なんか、\s?"#, "")
        t = t.replace(boundary + #"なんか(?=[一-龥ァ-ヶA-Za-z])(?![変言違食他別手一良足])"#, "")
        t = t.replace(boundary + #"(?:こう|ま)、\s?"#, "")
        return t
    }

    // MARK: Japanese false starts

    /// Said twice on purpose, or a connective that happens to share a sound with the next word.
    private static let keepRepeated: Set<String> = [
        "はい", "いや", "うん", "ね", "ねえ", "違う", "もう", "そう", "で", "と", "あ", "え", "さ", "どう", "まだ", "もっと", "だめ", "無理", "分かった", "なるほど", "待って", "すごい", "やばい",
    ]

    /// 「わ、私は」: a fragment standing alone before a comma, then a word that begins with it,
    /// in writing or in sound.
    static func dropFalseStarts(_ text: String) -> String {
        guard let regex = try? NSRegularExpression(
            pattern: boundary + #"([ぁ-んァ-ヶー一-龥]{1,6})、\s?(?=([ぁ-んァ-ヶー一-龥]{1,12}))"#) else { return text }
        // 広告に使、使われる: mid-phrase, only a kanji said twice counts.
        var t = text.replace(#"([一-龥]{1,2})、\s?(?=\1[ぁ-ん])"#, "")
        for _ in 0..<4 {                                       // な、な、何
            let ns = t as NSString
            var cuts: [NSRange] = []
            for m in regex.matches(in: t, range: NSRange(location: 0, length: ns.length)) {
                let fragment = ns.substring(with: m.range(at: 1)), next = ns.substring(with: m.range(at: 2))
                if !keepRepeated.contains(fragment), isFalseStart(fragment, of: next) { cuts.append(m.range) }
            }
            if cuts.isEmpty { break }
            for cut in cuts.reversed() { t = (t as NSString).replacingCharacters(in: cut, with: "") }
        }
        return t
    }

    static func isFalseStart(_ fragment: String, of next: String) -> Bool {
        if next.hasPrefix(fragment) { return true }
        // By sound: only a kana fragment of one or two sounds (じ、人間 / はっ、配信).
        guard fragment.count <= 2, fragment.allSatisfy(isHiragana), let first = next.first, !isHiragana(first)
        else { return false }
        var sound = fragment
        if sound.hasSuffix("っ"), sound.count > 1 { sound.removeLast() }
        guard let reading = reading(next) else { return false }
        return reading.hasPrefix(sound)
    }

    private static func isHiragana(_ c: Character) -> Bool { ("ぁ"..."ん").contains(c) }

    /// Hiragana reading of the first word, from macOS's own Japanese tokenizer.
    static func reading(_ text: String) -> String? {
        let cf = text as CFString
        guard let tokenizer = CFStringTokenizerCreate(
            nil, cf, CFRange(location: 0, length: CFStringGetLength(cf)), kCFStringTokenizerUnitWord,
            Locale(identifier: "ja_JP") as CFLocale)
        else { return nil }
        guard !CFStringTokenizerAdvanceToNextToken(tokenizer).isEmpty,
            let latin = CFStringTokenizerCopyCurrentTokenAttribute(tokenizer, kCFStringTokenizerAttributeLatinTranscription) as? String
        else { return nil }
        return latin.applyingTransform(.latinToHiragana, reverse: false)
    }

    // MARK: Periods at a pause

    /// Adverbs people do end on when they turn a sentence round (「直せよ、本当に。」).
    private static let endsAnyway = #"(?:本当に|ほんとに|絶対に|基本的に|基本的には|原則的に|特に|別に|さすがに|ように|具体的に|とは)$"#
    /// Forms a Japanese sentence cannot end on.
    private static let cannotEnd = #"(?:を|は|に|こう|その|この|みたいなの|によって)$"#
    private static let takesComma = #"(?:は|に|によって)$"#
    /// 「少し長いんだよ、この書き方は。」 is finished: the predicate came first.
    private static let turnedRound = #"(?:(?:[よねのなわぞかろだたるいうむくすつぬぶぐんょ]|って)、[^、]{1,16}|(?:何|なん|だ|の|よ|な|か)(?:これ|それ|あれ|お前|あんた|君|俺|私)は)$"#

    /// Words a Japanese sentence cannot start with (分析される。 ということが起こる).
    private static let cannotStart = #"。[ 　]*(?=(?:ということ|というの|という話|という感じ|という意味|という判断|という結論|とは(?!いえ|いい|言)|とか、|っていう(?:こと|話|の|感じ|か)(?!か)))"#

    static func joinPausePeriods(_ text: String) -> String {
        guard let regex = try? NSRegularExpression(pattern: #"([^。？！?!\n]+)。[ 　]*(?=[^\s。])"#) else { return text }
        let ns = text as NSString
        var out = "", last = 0
        for m in regex.matches(in: text, range: NSRange(location: 0, length: ns.length)) {
            let sentence = ns.substring(with: m.range(at: 1)).trimmingCharacters(in: .whitespaces)
            guard sentence.count > 4, sentence.has(cannotEnd), !sentence.has(endsAnyway),
                sentence.has(#"(?:こう|その|この)$"#) || !sentence.has(turnedRound)
            else { continue }
            let end = m.range(at: 1).location + m.range(at: 1).length
            out += ns.substring(with: NSRange(location: last, length: end - last))
            out += sentence.has(takesComma) ? "、" : ""
            last = m.range.location + m.range.length
        }
        return (out + ns.substring(from: last)).replace(cannotStart, "")
    }

    // MARK: English

    /// Doubled on purpose, or correct English when doubled.
    private static let keepDoubled = "very|really|many|no|bye|had|so|new|now|again|more|much|far|long|well|yes|okay|ha"

    static func cleanEnglish(_ text: String) -> String {
        var t = text
        t = t.replace(#"(?i), (?:like|you know|I mean),(?= )"#, "")
        t = t.replaceMatches(#"(^|[.?!] )(?:[Ll]ike|[Yy]ou know), +([A-Za-z])"#) { $0[1] + $0[2].uppercased() }
        // pro- product, go- going
        t = t.replace(#"(?i)\b([a-z]{1,5})[-—]\s+(?=\1[a-z])"#, "")
        // the, the / I— I / correct the, correct the / we we
        for _ in 0..<2 {
            t = t.replace(#"\b(?!(?:\#(keepDoubled))\b)((?:I|[a-z'])[a-z']*(?: [a-z']+){0,2})(?:, |— ?)\1\b"#, "$1")
            t = t.replace(#"(?i)\b(the|a|an|i|we|you|they|he|she|it|to|of|in|on|my|and|is|this) \1\b"#, "$1")
        }
        // a, articles / the, punctuation
        t = t.replace(#"\ba, (?=a[a-z]+)"#, "")
        t = t.replace(#"\ba, (?=(?:the|an)\b)"#, "")
        t = t.replace(#"\b([Tt]he|a|an|[Mm]y|[Yy]our), (?!(?:like|you|so|okay|i|it|even|and|or|but|uh|um)\b)(?=[a-z])"#, "$1 ")
        // A period after a word that cannot end a sentence.
        t = t.replaceMatches(#"\b(the|a|an|my|your|and|but|or|because|if|into)\. ([A-Z])([a-z]*)"#) { g in
            let word = g[2] + g[3]
            return g[1] + " " + (word.count > 1 && commonStarts.contains(word.lowercased()) ? word.lowercased() : word)
        }
        return t
    }

    private static let commonStarts: Set<String> = [
        "the", "a", "an", "it", "this", "that", "these", "those", "we", "you", "they", "he", "she", "there", "then", "so", "and",
        "but", "or", "if", "when", "what", "how", "why", "where", "data", "my", "your", "our", "in", "on", "at", "to", "for", "with",
    ]

    private static func tidy(_ text: String) -> String {
        var t = text.replace(#"、{2,}"#, "、")
        t = t.replace(#"([。？！?!\n]\s*)、"#, "$1")
        t = t.replace(#"^[、\s]+"#, "")
        t = t.replace(#"、(?=[。？！])"#, "")
        // A breath written as a sentence of its own: ふ。
        t = t.replace(#"(?<=[。？！?!])\s*[ふすしくさたてのまもらりれわ]。"#, "")
        return t.replace(#"(?<=[。？！?!])\s*。"#, "")
    }
}

extension String {
    fileprivate func has(_ pattern: String) -> Bool { range(of: pattern, options: .regularExpression) != nil }

    fileprivate func replace(_ pattern: String, _ template: String) -> String {
        replacingOccurrences(of: pattern, with: template, options: .regularExpression)
    }

    fileprivate func replaceMatches(_ pattern: String, _ body: ([String]) -> String) -> String {
        guard let regex = try? NSRegularExpression(pattern: pattern) else { return self }
        let ns = self as NSString
        var out = "", last = 0
        for m in regex.matches(in: self, range: NSRange(location: 0, length: ns.length)) {
            out += ns.substring(with: NSRange(location: last, length: m.range.location - last))
            out += body((0..<m.numberOfRanges).map { m.range(at: $0).location == NSNotFound ? "" : ns.substring(with: m.range(at: $0)) })
            last = m.range.location + m.range.length
        }
        return out + ns.substring(from: last)
    }
}
