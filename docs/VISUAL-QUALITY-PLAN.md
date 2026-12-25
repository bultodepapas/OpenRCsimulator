# Visual quality and renderer selection

Use this guide to identify the renderer a player actually runs and the evidence needed for a visual change. The [project roadmap](../ROADMAP.md) sets priorities. The [graphics tools](tools/graphics.md) cover capture and frame diagnosis. [How dynamic lighting works](LIGHTING.md) explains light, exposure and lamps, and the [lighting plan](plans/dynamic-lighting.md) orders their improvement.

## Current implementation

Graphics mode selects the renderer at startup. Scene detail and individual effects control what it draws. A player can keep a manual choice or restore the hardware recommendation. Scene detail scales visible meshes, trees and props while preserving collision and the fixed 240 Hz simulation.

| Launch | Effective behavior |
| --- | --- |
| Automatic on Windows or Linux x86_64 | The GPU table estimates cost at the planned output resolution. A recognized dedicated GPU with sufficient table-estimated VRAM and predicted headroom can start High (Forward+). Linux requires a desktop discrete part. Unknown, integrated and software adapters stay on Standard. [Selection policy](../app/render/auto_graphics_policy.gd) |
| Standard on Apple Silicon Macs | The arm64 project override selects Mobile, normally with Metal. The per-build guard can restart an unconfirmed launch into Compatibility. Check actual MetalFX provider execution, internal extent and output separately. [Project settings](../app/project.godot) · [Apple qualification](plans/apple-silicon-performance.md) |
| Other supported desktop Standard paths | Compatibility (OpenGL) remains the weak-GPU and Intel Mac path, recovery renderer and CI reference. New visual development targets Forward+ and Mobile. Correctness, hitches, compile stalls and pacing still matter on Compatibility. [Frozen renderer decision](DECISIONS.md#compatibility-is-a-frozen-legacy-renderer) |
| Saved mode or explicit launch | Export templates read the persisted renderer override before scripts run. Editor-binary runs use the project settings or explicit engine arguments. Record the actual renderer, driver, GPU and active profile after startup or recovery. [Preferences](../app/app_state/renderer_preference.gd) · [High profile](../app/render/high_graphics_profile.gd) |

World animation uses the accepted simulation clock, wrapped on the CPU before publishing the shader uniform `sim_clock`. Aircraft RGB lights take a per-instance phase from the flight clock or the Workshop's isolated preview clock. Keep presentation downstream of committed state. [Rendering rules](../app/render/AGENTS.md) · [Shader clock](../app/render/shader_clock.gd)

Projected aircraft and field silhouettes provide contact cues. Native shadows have a bounded caster set and separate controls. Propeller blur follows live rotor speed and the model's blade geometry. Field and lake lighting belong to the landscape and time-of-day tracks. [Shadow implementation](research/visual-quality-implementation/VQ-04b/S01-S03-2026-10-31/README.md) · [Propeller evidence](research/visual-quality-implementation/VQ-05/README.md) · [Landscape integration](LANDSCAPE-PLAN.md#landscape-integration)

## Photographic daylight

Select **Settings → Graphics → Details → Photographic daylight** and restart
with High graphics active. **Off** draws the [standard daylight](LIGHTING.md#natural-light),
which already uses the scattered sky at low sun and directional sky fill on
every renderer. **On** keeps the scattered sky for the whole day: it combines the
[daylight column](research/ray-tracing/VQ-RTL-S3/README.md) with the selected
weather, directional sky fill, muted ground reflection and extra highlight
range. **On + bounce** also uses Forward+ screen-space indirect lighting.
This costs GPU time and can miss offscreen surfaces. Compare it near a vehicle,
a building or the bridge. Standard and Mobile do not offer this setting.

Home and outdoor activities share the atmosphere. Workshop uses neutral
studio reflectors in its day preview. The night preview and saved thumbnails
keep their original references. A photographic panorama cannot be relit like
3D terrain. The daylight response fades out as the sun approaches the horizon.

In every mode and on every renderer, look towards the sun at 6–10° elevation.
The sky limits the bright halo around the solar disc, warms the lower cloud
edges and shades distant banks with broader detail. Terrain and water use
the same horizon colour. The changes fade out from 6° to 2° and weaken
under overcast skies. Cloud coverage, drift, visibility distance and
direct shadow masks retain their existing controls.

For a technical launch set `OPENRC_DAYLIGHT=on`, `bounce` or `off` before
startup. The override takes precedence over the saved choice. Leave
`OPENRC_RT_SKY` unset because the independent sky experiments take priority.
Use [capture_daylight.gd](../app/tests/capture_daylight.gd) on a
[rendered test host](tools/test-hosts.md) with a fresh `--out=<absolute path>`
per launch. These stills do not establish flight pacing or pilot acceptance.

### Runway reflections

For the [VQ-07e trial](../app/render/field_reflection.gd), enable photographic
daylight on High and launch with `OPENRC_FIELD_REFLECTIONS=on`. Omit the
variable for the control. Club and Green Paradise capture a local reflection
at the active runway. Paint, glass and metal blend back to the sky outside
the strip. The lake keeps its own reflection. Kyoto, photographic sites,
Workshop and night use their existing lighting.

The capture follows sky edits, changes of at least 3° in sun direction and
cloud drift of a quarter cell after at least four simulation seconds. It can
lag moving clouds. Compare settled close views separately from the first
visible frame and moving approaches. Keep it opt-in pending those checks
and paired frame-time measurements.

## Open work

| Track | What to qualify |
| --- | --- |
| VQ-01c / DT | Capture cold Home, first Fly, return Home, second Fly and sustained active flight on the named production path. Attribute frame tails, loading and observer overhead. Component and source-build gains carry their original scope. [Loading and pacing studies](research/visual-quality-implementation/VQ-01c/README.md) |
| VQ-01d / VQ-02 / CAM / L6c | Compare moving aircraft against ground, trees and sky at matched pose, FOV, exposure and projected size. Review identification and orientation at 20/50/100 m plus close views. Isolate one material, marking or optional camera aid and obtain the pilot's score. [Motion reference](research/visual-quality-implementation/VQ-01d/README.md) · [Skin quality contract](plans/vehicle-skin-quality.md) · [Import inventory](research/visual-quality-implementation/VQ-02a/README.md) · [Camera work](plans/camera-views.md) |
| VQ-04b | [Qualify ShadowCore](plans/shadows.md#delivery-order) against Automatic and Godot Native on matched moving views. Require readable contact, correct lighting and measured cost before changing defaults. [Standalone C++ lab](plans/native-shadows/README.md) |
| VQ-06 / VQ-07h | Exercise saved overrides, repeated apply/revert, invalid settings, restart recovery and first-flight calibration on matched devices. Verify effect and renderer actually selected. Qualify any proposed weak-GPU move to Mobile on that hardware. [Automatic graphics](plans/automatic-graphics.md) · [Low-end GPU](plans/low-end-gpu-performance.md) |
| VQ-07 / reconstruction | Compare Forward+ and Mobile appearance and cost on supported targets. For upscaling, log the executing provider, quality, actual input/output extents, history reset/fallback and temporal artifacts. Check a downloaded package using the same workload. [Advanced graphics](plans/advanced-graphics.md) · [Dynamic resolution](plans/dynamic-resolution.md) · [AMD FSR](plans/amd-fsr-completion.md) · [Apple MetalFX](plans/apple-metalfx.md) |

## Evidence and acceptance

Use 1920×1080 first, then higher resolutions, then 1280×720. For Apple Silicon with a Retina display, target its native pixels and record output, drawable and internal 3D dimensions. Match source, engine, actual physics backend, driver, settings, camera, inputs, thermal/power state and observers across paired runs. Record frame percentiles, simulation/wall pace, load times and failed or excluded runs. [Display policy](../AGENTS.md#display-resolution-priorities) · [Performance protocol](plans/global-performance-visual-quality.md#baseline-protocol)

A headless check can establish settings or resource behavior. Native captures establish appearance for the recorded source/device and view. Timings require matched active workloads. An exported resource pack establishes resource availability, while sustained gameplay, device recovery and pilot readability require separate runs. The [dated studies](research/visual-quality-implementation/) retain the original source, device and resolution for each result.
