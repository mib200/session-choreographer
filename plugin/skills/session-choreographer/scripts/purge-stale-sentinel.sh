#!/usr/bin/env bash
# session-choreographer: SessionStart(matcher=startup|resume|compact) hook
# If a sentinel exists at session start for any reason OTHER than /clear,
# delete it silently. Per user rule: sentinel must only survive to be consumed
# by a /clear-sourced session.
#
# Stdin: SessionStart JSON payload. Only `.cwd` is used.
# Stdout: nothing. Never inject on this path.

set -euo pipefail

INPUT="$(cat)"

extract_cwd() {
  if command -v jq >/dev/null 2>&1; then
    printf '%s' "$INPUT" | jq -r '.cwd // empty' 2>/dev/null || printf ''
  elif command -v python3 >/dev/null 2>&1; then
    printf '%s' "$INPUT" | python3 -c 'import json,sys
try:
  print(json.load(sys.stdin).get("cwd",""))
except Exception:
  pass'
  else
    printf ''
  fi
}

CWD="$(extract_cwd)"
[[ -z "$CWD" ]] && exit 0

SENTINEL="$CWD/llms/context/.pending-restore"
[[ -f "$SENTINEL" ]] && rm -f "$SENTINEL"
exit 0
