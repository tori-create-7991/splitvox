# splitvox

オンライン会議を **システム音声とマイクの2ファイルに分けて録音**し、両方を端末内で
文字起こしして、**話者ラベル付きの Markdown** を出力する macOS メニューバーアプリ。

録音・文字起こしは端末内で処理します。外部コマンドやWebhookを設定した場合は、その設定に応じてデータが外部へ送信されます。会議にボットは参加しません。

文字起こしは端末内で完結しますが、**端末にモデルが無い言語を選んだ場合のみ**、初回に
Apple からモデルがダウンロードされます（音声は送信されません）。

```markdown
- **[相手]** `00:00:04` 今日はよろしくお願いします
- **[自分]** `00:00:07` よろしくお願いします
```

## なぜ2ファイルに分けるのか

既存の議事録ツールで日本語の話者識別が弱いのは、音声認識の精度が理由ではありません。
**録音の段階で音声が混ざっているから**です。

macOS のシステム音声タップは「スピーカーから出る音すべて」を1本のストリームで返します。
アプリ内蔵の録音を使うツールは、そこにマイクを足した1本の音声を認識器に渡すため、
誰が話したかを声質から推測するしかなくなります。

splitvox は録音の時点で経路を分けます。相手の声はプロセスタップから、自分の声はマイクから、
別々のファイルに書き込みます。**どちらのファイルから来たかで話者が決まる**ので、推測が不要です。

実測（YouTube を再生しながらマイクで発話した20秒の録音）:

```
[相手] ドイツベルギーフランスに囲まれ、面積がですね、神奈川県と同じぐらいの…
[自分] あ、あ、マイクテスト、マイクテスト、…マイクテストをしています。
```

両者が同時に鳴っている状態でも、混入はありませんでした。

## 機能

- **2トラック同時録音** — 会議アプリの出力とマイクを別ファイルへ。両者は1つの集約デバイスに
  載るため単一クロックで駆動され、長時間の会議でも時刻がずれません
- **アプリ単位のキャプチャ** — 通知音や音楽が混入しません。会議アプリだけを指定できます
- **端末内文字起こし** — Apple の SpeechAnalyzer / SpeechTranscriber を使用。日本語対応
- **リアルタイム書き出し** — 録音しながら `transcript.md` が更新されます。停止後の待ち時間は
  ありません。確定した結果だけを書くので、文字が後から書き換わることはありません
- **話者ラベル付き Markdown** — 時系列でマージし、`[自分]` / `[相手]` を付与
- **断片の自動結合** — 認識器が単語の途中で区切った断片を、話者ごとに連結します
- **自動記録** — ヘッドセットを着けて音が鳴り始めると自動で録音を開始します（既定はオフ）
- **ログイン時起動** — 設定から有効にできます
- **音声を送信しない** — 文字起こしは端末内で完結します（モデル未導入の言語を選んだ初回のみ、
  Apple からモデルをダウンロードします）

要約機能はありません。出力された Markdown を任意の AI に貼って使う想定です。

## 動作環境

- **macOS 26 (Tahoe) 以降** — `CATapDescription.bundleIDs` と SpeechAnalyzer が macOS 26 以降のため
- Apple Silicon Mac
- Swift 6.2 以降のツールチェーン（ビルド時）
- `.app` の作成には、macOS 26 以降のSDKを含む完全版Xcodeが必要です（Command Line Toolsのみは不可）

## ビルド & 起動

```bash
git clone https://github.com/tori-create-7991/splitvox.git
cd splitvox
bash scripts/make-app.sh
open Splitvox.app
```

`make-app.sh` は release ビルドの後、必要なリソースも含めた `.app` バンドルを生成して署名します。
配布する際は `Splitvox.app` 全体をコピーしてください。
パッケージのリソースを `Contents/Resources` から読み込めるよう、アプリ作成時は
SwiftPMのXcodeビルド経路を使用します。署名または署名検証に失敗した場合は処理を中止します。

ビルド元のリソースに依存せず設定画面が開けることを確認するには、ビルド後に実行します。
通常の録音アプリは起動せず、別の場所へコピーした `.app` の設定画面を非表示で構築します。
検証用コピーの識別子を変更して設定を分離し、元のアプリの設定が変わらないことも確認します。

```bash
bash scripts/check-packaged-settings.sh
```

### 署名について

生バイナリではなく `.app` バンドルを作るのは、**macOS の権限（TCC）がバンドルIDと
コード署名に紐づく**ためです。アドホック署名だとリビルドのたびにマイク権限がリセットされます。

安定した自己署名証明書があればそれを使います。無い場合は以下で1度だけ作成してください。

1. キーチェーンアクセス → 証明書アシスタント → 証明書を作成
2. 名前: `splitvox Self-Signed`
3. 固有名タイプ: **自己署名ルート**
4. 証明書のタイプ: **コード署名**

別名の証明書を使う場合は環境変数で指定できます。

```bash
SPLITVOX_SIGN_IDENTITY="任意の証明書名" bash scripts/make-app.sh
```

### fork する場合

`Sources/Splitvox/Config.swift` の `bundleIdentifier` を自分の名前空間に変更してください。
同じままだと、**upstream と fork が同一マシンで権限と設定を共有します**（TCC は
バンドルIDと署名の組、`UserDefaults` はバンドルIDで記録するため）。

## 初回セットアップ

1. **権限** — 初回の録音時に「マイク」と「システム音声録音」の許可を求められます。両方許可してください
2. **会議アプリの指定** — 既定で Chrome / Safari / Zoom / LINE / Teams / Slack / Discord を
   対象にしているので、多くの場合は設定不要です。追加が必要なら4通りあります。

   | 方法 | 用途 |
   |---|---|
   | **インストール済み** | `/Applications` を実際に調べて追加。**同梱ヘルパーごと入る**ので確実 |
   | **再生中を検出** | 今音を出しているプロセスを実測して追加 |
   | **プリセット** | Chrome / Zoom / Safari / Teams / Slack / Discord / Webex / Firefox / Edge / Arc / LINE |
   | テキスト欄に直接入力 | 1行に1つバンドルIDを書く |

   **多くのアプリは音声を別プロセスから再生します。** Chrome は
   `com.google.Chrome.helper`、Zoom は `us.zoom.CptHost` などの会議ホスト、LINE は
   `jp.naver.line.mac.LineCall` から音が出ます。本体のバンドルIDだけを指定すると
   **無音が録れます**。ヘルパーのバンドルIDは文書化されておらずアプリのバージョンでも
   変わるため、「インストール済み」か「再生中を検出」で追加するのが確実です。

   これらのヘルパーは**通話や再生が始まるまでプロセスが存在しない**ことがあります。
   そのため実行中でなくても設定に含めておいて構いません（音を出さないアプリは
   無音を足すだけでコストがありません）。
3. **除外するアプリ** — 設定… の「除外するアプリ」に書いたアプリは、**録音の対象から外れ、
   自動記録の合図にもなりません**。前方一致で判定するので `notion.id` と書けば
   `notion.id.helper` も除外されます（通知音を出すのは本体ではなくヘルパーであることが
   多いためです）。大文字小文字は区別しません
4. **マイク** — 設定… の入力デバイスから選択します。既定はシステムの既定デバイスです
5. **文字起こしの言語** — 設定… から選べます（日本語 / English / 中文 / 한국어 ほか）

## 使い方

**⌥⌘R で録音の開始 / 停止**ができます。メニューバーからも操作できます。

1. 会議を開始する
2. **⌥⌘R** を押す（またはメニューバーのアイコン → **録音を開始**）
3. **この時点から `transcript.md` が随時更新されます。** 会議中でも開いて確認できます
4. 会議が終わったら再度 **⌥⌘R**（または **録音を停止**）
5. Finder が開き、`transcript.md` が選択されます

メニューバーのアイコンは状態を表します。

| アイコン | 状態 |
|---|---|
| `waveform` | 待機中 |
| `record.circle.fill`（赤） | 録音中 |
| `waveform.badge.clock` | 文字起こし中 |

ショートカットキーは設定… から変更できます。**メニューバーのアイコンが他のアイコンに
埋もれて見えなくなっても、キー操作なら影響を受けません**（ノッチのある Mac では
アイコンが押し出されて表示されないことがあります）。

### 自動記録

設定… →「会議を検出したら自動で録音する」を有効にすると、**ヘッドセットを着けて音が
鳴り始めた時点で自動的に録音が始まります**。押し忘れがなくなります。

ヘッドセットを着けるのは通話の前に必ず起きる動作で、しかも誰かが話し始める前に
完了しています。どのアプリを会議とみなすかを推測する必要もありません。

開始条件は4つから選び、**有効にしたものをすべて満たしたとき**に開始します。

| 条件 | 内容 |
|---|---|
| 対象アプリが音を出している | 外すと無音でも録り続けます（1時間あたり約1GB） |
| ヘッドセットが有効 | 既定の入力が内蔵マイク以外。仮想デバイスを含みます |
| ヘッドセットが実機である | 有線・Bluetooth・USB のみ。Krisp などの仮想デバイスを除外します |
| マイクが使用中 | 会議アプリがマイクを掴んだとき |

条件を1つも有効にしないと、自動記録は動作しません。

開始まで・停止まで・1回の上限も設定できます（既定は 5秒 / 30秒 / 4時間）。
停止までが短いと、会話が途切れるたびに会議が分割されます。

**上限に達すると停止し、条件が一度途切れるまで再開しません。** 音を出し続けるアプリが
あってもディスクを埋め続けないためです。上限は端末が起動している時間で測るため、
スリープ中は進みません。

有効にする前に、録音せず判定だけを観察できます。

```bash
./Splitvox.app/Contents/MacOS/Splitvox --probe-detect 60
```

出力先（リポジトリ直下の `Splitvox.app` を起動している開発時）:

```
./Recordings/<yyyyMMdd-HHmmss>/
├── me.wav          あなたの声
├── them.wav        会議相手の声
├── transcript.md   話者ラベル付きの書き起こし
└── session.log     診断ログ（録音時の設定と音源の記録）
```

メニューバーの**「録音フォルダを開く」**からいつでも到達できます。

`Splitvox.app` を `/Applications` などへ移した通常利用時は、書込み権限と配布の互換性のため
`~/Library/Application Support/Splitvox/Recordings/` に保存されます。

## ローカルフックとWebhook

設定画面の「ローカルフック」で、名前・有効/無効・イベント・コマンド・タイムアウトを指定し、「保存」を押します。コマンドは複数追加・削除できます。サービス専用のプリセットはありません。「Webhook」では開始時と完了時のURLをそれぞれ設定できます（空欄で無効）。

コマンドは `/bin/zsh -lc` で実行します。既定15秒、1〜3600秒の範囲で設定できます。最大4コマンドを並行実行し、残りは待機します。タイムアウトは実行開始から数え、シェルと同じグループの子プロセスを終了します。コマンド内で常駐化しないでください。Webhookは独立したJSON `POST`（タイムアウト15秒）で、遅いコマンドを待ちません。フックの失敗は録音を止めません。

イベントは、録音が始まった時の `recording_started` と、空でない文字起こしを保存できた時の `recording_stopped` です。ライブ認識・ファイル認識のどちらも同じ完了イベントを1回だけ発火します。文字起こし失敗時・空の場合には完了イベントを送りません。

| コマンド環境変数 | Webhook JSON |
|---|---|
| `SPLITVOX_HOOK_EVENT` | `event` |
| `SPLITVOX_SESSION_DIRECTORY` | `sessionDirectory` |
| `SPLITVOX_RECORDING_STARTED_AT` | `recordingStartedAt` |
| `SPLITVOX_HOOK_OCCURRED_AT` | `occurredAt` |

日時はISO 8601です。次のように複数の外部スクリプトをそれぞれ登録できます。パスの環境変数は必ず引用符で囲んでください。

```sh
# 録音開始時: 自分の通知スクリプト
"$HOME/bin/meeting-started" "$SPLITVOX_RECORDING_STARTED_AT"

# 文字起こし完了時: ローカル保管スクリプト
"$HOME/bin/archive-transcript" "$SPLITVOX_SESSION_DIRECTORY/transcript.md"

# 別の完了時コマンド: 外部連携スクリプト
"$HOME/bin/send-meeting-summary" "$SPLITVOX_SESSION_DIRECTORY"
```

標準入力は閉じ、標準出力・標準エラーは破棄します。`session.log` にはフックID、イベント、開始/終了/タイムアウト、終了コードを記録し、コマンドやその出力は記録しません。設定内のIDとログのUUIDで対応を確認できます。詳しい診断が必要な場合は、スクリプト側で秘密や文字起こしの扱いに配慮してファイルへ保存してください。Webhookはセッションフォルダの絶対パスを外部へ送ります。URLやコマンドに書いた認証情報はUserDefaultsに平文保存されます。

旧録音コマンドは初回に一度だけ汎用エントリーへ移行します。Webhook URLは変わりません。移行後に削除したコマンドは復活しません。設定破損・非対応バージョンではコマンドを停止し、設定画面にエラーを表示します。対応アプリや既知のバックアップで `localHooksConfiguration` を修復してください。

## Notion Meeting Notesを外部コマンドで利用する

Notion送信は、アプリから独立した `splitvox-notion` CLIが担当します。アプリ本体にNotion処理や専用設定は含みません。CLIのソースは [Tools/notion-exporter](Tools/notion-exporter/README.md) にあり、アプリなしでビルド・実行できます。

```sh
# 独立CLIだけをビルド・インストール
bash scripts/install-notion-hook.sh

# 旧アプリが停止した状態で、旧設定・既知のフックを移行する場合
bash scripts/install-notion-hook.sh --migrate
```

既存Notionフックがある場合は、**独立CLIのインストールと移行を先に完了してから新版アプリを起動**してください。移行は元のID・有効状態・引数・タイムアウトを保ち、旧設定をバックアップします。独自に編集された旧コマンドや不正な設定は変更せず停止します。アプリ側の旧Notion用CLI入口は廃止しました。

事前に `ntn login` を実行してください。必要なら `--ntn <絶対パス>` でCLIを指定できます。完了時フックの例（タイムアウトは600秒など）:

```sh
"$HOME/.local/bin/splitvox-notion" \
  --notion-sync "$SPLITVOX_SESSION_DIRECTORY" --write \
  --started-at "$SPLITVOX_RECORDING_STARTED_AT" --window-minutes 10
```

- DB内へ保存するには `--data-source <data-source-UUID> --date-property "Start Date"` を追加します。タイトル列はスキーマから取得し、日時列に録音開始日時を設定します。検索・追記もそのDB内に限定し、DB指定に失敗した場合は停止します。DB行に正式なMeeting Noteがない場合も重複作成せず停止します。
- 開始時刻に近いMeeting Noteが1件ならNotes欄に追記、候補がなければ正式なMeeting Noteを含むページを新規作成します。`--parent-page <UUID>` が空ならワークスペース直下です。
- **複数候補は書き込まずエラーで停止します。** アプリの選択画面はありません。dry-runで候補を確認し、`--note <meeting-note-block-id>` で指定して再実行してください。
- 音声は送りません。文字起こしテキストをNotionへ送ります。Transcript欄への注入やNotion AI要約は行いません。既存Notesを保持し、録音ごとの折りたたみ欄へ追記します。

```sh
# 明示引数でのCLI設定（アプリの設定は読みません）
"$HOME/.local/bin/splitvox-notion" --notion-status

# 書き込みなしで候補を確認
"$HOME/.local/bin/splitvox-notion" --notion-sync /absolute/path/Recordings/20261027-100000

# 対象を明示して保存
"$HOME/.local/bin/splitvox-notion" --notion-sync /absolute/path/Recordings/20261027-100000 \
  --write --note <meeting-note-block-id>
```

`--started-at <ISO8601日時>`、`--ntn <絶対パス>`、`--parent-page <UUID>`、`--window-minutes <1〜120>`、`--data-source <UUID>`、`--date-property <列名>` を指定できます。DB指定と空でない親ページ指定は併用できません。DB指定時は日時列（既定 `Start Date`）の開始時刻が前後の窓に入る行を全ページ検索し、`--note` のDB所属も確認します。DB未指定時の検索は開始の30日前から翌日までに作成されたノートを対象に、録音/カレンダー開始時刻（なければ作成時刻）を照合します。既定は前後10分です。検索上限では日付範囲を分割し、1日でも50件に達すると誤作成を避けて停止します。古いノートや候補が多い場合は `--note` を指定してください。

フック内の独立CLIも同じプロセスグループで実行します。内側のAPIタイムアウトではグループを停止し、未確定の送信を自動で繰り返さないようジャーナルとロックを保持します。

CLIのエラーは録音フォルダの `session.log`、送信状態は `.notion-sync.json` に残ります。タイムアウト時は送信済みの可能性があり、次の実行で先にNotionの内容を照合します。照合できなければ再送を止めます。強制終了で `.notion-sync.lock` が残った場合は、送信処理が動いていないことと送信状態を確認してから、そのロックだけを削除してください。ジャーナルを消しての再実行は二重送信の原因になります。

完了済みジャーナルはDB指定を追加しても再送しません。未完了の送信先は変更せず、旧ジャーナルの未確定作成も照合してから進めます。

新規作成はNotionのMarkdown v2プレビューを利用します。[DB保存の設計](docs/design/notion-database-destination.md)・[独立CLIの設計](docs/design/external-notion-cli.md)・[ローカルフックの設計](docs/design/local-hooks.md)

## 診断コマンド

意図した音声が録れない場合に、どの段階で失敗しているかを切り分けられます。

```bash
# Core Audio に見えているプロセスとインストール済みアプリのバンドルIDを一覧
./Splitvox.app/Contents/MacOS/Splitvox --list-apps

# 音を出しているアプリのバンドルIDを実測する（音を鳴らしながら実行）
swift Tools/audio-process-watch.swift 60

# タップの作成可否・ネゴシエートされた形式・リークの有無
./Splitvox.app/Contents/MacOS/Splitvox --probe-tap

# 集約デバイスのチャンネル構成
./Splitvox.app/Contents/MacOS/Splitvox --probe-aggregate

# 実際に録音して、ファイルごとの秒単位の音量を出す
./Splitvox.app/Contents/MacOS/Splitvox --probe-record 20

# 録音から文字起こしまで通す（停止後に一括で処理）
./Splitvox.app/Contents/MacOS/Splitvox --probe-full 20

# 録音しながら文字起こしする経路を検証する（本番と同じ経路）
./Splitvox.app/Contents/MacOS/Splitvox --probe-live 25

# 自動記録の判定だけを観察する（録音はしない。保存済みの設定をそのまま使う）
./Splitvox.app/Contents/MacOS/Splitvox --probe-detect 60
```

`--probe-live` は各段の件数を出します。`appended` が音声の到着、`yielded` が変換後の
投入、`results` が認識結果です。どこで 0 になるかで原因が一意に決まります。

`them.wav` が無音になる場合は、`audio-process-watch` で「音を出しているのに設定に含まれていない」
バンドルIDを探して設定に追加してください。

## データとプライバシー

| データ | 保存先 | 送信先 | 削除 |
|---|---|---|---|
| 会議の音声 (`me.wav` / `them.wav`) | 開発時: `./Recordings/`、通常時: `~/Library/Application Support/Splitvox/Recordings/` | 既定なし。設定した外部コマンドによる送信先 | 自動削除しません |
| 書き起こし (`transcript.md`) | 同上 | 既定なし。設定した外部コマンドによる送信先 | 自動削除しません |
| 診断ログ (`session.log`) | 同上 | 既定なし。設定した外部コマンドによる送信先 | 自動削除しません |
| 設定（アプリ一覧・除外一覧・入力デバイス・自動記録・言語・コマンド・Webhook） | `UserDefaults` | **なし** | — |

- 録音・文字起こしの処理は端末内で完結します。設定した外部コマンドは音声・文字起こし等を任意の送信先へ送れます。互換Notion CLIは文字起こしのみを送り、Webhookはセッションのメタデータを送ります
- モデルの取得にはネットワークを使用します。端末に無い言語を選ぶと、初回の文字起こし時に Apple から
  モデルがダウンロードされます
- 録音ディレクトリは `0o700`（所有者のみ読み書き可）で作成されますが、**音声とテキストは
  暗号化されていません**。ディスク全体の暗号化（FileVault）の利用を推奨します
- **録音ファイルは自動削除されません。** 会議の音声が蓄積するため、不要になったら
  上記ディレクトリを手動で削除してください
- 録音の対象は設定したバンドルIDのアプリの出力音声と、選択したマイクの入力のみです
- `session.log` には、録音中に音を出していたアプリのバンドルIDが15秒ごとに記録されます
  （音声の内容は含みません）。除外したアプリは記録されません
- **自動記録を有効にすると、操作しなくても録音が始まります。** メニューバーの
  「録音フォルダを開く」から、生成されたものをいつでも確認・削除できます
- 相手への録音の通知は行いません。**録音の可否や告知は利用者の責任で判断してください**

## 制限事項

- **相手側の話者分離は行いません。** 会議相手が複数いても全員が `[相手]` になります。
  「自分 vs 相手」の2分割までです
- **要約しません。** `transcript.md` を任意の AI に渡してください
- **画面表示はありません。** 文字起こしはリアルタイムで `transcript.md` に書かれますが、
  アプリ内に表示するウィンドウはありません。ファイルを開いて見てください
- 固有名詞や英単語の認識精度は完璧ではありません（`GDP` → `GDB` など）
- Teams / Slack / Discord / Webex のバンドルIDは推定値です（Chrome / Safari / Zoom / LINE は
  実機で確認済み）。外れていても「再生中を検出」で実測値を追加できます
- **録音は自動削除されません。** 1時間あたり約1GB 消費するので、不要なセッションは
  「録音フォルダを開く」から手動で削除してください
- **「1回の上限」は自動記録が有効な間だけ効きます。** 録音中に自動記録をオフにすると
  検出が止まるため、その録音は上限を超えても自動では停止しません。手動で停止してください
- 会議相手の音声を、相手に通知せず録音します。**録音の可否と告知は利用者の責任で
  判断してください。** 録音に関する法令は国や地域によって異なります

## 設計メモ

| レイヤー | ファイル | 役割 |
|---|---|---|
| 起動・常駐 | `main.swift` / `AppDelegate.swift` | メニューバー、録音の駆動 |
| 音声取得 | `Core/ProcessTap.swift` | 会議アプリ出力のタップ |
| | `Core/AggregateDevice.swift` | タップとマイクを単一クロックに載せる |
| | `Core/AggregateRecorder.swift` | 2ファイルへの書き分け |
| | `Core/AudioProcessLookup.swift` / `AudioDeviceLookup.swift` | プロセス・デバイスの解決 |
| | `Core/InstalledAppLookup.swift` | インストール済みアプリと同梱ヘルパーの探索 |
| 文字起こし | `Core/LiveTranscriber.swift` | 録音中のストリーミング認識 |
| | `Core/Transcriber.swift` | ファイルからの一括認識（フォールバック） |
| | `Core/TranscriptAccumulator.swift` | 逐次到着する結果の蓄積と重複排除 |
| 整形 | `Core/TranscriptMerger.swift` | 結合・マージ・Markdown 生成 |
| | `Core/CaptureChannelLayout.swift` | チャンネル配置の解決 |
| 状態 | `Core/RecordingSession.swift` | 録音ライフサイクル |
| 自動記録 | `Core/MeetingDetector.swift` | 信号の観測と除外の適用 |
| | `Core/AutoRecordCondition.swift` | 開始条件の組み合わせ |
| | `Core/AutoRecordTiming.swift` | 開始・停止・上限の設定値 |
| | `Core/MeetingTrigger.swift` | 開始・停止のタイミング判定 |
| | `Core/LoginItem.swift` | ログイン時起動の登録 |
| 永続化 | `Storage/RecordingStore.swift` / `PreferenceStore.swift` | 保存先・設定 |
| 診断 | `Diagnostics/` / `Tools/` | 実機での切り分け |

テストは OS に依存しない純粋な型（`TranscriptMerger` / `RecordingSession` /
`CaptureChannelLayout` / 各 Store）に集中させています。音声取得と文字起こしは
`Diagnostics/` のコマンドで実機確認します。

```bash
swift test
```

## ライセンス

[MIT](LICENSE)
