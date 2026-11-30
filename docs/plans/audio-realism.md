# Audio qualification and remaining realism work

**AUD-06–15 · Audio track.** This task owns unfinished engine-audio and mix qualification. The [audio guide](../AUDIO-PLAN.md) owns current runtime behavior; [presentation decisions](../decisions/presentation.md#audio-follows-the-installed-source-with-explicit-fallbacks) own the consequential choices. [ROADMAP](../../ROADMAP.md) sets cross-project priority. Recorded field ambience has its own [AUD-17 task](field-ambience.md).

Audio owns `app/audio/`, audio assets, `tools/audio/` and their checks. Propulsion owns RPM, combustion and source transitions; crash owns impact/fire playback; UI owns volume controls. Audio consumes those owners' observations and cannot invent physical run-down, fuel delivery or combustion failure.

## Implemented foundations

| Step | Implemented scope and evidence |
| --- | --- |
| AUD-06/07 | Movie Maker bench; guarded loop wraps, positioned starts, accepted-velocity Doppler/camera-cut handling and near-field level correction. [Bench and first fixes](../research/audio/AUD-06/README.md); [original probes and clamp measurement](../../research/audio/review-2026-10-13/README.md). |
| AUD-10a/11 | Generated two-layer turbine fallback, retarded-time propagation and atmospheric absorption. [Turbine evidence](../research/audio/AUD-06/README.md#turbine-voice-aud-10a), [propagation/filter evidence](../research/audio/AUD-11/README.md). The installed AUD-15 turbine bank is a different, designed surrogate. |
| AUD-12a/b | Master safety limiter, crash capture/true-peak bench support and saved Game volume. [Mix and UI evidence](../research/audio/AUD-12/README.md). The separate CrashFX limiter remains installed. |
| AUD-09/12c → AUD-15 | Installed source profiles, gasoline/electric/rotor/turbine banks, physical-glow blade/firing telemetry and a power-dependent procedural glow level are present. The earlier generated-only banks proposal was superseded. [Source fit](../research/audio/AUD-15/sources.md) and [verification](../research/audio/AUD-15/validation.md) retain the limits; installed does not mean acoustically calibrated. |

Those dated results qualify their recorded sources and drivers. AUD-04/05 speaker acceptance does not close AUD-13 for the current fleet or the later field recordings.

## Remaining work and acceptance

<a id="4-steps"></a>

| Step / owner | Evidence-backed next action | Acceptance and dependency |
| --- | --- | --- |
| AUD-08 / propulsion + crash + audio | Exercise accepted source cutoff and run-down, then settle crash-hold presentation. Finite-liquid turbine depletion already targets zero RPM through the physical spool law; a universal “no engine-off path” claim is obsolete. | Matched accepted RPM/state and native mixed-output traces through cutoff, pause, crash and reset. The [fuel guide](../FUEL-SYSTEM.md) distinguishes estimated turbine deceleration from an unmeasured hot shutdown. Any change to physical dynamics requires its owner's numerical/replay checks. |
| AUD-09 / source fit | Acquire identified glow two-/four-stroke, fixed-wing electric, .60 helicopter and model-turbine recordings; improve the short gasoline bank where a better source exists. Keep licenses, source IDs, native sample rates and independent RPM references. | Tach-aligned steady and transient captures, pilot-distance idle spectra, clean wrap/periodicity checks, source-level and mixed-output spectra, decoded memory and owner A/B listening. Bake harmonically related firing/blade layers together or align their starts; independent offsets previously changed engine level ([AUD-07](../research/audio/AUD-06/README.md#fixes-aud-07)). Current quadcopter/toy-rotor/designed-jet proxies remain labeled. [Existing sources and rejected candidates](../research/audio/AUD-15/sources.md). |
| AUD-09 / F13 metadata | Generalize the remaining aircraft-ID/default blade maps in `FlightAudio.propeller_blade_count` and `PowertrainAudio.profile_for`. Physical-glow telemetry already reads its installation's propeller and firing geometry. | Verify installed blade/firing orders for each family and authoring path; a new aircraft must not inherit an undocumented two-blade assumption. Coordinate metadata with the [aircraft contract](../AIRCRAFT_CONTRACT.md). |
| AUD-10b / turbine | Obtain a measured P100-RX reference and compressor blade count before adding a claimed blade-pass tone. Integrate startup/shutdown cues only for states the propulsion owner publishes. | Record installation, microphone geometry, distance, weighting, RPM and environmental conditions. The old +4/−6 dB targets are authored relative balance, not JetCat measurements. The [ERAU P250 project](https://commons.erau.edu/discovery-day/db-discovery-day-2021/poster-session/33/) is a research lead without published levels; the old second-hand FAI noise-limit anecdote cannot calibrate this engine. [Published P80 acoustic measurements](https://www.mdpi.com/2226-4310/10/2/162) provide a neighboring-model benchmark, not an accepted P100-RX recording. |
| AUD-12c / mix calibration | Measure the installed glow power/load response and fleet balance; do not reimplement the power-dependent level already present in `Soundscape._update_glow_voice`. | Engine-only and combined Master captures at stated distance/power, including near-field throttle steps, coast and impact. Retain the original 61FX-versus-stock-Stik full-power and closed-throttle/windmilling comparison as a diagnostic, not a real-engine loudness target. Record K-weighted relative levels, true peak, full-scale samples and device output. A digital limiter/headroom pass does not establish realistic loudness. |
| AUD-13 / listening and timing | Repeat before/after A/B listening for each aircraft and installed profile on speakers and headphones, retain the owner’s feedback verbatim, and measure host-update and mixer-thread cost. | Record candidate, aircraft/profile, driver/device, camera, scenario, seeds and the owner's observations. Include the Windows WASAPI spot check; qualify native Windows, Linux and macOS independently. A family sample is partial coverage, and Dummy/Movie Maker cannot qualify device timing. Existing native captures cover their named aircraft/source only. |

The [bench](../../tools/audio/README.md) already supports sweep, runway, flyby and crash cases. Add an accepted engine-cut case where needed. Compare the same inputs with audio on/off to protect simulation equivalence; retain exact source identities with new captures.

## Crash-owner coordination

These mechanisms remain in [crash playback](../../app/render/crash/crash_audio.gd) or its [asset generator](../../research/crash-damage/cr-02a/generate_assets.py). The reported defects were measured in October on Godot 4.7.2; reproduce them on the pinned engine before claiming current audibility or choosing a repair.

| Finding | Retest and candidate repair |
| --- | --- |
| F14 · Fire-loop wrap | `fire_loop` still uses a forward WAV loop without the soundscape's 64-frame guard. Compare actual wraps using the [loop probe](../../research/audio/review-2026-10-13/README.md) and [AUD-07 measurement](../research/audio/AUD-06/README.md#fixes-aud-07); apply the proven guard only if the current route needs it. |
| F15 · CrashFX limiter | CrashFX retains a −1.25 dB hard limiter with 0.12 s release, in addition to Master's limiter. October bursts left it about 1.3 dB low. Measure present recovery and summed headroom, then choose whether to remove the redundant bus limiter. Do not blindly substitute `AudioEffectLimiter`: [AUD-12](../research/audio/AUD-12/README.md) found that replacement clipped at high input. |
| F11 · Impact tails | The original `impact_dirt`, `impact_hard` and `impact_grass` tails ended only 24–29 dB below peak in their last 5 ms. Recheck rendered tails and listening; if the cut remains, fade them in the owning generator and regenerate with provenance. |

Movie Maker crash playback was repaired in AUD-12; it is not an open integration task. Preserve all earlier receipts under their recorded source, including historical references to this plan.
