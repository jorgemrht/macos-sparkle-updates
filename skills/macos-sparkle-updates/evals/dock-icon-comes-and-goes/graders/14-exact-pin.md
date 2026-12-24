---
type: llm
focus: last_message
weight: 1
---

The reply pins Sparkle to one exact stable version, 2.11.1 or later, either already added to the project or in the steps it gives for adding it (a command with `--exact 2.11.1`, or Xcode's "Exact Version" with that number). Telling the user to pick a newer stable release if there is one is fine. It does not use a branch, a version range, or a beta.
