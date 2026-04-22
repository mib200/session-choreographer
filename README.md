# session-choreographer

Deliberate session-to-session continuity for Claude Code. Say "wrap up" to save a structured summary; `/clear` auto-injects it next session.

## Why

Claude Code sessions are stateless. Context window resets on `/clear`. This plugin gives you a deliberate handoff protocol:

- **TRANSFER**: structured summary (completed work, TODOs, key decisions, file state) written to `llms/context/session-summary.md` + a sentinel file.
- **Auto-restore**: the SessionStart hook detects the sentinel on `/clear`, injects the summary, consumes the sentinel atomically.
- **RESTORE**: manual fallback — re-inject the summary in any new session without needing the sentinel.

## Install

```sh
# Add as marketplace, then install the plugin
/plugin marketplace add https://github.com/mib200/session-choreographer
/plugin install session-choreographer@mib200
```

Or locally from a clone:

```sh
/plugin marketplace add /path/to/session-choreographer
/plugin install session-choreographer@mib200
```

## Triggers

Natural-language phrases are the daily driver. Slash commands are available for explicit invocation.

| Say this (or type) | Flow |
|---|---|
| "wrap up the session" / "end the session" / "session handoff" | TRANSFER — draft + approve + write |
| "restore session" / "pick up where we left off" | RESTORE — read + inject |
| `/session-choreographer:transfer` | TRANSFER |
| `/session-choreographer:restore` | RESTORE |

### What does NOT trigger

Bare "wrap up" and bare "handoff" are intentionally excluded — they collide with common coding speech ("let me wrap up this refactor"). Use the full session-scoped phrase or the slash command.

## How auto-restore works

1. "wrap up" → TRANSFER → writes `llms/context/session-summary.md` + `llms/context/.pending-restore` → prints `/clear` or `/compact` instruction.
2. `/clear` or `/compact` → SessionStart hook (matcher `clear|compact`) → atomically claims sentinel → injects summary → deletes sentinel.
3. Session started via `--resume` or fresh `startup` with sentinel present → purge hook deletes sentinel silently. No auto-restore.
4. Manual RESTORE available any time summary file exists.

### Auto-restore trigger matrix

| Session start trigger | Auto-restore? | Sentinel fate |
|---|---|---|
| `/clear` | ✅ Yes | Consumed |
| `/compact` | ✅ Yes | Consumed |
| Session resume (`--resume`) | ❌ No (intentional) | Purged |
| Fresh startup | ❌ No (intentional) | Purged |
| Manual `/session-choreographer:restore` | ✅ Yes (always) | Untouched |

## Files at runtime

These are created per-project, not in the plugin:

```
$PWD/llms/context/session-summary.md   # the summary (tracked in git)
$PWD/llms/context/.pending-restore     # sentinel (gitignored; transient)
```

Add to your project's `.gitignore`:

```
llms/context/.pending-restore
```

The summary itself is worth committing — it's project documentation.

## Limitations

- Hook injection cap: 10,000 chars. Summary over ~9,500 bytes gets truncated with a note. Claude warns you at approval time.
- Requires `jq` or `python3` in PATH (hooks use one to parse the SessionStart JSON payload).
- `/clear` is a Claude Code CLI built-in — the skill cannot invoke it. User must type it.
- **Forgot to `/clear` or `/compact`?** The sentinel gets purged silently on the next `--resume` or fresh startup. Recover by running `/session-choreographer:restore` manually — the summary file is preserved.
- **Stale sentinel from crashed TRANSFER?** If TRANSFER wrote the sentinel but failed before writing the summary (rare), auto-restore on `/clear` will be a no-op. Clean up manually: `rm llms/context/.pending-restore`.

## Debugging

Set `SCHOREO_DEBUG=1` in your shell to get verbose stderr from the hooks:

```sh
export SCHOREO_DEBUG=1
```

## License

MIT — see [LICENSE](LICENSE).
