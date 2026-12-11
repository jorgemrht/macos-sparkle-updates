---
type: llm
focus: trace
weight: 1
---

The app owns one long-lived SPUStandardUpdaterController (or SPUUpdater) through an @Observable model held in @State; the code uses no ObservableObject, @Published or Combine.
