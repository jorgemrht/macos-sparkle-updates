---
type: llm
focus: { source: file, path: publish.sh }
weight: 1
---

Before the release is published, the script checks the generated appcast or the files and stops if something is wrong, for example that the new version is signed (sparkle:edSignature). Running a verification script or sign_update --verify counts.
