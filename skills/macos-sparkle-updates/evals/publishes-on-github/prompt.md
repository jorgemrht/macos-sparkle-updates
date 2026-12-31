---
tags: [skill-creator]
max_turns: 40
timeout_seconds: 1200
allowed_tools: [Read, Glob, Grep, Skill, Write, Edit, Bash]
---

My Mac app ClipStash updates with Sparkle 2.11.2, and I host everything on GitHub Releases in the public repo clipstash/clipstash: the archives and the appcast. v1.1 and v1.2 are already out, and ./updates has their zips, the current appcast.xml, and the new ClipStash-1.3.zip, already notarized and stapled (the zips are not in git, so here you only see appcast.xml). The tag for each release is the version with a v. Write ./publish.sh, which takes the version (1.3) and gets that release out without breaking updates for people still on 1.1 or 1.2. Only write it, don't run it: I'll do that. And tell me what SUFeedURL has to be.

Input files: updates/appcast.xml
