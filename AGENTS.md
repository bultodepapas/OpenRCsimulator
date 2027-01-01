# Repository guidance

OpenRC Simulator is a realistic RC flight simulator built with Godot and a native C++ physics kernel. The app lives in `app/`. The Ugly Stik is the reference aircraft for flight behavior.

This page holds the rules that apply everywhere. Everything it links to is reference material: open a guide when the task needs it. Where a guide does not cover your case, use your engineering judgment and say what you chose.

## How we work

- **Fix causes where they live.** When a problem shows up on one vehicle, find the owner of the behavior. Shared behavior gets a shared fix, checked on another affected vehicle. Geometry, calibration and aircraft-specific laws stay with their aircraft.
- **Prefer native C++** for simulation and performance work. See [native development](#native-development).
- **Reuse before building.** Look for an existing tool, asset or Godot feature first. Preserve licenses and provenance.
- **Keep changes focused and reviewable.** Fix small defects you find along the way when they are in scope; report the others.
- **Be accurate about evidence.** Say what you ran and what remains unchecked. Passing software checks does not prove physical realism, pilot acceptance or performance on target hardware.
- **Write all documentation and instructions in English.** Localized player text is the exception.

## Start here

1. Run `git status`. Other people and agents may be working in the same tree: preserve their changes and stage only yours. Commit, push or merge when the request calls for it.
2. Read any nested `AGENTS.md` between the root and the files you will edit.
3. Find the guide for the task below. Current code, configuration and accepted data define what is implemented; dated research describes only the build it tested.

| Task | Read |
| --- | --- |
| Find any guide | [Documentation index](docs/README.md) |
| Setup, launch, dependencies or exports | [Tooling guide](docs/TOOLS.md) |
| Architecture and shared interfaces | [Architecture](docs/STACK.md) · [One-engine plan](docs/plans/one-engine.md#decision) |
| Who owns a file, subsystem or step ID | [Track ownership](docs/TRACKS.md) |
| Current priorities and release gates | [Roadmap](ROADMAP.md) |
| Aircraft data, geometry or generators | [Aircraft contract](docs/AIRCRAFT_CONTRACT.md) |
| Flight handling and physics tuning | [Flight logging and replay](docs/FLIGHT-LOGGING.md) · [Physics tools](docs/tools/physics.md) |
| Known traps in a subsystem | [Learnings](docs/LEARNINGS.md) |
| Documentation or agent instructions | [Documentation maintenance](docs/DOCUMENTATION.md) |

Run the app with the pinned engine. A fresh checkout needs the import once:

```sh
"$(app/get-godot.sh)" --headless --path app --audio-driver Dummy --import
"$(app/get-godot.sh)" --path app
```

## Discover code

Use `rg` and read the source. If your client has a code-graph tool, use it for call paths and confirm its results against the current files.

## Tools

Check the [tool index](docs/tools/README.md) before writing a probe. Open the matching skill:

| Task | Skill |
| --- | --- |
| Tests, traces, flight cards, captures or compiler warnings | [openrc-tools](.agents/skills/openrc-tools/SKILL.md) |
| Drive or debug the running app | [openrc-debug](.agents/skills/openrc-debug/SKILL.md) |
| Repeatable scenarios and performance tours | [openrc-godtest](.agents/skills/openrc-godtest/SKILL.md) |
| Build, change or finish any vehicle: aircraft, cars, boats and the rest | [openrc-vehicles](.agents/skills/openrc-vehicles/SKILL.md) |
| Paints, liveries and material finishes | [openrc-skins](.agents/skills/openrc-skins/SKILL.md) |
| Blender assets and export | [openrc-blender](.agents/skills/openrc-blender/SKILL.md), before any general Blender skill |
| Free disk space or delete old leftovers on any machine | [openrc-cleanup](.agents/skills/openrc-cleanup/SKILL.md) |
| Prepare, monitor or publish a release | [openrc-release](.agents/skills/openrc-release/SKILL.md) |
| Trailer production or CodeRabbit review | [Trailer skills](tools/trailer/README.md) · [CodeRabbit](docs/TOOLS.md#local-cli-and-agents) |

### Machines and storage

- Run a focused script with the [checked runner](docs/tools/shared.md#one-godot-script) or the [test pool](tools/testqueue/README.md#mcp-checked-batches). Both handle host admission.
- Keep [product telemetry](docs/plans/telemetry/architecture.md#admission-and-lifecycle) off during internal builds and tests. Set `OPENRC_TELEMETRY_DISABLE=1` when testing a published binary manually. Use only loopback receivers for telemetry tests.
- Before a suite, build, benchmark or visible session, [choose a host](docs/tools/test-hosts.md). Two owner limits always apply: **Megatrón** (the Linux development VM) takes light checks only, and **Ángel** (the owner's Mac) needs permission first.
- Benchmarks need the machine to themselves. Never stop another session or bypass a host's queue.
- On the owner's Windows workstation keep `C:` free. **Use only `D:\OpenRC\` for OpenRC work on `D:`.** Create that folder if missing. Keep all tools, copies, caches, temporary files, queue workspaces, captures and exports on that drive inside it. Follow the [storage and cleanup guide](docs/TOOLS.md#scratch-and-caches).

## Simulation and verification

These boundaries protect correctness. Changing one is an architecture decision, not a local shortcut.

- **Numbers:** simulation state is float64. Keep Godot's 32-bit math types out of `app/sim/` and `app/physics/`; `app/test.sh` enforces this, including in Markdown there.
- **Time:** the simulation runs at a fixed 240 Hz, independent of frame rate. Shaders animate from the simulation clock and never read `TIME`.
- **Direction of data:** rendering, audio and UI read accepted simulation state and never write back into it.
- **Ownership:** a `Simulation` steps one installed `VehicleModel`. Vehicle laws live in the model; the kernel owns commit, checkpoint and rollback.
- **Aircraft data:** use `openrc-aircraft v2`, with `{value, unit, kind, source}` for each quantity. Label estimates. Invalid data must refuse to fly.
- **Generated files:** change the source or generator and regenerate. Preserve node names such as `airplane`, `propeller` and `*_hinge`.

Choose checks by what the change can break:

- **While editing,** run the smallest test that exercises the change. Godot can report script errors and still exit zero, so use the checked runner.
- **Before finishing,** check affected consumers. Use the full suite for broad or uncertain changes and releases. [Verification scope](docs/tools/shared.md#verification-scope) has examples.
- **For physics changes,** compare before and after with the same inputs, and add the relevant [numerical checks](docs/tools/physics.md#numerical-change-checks). Re-record golden flights only for an intended, explained change.
- **For documentation,** check content, links and `git diff --check`.

Keep unfinished scripts outside `app/`, because the suite parses every script there. Avoid constant names that shadow Godot classes, such as `Panel` or `Label`. The three.js prototype in `prototypes/` is frozen.

## Native development

Use C++/GDExtension by default for simulation, per-tick and other hot paths. Use Godot's built-in features where they already do the job. GDScript fits UI, settings, orchestration and the reference physics model. You do not need to exceed a performance budget first to justify native code.

- Keep the GDScript physics reference selectable. It specifies behavior, supports unsupported configurations and replays older recordings. A native change must match it under the [backend policy](docs/STACK.md#native-backend-policy).
- For performance or flight-feel work, confirm which backend actually ran. A fallback to the reference is not native evidence.
- Share one implementation across Linux, Windows and macOS where practical, and isolate platform-specific optimizations. The [native kernel guide](research/native-kernel/README.md#normal-flight-backend-selection) lists current coverage.

## Display resolution priorities

- Design and measure for **1920×1080 first**, then higher resolutions. 1280×720 comes last.
- On Apple Silicon Retina displays, target the display's native pixels. The [Apple plan](docs/plans/apple-silicon-performance.md) covers MetalFX and what to record.
- Make costly visual features optional and scalable. A disabled feature should cost nothing. Graphics settings must never change physics.
- Support performance claims with measurements on real hardware, and state the actual resolution, renderer and device.

## Lead agent and subagents

The lead agent owns the design, integration and final verification. Delegate independent work when it saves time or improves a decision; working alone is fine. For a consequential change, consider an independent review of the actual diff. The [subagent guide](docs/SUBAGENTS.md) covers profiles and briefs.

## Record what matters

- Give each topic one home and link to it. Update the existing guide before adding a new one.
- Use the owning track's step ID when the work belongs to a planned step. Small fixes do not need one. Mention the verification in the commit message.
- Record significant choices through the [decisions index](docs/DECISIONS.md) and reusable traps under [Learnings](docs/LEARNINGS.md#keeping-this-useful).
- Keep raw logs, temporary outputs and unneeded images out of Git. Keep changing status and dated results out of this file.
