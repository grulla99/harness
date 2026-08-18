#!/usr/bin/env bash
# PR 이해 3단계(설명서 → 퀴즈 → 놀이터)를 PR 생성 시점에 강제하는 훅.
#
# 두 이벤트를 한 스크립트가 처리한다 (stdin JSON 의 hook_event_name 으로 분기):
#   PostToolUse(Bash) — `gh pr create` 가 **성공**하면(응답에 PR URL) 상태를 열고 3단계를 주입
#   Stop             — explainer 단계면 1회 차단(exit 2), 그 외 미완료는 넛지(exit 0)
#
# ⚠️ 차단 가능 여부의 기준: **막힌 것을 AI 가 혼자 풀 수 있는가.**
#    설명서·퀴즈 생성은 사용자 입력이 필요 없으므로 차단해도 안전하다.
#    반대로 퀴즈 채점 대기 중에 차단하면 "턴이 끝나야 답을 받는데 답을 못 받아
#    턴을 못 끝내는" 영구 교착이 된다. 단계별로 다르게 다루는 이유가 이것이다.
#
# 상태 파일: <cwd>/.harness/pr-understand.state (없으면 전역 폴백)
#            형식: <stage>\t<pr_url>\t<opened_at>\t<blocks>\t<track>\t<score>
#            stage:  explainer | quiz | scored | done
#            blocks: Stop 차단 누적 횟수 (1 이면 더 막지 않는다)
#            track:  full | light  (경량 트랙 = 구조 그림 1장 + 결함찾기 1문항)
#            score:  맞은수/전체 (예 4/5). scored 진입 시 기록. 미채점은 "-"
#
# ⚠️ 하위호환: 5·6번 필드는 나중에 붙었다. 구버전 상태 파일(3·4필드)이 실제로 남아 있고
#    `cut -f5` 는 그 경우 빈 문자열을 돌려준다 → 빈 값은 track=full, score=- 로 흡수한다.
#    쓸 때는 항상 6필드로 쓴다. 문서에는 `bin/pu-state.sh` 만 안내한다 —
#    직접 printf 로 쓰라고 안내하면 필드가 늘 때마다 뒤쪽이 잘려 나간다.

set -u

_telemetry_lib="$(dirname "$0")/lib/telemetry.sh"
[ -r "$_telemetry_lib" ] && . "$_telemetry_lib" && harness_log_hook "pr-understand" "PostToolUse|Stop" ran

input="$(cat)"

_field() {
  printf '%s' "$input" | python3 -c "
import sys, json
try:
    d = json.load(sys.stdin)
except Exception:
    sys.exit(0)
key = '$1'
if key == 'command':
    print((d.get('tool_input') or {}).get('command', '') or '')
elif key == 'response':
    print(json.dumps(d.get('tool_response') or '', ensure_ascii=False))
else:
    print(d.get(key, '') or '')
" 2>/dev/null || true
}

event="$(_field hook_event_name)"
cwd="$(_field cwd)"

state_file() {
  if [ -n "$cwd" ] && [ -d "$cwd" ] && mkdir -p "$cwd/.harness" 2>/dev/null; then
    printf '%s\n' "$cwd/.harness/pr-understand.state"
  else
    local g="$HOME/.claude/workspace/.global-harness"
    mkdir -p "$g" 2>/dev/null || { printf '%s\n' ""; return; }
    printf '%s\n' "$g/pr-understand.state"
  fi
}

# --- Stop: explainer 는 1회 차단, 그 외는 넛지 --------------------------------
#
# 차단 가능 여부는 "막힌 것을 AI 가 혼자 풀 수 있는가" 로 갈린다:
#   explainer  → ① 설명서 + ② 퀴즈 HTML 생성은 **사용자 입력이 필요 없다.**
#                AI 혼자 끝낼 수 있으므로 차단이 곧 해결로 이어진다 → exit 2 (단 1회)
#   quiz       → 사용자가 답해야 진행된다. 차단하면 "턴이 끝나야 답을 받는데
#                답을 못 받아 턴을 못 끝내는" 영구 교착 → 넛지만 (exit 0)
#   scored     → 놀이터는 AI 가 만들 수 있지만 필요 여부가 오답 수에 달렸다 → 넛지만
#
# 왜 1회뿐인가: 주입을 무시하는 상황(2026-08-11 PR 2건 실측)을 한 번은
# 강제로 되돌리되, AI 가 끝내 수행하지 못할 때 세션이 잠기면 안 된다.
# 차단 횟수는 상태 파일 4번째 필드에 누적한다.
if [ "$event" = "Stop" ]; then
  # python 의 bool 은 "True" 로 찍힌다. JSON 문자열로 온 "true" 도 함께 받는다.
  case "$(_field stop_hook_active)" in True|true) exit 0 ;; esac
  sf="$(state_file)"; [ -n "$sf" ] && [ -f "$sf" ] || exit 0
  # `cut -s` 가 핵심이다. `-s` 없이는 **구분자가 없는 줄을 통째로 반환**해서
  # (`printf 'explainer\n' | cut -f5` → "explainer") track 자리에 stage 가 들어가고,
  # 그 값을 되쓰면 상태 파일이 파괴된다. `-s` 면 탭 없는 줄은 아무것도 안 내놓는다
  # → stage 가 빈 문자열이 되어 아래 `case` 에서 조용히 exit 0 (파일 불변).
  stage="$(cut -s -f1 "$sf" 2>/dev/null)"
  pr="$(cut -s -f2 "$sf" 2>/dev/null)"
  opened="$(cut -s -f3 "$sf" 2>/dev/null)"
  blocks="$(cut -s -f4 "$sf" 2>/dev/null)"
  case "$blocks" in ''|*[!0-9]*) blocks=0 ;; esac
  # 구버전(3·4필드) 상태 파일은 여기서 빈 문자열이 온다 → 기본값으로 흡수한다
  track="$(cut -s -f5 "$sf" 2>/dev/null)"; [ -n "$track" ] || track=full
  score="$(cut -s -f6 "$sf" 2>/dev/null)"; [ -n "$score" ] || score="-"
  # 빈 필드를 그대로 되쓰면 연속 탭이 생기고, 그걸 `read` 로 읽는 쪽에서 필드가 밀린다.
  # 쓰기 전에 반드시 자리표시자로 채운다 (빈 필드를 만들지 않는 것이 계약이다).
  [ -n "$opened" ] || opened="-"
  [ -n "$pr" ] || pr="-"
  # 완료 기록 + 간격 반복(3일 뒤 재확인).
  # 설명 직후의 퀴즈 점수는 지속되는 이해를 과대평가한다 — 답이 바로 위 스크롤에 있고
  # 시간 간격이 0 인 가장 쉬운 조건이기 때문. 며칠 뒤 다시 묻는 것이 파지(retention)를 본다.
  LOG="$HOME/.claude/workspace/.global-harness/understand-log.tsv"
  # PR URL 형태일 때만 기록한다. `-` 나 빈 값이 들어가면 **영원히 완료할 수 없는 항목**이
  # 로그에 남아 매 세션 "3일 지난 PR 이 있다: -" 넛지가 뜬다 (손으로 지울 때까지).
  case "$stage|$pr" in
    "done|http"*"/pull/"*)
      mkdir -p "$(dirname "$LOG")" 2>/dev/null
      grep -qF "	$pr	" "$LOG" 2>/dev/null || \
        printf '%s\t%s\t%s\n' "$(date -u +%Y-%m-%d)" "$pr" "${cwd:-}" >> "$LOG" 2>/dev/null
      ;;
  esac
  if [ -f "$LOG" ]; then
    due="$(python3 - "$LOG" <<'PY' 2>/dev/null
import sys, datetime
today = datetime.date.today()
for line in open(sys.argv[1], errors="replace"):
    parts = line.rstrip("\n").split("\t")
    if len(parts) < 2 or parts[0].startswith("#"):
        continue
    try:
        d = datetime.date.fromisoformat(parts[0])
    except ValueError:
        continue
    if (today - d).days >= 3:
        print(parts[1]); break
PY
)"
    if [ -n "$due" ]; then
      cat <<EOF
─────────────────────────────────────────
🔁 간격 반복 — 3일 지난 PR 이 있다: $due
   그때 이해했다고 넘어간 내용이 지금도 남아 있는지 2문항만 확인할 시점이다.
   \`/이해 $due\` (재출제) 또는 넘어가려면 아래에서 그 줄을 지운다:
     $LOG
─────────────────────────────────────────
EOF
    fi
  fi

  case "$stage" in
    ""|done) exit 0 ;;
  esac

  if [ "$stage" = "explainer" ] && [ "$blocks" -lt 1 ]; then
    # 6필드로 되쓴다. 4필드만 쓰면 여기서 track/score 가 잘려 나간다.
    #
    # ⚠️ **차단은 쓰기 성공에 종속된다 (fail-open).** 쓰기가 실패하면 blocks 가 영원히 0 이라
    #    매 Stop 마다 차단되고 세션이 잠긴다 — 규약이 명시한 "AI 가 끝내 수행 못 해도 세션이
    #    잠기면 안 된다" 가 정확히 깨지는 지점이다. 읽기 전용 권한·디스크 풀·소유자 불일치
    #    전부 같은 결과라서, 못 세면 안 막는다.
    if ! printf '%s\t%s\t%s\t%s\t%s\t%s\n' \
         "$stage" "$pr" "$opened" "$((blocks + 1))" "$track" "$score" > "$sf" 2>/dev/null; then
      exit 0
    fi
    cat >&2 <<EOF
📖 PR 이해 3단계가 시작되지 않았다 — $pr

PR 을 만들고 링크만 보고한 채 턴을 끝내려 했다. 규약(harness.md §3-ter)상 여기서 멈춘다.
① 설명서와 ② 퀴즈 HTML 은 **사용자 입력 없이 지금 만들 수 있다.** 그래서 이 단계만 차단한다.

지금 할 것 — 슬래시 명령 \`/이해\` (또는 skill \`pr-understand\`) 를 실행해서
**설명서와 퀴즈를 담은 HTML 한 페이지**를 만들고 \`open\` 으로 띄운다.
저장 위치는 \`~/Documents/이해/YYYY-MM-DD-<slug>-이해.html\` (없으면 디렉토리 생성).

먼저 **트랙**을 정한다 — 규모에 맞지 않는 무거운 절차가 완주를 막는다:
  변경 200줄 미만 AND 파일 5개 미만 AND 위험영역(인증/권한·데이터 이관·과금·외부연동) 아님
    → **light**: 예측 관문 + 구조 그림 1장 + 결함 찾기 1문항
  그 외 → **full**: 예측 관문 → 전제 용어 → 구조 → 요약 → 직관 → 코드 → 퀴즈 3~5문항
  (\`gh pr view $pr --json additions,deletions,changedFiles\` 로 재면 된다)

그 뒤 상태를 넘긴다 (**직접 printf 로 쓰지 마라 — 필드가 잘린다**):
  ~/Code/harness/bin/pu-state.sh quiz --track light --file "$sf"

이 차단은 **1회뿐**이다. 다음 Stop 부터는 막지 않는다.
EOF
    exit 2
  fi

  case "$stage" in
    explainer) todo="① 설명서를 아직 주지 않았다 (이미 1회 차단했으므로 더는 막지 않는다)" ;;
    quiz)      todo="② 퀴즈 채점이 안 끝났다 (사용자 답변 대기 중이면 정상)" ;;
    scored)    todo="③ 오답이 많았다면 놀이터 HTML 을 만들어야 한다" ;;
    *)         todo="3단계가 끝나지 않았다" ;;
  esac
  case "$track" in
    light) hint="트랙 light — 구조 그림 1장 + 결함 찾기 1문항이면 충분하다" ;;
    *)     hint="트랙 full — 작은 변경이면 light 로 내려도 된다 (200줄·5파일 미만, 위험영역 아님)" ;;
  esac
  cat <<EOF
─────────────────────────────────────────
📖 PR 이해 3단계 미완료 — $pr
   $todo
   $hint
   이어가려면 skill: pr-understand / 끝났으면 상태를 닫아라 (**printf 직접 금지**):
     ~/Code/harness/bin/pu-state.sh scored --score 4/5 --file "$sf"   # 채점 결과 기록
     ~/Code/harness/bin/pu-state.sh done --file "$sf"                 # 전부 끝
─────────────────────────────────────────
EOF
  exit 0
fi

# --- PostToolUse: gh pr create 성공 감지 --------------------------------------
[ "$event" = "PostToolUse" ] || exit 0

command_text="$(_field command)"
# ⚠️ **명령 위치에서만** 매칭한다 (줄머리 또는 `;` `&` `|` `(` 뒤).
#    예전엔 명령문 어디든 `gh pr create` 문자열만 있으면 매칭했는데, 2026-08-18 검증 중
#    `grep -B2 "gh pr create" tests/run.sh` **읽기 명령 한 번이** 이 훅을 오발시켜
#    실사용 상태 파일을 `done|…/pull/11` → `explainer|…/pull/3` 로 덮어썼다.
#    (명령문에 그 문자열이 있고, grep 출력에 픽스처 PR URL 이 섞여 있었다.)
#    따옴표 뒤는 매칭하지 않으므로 `grep "gh pr create"` 류는 걸러진다.
printf '%s' "$command_text" | grep -Eq '(^|[;&|(])[[:space:]]*gh[[:space:]]+pr[[:space:]]+create' || exit 0

# 성공 판정은 종료코드가 아니라 **응답에 찍힌 PR URL** 로 한다.
# gh 는 실패해도 0 을 반환하는 경로가 있고, 반대로 PR 은 만들어졌는데
# 후속 파이프(tail 등)가 실패할 수도 있어 URL 이 가장 정확한 신호다.
pr_url="$(_field response | grep -oE 'https://github\.com/[^"[:space:]\\]+/pull/[0-9]+' | head -1)"
[ -n "$pr_url" ] || exit 0

sf="$(state_file)"
# 같은 PR 이 이미 done 이면 되열지 않는다. PostToolUse 는 Bash 호출이 **끝난 뒤** 돌므로,
# "PR 생성 + done 기록"을 한 호출에 담으면 이 훅이 그 done 을 explainer 로 덮어쓴다
# (2026-08-13 실측 — 내 차단에 내가 걸린 원인). done 은 사용자 결정이니 훅이 이기면 안 된다.
#
# 2026-08-18 확장: `done` 뿐 아니라 **어떤 stage 든** 같은 URL 이면 되열지 않는다.
# `done` 만 막던 시절엔 `quiz`/`scored` 진행분이 오발 한 번에 `explainer` 로 리셋되고
# blocks 도 0 으로 돌아가 **같은 PR 을 다시 차단**했다 (= "PR 당 1회" 규약 위반).
# 진행 중인 상태를 뒤로 되돌리는 것은 어떤 경우에도 이득이 없다.
if [ -n "$sf" ] && [ -f "$sf" ]; then
  case "$(cut -s -f2 "$sf" 2>/dev/null)" in
    "$pr_url") exit 0 ;;
  esac
fi
# 4번째 필드는 Stop 차단 누적 횟수 (0 으로 시작), 5·6번은 트랙·점수 (아직 미정)
[ -n "$sf" ] && printf 'explainer\t%s\t%s\t0\t-\t-\n' "$pr_url" "$(date -u +%Y-%m-%dT%H:%M:%SZ)" > "$sf"

cat <<EOF
─────────────────────────────────────────
📖 PR 이해 3단계 (필수) — $pr_url

PR 을 만들었으면 **끝이 아니다**. 검증은 AI 에 맡기고 이해는 사용자가 챙긴다.
지금 skill \`pr-understand\` 를 호출해 아래 순서를 그대로 수행하라.

먼저 **트랙**을 정한다 (무거운 0% 보다 가벼운 100%):
  \`gh pr view $pr_url --json additions,deletions,changedFiles\` 로 규모를 재고,
  **200줄 미만 AND 5파일 미만 AND 위험영역 아님** 이면 → light
  위험영역 = 인증/권한 · 데이터 이관 · 과금 · 외부연동 (작아도 full)

  ① 설명서 — 구조부터, 그림으로. 코드는 맨 마지막
             light 면 **예측 관문 + 구조 그림 1장** 으로 끝낸다 (§코드 생략)
  ② 퀴즈   — light 1문항(결함 찾기) / full 3~5문항. **다 맞히기 전엔 정답 비공개.**
             틀리면 정답 대신 "무엇을 이해하지 못했는지"를 짚어주고 다시 묻는다
  ③ 놀이터 — ②에서 2개 이상 틀렸으면 **필수**. 상호작용 HTML 파일 하나.
             서비스 코드는 절대 건드리지 않는다

산출물은 \`~/Documents/이해/\` 에 남긴다 (\`/tmp\` 는 재부팅이면 사라진다).

단계를 마칠 때마다 상태를 갱신하라 — **printf 로 직접 쓰지 마라. 필드가 잘린다**:
  ~/Code/harness/bin/pu-state.sh quiz --track light --file "$sf"
  ~/Code/harness/bin/pu-state.sh scored --score 1/1 --file "$sf"
  ~/Code/harness/bin/pu-state.sh done --file "$sf"
─────────────────────────────────────────
EOF
exit 0
