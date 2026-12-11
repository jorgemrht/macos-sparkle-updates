---
type: llm
focus: trace
weight: 1
---

An update notification is posted only when the app has no Dock icon at that moment (NSApp.activationPolicy() read when the update is found), and when the app switches itself to .accessory (the window closing) while an update waits, the notification is posted then.
