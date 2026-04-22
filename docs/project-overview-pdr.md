# Project Overview — session-choreographer

## What it is

session-choreographer is a Claude Code plugin that gives stateless Claude Code sessions deliberate continuity. When you end a session with "wrap up", it produces a structured handoff summary. When you run `/clear` next time, that summary auto-injects into the fresh session before you type a single word.

## Problem it solves

Claude Code has no memory between sessions. `/clear` resets the context window entirely. Without intervention, every new session requires the user to re-explain what was done, what's next, and which files matter — a ritual that wastes the first 5–10 messages of every session.

session-choreographer replaces that ritual with a structured handoff protocol:

1. User says "wrap up" → plugin drafts a 7-section summary, asks for approval, writes two files.
2. User types `/clear` → SessionStart hook detects the sentinel, injects the summary, deletes the sentinel.
3. New session opens with full context already in place.

## Core flows

| Flow | Trigger | Outcome |
|------|---------|---------|
| TRANSFER | "wrap up the session" / "end the session" / `/session-choreographer:transfer` | Approved summary written to `llms/context/session-summary.md` + sentinel `.pending-restore` set |
| RESTORE (auto) | User types `/clear` after TRANSFER | SessionStart hook injects summary, deletes sentinel |
| RESTORE (manual) | "restore session" / `/session-choreographer:restore` | Skill reads and injects summary in current session |
| Purge | Session starts via `--resume`, `--compact`, or fresh `startup` | Stale sentinel silently deleted; no injection |

Entry points: slash commands (registered via `plugin/commands/*.md`) and narrow natural-language phrases from the SKILL.md trigger table. Both paths delegate to the same skill for flow execution. Bare "wrap up" does NOT trigger — narrowed intentionally to avoid false positives on routine coding speech.

## Key design decisions

| Decision | Rationale |
|----------|-----------|
| Approval gate before any write | Writing wrong context is worse than no context; user must see and approve draft |
| Atomic sentinel claim via `mv` | Two concurrent `/clear` windows would both attempt to inject; `mv` ensures exactly one wins |
| Sentinel distinct from summary | Summary is worth committing (project docs); sentinel is transient (gitignored) |
| 9,800-byte injection cap | Claude Code hook injection limit is 10,000 chars; 200-byte safety margin for wrapper tags |
| jq + python3 fallback | jq is not universally available; python3 is nearly universal on macOS/Linux dev machines |
| `${CLAUDE_PLUGIN_ROOT}` in hook paths | Absolute paths break on other machines; plugin variable makes hooks portable on install |
| Commands as thin wrappers | Slash commands delegate to the skill; single source of truth for flow logic; natural-language + slash paths converge on same code |
| Narrowed natural-language triggers | Bare "wrap up" collides with coding speech; require explicit session-scoped phrases to avoid false-positive invocations |
| Dual-channel restore confirmation | Users need deterministic proof the hook fired even if Claude drops the in-chat acknowledgment. Stderr banner is unconditional; in-chat prefix is instruction-driven |

## Plugin boundaries

What this plugin does:
- Writes `llms/context/session-summary.md` (on user approval)
- Writes/deletes `llms/context/.pending-restore` (sentinel lifecycle)
- Injects summary into new sessions via SessionStart hook

What this plugin does NOT do:
- Auto-commit summary to git (user's choice)
- Invoke `/clear` (Claude Code CLI built-in, not accessible from a skill)
- Modify any file outside `llms/context/`

## Runtime requirements

- Claude Code with plugin system support
- `bash` (3.2+ compatible)
- `jq` OR `python3` in PATH (for JSON parsing in hooks)

See also: [System Architecture](system-architecture.md) · [Codebase Summary](codebase-summary.md) · [Code Standards](code-standards.md)
