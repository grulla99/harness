#!/usr/bin/env bash
# SessionStart hook — dead-hook detection.
# Warns (into session context) when a registered harness hook has gone silent
# beyond its expected cadence. Non-blocking: exits 0, prints ONLY on a problem.
#
# Reads telemetry written by hooks/lib/telemetry.sh. If no telemetry exists yet
# (fresh install), stays silent so the first session isn't noisy.

set -u

LOG="${HARNESS_TELEMETRY_LOG:-${HARNESS_TELEMETRY_DIR:-$HOME/.claude/.harness-telemetry}/hook-runs.log}"
[ -s "$LOG" ] || exit 0

# Hooks we expect to fire, with a staleness budget in days.
# card-recall fires only when notes match, so it gets a longer budget.
WATCH="manual-suggester:14 change-recorder:14 quality-gate:21 completion-reminder:14 card-recall:30"

now="$(date +%s)"
warnings=""

# 로그 축적 기간(가장 오래된 기록~지금). "기록 없음" 오탐 방지용:
# 갓 설치/짧게 쓴 구간이라 아직 트리거 기회가 없었을 뿐인 것과, 오래 썼는데도
# 한 번도 안 뜬 진짜 죽은 훅을 구분한다.
oldest="$(awk -F'\t' 'NR==1{print $1; exit}' "$LOG" 2>/dev/null)"
oldest_s="$(date -j -u -f "%Y-%m-%dT%H:%M:%SZ" "$oldest" +%s 2>/dev/null || date -d "$oldest" +%s 2>/dev/null || echo "$now")"
log_span_days=$(( (now - oldest_s) / 86400 ))

for spec in $WATCH; do
  name="${spec%%:*}"
  days="${spec##*:}"
  last="$(awk -F'\t' -v n="$name" '$2==n{t=$1} END{if(t)print t}' "$LOG" 2>/dev/null)"
  if [ -z "$last" ]; then
    # 로그 축적 기간이 이 훅의 기대 주기를 넘었는데도 한 번도 안 뜬 경우만 경고
    if [ "$log_span_days" -gt "$days" ]; then
      warnings="${warnings}
  • ${name}: 로그 ${log_span_days}일 축적 동안 한 번도 실행 안 됨 — 죽었을 수 있음 (등록/경로 확인)"
    fi
    continue
  fi
  # UTC ISO → epoch (macOS: date -j -f, Linux: date -d)
  last_s="$(date -j -u -f "%Y-%m-%dT%H:%M:%SZ" "$last" +%s 2>/dev/null || date -d "$last" +%s 2>/dev/null || echo 0)"
  [ "$last_s" = "0" ] && continue
  age_days=$(( (now - last_s) / 86400 ))
  if [ "$age_days" -gt "$days" ]; then
    warnings="${warnings}
  • ${name}: ${age_days}일째 미실행 (기대 주기 ${days}일 이내) — 죽었을 수 있음"
  fi
done

[ -z "$warnings" ] && exit 0

echo "## ⚠️ 하네스 훅 상태 경고 (dead-hook 감지)"
echo
echo "아래 훅이 예상보다 오래 실행되지 않았습니다. settings.json 등록 · 스크립트 경로 · 인터프리터를 확인하세요:"
echo "$warnings"
echo
echo "_로그: \`~/.claude/.harness-telemetry/hook-runs.log\` · 재설치: \`~/Code/harness/install.sh\`_"
exit 0
