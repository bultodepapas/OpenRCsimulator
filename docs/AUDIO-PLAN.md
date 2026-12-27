# Immersive audio: current implementation and limits

Scope: installed flight audio, observation boundaries and evidence limits. Step prefix: **AUD-**. [Documentation index](README.md) · [Qualification task](plans/audio-realism.md).

The production soundscape includes installed powertrain profiles, accepted-contact cues, mechanisms and recorded field ambience. Source matching, current-fleet listening and target-platform timing remain incomplete. Earlier speaker acceptance qualifies the AUD-04/05 versions recorded in the [audio evidence index](research/README.md#immersive-audio), not every later addition.

**Owns:** app/audio, its soundscape/powertrain/landing-gear assets, tools/audio and the associated tests. Simulation, aircraft data, UI, scenery and world rendering remain with their owners.

AUD-16 adds recorded servo and retract mechanisms, accepted-motion gating and Workshop sound profiles. [Implementation, checks and limits](servo-retract-audio-implementation.md) and [recording provenance](audio-asset-sources.md) own that contract. Exact high-torque/retract hardware matching and human listening acceptance remain unqualified.

AUD-17 connects recorded wildlife, wind/cloth, implied club activity, local rain and shoreline ambience to fixed-wing and helicopter flights. The [field-audio task](plans/field-ambience.md#runtime-coverage) owns exact integration scope, bounded players and remaining ecology/listening work; the [listening index](../assets/audio/field-recordings/README.md) owns the recording inventory and provenance.

## Current implementation

The [fixed-wing adapter](../app/audio/flight_audio.gd) and [helicopter adapter](../app/audio/helicopter_audio.gd) read accepted simulation and view state without writing to the flight model, shared random state or trace. Aircraft audio remains the foreground cue. The [soundscape](../app/audio/soundscape.gd) bounds gains, filters, pause/restart and camera transitions; the native sound core and reference route share its presentation contract. Legacy engine sound remains available with `--soundscape=legacy`.

Retarded-time propagation is on by default, using a bounded accepted-clock history for source position, Doppler and the supported engine snapshot. Explicit glow-cycle audio delays its position, not a complete firing-state tape. Atmospheric absorption and canopy screening live on the aircraft bus. Use `--audio-delay=off` and `--audio-absorption=off` for documented comparisons, and `--audio-seed=<integer>` for repeatable ambience inputs. [Propagation/filter evidence](research/audio/AUD-11/README.md) and [capture tools](../tools/audio/README.md) define the measured scope.

The generated [bus layout](../app/default_bus_layout.tres) puts a safety limiter on Master, and saved **Settings → Sound → Game volume** scales Master. CrashFX retains its own limiter; its recovery and three legacy crash assets need the [crash-owner retests](plans/audio-realism.md#crash-owner-coordination). Installed banks and glow use a bounded custom distance law with Godot spatial panning; unprofiled legacy voices retain Godot attenuation. The −12 dB voice / +12 dB aircraft-bus trim remains in both routes.

The source library contains 30 original generated PCM sources and three edited CC0 recording loops with per-asset provenance. Since AUD-14, the wind layers use a real wind-in-trees recording, and fields with a windsock add one quiet spatial fabric source. Wind level and direction read the accepted weather sample; fabric position and inflation read the rendered sock. The fabric envelope fades with the scene mix, responds to wind above 1.2 m/s, and has a 55 m hearing limit. The 14 existing voices remain; a field can add at most one fabric player. The procedural wildlife layer varies birds and adds distant dogs, nocturnal owls and crickets.

AUD-15 adds installed powertrain profiles and licensed recording banks in `app/assets/audio/powertrains/`. Gasoline has two RPM bands, electric has a brushless recording, and the helicopter route now follows accepted rotor speed, including coast with the drive held. The turbine bank is a downloaded CC0 designed sound. Glow engines retain their separate phase-aware two-stroke/four-stroke voices with revised power-dependent levels. The bank uses adjacent equal-power crossfades, smooth pitch/gain changes, guarded PCM loops, and a bounded inverse-distance law. Engine emitters follow the installed thrust line; the helicopter emitter follows its main hub. Only the selected bank is loaded.

Family and installation trims in [PowertrainAudio.profile_for](../app/audio/powertrain_audio.gd) compensate for the different recording and procedural source levels. The turbine's level rises strongly with accepted spool speed so idle remains quieter than its full-power exhaust; amplitude saturates at rated speed while pitch can continue tracking overspeed. These are authored mix settings; the native balance and headroom measurements belong in the [validation record](research/audio/AUD-15/validation.md).

Glow PCM is produced by one dedicated worker from detached, accepted telemetry. It keeps at most 50 ms queued and renders bounded 256-frame blocks; repeated telemetry advances the oscillator without replaying a stale phase anchor. Synthesis happens outside the audio-server lock, with only playback queue access protected by that lock. Scene teardown joins the worker before releasing playback. The native 600 ms main-thread stall check and a [125-second near/far stress test](research/audio/AUD-15/pump-stress.json) pass without source starvation; longer fleet captures still require timing qualification. Headless CI with the Dummy driver checks worker liveness and nonzero PCM; skip-free playback and elapsed capture duration require a native driver. The worker does not predict new physical RPM while the main thread is stalled. Platforms that cannot create a thread use a bounded synchronous fallback and still require separate timing qualification.

These are authored audio profiles, not recordings of every installed engine: the electric source is a quadcopter, the rotor source is a small toy helicopter, RPM references are estimates, and the turbine source is synthetic. Exact glow recordings, isolated starter/shutdown recordings, and acoustic calibration remain open. Starts and stops follow accepted RPM/running state; audio does not invent a shaft run-down after physics stops. [Source identities and limitations](research/audio/AUD-15/sources.md).

Landing-gear audio reads accepted gear contacts and surface type. Rolling and touchdown events have separate envelopes and bounded players. Loaded moving wheels create rolling sound; airborne and stationary gear do not. Lower engine power exposes the quieter ground layer. Spawn, reset and pause prime the contact observer without inventing a landing. [Ground assets and contact contract](research/audio/AUD-15/landing-gear.md), [verification](research/audio/AUD-15/validation.md).

Fixed-wing rolling now uses authored material from the shared solid-support provider: the default turf runway and long grass use the grass recording. Unknown material retains an explicit hard-roll playback fallback, without inferring pavement from runway usage. The helicopter's historical usage helper is unchanged. [GP-19b scope and checks](research/ground-physics/GP-19/evidence/material-routing/README.md).

Fixed-wing ground cues also capture accepted physics endpoints between render frames. The existing presentation classifier and playback pool remain shared with legacy callers; capture stores at most eight contact states and 64 detached cues, while players run only during render updates. Pause/reset/rewind clear stale history and preserve legitimate new-interval cues. The accepted snapshot currently re-evaluates the legacy contact law read-only; advanced solver impulse/work input, new damage layers and native/performance qualification remain open. Well above gear reach the snapshot returns cheap unloaded rows with the fallback material ([GP-19f](research/ground-physics/GP-19/evidence/unloaded-rows/README.md)). [GP-19c contract and checks](research/ground-physics/GP-19/evidence/accepted-contacts/README.md).

Wheel observations use the installed circuit in endpoint loads, compression, normal and the conservative far-ground bound. Material playback policy remains separate. Across a deferred grounded-to-airborne observation, only the current tick counts toward touchdown eligibility; cooldown ages by the full elapsed time. This is a conservative cue policy: two deferred boundaries can omit up to twice the 0.1 s cadence bound, so threshold-near hops may remain silent. Cadence 0 retains per-tick classification. [Correction checks and limits](research/audio/AUD-15/validation.md#accepted-contact-corrections-gp-19-n0405-2026-11-07).

GP-19d also observes loaded hull friction at accepted endpoints of the existing flat-solid soft-contact law. The optional force-owner diagnostic reports instantaneous `-Ft dot vt` power, including live fuel mass properties; it does not integrate contact work, heat or damage. Short grains use the existing generic scrape sample and eight-voice crash pool. Capture only queues data/cancellation; render stops tagged voices before fresh grains, while terminal/water/reset keep exclusive aftermath ownership. Zero loaded friction is silent. Cue age is at most 0.25 accepted simulation seconds, without a wall-clock latency guarantee. [Initial contract and 550-check cohort](research/ground-physics/GP-19/evidence/accepted-hull-scrape/README.md). The [502-check default-field correction](research/ground-physics/GP-19/evidence/dry-lake-scrape/README.md) now permits dry observations outside actual lake coverage, using the force owner's samples; covered/mixed batches remain unavailable. Calibrated material sound, native output/listening and performance remain open.

[Toy parachutes](plans/toy-parachute-drop.md) reuse two existing sources: the servo sound for the hatch, at the airplane, and the wind fabric loop as a short rustle when a canopy opens or lands, at the toy. [toy_parachute_sound.gd](../app/render/toy_parachute_sound.gd) plays only while an equipped airplane drops. Nobody has listened to the balance yet.

[Toy fireworks](FIRST-LAUNCH.md#toy-fireworks) use [three original synthetic cues](../tools/toy_fireworks/README.md#sound). Each released toy has one positional voice on the flight bus. The impact pop replaces any remaining whistle or rocket noise. The voice pauses with the flight. A crash or restart frees every display voice. Cues starting within 60 ms share a gain reduction to leave headroom for a salvo.

The [scrape unloading correction](research/ground-physics/GP-19/evidence/scrape-unloading/README.md) makes accepted-grain amplitude approach silence with friction power while preserving maximum gain. Its 72 focused production checks establish the envelope and lifecycle behavior, not acoustic calibration.

The [native continuous Turbo Lumber Evolution capture](research/ground-physics/GP-19/evidence/native-continuous-timber/README.md) verifies one production flight's mixer clocks, headroom and source stability at its recorded source version. It predates the unloading-envelope correction and does not establish isolated scrape audibility, human listening or full-fleet coverage.

The later [native hull-scrape check](research/ground-physics/GP-19/evidence/native-hull-scrape/README.md)
captures the current default-field Stik CrashFX bus through actual accepted physics.
Loaded brush and terminal intervals contain measured PCM; guarded airborne,
opening-overlap, pause and reset intervals are silent. The 12.0107-second WASAPI
capture has no lost frames. This is one source-pinned reset-fixture tape, separate
from Soundscape and Master, with 18 installed scene checks and 41 checker tests.
Human listening, combined headroom, fleet coverage and target-hardware budgets remain open.

## Installed family selection

[`PowertrainAudio.profile_for`](../app/audio/powertrain_audio.gd) resolves the accepted propulsion kind, glow profile, gasoline fuel law and special rotor identity. It does not infer engine identity from the visual mesh. [`BANKS.json`](../app/assets/audio/powertrains/BANKS.json) owns recording layers and reference RPM; the [fleet catalog](../app/app_state/aircraft_catalog.gd) owns selectable installations.

| Family | Runtime route and limitation |
| --- | --- |
| Glow two-/four-stroke | Phase-aware procedural voice. Detailed glow installations, including the current Extra, supply accepted firing telemetry; legacy configurations use a bounded telemetry fallback. No identified real glow recording has been admitted. |
| Gasoline | Two recorded RPM layers. P-51 and Corsair use the broad gasoline surrogate; it does not establish radial-engine source fit. The gasoline route retains a propeller-only coast cue after source cutoff, including both installations. |
| Electric | Recorded brushless surrogate selected by electric propulsion, including Turbo Lumber Evolution, electric Stik and MoonRunner; no combustion idle. The source is a quadcopter. |
| Turbine | Designed recorded bank with accepted spool-dependent level and exhaust directivity. The earlier two-layer generated voice remains a fallback, with separate dated evidence. |
| Rotor | X-Cell's two-layer toy-helicopter surrogate follows accepted rotor speed, including drive-off coast. Skid impacts use the ground layer. |

Physical-glow observations supply their installed blade count and firing geometry. Other routes still contain aircraft-ID/default blade maps; their generalization is [AUD-09/F13](plans/audio-realism.md#remaining-work-and-acceptance), not a completed fleet-wide metadata contract.

## Remaining qualification

The host-side update p95 and dedicated mixer-thread budget are not established for target hardware. Windows listening and WASAPI captures do not qualify Linux/macOS devices or the owner's full radio setup. Keep those statements separate from the passed software and stereo-speaker checks.

The [qualification task](plans/audio-realism.md#remaining-work-and-acceptance) owns AUD-08/09/10b/12c/13 and the crash-owner retests. [AUD-16](servo-retract-audio-implementation.md) and [AUD-17](plans/field-ambience.md#delivery-order-and-evidence) retain their own gates. Dated AUD and G3b results remain discoverable through the [audio evidence index](research/README.md#immersive-audio).
