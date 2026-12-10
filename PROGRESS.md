# PROGRESS

最終更新: 2026-12-10

## 完了
- ccx 本体（main / withfox の 2 アカウント構成、設定・会話履歴・memory は共有）
- withfox ログイン済み（キーチェーン項目 `Claude Code-credentials-16317cc0`、main とは別）
  - 再ログイン手順: `BROWSER=<Chrome の WithFox プロファイルで開くスクリプト> ccx withfox auth login --email <メール>`
- `/switch [name]`: 本物の claude で main → withfox の切替を確認済み（同一セッションが再開し、`claude auth status` が withfox を示した）
- メニューバーアプリ ClaudeSwitcher を /Applications に導入。実機で withfox → main の切替を確認済み（同一セッションが再開し、`claude auth status` が main を示した）
- ccx・switch.md を本リポジトリへ移し、元の場所はシンボリックリンク化
- メニューバー: 前面タブで Claude が動いていなくても、最後に検出したアカウント名（未検出時は main）を表示し続けるよう変更（UserDefaults `lastKnownAccount`）

- 11/19 不安定さの修正（実機テスト済み・e776a71 でコミット済み）
  - 切替対象をメニューを開いた時点のタブに固定（`tab-switch --tty`）。以前は実行時点の前面タブを対象にしており、別タブが切り替わることがあった
  - 直接起動した claude の切替が常に失敗していた不具合を修正（zsh の関数内 `$0` が関数名になり、開き直し処理が起動していなかった → `SELF` に変更）
  - 開き直し時、claude の終了を確認できない場合は入力欄へ打ち込まず中止して通知（待機 5 秒 → 15 秒）
  - 起動中・信頼確認中は「確認中…」と表示（以前は最後のアカウント名が出てズレていた）

- 12/9 使いにくさの改善（e776a71 でコミット済み）
  - ~ で起動すると ~/work に移って起動（~ の信頼は保存されず、切替のたびに確認が出て、初期選択「No, exit」で終了→失敗に見えていた）。memory は ~/.claude/projects/-Users-endo-work/memory → -Users-endo/memory のシンボリックリンクで共有、settings.json の permissions.additionalDirectories に /Users/endo を追加（変更前は ~/.claude/settings.json.bak-20261209）。~ からの起動で cwd=~/work・memory 読込を確認済み
  - ステータスラインにアカウント名を表示（bin/ccx-statusline → ~/.local/bin、settings.json の statusLine）
  - メニューバー: Terminal が前面の間は 1 秒ごと、アプリ切替時にも即確認（それ以外は 5 秒ごと、アカウント一覧は 30 秒ごと）。/Applications に導入、Terminal 前面で約 1 秒間隔の確認・CPU 約 1% を確認済み。タブ切替時の表示は目視確認待ち
  - 切替失敗の修正: まだ発言していない会話は保存されておらず `--resume` が「No conversation found」で終了していた → 会話ファイルがなければ新しい会話で起動。実機（テスト用タブ）で 空の会話 main→withfox、発言済み withfox→main（同じ session ID で再開）を確認済み
  - withfox 初回起動時に Claude Code の更新案内ダイアログ（Autocompact）が出る。17 秒で自動で閉じる
  - 起動時のアカウント選択: `ccx pick`（数字キー 1 つで選択、Enter = 前回のアカウント、前回は ~/.claude-accounts/.last）。~/.zshrc の alias を `claude="ccx pick"` に変更。-p・auth/mcp 等のサブコマンド・非対話時はメニューなしで main。実機で 2→WithFox 起動、Enter→前回（WithFox）起動、pick 起動のタブをメニューバー同等の tab-switch で main へ切替を確認済み。途中の切替はメニューバーを使う方針（ユーザー指定）
  - Chrome が使えない原因: Claude in Chrome は claude.ai アカウント単位で接続される。12/9 時点で withfox は 1 台接続、main は 0 台

- 12/10 setup.sh を追加（c25a020、push 済み）: どの Mac も `git pull && ./setup.sh` で同じ構成になる。表示名の Mac ごとの上書き（UserDefaults displayNames）をステータスライン・起動メニューにも反映。このMacで再実行して変更なし、空の HOME で新規導入と再実行を確認済み

## 次の作業
- 2 台目の Mac で `cd ~/claude-switcher && git pull && ./setup.sh` を実行（ユーザー作業）→ 起動メニュー・ステータスライン・メニューバーを確認
- ユーザー作業: main 用の Chrome プロフィールで Claude 拡張に main のアカウントでログイン → main で list_connected_browsers が 1 台以上になるか確認
- ~/work の信頼確認（main・withfox で各 1 回）後、実機で切替を確認
- 古い ~ の会話は ~/work からは --resume で見つからない（~ で `claude --resume` すると ~/work に移るため）

## 判明した注意点
- claude.ai コネクタはアカウントごとに別。withfox では Gmail・Drive・Sheets が使え、main で使えていた Meetings・Claude Data は使えない。
- 切替時は実行中の処理が中断される。再開直後の 1 回目はキャッシュが効かず、会話全体を読み直す分の使用量がかかる。
- セッション中に許可した権限はリセットされる（settings に保存した許可は維持）。
- ホームフォルダ（~）の信頼は保存されず、アカウントごとに別管理のため、~ で使うと切替のたびに信頼確認（初期選択は「No, exit」）が出る。作業用フォルダでの起動を推奨。
- `/exit` 後に `claude` で起動し直すと main に戻る（`claude` = `ccx main`）。
