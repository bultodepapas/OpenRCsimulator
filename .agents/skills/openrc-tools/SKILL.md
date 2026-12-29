---
name: openrc-tools
description: Select OpenRC checks for GDScript, physics, graphics, generators or CI. Run traces, flight cards, captures and compiler diagnostics.
---

# Which OpenRC tool?

Find the owning check in the [tool index](../../../docs/tools/README.md). Use [openrc-godtest](../openrc-godtest/SKILL.md) for scripted scenarios and saved reports. Use [openrc-debug](../openrc-debug/SKILL.md) to inspect the running app or [fly with stick inputs](../openrc-debug/SKILL.md#fly-a-fixed-wing-aircraft).

## Run it

- **One script:** use the [checked runner](../../../docs/tools/shared.md#one-godot-script). It handles admission on shared hosts.
- **Several independent scripts, or another OS:** use the test pool, as described below.
- **Suites, builds and benchmarks:** [choose a host](../../../docs/tools/test-hosts.md) first and use the dedicated tool.

With the test pool:

1. Check `sim_fleet` for free hosts. Send independent scripts in one `jobs` array. Set `platform` and `host` when automatic placement could pick Megatrón or Ángel. Use `any` only for checks known to be portable.
2. Call `sim_test_run`, which waits up to 300 seconds. To keep waiting, repeat it with the same inputs and `request_id`. For detached work use `sim_test_launch` and `sim_test_status`. Leave the source unchanged until `source_frozen: true`.
3. Read the final outcome. If a supervisor stopped, call `sim_test_recover` with the same ID. Without MCP, use a [CLI manifest](../../../tools/testqueue/README.md#cli-checked-batches); plain `pool run` cannot choose a host.

## Common checks from the repository root

| Task | Command |
| --- | --- |
| Linux check rendered on a real GPU (Intel UHD 630, 1080p, Wayland) | `sim_test_run` job with `"platform":"linux","host":"primis","rendering_driver":"vulkan"` (or `opengl3`); runs on host `primis`, [guide](../../../docs/tools/primis-testlab.md) |
| Full local app verification for broad changes or release preparation; CI runs it as a required gate | `app/test.sh` on a stable snapshot |
| Headless flight trace | `"$(app/get-godot.sh)" --headless --path app -- --trace=tmp/t.csv --t=3 --aircraft=<id>` |
| RC boat physics, replay, water effects or paint | [Sprint and Manta checks](../../../docs/tools/physics.md#sprint-460). Verify the installed hull on both lake conditions. Use [God Test boat paints](../../../tools/godtest/README.md#boat-paints) to check the selected finish through launch and return. |
| Fixed-wing handling | [Compare matched flight cards](../../../docs/tools/physics.md#flight-test-battery). For roll, use `--only trim_sweep,stall_power_off,vmax,roll_rate,roll_feel,point_roll` to measure both directions, response after release and accuracy at each stop. |
| GDScript compiler warnings | `python3 tools/debug/gdscript_warnings.py --files 'area/*.gd'` |
| Toy fireworks | Run the [focused test](../../../app/tests/test_toy_fireworks.gd) for airplane, helicopter and blimp controls, terrain, water, thin obstacles, quality changes and crash cleanup. Check [mount fit](../../../tools/toy_fireworks/README.md#mount-fit) across the fleet after geometry or seat changes. Add `--all-paints` for the Corsair paint meshes. Use [God Test](../openrc-godtest/SKILL.md#check-corsair-toy-fireworks) for repeatable launches and impact captures. |
| Visual change during development | the affected [area checker or capture](../../../docs/tools/graphics.md#area-capture-checkers); CI runs `app/capture.sh` |

## Verification

- Before fixed-wing tuning, [record a baseline and verify exact replay](../../../docs/tools/physics.md#flight-log-and-replay). Flight cards and candidate replay use commands after input shaping. Test rates and expo with fresh stick inputs in each affected profile.
- `research/flight-test/run.py` defaults to reference. For native comparisons, pass `--physics-backend native` on both runs and verify `native_ticks == accepted_ticks` in each `profile.json`. A valid measurement can still describe a failed manoeuvre.
- If an aircraft update changes [Mac stock fingerprints](../../../app/sim/native_macos_domain.gd), check the [companion solver pin](../../../tools/companions/README.md#when-a-physics-edit-lands) even when the Stik data is unchanged.
- Follow the [verification scope](../../../docs/tools/shared.md#verification-scope): start small and widen when the impact is broad or unclear.
- Import once in a fresh checkout or copy: `"$(app/get-godot.sh)" --headless --path <app> --audio-driver Dummy --import`.
- Write to a fresh directory on the [scratch drive](../../../docs/TOOLS.md#scratch-and-caches). Check the log as well as the exit code.
- On shared hosts, record the scratch path, borrowed assets or import caches and the evidence to retain. If a GPU guest runs out of space or Godot disappears, [distinguish disk pressure from a RAM limit](../openrc-cleanup/references/hosts.md#uranio). Check the affected run before retrying.
- Run one interactive app per desktop. Do not stash a shared working tree.
- Check the [known tool problems](../../../docs/tools/shared.md#known-broken-or-stale-tools) when a result looks odd. Software-rendered (llvmpipe) timings say nothing about real GPU speed.
