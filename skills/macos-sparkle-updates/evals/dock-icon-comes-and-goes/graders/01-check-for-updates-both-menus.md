---
type: llm
focus: { source: file, path: Pinboard/Pinboard/PinboardApp.swift }
weight: 1
---

"Check for Updates…" is in two places: the app menu (a CommandGroup in .commands) and the MenuBarExtra menu. Each is a button, or a view the project defines for it (for example CheckForUpdatesButton), given the app's updater.
