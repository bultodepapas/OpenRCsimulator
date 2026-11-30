# Agent instructions and delegation

Scope: consequential choices and trade-offs for agent instructions and delegation. [Decision index](../DECISIONS.md) · [Current roadmap](../../ROADMAP.md). Dated evidence retains its original scope; the linked guides own current operation.

## Keep a senior lead with bounded, evidence-producing helpers

**DX-06 agent-guidance follow-up, 2026-11-15; documentation and local profiles.**
The user's selected strongest lead retains design, definitive implementation,
integration and verification. Prefer Terra/max and Sonnet/high helpers for useful
independent investigation, drafts and challenge; choose task fit and actual
capabilities before dispatch. The lead may apply examined drafts directly and
resolve findings itself. Zero helpers or lighter supported effort can be appropriate
when the task and acceptance checks justify them, subject to explicit user choices.

The [21-question investigation](../research/agent-orchestration-2026-11-15.md) supports
bounded briefs, actual input identities and evidence-based acceptance, while finding
no universal benefit from more agents, maximum effort or a copied framework.
Preserve native delegation and existing permissions instead of adding a separate
orchestration service. [SUBAGENTS](../SUBAGENTS.md) owns current behavior and runtime
limits. Register named Codex roles without global helper-default or concurrency
keys: integration on 0.144.5 found that the proposed newer scalar fields caused
configuration fallback. Keep model/effort pins in the profiles and observe native
runtime limits. Revisit routing and budgets when client behavior changes or representative
OpenRC outcomes demonstrate a better tradeoff; this policy is not a measured gain.

## One shared agent rule source, with task-specific detail

**DX-06 instruction audit, 2026-11-19.** Keep durable project rules in `AGENTS.md` and a small `CLAUDE.md` with an explicit import. Read applicable nested instructions before editing; keep detailed delegation, commands, architecture, current work and dated evidence in their existing homes. This removes repeated startup context without removing the selected lead, helper preferences, physics/evidence contracts or existing authorization.

Current Claude Code can load AGENTS natively, but compatibility and loading vary by client/session configuration. Retain the import rather than a second copy or a Windows-sensitive symlink. Repository prose does not enforce permissions or prove discovery. The [source review](../research/agent-orchestration-2026-11-15.md#instruction-file-audit--2026-11-19) records official guidance, GitHub counterexamples and the source audit; [maintenance conventions](../DOCUMENTATION.md#agent-instruction-files) own future edits. No runtime performance or instruction-adherence improvement is claimed without measurement.
