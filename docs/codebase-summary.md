# Codebase Summary — session-choreographer

## File inventory

```
session-choreographer/
├── .claude-plugin/
│   └── marketplace.json              # Root marketplace manifest (20 lines)
├── plugin/
│   ├── .claude-plugin/
│   │   └── plugin.json               # Plugin identity + metadata (11 lines)
│   ├── hooks/
│   │   └── hooks.json                # SessionStart hook registrations (27 lines)
│   ├── commands/
│   │   ├── transfer.md               # Slash command /session-choreographer:transfer
│   │   └── restore.md                # Slash command /session-choreographer:restore
│   └── skills/
│       └── session-choreographer/
│           ├── SKILL.md              # Full skill definition (189 lines)
│           ├── scripts/
│           │   ├── restore-on-clear.sh    # Clear hook: inject summary + stderr banner (76 lines)
│           │   └── purge-stale-sentinel.sh # Startup/resume/compact hook (33 lines)
│           └── templates/
│               └── summary-template.md    # 8-section summary scaffold (38 lines)
├── docs/                             # Generated documentation (this directory)
├── .gitignore                        # Excludes transient runtime files (9 lines)
├── LICENSE                           # MIT 2026 (21 lines)
└── README.md                         # User-facing install + usage guide (~75 lines)
```

**Total source files:** 10 (excluding docs, gitignore, LICENSE)
**Total lines of source:** ~480

## Component roles

### `plugin/hooks/hooks.json`
Declares which shell commands to run on `SessionStart` events. Two entries:
- `"clear"` matcher → `restore-on-clear.sh`
- `"startup|resume|compact"` matcher → `purge-stale-sentinel.sh`

Both use `${CLAUDE_PLUGIN_ROOT}` so paths resolve correctly regardless of install location.

### `plugin/commands/transfer.md` and `plugin/commands/restore.md`
Thin slash command wrappers. Each file has frontmatter declaring the command name (`session-choreographer:transfer` / `session-choreographer:restore`) and a body that invokes the `Skill` tool with the matching flow arg. The skill owns the actual flow logic — commands are entry points, not implementations.

Namespace: `/<plugin-name>:<command-filename>` → `/session-choreographer:transfer` and `/session-choreographer:restore`.

### `plugin/skills/session-choreographer/SKILL.md`
The skill prompt loaded into Claude Code when the plugin is installed. Contains:
- Trigger routing table (TRANSFER vs RESTORE)
- Step-by-step TRANSFER flow (6 steps: gather → draft → approve → write → sentinel → /clear instruction)
- Step-by-step RESTORE flow (4 steps: locate → missing-file check → inject → confirm)
- Iron rules (no writes before approval)
- Loophole closure tables for common rationalization paths
- Failure mode documentation

### `plugin/skills/session-choreographer/scripts/restore-on-clear.sh`
Hook script — the auto-restore engine. Key behaviors:
1. Reads `$CWD` from the SessionStart JSON payload on stdin
2. Atomically claims `llms/context/.pending-restore` via POSIX `mv`
3. Reads `llms/context/session-summary.md`, caps at 9,800 bytes
4. Writes to stdout wrapped in `<session-restore>` tags (Claude Code injects stdout as context). Prepends an acknowledgment instruction so Claude's first reply opens with `✓ Session context restored from prior wrap-up.`
5. Cleans up claim file via `trap EXIT`
6. Emits one unconditional stderr line (`[session-choreographer] Session restored ✓ ...`) so the terminal confirms the restore independently of `SCHOREO_DEBUG`

### `plugin/skills/session-choreographer/scripts/purge-stale-sentinel.sh`
Hook script — the cleanup engine. Simpler:
1. Reads `$CWD` from stdin
2. Deletes `llms/context/.pending-restore` if present
3. No stdout (never injects context)

### `plugin/skills/session-choreographer/templates/summary-template.md`
Mustache-style template for the TRANSFER draft. Eight sections:
`Header`, `Completed`, `Current file state`, `Pending TODOs`, `Open bugs/concerns`, `Key decisions`, `Recap suggestions`, `Open plan files`.

## Runtime files (per project, not in this repo)

| Path | Purpose | Git treatment |
|------|---------|---------------|
| `$PWD/llms/context/session-summary.md` | Handoff summary — the content being transferred | Committable (project docs) |
| `$PWD/llms/context/.pending-restore` | Sentinel flag — consumed on `/clear` | Gitignored (transient) |

## Key dependencies

| Dependency | Version | Runtime/Dev | Purpose |
|-----------|---------|-------------|---------|
| bash | 3.2+ | Runtime | Both hook scripts run under bash |
| jq | any | Runtime (optional) | Primary JSON parser for stdin payload in hooks |
| python3 | any | Runtime (fallback) | JSON parser when jq unavailable; used inline as one-liner |
| Claude Code | — | Runtime | Plugin host; provides `${CLAUDE_PLUGIN_ROOT}`, hook injection, skill loading |

No npm packages, no pip packages, no compiled dependencies. The plugin is pure shell + Markdown.

## Data flow summary

```
TRANSFER (skill):  conversation → git/task context → draft → AskUserQuestion → Write(summary) + Write(sentinel)
AUTO-RESTORE (hook): /clear → SessionStart JSON stdin → mv(claim) → read(summary) → stdout → Claude injects
PURGE (hook):      startup/resume/compact → SessionStart JSON stdin → rm(sentinel)
MANUAL RESTORE (skill): read(summary) → inject inline → AskUserQuestion(continue)
```

See also: [Project Overview](project-overview-pdr.md) · [System Architecture](system-architecture.md) · [Code Standards](code-standards.md)
