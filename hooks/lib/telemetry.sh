#!/usr/bin/env bash
# Sourced by harness hooks. Records one run line per invocation so the
# SessionStart hook-health check can detect a hook that has gone silent.
#
# Contract: never reads stdin, never fails the caller (always returns 0).
# Log: ~/.claude/.harness-telemetry/hook-runs.log  (TSV: ts, name, event, action, cwd)

harness_log_hook() {
  # args: <hook_name> <event> <action:ran|blocked|skip> [cwd]
  local name="${1:-unknown}" event="${2:-?}" action="${3:-ran}" cwd="${4:-}"
  # reader(hook-health.sh)와 동일한 해석: LOG(전체 경로) 우선, 없으면 DIR/hook-runs.log, 없으면 기본.
  local log="${HARNESS_TELEMETRY_LOG:-${HARNESS_TELEMETRY_DIR:-$HOME/.claude/.harness-telemetry}/hook-runs.log}"
  local dir; dir="$(dirname "$log")"
  mkdir -p "$dir" 2>/dev/null || return 0
  # 쓰기 불가 환경(읽기전용 $HOME, 권한 제약 PC)에서 리다이렉션 open 실패가
  # stderr 로 새지 않도록: 디렉터리 쓰기 가능 여부를 먼저 확인하고, append 도 그룹으로 감싸 억제.
  [ -w "$dir" ] || return 0
  local ts
  ts="$(date -u +%Y-%m-%dT%H:%M:%SZ)"
  { printf '%s\t%s\t%s\t%s\t%s\n' "$ts" "$name" "$event" "$action" "$cwd" >> "$log"; } 2>/dev/null || return 0
  # light trim so the log can't grow unbounded
  local n
  n="$(wc -l < "$log" 2>/dev/null | tr -d ' ')"
  if [ -n "$n" ] && [ "$n" -gt 5000 ]; then
    tail -n 4000 "$log" > "$log.tmp" 2>/dev/null && mv "$log.tmp" "$log" 2>/dev/null
  fi
  return 0
}
