#!/usr/bin/env bash
# UserPromptSubmit hook — 사용자 메시지·CWD 를 ~/Code/harness/notes/**/*.md 의
# 카드 frontmatter `triggers:` 와 매칭해 관련 카드를 자동 추천.
#
# 실제 매칭 로직은 동일 디렉터리의 card-recall.py 에 위임 (bash escape 지옥 회피).

set -u

# harness telemetry — record this run (never reads stdin, never fails)
_telemetry_lib="$(dirname "$0")/lib/telemetry.sh"; [ -r "$_telemetry_lib" ] && . "$_telemetry_lib" && harness_log_hook "card-recall" "UserPromptSubmit" ran

NOTES_DIR="$HOME/Code/harness/notes"
PY_HELPER="$(dirname "$0")/card-recall.py"
[ -d "$NOTES_DIR" ] || exit 0
[ -x "$PY_HELPER" ] || [ -r "$PY_HELPER" ] || exit 0

input="$(cat)"

prompt=$(printf '%s' "$input" | python3 -c 'import sys,json; print(json.load(sys.stdin).get("prompt",""))' 2>/dev/null)
cwd=$(printf '%s' "$input" | python3 -c 'import sys,json; print(json.load(sys.stdin).get("cwd",""))' 2>/dev/null)

lp=$(printf '%s' "$prompt" | tr '[:upper:]' '[:lower:]')
lc=$(printf '%s' "$cwd" | tr '[:upper:]' '[:lower:]')

matches=$(python3 "$PY_HELPER" "$NOTES_DIR" "$lp" "$lc" 2>/dev/null)

[ -n "$matches" ] || exit 0

echo "## 🃏 관련 개인 카드 (재발 방지)"
echo
echo "과거에 같은 영역에서 박제한 교훈이 있습니다. 작업 전 한 번 훑으세요:"
echo
echo "$matches"
echo
echo '_위치: `~/Code/harness/notes/` / 새 교훈은 `/card <내용>` 으로 즉시 박제_'
