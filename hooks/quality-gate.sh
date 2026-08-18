#!/usr/bin/env bash
# Stop hook — run quick quality checks on files modified during this turn.
# On error: exit 2 with stderr listing issues so Claude must fix them.
# Honors stop_hook_active to avoid infinite loops.
#
# Checks: gofmt + go vet (.go), tsc --noEmit (.ts/.tsx, if tsconfig found),
# ruff or py_compile (.py). All bounded by timeout.

set -u

# harness telemetry — record this run (never reads stdin, never fails)
_telemetry_lib="$(dirname "$0")/lib/telemetry.sh"; [ -r "$_telemetry_lib" ] && . "$_telemetry_lib" && harness_log_hook "quality-gate" "Stop" ran

input="$(cat)"

cwd=$(printf '%s' "$input" | python3 -c "
import sys, json
try:
    print(json.load(sys.stdin).get('cwd', ''))
except Exception:
    pass
" 2>/dev/null || true)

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

log=""
if [ -n "$cwd" ] && [ -f "$cwd/.harness/changed_files.log" ]; then
  log="$cwd/.harness/changed_files.log"
elif [ -f "$HOME/.claude/workspace/.global-harness/changed_files.log" ]; then
  log="$HOME/.claude/workspace/.global-harness/changed_files.log"
fi

[ -z "$log" ] && exit 0
[ ! -s "$log" ] && exit 0

files=$(awk -F '\t' '{print $2}' "$log" | sort -u | grep -v '^$' || true)

# 이 훅(하네스)의 실제 위치에서 하네스 repo 의 fixtures 경로를 구한다.
# pwd -P 로 심링크된 hooks 디렉터리를 실제 경로로 해석 → 다른 프로젝트의
# tests/fixtures 는 건드리지 않고 하네스 자신의 픽스처만 검사 제외한다.
_hookdir="$(cd "$(dirname "$0")" 2>/dev/null && pwd -P)"
_harness_fixtures="${_hookdir%/hooks}/tests/fixtures"

errors=""
err_count=0
tested_dirs=""

while IFS= read -r f; do
  [ -z "$f" ] && continue
  [ ! -f "$f" ] && continue
  # 하네스 자신의 테스트 픽스처(의도적 불량 데이터)만 검사 제외. 다른 프로젝트의
  # tests/fixtures 는 실소스이므로 검사한다. (러너는 픽스처를 temp 로 복사해 커버리지 유지)
  case "$f" in "$_harness_fixtures"/*) continue ;; esac
  case "$f" in
    *.go)
      fmt_out=$(gofmt -l "$f" 2>&1)
      if [ -n "$fmt_out" ]; then
        errors+=$'\n[gofmt] not formatted: '"$f"$'\n  fix: gofmt -w '"$f"
        err_count=$((err_count + 1))
      fi
      pkg_dir=$(dirname "$f")
      # 빌드태그 전용 패키지(예: //go:build integration)는 태그 없이 vet 하면
      # "no packages to vet" 거짓 양성이 난다. 파일의 //go:build 태그를 추출해 넘긴다.
      build_line=$(awk 'NR<=6 && sub(/^\/\/go:build[ \t]*/,"") {print; exit}' "$f")
      tagflag=""
      if [ -n "$build_line" ]; then
        tags=$(printf '%s' "$build_line" | grep -oE '[A-Za-z_][A-Za-z0-9_.]*' | paste -sd, -)
        [ -n "$tags" ] && tagflag="-tags $tags"
      fi
      vet_out=$(cd "$pkg_dir" 2>/dev/null && timeout 30 go vet $tagflag ./... 2>&1)
      vet_status=$?
      # 빌드태그 불일치로 대상 패키지가 없을 때의 경고는 코드 결함이 아니므로 무시.
      if [ $vet_status -ne 0 ] && [ -n "$vet_out" ] \
         && ! printf '%s' "$vet_out" | grep -q 'matched no packages\|no packages to vet'; then
        head_out=$(printf '%s' "$vet_out" | head -20)
        errors+=$'\n[go vet] '"$pkg_dir"$':\n'"$head_out"
        err_count=$((err_count + 1))
      fi
      # 레이어 분리 — usecase/controller 에서 직접 DB 쿼리 금지 (repository 로 이관).
      # tx.Unscoped().Model(...) 같은 체인 변형까지 포함해 스캔.
      # 단, _test.go 는 fixture/검증용 직접 DB 셋업이 정상이므로 레이어 검사 제외.
      case "$f" in
        *_test.go) : ;;
        *usecases/*.go|*controllers/*.go)
          layer_out=$(grep -nE '(tx|db)\.(Unscoped\(\)\.)?(Raw|Exec|Table|Model|Joins|Pluck|Distinct)\(' "$f" 2>/dev/null)
          if [ -n "$layer_out" ]; then
            errors+=$'\n[레이어] usecase/controller 직접 DB 쿼리 — repository 로 이관 필요: '"$f"$'\n'"$layer_out"
            err_count=$((err_count + 1))
          fi
          ;;
      esac

      # (opt-in) 동작 검증 — HARNESS_RUN_TESTS=1 일 때만 실제 go test 실행.
      # 기본 off: 실 DB 의존 테스트가 Stop 훅에서 행/오탐 나는 것을 막기 위함.
      # 주의: 범위는 pkg_dir 기준 './...' = 하위 전체 트리. 얕은 pkg_dir(루트 근처)에서
      # 대형 모노레포를 켜면 90초 timeout 초과·무관 테스트 트리거 가능 → 좁은 범위에서만 opt-in.
      if [ "${HARNESS_RUN_TESTS:-0}" = "1" ]; then
        case "$tested_dirs" in
          *"|$pkg_dir|"*) : ;;
          *)
            tested_dirs="$tested_dirs|$pkg_dir|"
            test_out=$(cd "$pkg_dir" 2>/dev/null && timeout 90 go test -count=1 $tagflag ./... 2>&1)
            # 'no test files' 는 실제 FAIL·timeout 과 한 출력에 공존할 수 있어 화이트리스트에서 제외한다
            # (예: 한 패키지 FAIL + 형제 패키지 [no test files] → 예전엔 실패가 통째로 삼켜졌음).
            # 비어있는 패키지 선택(matched no packages)만 무시하고, 실제 실패/타임아웃(exit≠0)은 보고.
            if [ $? -ne 0 ] && [ -n "$test_out" ] \
               && ! printf '%s' "$test_out" | grep -q 'matched no packages\|no packages to test'; then
              errors+=$'\n[go test] '"$pkg_dir"$':\n'"$(printf '%s' "$test_out" | tail -20)"
              err_count=$((err_count + 1))
            fi
            ;;
        esac
      fi
      ;;
    *.ts|*.tsx)
      d=$(dirname "$f")
      while [ "$d" != "/" ] && [ "$d" != "." ] && [ ! -f "$d/tsconfig.json" ]; do
        d=$(dirname "$d")
      done
      if [ -f "$d/tsconfig.json" ]; then
        ts_out=$(cd "$d" && timeout 60 npx --no-install tsc --noEmit 2>&1)
        ts_status=$?
        if [ $ts_status -ne 0 ] && [ -n "$ts_out" ]; then
          head_out=$(printf '%s' "$ts_out" | head -30)
          errors+=$'\n[tsc] '"$d"$':\n'"$head_out"
          err_count=$((err_count + 1))
        fi
      fi
      ;;
    *.py)
      if command -v ruff >/dev/null 2>&1; then
        ru_out=$(timeout 20 ruff check "$f" 2>&1)
        ru_status=$?
        if [ $ru_status -ne 0 ] && [ -n "$ru_out" ]; then
          errors+=$'\n[ruff] '"$f"$':\n'"$ru_out"
          err_count=$((err_count + 1))
        fi
      else
        py_out=$(timeout 10 python3 -m py_compile "$f" 2>&1)
        py_status=$?
        if [ $py_status -ne 0 ] && [ -n "$py_out" ]; then
          errors+=$'\n[py_compile] '"$f"$':\n'"$py_out"
          err_count=$((err_count + 1))
        fi
      fi
      ;;
  esac
done <<<"$files"

: > "$log"

if [ -z "$errors" ]; then
  exit 0
fi

{
  echo "🚨 자동 품질 검사 — 총 $err_count 건의 문제가 발견되었습니다."
  echo "$errors"
  if [ "$err_count" -ge 5 ]; then
    echo
    echo "💡 문제가 5건 이상입니다. 전문 에이전트 위임을 권장합니다:"
    echo "   Agent(subagent_type=\"my-build-error-resolver\", ...)"
  fi
  echo
  echo "위 항목을 모두 수정한 뒤 다시 종료하세요."
} >&2

# record that this gate blocked (reject-rate telemetry)
type harness_log_hook >/dev/null 2>&1 && harness_log_hook "quality-gate" "Stop" blocked
exit 2
