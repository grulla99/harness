#!/usr/bin/env bash
# pr-understand 상태 파일을 **필드 보존하며** 갱신하는 유일한 도구.
#
#   pu-state.sh <stage> [--track full|light] [--score 4/5] [--pr URL] [--file PATH]
#   pu-state.sh --show [--file PATH]
#
# 형식 (TAB 구분, 항상 6필드로 쓴다):
#   <stage>  <pr_url>  <opened_at>  <blocks>  <track>  <score>
#
# 왜 도구로 만들었나 — 예전엔 문서 곳곳이 `printf 'done\t%s\t-\n'` 같은 **3필드
# 템플릿**을 안내했다. 필드를 늘리면 그 안내를 그대로 따른 순간 뒤쪽 필드가 잘려
# 나간다. 포맷을 아는 곳을 여기 하나로 모아 그 사고를 구조적으로 막는다.
# (2026-08-13: 상태 파일을 직접 쓰다 PR 생성과 같은 Bash 호출에 담아 자기 훅에 걸린 전례)
#
# 주지 않은 필드는 기존 값을 그대로 둔다. blocks(차단 누적)·opened_at 은 이 도구가
# 절대 건드리지 않는다 — 훅의 소관이다.

set -eu

stage=""; track=""; score=""; pr=""; file=""; show=0

die() { printf 'pu-state: %s\n' "$1" >&2; exit 1; }
# 값을 빠뜨리면 다음 옵션이 값으로 먹혀 엉뚱한 에러가 난다 (`--score --file x`).
need() { case "${2-}" in ''|--*) die "$1 값이 없다" ;; esac; }

while [ $# -gt 0 ]; do
  case "$1" in
    --show)  show=1; shift ;;
    --track) need --track "${2-}"; track="$2"; shift 2 ;;
    --score) need --score "${2-}"; score="$2"; shift 2 ;;
    --pr)    need --pr    "${2-}"; pr="$2";    shift 2 ;;
    --file)  need --file  "${2-}"; file="$2";  shift 2 ;;
    -h|--help)
      sed -n '2,9p' "$0" | sed 's/^# \{0,1\}//'
      exit 0 ;;
    -*) die "모르는 옵션: $1" ;;
    *)  [ -z "$stage" ] || die "stage 를 두 번 줬다: $stage, $1"; stage="$1"; shift ;;
  esac
done

[ -n "$file" ] || file="$PWD/.harness/pr-understand.state"

# --- 기존 값 읽기 (필드가 모자라면 빈 문자열 → 아래에서 기본값으로 흡수) --------
#
# ⚠️ `IFS=$'\t' read` 를 쓰면 **안 된다.** 탭은 IFS 공백류라 연속 탭이 하나로 접히고,
#    빈 필드가 있으면 뒤 필드가 통째로 왼쪽으로 밀린다:
#      printf 'a\t\tb\tc\td\te' → f1=a f2=b f3=c f4=d f5=e f6=(빈)
#    실제로 이 경로로 blocks 자리에 track 값("full")이 들어가 차단 카운터가 비숫자가 되고,
#    0 으로 흡수되어 **같은 PR 이 두 번 차단**됐다. 필드 유실을 막으려고 만든 도구가
#    자기 자신에서 필드를 유실시킨 셈이다 (2026-08-18 적대 검증).
#    awk -F'\t' 는 빈 필드를 보존한다.
_field_at() { awk -F'\t' -v n="$1" 'NR==1 { if (NF >= n) printf "%s", $n }' "$file"; }

c_stage=""; c_pr=""; c_opened=""; c_blocks=""; c_track=""; c_score=""
if [ -f "$file" ] && [ -s "$file" ]; then
  # 구분자가 없는 줄은 상태 파일이 아니다. 통째로 stage 로 읽어들이면 조용히 데이터를 잃는다.
  if ! head -1 "$file" | grep -q "$(printf '\t')"; then
    die "상태 파일 형식이 아니다 (첫 줄에 탭이 없다): $file — 손으로 고치거나 지운 뒤 다시 열어라"
  fi
  c_stage="$(_field_at 1)"; c_pr="$(_field_at 2)";     c_opened="$(_field_at 3)"
  c_blocks="$(_field_at 4)"; c_track="$(_field_at 5)"; c_score="$(_field_at 6)"
fi

if [ "$show" = 1 ]; then
  [ -f "$file" ] || die "상태 파일이 없다: $file"
  printf 'file:   %s\nstage:  %s\npr:     %s\nopened: %s\nblocks: %s\ntrack:  %s\nscore:  %s\n' \
    "$file" "$c_stage" "$c_pr" "${c_opened:--}" "${c_blocks:-0}" "${c_track:-full}" "${c_score:--}"
  exit 0
fi

[ -n "$stage" ] || die "stage 가 필요하다 (explainer|quiz|scored|done). 사용법은 --help"
case "$stage" in
  explainer|quiz|scored|done) ;;
  *) die "모르는 stage: $stage (explainer|quiz|scored|done)" ;;
esac
case "$track" in
  ""|full|light|-) ;;
  *) die "모르는 track: $track (full|light)" ;;
esac
case "$score" in
  ""|-) ;;
  *[0-9]/[0-9]*) printf '%s' "$score" | grep -Eq '^[0-9]+/[0-9]+$' || die "score 형식은 맞은수/전체 (예 4/5): $score" ;;
  *) die "score 형식은 맞은수/전체 (예 4/5): $score" ;;
esac
# 탭·개행이 들어가면 6필드 계약이 깨진다 (탭 하나면 7필드, 개행이면 두 줄).
# ⚠️ 개행은 `case` 패턴으로 못 잡는다 — `$(printf '\n')` 은 명령 치환이 후행 개행을
#    잘라내 **빈 문자열**이 되고, 그러면 `*""*` 가 모든 값에 매칭돼 전부 거부된다.
case "$pr" in
  *"$(printf '\t')"*) die "--pr 에 탭이 들어갈 수 없다 (6필드 계약이 깨진다)" ;;
esac
if [ "$(printf '%s' "$pr" | wc -l | tr -d ' ')" != "0" ]; then
  die "--pr 에 개행이 들어갈 수 없다 (상태 파일이 두 줄이 된다)"
fi

# --- 병합 — 주지 않은 것은 기존 값, 기존 값도 없으면 기본값 --------------------
# 빈 track 을 full 로 흡수하는 것이 구버전(3·4필드) 상태 파일의 하위호환 지점이다.
out_pr="${pr:-$c_pr}"
out_track="${track:-${c_track:-full}}"
out_score="${score:-${c_score:--}}"
[ -n "$out_score" ] || out_score="-"
# `set -e` 에서 `[ ] && x` 는 조건이 거짓일 때 리스트 상태가 1 이 된다. if 로 쓴다.
if [ "$out_track" = "-" ]; then out_track="full"; fi

# PR URL 없이 상태를 쓰면 훅이 "3일 지난 PR 이 있다: -" 를 **영원히** 넛지한다
# (완료 처리할 대상이 없어서 로그에서 손으로 지울 때까지 사라지지 않는다).
case "$out_pr" in
  ""|-) die "PR URL 이 없다 — \`--pr <URL>\` 로 주거나, 이미 열린 상태 파일 위에서 실행하라" ;;
esac

# 보존해 온 값이 오염됐을 수 있다 (구버전 파일·손편집). 비숫자 blocks 를 그대로 되쓰면
# 차단 카운터가 0 으로 흡수돼 같은 PR 이 다시 차단된다.
out_blocks="${c_blocks:-0}"
case "$out_blocks" in ''|*[!0-9]*) out_blocks=0 ;; esac
out_opened="${c_opened:--}"

# scored 부터는 점수가 실제 측정치다. 미기록이면 성장 지표가 조용히 비어버리므로 경고한다
if [ "$out_score" = "-" ]; then
  case "$stage" in
    scored|done) printf 'pu-state: ⚠ score 가 비어 있다 — `--score 맞은수/전체` 로 기록해야 성장 지표에 잡힌다\n' >&2 ;;
  esac
fi

mkdir -p "$(dirname "$file")"
printf '%s\t%s\t%s\t%s\t%s\t%s\n' \
  "$stage" "$out_pr" "$out_opened" "$out_blocks" "$out_track" "$out_score" > "$file"

printf '%s ← %s\n' "$file" "$(printf '%s\t%s\t%s\t%s\t%s\t%s' \
  "$stage" "$out_pr" "$out_opened" "$out_blocks" "$out_track" "$out_score" | tr '\t' ' ')"
