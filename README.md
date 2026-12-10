# ClaudeSwitcher

Claude Code を複数アカウントで使い分けるための仕組み一式（macOS 用）。
会話を引き継いだまま（`--resume <セッションID>`）、別アカウントで開き直せる。

## 構成

| パス | 役割 | 導入先 |
|---|---|---|
| `bin/ccx` | アカウント切替ランチャー（本体） | `~/.local/bin/ccx`（シンボリックリンク） |
| `commands/switch.md` | Claude Code 内の `/switch [name]` コマンド | `~/.claude/commands/switch.md`（シンボリックリンク） |
| `Sources/main.swift` ほか | メニューバーアプリ ClaudeSwitcher | `/Applications/ClaudeSwitcher.app` |

## ccx の仕組み

- `main` = `~/.claude`（`CLAUDE_CONFIG_DIR` を設定しない）
- それ以外 = `~/.claude-accounts/<name>` を `CLAUDE_CONFIG_DIR` として使う
- アカウントごとに分かれるのはログイン情報（`.claude.json` とキーチェーン）のみ。
  CLAUDE.md・設定・skills・plugins・commands・会話履歴・memory は `~/.claude` へのシンボリックリンクで共有する。
- 注意: ユーザー MCP 設定（`.claude.json` 側）と claude.ai コネクタはアカウントごとに別になる。

```
ccx                     アカウント選択メニューを表示して起動
ccx <name> [args...]    指定アカウントで claude を起動
ccx <name> -c           直近の会話を指定アカウントで再開
ccx list                アカウントとログイン中のメールを表示
ccx add <name>          アカウントを追加
ccx tab-switch [--tty <tty>] [name]
                        Terminal タブの claude を切り替える（--tty 省略時は前面タブ。メニューバーアプリが使用）
ccx status              前面タブの状態を TSV で出力（tty / running・starting・none / アカウント）
```

`/switch` を使うには、claude を ccx 経由で起動する必要がある（`~/.zshrc` に `alias claude="ccx pick"`。起動時にアカウントを選択し、Enter だけなら前回のアカウント）。

## メニューバーアプリ

- 表示: 前面の Terminal タブのアカウント名（ALBONA / WithFox など）。起動中・フォルダの信頼確認中は「確認中…」
- 操作: クリック →「◯◯ に切り替え」
- 実処理: `~/.local/bin/ccx tab-switch --tty <メニューを開いた時点のタブ> <name>`
- 注意: ホームフォルダ（~）の信頼は保存されないため、~ で使うと切替のたびに信頼確認が出る。作業用フォルダで起動するのを推奨
- ビルド・導入: `./build.sh install`（/Applications に上書きして起動）

## 導入・更新（どの Mac も同じ手順）

```sh
git clone https://github.com/withfox-fox1/claude-switcher.git ~/claude-switcher   # 初回のみ（以降は git pull）
cd ~/claude-switcher && git pull && ./setup.sh
ccx add <name>   # 追加アカウントがまだない場合のみ。アカウントごとに実行し、/login する
```

setup.sh はシンボリックリンク、`~/.zshrc` の alias、`~/.claude/settings.json` の statusLine・additionalDirectories、~/work、表示名（main のログインメールから判定）、メニューバーアプリの導入をまとめて行う。何度実行しても安全。
