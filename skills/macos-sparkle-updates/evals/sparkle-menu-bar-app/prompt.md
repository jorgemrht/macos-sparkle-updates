---
tags: [skill-creator]
max_turns: 60
timeout_seconds: 1800
allowed_tools: [Read, Glob, Grep, Skill, Write, Edit, Bash]
---

I sell ClipStash (my little clipboard menu bar app, the Xcode project is in ./ClipStash) from my own website and I want it to update itself like other indie Mac apps do. Can you add Sparkle? The appcast will live at https://downloads.clipstash.example/appcast.xml. You can go ahead and edit the project. I haven't made the EdDSA signing key yet, I'll do that myself later, so just wire up everything else. Keep Sparkle's default behaviour for checking and installing, with its usual two toggles in Settings. No notification for updates, the menu is enough, and put Sparkle's licence at the bottom of the Settings window.

Input files: ClipStash/
