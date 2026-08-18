#!/usr/bin/env bash
# uninstall.sh — remove harness symlinks from ~/.claude/.
# 옵션:
#   --restore   가장 최근 백업 tar 로 복원 후 symlink 제거
#   (default)   symlink 만 끊고 settings.json 의 hooks 항목 제거

set -euo pipefail

REPO_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
CLAUDE_DIR="$HOME/.claude"
MODE="${1:-symlink-only}"

echo "▶ harness uninstall (mode: $MODE)"

unlink_if_link() {
  local p="$1"
  if [ -L "$p" ]; then
    rm "$p"
    echo "  unlinked $p"
  fi
}

# 1) symlinks
unlink_if_link "$CLAUDE_DIR/hooks"
unlink_if_link "$CLAUDE_DIR/agents"

# 이름을 나열하지 않는다 — 예전엔 스킬 6개만 적혀 있어(그중 interview 는 존재하지도 않았다)
# card·work-journal 같은 새 스킬이 제거되지 않고 깨진 링크로 남았다.
# "이 레포를 가리키는 링크"만 지우면 목록 관리가 필요 없다.
unlink_if_points_here() {
  local p="$1"
  [ -L "$p" ] || return 0
  case "$(readlink "$p")" in
    "$REPO_DIR"/*) rm "$p"; echo "  unlinked $p" ;;
  esac
}
for p in "$CLAUDE_DIR"/skills/* "$CLAUDE_DIR"/rules/* "$CLAUDE_DIR"/commands/*; do
  unlink_if_points_here "$p"
done

# 2) settings.json hooks 제거
SETTINGS="$CLAUDE_DIR/settings.json"
if [ -f "$SETTINGS" ]; then
  echo "▶ removing harness hooks from settings.json"
  python3 - "$SETTINGS" <<'PY'
import json, sys
path = sys.argv[1]
with open(path) as f:
    cfg = json.load(f)
hooks = cfg.get("hooks", {})
HARNESS = (
    "$HOME/.claude/hooks/manual-suggester.sh",
    "$HOME/.claude/hooks/change-recorder.sh",
    "$HOME/.claude/hooks/quality-gate.sh",
    "$HOME/.claude/hooks/completion-reminder.sh",
)
def clean(arr):
    out = []
    for entry in arr or []:
        kept = [h for h in entry.get("hooks", []) if h.get("command") not in HARNESS]
        if kept:
            new = dict(entry)
            new["hooks"] = kept
            out.append(new)
    return out
for ev in list(hooks.keys()):
    hooks[ev] = clean(hooks[ev])
    if not hooks[ev]:
        del hooks[ev]
if not hooks:
    cfg.pop("hooks", None)
with open(path, "w") as f:
    json.dump(cfg, f, indent=2, ensure_ascii=False)
print("  ok")
PY
fi

# 3) restore 옵션
if [ "$MODE" = "--restore" ]; then
  latest=$(ls -t "$HOME"/.claude-backup-*.tgz 2>/dev/null | head -1 || true)
  if [ -n "$latest" ]; then
    echo "▶ restoring from $latest"
    tar -xzf "$latest" -C "$HOME"
    echo "  ok"
  else
    echo "  ✗ no backup found, skipping restore" >&2
  fi
fi

echo
echo "✅ harness uninstalled."
echo "   restart Claude Code to pick up changes."
