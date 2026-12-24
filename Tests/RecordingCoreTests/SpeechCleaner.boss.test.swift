import Testing
@testable import RecordingCore

// Boss-written, 2026-12-24. Stammers reached the pasted text, and a pause in mid-sentence got a
// period. The rough sentences have the shapes real dictation showed; the kept ones are ways a
// naive rule eats a sentence.

@Test func aFalseStartGoesAndTheWordStays() {
    #expect(SpeechCleaner.clean("な、何この資料？ な、何を先に直すの？") == "何この資料？ 何を先に直すの？")
    #expect(SpeechCleaner.clean("だから、な、何が必要なの。") == "だから、何が必要なの。")
    #expect(SpeechCleaner.clean("わ、私は9時まで開けると言った。") == "私は9時まで開けると言った。")
    #expect(SpeechCleaner.clean("じ、自分、仕事を終わらせた。") == "自分、仕事を終わらせた。")
    #expect(SpeechCleaner.clean("もう、終わっ、終わってると聞いた。") == "もう、終わってると聞いた。")
    #expect(SpeechCleaner.clean("どれくらい、数、数字が入るの。") == "どれくらい、数字が入るの。")
    #expect(SpeechCleaner.clean("はっ、配信パッケージ見せて。") == "配信パッケージ見せて。")
}

@Test func wordsThatOnlyLookLikeFalseStartsStay() {
    for kept in ["で、できるようになった。", "はい、はい。", "違う、違う。", "ね、ねえ、聞いて。", "と、東京で言われた。", "記事、動画、台本を直す。",
                 "いや、今の話じゃない。", "分かった、分かった。"] {
        #expect(SpeechCleaner.clean(kept) == kept)
    }
}

@Test func hedgesGoButSomethingStays() {
    #expect(SpeechCleaner.clean("メモに残しても意味ないけど、なんか、こう、スキルレベルで直して。") == "メモに残しても意味ないけど、スキルレベルで直して。")
    #expect(SpeechCleaner.clean("ま、使い方とはいえ、こう、つながりができる。") == "使い方とはいえ、つながりができる。")
    #expect(SpeechCleaner.clean("なんか文章のクオリティも測ってた。") == "文章のクオリティも測ってた。")
    for kept in ["なんかあった？", "なんか変だよ。", "なんか違う。", "どうなんか、知らない。", "こういう書き方。", "こうすればいい。"] {
        #expect(SpeechCleaner.clean(kept) == kept)
    }
}

@Test func aPeriodAtAPauseIsJoined() {
    #expect(SpeechCleaner.clean("例えばさ、よくできているのは。 とか、そういう言い方。") == "例えばさ、よくできているのは、とか、そういう言い方。")
    #expect(SpeechCleaner.clean("AIをワークフローを。 どこまで任せるか。") == "AIをワークフローをどこまで任せるか。")
    #expect(SpeechCleaner.clean("かなり批判的な、こう。 起こす相手がいる。") == "かなり批判的な、こう起こす相手がいる。")
}

@Test func aFinishedSentenceKeepsItsPeriod() {
    for kept in ["少し長いんだよ、この書き方は。 直して。", "何なのこれは。 説明して。", "そこを更新するように。 あと一つ。", "直せよ、本当に。 頼む。",
                 "1回走らせてください、同じ処理を。 お願い。", "分かりやすく書いて。 次。", "精度が高いから。 それで決めた。", "彼は来たという。 次の章。",
                 "公開を許可する。 以上。", "最後はこれを。"] {
        #expect(SpeechCleaner.clean(kept) == kept)
    }
}

@Test func englishStammersAndFillersGo() {
    #expect(SpeechCleaner.clean("I think, like, we we cut the branch.") == "I think we cut the branch.")
    #expect(SpeechCleaner.clean("the, punctuation is inserted") == "the punctuation is inserted")
    #expect(SpeechCleaner.clean("Did you upload those a, articles?") == "Did you upload those articles?")
    #expect(SpeechCleaner.clean("if I pa- pause longer") == "if I pause longer")
    #expect(SpeechCleaner.clean("And then, and then it is, it is my turn.") == "And then, and then it is my turn.")
    #expect(SpeechCleaner.clean("Like, you should not change it.") == "You should not change it.")
    #expect(SpeechCleaner.clean("I want the. Next version") == "I want the Next version")
}

@Test func ordinaryEnglishStays() {
    for kept in ["I like it, and you know why.", "It was very, very good.", "No, no, stop.", "She had had enough.", "Mode A, B and C.",
                 "What is it for. Then we go.", "a well-known, state-of-the-art tool", "Claude, Claude Code and Codex"] {
        #expect(SpeechCleaner.clean(kept) == kept)
    }
}

@Test func cleaningTwiceChangesNothingMore() {
    let rough = "な、な、何を、なんか、こう、記事を。 ま、直すって、like, the, thing."
    #expect(SpeechCleaner.clean(SpeechCleaner.clean(rough)) == SpeechCleaner.clean(rough))
}

// The first Japanese dictations with the clean-up installed (2026-12-24) still showed these.
@Test func whatTheFirstRealDictationsStillShowed() {
    #expect(SpeechCleaner.clean("データが広告に使、使われるということは大きい。") == "データが広告に使われるということは大きい。")
    #expect(SpeechCleaner.clean("データも売却されて分析される。 ということが普通に起こりうる。") == "データも売却されて分析されるということが普通に起こりうる。")
    #expect(SpeechCleaner.clean("ふざけるな。 ふ。 とりあえず回して。") == "ふざけるな。 とりあえず回して。")
    for kept in ["決まった。 とはいえ、まだ早い。", "動画、画像、音声を出す。", "東京、大阪で開く。", "本当？ え。 知らなかった。", "終わった。 というわけで次。"] {
        #expect(SpeechCleaner.clean(kept) == kept)
    }
}
