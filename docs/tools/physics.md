# Physics and flight tools

Use these tools to change, measure and compare simulated behavior. A software result is not physical validation. The [shared guide](shared.md) owns the engine, checked runner and suite; the [tool index](README.md) routes other tasks.

<a id="sprint-460"></a>

## Sprint 460 and Manta 720

Follow the [build and check procedure](../../research/rc-speedboat/README.md). Run `test_boat_dynamics.gd` for heel, displacement, heave, propulsion, bank friction, damaged controls and backend parity. Run `test_boat_activity.gd` for neutral arming, charge, normal and slow replay, wake lifetime, course scoring, sustained float contact, wear and righting. Verify a native comparison actually selected the extension. Compare both three-lap inputs before and after course changes. Run [God Test](../../tools/godtest/README.md#sprint-460) for rendered behavior and camera coverage.

For Manta 720, run `test_manta_drive.gd` for electrical losses, clutch engagement, fuel use and cooling. Run `test_manta_activity.gd` for mass changes, depletion, impact, replay and hull parity. Use `test_boat_home.gd` to verify supply choices from the Hangar. Compare the [matched oval runs](../research/rc-speedboat/audit.md#manta-propulsion-and-endurance) with the same water and supply options.

## Flight-test battery

The [flight-test card](../../research/flight-test/README.md) exercises fixed-wing session behavior and reports pilot validity and aircraft response. For fixed-wing tuning, first preserve an `.orfl` baseline and verify exact replay under the [flight logging workflow](#flight-log-and-replay). The card supplies complementary evidence; changes to input conditioning also need the affected controller and live-flight checks below.

To understand one aircraft or compare the fleet in plain language, run a [benchmark plan](../../research/flight-test/README.md#benchmarks-understand-an-aircraft) with `python3 research/flight-test/bench.py`. Its report is a reading of the same card.

Freeze the baseline source and engine before editing. Use a separate full source checkout for the candidate, starting from the same snapshot, then change one owning source and regenerate its outputs there. Preserve the app, adjacent assets, card/runner files, configuration and identity of both snapshots. A detached checkout at `HEAD` does not include uncommitted changes unless they are deliberately copied into it. Import each app copy before running Godot. The [FT-04 record](../research/flight-test/FT-04/README.md) explains why comparisons on a moving shared tree can attribute unrelated changes to the candidate.

From the frozen baseline checkout, use the same card runner and engine for both flights. Replace the two placeholders and use fresh output paths:

```bash
FT_GODOT="$(app/get-godot.sh)"
FT_AIRCRAFT='replace-with-catalog-id'
FT_CANDIDATE='/absolute/path/to/candidate-checkout'
FT_TESTS=trim_sweep,stall_power_off,vmax,roll_rate
python3 research/flight-test/run.py --godot "$FT_GODOT" --out tmp/ft-base \
  --aircraft "$FT_AIRCRAFT" --only "$FT_TESTS"
python3 research/flight-test/run.py --godot "$FT_GODOT" --out tmp/ft-candidate \
  --aircraft "$FT_AIRCRAFT" --only "$FT_TESTS" --app "$FT_CANDIDATE/app"
python3 research/flight-test/compare.py tmp/ft-base tmp/ft-candidate --out tmp/ft-compare.md
```

Discover aircraft through the card's `--list` command in the [card guide](../../research/flight-test/README.md#standard-workflow), not a copied catalog. The runner rejects unknown `--only` names and incomplete profiles. Check the observed stage backend and accepted tick counts in `profile.json`. The default is reference. Use `--physics-backend native` for installed C++ stage coverage. Speed-dependent tests need the trim, stall and maximum-speed tests in the same selection. Inspect each test's `valid` result and explain every comparison change; an invalid pilot or an unchanged model prediction is not a realism verdict. Use matching aircraft and test selections, and `--shared-tests` only when intentionally comparing common tests.

For a data-only experiment, generate the candidate in its source checkout, then keep both runs on the same frozen `--app` and add `--data /absolute/path/to/generated.json` to the candidate command. Select one explicit aircraft; the actual loaded model ID must match. This avoids a second app import while keeping its adjacent installations and assets fixed. An unchanged `--data` control should compare with zero metric changes. The runner requires new or empty output folders and distinct aircraft IDs; it records the loaded input byte hash and refuses a disagreement with the file after the run.

The runner records its own checkout's Git identity and the selected aircraft-data hash; `--app` records the candidate path, not a complete candidate checkout identity. Record the candidate commit, dirty paths and relevant generator/data/model hashes separately. Direct session tests use the reference backend by default; they do not prove the application's backend selection or attached observer performance. See the [native selection contract](../../research/native-kernel/README.md#normal-flight-backend-selection).

## Aircraft data and generators

Find the aircraft's owning source and generator in the [ownership registry](../TRACKS.md) and [aircraft authoring contract](../AIRCRAFT_CONTRACT.md#add-an-aircraft-using-supported-laws). Change source inputs and regenerate; never hand-edit generated aircraft geometry or physics data. Some files combine authored fields with generated sections: for example, [GP-07](../research/ground-physics/GP-07/README.md) owns the Stik's generated hull fields. Follow the owner for the field being changed rather than treating the entire JSON as hand-authored.

Check baseline freshness before changing a generator, follow its dependency order, run its supported `--check`, then load the generated result through the production validator. Refresh affected variants, model manifests, Workshop descriptors and presentation bindings through their own generators. The [full regeneration order](../../.agents/skills/openrc-vehicles/references/registration.md#2-generate-in-this-order) lists every shared file that depends on aircraft data, and each aircraft guide owns its own commands; preserve their byte and line-ending rules. A reproducible generator does not establish that its physical inputs are measured.

## Flight log and replay

The fixed-wing [flight-log manual](../FLIGHT-LOGGING.md) owns recording, export, exact replay, candidate replay and plotting. Preserve the baseline `.orfl`, verify its complete exact replay, and compare one compatible candidate on the same tick and post-conditioning command tape where supported. Retain markers, source/configuration and solver identities, CSV and reports. Interpret `complete` and `solver_changed` under the manual's acceptance rules: an aircraft-only comparison requires `solver_changed=false`; a deliberate solver/backend experiment declares that change. The current fixed-wing candidate runner selects reference, so replaying a native baseline as a candidate does not isolate an aircraft-only change. When using that runner for an aircraft-only comparison, record and exactly verify a separate explicit-reference baseline; keep native production-flight evidence separately identified. Candidate runs and recovered prefixes are not exact equivalence or physical validation.

The declared servo-interval law supports exact replay in its admitted domain but refuses candidate replay. For it or another unsupported candidate route, use the owning law's controlled comparisons and focused checks, retaining the baseline and reporting the replay limitation. Do not claim those checks are an equivalent candidate replay or weaken admission to run one.

Fixed-wing candidate replay does not rerun the device, calibration, mapping, rates or expo pipeline, re-trim the aircraft or model pilot adaptation. Test changes to those boundaries through the [controller checks](shared.md#local-impact-examples) and controlled live-flight/device observations as applicable; use a new recording when the effective commands change. Other vehicle families retain their own recording/replay contracts. For supported production handling and performance investigations, confirm the actual [native backend](../../AGENTS.md#native-development); reference-only cards and replay remain useful evidence for their declared scope.

For an editor/source recording use the matching engine and backend. A packaged recording must use its matching verified executable for replay/export; see the [package identity rules](../FLIGHT-LOGGING.md#quick-start). The CLI chooses an OS-specific pinned engine unless `--godot` or `GODOT` is supplied.

## Golden flights

Check existing physics goldens with the [checked runner](shared.md#one-godot-script):

```bash
python3 tools/godot/run_checked.py --timeout 300 -- "$(app/get-godot.sh)" \
  --headless --path app --script res://tests/test_golden.gd
```

A physics change may alter recorded trajectories. Re-record with `res://tests/record_golden.gd` only for an intentional, explained change; do not overwrite goldens to conceal an unexplained failure. Keep the baseline and comparison evidence with the owning track.

## Headless trace checks

Use the matching trace validator and supply the requested duration, so a truncated run cannot pass solely on valid rows. Replace `3.0` with the actual requested seconds:

```bash
python3 app/tests/check_trimmed_flight.py tmp/trace.csv --duration 3.0
python3 app/tests/check_wind_trace.py tmp/wind.csv --duration 3.0
python3 app/tests/check_atmosphere_trace.py tmp/atmosphere.csv --duration 3.0
```

For atmosphere v11 standard-column traces, add `--column` only for the calm preset (zero wind, gust and turbulence). Without it, the atmosphere validator uses the custom-atmosphere v6/v10 path. See [launch flags](shared.md#launch-flags), [wind recording](../WIND-ATMOSPHERE-REFERENCE.md) and [trace integrity](../research/trace-integrity/C7-R2/README.md).

## Numerical change checks

Select these checks when changing the relevant law, integrator, event policy or state boundary; they are not an extra suite for unrelated edits. Use existing tests and the [verification scope](shared.md#verification-scope).

- **Independent expectations:** use an applicable analytic solution, conservation balance, symmetry or independent reference alongside any relevant replay evidence. State the assumptions: prescribed external work and dissipation can invalidate a conservation assertion. [Integrator cases](../../app/tests/test_integrator.gd) and [law properties](../../app/tests/test_sf_law_properties.gd) provide existing examples; reproducing the implementation's formula is not an independent oracle.
- **Refinement:** for numerically sensitive changes, compare a small timestep-refinement series at common simulated times with the same physical initial conditions and input function in an isolated numerical test. Inspect event timing and post-event state separately; a hybrid/contact split does not inherit fourth-order accuracy merely because a component uses RK4. Keep the production tick contract fixed. Start with [event refinement](../../app/tests/test_sf_event_refinement.gd) and the owning law's checks.
- **Event detection:** for a new surface or changed event law, establish the supported crossing behavior and test relevant fast excursions, multiple crossings and grazing cases. Equal signs at sampled points do not prove there was no intervening event. The current [resource-event tests](../../app/tests/test_resource_event_step.gd) record this sampling limit; define the supported domain or a justified detection method before claiming coverage. Do not silently change the global tick policy or loosen event acceptance to make a case pass.
- **Parallel work:** if state-affecting evaluation is parallelized, define reduction and event order independently of worker completion order. Compare accepted states/events from the same checkpoint and input tape across the worker counts for which equivalence is claimed. Locks and atomics alone do not guarantee reproducible ordering; retain the existing replay/backend acceptance criteria.
- **Random processes:** preserve generator state, relevant algorithm/runtime identity and draw schedule for physics-affecting randomness; a seed alone cannot restore a sequence midway. Check checkpoint continuation and rejection rollback. Keep wind's specific contracts in the [wind reference](../WIND-ATMOSPHERE-REFERENCE.md); do not infer cross-version RNG equivalence.
- **Inputs and interventions:** define the accepted tick boundary and ordering for new physics-affecting commands. Record the effective input/events required for replay, and verify replay does not read a live device. Where frame dispatch is involved, exercise zero, one and multiple physics ticks per rendered frame. The [flight-log contract](../FLIGHT-LOGGING.md) owns recorded commands and interventions; a bridge command's frame timing is not an exact input tape.

The [practice review](../research/development-practices-2026-11-19.md#simulation-and-numerical-development) records the primary numerical sources, project-specific inferences and reasons for these conditional checks. No single property test or exact replay establishes physical validation.

## Benches and probes

Run benchmarks on a quiet target host with frozen sources and recorded conditions. A headless session or component probe does not establish complete-application cost or display performance; include accepted-tick observers and actual rendering for those claims. [Performance tools](../../research/performance/README.md) and the [native backend guide](../../research/native-kernel/README.md#normal-flight-backend-selection) own workload and backend selection.

| Task | Tool / limit |
| --- | --- |
| Reference session cost | Run `app/tests/bench_physics.gd` through the [checked runner](shared.md#one-godot-script). It reports best-of-three session timings without product observers, and an unknown `--aircraft` ID silently selects the default; check the ID against the catalog before running it. It is not a Gate P percentile or whole-app benchmark. |
| Other physics and full-app timings | [Session performance tools](../../research/performance/README.md), including complete callback and observer workloads. |
| Parameter sensitivity | `research/sensitivity/sensitivity.gd`; [sensitivity evidence](../research/README.md#flight-model-and-simulation). |
| Part-throttle thrust and neutral points | [Power-climb tools](../../research/flight-dynamics/power-climb/README.md). |
| Modal dashboard | `research/validation/dashboard.py --check`; it recomputes against the current source and engine. A stale or platform-incompatible snapshot is not a physical failure; see [validation tools](../../research/validation/README.md). |
| Workshop experiment runner | [Aircraft Workshop tools](../TOOLS.md#aircraft-workshop) for static, tape and sweep analysis. |

### Spatial wind workload verification and timing

Use `app/tests/bench_spatial_wind.gd` through the checked runner. Its provider-only and full-session workloads answer different questions. Replace the aircraft placeholder and use a fresh output path:

```bash
python3 tools/godot/run_checked.py --timeout 600 -- "$(app/get-godot.sh)" \
  --headless --path app --script res://tests/bench_spatial_wind.gd -- \
  --full-session --verify-only --aircraft=replace-with-catalog-id \
  --case=spatial-v5-gusts-thermals-24 --output=tmp/wind-verify-new.json
```

The gust, thermal and combined cases accept 8, 24 or 64 as their final mode count. Repeat `--case` to run several workloads in the same report.

`--verify-only` exercises workload and query-coverage checks without timing. For timing, omit it and run paired measurements on a controlled host. The report's median/p95 are batch means, not per-tick latency percentiles; headless timing does not qualify the 1080p presentation path. [Workloads, identities and limits](../WIND-ATMOSPHERE-REFERENCE.md#evidence-wind-implementation-m5-w05d-r5).

## Aircraft conformance and unchanged behavior

Capture a baseline before a behavior-preserving edit and write each report to a fresh directory: `conformance.py` overwrites existing output files. Use the same engine, platform and verifier source for the before/after comparison.

```bash
python3 research/aircraft-standardization/conformance.py --godot "$(app/get-godot.sh)" \
  --out tmp/aircraft-contract-before
# Apply the intended edit and regenerate its outputs before collecting the after report.
python3 research/aircraft-standardization/conformance.py --godot "$(app/get-godot.sh)" \
  --out tmp/aircraft-contract-after \
  --baseline tmp/aircraft-contract-before/fleet.json \
  --contact-baseline tmp/aircraft-contract-before/contacts.json
```

In the after `verification.json`, require `ok`, `flight_comparison.complete_fleet`, `flight_comparison.baseline_complete`, both `exact_baseline_match` fields, and no source drift. The verifier checks the declared catalog cases and replay/contact fixtures; equality covers only those runs on that engine and platform. V1 reports are not v2 baselines. `--parse-all` adds the parse pass; `--package` checks exported resources; `--models-only` omits flight/contact evidence. The [aircraft contract](../AIRCRAFT_CONTRACT.md) owns admission and [AS-07/14-R1](../research/aircraft-standardization/AS-06-14/README.md#shared-flight-admission-as-0714-r1-2026-10-26) describes coverage.

## Track verifiers

Use the pinned engine, checked runner for Godot scripts, isolated profiles and fresh output directories. Verification establishes the stated software property, not physical fidelity.

| Area | Entrypoint / authoritative contract |
| --- | --- |
| Aircraft authoring | [Conformance workflow](#aircraft-conformance-and-unchanged-behavior); [aircraft contract](../AIRCRAFT_CONTRACT.md). |
| Natural Random | `python3 research/natural-random/verify.py --godot <engine> --out <fresh-dir>`; [evidence](../research/natural-random/README.md). |
| Glow 2T/4T | `python3 research/glow-engines/verify_integration.py --godot <engine> --out <fresh-dir> --parse-all`; [glow guide](../GLOW-ENGINES.md). |
| Helicopter | `python3 research/helicopter/verify_kernels.py --godot <engine> --out <fresh-dir>`; [session and limits](../HELICOPTER.md). |
| Ground vehicle | [Runtime and experiments](../../research/rc-monster-truck/README.md); [native builder and parity](../../research/rc-monster-truck/native/README.md). |
| Electric coupling | [EL2a-P1](../../research/propulsion/el2a-p1/README.md), [EL2a-P2](../../research/propulsion/el2a-p2/README.md); reference solvers use their pinned Python dependencies. |
| Crash-hull coverage | [GP-07 tools and generator](../../research/ground-physics/gp07/README.md); dump the built model with the checked runner, then run the coverage sweep. |
| Taildragger and nose-over | [E5a](../../research/ground-contact/e5a/README.md), [E5b](../../research/ground-contact/e5b/README.md); mutation runs use disposable copies. |
| Long-circuit sensitivity | [E4b tool](../../research/landing/e4b/README.md), [limits](../research/ground-contact/E4b/README.md); completion does not mean every perturbation passed. |
| Radio calibration | `python3 research/input/d6b-r2/verify.py --out <fresh-dir>`; [contract](../research/radio-input/D6b-R2/README.md). |

The [research index](../research/README.md) maps dated evidence; the [research tool map](../../research/README.md) pairs experiment folders with their reports.
