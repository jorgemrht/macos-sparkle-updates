---
type: llm
focus: { source: file, path: Pinboard/Pinboard/UpdateReminders.swift }
weight: 1
---

The update notification is posted only if NSApp.activationPolicy() is not .regular, read at that moment and not stored earlier. There is also a method the app can call when its Dock icon goes away, which posts the notification for an update that is still waiting.
