# World presentation and accepted observations

Scope: consequential choices and trade-offs for world presentation and accepted observations. [Decision index](../DECISIONS.md) · [Current roadmap](../../ROADMAP.md). Dated evidence retains its original scope; the linked guides own current operation.

## Scene detail and birds

**VQ-06b-R1 / SC-BIRD D2 / SC-09-R2.** Interactive scene detail uses Automatic, with explicit saved selection taking precedence, superseding the former unconditional High preference. The [current GPU policy](../plans/automatic-graphics.md) supersedes the original name-only heuristic. Technical routes without preferences retain High, and CLI/environment overrides take priority. Presentation settings do not qualify hardware or change field-tree collision geometry. Birds have a separate saved live control. Parked-engine detail follows the scene tier without requiring a second baked fleet. [Scene-detail record](../research/visual-quality-implementation/VQ-06b-scene-detail/README.md#vq-06b-r1-automatic-level) · [Bird setting](../plans/birds-sky-life.md) · [Parked-engine decision](../research/scenery-implementation/SC-09-R1/README.md#revision-sc-09-r2-parked-engine-detail-follows-scene-detail)

**L11a-R3, runway meadow.** A saved On/Off setting, default On, lets players remove meadow drawing without raising already-exceeded view-class totals. Density follows scene quality. Off hides an existing layer live and clears its layout cache; it does not free that layer's mesh resources. On reveals an already-built layer live, but a field built while Off needs the next field build to create it. Revisit the allocation when the owner supplies class headroom or a matching reduction. [Setting application](../../app/app_root.gd) · [Build/cache ownership](../../app/scenery/runway_meadow.gd) · [Meadow research and measurements](../research/grass-meadow-techniques-2026-11-03.md) · [Current grass task](../plans/grass-quality.md)

## Share landscape identity and reuse static scenery

**L-PX-01/02 (2026-11-20).** A Phoenix photo preview has a local identity based on its descriptor, six ordered source faces and conversion version. Installation publishes the resulting directory after its face files and manifest are complete. The browser reads previews independently from the flight catalog. A landscape enters the latter when its pilot and spawn poses, ground and obstacle semantics have evidence in OpenRC's field coordinates. [Import guide](../LANDSCAPES.md#import-phoenix-scenery) · [Compatibility plan](../plans/phoenix-scenery-import.md)

**L21…24 / SC-02a / SC-09.** Explicit catalog registration selects matching visual and collision adapters between sessions; it does not add landscape branches to the kernel. Normal interactive scenery is enabled, while reference captures select their intended state explicitly. Parked aircraft reuse material-preserving static bakes rather than spawning flight sessions. Drawn-cost budgets count actual instances, LODs, submissions and textures instead of one source-triangle total. [Landscape contract](../LANDSCAPES.md), [scenery guide](../SCENERY-PLAN.md), [LU-34](../research/landscape-upgrade/LU-34/README.md).

**SC-24-R1 (2026-11-09).** A selected landscape uses the same physical obstacle inventory across scene-detail presets and GPU recommendations. Automatic and scene-tier changes preserve collidable silhouettes; Low may substitute simpler batched people and tractors. The later [explicit Tree detail Off decision](graphics-policy.md#start-graphics-from-the-active-gpu-and-keep-manual-choices) permits hiding tree silhouettes while retaining their contacts. RC circuit Automatic selects the circuit-free scenario on every machine; explicit On remains a terrain/scenario choice. This replaces the earlier GPU-dependent physical selection. [Current scenery contract](../SCENERY-PLAN.md).

## One read-only camera rig, with a ground-pilot reference

**CAM.** Cameras share the presented aircraft pose and query the existing collision world for clearance; they do not alter simulation or require a duplicate obstacle scene. Ground-pilot view remains the reference. Auto-zoom and FAR use one size target relative to 1080p, so higher-resolution displays preserve screen-relative readability. Optional aids and magnification retain their own pilot/performance gates. [Camera principles](../plans/camera-views.md#3-principles), [clearance](../research/camera-views/CAM-09/README.md), [reference-height correction](../research/camera-views/CAM-23-27/README.md).

## Effects consume accepted observations and per-instance state

**FW / TOD / SM / FW-RGB.** Sky appearance and time, installed lights, smoke and show effects use explicit presentation state and accepted physical observations. They do not advance physics RNG, inject weather forces or silently alter other instances during preview. Authored anchors/outlets separate installation from emitter profiles, and saved appearance upgrades are explicit. This preserves reference flight and prevents preview work from mutating live global state. [Field-world guide](../FIELD-WORLD-PLAN.md), [smoke contract](../SMOKE.md), [lighting implementation](../research/night-flight-lighting/implementation.md).

**FW-RGB rendering choice.** Extend the existing NightKit with shader emitters, a few shadowless spill lights and bounded world-space show buffers. Emission alone does not illuminate surroundings, while one real light per diode exhausts overlap budgets. Internal foam/film illumination needs an author-approved structural mask; an opaque painted texture does not establish internal structure. Revisit more expensive treatment after matched artwork and target-hardware evidence. [Current lighting contract](../AIRCRAFT-LIGHTING.md) · [Qualification and deferred work](../plans/night-flight-lighting.md)

## Flight overlays read accepted state

**HUD-00 D1–D6 (2026-10-13).** HUD supersedes MENU UI-27 as the owner of pilot-overlay presentation. The owner selected Pilot as the default preset, Auto units from UI language (English imperial, otherwise metric) and Mode 2 for the transmitter depiction. The record gives no separate rationale for the two default selections; stick artwork does not determine actual radio mapping. Stall cues use a margin inside the aircraft's solved onset angles, and missing envelope data suppresses the cue rather than inventing a fixed stall speed. AGL uses terrain under the aircraft; datum altitude remains a distinct indication. [Current contracts and triggers](../plans/flight-overlays.md) · [Initial decisions](../research/flight-overlays/HUD-01-10/README.md)

**HUD integration.** F2 cycles presets because H already controls smoke. Overlay state reads accepted observations; changes must leave the appropriate family flight/replay record unchanged. Synchronous trace equality proves only that tested route, while rendering, listening, owner readability and target-hardware cost require separate observations. [Integration evidence](../research/flight-overlays/HUD-01-10/README.md#hud-030611-merge-integration-2026-10-13) · [Remaining HUD-12 acceptance](../plans/flight-overlays.md#2-steps)

## Audio follows the installed source, with explicit fallbacks

**AUD D1/D2 → AUD-15.** Accepted physical RPM, source state and contact observations drive sound; propulsion owns run-down. An audio-only continuation after physical RPM reaches zero would create contradictory engine states. Use licensed recordings where their source fit and redistribution rights are identified, superseding the initial generated-only choice; retain phase-aware procedural glow where an adequate recording is missing. Source fit, listening and target-driver latency remain separate gates. [Audio guide](../AUDIO-PLAN.md) · [Source choices and limits](../research/audio/AUD-15/sources.md).

**AUD D3, generated-source bandwidth.** Raising every aircraft layer to 44.1 kHz was unnecessary: the initial dullness came from limiting shifted bandwidth to the source Nyquist instead of the output margin. Generated central-pitch layers may stay at 22.05 kHz; use 44.1 kHz where a layer needs content above 10 kHz *before* shifting. This does not prescribe resampling licensed recordings, whose decoded native rates are preserved. Load only the selected engine bank; the original 8 MiB per-flight decoded-source target belongs to that engine-bank design, not a measured budget for today's complete field/mechanism mix. Revisit rate/bank sizing when measured memory or source bandwidth requires it. [AUD-10a measurements](../research/audio/AUD-06/README.md#turbine-voice-aud-10a).

**AUD D4, interim turbine balance.** The original authored bench target at 30 m was turbine full power +4 dB and turbine idle −6 dB relative to the .61 glow at full power, K-weighted. The delivered comparison was normalized to 100 m. Neither is a measured P100-RX sound-pressure target, and neither automatically qualifies a later replacement bank. Revisit with matched installation recordings and stated geometry/weighting. [Original comparison](../research/audio/AUD-06/README.md#turbine-voice-aud-10a) · [Remaining source qualification](../plans/audio-realism.md#remaining-work-and-acceptance).

**AUD D5/D6, listener behavior.** The −12 dB voice / +12 dB aircraft-bus trim moved Godot's near-field clamp closer without changing distant balance. The trim remains, but installed banks and glow now use their own bounded distance law; only unprofiled legacy voices retain the original Godot-distance choice. Reassess per-view distance rules when a camera needs them. Propagation delay stays on by default so source position and Doppler follow emission time; `--audio-delay=off` permits comparison. Reported player disorientation is the trigger to reconsider that default. [Clamp measurement](../../research/audio/review-2026-10-13/README.md#near-field-clamp-measurement-godot-472) · [Propagation evidence](../research/audio/AUD-11/README.md).

**GP-19-N05 (2026-11-07).** Retain deferred endpoint sampling with conservative touchdown eligibility: a clock-continuity receipt cannot establish the wheel's unobserved liftoff time. This accepts bounded missed threshold-near cues while avoiding fabricated airborne age and keeping observation outside integration. A qualified immutable per-tick contact receipt is the condition for revisiting exact transition timing. The [current audio contract](../AUDIO-PLAN.md) owns the uncertainty bound; [correction evidence](../research/audio/AUD-15/validation.md#accepted-contact-corrections-gp-19-n0405-2026-11-07) distinguishes classification from listening and performance qualification.

## Keep landscape fabric in the presentation layer

**L15c.** Use a bounded two-dimensional modal flag surface with finite-length
segments and mast guards, sharing accepted wind observations with the windsocks.
The proposed XPBD prototype failed the reversal/contact comparison and is not
shipped. Country artwork and quality controls belong to presentation and must not
alter simulation state or weather RNG. Reconsider a particle solver only when it
demonstrates better native motion within the measured budgets. The
[implementation record](../research/landscape-flag-windsocks-2026-11-10.md#implementation-record)
owns software evidence and open hardware/visual qualification; procedural motion
is not physical cloth calibration.
