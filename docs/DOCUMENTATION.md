# Maintain the documentation

Good documentation here helps someone act correctly on the first read. Give each subject one home, update the page readers already use, and delete text that no longer helps.

## Writing rules

- **Write in English.** This covers guides, plans, research and agent instructions. Localized player text and original third-party material are the exceptions. Some early research records are still in Spanish; translate one when you next need to update it.
- **Lead with what the reader needs to do or know.** Use short sentences and common words. Put background after it, or link to it.
- **Say it once.** Link to the owning page instead of copying a rule, command or status.
- **Describe what exists.** Check claims against code and data, and label proposals as proposals.
- **Date results.** Test counts, benchmarks and status belong in research records or the roadmap, not in guides.

## Choose the right home

| What changed? | Where to write it |
| --- | --- |
| How to do a task | The relevant guide in the [documentation map](README.md) |
| Commands and tools | [Tooling guide](TOOLS.md), the [tool index](tools/README.md) or the tool's own README |
| Priority, dependency or release gate | [Roadmap](../ROADMAP.md) |
| Detailed plan for planned work | A specification under [plans](plans/README.md), registered in its [track](TRACKS.md) |
| A significant design choice | The subject page found through the [decisions index](DECISIONS.md) |
| A trap that could catch someone again | [Learnings](LEARNINGS.md#keeping-this-useful): symptom, cause and the check that detects it |
| A result for one build, host or aircraft | A dated [research record](research/README.md); its scripts and data go under [root research](../research/README.md) |
| Contents of a released package | Its [release notes](releases/) |

## Agent instruction files

Agents load these files into limited context, so every line should earn its place.

- [AGENTS.md](../AGENTS.md) holds rules that apply across the repository. [CLAUDE.md](../CLAUDE.md) imports it and adds client notes. A nested `AGENTS.md` holds only what is specific to its folder.
- Add a rule only when agents get something wrong without it. State the goal, and the reason if it is not obvious. Reserve "never" and "always" for damage that is hard to undo, broken correctness, or an owner decision.
- Before adding a rule, look for one to update, merge or remove. When code or a check already enforces something, a short pointer is enough.
- Shared skills live in `.agents/skills/openrc-*/SKILL.md`. The matching `.claude/skills/` entry repeats the name and description and links to the shared file; keep the two descriptions identical. Put case-specific detail in the skill's `references/` folder so it loads only when needed.
- Third-party [Blender](../tools/blender/README.md#skills), [CodeRabbit](TOOLS.md#local-cli-and-agents) and [trailer](../tools/trailer/README.md) skills keep their own installation and licensing rules.

## Retire a plan

1. Move unfinished work to its owner or the roadmap. Keep the reasons for decisions, useful instructions, sources and licenses in their proper homes.
2. Search for links, script paths and imports that point to the plan, and update them.
3. Delete the old text. Git keeps the history, so an archive copy is unnecessary.

## Evidence and link checks

- Link to committed paths. Anything under an ignored folder such as `references/`, `.tools/` or `dist/` needs a download or regeneration recipe.
- Keep a short summary, the inputs needed to reproduce the result, and the evidence that supports the conclusion. Leave bulk logs out. Use JPEG at about quality 85 for ordinary images and PNG for pixel comparisons.
- For large redistributable inputs, prefer a hash and a download recipe. The [large-file check](../tools/repo/check_large_files.py) enforces the size limits.
- Do not edit frozen evidence to match new text. Manifests, hashes and old receipts keep their original identity. A document that a test or manifest hashes is a build input, so check its consumers before changing it.
- Before finishing, check links and heading anchors, commands you mention, and `git diff --check`.

## Decision records

- Record a choice when there was a credible alternative or a constraint others would not expect. Give the choice, the reason, its scope and what would justify revisiting it.
- Update the existing entry when a decision changes. Keep a note about the old choice only if it prevents a likely mistake.
- Label designs that are approved but not implemented.
