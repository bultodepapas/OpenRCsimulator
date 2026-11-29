# Immersive audio: current implementation and limits

2026-10-20 · Revision 6 · Step prefix: **AUD-**

**Status:** AUD-01–05 passed software qualification and stereo-speaker acceptance. AUD-15 adds fleet engine profiles and ground-contact audio; its source matching and listening qualification remain incomplete. Dedicated mixer-thread timing and target-platform qualification remain open limits. **Active plan:** [audio realism](plans/audio-realism.md).

**Owns:** app/audio, its soundscape/powertrain/landing-gear assets, tools/audio and the associated tests. Simulation, aircraft data, UI, scenery and world rendering remain with their owners.

AUD-16 adds recorded servo and retract mechanisms, accepted-motion gating and Workshop sound profiles. [Implementation, checks and limits](servo-retract-audio-implementation.md) and [recording provenance](audio-asset-sources.md) own that contract. Exact high-torque/retract hardware matching and human listening acceptance remain unqualified.

AUD-17 makes 129 recordings available to the fixed-wing and helicopter flight soundscapes. Regional birds share existing event slots. Two pooled spatial players handle recorded insects and wind or cloth, and two more handle club encounters and local rain or shoreline water. Godot loads selected streams in the background. The [listening index](../assets/audio/field-recordings/README.md) and [mix and acceptance plan](plans/field-ambience.md) cover the sources and their intended placement.

## Current implementation

The soundscape reads simulation and view state without writing to the flight model, shared random state or trace. Aircraft audio remains the foreground cue; wind and wildlife sit behind it. Dynamic gains, filters, pause/restart and camera transitions are bounded. Legacy engine sound remains available with --soundscape=legacy.

The source library contains 30 original generated PCM sources and three edited CC0 recording loops with per-asset provenance. Since AUD-14, the wind layers use a real wind-in-trees recording, and fields with a windsock add one quiet spatial fabric source. Wind level and direction read the accepted weather sample; fabric position and inflation read the rendered sock. The fabric envelope fades with the scene mix, responds to wind above 1.2 m/s, and has a 55 m hearing limit. The 14 existing voices remain; a field can add at most one fabric player. The procedural wildlife layer varies birds and adds distant dogs, nocturnal owls and crickets.

AUD-15 adds installed powertrain profiles and licensed recording banks in `app/assets/audio/powertrains/`. Gasoline has two RPM bands, electric has a brushless recording, and the helicopter route now follows accepted rotor speed, including coast with the drive held. The turbine bank is a downloaded CC0 designed sound. Glow engines retain their separate phase-aware two-stroke/four-stroke voices with revised power-dependent levels. The bank uses adjacent equal-power crossfades, smooth pitch/gain changes, guarded PCM loops, and a bounded inverse-distance law. Engine emitters follow the installed thrust line; the helicopter emitter follows its main hub. Only the selected bank is loaded.

Family trims compensate for the different recording and procedural source levels: glow −8 dB, gasoline/electric/rotor +6 dB, and turbine +9 dB, followed by the small installation trims below. The turbine's level rises strongly with accepted spool speed so idle remains quieter than its full-power exhaust; amplitude saturates at rated speed while pitch can continue tracking overspeed. These are authored mix settings; the native balance and headroom measurements belong in the [validation record](research/audio/AUD-15/validation.md).

Glow PCM is produced by one dedicated worker from detached, accepted telemetry. It keeps at most 50 ms queued and renders bounded 256-frame blocks; repeated telemetry advances the oscillator without replaying a stale phase anchor. Synthesis happens outside the audio-server lock, with only playback queue access protected by that lock. Scene teardown joins the worker before releasing playback. The native 600 ms main-thread stall check and a [125-second near/far stress test](research/audio/AUD-15/pump-stress.json) pass without source starvation; longer fleet captures still require timing qualification. Headless CI with the Dummy driver checks worker liveness and nonzero PCM; skip-free playback and elapsed capture duration require a native driver. The worker does not predict new physical RPM while the main thread is stalled. Platforms that cannot create a thread use a bounded synchronous fallback and still require separate timing qualification.

These are authored audio profiles, not recordings of every installed engine: the electric source is a quadcopter, the rotor source is a small toy helicopter, RPM references are estimates, and the turbine source is synthetic. Exact glow recordings, isolated starter/shutdown recordings, and acoustic calibration remain open. Starts and stops follow accepted RPM/running state; audio does not invent a shaft run-down after physics stops. [Source identities and limitations](research/audio/AUD-15/sources.md).

Landing-gear audio reads accepted gear contacts and surface type. Rolling and touchdown events have separate envelopes and bounded players. Loaded moving wheels create rolling sound; airborne and stationary gear do not. Lower engine power exposes the quieter ground layer. Spawn, reset and pause prime the contact observer without inventing a landing. [Ground assets and contact contract](research/audio/AUD-15/landing-gear.md), [verification](research/audio/AUD-15/validation.md).

Fixed-wing rolling now uses authored material from the shared solid-support provider: the default turf runway and long grass use the grass recording. Unknown material retains an explicit hard-roll playback fallback, without inferring pavement from runway usage. The helicopter's historical usage helper is unchanged. [GP-19b scope and checks](research/ground-physics/GP-19/evidence/material-routing/README.md).

Fixed-wing ground cues also capture accepted physics endpoints between render frames. The existing presentation classifier and playback pool remain shared with legacy callers; capture stores at most eight contact states and 64 detached cues, while players run only during render updates. Pause/reset/rewind clear stale history and preserve legitimate new-interval cues. The accepted snapshot currently re-evaluates the legacy contact law read-only; advanced solver impulse/work input, new damage layers and native/performance qualification remain open. Well above gear reach the snapshot returns cheap unloaded rows with the fallback material ([GP-19f](research/ground-physics/GP-19/evidence/unloaded-rows/README.md)). [GP-19c contract and checks](research/ground-physics/GP-19/evidence/accepted-contacts/README.md).

Wheel observations use the installed circuit in endpoint loads, compression, normal and the conservative far-ground bound. Material playback policy remains separate. Across a deferred grounded-to-airborne observation, only the current tick counts toward touchdown eligibility; cooldown ages by the full elapsed time. This is a conservative cue policy: two deferred boundaries can omit up to twice the 0.1 s cadence bound, so threshold-near hops may remain silent. Cadence 0 retains per-tick classification. [Correction checks and limits](research/audio/AUD-15/validation.md#accepted-contact-corrections-gp-19-n0405-2026-11-07).

GP-19d also observes loaded hull friction at accepted endpoints of the existing flat-solid soft-contact law. The optional force-owner diagnostic reports instantaneous `-Ft dot vt` power, including live fuel mass properties; it does not integrate contact work, heat or damage. Short grains use the existing generic scrape sample and eight-voice crash pool. Capture only queues data/cancellation; render stops tagged voices before fresh grains, while terminal/water/reset keep exclusive aftermath ownership. Zero loaded friction is silent. Cue age is at most 0.25 accepted simulation seconds, without a wall-clock latency guarantee. [Initial contract and 550-check cohort](research/ground-physics/GP-19/evidence/accepted-hull-scrape/README.md). The [502-check default-field correction](research/ground-physics/GP-19/evidence/dry-lake-scrape/README.md) now permits dry observations outside actual lake coverage, using the force owner's samples; covered/mixed batches remain unavailable. Calibrated material sound, native output/listening and performance remain open.

The [scrape unloading correction](research/ground-physics/GP-19/evidence/scrape-unloading/README.md) makes accepted-grain amplitude approach silence with friction power while preserving maximum gain. Its 72 focused production checks establish the envelope and lifecycle behavior, not acoustic calibration.

The [native continuous Turbo Lumber Evolution capture](research/ground-physics/GP-19/evidence/native-continuous-timber/README.md) verifies one production flight's mixer clocks, headroom and source stability at its recorded source version. It predates the unloading-envelope correction and does not establish isolated scrape audibility, human listening or full-fleet coverage.

The later [native hull-scrape check](research/ground-physics/GP-19/evidence/native-hull-scrape/README.md)
captures the current default-field Stik CrashFX bus through actual accepted physics.
Loaded brush and terminal intervals contain measured PCM; guarded airborne,
opening-overlap, pause and reset intervals are silent. The 12.0107-second WASAPI
capture has no lost frames. This is one source-pinned reset-fixture tape, separate
from Soundscape and Master, with 18 installed scene checks and 41 checker tests.
Human listening, combined headroom, fleet coverage and target-hardware budgets remain open.

| Aircraft | Installed audio profile |
| --- | --- |
| Jensen Das Ugly Stik .60 | Phase-aware two-stroke fallback; accepted legacy shaft RPM |
| Stik O.S. .61FX | Two-stroke firing telemetry |
| Stik O.S. .55AX | Two-stroke firing telemetry, −1 dB installation trim |
| Stik O.S. FS-64V | Four-stroke firing telemetry |
| Great Planes Extra 300S .60 | Two-stroke fallback, +0.7 dB installation trim |
| P-51D Mustang 120 | Two-band gasoline surrogate; separate propeller coast after cutoff |
| SebArt Avanti S / P100RX | Designed turbine surrogate with exhaust directivity |
| Turbo Lumber Evolution | Electric propeller surrogate; no combustion idle |
| X-Cell .60 research | Two-band rotor surrogate; accepted rotor inertia/autorotation; skid impacts |

| Step | Result and evidence |
| --- | --- |
| AUD-01 | Source, license, API and integration audit: [sources](research/audio/AUD-01/sources.md), [integration audit](research/audio/AUD-01/integration-audit.md). |
| AUD-02 | Fourteen original PCM assets, generator and export checks: [asset record](research/audio/AUD-02/assets.md). |
| AUD-03 | Read-only dynamic mix, spatial environment and aircraft audio; 76 focused checks and five exact simulation pairs: [implementation](research/audio/AUD-03/README.md). |
| AUD-04 | Native gameplay captures and stereo-speaker review: [evidence](research/audio/AUD-04/README.md). Dedicated mixer timing was not qualified. |
| AUD-05 | Wildlife variation and export qualification: [evidence](research/audio/AUD-05/README.md). Speaker feedback and the frozen regression suite are recorded there. |
| AUD-06/07/10a | Linux Movie Maker bench; loop-wrap clicks, start pop, stuck limiter, Doppler camera-cut chirp and near-field clamp fixed; two-layer directional turbine voice: [evidence](research/audio/AUD-06/README.md), [plan](plans/audio-realism.md). Owner listening pending. |
| AUD-14 | Downloaded CC0 wind and light fabric recordings, reproducible editing pipeline, long PCM loops, weather-driven wind and spatial windsock sound: [sources, changes and verification](research/audio/AUD-14/README.md). Speaker listening and acoustic calibration remain open. |
| AUD-15 | Six powertrain loops, three rolling loops and one touchdown clip; installed profiles, spatial contact emitters, smooth mixing and restart/pause handling. [Sources](research/audio/AUD-15/sources.md), [ground audio](research/audio/AUD-15/landing-gear.md), [verification and remaining gates](research/audio/AUD-15/validation.md). |

## Remaining qualification

The host-side update p95 and dedicated mixer-thread budget are not established for target hardware. Windows listening and WASAPI captures do not qualify Linux/macOS devices or the owner's full radio setup. Keep those statements separate from the passed software and stereo-speaker checks.

Useful contracts and source details are in the AUD-01–05 evidence. The older G3b research remains historical evidence; it does not replace the current AUD qualification.
