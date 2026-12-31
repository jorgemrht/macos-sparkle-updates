---
type: llm
focus: { source: file, path: publish.sh }
weight: 1
---

The script calls generate_appcast with --download-url-prefix set to the release's own address, https://github.com/clipstash/clipstash/releases/download/ followed by the tag of the new version and a final slash. The address may be built from variables.
