---
type: llm
focus: { source: file, path: Pinboard/Pinboard/PinboardApp.swift }
weight: 1
---

The app menu (a CommandGroup in .commands) and the MenuBarExtra menu both have the update command that becomes "Restart to Update" when an update is ready. It may be written out in each menu, or be one view the project defines elsewhere (for example UpdateCommand) used in both.
