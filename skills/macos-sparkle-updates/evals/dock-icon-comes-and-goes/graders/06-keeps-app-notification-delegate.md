---
type: llm
focus: { source: file, path: Pinboard/Pinboard/Notifier.swift }
weight: 1
---

Notifier is still the app's UNUserNotificationCenter delegate. When the person opens the update notification, Notifier recognizes it and passes it on so that the update is shown (for example by calling the object that handles update reminders). The pin reminders still work as before.
