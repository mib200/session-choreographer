---
name: session-choreographer:restore
description: Restore prior session context from llms/context/session-summary.md into the current session (manual fallback when /clear auto-restore did not fire).
---

Use the `Skill` tool with `skill: "session-choreographer"` and `args: "restore"` to invoke the session RESTORE flow.

Do not read the summary file and paraphrase it. The skill owns the read → verbatim inject → continuation prompt sequence. Invoke it directly.
