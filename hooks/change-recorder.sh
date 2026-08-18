#!/usr/bin/env bash
# PostToolUse(Edit|Write|MultiEdit) hook — record file paths Claude modifies
# in this turn so quality-gate.sh can lint them on Stop.
#
# Stores log under <cwd>/.harness/changed_files.log when possible,
# otherwise ~/.claude/workspace/.global-harness/changed_files.log.

set -u

# harness telemetry — record this run (never reads stdin, never fails)
_telemetry_lib="$(dirname "$0")/lib/telemetry.sh"; [ -r "$_telemetry_lib" ] && . "$_telemetry_lib" && harness_log_hook "change-recorder" "PostToolUse" ran

input="$(cat)"

file_path=$(printf '%s' "$input" | python3 -c "
import sys, json
try:
    d = json.load(sys.stdin)
    ti = d.get('tool_input', {}) or {}
    print(ti.get('file_path') or ti.get('notebook_path') or '')
except Exception:
    pass
" 2>/dev/null || true)

cwd=$(printf '%s' "$input" | python3 -c "
import sys, json
try:
    print(json.load(sys.stdin).get('cwd', ''))
except Exception:
    pass
" 2>/dev/null || true)

[ -z "$file_path" ] && exit 0

log_dir=""
if [ -n "$cwd" ] && [ -d "$cwd" ]; then
  candidate="$cwd/.harness"
  if mkdir -p "$candidate" 2>/dev/null; then
    log_dir="$candidate"
  fi
fi
if [ -z "$log_dir" ]; then
  log_dir="$HOME/.claude/workspace/.global-harness"
  mkdir -p "$log_dir"
fi

printf '%s\t%s\n' "$(date -u +%Y-%m-%dT%H:%M:%SZ)" "$file_path" >> "$log_dir/changed_files.log"
exit 0
