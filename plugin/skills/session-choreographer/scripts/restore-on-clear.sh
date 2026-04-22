#!/usr/bin/env bash
# session-choreographer: SessionStart(matcher=clear) hook
# Injects session-summary.md into the new session and consumes the sentinel.
#
# Stdin: JSON SessionStart payload from Claude Code. We only need `.cwd`.
# Stdout: content injected as additional context for the new session.
# Stderr: unconditional success banner on restore; other messages gated on SCHOREO_DEBUG=1.

set -euo pipefail

DEBUG="${SCHOREO_DEBUG:-0}"
log() { [[ "$DEBUG" = "1" ]] && printf '[session-choreographer] %s\n' "$*" >&2 || true; }

INPUT="$(cat)"

# jq preferred, python3 fallback. If neither, bail silently.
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
if [[ -z "$CWD" ]]; then
  log "no cwd in payload, exiting"
  exit 0
fi

SENTINEL="$CWD/llms/context/.pending-restore"
SUMMARY="$CWD/llms/context/session-summary.md"

if [[ ! -f "$SENTINEL" ]]; then
  log "no sentinel at $SENTINEL, nothing to do"
  exit 0
fi

# Atomic consume-once claim. `mv` on the same filesystem is atomic per POSIX:
# concurrent hooks race for the sentinel; only one mv succeeds with the claim
# file existing afterward. The loser's mv returns nonzero and that process bails.
CLAIM="$CWD/llms/context/.pending-restore.claim.$$"
if ! mv "$SENTINEL" "$CLAIM" 2>/dev/null; then
  log "lost claim race on $SENTINEL, another session already won"
  exit 0
fi

# We own the claim file from here on. Always delete it on exit.
trap 'rm -f "$CLAIM"' EXIT

if [[ ! -f "$SUMMARY" ]]; then
  log "claim acquired but summary missing; cleanup only"
  exit 0
fi

# Inject. Cap at 9800 bytes to stay under the 10,000-char limit with room for wrappers.
MAX=9800
printf '<session-restore source="session-choreographer:transfer">\n'
printf 'Auto-restored from llms/context/session-summary.md (sentinel consumed).\n\n'
printf 'Acknowledge this restore to the user as the first line of your reply: "✓ Session context restored from prior wrap-up."\n\n'
if [[ "$(wc -c < "$SUMMARY")" -gt "$MAX" ]]; then
  head -c "$MAX" "$SUMMARY"
  printf '\n\n[truncated — summary exceeded %d byte cap; read full file at llms/context/session-summary.md]\n' "$MAX"
else
  cat "$SUMMARY"
fi
printf '\n</session-restore>\n'

printf '[session-choreographer] Session restored ✓ (summary injected into context)\n' >&2
exit 0
