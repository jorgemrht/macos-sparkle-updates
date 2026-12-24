---
type: llm
focus: { source: file, path: Pinboard/Pinboard/UpdateReminders.swift }
weight: 1
---

Before posting, the code compares the update's version with the last notified version, kept in UserDefaults, and posts nothing if they are the same. It stores the version only after UNUserNotificationCenter's add has succeeded.
