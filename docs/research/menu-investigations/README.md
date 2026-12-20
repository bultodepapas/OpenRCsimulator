# Investigaciones para la entrada y los menús de OpenRC

[Uranio at 1080p](2026-12-20-home-uranio/README.md) measures aircraft, paint and shape selection, rapid input and cache capacity on an RTX 3060 Ti.

## UI-05 / UI-39 · Vehicle switching on Home, 2026-12-13

[Selection path, stock asset counts and cache replay](2026-12-13-vehicle-switching.md) covers first visits, eviction and waits behind unrelated work. [56 follow-up investigations and replay cases](2026-12-13-vehicle-switch-studies.md) · [Implementation plan](../../plans/instant-home-vehicle-switching.md) · [Staged startup, resource predictions and package checks on M1](2026-12-13-home-stream-m1/README.md) · [Reusing parked models and native textures on M1](2026-12-13-home-parked-m1/README.md) · [Sharing parked shadow geometry on M1](2026-12-13-home-flow-m1/README.md)

[Idle preloading on Apple M1](2026-12-13-home-idle-m1/README.md) measures residency, first draws and idle frame gaps for sequential browsing and the stock paint gallery. [Continuous menu loading](2026-12-13-home-wide-m1/README.md) compares waiting on the first or second vehicle, opening settings and browsing paints. [Switch loading on the RTX 3090](2026-12-16-switch-loading-rtx3090/README.md) gives the first desktop stage costs, per-asset load and build times, the memory cost of keeping every model, and a proposed optimization order.

## UI-34c / VQ-07h · Home, Workshop and paused flight, 2026-12-12

The menu investigation covers interrupted resolution trials, hidden UI updates, activity handoffs, and the cost of drawing a settled world. [Implementation and target-host evidence](2026-12-12-menu-performance/README.md)

## UI-40 — auditoría de flujos del jugador y plan de mejora, 2026-11-26

[Auditoría con capturas nativas a 1080p (EN/ES)](UI-40/README.md): mapa y orden de todas las pantallas, pasos por tarea (pausa, salvar el vuelo, cambiar avión o skin), hallazgos por pantalla, comparación con otros simuladores RC, reglas del sistema de cristal verde y los pasos propuestos UI-40a…r. [Especificación del rediseño](UI-40/redesign.md): menú principal de destinos, Hangar para catálogos grandes, Radio y mandos en primer nivel, Campo y clima, Pausa, Gráficos, tipos de botón y textos de ayuda en EN/ES. Sin radio ni mando físicos; no evalúa rendimiento.

## UI-15-JETI-05 — scroll and focus audit, 2026-10-26

[Cross-menu findings and regression evidence](scroll-focus-2026-10-26.md): rejected Workshop lighting edits,
controller-layout reflow and Statistics history refresh could lose the active control. The repair preserves
focus and reading position, with explicit limits and separately reproduced existing layout failures.

## UI-34c-R1 — Home/Fly loading audit, 2026-10-24

[Native 1080p audit and measurements](UI-34c-R1/README.md): first Stik Fly blocks one frame for 4.67 s; five warm repeats have a 1.73 s median maximum frame. The existing loading probe separately records 4.64 s to the first draw (paused), then 2.04/2.33 s on active warm draws. Audited button feedback, cache boundaries, rejected preloading and source-tree limits are explicit. This audit contains no runtime changes or screenshots.

## UI-34c-R2/R3/R4/R5 — Home/Fly implementation, 2026-10-24

[Implementation and verification](UI-34c-R2/README.md): owned EN/ES loading surface, rendered acknowledgement, cancellation/rollback, shared World/Field stages, selected-resource handoff and bounded exact trim reuse. Native 1080p samples, 20-cycle lifecycle results, software parity and focused checks are retained with explicit limits. The [execution plan](../../plans/menu-redesign.md#12-home-to-flight-loading-ui-34c-and-dt-11a) keeps unresolved cold-loading and package qualification gates open.

[R5 research and implementation](UI-34c-R5/README.md) adds dedicated scene loading and exact fused electric evaluation. Five completed native 1080p pairs have cold readiness medians of 14.666 and 12.971 s and median maximum loading frames of 3414 and 583 ms. The report retains the host-condition change across the interrupted collection, an unexplained refused attempt, engine-loader experiments and cancellation/quit checks; no two-second or full-platform qualification is claimed.

[Menu preparation research, 2026-10-25](UI-34c-R5/menu-prefetch-2026-10-25.md) compares background loading, pending-job adoption, exact numeric preparation, bounded retention and renderer-specific warmup. Source inspection identifies duplicate work on a busy trim reservation, missing battery/fuel change notifications and a possible default-to-selected-setup refit. This is research and a planned experiment; idle preparation is not yet enabled.

## UI-22-R11 — bounded work and equivalent shader output, 2026-10-24

The owner requested efficiency, simpler ownership and clearer interaction logic. This pass preserves the existing material and nominal animation timings while removing redundant work. Baseline source was captured from `b8d251803db93a69484743ed6562bc4cdbdc1156` before editing.

- Pointer events update one pending destination; a deferred flush creates one replacement tween for the burst. It reads the latest position, skips a no-op destination and cannot restart cancelled work after suspension or a material-role change.
- The controller caches its Button/primary role, connects pointer input only where consumed, omits unused panel-energy and secondary-press channels, and centralizes valid-tween replacement. Settlement is idempotent; no new frame-processing loop was introduced.
- Shader contour/lighting calculations are scoped to panels and enabled primary glass. Inactive/disabled secondary actions use the neutral path; unused sweeps and pointer lighting are skipped. The pointer Gaussian uses squared distance directly.
- Review also found two focus edge cases: pointer exit now centers the light when keyboard/gamepad focus remains, and switching material kind re-engages a still-focused/hovered action. Native geometry, input and focus ownership are unchanged.

Measured results on Windows / NVIDIA RTX 3090 / OpenGL Compatibility:

| Check | Before | After |
| --- | ---: | ---: |
| Distinct pointer Tween instances for 200 synchronous target changes | 200 | 1 |
| Final pointer target in that burst | (0.697, 0.25) | (0.697, 0.25) |
| Shader comparison: 108 paired cases, 3,640,320 RGB pixels | Baseline | 0 differing pixels; maximum channel error 0 |

The shader comparison uses equal SubViewports and uniforms for three material kinds, six interaction states, black/white backdrops and three surface sizes. Both versions render in the same process. It establishes equality for those sampled states, not every possible input. The allocation result is a burst test, not a frame-rate or whole-application memory benchmark; no FPS gain or performance qualification is claimed.

Checked-runner verification: `test_ui_crystal.gd` passed 43 native and 36 headless assertions; `test_ui_home.gd` and `test_ui_settings_integration.gd` passed. Regression coverage now bounds pointer allocation, checks pending-work cancellation after a frame, validates focus recentering and live role changes, and retains rendered contrast, reduced motion, native activation and teardown gates. A read-only review checked pending-pointer and settlement invariants. Local source snapshots, benchmark scripts, parity probe and checked logs live under ignored `tmp/ui-r11-efficiency/`; no images or new dependencies were added to the repository.

## UI-22-R10 — hover, focus and activation feedback, 2026-10-24

The owner requested better pointer, controller-navigation and selection feedback while retaining R9's thin glass. Supported standard Button subclasses now use interruptible state-color transitions, with a separate neutral shader branch for secondary actions. Native focus/selection markers, glyphs, activation, layout and hit areas retain ownership. Primary glass adds pointer-local edge light; hover and focus acquisition share one sweep. Native activation has a bounded rim pulse, separate from press/release shading so a cancelled click never confirms. [Current timings and behavior](../../plans/menu-redesign.md#color-and-surfaces).

Implementation uses the existing [Button styles](https://docs.godotengine.org/en/4.7/classes/class_button.html), [BaseButton signals](https://docs.godotengine.org/en/4.7/classes/class_basebutton.html) and [node-bound Tween cancellation](https://docs.godotengine.org/en/4.7/classes/class_tween.html). One tween owns each animated parameter; interruption starts at its current value. No new assets, dependencies, automatic shader clock or per-frame effect processing were added. Destructive actions keep a red response. A read-only review identified invisible-surface animation, which was fixed by settling unsupported/flat styles and gating animation on visibility; the follow-up found no remaining concrete defect.

Checked-runner passes in `tmp/ui-r10-checks/`:

- `test_ui_crystal.gd`: 38 native assertions and 31 headless assertions. New coverage sends native mouse/key/selected-gamepad events for pointer tracking, duplicate hover/focus suppression, click cancellation, one activation, D-pad navigation and toggle selection. It also covers interrupted color fades, all-channel reduced motion, suspension, custom/flat styles and teardown. Existing rendered text/focus contrast over white still passes.
- `test_ui_home.gd` and `test_ui_settings_integration.gd`: routing, language/text-scale behavior, live preferences, nested menus and focus restoration passed.
- `test_controller_sections.gd`: 105/105 checks, including selected-device navigation and rejection of another controller. These are injected native input events, not a physical-controller hardware qualification.

Native Windows / NVIDIA RTX 3090 / OpenGL Compatibility captures were inspected at 1920×1080: focused primary action, pointer at both sides, held/cancelled press, secondary navigation, Settings toggles, reduced motion, opaque glass and the native option popup. Successful session `tmp/debug-bridge/20261024-171812-47870/` had no engine/script/shader errors and stopped with no crash or leaked objects. An initial launch encountered newly added parallel audio assets without an import cache; the existing import command completed and the next launch succeeded. Settings previews were discarded; the isolated profile's Spanish language was restored. Full-suite and performance qualification remain outside this check.

Screenshots and reproducible bridge scripts are ignored under `tmp/ui-r10-interaction-captures/`; none are committed or shipped.

## UI-22-R9 — ten thinner glass variants, 2026-10-24

The owner requested ten combinations with thinner edges, more transparency and fewer effects. All ten were applied to the real Home Fly button through the debug bridge and captured at 1920×1080 in rest and settled hover states. A local HTML comparison shows the original screenshot regions at 1:1 scale and links to the complete captures. Background materials were unchanged. The experiment used the same dark body color/opacity across interaction states to isolate the optical controls; production retains its separate hover/pressed colors and slightly higher opacities.

Width, light, reflection and glint values below are multipliers relative to R8. Halo is native shadow radius/alpha. The native border remains one pixel, with alpha reduced from 0.28 to 0.12.

| Variant | Width | Light | Reflection | Glint | Body alpha | Halo px/alpha | Visual assessment |
| --- | ---: | ---: | ---: | ---: | ---: | --- | --- |
| 01 Polished | .55 | .85 | .55 | .65 | .80 | 3/.06 | Retains more exterior glow |
| 02 Filament | .32 | .90 | .28 | .45 | .76 | 0/0 | Crisp, but less glass volume |
| 03 Clear | .48 | .72 | .40 | .55 | .70 | 2/.04 | More transparent alternative |
| 04 Quiet | .38 | .60 | .18 | .35 | .76 | 0/0 | Understated, relatively flat |
| 05 Optical | .58 | .80 | .72 | .60 | .78 | 2/.05 | Interior reflection more prominent |
| 06 Sharp | .42 | 1.00 | .32 | .55 | .78 | 1/.04 | Harder fluorescent contour |
| 07 Diffuse | .68 | .64 | .32 | .50 | .78 | 0/0 | Wider, softer wall |
| 08 Smoked | .48 | .80 | .25 | .50 | .84 | 2/.04 | Restrained but less transparent |
| **09 Thin liquid** | **.52** | **.82** | **.48** | **.65** | **.76** | **2/.04** | **Selected: visible glass volume with a quieter rim** |
| 10 Light glass | .40 | .68 | .22 | .45 | .73 | 1/.03 | Lighter, flatter material |

Variant 09 is the visual choice, not a measured match to the photographs. Production normal/hover/pressed alpha is .76/.80/.84; shadow radius is 2/3/1 with alpha .04/.06/.04. Scaling contour depth and its antialias threshold together preserves screen-space smoothing. Opaque mode, native focus, neutral panels, disabled states and event-driven motion keep their existing contracts. No new assets or dependencies were added.

Checked-runner passes: `test_ui_scale.gd`, `test_ui_home.gd` and `test_ui_crystal.gd` (22 native assertions). The existing crystal checks passed unchanged, including actual rendered text-area/focus contrast over white, brighter green lip, disabled fill, live reduced motion, opaque surfaces and teardown. Native Windows / NVIDIA RTX 3090 / OpenGL Compatibility Home and Settings captures were inspected at 1920×1080, including opaque/reduced-motion previews. Settings previews were discarded. Three debug sessions stopped with no crash or leaked objects; the final capture sessions logged no engine/script/shader errors. No full-suite run or performance qualification is claimed.

Ignored local evidence: `tmp/glass-r9-variants/` contains `variants.csv`, the reproducible bridge command files, twenty candidate captures, the comparison `index.html` and final Home/Settings captures. Checked logs are in `tmp/glass-r9-checks/`; bridge sessions are `tmp/debug-bridge/20261024-163706-47870/`, `20261024-164017-47870/` and `20261024-164133-47870/`. Candidate hover captures were repeated with the tooltip hidden only in the isolated debug session so it would not cover the material. No screenshots are committed or shipped.

## UI-22-R8 — rounded glass wall and offset reflections, 2026-10-24

The owner requested further experimentation against the same fluorescent-glass photographs. Starting from `c62e7348`, two native material candidates were inspected: a broad rounded wall (its soft edge remained too uniform), then an offset rear contour and curved face reflections. The selected refinement strengthens the green body slightly, reduces the exterior halo and uses a sharper grazing catch over the broad wall. The displaced contour follows the overlapping rims in the supplied bowls. These are art-direction judgments, not measured similarity or physical refraction. [Current material specification](../../plans/menu-redesign.md#color-and-surfaces).

Primary actions have a 12-pixel radius, separate purer green emission, 86/88/92% normal/hover/pressed interior alpha and a constrained text-well brightness. Native three-pixel side brackets sit nine pixels inside the button, beyond the luminous wall; this replaces the complete pale frame that visually obscured the material. Black panels remain neutral and skip the additional wall/reflection calculations. Disabled actions, opaque mode, finite motion and live reduced-motion cancellation retain their contracts. No new asset, runtime dependency or continuous animation was introduced.

Checked-runner passes: `test_ui_scale.gd`, `test_ui_home.gd` and all 22 native assertions in `test_ui_crystal.gd`. The rendered check now samples a grid across the text area over white and checks the actual glass under both focus brackets, in addition to rim brightness, contrast bounds, lifecycle and preference checks. Native Spanish Home and Settings at 1920×1080 were inspected for rest, focus, hover, opaque panels and reduced motion. All three debug sessions stopped without crashes or leaked objects; their logs had no engine/script/shader errors. A read-only regression review found no concrete issue. No full-suite run, target-hardware performance qualification or human visual acceptance is claimed.

Ignored evidence: candidate A `tmp/debug-bridge/20261024-162338-47870/`, candidate B `tmp/debug-bridge/20261024-162550-47870/`, selected material `tmp/debug-bridge/20261024-162829-47870/`, material snapshots `tmp/glass-r8-experiments/` and checked logs `tmp/glass-r8-checks/`. No screenshots are committed or shipped.

## UI-22-R7 — fluorescent glass from owner references, 2026-10-24

The owner supplied three photographs of intensely green fluorescent glass: dark transparent interiors, saturated luminous rims, layered edges and narrow reflections. The implementation transfers these material cues to primary actions while retaining neutral black menu backgrounds. This is a visual interpretation, not a physical glass/fluorescence simulation. The photos were inspected in the conversation and are not copied into the repository. [Current palette and behavior](../../plans/menu-redesign.md#color-and-surfaces).

The shared accent is now `#66FF16`. Primary actions use dark translucent green, pale text/icons, a rounded double contour with directional light falloff, a faint folded reflection and edge-weighted finite sheen. The outer edge becomes more opaque; opaque mode also makes the interior opaque. Focus remains a separate pale native inset outline. `ACCENT_INK` separates the dark toggle/check marks from light primary text; disabled labels/icons remain muted. Layout, input, panel neutrality and motion cancellation retain their existing contracts. No downloaded assets, new dependencies or continuous animation were added.

Checked-runner passes: `test_ui_scale.gd`, `test_ui_home.gd` and `test_ui_crystal.gd` with 20 native rendered assertions. Scale checks now use state-specific normal/hover/pressed/disabled text colors; the crystal test bounds the brightest alpha-composited interior and samples actual shader output over a white backdrop for text contrast and a brighter green rim. Opaque-theme replacement checks both panel and button. Home's EN/ES, text growth and navigation checks passed.

Native Windows / NVIDIA RTX 3090 / OpenGL Compatibility captures were inspected at a confirmed 1920×1080 viewport for Spanish Home, Settings and Pause, including primary hover, focus, disabled controls, opaque panels and reduced motion. Settings previews were discarded on close. No engine/script/shader errors, crash or leaked objects occurred. Flight construction logged its aircraft-data notice and a 3.24-second load hitch; this UI work does not establish performance qualification. Final local captures/logs: ignored `tmp/debug-bridge/20261024-155016-47870/`; initial material comparison: `tmp/debug-bridge/20261024-154807-47870/`; tests: `tmp/fluorescent-r7-checks/`. No screenshots are shipped or committed. This is scoped software and 1080p visual evidence, not full-suite or human visual acceptance.

## UI-22-R6 — twenty investigations and crystalline edges, 2026-10-24

[Research, selected changes and evidence](UI-22-R6/README.md): twenty inspected sources covering game UI, free rendering tools, glass, motion and accessibility. The implemented refinement adds continuous convex lighting, a directional bevel, a lower inset light return and a shorter contour-weighted glint. Backgrounds remain neutral black; native text, focus and accessibility preferences retain ownership.

## UI-22-R5 — neutral black glass, lime actions, 2026-10-24

Owner refinement: keep radioactive green on buttons and selection accents, with neutral black translucent backgrounds. Panel/card/secondary-control fills, borders, shadows and text are now neutral grays. Crystal panel reflections use `SURFACE_LIGHT`; primary buttons retain `CRYSTAL` and the existing motion. Opacity preferences and transparency amounts are unchanged. The [current palette](../../plans/menu-redesign.md#color-and-surfaces) owns the tokens.

Checked-runner passes: `test_ui_scale.gd` and `test_ui_crystal.gd` (15 assertions). Native Windows / RTX 3090 / Compatibility Home and Settings captures were inspected at 1920×1080 through the debug bridge, with no engine/script/shader errors and no crash or leaked objects at exit. Local evidence: ignored `tmp/neutral-glass-checks/` and `tmp/debug-bridge/20261024-152943-47870/`. No image assets or animation behavior changed.

## UI-22-R4 — crystal lighting and finite motion, 2026-10-24

The follow-up owner request adds glass, shadow and motion to the lime theme. The [current guide](../../plans/menu-redesign.md#color-and-surfaces) owns behavior. The implementation reuses free shader techniques rather than introducing a UI library or texture pack.

| Primary source, checked 2026-10-24 | Use and scope |
| --- | --- |
| [sentinelcmd: Liquid Glass UI v2](https://godotshaders.com/shader/liquid-glass-ui-customizable/) — CC0, updated 2026-01-17 | Adapted rounded-box mask and edge-lighting approach. Omitted screen refraction, blur and chromatic aberration. Retained native focus instead of following the example's instruction to hide it. |
| [DimensionAlmios: Shine Sweep](https://godotshaders.com/shader/shine-sweep-for-items-and-ui/) — MIT, 2026-09-29 | Adapted the projected soft/hard light band; replaced automatic clock playback with finite event-driven progress. |
| [Jettelly: UI Animation and Specular v0.1](https://jettelly.com/game-assets/ui-animation-and-specular) — CC0 | Reviewed as an alternative; not downloaded or installed. |
| [Godot 4.7 screen-reading shaders](https://docs.godotengine.org/en/4.7/tutorials/shaders/screen-reading_shaders.html), [Tween](https://docs.godotengine.org/en/4.7/classes/class_tween.html) | Screen sampling requires back-buffer copies and needs care with overlap. This slice uses analytic surface lighting and node-bound finite tweens; it makes no measured GPU-speedup claim. |

The [runtime notice](../../../app/ui/shaders/LICENSE.txt) records source revisions, fetched shader-block hashes and the MIT grant. Only adapted code is shipped; no upstream imagery is included. All three desktop export presets explicitly include that notice.

Verification: native Godot 4.7.2 checked-runner passes for `test_ui_crystal.gd` (15 headless assertions, 18 rendered assertions), `test_ui_scale.gd`, `test_ui_home.gd`, `test_ui_modal_consistency.gd`, `test_ui_screen_stack.gd`, `test_settings_ui.gd` and `test_ui_settings_integration.gd`. New scripts were parsed outside `app/` before integration. The crystal test covers unchanged geometry, noninteractive draw order, full-panel sizing, no process loops, finite focus motion, cancellation on suspension/disable, live reduced motion without theme rebuilding, opaque theme replacement, preservation of external style overrides, darkest-gradient text contrast and tween teardown. Rendered checks also cover the disabled shader fill and live cancellation of the native screen entrance. Repeated navigation retained a stable node count.

The production app compiled and rendered the shader through the debug bridge on Windows / NVIDIA RTX 3090 / Compatibility at a confirmed 1920×1080 viewport. EN/ES Home, Settings and Spanish Pause captures were inspected for glossy actions, hovered reflections, dark panels/sidebars, text/focus visibility and opaque/reduced-motion previews. Both sessions logged no engine/script/shader errors and exited without a crash or leaked objects. Raw captures/logs stay in ignored `tmp/debug-bridge/20261024-152052-62050/` and `tmp/debug-bridge/20261024-152717-47870/`; checked logs stay in `tmp/lime-glass-checks/`. This is focused UI evidence, not a full suite, release-package or performance qualification.

## UI-22-R3 — radioactive lime theme, 2026-10-24

The owner's requested lime/crystal direction replaces the amber accent in the shared theme. Current tokens and effects live in the [redesign guide](../../plans/menu-redesign.md#color-and-surfaces). Changes are presentation-only; no flight law, aircraft data or saved-setting schema changes.

Native Windows Godot 4.7.2 checked-runner verification passed `test_ui_scale.gd`, `test_ui_home.gd`, `test_ui_modal_consistency.gd`, `test_settings_ui.gd` and `test_ui_settings_integration.gd`; the theme also passed `--check-only`. Home initially encountered missing imported population scenes; refreshing the import cache resolved the errors before the successful rerun. Primary-action text contrast measured 14.46:1 normal, 15.28:1 hover and 10.57:1 pressed. Primary focus is checked against its bright fill, and secondary focus against the dark panel. Scale checks cover 1080p, 1440p and 4K plus compact fallback sizes and 200% text.

The [debug bridge](../../../tools/debug/README.md) drove the production app on NVIDIA RTX 3090 / OpenGL Compatibility at a confirmed 1920×1080 viewport. Actual captures were inspected for EN/ES Home, Settings, on/off switches, enabled/disabled actions, primary hover, sliders and Spanish Pause. Opaque-panel and reduced-motion previews were exercised. The session logged no engine/script errors and exited with no crash or leaked objects. Local captures and logs remain under ignored `tmp/debug-bridge/20261024-150836-47870/`; no image assets were added. This is focused UI evidence, not a complete test-suite run, higher-resolution visual qualification or a performance benchmark.

2026-10-20: UI-30 repairs: [UI-31 recovery dead ends](UI-31/README.md), [UI-32 preserved choices](UI-32/README.md), [UI-33 interaction and words](UI-33/README.md), [UI-34a switch from Pause](UI-34a/README.md), [UI-34b–d aircraft flow](UI-34b-d/README.md), [UI-35 shared dialog states](UI-35/README.md), [UI-35c wide canvases and opaque fades](UI-35c/README.md), [UI-36 Settings and content](UI-36/README.md). Each lists its tests, captures and the findings that remain open.

2026-10-20: [UI-30 — menu system audit at 1080p and above](UI-30/README.md). Software-rendered (Xvfb/llvmpipe) captures of the production app from 1920×1080 to 5120×1440 (16:9, 16:10, 21:9, 32:9; EN/ES; 150% text), code review of pause, aircraft switching, theme and chrome, and 62 graded findings. The repair order is UI-31…38 in [the redesign plan](../../plans/menu-redesign.md#11-ui-30-audit-repairs).

2026-10-19: [UI-03-R1 — window-close trace preservation and runtime audit](../visual-quality-implementation/VQ-01c/runtime-audit-2026-10-19/README.md). Actual Windows close reproduction, save-failure/Workshop regressions, scoped verification and explicit remaining golden/performance gates.

## UI-01-R1 — Fly directly into flight, 2026-10-19

Home's airplane Fly action now resumes the accepted session directly when controller readiness is verified. The deferred handoff samples without advancing incremental throttle, preserves the selected launch power, and yields to an explicit pause or a newer flight route. Unverified or unavailable controllers still show recovery; helicopter startup retains its existing flow.

Native Windows Godot 4.7.2 headless checks passed `test_controller_pause_recovery.gd` (59/59, now including direct Fly, runway idle and advancing ticks without Continue), `test_controller_menu.gd` (48/48) and `test_ui_input.gd`. All three changed scripts passed `--check-only`. `test_ui_home.gd` passed its launch assertions but retained 37 layout failures, also reproduced with the pre-change `app_root.gd` (blob `b6f2d8937`) in the isolated imported baseline. No Home layout, physics or aircraft data changed in this follow-up.

## UI-02-R2 — restart directly into flight, 2026-10-19

Airplane restarts from R, the mapped controller, Pause and the accident report now resume as soon as the accepted start and controls are ready. The shell samples controller readiness without advancing simulation or incremental throttle. An already armed radio retains readiness under unchanged device/profile ownership; low-throttle gates still apply to device/profile and focus recovery. Rate throttle uses the selected launch power, including runway idle. Unready, invalid or disconnected controls and rejected starts retain the visible recovery menu. Helicopter restart behavior is unchanged.

Native Windows Godot 4.7.2 headless verification passed:

- `test_controller_pause_recovery.gd`: 59/59, including repeated R restarts, menu Restart, accident restart, armed radio absolute throttle, zero runway rate throttle, frozen unverified input, invalid input, focus loss, rejected runway reset and explicit keyboard recovery.
- `test_controller_menu.gd`: 48/48, including separate flight/menu devices, held restart suppression and helicopter recovery.
- `test_controller_integration.gd`: 27/27; `test_controller_routing_audit.gd`: 21/21; `test_session_guards.gd`: 32/32; `test_accident_integration.gd`: 77/77.
- `test_ui_pause.gd` and `test_ui_screen_stack.gd`: all checks passed. The five changed GDScript files also passed `--check-only`.

`test_golden.gd` fails all four existing recordings. The same numerical errors were reproduced in an isolated imported app using the pre-change `flight_session.gd` from `bceb3bd40` (blob `1760f5b28fa8d038b5521fb21bba31418d892103`); physics and aircraft data match that baseline. No golden recordings were regenerated. These are software checks with synthetic devices, not physical-controller qualification.

## UI-02-R1 — pause and restart recovery, 2026-10-17

Native Windows Godot 4.7.2 probes reproduced four defects against `1ef60b44`: R and the accident report reset the selected controller's session into a pause with no visible Continue action; restarting after controller loss resumed simulation without explicit device recovery; rejected keyboard runway restarts closed Pause; and the runway reset installed idle simulation inputs but left pilot commands at the generic 50% throttle default. The next keyboard sample or staged gamepad resume reapplied that power. The shell now owns these interactive restart routes and holds the menu through reset validation. Failed starts retain their error, successful controller restarts focus Continue, and runway commands match their solved zero-throttle inputs.

The same synthetic-device probe before/after the repair observed:

| Restart source | Before | After |
| --- | --- | --- |
| R | Paused, no menu | Paused, Continue visible |
| Accident report | Paused, no menu | Paused, Continue visible |
| Lost controller | Running, no recovery menu | Paused, recovery menu visible |

[Controller recovery](../../../app/tests/test_controller_pause_recovery.gd) passed 60/60 checks: repeated restart/Continue cycles, actual engine RPM response, zero throttle after Continue, frozen state, rejected runway reset/retry, report restart, focus loss and explicit keyboard recovery. [Keyboard Pause](../../../app/tests/test_ui_pause.gd) also checks rejected-reset state preservation and repeated pause/restart. Native headless runs passed the runway fleet, controller integration/routing, screen stack, session guards, RC input, accident integration, glow session, language and four golden-flight regressions. No force law, aircraft data or golden recording changed. These checks use synthetic device events and do not establish physical controller or pilot acceptance.

The [neutral-input recording script](UI-06b/pause-restart-2026-10-17/record_neutral.gd) ran the same 120 keyboard-input ticks at 240 Hz, with two markers. Before the initializer repair, [baseline.orfl](UI-06b/pause-restart-2026-10-17/baseline.orfl) recorded 50% demand despite zero raw input. Its [exact replay](UI-06b/pause-restart-2026-10-17/baseline-exact.json) completed before the repair with `solver_changed: false`. The single [idle candidate](UI-06b/pause-restart-2026-10-17/idle-candidate.orfl) retains zero demand on the identical raw-input tape; [baseline CSV](UI-06b/pause-restart-2026-10-17/baseline.csv), [candidate CSV](UI-06b/pause-restart-2026-10-17/idle-candidate.csv) and [candidate export/identity report](UI-06b/pause-restart-2026-10-17/idle-candidate-export.json) retain the observations. Their post-conditioning commands intentionally differ, so they are not an exact-equivalence comparison. Replaying the original 50% command tape through the repaired source completed as a [candidate run](UI-06b/pause-restart-2026-10-17/command-tape-candidate.json), `solver_changed: true` because the session source changed, with [zero trajectory differences](UI-06b/pause-restart-2026-10-17/command-tape-comparison.json). This isolates the input initialization correction from the unchanged flight laws; it does not establish physical realism.

## Earlier investigations

2026-10-15 refinement: [UI-28-R3 — compact flows, categorized Settings and menu sounds](UI-28-R3/README.md). Native EN/ES 720p–4K, enlarged-text Settings, route/persistence checks and a native mixer recording.

2026-10-15 implementation: [UI-22–26-R2 — grounded Home, bounded menus and native 720p–4K evidence](UI-25-R2/README.md). Includes the new scene/scale/theme, compact Home/Pause, Settings/Conditions and EN/ES behavior checks.

2026-10-15 direction revision: [UI-20-R2 — cinematic composition, Godot feasibility and free-resource research](UI-20-R2/README.md). Documents the owner's rejection of the oversized composition, current camera/scale causes, inspected commercial references and implementation options. [Redesign plan revision 7](../../plans/menu-redesign.md) tracks the delivered core slice and remaining acceptance gates.

2026-10-15 implementation follow-up: [UI-22–26-R1 — scalable shell, Settings and compact Pause](UI-22-26-R1/README.md). Native EN/ES captures, 200% text, aspect ratios and display recovery checks.

2026-10-15 visual follow-up: [UI-20-R1 — native Windows menu audit, EN/ES, 720p–4K](UI-20-R1/README.md). Includes 78 native captures, measured text/scale findings, sampled navigation evidence and modern game references. The phased response is [redesign plan](../../plans/menu-redesign.md).

2026-10-14 implementation follow-up: [UI-05-R3 — responsive selection and bounded resource loading](UI-05-R3/README.md). Latest-selection ownership, background loading of selected scenes, headless/native lifecycle checks, five-process comparisons and explicit remaining first-visit stalls.

2026-10-14 research follow-up: [26 — faster aircraft selection without hiding stalls](26-menu-responsiveness-loading.md). Godot documentation, pinned engine source, forum and Reddit findings; ordered loading/texture/selection experiments, acceptance gates and rejected shortcuts. Proposals only; no runtime changes in this investigation.

2026-10-14 responsiveness follow-up: [UI-05-R2 — fast return to recent aircraft](UI-05-R2/README.md), with bounded model/shadow reuse, complete-selector timings, native visual comparisons and lifecycle tests.

2026-10-14 layout follow-up: [UI-06d-R2 — launch captions and live language](UI-06d-R2/README.md) closes the reproduced sidebar-width defect and stale helicopter launch translations, with native captures and input regressions.

2026-10-14 implementation follow-up: [UI-05-R1 — unchanged Home legend reuse](UI-05-R1/README.md), with native measurements, keyboard-layout regression coverage and reference/candidate visual comparisons. Remaining baseline layout and field-validation failures are recorded separately from the optimization's passing checks.

**Fecha:** 2026-10-05. Investigación en internet y contraste con el repositorio para mejorar [MENU-PLAN.md](../../MENU-PLAN.md). Los informes separan documentación, código observado, inferencias de diseño y pruebas todavía pendientes.

**Resultado:** ronda 2, diez informes (01–10) incorporados a la revisión 2 del plan; ronda 3, doce informes más (11–22) con sondas ejecutadas en el Godot 4.7.2 fijado, incorporados a la revisión 3. [sources.json](sources.json) indexa las fuentes de los 22 informes por página y por informe (se regenera con `python3 docs/research/menu-investigations/build_sources.py`); los enlaces explicativos permanecen junto a cada afirmación, no solo en el inventario.

## Ronda 2: las diez preguntas

| # | Investigación | Pregunta de decisión |
| --- | --- | --- |
| 01 | [Escenas, ciclo de vida y pausa](01-godot-shell-lifecycle.md) | ¿Cómo añadir Inicio sin arrancar el vuelo ni bloquear la calibración? |
| 02 | [Input, foco y aislamiento de radios](02-input-focus-radio-isolation.md) | ¿Cómo impedir que navegar mueva el avión o que una radio navegue el menú? |
| 03 | [Preferencias, contenido y versiones](03-settings-content-versioning.md) | ¿Qué guardar y cómo recuperar ajustes inválidos sin perder calibraciones? |
| 04 | [Navegación en simuladores RC](04-rc-simulator-navigation.md) | ¿Qué patrones de selección y acceso al vuelo merecen adaptarse? |
| 05 | [Primera conexión de radio](05-radio-onboarding.md) | ¿Cómo explicar detección, canales, calibración y armado sin exigir un tutorial? |
| 06 | [Entrenamiento y modos](06-training-modes-progression.md) | ¿Qué experiencia educativa cabe antes de aterrizajes, viento o puntuaciones? |
| 07 | [Estilo visual y recursos](07-visual-direction-assets.md) | ¿Qué aspecto propio puede tener OpenRC con los recursos que ya existen? |
| 08 | [Accesibilidad y lectura](08-accessibility-legibility.md) | ¿Cómo hacer legibles los estados, textos y controles y comprobarlo? |
| 09 | [Resoluciones e idiomas](09-responsive-localization.md) | ¿Cómo evitar que la UI se rompa al escalar o traducir? |
| 10 | [Pruebas, rendimiento y exportación](10-testing-performance-export.md) | ¿Cómo demostrar que el menú funciona en el binario que recibe el piloto? |

## Ronda 3: doce preguntas más (motor, herramientas, librerías, ejemplos)

| # | Investigación | Pregunta de decisión | Evidencia propia |
| --- | --- | --- | --- |
| 11 | [Novedades GUI de Godot 4.4–4.7](11-godot-ui-novedades-4x.md) | ¿Qué ofrece el 4.7.2 fijado que el plan no aprovecha o que lo contradice? | [sonda](probes/11-godot-ui-probe.gd) |
| 12 | [Identidad de radios y SDL3](12-identidad-joypads-sdl3.md) | ¿Con qué identidad estable recordar y elegir una radio EdgeTX? | [sonda](probes/12_joypad_identity_probe.gd) |
| 13 | [Plantillas y addons de menús](13-plantillas-menus-godot.md) | ¿Adoptar, adaptar o solo aprender de Maaack, GGT o Input Helper? | ejecución headless en scratchpad |
| 14 | [Demos oficiales de Godot](14-demos-oficiales-godot.md) | ¿Qué patrones de ajustes, escala, traducción y joypads dan las demos MIT? | [sonda](probes/14-demo-patterns-probe.gd) |
| 15 | [Herramientas de prueba de UI](15-herramientas-pruebas-ui.md) | ¿Arnés propio, gdUnit4 o GUT para foco, teclas y radio? | [sonda](probes/15-focus-input-probe.gd) |
| 16 | [Tipografía y fuentes](16-tipografia-fuentes.md) | ¿Fuente predeterminada o una OFL empaquetada, y cómo se ve nítida al 200 %? | [sonda](probes/font_probe.gd), [fontTools](probes/check_fonts.py) |
| 17 | [Autoría del Theme](17-theme-autoria.md) | ¿Cómo construir un Theme revisable en git y con contraste comprobable? | [sonda](probes/17-theme-variation-probe.gd) |
| 18 | [Pantalla, ventana y plataformas](18-pantalla-ventana-plataformas.md) | ¿Qué opciones de Pantalla son seguras en Windows, X11, Wayland y macOS? | sonda headless/Xvfb en scratchpad |
| 19 | [Audio en ajustes y pausa](19-audio-ajustes-pausa.md) | ¿Cómo dar volumen/silencio y congelar el motor sintetizado sin clics ni duplicados? | [sonda sobre la app](probes/19-audio-pause-probe.gd) |
| 20 | [Simuladores abiertos](20-simuladores-abiertos-ui.md) | ¿Qué enseñan FlightGear, CRRCsim, PicaSim y EdgeTX Companion en su código? | lectura de código en commits fijos |
| 21 | [Versión de build en el export](21-version-build-export.md) | ¿Cómo mostrar la misma versión que el ZIP sin Git en el ejecutable? | [sonda de export PCK](probes/21-build-info-probe.sh) |
| 22 | [Referencias UX de videojuegos](22-referencias-ux-juegos.md) | ¿Qué guías de la industria refuerzan, matizan o contradicen el plan? | lectura de guías |

Después de la ronda, la [sonda 23](probes/23-po-translation-probe.sh) comprobó el formato de traducción elegido para UI-01d: un `.po` carga sin importar, entra en el PCK sin filtro de inclusión, y el motor arranca en el idioma del sistema operativo. La [investigación 24 · pausa, foco y entrada](24-pausa-foco-entrada.md) precedió a UI-02: orden real de las notificaciones de foco (en X11 la de aplicación llega 250 ms después de la de ventana), liberación de teclas al perder el foco, orden `_input`/GUI/`_unhandled_input` y que un botón enfocado no consume Enter ni Espacio. La [investigación 25 · etiquetas de teclado](25-etiquetas-teclado.md) precedió a UI-04b: qué API da el carácter que imprime la distribución del jugador, qué devuelve cada plataforma y cómo probarlo sin pantalla.

Las sondas viven en [probes/](probes/), **fuera de `app/`**: `app/test.sh` no las parsea y no pueden romper el trabajo paralelo. Cada una indica en su cabecera cómo ejecutarla con `.tools/Godot_v4.7.2-stable_linux.x86_64`. Se ejecutaron sin GPU, sin pantalla real, sin sonido y sin radio conectada: lo que dependa de hardware sigue marcado como **Pendiente** en cada informe.

### Decisiones de la ronda 3

- **Sin plantillas, addons ni framework de pruebas.** Las plantillas revisadas pausan con `SceneTree.paused`, añaden autoloads y botones joypad a `ui_*` y escriben preferencias en ejecuciones headless (13). gdUnit4 entrega las teclas dos veces al nodo raíz y GUT crea teclas sin `physical_keycode` (15). Se extiende el arnés propio y se aprende de las demos oficiales (14).
- **Theme en código, foco de teclado visible, scroll que sigue al foco.** `ui_theme.gd` genera el Theme (un `.tres` guardado cambia 16 líneas sin cambiar valores) y un test mide contraste sobre el Theme real (17). Godot 4.6+ oculta el foco ganado con ratón y `ScrollContainer.follow_focus` es falso por defecto (11).
- **Radio identificada por familia USB, no por GUID.** La GUID de SDL3 incluye la versión de firmware de EdgeTX; todas las radios EdgeTX comparten `1209:4F54` (12).
- **El motor suena durante cualquier pausa hoy.** Medido en la app real; la corrección (`stream_paused` y hélice congelada) entra en UI-02 (19).
- **Pantalla: modo y tamaño de ventana, no resolución.** Godot 4.7.2 no cambia el modo de vídeo del monitor; Compatibility solo ofrece VSync activado o desactivado; nunca menos de 20 fps por la física a 240 Hz (18).
- **Versión de build inyectada al exportar.** Un `EditorExportPlugin` añade `build_info.json`; CI hoy nombra los ZIP con la rama y el `.exe` declara 1.0.0.0 (21).
- **Fuente predeterminada en UI-01; Atkinson Hyperlegible Next en un paso propio** con su OFL empaquetada (16). Remapeo de teclado y pista de primer vuelo suben de prioridad (22); calibración con «Atrás» y Volar protegido frente a doble pulsación (20).

## Cómo leer la evidencia

- **Documentado:** la fuente primaria explica la capacidad o el flujo; las afirmaciones llevan enlaces junto al texto.
- **Observado en código:** se inspeccionó el archivo del repositorio indicado. El trabajo paralelo puede cambiarlo después de esta fecha.
- **Calculado:** existe una operación reproducible, con entradas y límites explícitos.
- **Propuesto:** recomendación para OpenRC; no implica que la app o un producto consultado ya la implemente.
- **Pendiente:** prueba con el Godot fijado, screenshot, experimento o evaluación con piloto que aún no se realizó.

Los manuales comerciales sirven de referencia funcional, no de permiso para redistribuir sus imágenes ni de prueba independiente de calidad. Las guías WCAG/Xbox aportan criterios que podemos adoptar; no convierten este plan en certificación de accesibilidad. Las páginas de Godot `stable` pueden cambiar: verificar APIs y comportamiento en el binario fijado antes de implementar.

## Decisiones de la ronda 2 que cambian la implementación

- UI-01 retira navegación joypad implícita antes de mostrar botones: el tag exacto del motor ya asocia ejes a `ui_*`.
- Inicio adopta **Campo tranquilo**, con captura propia y panel opaco; «Club» y «Banco de trabajo» quedan como direcciones acotadas para paisaje y fichas.
- Se mantienen Volar y la combinación activa visibles. Se posponen filtros, categorías vacías, talleres 3D y lecciones puntuadas sin objetivos detectables.
- UI-09 se divide en **UI-09a** (escala, reflujo y pseudolocalización) y **UI-09b** (pantalla con confirmación/reversión). El temporizador de reversión funciona mientras la simulación está pausada.
- La pantalla de radio comunica conexión, perfil, movimiento observado y armado por separado; Classic/Advanced se comparan con hardware antes de cambiar la recomendación del repo.
- UI-11 comprueba tanto el Inicio exportado como el vuelo técnico; un smoke test de traza no acredita que el menú empaquetado funcione.

## Evidencia propia complementaria

[contrast-check.json](contrast-check.json) contiene la comparación de seis pares de una paleta candidata. Se reproduce con:

```sh
python3 docs/research/menu-investigations/check_contrast.py
```

El script usa solo la biblioteca estándar y guarda el resultado junto a sí mismo. Cinco pares cumplen su objetivo declarado; **rojo sobre panel oscuro da 2,61:1 y no llega al objetivo 3:1**. La recomendación es añadir etiqueta y borde adecuados, no confiar en rojo como único indicador. Es cálculo sobre colores planos, no lectura de una captura ni ensayo con usuarios.

Ninguna de las dos rondas ejecuta `app/test.sh` ni modifica `app/`: hay trabajo paralelo en el paisaje, el viento y el humo. La validación documental comprueba enlaces locales, estructura, los 22 informes y la reproducción del cálculo; la ronda 3 añade sondas ejecutadas con el binario fijado, cuya salida se transcribe en cada informe. Las pruebas de UI descritas en los informes pertenecen a su futura implementación.
