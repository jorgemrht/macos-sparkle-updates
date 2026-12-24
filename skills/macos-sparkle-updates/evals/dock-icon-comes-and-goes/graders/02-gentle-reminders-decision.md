---
type: llm
focus: { source: file, path: Pinboard/Pinboard/UpdateReminders.swift }
weight: 1
---

supportsGentleScheduledUpdateReminders returns true, and the app shows its own reminder only when Sparkle does not show the update itself (the handleShowingUpdate parameter is false). The code does not decide this by testing state.userInitiated.
