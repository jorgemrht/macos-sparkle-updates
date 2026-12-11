---
tags: [skill-creator]
max_turns: 60
timeout_seconds: 1800
allowed_tools: [Read, Glob, Grep, Skill, Write, Edit, Bash]
---

Add Sparkle to Pinboard (./Pinboard) and make updates work the way many Mac apps do now: the update downloads by itself in the background, and the app menu and the menu bar menu then offer "Restart to Update" with the new version, so updating is one click; if I just quit, it installs anyway. In Settings I want a single "Update automatically" switch plus a "Check Now" button, nothing else. No update notification. The appcast will be at https://downloads.pinboard.example/appcast.xml. Go ahead and edit the project; I'll create the EdDSA key myself later.

Input files: Pinboard/
