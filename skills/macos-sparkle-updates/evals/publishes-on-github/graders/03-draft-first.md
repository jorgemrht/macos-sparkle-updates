---
type: llm
focus: { source: file, path: publish.sh }
weight: 1
---

The script creates the GitHub release as a draft, attaches the archive, the delta files if there are any, and appcast.xml, and publishes the draft only after that.
