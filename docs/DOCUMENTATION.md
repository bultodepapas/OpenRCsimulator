# Maintain the documentation

Give each subject one home. Start at the [documentation map](README.md) and update the page a reader already uses for that task.

## Choose the right home

| What changed? | Where to write it |
| --- | --- |
| How a player or contributor does one task | The relevant guide. Give the entry point, steps, expected result and limits. Check claims against current code, accepted data and configuration. |
| Project priority, dependency or release gate | The [roadmap](../ROADMAP.md). Name the next action, the proof it needs and the work it blocks. |
| Detailed implementation or qualification work | A focused task specification under its [track](TRACKS.md). Identify owner, step IDs, affected interfaces, open work and acceptance. Link back to the roadmap for priority. |
| A consequential design choice | Open the owning subject from the [decisions index](DECISIONS.md). Record the selected alternative, the reason and the evidence or constraint that could justify revisiting it. |
| A repeatable lesson from an investigation | [Learnings](LEARNINGS.md#keeping-this-useful). Describe the symptom, cause and check that can catch it again. |
| A result for a particular build, host or aircraft | A dated [research record](research/README.md). Link the source identity, test inputs, method, result, limits and reproducer. Research scripts and datasets belong under [root research](../research/README.md). |
| Contents of a distributed package | Its [tagged release notes](releases/). Keep the published description tied to that package. |

## Keep navigation focused

The [master map](README.md) is the entry point. Use the [plans index](plans/README.md) for specifications in that directory, the [tool index](tools/README.md) for execution procedures, and the two research indexes for [reports](research/README.md) and [reproducible inputs](../research/README.md). Indexes route readers; they do not repeat a guide's implementation status or the roadmap's priorities.

Keep a guide focused on one task or contract. Put operating steps before format details, and link each related subject to its authoritative section. Use a label that explains why the reader needs that destination. Link directly to an owner instead of through a master-index compatibility anchor. Preserve those old anchors for existing callers.

Before adding an index, check whether a useful parent map already exists. When joining or splitting documents, preserve unique requirements, decisions and evidence, update active inbound links, and leave frozen records tied to their original source.

## Retire a plan

1. Check each step against current source and evidence. Move unresolved work, including external acceptance, to the owning task or roadmap gate.
2. Transfer a design choice with its rationale, useful operating instructions and any unique reference, license, measurement or reproduction recipe to their respective homes.
3. Search for inbound links, anchors, paths in scripts, and instruction imports. Update active callers to their new destinations. Preserve frozen manifests and source hashes with their original snapshot identities.
4. Delete superseded prose. Git history preserves earlier revisions.

## Evidence and link checks

Use relative links to committed paths. Commit new evidence with the link to it. A path under a local cache such as `references/`, `.tools/`, `app/captures/` or `dist/` needs a documented download or regeneration recipe to work for another contributor. Generated data names its owning source and generator.

Keep a compact summary, the inputs required to reproduce it and appropriate primary evidence. Use JPEG at about quality 85 for ordinary views and lossless PNG for pixel-level comparisons, masks or measured color. Record rights and provenance. For large redistributable inputs, prefer a hash and acquisition recipe. The [large-file check](../tools/repo/check_large_files.py) checks tracked files against the project's 50 MiB allowance list and GitHub's 100 MiB limit.

Verify relative and reference-style links, heading anchors and explicit instruction imports against a fresh checkout. Check command paths and arguments against their scripts or help, runtime/evidence consumers and `git diff --check`. A document used as capture provenance changes that capture's input identity; preserve historical receipts under their recorded source instead of rewriting hashes. Software correctness, physical measurements, pilot acceptance and performance on a particular device each require their own evidence.

## Agent instruction files

The root [AGENTS.md](../AGENTS.md) contains durable shared rules. Nested instructions cover exceptions or invariants specific to that subtree. Read applicable files on the path to an edit and pass them to any helpers. The root [CLAUDE.md](../CLAUDE.md) imports `@AGENTS.md` and contains client-specific guidance. A Markdown link provides navigation only.

Put a new rule at the narrowest scope where it applies. Explain the triggering condition, required action and how to verify it. Keep commands in the [tool guide](TOOLS.md), helper routing in the [subagent guide](SUBAGENTS.md), and machine-specific preferences in local configuration. Check changes to loading or profiles in the affected client when available. Inspect the effective root, overrides, context budget and loading records if discovery is uncertain.

### Repository workflow skills

Use a skill for a repeatable outcome with project-specific decisions, hazards or
evidence requirements. Split when tasks need different context independently;
keep closely coupled steps together. A one-line command, generic language lesson,
changing machine inventory or tool schema usually belongs in help, a guide or the
implementation. Use short, intent-specific descriptions and conditional references.

The [skill maintenance guide](../tools/skills/README.md) owns the explicit catalog,
canonical `.agents` sources, generated `.claude` mirrors and integrity commands.
Retain third-party CodeRabbit client exclusions. Keep the Blender pack outside
default discovery and route to its preserved files through `openrc-blender`.
Check routing near misses as well as file structure; fewer characters alone do
not prove better agent decisions. Actual client loading and task quality require
their own observed evidence.

## Decision records

- Add an entry only for a consequential choice with a credible alternative or a non-obvious constraint. State the choice, reason, scope, owning step ID and canonical evidence. Include a concrete revisit condition when it is not already owned by the linked plan.
- Update the existing topic when a decision changes. Keep a short supersession note only when it prevents a likely mistake; dated reports and Git history retain the full reasoning. Do not append another chronological table or archive.
- Keep parameters, commands, feature inventories, benchmarks, pass counts and next actions in their authoritative homes. A local optimization or bug fix usually belongs in evidence or [LEARNINGS](LEARNINGS.md), not here.
- Label approved-but-unimplemented designs and experimental admissions explicitly. Check current contracts and consumers before turning an old status into a present-tense claim.
- Preserve valuable source/evidence records, verify links and heading targets, and update incoming links when consolidating an entry. Find the owner in the [track registry](TRACKS.md), then keep the proposal or unresolved choice in its subject specification. The [roadmap](../ROADMAP.md) owns cross-project priority.
