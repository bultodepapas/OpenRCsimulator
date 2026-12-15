# Claude Code

@AGENTS.md

Read applicable nested `AGENTS.md` files before editing. The [skill table](AGENTS.md#tools) points to shared procedures. Claude's `openrc-*` entries in [.claude/skills/](.claude/skills/) direct you to those same files.

For delegated work, select a [named Claude profile](docs/SUBAGENTS.md#claude-code). These helpers can read sources and return text. Supply diffs and test evidence they cannot collect. Keep execution, edits and verification with an authorized agent.

Check startup imports under `/context all` → Memory files. Verify the selected profile and available tools after configuration changes.
