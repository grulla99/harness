#!/usr/bin/env bash
# install.sh — link this harness repo into ~/.claude/.
# Idempotent: safe to re-run. Backs up existing ~/.claude state first.

set -euo pipefail

REPO_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
CLAUDE_DIR="$HOME/.claude"
TS="$(date +%Y%m%d-%H%M%S)"
BACKUP="$HOME/.claude-backup-$TS.tgz"

echo "▶ harness install"
echo "  repo:    $REPO_DIR"
echo "  target:  $CLAUDE_DIR"

if [ ! -d "$CLAUDE_DIR" ]; then
  echo "✗ $CLAUDE_DIR not found. Install Claude Code first." >&2
  exit 1
fi

# 1) backup
echo "▶ backing up to $BACKUP"
(
  cd "$HOME"
  tar -czf "$BACKUP" \
    .claude/hooks 2>/dev/null \
    .claude/agents 2>/dev/null \
    .claude/skills 2>/dev/null \
    .claude/rules 2>/dev/null \
    .claude/settings.json 2>/dev/null \
    || true
)
echo "  ok"

# 2) symlink folders (preserve learned/)
link_folder() {
  local src="$1" dst="$2"
  if [ -L "$dst" ]; then rm "$dst"; fi
  if [ -d "$dst" ] && [ ! -L "$dst" ]; then
    rm -rf "$dst"
  fi
  ln -s "$src" "$dst"
  echo "  $dst → $src"
}

mkdir -p "$CLAUDE_DIR/skills" "$CLAUDE_DIR/rules" "$CLAUDE_DIR/agents" "$CLAUDE_DIR/hooks" "$CLAUDE_DIR/commands"

echo "▶ linking hooks/"
link_folder "$REPO_DIR/hooks" "$CLAUDE_DIR/hooks"

echo "▶ linking agents/"
# agents 폴더 자체는 symlink 로. 다른 개인 에이전트가 있다면 충돌 — 본 하네스 전용 가정.
link_folder "$REPO_DIR/agents" "$CLAUDE_DIR/agents"

echo "▶ linking skills/*"
# 목록을 하드코딩하지 않는다 — 새 스킬을 추가하고 여기 등록을 잊으면 재설치 때 조용히 빠진다
# (card·work-journal·dto-sync-check 가 실제로 그렇게 누락돼 있었다)
for skill_dir in "$REPO_DIR"/skills/*/; do
  [ -d "$skill_dir" ] || continue
  link_folder "$skill_dir" "$CLAUDE_DIR/skills/$(basename "$skill_dir")"
done

echo "▶ linking rules/*"
# skills 와 같은 이유로 파일명을 하드코딩하지 않는다. 예전엔 harness.md 만 링크했고,
# 나머지 규약(agents·git-workflow 등)은 ~/.claude 에만 있어 버전관리 밖에 방치돼 있었다.
link_file() {
  local src="$1" dst="$2"
  rm -f "$dst"
  ln -s "$src" "$dst"
  echo "  $dst → $src"
}
for rule_file in "$REPO_DIR"/rules/*.md; do
  [ -f "$rule_file" ] || continue
  link_file "$rule_file" "$CLAUDE_DIR/rules/$(basename "$rule_file")"
done

echo "▶ linking commands/*"
# 슬래시 명령(/설명서·/퀴즈·/놀이터). 폴더째 링크하지 않고 파일 단위로 건다 —
# ~/.claude/commands 에 하네스 밖 명령이 이미 있을 수 있고, 그걸 날리면 안 된다.
for cmd_file in "$REPO_DIR"/commands/*.md; do
  [ -f "$cmd_file" ] || continue
  link_file "$cmd_file" "$CLAUDE_DIR/commands/$(basename "$cmd_file")"
done

# 3) settings.json hooks 등록
echo "▶ ensuring settings.json hooks"
SETTINGS="$CLAUDE_DIR/settings.json"
if [ ! -f "$SETTINGS" ]; then
  echo '{}' > "$SETTINGS"
fi

python3 - "$SETTINGS" <<'PY'
import json, sys
path = sys.argv[1]
with open(path) as f:
    cfg = json.load(f)
hooks = cfg.setdefault("hooks", {})

HARNESS = {
    "$HOME/.claude/hooks/manual-suggester.sh",
    "$HOME/.claude/hooks/change-recorder.sh",
    "$HOME/.claude/hooks/quality-gate.sh",
    "$HOME/.claude/hooks/completion-reminder.sh",
    "$HOME/.claude/hooks/card-recall.sh",
    "$HOME/.claude/hooks/hook-health.sh",
    "$HOME/.claude/hooks/pr-understand.sh",
}

# 1) strip ALL harness commands (clean slate for our 4)
for ev in list(hooks.keys()):
    new_entries = []
    for entry in hooks[ev] or []:
        kept = [h for h in entry.get("hooks", []) if h.get("command") not in HARNESS]
        if kept:
            new = dict(entry)
            new["hooks"] = kept
            new_entries.append(new)
    hooks[ev] = new_entries
    if not hooks[ev]:
        del hooks[ev]

# 2) re-add freshly
def add(event, matcher, cmd):
    arr = hooks.setdefault(event, [])
    for entry in arr:
        if entry.get("matcher") == matcher:
            entry.setdefault("hooks", []).append({"type": "command", "command": cmd})
            return
    item = {"hooks": [{"type": "command", "command": cmd}]}
    if matcher is not None:
        item["matcher"] = matcher
    arr.append(item)

add("SessionStart", None, "$HOME/.claude/hooks/hook-health.sh")
add("UserPromptSubmit", None, "$HOME/.claude/hooks/manual-suggester.sh")
add("UserPromptSubmit", None, "$HOME/.claude/hooks/card-recall.sh")
add("PostToolUse", "Edit|Write|MultiEdit", "$HOME/.claude/hooks/change-recorder.sh")
# gh pr create 성공 → PR 이해 3단계(설명서/퀴즈/놀이터) 주입.
# Stop 쪽은 차단이 아니라 미완료 넛지 — 퀴즈는 사용자 답변을 기다려야 하므로
# 턴을 못 끝내게 막으면 교착이다 (hooks/pr-understand.sh 주석 참조).
add("PostToolUse", "Bash", "$HOME/.claude/hooks/pr-understand.sh")
add("Stop", None, "$HOME/.claude/hooks/quality-gate.sh")
add("Stop", None, "$HOME/.claude/hooks/completion-reminder.sh")
add("Stop", None, "$HOME/.claude/hooks/pr-understand.sh")

with open(path, "w") as f:
    json.dump(cfg, f, indent=2, ensure_ascii=False)
print("  ok")
PY

# 4) 글로벌 .gitignore 에 .harness/ 추가
echo "▶ adding .harness/ to global gitignore"
GIG="$(git config --global core.excludesfile 2>/dev/null || true)"
if [ -z "$GIG" ]; then
  GIG="$HOME/.gitignore_global"
  git config --global core.excludesfile "$GIG"
fi
mkdir -p "$(dirname "$GIG")"
touch "$GIG"
if ! grep -qxF '.harness/' "$GIG"; then
  echo '.harness/' >> "$GIG"
  echo "  appended .harness/ to $GIG"
else
  echo "  already present in $GIG"
fi

# 5) chmod
chmod +x "$REPO_DIR"/hooks/*.sh 2>/dev/null || true

# 6) Ouroboros prerequisite check (warn only, do not block)
echo "▶ checking Ouroboros plugin (optional but recommended)"
OURO_DIR="$CLAUDE_DIR/plugins/cache/ouroboros"
if [ -d "$OURO_DIR" ] || [ -d "$CLAUDE_DIR/plugins/marketplaces/ouroboros" ]; then
  echo "  ✓ Ouroboros plugin detected"
else
  cat <<EOM
  ⚠ Ouroboros not installed. The harness recommends it for the Interview/Seed/Evolve flow.
    To install (run inside Claude Code, once):
      /plugin marketplace add Q00/ouroboros
      /plugin install ouroboros@ouroboros
    Then in any Claude Code session:
      ooo setup
EOM
fi

# 7) harness self-tests (smoke) — warn only, never block install
echo "▶ running harness self-tests"
if bash "$REPO_DIR/tests/run.sh"; then
  echo "  ✓ self-tests pass"
else
  echo "  ⚠ self-tests reported failures — review above (install not blocked)"
fi

echo
echo "✅ harness installed."
echo "   backup: $BACKUP"
echo "   restart Claude Code to pick up changes."
