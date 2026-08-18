#!/usr/bin/env bash
# Golden fixture tests for harness hooks (primarily quality-gate.sh).
# Guards the deterministic decision logic + the 2026-06-26 false-positive
# regressions (build-tag-only package, _test.go layer exemption).
#
# Usage: bash tests/run.sh
# Exit 0 = all pass. Non-zero = at least one failure.
# Go-dependent cases are skipped (not failed) when `go` is unavailable.

set -u

TESTS_DIR="$(cd "$(dirname "$0")" && pwd)"
REPO_DIR="$(cd "$TESTS_DIR/.." && pwd)"
QG="$REPO_DIR/hooks/quality-gate.sh"

pass=0; fail=0; skip=0
tmproot="$(mktemp -d)"
trap 'rm -rf "$tmproot"' EXIT

# 테스트 중 quality-gate 가 남기는 텔레메트리를 실사용 로그와 격리한다.
# (미격리 시 install.sh 의 self-test 가 ~/.claude/.harness-telemetry 를 오염시켜
#  hook-health 의 "빈 로그=fresh install" 전제를 깨고 설치 직후 오탐을 유발)
export HARNESS_TELEMETRY_DIR="$tmproot/telemetry"

# 같은 이유로 HOME 도 격리한다. pr-understand 훅은 stage=done 을 보면
# `$HOME/.claude/workspace/.global-harness/understand-log.tsv` 에 완료를 기록하는데,
# 격리 없이 돌리면 **테스트 픽스처 PR(pull/3)과 사라진 tmp 경로가 실사용 로그에 박힌다.**
# 실제로 박혀 있었고(2026-08-12 줄), 그 뒤로 매 세션 "3일 지난 PR 이 있다" 넛지가 떴다.
# 테스트가 못 잡은 구멍이 아니라 **테스트가 만든 구멍**이었다.
export HOME="$tmproot/home"
mkdir -p "$HOME"

# quality-gate 는 */tests/fixtures/* 경로를 (의도적 불량 데이터라) 검사 제외한다.
# 그래서 러너는 픽스처를 temp(제외되지 않는 경로)로 복사해 실제로 검사시킨다.
FX="$tmproot/fx"
cp -r "$TESTS_DIR/fixtures" "$FX"

# run_qg <name> <expected_exit> <expect_stderr_substr|-> <changed_file|-> [stop_active]
run_qg() {
  local name="$1" exp="$2" substr="$3" changed="$4" stop="${5:-false}"
  local cwd; cwd="$(mktemp -d "$tmproot/case.XXXXXX")"
  mkdir -p "$cwd/.harness"
  if [ "$changed" != "-" ]; then
    printf '%s\t%s\n' "2026-01-01T00:00:00Z" "$changed" > "$cwd/.harness/changed_files.log"
  fi
  local err ec
  err="$(printf '{"stop_hook_active":%s,"cwd":"%s"}' "$stop" "$cwd" | bash "$QG" 2>&1 >/dev/null)"
  ec=$?
  local ok=1
  [ "$ec" = "$exp" ] || ok=0
  if [ "$substr" != "-" ] && ! printf '%s' "$err" | grep -q "$substr"; then ok=0; fi
  if [ "$ok" = "1" ]; then
    printf '  ✓ %s (exit %s)\n' "$name" "$ec"; pass=$((pass+1))
  else
    printf '  ✗ %s — expected exit %s%s, got exit %s\n' "$name" "$exp" \
      "$([ "$substr" != - ] && echo " + stderr~/$substr/")" "$ec"
    [ -n "$err" ] && printf '      stderr: %s\n' "$(printf '%s' "$err" | head -3 | tr '\n' '|')"
    fail=$((fail+1))
  fi
}

# run_health <name> <expect_output:yes|no> <logfile>
HH="$REPO_DIR/hooks/hook-health.sh"
run_health() {
  local name="$1" expect="$2" logf="$3"
  local out; out="$(HARNESS_TELEMETRY_LOG="$logf" bash "$HH" 2>&1)"
  local got="no"; [ -n "$out" ] && got="yes"
  if [ "$got" = "$expect" ]; then
    printf '  ✓ %s (output=%s)\n' "$name" "$got"; pass=$((pass+1))
  else
    printf '  ✗ %s — expected output=%s, got=%s\n' "$name" "$expect" "$got"; fail=$((fail+1))
  fi
}

echo "▶ harness hook tests"
echo "[logic — 툴체인 무관]"
run_qg "stop_hook_active=true → 검사 스킵" 0 - - true
run_qg "changed_files.log 없음 → 통과"     0 - - false
run_qg "하네스 fixtures 경로 → 검사 제외"  0 - "$TESTS_DIR/fixtures/py/bad.py"
mkdir -p "$tmproot/otherproj/tests/fixtures"
printf 'def broken(:\n' > "$tmproot/otherproj/tests/fixtures/bad.py"
run_qg "타 프로젝트 tests/fixtures → 검사됨(앵커링)" 2 - "$tmproot/otherproj/tests/fixtures/bad.py"

echo "[python — py_compile/ruff]"
run_qg "py 구문오류 → 차단"  2 - "$FX/py/bad.py"
run_qg "py 정상 → 통과"       0 - "$FX/py/good.py"

echo "[go — go 없으면 스킵]"
if command -v go >/dev/null 2>&1; then
  run_qg "usecase 직접 db.Model → 레이어 차단" 2 "레이어" "$FX/go/usecases/bad.go"
  run_qg "_test.go 직접 db.Model → 예외(통과)"  0 -       "$FX/go/usecases/bad_test.go"
  run_qg "빌드태그 전용 패키지 → 거짓양성 없음"  0 -       "$FX/go/tagged/tagged.go"

  echo "[go opt-in 동작검증 — HARNESS_RUN_TESTS=1]"
  export HARNESS_RUN_TESTS=1
  run_qg "통과 테스트 → 통과"  0 -         "$FX/go/okpkg/ok.go"
  run_qg "실패 테스트 → 차단"  2 "go test" "$FX/go/failpkg/f.go"
  run_qg "실패+무테스트 형제 → 실패 안 삼켜짐" 2 "go test" "$FX/go/mixedfail/f.go"
  unset HARNESS_RUN_TESTS
else
  echo "  ⤵ go 미설치 — go 케이스 5건 스킵"; skip=$((skip+5))
fi

echo "[hook-health — dead-hook 감지]"
NOW="$(date -u +%Y-%m-%dT%H:%M:%SZ)"
fresh="$tmproot/hh_fresh.log"; : > "$fresh"
for h in manual-suggester change-recorder quality-gate completion-reminder card-recall; do
  printf '%s\t%s\tEvt\tran\t\n' "$NOW" "$h" >> "$fresh"
done
stale="$tmproot/hh_stale.log"
printf '2000-01-01T00:00:00Z\tquality-gate\tStop\tran\t\n' > "$stale"
for h in manual-suggester change-recorder completion-reminder card-recall; do
  printf '%s\t%s\tEvt\tran\t\n' "$NOW" "$h" >> "$stale"
done
shortmiss="$tmproot/hh_shortmiss.log"; : > "$shortmiss"
for h in manual-suggester change-recorder quality-gate completion-reminder; do
  printf '%s\t%s\tEvt\tran\t\n' "$NOW" "$h" >> "$shortmiss"   # card-recall 누락 + 전부 방금 → span 0
done
run_health "빈/없는 로그 → 침묵"        no  "$tmproot/hh_absent.log"
run_health "전부 최근 → 침묵"           no  "$fresh"
run_health "짧은 축적+훅 누락 → 침묵"   no  "$shortmiss"
run_health "오래된 훅 → 경고"           yes "$stale"

echo "[pr-understand — PR 생성 감지 + 넛지]"
PU="$REPO_DIR/hooks/pr-understand.sh"

# run_pu_post <name> <expect_inject:yes|no> <command> <tool_response>
run_pu_post() {
  local name="$1" expect="$2" cmd="$3" resp="$4"
  local cwd; cwd="$(mktemp -d "$tmproot/pu.XXXXXX")"
  local out
  out="$(python3 -c "
import json,sys
print(json.dumps({'hook_event_name':'PostToolUse','cwd':sys.argv[1],
                  'tool_input':{'command':sys.argv[2]},'tool_response':sys.argv[3]}))
" "$cwd" "$cmd" "$resp" | bash "$PU" 2>/dev/null)"
  local got="no"; printf '%s' "$out" | grep -q "PR 이해 3단계" && got="yes"
  local st="no"; [ -f "$cwd/.harness/pr-understand.state" ] && st="yes"
  if [ "$got" = "$expect" ] && [ "$st" = "$expect" ]; then
    printf '  ✓ %s (주입=%s 상태파일=%s)\n' "$name" "$got" "$st"; pass=$((pass+1))
  else
    printf '  ✗ %s — expected %s, got 주입=%s 상태=%s\n' "$name" "$expect" "$got" "$st"; fail=$((fail+1))
  fi
}

PR_OK='https://github.com/grulla99/harness/pull/3'
run_pu_post "gh pr create 성공 → 주입"          yes "gh pr create --title x --body y" "$PR_OK"
run_pu_post "PR URL 없음(실패) → 침묵"          no  "gh pr create --title x --body y" "pull request create failed"
run_pu_post "gh pr view → 무관, 침묵"           no  "gh pr view 3 --json state"       "$PR_OK"
run_pu_post "일반 명령 → 침묵"                  no  "ls -la"                          "total 0"

# done 재열림 방지 — 같은 호출에서 PR 생성+done 을 하면 훅이 done 을 덮어쓰던 경쟁
donecwd="$(mktemp -d "$tmproot/pudone.XXXXXX")"; mkdir -p "$donecwd/.harness"
printf 'done\t%s\t-\t0\n' "$PR_OK" > "$donecwd/.harness/pr-understand.state"
out_done="$(python3 -c "
import json,sys
print(json.dumps({'hook_event_name':'PostToolUse','cwd':sys.argv[1],
                  'tool_input':{'command':'gh pr create --title x'},'tool_response':sys.argv[2]}))
" "$donecwd" "$PR_OK" | bash "$PU" 2>/dev/null)"
after="$(cut -f1 "$donecwd/.harness/pr-understand.state")"
if [ "$after" = "done" ] && ! printf '%s' "$out_done" | grep -q "PR 이해 3단계"; then
  printf '  ✓ 같은 PR done 상태 → 되열지 않음 (상태=done, 주입 없음)\n'; pass=$((pass+1))
else
  printf '  ✗ done 이 %s 로 덮였거나 주입됨\n' "$after"; fail=$((fail+1))
fi

# Stop: stage 별 차단/넛지. 사용자 입력을 기다리는 단계는 절대 차단하면 안 된다(교착).
# run_pu_stop <name> <expect_exit> <stage|-> <blocks> [stop_active]
run_pu_stop() {
  local name="$1" expexit="$2" stage="$3" blocks="$4" stop="${5:-false}"
  local cwd; cwd="$(mktemp -d "$tmproot/pus.XXXXXX")"; mkdir -p "$cwd/.harness"
  local sf="$cwd/.harness/pr-understand.state"
  [ "$stage" != "-" ] && printf '%s\t%s\t-\t%s\n' "$stage" "$PR_OK" "$blocks" > "$sf"
  local out ec
  out="$(printf '{"hook_event_name":"Stop","cwd":"%s","stop_hook_active":%s}' "$cwd" "$stop" | bash "$PU" 2>&1)"
  ec=$?
  if [ "$ec" -eq "$expexit" ]; then
    printf '  ✓ %s (exit=%d)\n' "$name" "$ec"; pass=$((pass+1))
  else
    printf '  ✗ %s — expected exit=%s, got %d\n' "$name" "$expexit" "$ec"; fail=$((fail+1))
  fi
}

run_pu_stop "상태 없음 → 통과"                        0 -         0
run_pu_stop "stage=done → 통과"                       0 done      0
run_pu_stop "stop_hook_active → 통과(재진입 방지)"      0 explainer 0 true
run_pu_stop "stage=explainer, 첫 Stop → **차단**"      2 explainer 0
run_pu_stop "stage=explainer, 이미 1회 차단 → 통과"     0 explainer 1
run_pu_stop "stage=quiz → 통과(사용자 답변 대기, 교착 금지)" 0 quiz  0
run_pu_stop "stage=scored → 통과"                     0 scored    0

# 차단은 반드시 1회로 끝나야 한다 — 같은 상태 파일로 연속 호출해 세션 잠김을 확인
lockcwd="$(mktemp -d "$tmproot/pulock.XXXXXX")"; mkdir -p "$lockcwd/.harness"
printf 'explainer\t%s\t-\t0\n' "$PR_OK" > "$lockcwd/.harness/pr-understand.state"
codes=""
for _ in 1 2 3; do
  printf '{"hook_event_name":"Stop","cwd":"%s","stop_hook_active":false}' "$lockcwd" | bash "$PU" >/dev/null 2>&1
  codes="$codes$?"
done
if [ "$codes" = "200" ]; then
  printf '  ✓ 연속 Stop 3회 → 차단은 1회뿐 (%s) — 세션 잠김 없음\n' "$codes"; pass=$((pass+1))
else
  printf '  ✗ 연속 Stop 3회 → 기대 200, 실제 %s (세션 잠길 위험)\n' "$codes"; fail=$((fail+1))
fi

# --- 상태 파일 6필드 (track/score) 와 구버전 하위호환 -------------------------
# 5·6번 필드는 나중에 붙었다. 구버전 3·4필드 파일이 실제로 남아 있으므로
# (1) 읽을 때 크래시하지 않고 (2) 쓸 때 잘라먹지 않는지를 양쪽 다 본다.
sixcwd="$(mktemp -d "$tmproot/pusix.XXXXXX")"
python3 -c "
import json,sys
print(json.dumps({'hook_event_name':'PostToolUse','cwd':sys.argv[1],
                  'tool_input':{'command':'gh pr create --title x'},'tool_response':sys.argv[2]}))
" "$sixcwd" "$PR_OK" | bash "$PU" >/dev/null 2>&1
nf="$(awk -F'\t' 'NR==1{print NF}' "$sixcwd/.harness/pr-understand.state")"
if [ "$nf" = "6" ]; then
  printf '  ✓ PostToolUse 가 상태를 6필드로 연다 (track/score 자리 확보)\n'; pass=$((pass+1))
else
  printf '  ✗ PostToolUse 가 %s필드로 씀 — whiskers 가 track/score 를 못 읽는다\n' "$nf"; fail=$((fail+1))
fi

# 차단(blocks 증가) 시 track/score 를 되쓰는가 — 4필드만 쓰던 시절의 유실 지점
keepcwd="$(mktemp -d "$tmproot/pukeep.XXXXXX")"; mkdir -p "$keepcwd/.harness"
printf 'explainer\t%s\t2026-08-18T00:00:00Z\t0\tlight\t2/3\n' "$PR_OK" > "$keepcwd/.harness/pr-understand.state"
printf '{"hook_event_name":"Stop","cwd":"%s","stop_hook_active":false}' "$keepcwd" | bash "$PU" >/dev/null 2>&1
kept="$(tr '\t' '|' < "$keepcwd/.harness/pr-understand.state")"
if [ "$kept" = "explainer|$PR_OK|2026-08-18T00:00:00Z|1|light|2/3" ]; then
  printf '  ✓ Stop 차단이 blocks 만 올리고 track/score 를 보존\n'; pass=$((pass+1))
else
  printf '  ✗ Stop 차단에서 필드 유실 — %s\n' "$kept"; fail=$((fail+1))
fi

# 구버전 3필드(실물: asof-fallback) 를 물려도 크래시 없이 넛지만
oldcwd="$(mktemp -d "$tmproot/puold.XXXXXX")"; mkdir -p "$oldcwd/.harness"
printf 'quiz\t%s\t-\n' "$PR_OK" > "$oldcwd/.harness/pr-understand.state"
old_before="$(tr '\t' '|' < "$oldcwd/.harness/pr-understand.state")"
printf '{"hook_event_name":"Stop","cwd":"%s","stop_hook_active":false}' "$oldcwd" | bash "$PU" >/dev/null 2>&1
old_ec=$?
if [ "$old_ec" -eq 0 ] && [ "$(tr '\t' '|' < "$oldcwd/.harness/pr-understand.state")" = "$old_before" ]; then
  printf '  ✓ 구버전 3필드 상태 → 크래시 없이 통과, 파일 그대로\n'; pass=$((pass+1))
else
  printf '  ✗ 구버전 3필드 상태에서 exit=%d 또는 파일 변형\n' "$old_ec"; fail=$((fail+1))
fi

# 구버전 4필드 explainer 차단 → 6필드로 승격되며 stage/pr/opened 는 보존
upcwd="$(mktemp -d "$tmproot/puup.XXXXXX")"; mkdir -p "$upcwd/.harness"
printf 'explainer\t%s\t2026-08-11T01:29:20Z\t0\n' "$PR_OK" > "$upcwd/.harness/pr-understand.state"
printf '{"hook_event_name":"Stop","cwd":"%s","stop_hook_active":false}' "$upcwd" | bash "$PU" >/dev/null 2>&1
up="$(tr '\t' '|' < "$upcwd/.harness/pr-understand.state")"
if [ "$up" = "explainer|$PR_OK|2026-08-11T01:29:20Z|1|full|-" ]; then
  printf '  ✓ 구버전 4필드 → 6필드 승격(track=full), 기존 필드 보존\n'; pass=$((pass+1))
else
  printf '  ✗ 구버전 4필드 승격 실패 — %s\n' "$up"; fail=$((fail+1))
fi

# --- 적대 검증(2026-08-18)에서 실제로 터진 것들 -------------------------------
# 아래 4건은 전부 "가정" 이 아니라 실행으로 재현된 사고다. 회귀하면 데이터가 깨진다.

# (1) 읽기 전용 명령의 오발. `grep -B2 "gh pr create" tests/run.sh` 한 번이 훅을 깨워
#     실사용 상태 파일을 explainer 로 덮어썼다 (명령문에 문자열이 있고, 출력에 PR URL 이 섞임).
fpcwd="$(mktemp -d "$tmproot/pufp.XXXXXX")"
python3 -c "
import json,sys
print(json.dumps({'hook_event_name':'PostToolUse','cwd':sys.argv[1],
                  'tool_input':{'command':'grep -B2 \"gh pr \"\"create\" tests/run.sh'},
                  'tool_response':sys.argv[2]}))
" "$fpcwd" "PR_OK='$PR_OK'" | bash "$PU" >/dev/null 2>&1
if [ ! -f "$fpcwd/.harness/pr-understand.state" ]; then
  printf '  ✓ 읽기 명령(grep)이 PR 생성으로 오인되지 않는다\n'; pass=$((pass+1))
else
  printf '  ✗ grep 한 번에 상태 파일이 생성됨 — 실사용 상태를 덮어쓴다\n'; fail=$((fail+1))
fi
# 정상 호출은 여전히 잡아야 한다 (앵커를 좁히다 미탐을 만들면 규약이 죽는다)
run_pu_post "&& 로 이어진 gh pr create → 주입"  yes "git push -u origin HEAD && gh pr create --fill" "$PR_OK"

# (2) 진행 중 상태를 되열지 않는다. done 만 막던 시절엔 quiz/scored 가 explainer 로
#     리셋되고 blocks 도 0 으로 돌아가 **같은 PR 이 다시 차단**됐다.
for st in quiz scored; do
  rocwd="$(mktemp -d "$tmproot/puro.XXXXXX")"; mkdir -p "$rocwd/.harness"
  printf '%s\t%s\t2026-08-18T00:00:00Z\t1\tlight\t3/3\n' "$st" "$PR_OK" > "$rocwd/.harness/pr-understand.state"
  python3 -c "
import json,sys
print(json.dumps({'hook_event_name':'PostToolUse','cwd':sys.argv[1],
                  'tool_input':{'command':'gh pr create --fill'},'tool_response':sys.argv[2]}))
" "$rocwd" "$PR_OK" | bash "$PU" >/dev/null 2>&1
  got_ro="$(tr '\t' '|' < "$rocwd/.harness/pr-understand.state")"
  if [ "$got_ro" = "$st|$PR_OK|2026-08-18T00:00:00Z|1|light|3/3" ]; then
    printf '  ✓ 같은 PR 이 %s 진행 중 → 되열지 않음 (진행분·track·score 보존)\n' "$st"; pass=$((pass+1))
  else
    printf '  ✗ %s 진행분이 리셋됨 — %s\n' "$st" "$got_ro"; fail=$((fail+1))
  fi
done

# (3) 상태 파일에 쓸 수 없으면 **차단하지 않는다** (fail-open).
#     쓰기가 실패하면 blocks 가 영원히 0 이라 매 Stop 마다 exit 2 → 세션 영구 잠김.
lockro="$(mktemp -d "$tmproot/pulockro.XXXXXX")"; mkdir -p "$lockro/.harness"
printf 'explainer\t%s\t-\t0\tfull\t-\n' "$PR_OK" > "$lockro/.harness/pr-understand.state"
chmod 444 "$lockro/.harness/pr-understand.state"
rocodes=""
for _ in 1 2 3; do
  printf '{"hook_event_name":"Stop","cwd":"%s","stop_hook_active":false}' "$lockro" | bash "$PU" >/dev/null 2>&1
  rocodes="$rocodes$?"
done
chmod 644 "$lockro/.harness/pr-understand.state"
if [ "$rocodes" = "000" ]; then
  printf '  ✓ 상태 파일 쓰기 불가 → 차단 안 함 (%s) — 영구 잠김 없음\n' "$rocodes"; pass=$((pass+1))
else
  printf '  ✗ 쓰기 불가인데 차단함 (%s) — 세션이 영구히 잠긴다\n' "$rocodes"; fail=$((fail+1))
fi

# (4) 탭 없는(형식이 아닌) 상태 파일. `cut -f5` 는 -s 가 없으면 **줄 전체**를 반환해
#     track 자리에 stage 를 써넣으며 파일을 파괴했다.
ntcwd="$(mktemp -d "$tmproot/punt.XXXXXX")"; mkdir -p "$ntcwd/.harness"
printf 'explainer\n' > "$ntcwd/.harness/pr-understand.state"
printf '{"hook_event_name":"Stop","cwd":"%s","stop_hook_active":false}' "$ntcwd" | bash "$PU" >/dev/null 2>&1
nt_ec=$?
if [ "$nt_ec" -eq 0 ] && [ "$(cat "$ntcwd/.harness/pr-understand.state")" = "explainer" ]; then
  printf '  ✓ 탭 없는 상태 파일 → 조용히 통과, 파일 불변\n'; pass=$((pass+1))
else
  printf '  ✗ 탭 없는 파일에서 exit=%d, 내용=%s\n' "$nt_ec" "$(cat "$ntcwd/.harness/pr-understand.state")"; fail=$((fail+1))
fi

# (5) 완료 로그에 URL 이 아닌 값(`-`)이 들어가면 "3일 지난 PR 이 있다: -" 가 영원히 뜬다
dashcwd="$(mktemp -d "$tmproot/pudash.XXXXXX")"; mkdir -p "$dashcwd/.harness"
printf 'done\t-\t-\t0\tfull\t-\n' > "$dashcwd/.harness/pr-understand.state"
printf '{"hook_event_name":"Stop","cwd":"%s","stop_hook_active":false}' "$dashcwd" | bash "$PU" >/dev/null 2>&1
if ! grep -q "	-	" "$HOME/.claude/workspace/.global-harness/understand-log.tsv" 2>/dev/null; then
  printf '  ✓ PR URL 이 아니면 완료 로그에 기록하지 않는다\n'; pass=$((pass+1))
else
  printf '  ✗ 로그에 "-" 가 기록됨 — 영원히 못 지우는 간격 반복 넛지가 생긴다\n'; fail=$((fail+1))
fi

echo "[pu-state — 상태 파일 6필드 보존]"
PS="$REPO_DIR/bin/pu-state.sh"
psdir="$(mktemp -d "$tmproot/pustate.XXXXXX")"; psf="$psdir/st"
# ps_case <name> <expected 6-field line> <args...>
ps_case() {
  local name="$1" want="$2"; shift 2
  bash "$PS" "$@" --file "$psf" >/dev/null 2>&1
  local got; got="$(tr '\t' '|' < "$psf")"
  if [ "$got" = "$want" ]; then
    printf '  ✓ %s\n' "$name"; pass=$((pass+1))
  else
    printf '  ✗ %s\n      want %s\n      got  %s\n' "$name" "$want" "$got"; fail=$((fail+1))
  fi
}
rm -f "$psf"
ps_case "파일 없을 때 6필드로 생성"      "explainer|$PR_OK|-|0|full|-"                 explainer --pr "$PR_OK"
printf 'explainer\t%s\t2026-08-18T00:00:00Z\t1\t-\t-\n' "$PR_OK" > "$psf"
ps_case "track 갱신 → pr/opened/blocks 보존" "quiz|$PR_OK|2026-08-18T00:00:00Z|1|light|-" quiz --track light
ps_case "score 갱신 → track 보존"        "scored|$PR_OK|2026-08-18T00:00:00Z|1|light|1/1" scored --score 1/1
# 회귀의 핵심: 옛 3필드 템플릿(`printf 'done\t..\t-\n'`)을 흉내 내면 여기서 track/score 가 날아갔다
ps_case "done 으로 닫아도 track/score 보존" "done|$PR_OK|2026-08-18T00:00:00Z|1|light|1/1" done
# 하위호환 — 실제로 남아 있는 구버전 파일 모양
printf 'quiz\t%s\t-\n' "$PR_OK" > "$psf"
ps_case "구버전 3필드 → 6필드 승격(track=full)" "scored|$PR_OK|-|0|full|3/5" scored --score 3/5
printf 'scored\t%s\t2026-08-13T01:02:03Z\t1\n' "$PR_OK" > "$psf"
ps_case "구버전 4필드 → blocks 보존"      "done|$PR_OK|2026-08-13T01:02:03Z|1|full|-"   done
# 잘못된 입력은 거부하고 **파일을 건드리지 않는다** (검증이 쓰기보다 먼저)
before_bad="$(tr '\t' '|' < "$psf")"
if ! bash "$PS" done --track medium --file "$psf" >/dev/null 2>&1 \
   && [ "$(tr '\t' '|' < "$psf")" = "$before_bad" ]; then
  printf '  ✓ 잘못된 track 거부 + 파일 미변경\n'; pass=$((pass+1))
else
  printf '  ✗ 잘못된 track 이 통과했거나 파일이 훼손됨\n'; fail=$((fail+1))
fi
if ! bash "$PS" done --score 4of5 --file "$psf" >/dev/null 2>&1; then
  printf '  ✓ 잘못된 score 형식 거부\n'; pass=$((pass+1))
else
  printf '  ✗ 잘못된 score 형식이 통과함\n'; fail=$((fail+1))
fi

# 빈 중간 필드 보존 — `IFS=$'\t' read` 는 연속 탭을 하나로 접어 **뒤 필드를 왼쪽으로 민다**.
# 그 경로로 blocks 자리에 track 값이 들어가 차단 카운터가 망가지고 같은 PR 이 두 번 차단됐다.
printf 'explainer\t%s\t\t1\tlight\t2/3\n' "$PR_OK" > "$psf"
ps_case "빈 opened 필드가 있어도 밀리지 않는다" "quiz|$PR_OK|-|1|light|2/3" quiz
# 형식이 아닌 파일은 조용히 덮지 말고 거부한다 (공백 구분 파일에서 PR URL 이 소실됐다)
printf 'quiz https://x/pull/1 - 1 light 2/3\n' > "$psf"
before_nt="$(cat "$psf")"
if ! bash "$PS" done --file "$psf" >/dev/null 2>&1 && [ "$(cat "$psf")" = "$before_nt" ]; then
  printf '  ✓ 탭 없는 파일 거부 + 원본 보존 (조용한 데이터 소실 방지)\n'; pass=$((pass+1))
else
  printf '  ✗ 탭 없는 파일을 덮어씀 — PR URL 이 조용히 사라진다\n'; fail=$((fail+1))
fi
# --pr 에 탭/개행이 들어가면 6필드 계약이 깨진다 (탭 하나면 7필드, 개행이면 두 줄)
rm -f "$psf"
if ! bash "$PS" quiz --pr "$(printf 'https://x/pull/1\tINJECT')" --file "$psf" >/dev/null 2>&1 \
   && [ ! -f "$psf" ]; then
  printf '  ✓ --pr 의 탭 거부 + 파일 미생성\n'; pass=$((pass+1))
else
  printf '  ✗ --pr 탭이 통과해 필드 수가 깨진다\n'; fail=$((fail+1))
fi
# PR URL 없이 상태를 쓰면 완료 처리 불가능한 항목이 로그에 남는다
if ! bash "$PS" done --file "$psf" >/dev/null 2>&1 && [ ! -f "$psf" ]; then
  printf '  ✓ PR URL 없이 열기 거부 (영원한 간격 반복 넛지 방지)\n'; pass=$((pass+1))
else
  printf '  ✗ PR 없이 상태를 만들었다\n'; fail=$((fail+1))
fi

echo "[manual-suggester — 이해 막힘 신호]"
MS="$REPO_DIR/hooks/manual-suggester.sh"
# run_ms <name> <expect:yes|no> <prompt>
run_ms() {
  local name="$1" expect="$2" prompt="$3"
  local out
  out="$(python3 -c "
import json,sys; print(json.dumps({'prompt':sys.argv[1],'cwd':'/tmp'}))
" "$prompt" | bash "$MS" 2>/dev/null)"
  local got="no"; printf '%s' "$out" | grep -q "pr-understand" && got="yes"
  if [ "$got" = "$expect" ]; then
    printf '  ✓ %s (추천=%s)\n' "$name" "$got"; pass=$((pass+1))
  else
    printf '  ✗ %s — expected %s, got %s\n' "$name" "$expect" "$got"; fail=$((fail+1))
  fi
}
run_ms "\"이해가 안 돼\" → 추천"      yes "이거 이해가 안 돼"
run_ms "\"모르겠어\" → 추천"          yes "이 부분 모르겠어"
run_ms "\"놀이터\" → 추천"            yes "놀이터 만들어줘"
run_ms "\"헷갈려\" → 추천"            yes "슬롯 스왑이 헷갈려"
run_ms "일반 요청 → 추천 안 함"       no  "이 함수 이름 바꿔줘"
# 조타수 모드 발동어 → debug-helm
run_helm() {
  local name="$1" expect="$2" prompt="$3"
  local out
  out="$(python3 -c "
import json,sys; print(json.dumps({'prompt':sys.argv[1],'cwd':'/tmp'}))
" "$prompt" | bash "$MS" 2>/dev/null)"
  local got="no"; printf '%s' "$out" | grep -q "debug-helm" && got="yes"
  if [ "$got" = "$expect" ]; then
    printf '  ✓ %s (debug-helm=%s)\n' "$name" "$got"; pass=$((pass+1))
  else
    printf '  ✗ %s — expected %s, got %s\n' "$name" "$expect" "$got"; fail=$((fail+1))
  fi
}
run_helm "\"조타\" → debug-helm 추천"        yes "이 버그 조타 모드로 잡자"
run_helm "\"내가 잡아볼게\" → 추천"          yes "이번엔 내가 잡아볼게"
run_helm "일반 디버깅 요청 → 추천 안 함"       no  "이 버그 고쳐줘"

# 이해 **질문** 신호 → 카드 초고 안내 (규약 §3-quater)
# (5) "막혔다" 와 다른 축이다. 질문은 답한 김에 박제하지 않으면 그 턴에서 휘발된다.
run_card() {
  local name="$1" expect="$2" prompt="$3"
  local out
  out="$(python3 -c "
import json,sys; print(json.dumps({'prompt':sys.argv[1],'cwd':'/tmp'}))
" "$prompt" | bash "$MS" 2>/dev/null)"
  local got="no"; printf '%s' "$out" | grep -q "카드 초고" && got="yes"
  if [ "$got" = "$expect" ]; then
    printf '  ✓ %s (카드안내=%s)\n' "$name" "$got"; pass=$((pass+1))
  else
    printf '  ✗ %s — expected %s, got %s\n' "$name" "$expect" "$got"; fail=$((fail+1))
  fi
}
# ⚠️ 회귀 지점: 매칭되는 스킬이 하나도 없는 순수 질문. 예전 구조는 여기서 조기 종료했고,
#    정작 박제가 가장 필요한 턴이 이 턴이다.
run_card "순수 질문(스킬 매칭 0) → 안내"     yes "AppLock 이 뭐임?"
run_card "\"왜 이렇게\" → 안내"              yes "여기 왜 이렇게 짰어?"
run_card "\"어떻게 동작\" → 안내"            yes "이 스케줄러 어떻게 동작해"
run_card "\"차이점\" → 안내"                 yes "둘의 차이점이 뭐지"
run_card "막힘 신호도 질문 축으로 취급"        yes "이거 이해가 안 돼"
run_card "일반 작업 지시 → 안내 없음"         no  "이 함수 이름 바꿔줘"
run_card "커밋 요청 → 안내 없음"             no  "커밋하고 푸시해줘"
# 적대 검증 실측: 초기 정규식은 자연스러운 질문 12/12 를 놓치고 작업 지시 10/10 을 오탐했다.
# (주석이 근거로 든 예시 "이거 왜 이래?" 조차 자기 규칙에 안 걸렸다.)
run_card "\"왜 이래\" → 안내"                yes "이거 왜 이래?"
run_card "\"어디에 쓰\" → 안내"              yes "이 옵션 어디에 쓰는 거야"
run_card "\"역할이 뭐\" → 안내"              yes "이 함수 역할이 뭐지"
run_card "\"의도가 궁금\" → 안내"            yes "이 코드 의도가 궁금해"
run_card "\"왜 …골랐\" → 안내"               yes "왜 이 방식을 골랐어"
# 오탐 억제 — 질문 어휘가 있어도 **작업 지시**면 안내하지 않는다.
# 매 턴 "저장할까요?" 로 턴이 끊기면 결국 무시하게 되고, 무시되는 주입은 없는 것과 같다.
run_card "질문어휘+고쳐줘 → 안내 없음"        no  "이 API 가 왜 이렇게 느린지 프로파일링해서 고쳐줘"
run_card "질문어휘+문서에 써줘 → 안내 없음"    no  "README 에 이 스크립트가 뭐하는 건지 설명해 줘"
run_card "질문어휘+주석 달아줘 → 안내 없음"    no  "이 함수 뭐하는지 주석 달아줘"
run_card "질문어휘+순서 바꿔줘 → 안내 없음"    no  "이 테스트가 왜 이런 순서로 도는지 확인하고 순서 바꿔줘"
# 억제가 과하면 안 된다 — 파일 이름이 주어로 쓰인 질문은 살아야 한다
run_card "\"readme 가 뭐하는 파일\" → 안내"   yes "readme 가 뭐하는 파일이야?"
# 질문만 있는 턴이라도 스킬 추천 헤더는 안 나와야 한다 (없는 추천을 만들지 마라)
out_q="$(python3 -c "
import json,sys; print(json.dumps({'prompt':'AppLock 이 뭐임?','cwd':'/tmp'}))
" | bash "$MS" 2>/dev/null)"
if ! printf '%s' "$out_q" | grep -q "관련 개인 매뉴얼"; then
  printf '  ✓ 스킬 매칭 0 이면 매뉴얼 헤더는 안 찍는다\n'; pass=$((pass+1))
else
  printf '  ✗ 추천할 스킬이 없는데 매뉴얼 헤더가 찍힘\n'; fail=$((fail+1))
fi

echo "[mmd2svg — mermaid 굽기 헬퍼]"
MM="$REPO_DIR/bin/mmd2svg.sh"
if [ -x "$MM" ] && bash -n "$MM" 2>/dev/null; then
  echo "  ✓ 실행권한 + 문법"; pass=$((pass+1))
else
  echo "  ✗ 실행권한 또는 문법 오류"; fail=$((fail+1))
fi
out="$(bash "$MM" 2>&1)"; ec=$?
if [ "$ec" -ne 0 ] && printf '%s' "$out" | grep -q "사용법"; then
  echo "  ✓ 인자 없음 → 사용법 출력 + 비정상 종료 (exit=$ec)"; pass=$((pass+1))
else
  echo "  ✗ 인자 없을 때 처리 미흡 (exit=$ec)"; fail=$((fail+1))
fi
out="$(bash "$MM" "$tmproot/없는파일.mmd" 2>&1)"; ec=$?
if [ "$ec" -ne 0 ] && printf '%s' "$out" | grep -q "입력 파일이 없다"; then
  echo "  ✓ 없는 입력 → 렌더 전에 차단"; pass=$((pass+1))
else
  echo "  ✗ 없는 입력을 그냥 넘김"; fail=$((fail+1))
fi

echo "[check-understand — 나열형 구조도 탐지]"
CU="$REPO_DIR/bin/check-understand.sh"
mkcase() { printf '%s' "$2" > "$tmproot/$1"; }
# 나열형: 같은 클래스 박스 7개 + 신규/기존 구분 없음 → 지적
mkcase "bad-이해.html" "<h2>1 구조</h2>$(for i in 1 2 3 4 5 6 7; do printf '<div class="layer"><div>x</div></div>'; done)<h2>5 퀴즈</h2>👀"
# 관계형: 분기 + 신규 배지 + 캡션 → 통과
mkcase "good-이해.html" '<span id="pgQuestion">q</span><textarea id="pgPredict"></textarea><h2>1 구조</h2><div class="dk"><div class="node new">신규</div><div class="cond">조건</div><div class="arm yes">참</div><div class="arm no">거짓</div></div><p>👀 보실 곳</p><h2>4 코드</h2><h2>5 퀴즈</h2><button id="asExport">x</button>'
# 놀이터(대상 아님) → 건너뜀
mkcase "play.html" '<h2>시뮬레이터</h2><div class="x"></div>'
chk() {
  local name="$1" file="$2" expexit="$3" want="$4"
  local out; out="$(bash "$CU" "$tmproot/$file" 2>&1)"; local ec=$?
  if [ "$ec" -eq "$expexit" ] && printf '%s' "$out" | grep -q "$want"; then
    printf '  ✓ %s (exit=%d)\n' "$name" "$ec"; pass=$((pass+1))
  else
    printf '  ✗ %s — exit=%d, want %s / %s\n' "$name" "$ec" "$expexit" "$want"; fail=$((fail+1))
  fi
}
chk "나열형 구조도 → 지적"        "bad-이해.html"  1 "나열이다"
chk "분기+신규구분 → 통과"        "good-이해.html" 0 "차단 사유 없음"
chk "이해 산출물 아님 → 건너뜀"    "play.html"      0 "건너뛴다"
# 답안 보존 모듈 누락 탐지 (퀴즈가 있는데 저장 수단이 없으면 답이 날아간다)
mkcase "noans-이해.html" '<p>최종 판정은 AI 채점</p><h2>1 구조</h2><div class="dk"><div class="node new">신규</div><div class="cond">조건</div><div class="arm yes">참</div></div><p>👀</p><h2>5 퀴즈</h2><textarea id="ta0"></textarea>'
mkcase "hasans-이해.html" '<p>최종 판정은 AI 채점</p><span id="pgQuestion">q</span><textarea id="pgPredict"></textarea><h2>1 구조</h2><div class="dk"><div class="node new">신규</div><div class="cond">조건</div><div class="arm yes">참</div></div><p>👀</p><h2>5 퀴즈</h2><textarea id="ta0"></textarea><button id="asExport">답안 내보내기</button>'
chk "퀴즈O 저장X → 지적"          "noans-이해.html"  1 "답안 보존 모듈이 없다"
chk "퀴즈O 저장O → 통과"          "hasans-이해.html" 0 "차단 사유 없음"
# 풀어주지 않은 비유 (산출물 종류 무관 — 놀이터형에도 적용)
mkcase "vague.html" '<h2>구조</h2><p>이름표는 붙였지만 중간에서 납작해져 사슬이 끊겼다. 그래서 500 이 난다.</p>'
mkcase "clear.html" '<h2>구조</h2><p>원본 객체를 버리고 글자만 복사한다 → Unwrap 링크가 없다는 뜻입니다. <code>errors.Is</code> 가 false 가 되어 404 분기로 못 간다.</p>'
chk "안 풀어준 비유 → 지적"       "vague.html" 1 "풀어주지 않은 비유"
chk "구조로 현금화 → 통과"        "clear.html" 0 "건너뛴다"
# 퀴즈 문항의 전이 가능성 — 페이지 내부 번호를 외워야 풀리는 문항 차단
mkcase "enum-이해.html" '<p>최종 판정은 AI 채점</p><h2>1 구조</h2><div class="dk"><div class="node new">신규</div><div class="cond">조건</div><div class="arm yes">참</div></div><p>👀</p><h2>5 퀴즈</h2><p class="qtext">①(대조표 만들기)이 실패할 때만 에러를 올리는 이유는?</p><textarea id="ta0"></textarea><button id="asExport">x</button>'
mkcase "selfc-이해.html" '<p>최종 판정은 AI 채점</p><span id="pgQuestion">q</span><textarea id="pgPredict"></textarea><h2>1 구조</h2><div class="dk"><div class="node new">신규</div><div class="cond">조건</div><div class="arm yes">참</div></div><p>👀</p><h2>5 퀴즈</h2><p class="qtext">모든 건에 공통으로 쓰이는 대조표를 만드는 단계가 실패하면 요청 전체를 중단한다. 개별 항목 실패와 다르게 다루는 기준은?</p><textarea id="ta0"></textarea><button id="asExport">x</button><p>실패하는 테스트 출력</p>'
chk "번호 참조 문항 → 지적"       "enum-이해.html"  1 "페이지 내부 번호"
# 요약 줄은 참고(note) 유무로 "✓ 통과" ↔ "✓ 차단 사유 없음" 이 갈린다.
# 픽스처는 tmproot 에 있어 보관 위치 note 가 항상 붙는다 — 둘 다 받아 "지적 없음" 만 본다.
chk "맥락 자기완결 → 통과"        "selfc-이해.html" 0 "통과\|차단 사유 없음"
# 예측 관문 — 설명보다 먼저 예측을 받았는가
mkcase "nopred-이해.html" '<h2>1 구조</h2><div class="dk"><div class="node new">신규</div><div class="cond">조건</div><div class="arm yes">참</div></div><p>👀</p><h2>5 퀴즈</h2><textarea id="ta0"></textarea><button id="asExport">x</button>'
mkcase "pred-이해.html" '<p>최종 판정은 AI 채점</p><span id="pgQuestion">q</span><textarea id="pgPredict"></textarea><h2>1 구조</h2><div class="dk"><div class="node new">신규</div><div class="cond">조건</div><div class="arm yes">참</div></div><p>👀</p><h2>5 퀴즈</h2><textarea id="ta0"></textarea><button id="asExport">x</button><p>실패하는 테스트 출력</p>'
chk "예측 관문 없음 → 지적"       "nopred-이해.html" 1 "예측 관문이 없다"
chk "예측 관문 있음 → 통과"       "pred-이해.html"   0 "통과\|차단 사유 없음"
# 관문은 있는데 질문이 없으면 사용자가 "뭘 적으라는 거냐"에서 멈춘다
mkcase "noq-이해.html" '<textarea id="pgPredict"></textarea><h2>1 구조</h2><div class="dk"><div class="node new">신규</div><div class="cond">조건</div><div class="arm yes">참</div></div><p>👀</p><h2>5 퀴즈</h2><button id="asExport">x</button><p>실패하는 테스트 출력</p>'
chk "관문에 질문 없음 → 지적"     "noq-이해.html"    1 "질문이 없다"
# 주관식이 있는데 AI 채점 안내가 없으면 지적 (키워드 매칭을 판정처럼 보이게 하지 마라)
mkcase "saverdict-이해.html" '<span id="pgQuestion">q</span><textarea id="pgPredict"></textarea><h2>1 구조</h2><div class="dk"><div class="node new">신규</div><div class="cond">조건</div><div class="arm yes">참</div></div><p>👀</p><h2>5 퀴즈</h2><textarea id="ta0"></textarea><button id="asExport">x</button><p>실패하는 테스트 출력</p>'
chk "주관식+AI채점 안내 없음 → 지적"  "saverdict-이해.html" 1 "AI 채점.*안내가 없다"
# 결함 찾기 슬롯 — 3문항 이상인데 없으면 참고 경고 (차단 아님: 마커 기반이라 우선 무르게)
mkcase "nodefect-이해.html" '<p>최종 판정은 AI 채점</p><span id="pgQuestion">q</span><textarea id="pgPredict"></textarea><h2>1 구조</h2><div class="dk"><div class="node new">신규</div><div class="cond">조건</div><div class="arm yes">참</div></div><p>👀</p><h2>5 퀴즈</h2><p class="qtext">첫째 문항인가?</p><p class="qtext">둘째 문항인가?</p><p class="qtext">셋째 문항인가?</p><textarea id="ta0"></textarea><button id="asExport">x</button><p>실패하는 테스트 출력</p>'
mkcase "defect-이해.html" '<p>최종 판정은 AI 채점</p><span id="pgQuestion">q</span><textarea id="pgPredict"></textarea><h2>1 구조</h2><div class="dk"><div class="node new">신규</div><div class="cond">조건</div><div class="arm yes">참</div></div><p>👀</p><h2>5 퀴즈</h2><p class="qtext">첫째 문항인가?</p><p class="qtext">둘째 문항인가?</p><span class="tag">결함 찾기</span><p class="qtext">어느 쪽이 진짜인가?</p><textarea id="ta0"></textarea><button id="asExport">x</button><p>실패하는 테스트 출력</p>'
out_nd="$(bash "$CU" "$tmproot/nodefect-이해.html" 2>&1)"; ec_nd=$?
if [ "$ec_nd" -eq 0 ] && printf '%s' "$out_nd" | grep -q "결함 찾기 문항이 없다"; then
  printf '  ✓ 3문항+결함슬롯 없음 → 참고 경고 (exit=0)\n'; pass=$((pass+1))
else
  printf '  ✗ 3문항+결함슬롯 없음 — exit=%d, 경고 유무 확인 실패\n' "$ec_nd"; fail=$((fail+1))
fi
out_d="$(bash "$CU" "$tmproot/defect-이해.html" 2>&1)"
if ! printf '%s' "$out_d" | grep -q "결함 찾기 문항이 없다"; then
  printf '  ✓ 결함 찾기 tag 있음 → 경고 없음\n'; pass=$((pass+1))
else
  printf '  ✗ 결함 찾기 tag 있는데 경고가 남\n'; fail=$((fail+1))
fi

# --- 경량 트랙 페이지가 오탐되지 않는가 --------------------------------------
# light = 예측 관문 + 구조 그림 1장 + 결함 찾기 1문항, **§코드 없음**.
# 검사기의 순서 검사(§구조 vs §코드)와 중복 note 는 둘 다 있을 때만 도는 구조라
# 로직 변경 없이 통과해야 한다. 그 성질을 여기서 고정한다.
mkcase "light-이해.html" '<p>최종 판정은 AI 채점</p><span id="pgQuestion">무엇을 만들겠습니까</span><textarea id="pgPredict"></textarea><h2>1 구조</h2><div class="dk"><div class="node new">신규 pu-state</div><div class="cond">필드 수</div><div class="arm yes">6필드</div><div class="arm no">구버전 3필드</div></div><p>👀 보실 곳: 구버전이 어디로 흡수되는지</p><h2>2 퀴즈</h2><span class="tag">결함 찾기</span><p class="qtext">두 구현 중 머지된 쪽은? 가짜를 배포하면 어떤 상태 파일에서 무엇이 사라지나</p><textarea id="ta0"></textarea><button id="asExport">답안 내보내기</button><p>실패하는 테스트 출력</p>'
chk "경량 페이지(§코드 없음) → 통과" "light-이해.html" 0 "통과\|차단 사유 없음"
out_l="$(bash "$CU" "$tmproot/light-이해.html" 2>&1)"
if ! printf '%s' "$out_l" | grep -q "결함 찾기 문항이 없다"; then
  printf '  ✓ 경량 1문항 → 결함슬롯 경고 없음 (3문항 이상에서만 도는 규칙)\n'; pass=$((pass+1))
else
  printf '  ✗ 경량 1문항인데 결함슬롯 경고가 남 (완주율을 깎는 오탐)\n'; fail=$((fail+1))
fi

# --- 보관 위치 참고 (차단 아님) ----------------------------------------------
# `/tmp` 는 재부팅이면 사라지는데 3일 뒤 간격 반복으로 다시 열 물건이다.
# 이미 만들어 둔 산출물을 하드 실패시키면 "고치라는데 고칠 게 없는" 상태가 되므로 note 로 둔다.
if printf '%s' "$out_l" | grep -q "보관 위치가"; then
  printf '  ✓ ~/Documents/이해/ 밖 → 참고 안내 (차단 아님)\n'; pass=$((pass+1))
else
  printf '  ✗ 보관 위치 안내가 안 나옴\n'; fail=$((fail+1))
fi
# 놀이터(구조 검사 건너뛰는 분기)에서도 위치 규칙은 살아 있어야 한다
out_p="$(bash "$CU" "$tmproot/play.html" 2>&1)"
if printf '%s' "$out_p" | grep -q "보관 위치가"; then
  printf '  ✓ 놀이터 분기에서도 위치 안내가 살아 있다\n'; pass=$((pass+1))
else
  printf '  ✗ 놀이터 분기에서 위치 안내가 버려짐 (규칙이 반쪽)\n'; fail=$((fail+1))
fi
# 경계 검사 — 접두사만 같은 다른 디렉토리(`이해-old`, `이해백업`)가 통과하면 안 된다.
# HOME 이 격리돼 있으므로 격리 HOME 밑에 만들어 실제 판정을 본다.
mkdir -p "$HOME/Documents/이해" "$HOME/Documents/이해-old"
cp "$tmproot/light-이해.html" "$HOME/Documents/이해/ok-이해.html"
cp "$tmproot/light-이해.html" "$HOME/Documents/이해-old/x-이해.html"
if ! bash "$CU" "$HOME/Documents/이해/ok-이해.html" 2>&1 | grep -q "보관 위치가"; then
  printf '  ✓ ~/Documents/이해/ 안 → 위치 안내 없음\n'; pass=$((pass+1))
else
  printf '  ✗ 올바른 위치인데 위치 안내가 뜸\n'; fail=$((fail+1))
fi
if bash "$CU" "$HOME/Documents/이해-old/x-이해.html" 2>&1 | grep -q "보관 위치가"; then
  printf '  ✓ ~/Documents/이해-old/ → 위치 안내 (접두사 일치로 통과시키지 않는다)\n'; pass=$((pass+1))
else
  printf '  ✗ 접두사만 같은 디렉토리가 통과함 (경계에 os.sep 누락)\n'; fail=$((fail+1))
fi

echo "[telemetry — env 오버라이드]"
tlog="$tmproot/tele_direct/custom.log"
( HARNESS_TELEMETRY_LOG="$tlog" bash -c ". \"$REPO_DIR/hooks/lib/telemetry.sh\"; harness_log_hook probe Evt ran" )
if [ -f "$tlog" ]; then
  echo "  ✓ telemetry HARNESS_TELEMETRY_LOG 존중 (writer↔reader 경로 일치)"; pass=$((pass+1))
else
  echo "  ✗ telemetry HARNESS_TELEMETRY_LOG 무시됨"; fail=$((fail+1))
fi

echo ""
echo "결과: PASS=$pass FAIL=$fail SKIP=$skip"
[ "$fail" -eq 0 ] || exit 1
