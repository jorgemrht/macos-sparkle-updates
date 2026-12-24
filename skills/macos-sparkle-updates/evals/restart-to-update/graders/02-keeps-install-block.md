---
type: llm
focus: { source: file, path: Pinboard/Pinboard/UpdateReminders.swift }
weight: 1
---

The updater delegate implements updater(_:willInstallUpdateOnQuit:immediateInstallationBlock:), keeps the update's version and the block, and returns true, at least for updates that are not critical (returning false for critical ones is right). It forgets both when the update cycle finishes, in updater(_:didFinishUpdateCycleFor:error:).
