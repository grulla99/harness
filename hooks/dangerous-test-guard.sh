#!/usr/bin/env bash
# PreToolUse(Bash) hook — 공유 DB 를 파괴하는 테스트 실행을 차단한다.
#
# 배경 (2026-08-03 사고, 일반화한 서술):
#   와일드카드 테스트 실행(`go test ./services/<svc>/...`) 한 번으로 공유 DEV DB 의
#   핵심 테이블 206행이 하드 삭제됐다. 테스트 패키지의 TestMain 이
#   테스트 실행 "전에" 무조건 전체 정리 함수를 호출하고, 그 안에
#   WHERE 없는 DELETE 다수 + 접두사 삭제(`code LIKE 'X%'`)가 들어 있었다.
#   대상 DB 는 서비스 .env 의 MODE 가 결정한다 — 값 하나 차이로 공유 DB 였다.
#
# 메모리·카드로는 막히지 않는다(읽고 판단해야 하므로). 이 훅은 판단을 요구하지 않는다.
#
# ⚠️ 아래 두 변수를 자기 레포에 맞게 설정할 것:
#   DESTRUCTIVE_TESTS_REGEX  — TestMain 이 DB 를 지우는 테스트 패키지 경로 패턴
#   SAFE_EXAMPLE             — 차단 메시지에 보여줄 안전한 대체 명령 예시
DESTRUCTIVE_TESTS_REGEX='services/(svc-a|svc-b|svc-c)/tests'
SAFE_EXAMPLE='go test ./services/svc-a/usecases/ ./services/svc-a/controllers/'
#
# 차단 대상: go test 가 아래를 포함할 때
#   - 와일드카드 패키지: ./... , ./services/... , ./services/<svc>/...
#   - 파괴적 정리를 가진 테스트 패키지 (위 DESTRUCTIVE_TESTS_REGEX)
#
# 통과: 패키지를 명시한 DB-free 테스트 (usecases, controllers, constants 등)
#
# 우회가 필요하면 사용자가 직접 실행하거나, ALLOW_DESTRUCTIVE_TESTS=1 을 명령에 붙인다
# (그 경우 사전 행수 스냅샷을 반드시 남길 것).

set -u

_telemetry_lib="$(dirname "$0")/lib/telemetry.sh"
[ -r "$_telemetry_lib" ] && . "$_telemetry_lib" && harness_log_hook "dangerous-test-guard" "PreToolUse" ran

input="$(cat)"

command=$(printf '%s' "$input" | python3 -c "
import sys, json
try:
    d = json.load(sys.stdin)
    print((d.get('tool_input', {}) or {}).get('command', '') or '')
except Exception:
    pass
" 2>/dev/null || true)

[ -z "$command" ] && exit 0

# 명시적 우회 (사용자가 의도적으로 허용한 경우)
case "$command" in
  *ALLOW_DESTRUCTIVE_TESTS=1*) exit 0 ;;
esac

# go test 가 아니면 관심 없음
case "$command" in
  *"go test"*) ;;
  *) exit 0 ;;
esac

reason=""

# 1) 와일드카드 패키지 — 파괴적 tests 패키지가 딸려 들어온다
case "$command" in
  *"go test ./..."*|*"go test ./services/..."*)
    reason="와일드카드 패키지(./... 또는 ./services/...)" ;;
esac
if [ -z "$reason" ]; then
  if printf '%s' "$command" | grep -qE 'go test .*\./services/[a-z0-9_-]+/\.\.\.'; then
    reason="서비스 전체 패키지(./services/<svc>/...)"
  fi
fi

# 2) 파괴적 정리를 가진 테스트 패키지 직접 지정
if [ -z "$reason" ]; then
  if printf '%s' "$command" | grep -qE "$DESTRUCTIVE_TESTS_REGEX"; then
    reason="공유 DB 를 지우는 테스트 패키지($DESTRUCTIVE_TESTS_REGEX)"
  fi
fi

[ -z "$reason" ] && exit 0

cat >&2 <<EOF
🛑 차단: 공유 DB 를 파괴할 수 있는 테스트 실행

  명령: ${command}
  사유: ${reason}

해당 tests 패키지의 TestMain 은 테스트 실행 "전에" 무조건 정리 함수를 호출하며,
그 안에 WHERE 없는 하드 DELETE 와 접두사 삭제가 있다.
대상 DB 는 <service>/.env 의 MODE 가 결정한다 — 값 하나 차이로 공유 DB 다.

대신 이렇게 실행할 것 (DB 미접속 패키지만 명시):
  ${SAFE_EXAMPLE}

정말 통합 테스트가 필요하면:
  1) 사용자에게 먼저 승인을 받는다
  2) 대상 테이블의 사전 행수 스냅샷을 남긴다
  3) 명령 앞에 ALLOW_DESTRUCTIVE_TESTS=1 을 붙여 의도를 명시한다
EOF
exit 2
