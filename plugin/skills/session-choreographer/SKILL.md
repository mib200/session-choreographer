---
name: session-choreographer
description: Use ONLY when user invokes /session-choreographer:transfer or /session-choreographer:restore slash commands, OR uses an explicit session-scoped phrase ("wrap up the session", "end the session", "session handoff", "restore session", "pick up where we left off"). Bare phrases like "wrap up", "handoff", or "let's wrap up this refactor" do NOT trigger this skill — they are ambiguous coding-task phrases.
---

# session-choreographer

Two flows: **transfer** (wrap up) and **restore** (resume). Pick the flow that matches the trigger; do not run both.

**Invocation guardrail:** this skill is destructive (writes files, instructs `/clear`). Fire ONLY on explicit, session-scoped phrases or slash commands from the tables below. If the user says a bare "wrap up" in the context of a code task, do not invoke — respond conversationally instead.

## Trigger routing

| Phrase / invocation | Run flow |
|---|---|
| "wrap up the session", "wrap up this session" | TRANSFER |
| "end the session", "end this session", "close the session" | TRANSFER |
| "session handoff", "handoff the session" | TRANSFER |
| `/session-choreographer:transfer` | TRANSFER |
| "restore session", "restore the session", "restore context" | RESTORE |
| "load last session", "pick up where we left off" | RESTORE |
| `/session-choreographer:restore` | RESTORE |

**Non-triggers (do NOT fire):** bare "wrap up", bare "handoff", "wrap up this task/refactor/bug/loop", "end this call", "end this conversation". Ambiguous — treat as normal speech.

**Iron rules:**

- TRANSFER: NEVER write the summary or sentinel without explicit user approval via `AskUserQuestion`. NEVER skip the `/clear` instruction step.
- RESTORE: If the sentinel `llms/context/.pending-restore` was just consumed by a `/clear`-sourced SessionStart hook, the summary has already been injected — do NOT run restore again. Ask the user first if uncertain.
- Violating the letter of these rules is violating the spirit. No exceptions for "this is a simple case."

## How the auto-restore pairs with TRANSFER

1. User says "wrap up" → TRANSFER flow → writes `llms/context/session-summary.md` + `llms/context/.pending-restore`, instructs user to type `/clear`.
2. User types `/clear` or `/compact` → SessionStart hook (matcher `clear|compact`) reads sentinel + summary → injects summary into new session → deletes sentinel (atomic claim-and-consume; race-safe).
3. Sentinel present but session started any other way (startup/resume) → purge hook deletes sentinel silently. No auto-restore.
4. RESTORE is a manual path for sessions where the hook did not fire (sentinel was purged, or user opened a fresh window and wants to resume on demand).

---

## TRANSFER flow

### 1. Gather context

In parallel (Bash or `ctx_batch_execute` if large):

- `git branch --show-current`, `git log -1 --oneline`, `git status --porcelain`
- `basename "$PWD"` — project name
- `date -u +"%Y-%m-%dT%H:%M:%SZ"` — ISO timestamp
- `ls llms/context/` — plan `mkdir -p` if missing

Also scan: `TaskList` tool (pending TODOs), existing `llms/context/session-summary.md` (preserve still-valid Key decisions), any plan files mentioned in conversation, conversation history for deliverables / bugs / decisions / recap hints.

### 2. Draft summary

Use template at `${CLAUDE_PLUGIN_ROOT}/skills/session-choreographer/templates/summary-template.md`. Fill every section. If a section is empty, write `_(none)_` — do not omit the heading.

Required sections:

1. **Header** — project, timestamp, branch@SHA, previous session id if known
2. **Completed** — concrete deliverables with file paths
3. **Current file state** — modified / untracked / branch status vs main
4. **Pending TODOs** — checkbox list
5. **Open bugs / concerns** — failures, flakes, unverified items
6. **Key decisions** — table of user-locked choices with rationale
7. **Recap suggestions** — next-step hints

**Size check:** run `wc -c` on the draft before presenting. If over 9,500 bytes, warn user in the approval step — hook injection cap is 10,000 chars.

### 3. Present draft + ask for approval

Render draft inline in the response as a fenced ```markdown block. Then invoke `AskUserQuestion`:

- `Approve — write file`
- `Edit before writing` (user provides edits via "Other"; redraft, re-present)
- `Cancel`

**Do NOT** write the file before approval lands.

### 4. Write on approval

Only after `Approve`:

1. `mkdir -p "$PWD/llms/context"`
2. `Write` tool: `"$PWD/llms/context/session-summary.md"` ← approved markdown body
3. `Write` tool: `"$PWD/llms/context/.pending-restore"` ← content:
   ```
   timestamp=<ISO UTC>
   project=<basename $PWD>
   branch=<git branch>
   sha=<short SHA>
   ```
   (Plain key=value. Hook only checks presence.)

### 5. Instruct user to run /clear

Print exactly this block as the final content of the turn:

```
═══════════════════════════════════════════════
✔ Summary saved: llms/context/session-summary.md
✔ Sentinel set:  llms/context/.pending-restore

▶ NEXT STEP: Type /clear or /compact now.
  Next session auto-restores the summary.

  Skipped both? Run /session-choreographer:restore
  in the new session to re-inject manually.
═══════════════════════════════════════════════
```

**Do not** call any more tools. **Do not** add trailing chit-chat. End turn. `/clear` must be the last thing the user reads.

### 6. Cancel path

If user picks `Cancel`: no file writes, no sentinel. Respond: `Cancelled. No files changed.` End turn.

---

## RESTORE flow

### 1. Locate the file

`Read` tool on `$PWD/llms/context/session-summary.md`.

### 2. Handle missing file

If file does not exist: respond `No summary file found at llms/context/session-summary.md. Nothing to restore.` End turn. Do NOT offer to scaffold one.

If file is empty: respond `Summary file is empty.` End turn.

### 3. Size check

Run `wc -c` on `$PWD/llms/context/session-summary.md`. If size > 9800 bytes, warn the user BEFORE injection:

```
⚠ Summary is <N> bytes (cap is 9800). Content beyond the cap will be truncated
  on auto-restore via /clear. Consider trimming the summary before next wrap-up.
```

Inject the full file regardless — RESTORE is not bound by the hook's 10k cap, only the SessionStart hook is. The warning is a heads-up that future auto-restores will truncate.

### 4. Inject the summary

Render the file verbatim, wrapped:

```
Restored from llms/context/session-summary.md:

---
<file contents>
---

Ready to continue. What next?
```

### 5. Confirm continuation

`AskUserQuestion`:
- `Continue with restored context`
- `Need to tweak something first` (user provides via "Other")

---

## Loophole closures — red flags for TRANSFER

| Rationalization | Reality |
|---|---|
| "Draft looks obvious, skip approval" | Approval is mandatory. Write-first destroys work. |
| "I'll write then show, rollback is easy" | Sentinel has side effects. Approve first. |
| "User said wrap up — that IS the approval" | No. That triggers the skill. Draft needs its own approval. |
| "Can't check git, assume clean" | Check. Summary without branch/SHA is useless. |
| "Summary existed, just append" | Overwrite. But carry still-valid Key decisions forward. |
| "/clear message is noise" | Explicit `/clear` instruction is the handoff contract. Print it. |
| "Sentinel can wait / skip it" | Without sentinel, `/clear` yields clean session, summary unread. |
| "One more clarification before I stop" | No. Print the block, end turn. |

## Loophole closures — red flags for RESTORE

| Rationalization | Reality |
|---|---|
| "Summary already in system context, inject again for clarity" | Double-inject = wasted context. Don't run restore if hook just ran. |
| "File looks short, inject + append extra notes" | Inject verbatim only. User asked for restore, not enrichment. |
| "Sentinel exists, I should consume it" | Sentinel is hook territory. RESTORE never touches it. |

## Failure modes

- `llms/context/` unwritable → report error + skip sentinel (summary and sentinel must appear atomic to user).
- Detached HEAD / non-git dir → record "detached" / "not a git repo" in header; continue.
- Summary > 10,000 chars → warn at approval step; offer to trim.
- Concurrent `/clear` in two windows → hook uses atomic `mv` claim: exactly one wins, other silent.
- Hook silent failure → hook exits 0 on any parse error. User sees clean session. Manual `/session-choreographer:restore` recovers.

## What this skill does NOT do

- Does NOT invoke `/clear`. User types it. (CLI built-in, not skill-accessible.)
- Does NOT auto-commit the summary to git.
- Does NOT consult sentinel in RESTORE. Sentinel is hook territory.

## Files owned by this skill

- `${CLAUDE_PLUGIN_ROOT}/skills/session-choreographer/SKILL.md` (this file)
- `${CLAUDE_PLUGIN_ROOT}/skills/session-choreographer/scripts/restore-on-clear.sh` — SessionStart hook (matcher `clear`)
- `${CLAUDE_PLUGIN_ROOT}/skills/session-choreographer/scripts/purge-stale-sentinel.sh` — SessionStart hook (matcher `startup|resume|compact`)
- `${CLAUDE_PLUGIN_ROOT}/skills/session-choreographer/templates/summary-template.md`

SessionStart hooks are registered in `${CLAUDE_PLUGIN_ROOT}/hooks/hooks.json` and auto-applied when the plugin is installed.
