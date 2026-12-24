# Hanasu（話す）

> **このテンプレートの更新は `v2.21-jp.8`（2026年12月）で終わりです。** 更新を終える方針は変わりませんが、`v2.21-jp.7` には、言い直しや言いよどみがそのまま文字になる、話の途中で間を置くと「。」が入る、同じ文章が2回貼り付けられることがある、という不具合が残っていました。放っておけない内容だったので、最後にこの版で直しました。今後の修正や機能追加はありません。使い続ける場合は、テンプレートやフォークとして使い、ご自身で更新してください。すでに Hanasu を作った方は、`v2.21-jp.8` で作り直すと直ります。`v2.21-jp.6` 以前の版は、2027年1月15日から Soniox につながらなくなります。
>
> **This template is no longer maintained; `v2.21-jp.8` (December 2026) is the final release.** It fixes problems left in `v2.21-jp.7`: stammers and hesitations reaching the text, periods inserted where the speaker only paused, and text sometimes pasted twice. No further updates are planned. Use it as a template or fork it and maintain your own copy. Builds from `v2.21-jp.6` or earlier stop connecting to Soniox on January 15, 2027.

日本語と英語が混ざった話し方でも、そのまま文字にできる macOS 用の音声入力アプリ「Hanasu」のテンプレートです。オープンソースの音声入力アプリ [VoiceInk](https://github.com/Beingpax/VoiceInk)（作者 Beingpax、GPL-3.0）をもとに、次の変更を加えています。

名前は、キーを押して**話す**、**離す**と文字になる、という使い方から。アイコンの声の棒は、横に寝かせた**ナス**の形をしています（葉＋ナス）。

> Hanasu is a template for a macOS push-to-talk dictation app that handles Japanese and English mixed in one sentence. It is a modified version of [VoiceInk](https://github.com/Beingpax/VoiceInk) by Beingpax, licensed under GPL-3.0. English summary at the end.

**Hanasu は VoiceInk の公式版ではなく、別の名前の改変版です。** VoiceInk の作者は、ビルド済みのアプリを有料で配布しています。開発を支援したい方は [tryvoiceink.com](https://tryvoiceink.com) をご覧ください。

---

## 何が違うか

| 追加・変更したこと | 何のためか |
|---|---|
| **名前とアイコンを Hanasu に** | VoiceInk の名前とアイコンは原作者のものなので、アプリの表示名・アイコン・画面の文言を Hanasu に変えました。有料版（Pro）の画面と、本家のお知らせ配信も外しています。 |
| **Soniox のリアルタイム認識を前提にした設定** | 日本語の文中に英単語が入る話し方を、もっとも正確に文字にできたのが Soniox（検証時は `stt-rt-v5`、今は後継の `stt-rt-v6`）でした。キーを離してから約0.1秒で確定します。 |
| **クラウドが失敗したらローカルの Whisper に切り替える** | ネット切断・キーの拒否・空の返答のときは、端末内の Whisper で文字にし、切り替えたことを画面に出します。 |
| **右 Command キーの誤作動を防ぐ** | 右 Command を他のキーやクリックと一緒に押したときに、録音が始まってしまう不具合を防ぎます。 |
| **録音中に右 Option で、そこまでを入力** | 録音を止めずに、そこまで話した分だけを先に入力します。録音はそのまま続き、止めたときは残りだけを入力します。 |
| **貼り付けの安定化と、失敗したときの通知**（本家 VoiceInk から取り込み） | 貼り付けを1件ずつ行い、相手のアプリが文字を受け取らなかったときは「Copied to clipboard」と出して、文字をクリップボードに残します。手で ⌘V を押せば入ります。 |
| **Direct Typing**（本家から取り込み） | クリップボードを使わずに文字を打ち込む貼り付け方法を、Settings で選べます。既定は従来の ⌘V です。 |
| **口述中は画面をスリープさせない**（本家から取り込み） | 長く話している間に画面が暗くならないようにします。 |
| **日本語のフィラー除去** | 「えっと」「えー」「うーん」「あのー」などを消します。「まあ」は文頭か読点の前で消し、「あの」「その」は読点の前だけで消します。「あの件」「その件」は残ります。 |
| **言い直しと、途中の「。」を直す** | 「な、何」「the, the」のような言い直しと、「なんか、」「こう、」「ま、」「like,」などの言いよどみを消します。話の途中で間を置いただけで入った「。」は、前後をつなげます。消すか句読点を変えるだけで、別の言葉に置き換えることはありません。同じ読みの漢字の間違いは直りません。 |
| **辞書の自動学習を日本語と Electron アプリで動くように修正** | 貼り付けた後に手で直した語を拾い、ローカル AI（Ollama）が辞書に入れるか判定します。Claude・Notion・Obsidian・Slack など Electron 製のアプリでも拾えるようにし、チャット欄で送信した後でも直した内容が消えないようにしました。AI が却下した修正も一覧にチェックなしで出るので、最終判断は自分でできます。AI が判定を返さなかった修正は、却下扱いにせず見直し待ちに戻し、警告を出します。 |
| **共有語彙ファイル** | `~/.config/dictation/vocabulary.json` を辞書と双方向で同期します。他のツールからも同じ語彙を使えます。 |
| **口述ごとの記録** | `~/.config/dictation/dictation-log.jsonl` に、口述の長さ・音量・どの経路で文字になったか・かかった秒数を1行ずつ残します（本文は残しません）。 |
| **Soniox の利用額をダッシュボードに表示** | Soniox の利用 API から、今月と先月の請求額を表示します。 |
| **自己署名の証明書でビルドを固定** | ビルドし直すたびに macOS のアクセシビリティ・マイク権限が外れる問題を避けます。 |
| **自動アップデートを止める** | 本家の自動アップデートは公式版の VoiceInk を入れるので、このテンプレートの変更がすべて消えてしまいます。そのため、Hanasu では自動アップデートを止め、「Check for Updates」も表示しません。本家の新しい変更を取り込むときは、このテンプレートの変更を新しい本家に移植してからビルドします。 |

変更したファイルの一覧は [NOTICE.md](NOTICE.md)、設計の詳細は [docs/TECHNICAL_SPEC.md](docs/TECHNICAL_SPEC.md) にあります。

## 版

- **このリリース**：タグ `v2.21-jp.8`。版を固定したいときは、このタグを指定して取得してください。`main` ブランチは後から変わることがあります。

  ```bash
  git clone --branch v2.21-jp.8 https://github.com/matsumotoryosuke-dev/voice-dictation-jp-template.git
  ```

- **元にした本家**：Beingpax/VoiceInk のコミット `c09cc1f`（2026-10-01。アプリの表示上の版は 2.21）
- **このリポジトリの最初のコミット `d04a88f`** は、その本家をそのまま取り込んだものです。`git diff d04a88f v2.21-jp.8` で、このテンプレートの変更をすべて見られます。
- GitHub の「Use this template」で作ったリポジトリには、この履歴とタグは引き継がれません。

## 必要なもの

- macOS 15（Sequoia）以降。macOS 15 に対応していない Mac（たとえば 2015 年の Mac）では使えません（動作確認は Apple Silicon の Mac のみ。Intel の Mac では未確認）
- Xcode（App Store から。インストール後に一度起動して利用規約に同意）
- 空き容量：ビルドに約 3.5GB、ローカルの Whisper モデルを使うならさらに約 1.7GB
- 任意：[Soniox](https://soniox.com) の API キー（従量課金。リアルタイム認識は1時間あたり約 $0.12）
- 任意：辞書の自動学習を使うなら [Ollama](https://ollama.com) と、約 10GB のメモリを使う 12B クラスのモデル

## ビルド

```bash
make local
```

できあがったアプリは `~/Downloads/Hanasu.app` に置かれます。`/Applications` に移してから開いてください。

ビルドが「missing Metal Toolchain」で止まったときは、Xcode の追加部品をダウンロードしてから、もう一度 `make local` を実行してください（Xcode 27.1 では約 840MB）。

```bash
xcodebuild -downloadComponent MetalToolchain
```

**権限が毎回外れないようにする（推奨）**：キーチェーンアクセスで「証明書アシスタント → 証明書を作成」を開き、名前を `Hanasu Local`、種類を「コード署名」にして自己署名証明書を作ってください。`make local` はこの証明書を見つけると、自動でビルドに署名します。署名しないビルドでは、ビルドし直すたびにアクセシビリティとマイクの許可を入れ直す必要があります。

テストは Xcode なしでも動きます。

```bash
make test-core
```

## 最初の設定

1. システム設定 → プライバシーとセキュリティで、Hanasu に「マイク」「アクセシビリティ」を許可する
2. Hanasu の Settings → AI Models → Cloud で Soniox の API キーを入れ、「Soniox V6」を選ぶ
3. ローカルの代替として、Whisper large-v3-turbo を Hanasu 内でダウンロードする
4. Shortcuts で右 Command・Hybrid（押して切り替え、長押しで押している間だけ録音）を選ぶ
5. macOS 標準の音声入力のショートカットは、二重に反応しないようにオフにする
6. Dictionary に、自分がよく使う固有名詞を入れる。誤認識されやすい語は Word Replacements にも入れる

## ライセンス

GPL-3.0。元の VoiceInk と同じライセンスです。改変したファイルの一覧は [NOTICE.md](NOTICE.md) にあります。詳細は [LICENSE](LICENSE)、元の README は [docs/UPSTREAM-README.md](docs/UPSTREAM-README.md) にあります。VoiceInk の名前とアイコンは原作者のものなので、このテンプレートでは使っていません。

---

## English summary

Hanasu is a modified [VoiceInk](https://github.com/Beingpax/VoiceInk) by Beingpax (GPL-3.0), renamed and tuned for speakers who mix Japanese and English inside one sentence:

- Soniox real-time (`stt-rt-v6`) as the primary engine, with your vocabulary sent as context
- Cloud-to-local fallback to on-device Whisper when the network, the key or the answer fails, announced on screen
- Right-Command hybrid shortcut that no longer fires when combined with other keys or a click
- Right Option while recording inserts what has been said so far and keeps recording; the stop inserts only the rest
- From upstream VoiceInk: one paste at a time with more time for focus, a "Copied to clipboard" notice that leaves the text on the clipboard when the app never takes the paste, Direct Typing as an optional paste method, and the display kept awake while recording
- Japanese filler removal that leaves real words intact
- Speech clean-up that removes false starts and hedges and joins Japanese sentences split at a pause; it only deletes or changes punctuation
- Auto Learn that actually captures hand corrections in Electron apps and in chat boxes, segments Japanese correctly, survives a slow local reviewer, and shows the reviewer's rejections for you to override
- A shared vocabulary file with two-way sync, a per-dictation journal (no text), and Soniox spend on the dashboard
- Self-signed signing so rebuilds keep macOS permissions
- No self-update, because upstream's updater would install the official app over this one; no paid tier, no upstream announcements

This release is tagged `v2.21-jp.8` and is based on upstream commit `c09cc1f` (2026-10-01); this repository's first commit `d04a88f` holds that upstream unchanged. Requires macOS 15 (Sequoia) or later; tested on Apple Silicon only. Build with `make local`; test with `make test-core`. This is not an official VoiceInk release; the VoiceInk name and icon belong to its author and are not used here.
