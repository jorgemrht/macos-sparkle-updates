---
type: llm
focus: { source: file, path: Pinboard/Pinboard/PinboardApp.swift }
weight: 1
---

The MenuBarExtra menu has an "Update Available" item that is shown only when there is an available update and whose title includes that update's version. Choosing it calls the updater's checkForUpdates (directly or through another object), which is how Sparkle's update window is opened.
