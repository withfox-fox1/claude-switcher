#!/bin/zsh
# この Mac に claude-switcher 一式を導入・更新する（何度実行しても安全）。
#   ./setup.sh
#
# 行うこと:
#   1. ccx・ccx-statusline・/switch コマンドのシンボリックリンク
#   2. ~/.zshrc: PATH と alias claude="ccx pick"（起動時のアカウント選択）
#   3. ~/.claude/settings.json: statusLine（アカウント名の表示）と
#      permissions.additionalDirectories への $HOME 追加（~/work 起動時も ~ 配下を扱えるようにする）
#      変更前の内容は settings.json.bak-<日時> に保存する
#   4. ~/work の作成
#   5. 表示名: main のログインメールが ALBONA 以外なら、その Mac 用の表示名を UserDefaults に設定
#   6. メニューバーアプリ ClaudeSwitcher のビルドと /Applications への導入
set -euo pipefail
cd "$(dirname "$0")"
REPO="$PWD"
BIN="$HOME/.local/bin"
SETTINGS="$HOME/.claude/settings.json"
BUNDLE_ID="jp.co.withfox.ClaudeSwitcher"

step() { print -P "%B==> $1%b"; }

step "シンボリックリンク"
mkdir -p "$BIN" "$HOME/.claude/commands"
ln -sfn "$REPO/bin/ccx" "$BIN/ccx"
ln -sfn "$REPO/bin/ccx-statusline" "$BIN/ccx-statusline"
ln -sfn "$REPO/commands/switch.md" "$HOME/.claude/commands/switch.md"

step "~/.zshrc"
ZSHRC="$HOME/.zshrc"
touch "$ZSHRC"
if ! grep -q 'HOME/.local/bin' "$ZSHRC"; then
  print -r -- 'export PATH="$HOME/.local/bin:$PATH"' >> "$ZSHRC"
  print "  PATH を追加"
fi
if grep -qE '^[[:space:]]*alias claude=' "$ZSHRC"; then
  if ! grep -qE '^[[:space:]]*alias claude="ccx pick"' "$ZSHRC"; then
    cp "$ZSHRC" "$ZSHRC.bak-$(date +%Y%m%d%H%M%S)"
    sed -i '' -E 's/^([[:space:]]*)alias claude=.*/\1alias claude="ccx pick"/' "$ZSHRC"
    print "  既存の alias claude を ccx pick に変更（変更前はバックアップ済み）"
  fi
else
  {
    print ''
    print '# Claude Code: 起動時にアカウントを選び（ccx pick）、途中の切替はメニューバーや /switch で行う（不要ならこの行を削除）'
    print 'alias claude="ccx pick"'
  } >> "$ZSHRC"
  print "  alias claude=\"ccx pick\" を追加"
fi

step "~/.claude/settings.json"
mkdir -p "$HOME/.claude"
[[ -f "$SETTINGS" ]] || print '{}' > "$SETTINGS"
/usr/bin/python3 - "$SETTINGS" "$BIN/ccx-statusline" "$HOME" <<'PY'
import json, sys, shutil, time
path, statusline, home = sys.argv[1:4]
with open(path) as f:
    d = json.load(f)
before = json.dumps(d, sort_keys=True)
d["statusLine"] = {"type": "command", "command": statusline}
dirs = d.setdefault("permissions", {}).setdefault("additionalDirectories", [])
if home not in dirs:
    dirs.append(home)
if json.dumps(d, sort_keys=True) != before:
    shutil.copy(path, path + ".bak-" + time.strftime("%Y%m%d%H%M%S"))
    with open(path, "w") as f:
        json.dump(d, f, ensure_ascii=False, indent=2)
        f.write("\n")
    print("  statusLine・additionalDirectories を設定（変更前はバックアップ済み）")
else:
    print("  変更なし")
PY

step "~/work"
mkdir -p "$HOME/work"

step "表示名"
main_email="$("$BIN/ccx" list --tsv | /usr/bin/awk -F'\t' '$1=="main"{print $2}')"
case "$main_email" in
  *@al-bo.io)        defaults delete "$BUNDLE_ID" displayNames 2>/dev/null || true
                     print "  main = ALBONA（$main_email）" ;;
  *@withfox.co.jp)   defaults write "$BUNDLE_ID" displayNames -dict main WithFox
                     print "  main = WithFox（$main_email）" ;;
  *)                 print "  main のメールを判定できないため変更しません（$main_email）" ;;
esac

step "メニューバーアプリ"
./build.sh install

print
print "完了。新しい Terminal タブで claude を起動してください。"
"$BIN/ccx" list
