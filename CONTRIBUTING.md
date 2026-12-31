# Contributing to macOS Sparkle Updates

Contributions are welcome: corrections, updates when Sparkle or Apple change their tools, and clearer instructions. Please follow the [Code of Conduct](CODE_OF_CONDUCT.md).

## Reporting a problem

Open an issue with the agent you used (and its version), what you asked, what the skill told the agent to do, and what the current official documentation says instead. Link the page from Sparkle or Apple.

## Proposing a change

Open an issue before restructuring the skill or adding a new reference file, so the idea can be agreed before the work is done. Small fixes can go straight to a pull request.

1. Fork the repository and create a branch from `main`.
2. Edit the files in [`skills/macos-sparkle-updates/`](skills/macos-sparkle-updates).
3. Validate the skill with [`skills-ref`](https://github.com/agentskills/agentskills/tree/main/skills-ref): `skills-ref validate skills/macos-sparkle-updates`.
4. Try the change in at least one agent, for example by installing your branch into a scratch project with `npx skills add <path-to-your-clone> --skill macos-sparkle-updates`.
5. Run the evals in [`skills/macos-sparkle-updates/evals/`](skills/macos-sparkle-updates/evals) from the skill's folder: `claude plugin eval . --allow-tools Write,Edit,Bash --scaffold --judge-model sonnet --keep-temp`. They run the model for real, on your own account. Eval runs have no network and cannot build, so then check the projects they leave on your Mac: `evals/check-projects.sh DIR…`, with the folders the run printed as "kept". If the change fixes a mistake the agent made, add a case that would have caught it. A grader about code names the file it reads (`focus: { source: file, path: … }`): with `focus: trace` the judge only gets the first and last 12 messages, and the code is usually in between.
6. If you change a script in [`skills/macos-sparkle-updates/scripts/`](skills/macos-sparkle-updates/scripts), run it on your Mac against a real app, with updates that must pass and updates that must fail.
7. Open a pull request that says what changed, why, and which official page supports it.

## What a change has to respect

- The [Agent Skills specification](https://agentskills.io/specification): `name` matches the folder, `description` stays under 1,024 characters and says what the skill does and when to use it, and `SKILL.md` stays well under 500 lines.
- Keep Markdown concise. Every line of `SKILL.md` costs tokens each time the skill loads, so put detail in `references/` and link it from `SKILL.md`, one level deep.
- Do not repeat what models already know. Add only what an agent would get wrong or miss without the skill.
- Every fact about Sparkle, Apple signing, or notarization comes from the current official documentation. Cite it in the pull request.
- Keep the security rules: no secret ever goes into chat, source, scripts, command arguments, or logs, and no key or certificate is created or replaced without the user's approval.
- Use one term per concept across all files, and write in English.
- Update [CHANGELOG.md](CHANGELOG.md), the `metadata.version` in `SKILL.md`, and the `version` in `.claude-plugin/plugin.json`, `.antigravity-plugin/plugin.json`, `plugin.json` (Grok Build), and `.codex-plugin/plugin.json` when a change is released. Check the plugins with `claude plugin validate .` and `agy plugin validate .`.

## License

By contributing, you agree that your contribution is licensed under the [MIT License](LICENSE), as the rest of the project.
