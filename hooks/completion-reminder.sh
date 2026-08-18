#!/usr/bin/env bash
# Stop hook — show a gentle self-check reminder to the user.
# Non-blocking. Skips on retry to avoid noise.

set -u

# harness telemetry — record this run (never reads stdin, never fails)
_telemetry_lib="$(dirname "$0")/lib/telemetry.sh"; [ -r "$_telemetry_lib" ] && . "$_telemetry_lib" && harness_log_hook "completion-reminder" "Stop" ran

input="$(cat)"

stop_active=$(printf '%s' "$input" | python3 -c "
import sys, json
try:
    d = json.load(sys.stdin)
    print('true' if d.get('stop_hook_active') else 'false')
except Exception:
    print('false')
" 2>/dev/null || echo "false")

if [ "$stop_active" = "true" ]; then
  exit 0
fi

cat <<'EOF'
─────────────────────────────────────────
✅ 셀프 체크 (작업 종료 전)
  ① 오류 처리(에러 핸들링)를 추가했는가?
  ② 보안 취약점은 없는가? (입력 검증, 인증, 시크릿 노출)
  ③ 테스트를 추가/갱신했는가?
  ④ .harness/checklist.md 를 갱신했는가?
─────────────────────────────────────────
EOF
exit 0
