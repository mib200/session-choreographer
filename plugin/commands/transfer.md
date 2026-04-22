---
name: session-choreographer:transfer
description: Wrap up current session — draft handoff summary, save to llms/context/session-summary.md + sentinel, then instruct user to run /clear for auto-restore.
---

Use the `Skill` tool with `skill: "session-choreographer"` and `args: "transfer"` to invoke the session TRANSFER flow.

Do not attempt to reproduce the flow inline. The skill owns the draft → approval gate → write → /clear instruction sequence. Invoke it directly.
