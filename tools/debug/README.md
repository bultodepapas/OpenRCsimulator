# Agent debug bridge

Drive a **running** OpenRC app from the shell or from an MCP client, without a mouse or the editor. You can read
state and the live log, use every menu, setting, shortcut and controller action, fly with stick values, drive the RC
truck, step exact physics ticks, sample telemetry, take screenshots, measure frame pacing and render cost, rewind a
flight and file reproducible bug reports.

- [`debugctl.py`](debugctl.py) is the client and launcher. It needs only the Python standard library.
- [`mcp_server.py`](mcp_server.py) exposes the same bridge as typed tools.
- [`gdscript_warnings.py`](gdscript_warnings.py) collects GDScript compiler warnings.

For independent headless checks use [MCP checked batches](../testqueue/README.md#mcp-checked-batches) or the
[checked runner](../godot/README.md). The [tool index](../../docs/tools/README.md) routes every other task.

Contents: [quick start](#quick-start) · [I want to…](#i-want-to) · [sessions](#sessions-and-launch-options) ·
[agents and MCP](#agents-and-mcp-pt1h-r11) · [commands](#commands) ·
[stutter, leaks and bugs](#hunting-stutter-leaks-and-bugs-pt1h-r8) ·
[frame pacing](#frame-pacing-and-stutter-captures-pt1h-r15) · [render cost and rewind](#gpu-cost-and-rewind-pt1h-r9) ·
[gizmos and BugIt](#flight-gizmos-and-bugit-pt1h-r10) · [recipes](#recipes) ·
[how it works and limits](#how-it-works-and-limits) · [verification](#verification)

## Quick start

From the repository root, in Bash:

```sh
D="python3 tools/debug/debugctl.py"
$D launch --mute                # Home at 1920x1080; prints the run folder, the port and a ready-made "use" prefix
$D look                         # every visible control: ref, role, name, value, options; then next steps
$D fly aircraft=p51d-mustang-120 start=airborne
$D state                        # route, screens, pose, pause, holds, crash, commands, physics_backend, log counts
$D sticks pitch=0.3 throttle=0.8 for_s=2
$D screenshot max_width=960     # prints the image path
$D logs --follow                # errors, warnings, prints and state-change events as they happen
$D home
$D stop                         # a clean exit prints "crash": null, "leaked_objects": 0
```

`launch --headless` is much lighter and supports everything except screenshots and render measurements.

**When other agents share the machine**, put `OPENRC_DEBUG_BRIDGE=<your port>` on every command, or `export` it in the
same shell command. If several sessions are live and the variable is not set, every command refuses with exit 2.

**On an enrolled shared host**, [test-queue admission](../testqueue/README.md) owns launch and teardown; see
[managed sessions](#managed-sessions). Check [host limits and turns](../../docs/tools/test-hosts.md#parallel-work-and-turns)
before launching anywhere.

## I want to…

| Task | Commands |
| --- | --- |
| **See what is on screen and act (agents: start here)** | `$D look`, then `$D press ref=e7`, `$D choose ref=e9 value="1920 × 1080"` or `$D choose field="Text size" value=125%` |
| Pick aircraft, start, landscape, time of day | `$D catalog` (valid ids), `$D setup aircraft=<id> start=airborne time_of_day=sunset`, then `$D fly` |
| Start or stop the app | `$D launch [--headless]`; add `--import` after pulling new assets; `$D status`; `$D stop` |
| Open a menu or setting directly | `$D open screen=settings` (without `screen=` it lists them), `$D close` |
| Fly, restart, go back | `$D fly aircraft=<id> start=airborne`, `$D restart`, `$D home` |
| Press keys and controller buttons | `$D shortcuts`, `$D key name=Shift+C`, `$D control name=gear_toggle` |
| Fly with stick values or drive the truck | `$D sticks pitch=0.3 throttle=0.8 for_s=2`, `$D drive throttle=0.6 for_s=1` |
| Read the state or the live log | `$D state`, `$D logs --follow`, `$D logs --summary` |
| Take a picture | `$D screenshot max_width=960 format=jpg` (not headless) |
| Pause, step, stop at a condition | `$D pause`, `$D step ticks=240`, `$D break expr="-s[2] < 1" wait=true` |
| Record values per tick | `$D watch --every 24 --csv tmp/w.csv h=-s[2]`, `$D record action=start` (flight log) |
| Catch an intermittent drop, stutter or freeze | `$D frames watch --out tmp/watch-01` |
| Examine recent frame pacing | `$D frames`; `$D frames --out tmp/stutter-01` saves HTML, CSV and Perfetto files |
| Find a slow load or a hot script | `launch --verbose` + `$D timeline --stutter`; `launch --script-profile` + `$D profile seconds=20` |
| Check input-to-tick timing | `$D input_timing action=start`, fly, `$D input_timing action=read` |
| Inspect render cost | `$D render`, `$D layers`, `$D ablate`, `$D viewmode name=overdraw`, `$D graphics_auto` |
| Go back before a crash and try again | `$D rewind arm=true` before flying, then `$D rewind seconds=2` |
| See forces, velocities and wind on the aircraft | `$D gizmos show=all`, then `$D screenshot` |
| File or reopen a reproducible bug | `$D bugit --note "…"`; `$D bugitgo <folder>` |
| Find a leak | `$D soak scenario.txt --cycles 5`; `$D objects baseline=true`, later `$D objects diff=true` |
| Find UI bugs | `$D crawl`, `$D monkey --steps 300 --seed 1 --keys` |
| Turn a bug into a script | write `tmp/repro.txt` (one command per line), `$D run tmp/repro.txt --fail-on-error` |
| Run the regression pass | `$D smoke` (its own headless session, several minutes) |
| Reach any property or method | `$D methods node=AppRoot`, `$D get node=… prop=…`, `$D call …`, `$D eval expr="…"` |
| List GDScript compiler warnings | `python3 tools/debug/gdscript_warnings.py --files 'area/*.gd'` |

## Sessions and launch options

| `launch` option | Effect |
| --- | --- |
| `--headless` | No renderer. Always uses the Dummy audio driver. |
| `--resolution WxH` | Default 1920x1080, the [primary target](../../AGENTS.md#display-resolution-priorities). `1280x720` is faster on llvmpipe. |
| `--fullscreen`, `--mute`, `--verbose` | Fullscreen; Dummy audio; engine verbose log (resource loads, names of leaked objects). |
| `--rendering-method`, `--rendering-driver`, `--render-thread` | `gl_compatibility\|mobile\|forward_plus`; `metal\|vulkan\|d3d12\|opengl3\|opengl3_es\|opengl3_angle`; `safe\|separate`. |
| `--script-profile` | Adds `-d --profiling --ignore-error-breaks`, so `profile` can rank GDScript functions. |
| `--import` | Imports the project first (limit 1,800 s). |
| `--app DIR` | Runs a candidate copy, with its import cache and sibling folders beside it. |
| `--exported` | Runs the packaged executable named by `OPENRC_GODOT`. It refuses `--app` and `--import` and needs a Godot **debug** template; a release executable is stopped when the bridge does not answer. |
| `--profile DIR`, `--real-profile` | Reuse a user profile, or use the player's real one. |
| `--port N`, `--out DIR`, `--timeout S` | Bridge port; new run folder; wait for the bridge (default 180 s). |
| `-- <args>` | Passed to the app. `launch -- --quick-flight` skips Home. |

- **Display.** Linux without `DISPLAY` uses Wayland when `WAYLAND_DISPLAY` is set, else `xvfb-run` with Dummy audio.
  Run one rendered app at a time on a shared VM (about 2–3 GB of RAM).
- **Port.** An explicit port, or one from `OPENRC_DEBUG_BRIDGE`, must be free. Otherwise the client tries 47870, then a
  random free port. `OPENRC_DEBUG_BRIDGE=1`, `on` or `true` enables the bridge but names no port.
- **Engine.** `OPENRC_GODOT` overrides the pinned engine.
- **Run folder.** `tmp/debug-bridge/<time>-<port>/` holds `engine.log`, `log.jsonl` (one flushed record per line),
  `shots/`, `launch.json` and `profile/`. `clean [--keep N]` (default 3) deletes old run folders and never a live one.
- **Profile.** On Linux and Windows `profile/` holds `user://`, so a session does not touch the player's settings. On
  macOS, Godot's `~/Library` user folder is **not** redirected by these variables. Use an isolated project copy there,
  with fresh English preferences for `smoke`, and never reset the player's profile.
- **Session files.** `tmp/debug-bridge/sessions/<port>.json` (mode 0600) holds the token of each claimed port. Do not
  delete `.claims.lock` while clients run.
- **`status`** tells whether the app is alive, and how it ended if it is not (exit 1 without a bridge).
  **`ready [--timeout S]`** waits for the bridge (default 60 s).
- **`stop`** waits up to 60 s and reports `leaked_objects`, `leaked_instances` and any `crash` with its GDScript
  backtrace. It exits 1 after a crash, a nonzero owned launcher exit or a process that is still running, and 2 when the
  target is missing or ambiguous. `--force` kills the process group it launched. `launcher_exit_code` is numeric only
  when the same client owns the launcher; a clean crash report alone does not prove a zero exit status.
- **`launch`** exits 0 when ready, 2 on failure (it stops what it started and prints the log tail) and 130 when
  interrupted.

### Managed sessions

On an enrolled host, `launch` goes through the queue. Keep the returned `OPENRC_TESTQUEUE_HANDLE` on every CLI command;
a port or last-launch pointer alone does not authorize control. Debug sessions are exclusive, even headless ones.

- A managed `launch` accepts only `--headless`, `--mute`, `--verbose`, `--script-profile`, `--import`, `--resolution`,
  `--render-thread` and `-- <args>`. The queue chooses the port, folder, engine and profile. The lease is 1,800 s by
  default.
- A managed `smoke` accepts only `--seed`, `--steps` and `--cycles`.
- For independent aircraft stills use the queue's `aircraft-screenshot` preset instead.

<a id="agents-and-mcp-pt1h-r11"></a>
## Agents and MCP

**The loop is `look`, then act.** The design follows [Playwright MCP](https://playwright.dev/mcp/introduction).

```text
$ debugctl.py look
# route home · screens ['home', 'settings'] · scope AppRoot/Settings · focus e2
e1            button   "Close"
e2            toggle   "Display" = true  focused
e9            option   "Window resolution" = "Automatic"  [Automatic | 1280 × 720 | … | 1920 × 1080 | …]
> press ref=<ref> | choose ref=<ref> value=<v> (or field=/text= instead of ref=)
$ debugctl.py choose ref=e9 value="1920 × 1080"      # or: choose field="Window resolution" value=…
$ debugctl.py press text="Keep changes"
```

- **`look`** lists the visible controls of the top screen or dialog: ref, role, name, value, options, disabled and
  focused. The name is the accessible name, the Label linked by
  [`accessible_labels.gd`](../../app/ui/accessible_labels.gd), or the label just before the control. It also gives the
  route, a flight summary and next steps. `all=true` lists every layer.
- **Refs** last as long as their control. A freed ref is refused with "run look again". `ref=` and `field=` work in
  `press`, `select`, `choose`, `type`, `focus`, `set_value` and `mouse`.
- **`choose`** handles every widget: an item label (option, tabs, list), on/off (toggle), a number (slider, spin box) or
  text (submitted unless `submit=false`). It uses the widget's own signals. A button is refused; use `press`.
- **`setup aircraft=|vehicle= start= landscape= time_of_day= language=`** changes Home choices. All values are checked
  first, and an invalid one changes nothing. `vehicle=` selects an RC car, FPV quad or blimp and cannot be combined with
  `aircraft=`. `differs` names every choice the app adjusted, such as a start the aircraft does not support.
- **`fly`** starts from Home and waits for loading. Without `aircraft=` it flies Home's selection. If Home has another
  kind of vehicle selected it refuses; use `press text=FLY` or `press text=DRIVE`.

### MCP server

```sh
claude mcp add openrc-sim -- python3 tools/debug/mcp_server.py   # Claude Code; .mcp.json already declares it
# Codex (~/.codex/config.toml):  [mcp_servers.openrc-sim]  command = "python3"  args = ["tools/debug/mcp_server.py"]
```

| Tools | Use |
| --- | --- |
| `sim_launch`, `sim_session_status`, `sim_stop` | Own one session. Sound is off unless `sound=true`. |
| `sim_look`, `sim_press`, `sim_choose`, `sim_close`, `sim_open`, `sim_key` | Menus and settings. |
| `sim_catalog`, `sim_setup`, `sim_fly`, `sim_home`, `sim_state`, `sim_sticks` | Selection and flight. For `setup vehicle=` use `sim_command`. |
| `sim_frames`, `sim_screenshot` (inline JPEG), `sim_bugit` | Observation. |
| `sim_command` | Any other bridge command. |
| `sim_test_run`, `sim_test_launch`, `sim_test_status`, `sim_test_recover`, `sim_test_list`, `sim_fleet` | [Checked test batches](../testqueue/README.md#mcp-checked-batches). They use a durable request ID and need no `sim_launch`; `sim_stop` does not affect them. |

- **Launch.** On a managed host `sim_launch` returns when the queue accepts the request. If `ready` is false, follow it
  with `sim_session_status` or cancel it with `sim_stop`. If the reply is lost, repeat the **same** launch to recover it;
  different inputs are refused while a launch is unresolved.
- **Partial results.** An action returns its acknowledgement and a fresh snapshot. If only the snapshot fails, the tool
  still succeeds and returns `acknowledged_result`, `failed_stage: "look"`, `detail` and `next_action`. Do not repeat the
  action; call `sim_look`.
- **`sim_fly`** with `ready=true` (default) confirms that the flight is unpaused. If the flight was created but could not
  be resumed, it returns `isError` with the acknowledgement and the failing stage; inspect it with `sim_state`.
  `ready=false` leaves the launch menu and pause alone.
- **Ordering.** Simulator tools run in order, so `sim_stop` waits behind an earlier call. A busy error means the request
  was not accepted. Cancellation notifications are ignored. Send `params._meta.progressToken` for best-effort queued and
  executing notifications ([format](https://modelcontextprotocol.io/specification/2025-11-25/basic/utilities/progress)).
  Overload and lost replies at end of input are described in the
  [queue contract](../testqueue/README.md#mcp-checked-batches).

## Commands

`$D help` prints the bridge's live list and `$D --help` the client's. Arguments are `key=value`. Values are JSON when they
parse (`true`, `0.4`, `[1,2]`), otherwise strings. `--pretty` indents, `--json` forces JSON and `--paths` prints full node
paths. Exit status: 0 ok, 1 refused or check failed (reason on stderr), 2 usage or connection error.

| Area | Commands |
| --- | --- |
| Session | `launch`, `status`, `ready`, `stop [--force]`, `ping`, `quit [code=]`, `clean [--keep N]` |
| Routes | `fly [aircraft=] [start=runway\|airborne\|hand_launch]`, `home`, `restart` |
| Menus and settings | `look [all=true]`, `choose ref=\|field=\|text= value=`, `catalog`, `setup …`, `open [screen=]`, `close` (Esc/Back; never Home itself), `ui [all=true] [labels=true] [text=]`, `press ref=\|field=\|text=\|path= [mode=accept\|signal]`, `select text= item=\|index=` (option, tabs, list; `popup=true` for an open menu), `set_value value=`, `type text= [into=] [submit=true]`, `focus`, `prefs` |
| Keys and controller | `shortcuts`; `key name=<C\|Shift+C\|F10\|Escape…> [action=tap\|press\|release] [hold_s=]`; `control [name=<action>] [hold=]` (no name lists them); `action name=<input action>`; `mouse action=click\|double\|right\|move\|down\|up\|drag\|wheel x= y=` or `text=`, with `to_x= to_y= amount= button=` |
| Pilot input | `sticks roll= pitch= yaw= throttle= [for_s=]` or `release=true`; `drive throttle= steering= brake= reverse= [for_s=]` or `release=true` |
| Time | `pause`, `resume`, `step ticks=<1–144000>`, `time_scale value=<0.05–16>`, `wait frames=\|seconds=\|until=<expr> [timeout_s=10]`, `break …`, `rewind …` |
| Flight debugging | `gizmos …`, `checkpoint action=save\|load path=`; client `bugit [--note] [--out]`, `bugitgo DIR [--resume]` |
| Render cost | `render [frames=] [measure=]`, `layers [depth=] [root=]`, `ablate …`, `viewmode [name=]`, `graphics_auto` (the automatic-graphics decision) |
| Observe | `state [fresh=true]`, `perf`, `frames …`, `input_timing …`, `logs [--since N] [--level a,b] [--follow] [--summary]`, `objects [baseline=] [diff=] [top=]`, `profile [seconds=\|since=] [top=20] [sort=self\|total]`, `screenshot [path=] [format=png\|jpg] [max_width=]`, `view [name=]`, `window [size=WxH] [mode=windowed\|fullscreen\|exclusive\|maximized]`, `record action=start\|stop\|mark\|status [path=] [label=]` |
| Telemetry | `sample exprs={"h":"-s[2]"} every_ticks=24 count=10`; client `watch [--every 24] [--count N] [--csv FILE] h=-s[2] …` (count 0 runs until Ctrl+C) |
| Introspection | `methods node= [private=]`, `find [name=<glob>] [type=] [under=] [limit=]`, `get node= [prop=]`, `set node= prop= value=`, `call node= method= args=[…]`, `eval expr= [node=]`, `assert expr= [message=]`, `nodes [path=] [depth=]` |
| Scripts | `run FILE\|- [--keep-going] [--fail-on-error]`, `repl`, `smoke [--seed] [--steps] [--cycles] [--app]`, `crawl [--shots]`, `soak FILE [--cycles 5] [--warmup 1] [--tolerance 0]`, `monkey [--steps 200] [--seed S] [--keys] [--out FILE]`, `timeline [--hitch\|--stutter] [--since N] [--until N] [--top 12]` |

- **Labels** match case-insensitively, in this order: exact label, label without its key hint (`DRIVE · Enter`), field
  name, node name, prefix, substring. A tie is refused and the candidates are listed. Generated paths
  (`@VBoxContainer@95`) change between runs, so use labels in scripts.
- **UI scope** is the top dialog or popup, else the top menu, else the layer with keyboard focus, else everything.
- **Screens** for `open`: pause, settings, controls, help, weather, time_of_day, overlays, failures, companions,
  natural_random, workshop. In a flight it opens the pause menu first (`via: pause`).
- **Expressions** are Godot
  [Expression](https://docs.godotengine.org/en/stable/classes/class_expression.html)s on AppRoot, with `app`, `tree`,
  `bridge` and every engine singleton by name, for example `flight.session.sim.tick` or `flight._rig.set_view("chase")`.
  `sample`, `watch` and `break` add `session`, `sim` and `s` (`sim.state`: NED position 0–2, body velocity 3–5, quaternion
  6–9, body rates 10–12).
- **Sticks.** Roll, pitch and yaw take −1…1, and positive pitch is stick back (nose up). Throttle is a 0…1 target reached
  at the keyboard rate. `for_s` counts simulation time. Sticks stay until released, `for_s` or the end of the flight,
  including across a crash restart. A connected radio or gamepad flies instead. On the FPV quad throttle is the virtual
  controller share, and the arm and mode keys still apply.
- **Truck.** `call node=AppRoot method=start_ground_vehicle args=["mt8-bisonte"]`, then `press text=drive`. Leave through
  the garage and "Return to Home".
- **`step`** needs a paused flight and succeeds only at its exact target. An early pause, fault, reset or replaced
  simulation fails with `progress`. An existing `stop_at_tick` is refused. A timeout or disconnect cancels the step.
- **`break expr=`** checks before every flight tick, pauses at the exact tick, logs an event and returns the state.
  `wait=true` blocks until then (default 600 s), `once=true` removes it after one hit and `pause=false` only logs. It
  fires on each false → true change. An expression that fails is removed with an event. Use `list=true` and
  `clear=<name|all>`.
- **`input_timing action=start|read|stop [window=120]`** relates controller polls, accepted ticks and renderer
  notifications during a flight or drive (`openrc-input-timing v1`). It does not measure hardware input or the time a pixel
  appears.
- **Events** in the log mark changes of route, screens, pause, crash, fault and pause reason, with their tick.
- **Scripts** are UTF-8, one command per line, with `#` comments, `sleep S` and `echo …`. `scenario.cleanup` beside
  `scenario.txt` runs after success or failure, and a cleanup failure fails the run. `soak` does **not** run the cleanup
  file, so use it only with scripts that restore their own state.

<a id="hunting-stutter-leaks-and-bugs-pt1h-r8"></a>
## Hunting stutter, leaks and bugs

- **Errors.** `logs --summary` groups records that differ only in numbers. `run --fail-on-error` stops at the first line
  after which the engine logged an error.
- **Leaks.** `objects` counts nodes by class and script, orphans, resources and static memory; `baseline=true` then
  `diff=true` lists changes. `soak` compares each cycle with the first one after warm-up and reports counters that grow
  in every cycle, plus new errors. It needs at least two compared cycles. Static memory and RSS are printed as trends and
  are not leak verdicts.
- **Script CPU.** Launch with `--script-profile`, act, then `profile seconds=20`, or `since=<log_seq>` with the sequence
  that `ping` reported before the action. Use windows of 20 s or more. Profiling adds overhead and covers GDScript, not
  rendering.
- **Load phases.** Launch with `--verbose`, act, then `timeline --hitch` (longest retained hitch) or `--stutter` (also
  relative stutters and stalls). It lists the largest gaps between log lines. A gap names what finished before the time
  went, not the work inside it.
- **`crawl`** opens every reachable screen, lists its controls and closes it; from a flight it covers the pause menu.
- **`monkey`** runs a seeded walk and stops at the first engine error (exit 1) or lost connection (exit 2). It avoids labels
  that quit, delete or open a browser. The trail is a replayable `run` script, `tmp/debug-bridge/monkey-<seed>.txt`; refused
  actions are commented out, and hitches are attributed to the action before them.
- **`smoke`** runs its own headless session: `crawl` from Home, every `tools/debug/scenarios/*.txt`, a flight with its
  pause menu, `monkey`, a fly/Home `soak` and the exit report. It prints one JSON verdict and exits 1 on any failure. A
  failed return to Home skips the dependent scenario and stays a failure. Add a scenario for every UI or flow bug you fix;
  it must start and end at Home.

### Compiler warnings

```sh
python3 tools/debug/gdscript_warnings.py --files 'debug/*.gd'          # one area
python3 tools/debug/gdscript_warnings.py --baseline tools/debug/gdscript_warnings_baseline.json
```

It opens every selected script in the pinned editor's language server, on a snapshot of `app/`, with the project's warning
settings. A full pass takes several minutes.

- Exit 0 passed, 1 errors or warnings missing from the `--baseline`, 2 tool failure or incomplete scan. Without a baseline,
  warnings do not fail.
- `--write-baseline` refreshes the baseline after a reviewed change; with `--files` it keeps the keys of unselected files.
  Keys use file, code and message, not line numbers. An incomplete scan preserves the baseline.
- Other options: `--out`, `--in-place`, `--keep-snapshot`, `--port N` and `--timeout S` (default 300).
- Output goes to `tmp/gdscript-warnings/<time>/`: `report.json`, `editor.log` and `lsp-identity.json`. The tool confirms
  that the port belongs to its own editor (`netstat.exe`, `/proc` or `/usr/sbin/lsof`) and refuses to continue otherwise.
  See the [native follow-up](../../docs/research/release-readiness/PT1h-R14/README.md#native-windows-integration-and-d14-follow-up-2026-11-08).

<a id="frame-pacing-and-stutter-captures-pt1h-r15"></a>
## Frame pacing and stutter captures

Use a rendered 1920×1080 session on the target machine; a headless run checks software behavior only. The recorder keeps
the last 7,200 callback intervals: about two minutes at 60 FPS. These commands never change the FPS cap or physics.

```sh
$D frames target_fps=60 reset=true          # configure or reset first, as a separate command
# Fly normally for several seconds and reproduce the problem.
$D frames --out tmp/stutter-60fps-01        # one snapshot, in a new folder
```

`frames --out` writes `report.html`, `frames.csv`, `frames.json`, `analysis.json` and `frames.perfetto.json` (open it in
[Perfetto](https://ui.perfetto.dev/)). Capture soon after the problem. Without `--out`, `frames` prints a summary;
`window=600` selects the newest rows, and `samples=true events=200 --json` returns the raw `openrc-debug-frames v1`
snapshot. Do not poll large raw snapshots every frame.

### Three independent signals

| Signal | Default rule | What it shows |
| --- | --- | --- |
| Relative stutter | More than 1.5× the preceding median **and** more than 4 ms above it | A brief interruption at any frame rate |
| Absolute stall | More than 50 ms | A long frame, even when everything is slow |
| Budget overrun | More than `1000 / target_fps + 0.5` ms | Sustained low FPS, which a relative detector adapts to |

The relative rule needs eight earlier samples and uses the upper median of up to 60. Set `stutter_factor`,
`stutter_min_extra_ms`, `stall_ms`, `target_fps` (1–1000) and `budget_tolerance_ms` to change them. The older `hitch`
signal (`ms > max(hitch_ms=50, factor=3 × median)`) is still logged and reported. No detector proves a GPU bottleneck or
counts dropped display frames.

### Statistics and scope

- FPS is frames divided by elapsed time. Percentiles are nearest-rank.
- `fps_1pct_low` and `fps_01pct_low` are 1000 divided by the mean of the slowest 1% and 0.1% of frame times. Windows
  shorter than 100 and 1,000 samples are marked short.
- Slow-time share counts all the time in slow frames; excess counts only the time above the ideal budget.
- Event records carry `phases`, the [main-loop split](../../app/render/frame_phases.gd) of the interval, and
  `phase_largest`. With `phase_valid` 1 the eight parts sum to the interval. The render part includes waits.
- GPU values are last readings with **unverified freshness**. Zero or headless readings are unavailable.
- A source-tree run reports `runtime_revision: not_observed`. The client's checkout does not identify the running app.
- `since=<cursor>`, `epoch=<n>` (needs `since`), `lean=true` and `passive=true` return only new rows cheaply. They exist
  for the [session watch](#automatic-session-watch-pt1h-r15-s2).

<a id="offline-slowdown-analysis-pt1h-r15-s3a"></a>
### Offline slowdown analysis

`analysis.json` (`openrc-debug-frame-analysis v1`) groups consecutive over-budget frames into episodes, with time range,
callback FPS, peak interval, routes and query counts. A run of at least `sustained_frames=30` (1–7,200) is marked
`observed_sustained`. `full_episode_sustained` is null when the window cuts a shorter run, whose length is then a lower
bound. Read this screen together with slow-time share: 29 slow frames, one fast and 29 more do not reach 30.

Rebuild a report without a running app:

```sh
$D frames --input tmp/stutter-60fps-01/frames.json --out tmp/stutter-review-02 sustained_frames=30
```

The input is limited to 16 MiB of UTF-8 JSON and stays unchanged. Only `sustained_frames` is accepted with `--input`.

[GOD TEST](../godtest/README.md#measurements-and-reports) and native
[frame diagnosis](../../docs/tools/graphics.md#frame-diagnosis) use other formats, thresholds and completion rules. Read the
[integration map](../../docs/plans/stutter-diagnostics.md#existing-tool-integration) before combining artifacts.

<a id="automatic-session-watch-pt1h-r15-s2"></a>
### Automatic session watch

Use the watch when you do not know when the problem will happen. Run it from a second shell while you fly. Ctrl+C or
`duration_s` ends it and keeps the results.

```sh
$D frames watch --out tmp/watch-01                  # 10 minutes, all triggers
$D frames watch --out tmp/watch-02 duration_s=1800 target_fps=144 max_incidents=20
$D frames watch --out tmp/watch-03 triggers=stall,drop,hang lead_frames=1200
```

It reads new rows every `poll_s=0.5` s and never resets the recorder.

| Trigger | Rule (defaults) | Catches |
| --- | --- | --- |
| `stall` | The absolute-stall flag | Long single frames, loading hitches |
| `stutter` | The relative-stutter flag on an interval that also breaks the target budget; `stutter_min_ms=0` captures every flagged spike | Short visible hitches |
| `sustained` | `sustained_frames=30` consecutive over-budget intervals; re-arms after `rearm_frames=30` good ones | Running below the target |
| `drop` | Over `drop_window_s=1` s the median callback rate falls by at least `drop_fraction=0.25` from the preceding `drop_baseline_s=10` s on the same route, and the interval grows by at least `drop_min_ms=1` ms | Drops that stay above the target |
| `hang` | A poll times out after `hang_s=2` s and two pings show the same engine frame | Main-thread freezes |

- `target_fps` here is only the watcher's budget; it defaults to the bridge's current target.
- An **incident** keeps `lead_frames=600` rows before the trigger and ends after `recovery_frames=300` calm rows, or at
  `max_incident_frames=3600`. After `max_incidents=10`, triggers are only counted (`triggers_not_captured`).
- Other limits: `snapshot_rows=1200` (0 disables the snapshot), `duration_s=600` (up to 86,400),
  `request_timeout_s=2`, `lost_s=10` (no answer ends the watch), `max_output_bytes` 256 MiB. `--json` prints one line.
- The drop detector ignores `drop_settle_s=2` s after a start, route change or gap, and is blind for about 6 s
  (`drop_blind_s`). It never sees a slow gradual decline.

| Output | Content |
| --- | --- |
| `report.html`, `watch.json`, `seconds.csv` | FPS per second, statistics per segment and route, incidents, gaps, freezes and the `outcome` |
| `incident-NNN/incident.json` | Triggers, coverage and every row of the incident |
| `incident-NNN/capture/` | One bounded snapshot with the five usual exports |

- A reset or policy change by another client starts a new segment. Rows overwritten before a poll are counted in `gaps`,
  and that segment's counts become lower bounds.
- Lows and percentiles of very long segments are histogram estimates, labelled `histogram_approximation`.
- A `hang` duration is a lower bound. A permanent hang may leave only the last received capture.
- If a snapshot is shorter than its incident it holds the newest part (`capture_covers_first_trigger: false`); the rows
  file is still complete.

### Retention, reset and observer effects

- Totals count since the last reset or policy change. Changing any detector setting starts a new `epoch`, so one report
  never mixes thresholds. With several clients, check the epoch and do not reset another client's measurement.
- Event details are rate-limited and capped (200 per buffer, `events=20` returned by default). Per-frame flags and counts
  are kept regardless, and omitted details are counted.
- A large snapshot costs game-thread time. The next interval carries flag 16 (`diagnostic_query`), which shows
  coincidence, not cause. `observer_mean_usec` and `observer_max_usec` cover the recorder only.

<a id="choose-the-next-investigation"></a>
### Choose the next investigation

Keep the five exported files, and record the scenario, build, renderer, cap, VSync, refresh rate, resolution and whether the
run was cold or warm. Do heavy profiling in a separate run.

| Observation | Next check | Limit |
| --- | --- | --- |
| Isolated spike or sustained slow frames | Raw intervals, event context, `timeline --stutter`; repeat the same action | A relative detector adapts to sustained slowdown |
| Suspected script or physics work | Relaunch with `--script-profile`, then `profile` | Parent and child costs cannot be added |
| Slow first use, selection or Fly | Compare the same route cold and warm | A counter change is not a duration |
| Suspected render cost | `render`, `ablate`, an engine or GPU profiler | GPU readings have unverified freshness |
| Physics catch-up reported | Time scale, pause state, physics and render evidence | A render stall also forces catch-up |
| Jerky motion with steady callbacks | Camera switches, resets and interpolation in a rendered recording | The detector cannot certify smoothness or latency |
| Callbacks and screen disagree | PresentMon, MangoHud or Instruments | No automatic import or clock alignment exists |

In the pinned Godot 4.8 beta2 the process and physics time monitors are periodic maxima, not fresh per-frame costs, and
viewport GPU times carry no source frame. The sources are in the
[engine follow-up](../../docs/research/release-readiness/PT1h-R15/research-2026-11-19.md), and the verification in the
[PT1h-R15 evidence](../../docs/research/release-readiness/PT1h-R15/README.md). Launcher-asserted revisions, MCP access to the
watch, loading and camera markers and paired-run comparison are proposed in the
[stutter plan](../../docs/plans/stutter-diagnostics.md), not implemented.

<a id="gpu-cost-and-rewind-pt1h-r9"></a>
## GPU cost and rewind

<a id="render-cost-pt1h-r9"></a>
### Render cost

These commands need a renderer, and results describe that machine and view only. Background and first Windows
measurements: [debug tooling 2026-11-06](../../docs/research/debug-tooling-render-rewind-2026-11-06.md).

- **`render [frames=30]`** (1–3,600) reports root CPU render time, draw calls, objects, primitives, wall frame time and
  configuration. GPU values are raw last readings; `bound` is always unknown, so it gives no GPU/CPU verdict. `gpu_ms` is
  the root viewport only. `sub_gpu_ms` is separate, is not included in it and is not a per-frame cost.
- **`render measure=false`** stops the bridge's timestamps. Measurement is shared through
  [`render_timing_lease.gd`](../../app/render/render_timing_lease.gd), so another observer keeps its own.
- **`layers [depth=2] [root=]`** counts visible geometry, MultiMeshes, shadow casters and lights per node.
- **`ablate`** switches one target off at a time, measures and restores it, with a baseline before and after each target.
  - Targets: scene-root-relative node paths, or `@shadows`, `@fog`, `@glow`, `@msaa`, `@half_res`, `@subviewports` and
    `@canvas`. Without `targets=` it measures every flag, the top layers and the children of large layers, up to 48 targets.
    Check `truncated` and `skipped`. `@half_res` needs bilinear 3D scaling.
  - Options: `depth=2`, `frames=60`, `warmup=10`, `freeze=true`, `root=`. The freeze is refused with a connected radio or
    gamepad, or during a helicopter mode change; `freeze=false` measures without it.
  - `saved_gpu_ms` is `null` when a reading is unavailable or mixed. Real rows always report `significant: false` and are
    not ranked. `overridden` means the app switched the target back on, so ignore that row.
  - It is refused headless, during another ablation and in render-thread comparison runs.
  - Hiding a node can also remove indirect work, such as its shadow pass. Use a GPU profiler to establish cause.
- **`viewmode [name=]`** sets or lists debug draw modes. In Compatibility, `overdraw` and `unshaded` work, and `wireframe`
  covers only meshes created after it was set. Return with `name=normal`.

<a id="rewind-pt1h-r9"></a>
### Rewind

- **`rewind arm=true [every_s=0.25] [keep_s=60]`** stores an exact checkpoint at tick boundaries while the flight runs.
  Arm it before the event. Each one costs roughly 0.5 ms of main-thread time. `arm=false` frees the ring.
- **`rewind seconds=2`** or **`tick=<t>`** restores the newest checkpoint at or before that moment. Physics, inputs, weather,
  failures and contacts return exactly. Camera history and particles reset, and a running flight log stops.
- The flight stays paused unless `pause=false`. `inputs=pilot` (default) returns control with the recorded throttle and
  centred sticks; `inputs=recorded` holds the recorded inputs and ignores the pilot.
- A reset or external restore starts a new **attempt**. After an automatic restart use
  `rewind seconds=2 attempt=previous`. `list=true` shows the attempts.
- Restoring deletes later checkpoints. Paused flights and an active `step` are not recorded, so a long step leaves a gap.
  The ring holds at most 100,000 checkpoints.
- Rewind is not evidence: pilot input afterwards enters at frame boundaries. It covers the player's aircraft only. Use
  [flight logs](../../docs/FLIGHT-LOGGING.md) for exact, shareable replays.

<a id="flight-gizmos-and-bugit-pt1h-r10"></a>
## Flight gizmos and BugIt

<a id="flight-gizmos-pt1h-r10"></a>
### Flight gizmos

`gizmos show=all` (or `show=forces,trail`) draws flight-model lines on the aircraft. It only reads committed state.
`gizmos off=true` removes them; until then the settings stay across flights.

| Layer | Colour | Meaning |
| --- | --- | --- |
| `axes` | red, green, blue | Body x forward, y right, z down |
| `velocity` | white | Inertial velocity (0.1 m per m/s) |
| `air` | cyan | Velocity through the air; the difference from `velocity` is the wind |
| `wind` | blue | Wind at the aircraft |
| `forces` | yellow; orange; green; magenta | Aerodynamic plus propulsive force (1 m = the aircraft's weight); its part along the path; its part across the path; gravity |
| `moments` | purple | Body moment as a lever arm, 10 × \|M\| / (m·g) |
| `trail` | white, fading | CG path over the last `trail_s=10` s |
| `label` | — | V, α, β, load factor, height and tick |

- The reply's `values` give the numbers of this frame. Missing wind or air data is `null` and draws no arrow.
- Loads come from the start of the last physics step, while air data uses the accepted state. They are diagnostics, not
  simultaneous measurements. Forces per surface are not available
  ([open item](../../docs/research/debug-tooling-render-rewind-2026-11-06.md#next-steps-not-built)).
- `auto_scale=true` enlarges distant arrows by `arrow_scale`. `force_m_per_g=`, `velocity_m_per_mps=`, `moment_gain=`,
  `axis_m=` and `thickness_m=` tune the drawing. The overlay costs about 0.3–0.4 ms per frame.

<a id="bugit-and-bugitgo-pt1h-r10"></a>
### BugIt and BugItGo

```sh
$D bugit --note "left wing drops at touchdown"   # prints the folder and the bugitgo line
$D bugitgo tmp/debug-bridge/bugit/<time> --resume
```

- **`bugit [--note] [--out DIR]`** writes `REPORT.md` (summary, revision, changed files, GPU, grouped errors),
  `report.json` (all readings and the last 200 log records), `screenshot.jpg` when rendered and `checkpoint.json` when
  flying, by default in `tmp/debug-bridge/bugit/<time>/`. Attach the folder to the bug.
- **`bugitgo DIR [--resume]`** flies the same aircraft if needed, restores the checkpoint paused and sets the camera view.
  A flight with different aircraft data, field or weather is refused, naming what must match.
- **`checkpoint action=save|load path=<absolute .json>`** is the command underneath. Relative paths are refused; `save`
  without a path uses the run folder. A failed save keeps the previous file; on Windows, look for a reported recovery copy.
  An active step refuses both. Windows rollback after a failed rename has not been qualified on a real machine.

## Recipes

```sh
# Reproduce a bug as a script; it stops at the first failed command or assertion.
cat > tmp/repro.txt <<'EOS'
fly aircraft=gp-extra-300s-60 start=airborne
control name=camera_chase
sticks roll=1 for_s=0.5
wait until="flight.session.sim.tick > 480" timeout_s=300
assert expr="not flight.session.crash" message="still flying after the roll"
screenshot max_width=960
EOS
$D run tmp/repro.txt

# Telemetry to CSV: height, speed, roll rate in deg/s.
$D watch --every 24 --count 50 --csv tmp/climb.csv h=-s[2] v="sqrt(s[3]*s[3]+s[4]*s[4]+s[5]*s[5])" p="rad_to_deg(s[10])"

# Fly again from 2 s before a crash.
$D rewind arm=true; $D fly start=runway      # ... fly until the crash ...
$D rewind seconds=2; $D resume; $D sticks pitch=0.4 throttle=1 for_s=1.5

# What costs script time?
$D launch --headless --script-profile        # then export OPENRC_DEBUG_BRIDGE=<port>
$D fly start=airborne; $D wait seconds=25 timeout_s=60; $D profile seconds=20 top=15

# Stop at the tick something goes wrong.
$D break name=ground expr="-s[2] < 0.5" wait=true timeout_s=600; $D state

# Leak check of any scenario.
printf 'fly start=airborne\nwait frames=30\nhome\n' > tmp/cycle.txt; $D soak tmp/cycle.txt --cycles 5

# Change a landscape through AppRoot.
$D call node=AppRoot method=set_landscape 'args=["green_paradise"]'
```

## How it works and limits

- **Activation.** `OPENRC_DEBUG_BRIDGE` makes AppRoot add `app/debug/debug_bridge.gd`, which listens only on `127.0.0.1`.
  Release templates never open the socket.
- **Protocol.** One JSON object per line, one reply line (`{"id","ok","result"|"error"}`), at most 8 clients and 1 MiB per
  request. An invalid line or wrong token gets one error and the connection closes, which also stops browser POSTs.
- **Threads.** A network thread answers `help`, `ping`, `logs` and `state` at once, even during a slow frame. Every other
  command runs on the main thread at the start of the next frame: about 7 ms headless, one frame or more when rendered.
  `state` is a snapshot refreshed at most every 50 ms (`snapshot_age_ms`) and always shows the effect of the previous
  command; `fresh=true` reads it on the main thread.
- **Variables.** `OPENRC_DEBUG_TOKEN` (required token; `launch` creates one per session), `OPENRC_DEBUG_LOG` (JSONL log),
  `OPENRC_DEBUG_OUT` (screenshot folder), `OPENRC_GODOT` (engine).

Limits and traps:

- **It is not evidence of flight behavior.** Sticks, keys and controller actions enter at frame boundaries. `step` is exact
  in ticks but bypasses the session's resume checks.
- **Software rendering is slow.** On llvmpipe at 1080p, simulation runs at a fraction of real time
  (`state` → `realtime_factor`). Wait on simulation state (`until=…tick > 2400`), not on seconds.
- **Paths.** A relative `path=` in `screenshot` or `record` resolves inside `app/`, which Git does not ignore. Omit it or
  pass an absolute path under `tmp/`.
- **Xvfb.** `window size=` does not change the viewport without a window manager. Use `launch --resolution`.
- **Mouse** coordinates are window pixels, as in screenshots.
- **Radio and gamepad axes** are not emulated. `sticks` replaces the keyboard sample, and `control` runs the bound button's
  handler. `pause`, `step` and `sticks` apply to flights; the truck has `drive` and its own garage pause.
- **`eval`, `call` and `set` can do anything.** They are developer tools for your own machine.
- After a connection failure the command may still have reached the app. Check the state before repeating it.

## Choice of design

No free tool fitted a standalone Godot game without the editor, so the bridge follows the pattern of
[godot-mcp-runtime](https://github.com/Erodenn/godot-mcp-runtime): a token-protected loopback socket that reads existing app
interfaces instead of adding hooks. See [DECISIONS](../../docs/DECISIONS.md) and the
[tooling review](../../docs/research/debug-tooling-gaps-2026-10-24.md).

## Verification

```sh
python3 tools/godot/run_checked.py --timeout 90 --require-text 'all debug bridge checks passed' -- \
  "$(app/get-godot.sh)" --headless --path app --audio-driver Dummy --script res://tests/test_debug_bridge.gd
python3 -m unittest discover -s tools/debug -p 'test_*.py'
```

- Run `test_debug_bridge_contracts.gd` (framing, numbers, checkpoints), `test_debug_step.gd` (step ownership) and
  `test_debug_observers.gd` (resets, missing data, geometry) the same way for changes in those areas. `app/test.sh` finds
  them automatically. They use stand-in sessions and do not qualify flight, rendering or physics; the
  [internal-debug review](../../docs/research/release-readiness/PT1h-R14/README.md) records their boundaries.
- For MCP reply changes, keep the
  [23 November incident regressions](../../docs/research/testqueue/2026-11-23-mcp-reliability.md#interactive-failures-reproduced-on-the-audited-revision):
  an acknowledged action survives a failed `look`, and `sim_fly(ready=true)` reports an unconfirmed or refused resume. Also
  keep `ready=false`, ordered mutations and visible queued-stop progress. Then test paused and resumed cases in a real
  session on the affected platform.
