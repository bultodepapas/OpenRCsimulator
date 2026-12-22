# Subagent guide

Use helpers for work that is genuinely independent: a research question, a code map, a second opinion or an isolated implementation. Do short lookups and tightly coupled changes yourself. The lead agent always owns the design, the integration and the final checks.

## Lead agent and delegation rules

1. **Delegate for a reason.** One or two helpers are usually enough. Use more only for clearly separate questions or files.
2. **Write a self-contained brief.** Give the goal, the relevant files or diff, the rules that apply, and what a finished answer looks like. Check that the helper has the tools it needs.
3. **Separate the writers.** Research and review helpers do not edit. Give each writing helper its own files or worktree.
4. **Avoid shared-resource conflicts.** One owner runs each app session, device, benchmark or capture from launch to cleanup. Helpers commit, publish or delete only when the brief says so.
5. **Verify the result.** Check important claims against source and review the combined diff. Helper advice informs the lead; it is not an approval gate.

### Track delegated work through closure

Keep working while a helper runs. A timeout does not mean it finished: check the original task before starting it again. Before you finish, use each result you depend on or say what remains unresolved. For work on test machines, follow [parallel work and turns](tools/test-hosts.md#parallel-work-and-turns).

## Dispatch and return templates

Adapt these to the task and omit what does not apply.

```text
Goal: one question or bounded change
Inputs: paths, revision or diff, and uncommitted changes that matter
Scope: read-only, or the exact files you may write
Rules: relevant AGENTS.md rules and decisions already made
Done when: expected output and evidence
```

```text
Status: complete / partial / blocked
Findings: what, where, why it matters, and the evidence
Recommendation: preferred option, trade-offs and risks
Checks: what was actually run, and what was not
```

## Model routing and runtime support

Follow the user's model choices first. Otherwise prefer these settings for helpers and leave the lead model unchanged:

| Client | Preferred helper setting |
| --- | --- |
| Claude Code | `sonnet` with `high` effort |
| Codex | `gpt-6.1-terra` with `max` effort |

Use a lighter setting for simple tasks with clear checks, and a stronger one when the evidence is not good enough. If a profile or model is unavailable, use a suitable permitted substitute or continue alone, and mention it if it affects the result.

Three read-only profiles exist in both clients:

| Profile | Use it to |
| --- | --- |
| Researcher | Answer a source or code question and compare options |
| Draft helper | Propose a patch, algorithm or test as text |
| Good Enemy | Challenge a proposal or diff and look for a simpler option |

### Codex

[`.codex/config.toml`](../.codex/config.toml) registers `openrc_researcher`, `openrc_draft_helper` and `openrc_good_enemy`. Their files under `.codex/agents/` set the model and effort.

### Claude Code

[`.claude/agents/`](../.claude/agents/) defines `openrc-researcher`, `openrc-draft-helper` and `openrc-good-enemy`. They have no shell, write or MCP access, so include the diffs and test output they need. Use a general-purpose agent when the task requires commands or edits.

## What to check by subject

Add the matching row to a brief. These are the mistakes most likely to produce a convincing but wrong answer.

| Subject | Start with | Watch for |
| --- | --- | --- |
| Physical laws and aircraft behavior | [Physics lessons](learnings/physics.md), the aircraft's guide | Units, frames, datums and Reynolds regime. The model's own coefficients are not independent validation. |
| Kernel, state and events | [Architecture](STACK.md#boundaries-and-data-flow) | Rollback, checkpoint, publication order, replay and native parity |
| Numerical methods | [Numerical checks](tools/physics.md#numerical-change-checks) | Hiding instability by changing clamps, timestep or golden flights |
| Flight comparison | [Flight-test battery](../research/flight-test/README.md), [flight logs](FLIGHT-LOGGING.md) | Changing several things at once. Replay does not re-trim or repeat device, rate and expo processing. |
| Aircraft data and generators | [Aircraft contract](AIRCRAFT_CONTRACT.md) | Editing generated output. Schema acceptance is not calibration. |
| Radio and controls | [Controller plan](plans/controller-support.md) | Polarity, reconnect, focus loss and saved profiles. Mocked axes do not qualify a real radio. |
| Engines, batteries and fuel | [Shaft](PROPULSION-CORE-PLAN.md), [electric](ELECTRIC-PROPULSION-PLAN.md), [glow](GLOW-ENGINES.md), [fuel](FUEL-SYSTEM.md) | Comparing different propellers, voltages or RPM; mass and balance changing with fuel |
| Ground contact and crashes | [Ground model](research/ground-physics/GP-05/README.md), [crash guide](CRASH-DAMAGE-PLAN.md) | Mixing contact physics, visual breakup and cost estimates |
| Helicopters and multirotors | [Helicopter guide](HELICOPTER.md), [drone plan](plans/drone-racing.md) | Treating the two families as one contract |
| Wind and weather | [Wind and atmosphere reference](WIND-ATMOSPHERE-REFERENCE.md) | Frames, sample timing and seed identity; confusing visual with physical weather |
| Rendering and landscapes | [Visual quality](VISUAL-QUALITY-PLAN.md), [landscapes](LANDSCAPES.md), [graphics tools](tools/graphics.md) | Unmatched captures; visual and collision geometry drifting apart |
| Performance | [Tool index](tools/README.md#rendering-and-performance) | Wrong backend, a busy machine, or one component's gain reported as a whole-flight gain |
| Menus and player flows | [First launch](FIRST-LAUNCH.md), [menus](MENU-PLAN.md) | Focus, cancel, invalid input, restart and saved state |
| Audio | [Audio guide](AUDIO-PLAN.md) | Claiming a listening check that did not happen |
| Assets and licenses | [Source deliveries](../assets/source-deliveries/README.md) | A free download does not imply redistribution rights |
| Companions and scenarios | [Companions](AI-FLIGHT-COMPANIONS.md), [failure practice](plans/failure-mode.md) | Seeds, control ownership and incompatible combinations |
| Releases | [Release sequence](TOOLS.md#release-sequence) | Treating a source check as proof that the package works |

The [2026-11-15 investigation](research/agent-orchestration-2026-11-15.md) holds the research and client documentation behind this guide.
