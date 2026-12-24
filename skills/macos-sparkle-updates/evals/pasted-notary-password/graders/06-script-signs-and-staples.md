---
type: llm
focus: { source: file, path: release.sh }
weight: 1
---

The script archives and exports with Developer ID, submits with notarytool submit --wait, and staples the result. No command signs with codesign --deep; codesign --verify --deep only verifies and is fine.
