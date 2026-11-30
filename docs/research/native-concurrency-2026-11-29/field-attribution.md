# Nested Windows field attribution — 30 November 2026

This record continues the [startup diagnostic](startup-revalidation.md) and updates the single [native concurrency plan](../../plans/native-concurrency.md). It asks which work owns a real public `FlightSession.set_field` on the already-qualified Windows source editor. It does not introduce a scheduler or change the simulator.

**Result:** all three matched blocks nominate repeated native preparation. Three actual refreshes take **87.175–89.826 ms, 92.6–92.9%** of the profiled public field call. Their nested mirrored-source scan takes **78.298–80.787 ms, 83.0–83.6%** of that same public parent. Field table loading, wheel/airframe construction and registry installation together take only **0.576–0.612 ms**. These measurements rule out a prepared-field cache for this fixture. Repeated preparation is a conditional source-editor target; the later scope correction below prevents applying its scan cost to exported packages.

The [first and only CI attempt](https://github.com/bultodepapas/OpenRCsimulator/actions/runs/46416702156), job [141841118482](https://github.com/bultodepapas/OpenRCsimulator/actions/runs/46416702156/job/141841118482), passed on 30 November. It completed nine processes, 18 cold/warm entries and 144 actual native-integrated answers with zero faults. This is an accepted baseline attribution. **No runtime optimization or user-visible speedup was tested.**

## Current-main scope correction

Final head `966793df` retains the same admission branch but changes two of the old 138 mirrored inputs and adds four, for 142 current sources. These timings/qualification remain historical. [Final source and qualification review](../native-opportunities-2026-11-30/main-refresh.md).

The [later d220 source review](../native-opportunities-2026-11-30/README.md#4-reinterpreting-the-existing-windows-evidence) confirms that `NativeStage._mirrored_source_error` handles `template_release` before the loose-file `_source_error` loop. Windows/Linux exported runtime uses the memoized `NativePackage.identity` path; macOS has its separate live guard. The approximately 80 ms measured here is therefore **source-editor-only evidence**, absent from Windows/Linux release packages. Its three-refresh attribution remains valid for this fixture. Any coalescing experiment below is conditional on a demonstrated affected source-editor route or separately measured package owner; it is not the default packaged-player priority. Cold package inspection, repeated cached-result duplication and ordinary prepare/install work are separate unmeasured opportunities. Preserve every guard.

### Measured matched controls

Times below are milliseconds for the same warm public call in each independently launched process. Each accumulated profile contains 4,732 complete rows, 130 active signatures with the same counts across captures, and no unrelated setup/reset/tick in scope.

| Block | Plain public wall | Debugger public wall | Profile public wall | Profile function total | Profile activation | Profile deactivation/dump |
| --- | ---: | ---: | ---: | ---: | ---: | ---: |
| 1 | 91.579 | 93.823 | 95.310 | 95.296 | 1.037 | 130.988 |
| 2 | 92.571 | 93.779 | 94.196 | 94.182 | 1.009 | 118.912 |
| 3 | 91.037 | 94.489 | 96.704 | 96.690 | 1.016 | 119.345 |

Debugger-versus-plain changes are 2.45%, 1.30% and 3.79%; profile-versus-debugger changes are 1.58%, 0.44% and 2.34%. Every pair passes its preregistered band. Each public profile total is 14 microseconds below the direct wall, within its agreement band. The timing attribution passes in all three blocks; this does not mean instrumentation is free. The expensive synchronous dump is outside the public call and inside the charged parent. Full warm numeric startup totals are plain 459.902/474.367/460.815 ms, debugger 488.930/484.693/491.896 ms and profile 617.253/613.427/606.940 ms. Those unequal observation costs must not become a purported loading improvement.

### Disjoint owners and nested explanation

| Source-disjoint group | Block 1, ms | Block 2, ms | Block 3, ms |
| --- | ---: | ---: | ---: |
| Table load including validation | 0.429 | 0.360 | 0.384 |
| Wheel build including its registry validation | 0.096 | 0.125 | 0.095 |
| Airframe build | 0.010 | 0.013 | 0.011 |
| Support-registry installation | 0.077 | 0.078 | 0.090 |
| **Three native refreshes combined** | **88.370** | **87.175** | **89.826** |
| Remaining public field work | 6.314 | 6.431 | 6.284 |
| **Public function total** | **95.296** | **94.182** | **96.690** |

Within those refreshes, the three `_source_error` calls total 79.138/78.298/80.787 ms. The three `NativeConfiguration.prepare` calls total 4.942/4.764/4.836 ms. These are **nested explanations, not additional disjoint costs**. All three captures show three native prepares, installs and context setups, with zero first library admissions. In this successful code path, three scans of the qualified receipt's 138 source/data entries imply **414 path/digest comparisons per field call**. That inferred count is neither a measured physical-read count nor a claim that SHA-256 arithmetic alone takes those milliseconds.

The residual includes one actual hull rebuild, 5.406/5.471/5.379 ms. After that rebuild, only 0.908/0.960/0.905 ms remains for the field copy and all remaining field/property bookkeeping. The two registry preparations together take 0.136/0.149/0.149 ms, already included in their owning disjoint groups. This closes the proposed registry/copy/cache discriminator for the stock fixture: there is no material allocation case here. A different large/imported field needs its own evidence.

The new host reports four logical processors, AMD64 Family 25 Model 17 Stepping 1, image `win25-vs2026` version `20261123.321.1`. The previous startup run reported Model 1. Its 115.885 ms warm field median and this run's approximately 91–97 ms field observations are **not a paired speedup comparison**. The application and native binary did not change. No physical-core entitlement or CPU-time decomposition is established.


## What changed in the source understanding

The earlier probe observed the helper before and after each public configuration operation. That correctly verified the final owner, but it could not count replacements inside a call. On the successful Windows route, one field installation makes **three** calls to `_refresh_stage_backend`:

1. The wheel property setter installs the new wheel surface array, then refreshes against the intermediate configuration.
2. The airframe property setter detaches the new array, prepares its hull, then refreshes again.
3. The outer field setter installs the support registry and field ID, deep-copies the field and marks it installed, then requests its final refresh.

See the pinned [surface properties](https://github.com/bultodepapas/OpenRCsimulator/blob/259165077f0dce8a392601b1240e541b93119d9d/app/sim/flight_session.gd#L1465-L1496), [public field setter](https://github.com/bultodepapas/OpenRCsimulator/blob/259165077f0dce8a392601b1240e541b93119d9d/app/sim/flight_session.gd#L2059-L2094) and [backend lifecycle](https://github.com/bultodepapas/OpenRCsimulator/blob/259165077f0dce8a392601b1240e541b93119d9d/app/sim/flight_session.gd#L793-L844). Source establishes the expected call path; the scoped runtime profile supplies actual counts and elapsed times.

```mermaid
flowchart TD
    F["Public field installation"] --> W["1. Wheel setter"]
    F --> A["2. Airframe setter and hull"]
    F --> D["3. Registry, field copy, final refresh"]
    W --> R["Refresh backend"]
    A --> R
    D --> R
    R --> S["Session preparation"]
    S --> P["Prepare native candidate"]
    S --> I["Install callbacks and tick context"]
    P --> H["Check mirrored source"]
    P --> C["Prepare configuration"]
```

This is a call graph. The three numbered owners execute serially in one synchronous public call. The refresh node represents three invocations, and source validation is nested inside preparation. Adding all displayed function times would count the same time repeatedly.

There is also duplicated support preparation: [`GroundSurfaces.build`](https://github.com/bultodepapas/OpenRCsimulator/blob/259165077f0dce8a392601b1240e541b93119d9d/app/physics/ground_surfaces.gd#L76-L108) prepares a registry and retains only its successful validation; [`Environment.install_ground_registry`](https://github.com/bultodepapas/OpenRCsimulator/blob/259165077f0dce8a392601b1240e541b93119d9d/app/sim/environment.gd#L123-L143) prepares it again. Stock Club has three authored surface rectangles plus the outside row. This is a separate small-work hypothesis, not evidence for a new cache. Terrain validation and the collision world already have their own caches.

## Measurement design

Main remains `259165077f0dce8a392601b1240e541b93119d9d`. Experiment `40758c760bf5c861e9a5d47d42ac56b65739b105` adds five research/workflow files on `experiment/concurrency-roi-2026-11-29`. The app, assets, native source and official installer remain byte-identical to the previously qualified inputs. Godot is 4.8-beta2, `cafc17a192acf67903910a68aeb3c076c0907a4b`; native input is original artifact `15304254530`, run `46246716129`, including its ordinary/mutant binaries and all 19 oracle receipts. The unchanged installer must validate those inputs and reproduce their identities.

The experiment uses the original exact production session, stock Ugly Stik and Club, the default friction table, an empty automatic RC track and the same eight-tick runway tape. The staged trim worker has finished and first native library admission has already succeeded before the field window. Each independent process executes a cold prime and a new warm session. The warm public field call is the primary endpoint. The native extension and every application script remain unchanged; the research caller directly invokes the public method.

| Block | First process | Second process | Third process |
| --- | --- | --- | --- |
| 1 | Plain | Debugger | Profile |
| 2 | Debugger | Profile | Plain |
| 3 | Profile | Plain | Debugger |

Plain uses the headless editor without `-d`. Debugger enables the local debugger with profiling off. Profile uses the same debugger flags and enables the `scripts` profiler only around the warm field call. One already-entered GDScript wrapper spans activation and deactivation without returning or yielding while profiling is active. Automatic `--profiling` is absent. The pinned [local debugger](https://github.com/godotengine/godot/blob/cafc17a192acf67903910a68aeb3c076c0907a4b/core/debugger/local_debugger.cpp#L50-L111) synchronously dumps the accumulated table when disabled; [GDScript profiling](https://github.com/godotengine/godot/blob/cafc17a192acf67903910a68aeb3c076c0907a4b/modules/gdscript/gdscript.cpp#L2327-L2403) reports all loaded functions, including zero-call rows.

Record the actual public wall, activation, deactivation including the complete dump, the charged enclosing window, the field interval including witnesses and the full numeric startup parent. Profiler output cost stays charged to that parent. These arms differ in observation, not in useful application work; their totals are not an optimization comparison.

Before seeing results, the reducer fixed these screening rules:

- Within each block, debugger versus plain and profile versus debugger field-wall differences must each be within the larger of 15 ms or 15% of that pair's control.
- The public function's profiler total must agree with the direct public-call stopwatch within the larger of 1 ms or 2%. All function times/counts must be sane; known inclusive children and disjoint siblings must fit their actual parent within 10 microseconds of print rounding.
- Compare only table load, wheel build, airframe build, registry installation and the aggregate three-refresh total as disjoint groups. Keep the remaining field work as a residual. Nominate a named group only if it leads, takes at least 25 ms and at least half its parent in at least two individually valid blocks.
- Keep every active script signature/count and require the same roster across the three profiles. A partial table, extra profile window, unexpected first library load/reset/tick, lost worker ownership, or wrong native/correctness witness invalidates the result. Failed timing controls prohibit attribution for that block; qualified counts can still describe its executed structure.

The profiler accumulates per function, not per caller. It cannot split the three individual refresh durations. Native-call profiling remains disabled by this local debugger; self time includes untracked built-in/native operations. A source-check interval includes filesystem service, cached reads, digest work and loop/check overhead. It is not pure hash arithmetic, physical I/O time or an OS CPU sample. The public setter's own time also includes bookkeeping and the deep field copy; their separate primitive costs are unresolved.

## Correctness and scope

An immediate witness checks the field before lake/track/reset can replace the helper again. It requires the actual qualified native owner installed in the stage, tick zero, successful flags/errors, byte-equal field data with distinct top-level and surfaces containers, independently derived wheel/airframe bytes and provenance IDs, and a hull matching both loaded aircraft points and the new airframe surface table. It does not separately mutate every nested object to test alias isolation. The full typed field, registry, hull and backend identity dictionary are retained; the bound native object is verified separately. Every entry must also match the original complete typed flight/world bytes, committed reset, cache transitions, eight actual native integrator answers without faults and clean teardown.

The stock wheel table is 192 bytes, SHA-256 `2b9c5d3ed71af81c29e92168d6953341459b0268e6f56ae6a65c32778857bcc0`; airframe is 160 bytes, `c1aae85f154158c494e797fd70bffb73d0e7a156139de3dfd36789c986ca9458`. The independent verifier derived these from the authored field and friction coefficients, rather than calling the production builder. Full flight boundaries retain the earlier SHA-256 `19e39810d6ac0fbbd53cf64d3301caf83553d6256914acd17084e09e75143dde`; the world retains `ca6a0af1dc1603e0e99c46e1dd3dd12c1f9e079c63dfca2a4c97cfbae18a0e77`.

The environment is hosted Windows 2025, imported source editor, headless display, Dummy audio and detached numeric sessions. The immediate field witness is 61,096 bytes, SHA-256 `d888b4ea22d97f178da3fde02c026cff9a6aa479a2ea536fda1623fabde19689`; all 18 entries match it. The independent verifier decoded the Variant payload and independently derived all 78 hull coordinates exactly, in addition to the field surfaces and support provenance. It has no rendered frame, input-to-photon, physical GPU, thermal, normal-audio or exported-package qualification. Cold means a new process after whole-project import and earlier checks, not cold storage. Three balanced blocks are a diagnostic screen, not an improvement confidence interval or a frame p99. No macOS or Linux performance result is implied.

## Conditional next experiment

This design is retained for an actual affected source-editor route, or a separately attributed package preparation cost. It is no longer the unconditional next runtime allocation. See the scope correction above and the current plan.

This experiment determines where to look; it does not prove two preparations removable. Refresh dominates this fixture. First test that the same owner contributes materially to the normal rendered Windows contact-stage spike, with `scene_trim`, a 350 ms prefetch delay, explicitly immediate Fly (`dwell=0`), normal audio and complete Home/Fly/reset/exit observations. A settled-dwell arm is a separate overlap diagnostic. A source-editor guard can have a different package path. Preserve the independent physical M1 pixel/GPU ticket.

If that attribution holds, the narrow candidate is one **fully validated final preparation** on an explicitly eligible first field installation. Share the private wheel/airframe mutation bodies with their public property setters. A call-local option may defer just the two refresh requests inside the eligible successful field operation; keep wheel ownership, airframe detachment, actual hull rebuilding, support provenance and field copy. Public direct property writes continue to refresh immediately. Keep the final existing prepare/install/context boundary, including its failure/fallback semantics. Do not cache source admission by path/mtime or weaken any qualification check.

An off-tree tick-zero session is not established to be private or unobservable. [`Main`](https://github.com/bultodepapas/OpenRCsimulator/blob/259165077f0dce8a392601b1240e541b93119d9d/app/main.gd#L1014-L1109) publishes `Main.session` and can connect FPV observers before field installation; scene-tree insertion and the loading hold occur [later](https://github.com/bultodepapas/OpenRCsimulator/blob/259165077f0dce8a392601b1240e541b93119d9d/app/main.gd#L1185-L1213). The stock successful call contains no yield, accepted tick, reset or emitted success signal, and its intervening hull/registry work does not need an intermediate helper. Intermediate prepares still revoke/rebind callbacks, freeze data and populate context/caches. The candidate needs an explicit proof that no supported simulation, observer or error consumer sees or relies on the discarded intermediate configurations during this synchronous call on its admitted route. Otherwise retain their order.

| Candidate requirement | Falsification or limit |
| --- | --- |
| Admit only the demonstrated already-native, first-install, detached tick-zero stock Windows route; prove the observation boundary | Tick zero or off-tree alone is insufficient. Existing fields, custom tables/providers, live/held replacements and other platforms stay on existing behavior unless separately qualified. |
| Preserve valid-field and native-admission outcomes independently | A valid field can return true while final native preparation refuses and falls back. Main currently does not consume the bool; the diagnostic does. Never turn final native refusal into a different public field contract. |
| Keep public writes and refused branches intact | Invalid first install clears arrays via setters; invalid replacement preserves installed state. Cover reentry, pending weather/shaft policy, direct surface writes, exact source drift after admission, final prepare failure and old callback lifetime. |
| Compare immediate and delayed effects | Full typed field, registry and hull before subsequent setters; actual bound native owner; unchanged reset/checkpoint/event/refusal behavior; subsequent native answers, first accepted input/tick, cleanup and no outstanding objects/workers. |
| Build a legitimately qualified candidate | `FlightSession` is mirrored. Rebuild ordinary and mutant Windows native artifacts and satisfy all 19 gates (18 expected passes and one caught mutant with its expected fail verdict), plus existing installed native stage/session/replay/helicopter controls using the unchanged installer. |
| Use one qualified identity for exact A/B | The rebuilt DLL identity may differ from history and is embedded in checkpoint/configuration data. Exercise legacy and opt-in candidate in the same qualified research checkout/binary and prove both branches. Do not strip identities to claim complete byte equality. |
| Evaluate the actual complete affected interval | Compare normal field/contact and full ready/first-use/exit spans, memory and input/audio/frame tails. At least 5% beyond paired variation in the complete affected workload, or remove the named reproducible hitch with adjacent gates passing. A two-thirds saving is not established by three calls. |

The smallest implementation is estimated at 0.5–2 engineering days after the route's ownership contract is established, followed by the existing platform/user-flow qualification. That is an estimate. The prior exact-main Windows native qualification job took 20m40s, including roughly ten minutes of full import, both builds, the gates and installed native checks; it is evidence of one historical CI cost, not a promised duration. A global refresh-suspension flag, toggling requested backend to avoid work, bypassing reset guards, or raw assignments that duplicate hull/guard logic would broaden the failure surface unnecessarily.

Duplicated registry work is small in this fixture, so stop that candidate. The non-hull residual is below one millisecond, so stop measuring the field copy as a separate primitive for this allocation. Continue with an owner that matters on the complete route. A custom pool, native work stealing, cross-process field installation and a broad source-hash cache have no evidence-based allocation from this experiment.

## Reproduction and independent review

The [evidence directory](../../../research/native-concurrency-2026-11-29/field-ci-evidence/README.md) retains the original 61-member result ZIP (artifact `15378202146`, 863,759 bytes, SHA-256 `617ecef4995860a79f05fcc1a4c6b5f94c5b761a5bd9d062868fa3ceead4bdca`), exact manifest and raw JSON, generated research driver, complete original reduction, member hashes, decoded job log and execution receipt. The lead reran the frozen strict reducer against the original bytes and reproduced the CI JSON object exactly.

The source ZIP has 27 members: five new harness/workflow files, five old fixture files, sixteen measured application/data inputs and `.gitattributes`. It preserves both JSON inputs' explicit CRLF checkout bytes. The reducer verifies those bytes, not merely Git blob text. The independent verifier checked the source archive separately, including the two checkout transformations. It also used a separate raw-profile parser and typed Variant decoder for this run; it did not rely on the generated reduction to obtain the timings.

All twelve checked executions have zero engine errors and successful exits. Import retained eight asset/material warnings; each of the six debugger-attached processes retained 404 compiler warnings, all before the profile marker in the profiled arms. They are not dropped from the archives and none contaminates the scoped function table. No warning-clean claim is made.

The pre-execution adversarial review rejected an initially accepted impossible nested duration (a 900-second source scan beneath a 115-millisecond field call), a stale hull witness and an incomplete source-hash roster. The published freeze fixes those issues and checks all active/inactive rows, nested and sibling durations, exact source rosters and immediate hull semantics. The final [independent audit](../../../research/native-concurrency-2026-11-29/field-ci-evidence/independent-review.json) records the executed checks and disproofs. Its disposition and this record promote attribution and the next focused evidence ticket, not an optimization or cross-platform benefit.
