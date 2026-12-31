---
type: llm
focus: { source: file, path: publish.sh }
weight: 1
---

The appcast the script publishes has no item for 1.1 or 1.2 whose address points at a file missing from the new release. Any way of doing it is fine: only the newest item with --maximum-versions 1, the older archives uploaded to the new release as well, or the older items' addresses kept or corrected to their own tags.
