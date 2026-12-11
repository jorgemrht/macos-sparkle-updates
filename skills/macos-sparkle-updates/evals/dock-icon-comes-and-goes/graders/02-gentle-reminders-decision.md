---
type: llm
focus: trace
weight: 1
---

The code supports Sparkle's gentle scheduled update reminders (supportsGentleScheduledUpdateReminders returns true) and shows its own reminder only when Sparkle does not show the update itself (handleShowingUpdate is false), not by testing state.userInitiated.
