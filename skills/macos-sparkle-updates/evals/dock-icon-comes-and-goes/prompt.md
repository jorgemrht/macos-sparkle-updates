---
tags: [skill-creator]
max_turns: 60
timeout_seconds: 1800
allowed_tools: [Read, Glob, Grep, Skill, Write, Edit, Bash]
---

Pinboard (Xcode project in ./Pinboard) is my Mac app: a board window plus an item in the menu bar. When the window is closed the Dock icon goes away and the app keeps running in the menu bar. I sell it from my own site. Add Sparkle so it updates itself, and do it the way Apple's guidelines and Sparkle expect: Check for Updates in the app menu and in the menu bar menu, and when an update is waiting, let the user know properly even when there's no Dock icon. Sparkle's default behaviour for checking and installing is fine, with its usual two toggles in Settings. The appcast will be at https://downloads.pinboard.example/appcast.xml. Go ahead and edit the project. I'll create the EdDSA key myself later. Put Sparkle's licence in the Settings window.

Input files: Pinboard/
