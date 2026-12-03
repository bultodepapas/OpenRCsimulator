# OpenRC agent skills: research, audit and refactor

**Date:** 3 December 2026. **Track:** DX-SKILL-01…04. **Baseline:**
`2b6aabe5a1a5292c8d6843f18bd6a49c173a0dc7` on `main`.
**Working branch:** `research/atomic-agent-skills-2026-12-03`.

## Decision

Use a small discoverable set of coherent OpenRC workflows with precise triggers,
then load detailed references only when a task needs them. Split the existing
mixed tool guidance around independently requested outcomes: MCP integration,
managed remote tests, focused Godot checks, GOD TEST campaigns and native C++ work.
Keep the release workflow together and retain a single paint workflow with
conditional technical detail.

The largest reduction comes from moving the **94-skill Blender pack** out of both
clients' default catalogs and retaining it once as an on-demand reference pack.
This preserves its 270 files, upstream revision, license and relative tree. It
changes discovery: individual specialists are no longer native client commands;
`openrc-blender` reads their explicit paths. That tradeoff is intentional and
reversible through an opt-in installation, documented in the
[Blender guide](../../../tools/blender/README.md#skills).

This branch implements the instruction/catalog refactor and its integrity tooling.
It does not migrate simulator code, upgrade an engine/compiler/MCP protocol,
reconfigure remote hosts, qualify a new native backend or establish an agent speedup.
The current [workflow catalog](../../../tools/skills/README.md) owns operation;
this document records the dated rationale and evidence.

The follow-up [external C++ skill review](external-cpp-skills.md) inspects 16
entries from 11 repositories and relevant forum discussions, with pinned sources,
concrete defects and OpenRC-specific adaptation recommendations. It adds research
without changing the active catalog.

## Main reconciliation on 3 December 2026

The original baseline tables and 24-case evaluation below describe the initial
refactor. A subsequent review integrated main
[`7e83f4d`](https://github.com/bultodepapas/OpenRCsimulator/commit/7e83f4d545f63861026882ebc95fd49bd50dee9d)
in merge
[`a9cf112`](https://github.com/bultodepapas/OpenRCsimulator/commit/a9cf112faf404c0f7fc4697cc9630d656bce2b26).
The follow-up entries in [metrics](context-metrics.json) and
[evaluations](evaluations.json) retain the exact source identities and scope.

Main independently added `openrc-godtest` and narrowed direct routing between
vehicle campaigns, live debugging and repository checks. The reconciled branch
preserves that routing and the implemented source launchers, family discovery,
`quick`, ordered mixed campaigns, compatible vehicle overrides and brief reports.
It keeps managed ownership, source identity and performance-evidence limits in the
same campaign workflow. Main's Claude God Test entry is a forwarding stub; this
branch retains its existing generated-mirror policy, with `.agents` as the authoring
source and checked complete copies for Claude.

The native skill now explicitly names performance measurement. Its conditional
map links production effective-flag records, the timing ledger, method-statistics
coverage and the same-binary switch A/B harness. Platform coverage, CI promotion
and roadmap status remain with their current owners; no new general acceptance
threshold or qualification waiver is introduced.

| Catalog source measure | Reviewed main | Reconciled branch |
| --- | ---: | ---: |
| Codex entries | 102 | 12 |
| Claude entries | 99 | 10 |
| Codex name + description characters | 17,488 | 2,830 |
| Claude name + description characters | 16,779 | 2,306 |

These remain source-character measurements, not model tokens or measured speedups.
The main runtime, native source, GOD TEST implementation and test-pool source are
preserved exactly. Additional work changes instructions, routing, references and
their review evidence.

Five fresh routing cases matched four expected selections. Native measurement was
not selected because the description did not explicitly cover it. The description
was corrected; two different held-out prompts then selected the native workflow
for measurement and no project skill for generic C++ education. The original 4/5
result remains recorded, and the original 24-case trial was not rerun or relabeled.

Verification passed 12 skill-management fixtures, four campaign fixtures, three
brief-report fixtures, full first-party YAML validation, exact mirrors/vendor
hashes and 210 skill links. The Linux launcher discovered both car scenarios and
expanded the ordered five-family campaign in dry-run mode. Review clarified that
dry-run plans the lease budget without admitting a host, and that suite report
and resume reject a mismatch between recorded `cases` and `planned_cases`.
No live simulator, fleet operation, native build or hardware qualification was run.

## Investigation method and scope

The review combined current primary-source internet research with direct inspection
of the repository at the stated baseline. Sources include OpenAI and Anthropic
engineering/product guidance, the Agent Skills specification and authoring guidance,
the current SkillsBench paper, MCP documentation, and Godot/C++ primary documentation.
The [source ledger](sources.json) records 18 sources with access dates and the claim
each supports. Living documentation is not assigned an invented publication date.
The most directly relevant dated model-specific guidance found is OpenAI's
11 September 2026 article; this is a December review, not a claim that a new
December consensus has been demonstrated.

Repository inspection covered root/scoped instructions, both skill directories,
client configuration, the tool index, debug/MCP source, checked-runner and queue
contracts, remote host guides, GOD TEST, native builders/guides and the native
migration roadmap. Independent helpers researched general skill design, audited
native contracts and audited execution tooling. The lead integrated the actual
source-backed findings. A separate reviewer challenged the architecture and
implementation. Fresh-context trials then exercised routing and two consequential
reasoning boundaries without operating the fleet.

Current source and accepted project contracts take precedence over dated research.
For example, a newly published MCP specification is useful background but does not
mean the repository server implements it. Existing branch permissions and resource
ownership remain unchanged.

## What the baseline actually contains

| Measure | Codex catalog | Claude Code catalog |
| --- | ---: | ---: |
| Discoverable skill entries | 101 | 98 |
| Name + description characters | 18,237 | 17,528 |
| Full frontmatter characters | 49,415 | 48,280 |
| Complete skill body words, if every body were read | 29,194 | 25,799 |

These are source measurements, not effective model tokens. Hosts can format,
truncate, omit or deduplicate metadata differently; their behavior must be observed.
The complete-body totals are deliberately **not** presented as startup context.

There are five project-owned skills in `.agents`: `openrc-tools`, `openrc-debug`,
`openrc-blender`, `openrc-skins` and `openrc-release`. Their bodies total 3,359
whitespace-separated words. They are useful, relatively modest documents rather
than giant monoliths. The problem is mixed responsibilities and duplicated mutable
operating detail, plus an oversized unrelated discovery catalog.

The 94 Blender craft/style skills are copied into both clients. The 98 common skill
names have identical bodies at this baseline; there is no observed mirror drift.
`autofix`, `code-review` and `openrc-release` appear only in `.agents`. CodeRabbit's
client difference is intentional under [tooling policy](../../TOOLS.md#local-cli-and-agents).
The release asymmetry is corrected by mirroring the same authorization-aware
workflow into Claude. Nine trailer skills already live outside default discovery,
providing a repository precedent for task-loaded specialist material.

### Concrete findings addressed

| Finding | Why it matters | Change |
| --- | --- | --- |
| `openrc-tools` repeats an outdated omitted-platform default | Current MCP routing consults reviewed `routing.json` before falling back to the caller's OS; CLI defaults differ | Managed execution has one focused skill linked to the queue owner |
| Blender's trigger includes any MCP task | Simulator or test-pool work can activate unrelated asset guidance | Trigger now identifies Blender scenes, meshes, rigs and GLBs |
| Blender skill hardcodes Godot 4.7.2 and one renderer | The baseline has a newer pin and multiple renderer lanes | Read current pin and affected graphics/export contract |
| Debug skill promises a fresh snapshot after every action | An action can be acknowledged while its follow-up snapshot fails; blindly repeating can duplicate a mutation | Observe current state after partial success |
| Debug skill describes frame events as causes | The implementation reports observations; attribution requires a controlled investigation | Preserve freshness and causality limits |
| A launch example assumes an immediate port | Managed launch may return queued ownership without readiness | Observe the retained session until ready |
| No focused native workflow skill | The two native owners have non-interchangeable builders, ABIs and qualification evidence | Add project-specific C++ guidance |
| Large duplicated Blender discovery pack | Most simulator tasks need none of its craft/style metadata | Keep one pinned reference tree behind the Blender router |

The original skills can be inspected at the
[baseline tree](https://github.com/bultodepapas/OpenRCsimulator/tree/2b6aabe5a1a5292c8d6843f18bd6a49c173a0dc7/.agents/skills).
Current behavior is established by [MCP source](../../../tools/debug/mcp_server.py),
[pool routing](../../../tools/testqueue/pool_mcp.py), the
[queue contract](../../../tools/testqueue/README.md), the
[engine getter](../../../app/get-godot.sh) and
[GOD TEST guide](../../../tools/godtest/README.md).

## What current experts and evidence support

### Smaller context is a design objective, not a skill-count contest

OpenAI's September guidance identifies catalog-description truncation, overbroad
triggers and overprescriptive instructions as practical problems. It recommends
minimal routers and conditional reading [S01]. Current Codex documentation
separates the initial metadata budget from selected skill content, and describes
shortening or omitting entries when the catalog is large [S02]. These are
client-specific behaviors, not a universal token allocation rule.

Agent Skills guidance supports a coherent unit of work and warns against both
excessive breadth and fragmentation [S03]. Therefore the useful meaning of
“atomic” here is **one independently recognizable outcome with the context needed
to complete it**. It does not mean one shell command, one tool invocation, one
heading or the shortest possible Markdown file.

A remote test request needs selection, source freezing, admission, observation,
recovery, evidence retrieval and teardown to remain connected. Splitting those
into seven skills could remove the very lifecycle knowledge that makes the
workflow reliable. Conversely, repairing MCP registration and painting an atlas
are independent tasks even when both happen to use MCP.

### Empirical results are supportive but limited

SkillsBench v4, dated 14 June 2026, evaluates 87 tasks across 18 model–harness
configurations. Curated skills raise average pass rate from 33.9% to 50.5%, but
13 tasks have negative effects. Its bundle-size analysis concerns skills attached
to **one task**, not the installed repository catalog [S07]. It cannot justify a
universal three-skill repository or predict the benefit for this simulator.
Heavy procedures can displace a better model strategy. This motivates compact
project conventions and a measured comparison, not an assumption that adding a
skill improves everything.

Anthropic distinguishes capability-improvement skills from encoded team workflows
and recommends testing their value as models change [S08]. This supports retaining
OpenRC's unusual recovery/parity conventions while avoiding a generic C++ textbook.
Description evaluation and output evaluation are separate: the former checks
selection, the latter checks the quality of the executed task [S05, S06].

### MCP tools and skills solve different problems

Tool schemas expose executable capabilities; a skill tells an agent when and how
to compose the repository's capabilities. Primary tool-design guidance emphasizes
useful boundaries and bounded outputs [S09]. Deferred schema discovery and
programmatic orchestration can reduce context, but only when supported by the
runtime; creating a Markdown skill does not implement those capabilities [S10].

MCP's specification describes discovery and structured tool results [S11]. Its
maintainers explicitly distinguish behavioral hints from enforcement [S12]. Queue
admission, durable identities and execution restrictions must remain implemented
in tools. A skill explains them; it does not replace them or expand permissions.

## Architecture implemented on this branch

| Workflow | Boundary | Detail loaded only when relevant |
| --- | --- | --- |
| `openrc-tools` | Select an unfamiliar tool route | Existing tool index or the selected workflow |
| `openrc-godot-tests` | Choose/write a focused script check and interpret its verdict | Test conventions, affected subtree and checked-runner guide |
| `openrc-remote-tests` | Submit/observe/recover managed tests or prepare a named host | Mac, Linux or PRIMIS guide only for that host |
| `openrc-mcp` | Connection, registration, discovery, transport or server changes | Effective schemas and offline protocol fixtures |
| `openrc-debug` | One owned running simulator session | Frame, leak, profiler or bug-state diagnostic map |
| `openrc-godtest` | Source-bound vehicle scenarios, mixed campaigns, tours and report interpretation | Requested campaign and managed/standalone route |
| `openrc-native-cpp` | Native implementation, migration, measurement and build/parity/qualification | Owner/platform-specific verification map |
| `openrc-blender` | Repository asset workflow and Blender Lab adaptation | Director and selected preserved craft files |
| `openrc-skins` | One stock-paint authoring/verification workflow | UV/material detail and shared-host verification |
| `openrc-release` | Coherent candidate-to-verified-release workflow | Its existing manual and affected package contracts |

The canonical first-party files are in `.agents/skills`. An explicit
[catalog](../../../tools/skills/catalog.json) controls exact `.claude` mirrors.
The new [management tool](../../../tools/skills/manage.py) does not clear a client
directory or overwrite unrelated skills. It refuses unknown mirror-only content
and symlinks. Source files use stable line endings, and a hash manifest preserves
the unchanged vendor pack. The existing CI preflight and local quick phase now
run the inexpensive integrity checks.

### Ownership of information

| Information | Home | Reason |
| --- | --- | --- |
| Durable repository invariants | Root `AGENTS.md` | Apply across tasks |
| Simulation or test-subtree rules | Scoped `AGENTS.md` | Apply whenever that code is edited |
| Repeatable decisions for one outcome | Skill | Selected by user intent |
| Detailed schemas, host procedures, version pins and numerical contracts | Existing owner guide/config/source | Avoid conflicting copies |
| Reliable mechanics and validation | Existing tools or the new mirror/integrity script | Deterministic behavior is executable |
| Dated findings and comparisons | This research record | Preserve source identity and limits |

A skill can have several steps without being too broad. A reference can be long
without polluting unrelated tasks if its loading condition is explicit. An agent
should not read `openrc-tools` merely because a task touches the repository, nor
load `openrc-mcp` just because it calls an already understood typed tool.

## Why C++ deserves a project skill

The native migration needs a guide to OpenRC's actual contracts. The aircraft
[native roadmap](../../plans/native-kernel-roadmap.md#admission-rule) already has a
performance-port admission policy, including measuring costs and considering
removal, decimation, sharing or fewer boundary crossings. It explicitly allows
native-first work justified by correctness or maintainability without a budget
overrun. The new skill links this policy instead of inventing another threshold.

The aircraft kernel and ground-vehicle evaluator have independent owners.
Their Windows routes even use different compiler families: the aircraft guide
qualifies its MinGW route, while the ground evaluator has a distinct MSVC route.
They must not exchange ABI assumptions, installer receipts or qualification
rosters. A single generic build recipe would be actively misleading.

The skill preserves float64 state, the fixed simulation clock, accepted-state
commit/publication, checkpoint/rollback and the selectable reference contract.
For aircraft changes it routes to the exactness rules, including operation order,
qualified arithmetic and malformed inputs. An intentional arithmetic or ABI change
is possible through its owning design and qualification process; routine cleanup
does not silently authorize it.

Godot's current documentation confirms that engine/bindings ABI precision must
match and that active scene-tree operations have threading constraints [S13, S14].
Float64 simulation storage does not by itself imply a double-precision engine
build. Moving code to C++ does not make all Godot APIs safe on worker threads.
Compiler floating-point settings are semantic changes, as documented by LLVM
[S15]; ordinary C++ ownership guidance is supporting background [S16], not a
separate skill full of advice the agent already knows.

The verification map distinguishes a compiled library, a focused oracle,
complete installation roster, observed backend selection, replay/rollback,
packaged runtime and measured production flight. A request for native execution
can still fall back to the reference; confirm actual backend and call coverage.
A successful build or old receipt cannot establish target-machine performance.
Planned NK engineering improvements remain plans; this branch does not claim
new sanitizer or warning CI coverage that the source has not implemented.

## Remote tests, MCP and GOD TEST: important distinctions

**Managed tests.** Choose a stable request ID before submission so recovery is
possible even if the first reply is lost. Observe with `sim_test_status`; repeating
`sim_test_run` still requires the same jobs/source. Keep inputs stable until the
source is frozen. Recover existing work under its original identity and selected
host; recovery does not mean rerunning a failed test. If an older caller omitted
the ID, inspect earlier requests and reconcile before submitting again.

**Platform selection.** The current reviewed routing registry can supply defaults
for eligible MCP scripts, while CLI defaults differ. Preserve a required OS
explicitly. A passing test on one selected host does not prove all platforms.
Load machine-specific access details only when preparing that machine; credentials
and trusted keys stay in existing private configuration. SSH success is not
proof of graphical readiness or admission.

**MCP integration.** Distinguish wire request IDs, durable batch IDs and simulator
session handles. An accepted action with failed observation is not a safe reason
to repeat the action. `sim_stop` owns the interactive-session route; it is not
batch cancellation. Current server versions and tools come from the checkout and
live client, not the latest specification found in a search.

**GOD TEST.** This is the repository's campaign tool, not Go testing, GUT or a
synonym for every Godot script. Its aircraft `fleet` differs from `sim_fleet`'s
compute-host inventory. Current V1 coverage differs from the planned scenic/crash
revision. Managed graphical adapters support a narrower route than remote checked
scripts. The worker controls frozen engine/output/snapshot paths on enrolled
hosts. Read the owning recovery rules before resuming a campaign.

**Evidence.** Keep execution, data completeness, requested coverage, flight outcome
and performance verdict distinct. Headless checks cannot qualify rendered quality.
An eligible `compare` result is not proof of a statistically meaningful speedup.
Process cleanup and file deletion are different operations. Preserve originals and
failed attempts rather than rewriting provenance to fit a desired result.

## What should not become a separate skill

| Candidate | Decision |
| --- | --- |
| General C++ syntax, RAII or container advice | Keep as background/reference; project-specific native contracts justify the skill |
| One skill per compiler, OS, header or build flag | Use the native owner/verification map unless repeated independent usage demonstrates a need |
| SSH connection, screenshot, status polling or one tiny command | Keep inside the relevant lifecycle or tool help |
| Every `sim_*` tool | Let live schemas define arguments; skills cover coherent outcomes |
| One skill per aircraft or test script | Use catalog/data and owning test guides |
| Separate UV, metallic-paint and normal-map skills | Keep conditional references within stock-paint authoring |
| Multiple miniature release skills | Retain one candidate/identity/recovery workflow |
| A new test, orchestration or MCP framework | Reuse the established tools; none is needed for this refactor |
| Blanket mandatory research/profile/test reading before every edit | Trigger reading by the requested work and affected contracts |

A future stutter-attribution or flight-validation skill could be justified if
repeated tasks show that the current route fails to surface non-obvious knowledge.
There is no need to create it merely to increase the catalog. The test is whether
an independent request repeatedly needs distinct decisions and evidence.

## Context measurements after the refactor

| Measure | Codex before → after | Claude before → after |
| --- | ---: | ---: |
| Default discoverable skill entries | 101 → 12 | 98 → 10 |
| Name + description characters | 18,237 → 2,804 | 17,528 → 2,280 |
| Reduction in that metadata measure | 84.6% | 87.0% |

Codex retains its two intentional CodeRabbit entries in addition to ten OpenRC
workflows. The full before/after inventory is in [context-metrics.json](context-metrics.json).
It excludes path formatting and does not estimate tokens. The new first-party
bodies collectively remain close to the original total while covering five new
workflow boundaries; the intended benefit comes from selecting less irrelevant
material per task, not from deleting all available knowledge.

The router body is 189 words versus 527 at baseline; core live-debug guidance is
251 versus 504; paint entry guidance is 522 versus 1,157, with unique UV/material
and host detail retained in conditional files. The 777-word release body remains
together because its candidate/recovery/publishing sequence is tightly coupled.
These are observed source sizes, not evidence of a universal optimal word count.

## Validation and review

The [evaluation record](evaluations.json) retains routing observations, offline
incident/native-claim responses, review corrections and execution scope.

- Ten first-party skills passed full YAML validation; the repository checker also
  enforces its documented two-field metadata subset and exact client mirrors.
- Twelve disposable integrity fixtures passed, including malformed metadata,
  unknown files, unrelated skill preservation, symlink refusal, changed vendor
  bytes and accidental vendor reintroduction.
- All 270 relocated Blender files match both their pinned hash manifest and the
  original baseline bytes. The license and shared references remain present.
- The implementation commit `b1ebdb216488b4ee76605de3946a077c8e48181f` passed checks for
  188 skill Markdown links and 67 new/changed links in other Markdown. These checks
  validate repository targets and anchors; they do not fetch external URLs.
- A fresh sparse checkout of that commit passed the mirror/hash checks and all 12
  fixtures with `core.autocrlf=true`. All 48 first-party Markdown/YAML files retained
  LF and the checkout remained clean. This emulates Git checkout conversion on
  Linux; it is not a native Windows or Claude client execution. The precise tested
  tree and scope are retained in the final verification entry.
- One fresh-context helper routed 24 prompts using only names/descriptions, without
  the expected cases. It matched the exact expected set in 22 cases. In the two
  composition differences it chose GOD TEST alone for a Mac tour and both GOD TEST
  and remote tests for a fleet terminology comparison. All 24 chose the intended
  principal workflow or correctly chose none. These differences remain recorded,
  rather than redefining the expectations after seeing the output.
- An offline recovery trial retained the original request, chose status before
  recovery and rejected a new-ID/host retry for uncertain frozen work.
- A separate offline native-claim trial rejected an aircraft receipt for ground
  qualification and distinguished build success from actual backend coverage. It
  exposed an overly broad performance-policy link: the skill now explicitly
  confines NK thresholds to the aircraft kernel and routes ground work to its own
  owner. The trial inspected available guide/loader/session source; additional
  missing-blob reads were blocked by its offline scope, so it did not inspect the
  builder itself.
- Independent review found a real validator gap: permissive parsing could accept
  invalid YAML. The checker now requires JSON-quoted descriptions in a strict
  two-field subset, with negative witnesses. Review also led to choosing stable
  IDs before the initial managed submission, not only retaining returned IDs.

These trials do not test native Codex/Claude automatic invocation, live remote
execution, simulator behavior or improvement over the old skills. No Claude client
was available for a native discovery trial. No full simulator suite, native build,
GPU campaign or fleet mutation was needed to validate this instruction-only
behavioral scope. CI integration is present; hosted CI outcome must be checked
separately and is not inferred from local checks.

For a later effectiveness measurement, use held-out representative tasks on the
actual clients with fixed source/model/tool availability. Compare old/new or
skill/no-skill conditions, retaining selection, unnecessary reading, completed
outcome, recovery mistakes, tool calls, elapsed time and observed token usage.
Use multiple runs where variance matters. Keep live campaign trials on admitted
resources and never convert an instruction test into an unapproved host operation.

## Alternatives considered

Keeping all 94 Blender descriptors while only shortening the five OpenRC bodies
would be less disruptive, but misses the dominant unrelated catalog. Client-specific
visibility overrides could preserve direct invocation, but depend on client/version
support and would leave two mechanisms to maintain. The portable file-based route
is simpler for this branch; a few frequently requested wrappers can be restored
later if usage supports them [S17].

Creating dozens of command-sized skills would increase names, description overlap
and lifecycle fragmentation. Keeping one large tool skill would continue mixing
registration, test recovery, graphics and native work. The selected ten outcomes
fit existing user requests and maintained tool owners. Ten is an explicit current
design choice, not a rule inferred from a paper.

## Sources

All sources accessed 2026-12-03. Dates below are publication/specification dates
where shown; undated entries are living documentation. The ledger identifies
which claim each supports.

- **S01. OpenAI** — [Rethinking skills and prompts for GPT-6 Astra](https://developers.openai.com/blog/rethinking-skills-and-prompts-for-gpt-6-astra). 2026-09-11.

- **S02. OpenAI** — [Build skills](https://learn.chatgpt.com/docs/build-skills). Living documentation.

- **S03. Agent Skills** — [Best practices for skill creators](https://agentskills.io/skill-creation/best-practices). Living documentation.

- **S04. Agent Skills** — [Specification](https://agentskills.io/specification). Living documentation.

- **S05. Agent Skills** — [Optimizing skill descriptions](https://agentskills.io/skill-creation/optimizing-descriptions). Living documentation.

- **S06. Agent Skills** — [Evaluating skill output quality](https://agentskills.io/skill-creation/evaluating-skills). Living documentation.

- **S07. SkillsBench authors** — [SkillsBench v4](https://arxiv.org/html/2602.12670v4). 2026-06-14.

- **S08. Anthropic** — [Improving skill-creator: Test, measure, and refine Agent Skills](https://claude.com/resources/articles/improving-skill-creator-test-measure-and-refine-agent-skills). 2026-03-03.

- **S09. Anthropic** — [Writing effective tools for agents — with agents](https://www.anthropic.com/research/writing-tools-for-agents). 2025-09-11.

- **S10. Anthropic** — [Introducing advanced tool use](https://www.anthropic.com/research/advanced-tool-use). 2025-11-24.

- **S11. Model Context Protocol** — [Tools specification](https://modelcontextprotocol.io/specification/2026-07-28/server/tools). 2026-07-28.

- **S12. Model Context Protocol** — [Tool Annotations as Risk Vocabulary](https://blog.modelcontextprotocol.io/posts/2026-03-16-tool-annotations/). 2026-03-16.

- **S13. Godot** — [About godot-cpp](https://docs.godotengine.org/en/stable/tutorials/scripting/cpp/about_godot_cpp.html). Living documentation.

- **S14. Godot** — [Thread-safe APIs](https://docs.godotengine.org/en/stable/tutorials/performance/thread_safe_apis.html). Living documentation.

- **S15. LLVM** — [Clang Compiler User Manual](https://clang.llvm.org/docs/UsersManual.html). Living documentation.

- **S16. C++ Core Guidelines authors** — [C++ Core Guidelines](https://isocpp.github.io/CppCoreGuidelines/CppCoreGuidelines). Living documentation.

- **S17. Anthropic** — [Extend Claude with skills](https://code.claude.com/docs/en/skills). Living documentation.

- **S18. Godot** — [godot-cpp source and README](https://github.com/godotengine/godot-cpp). Living documentation.
