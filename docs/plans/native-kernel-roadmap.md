# Native kernel work and qualification

The [project roadmap](../../ROADMAP.md) sets priority across tracks; this plan orders work inside NK. NK owns the aircraft C++ kernel, its GDScript adapters and their qualification. Simulation, configuration, audio and rendering owners review changes at their boundaries. The [backend policy](../STACK.md#native-backend-policy) defines runtime ownership. The [native guide](../../research/native-kernel/README.md) owns build commands, supported routes and receipts.

## Where the cost is

Read this before proposing a port. Each figure keeps the scope of its linked record.

- **The laws are already cheap.** Before NK-6a, the native stage's four evaluations took about 40 µs of a 495 µs headless Corsair tick ([NK-6a](../research/native-kernel/NK-6a/README.md#why)). Headless `Simulation.step` is now 116 µs and the live step 250–255 µs ([NK-6u](../research/native-kernel/NK-6u/README.md#gain)).
- **The live tick is mostly glue.** The live accepted tick, observers included, measured 0.35–0.42 ms on Windows and 0.53–0.66 ms on the M1 ([November 28 tours](../research/god-test/2026-11-28-m1-native-tour.md)). The Intel UHD 630 tour's 3.62–6.76 ms of physics callbacks per frame at 24.7–37.3 FPS is about 0.56–0.69 ms per tick, by arithmetic on a shared host ([December 2 tour](../research/god-test/2026-12-02-megatron-tour.md)). Boundary crossings, the GDScript transaction and `stepped` observers outweigh stage arithmetic several times over.
- **Native code is a quarter to a third of a headless tick.** The first [NK-10 rows](../research/native-kernel/NK-10/README.md#first-rows) on the Windows workstation put all kernel time at 23–36% of a 117–251 µs tick and the integration itself at 10–23%. The two per-tick guards take 14–18 µs in the kernel, and `integrate_tick` spends more time in the GDScript it calls back than in its own code in six of seven rows.
- **One hook per consumer no longer pays.** NK-6x, NK-6y, NK-7n, NK-7o and NK-5h-R2 were each estimated at 0.9–2.4 ms per second of flight ([historical ranking](https://github.com/bultodepapas/OpenRCsimulator/blob/6bd7e8111a307266a3c59167bda1eaaa5abecff9/docs/plans/native-kernel-roadmap.md#remaining-work-ranked-by-return-against-effort)). That is the paired-run spread that hid NK-5c, NK-6q and NK-6t.

Consequence: measure the split, remove or decimate work, collapse crossings, and port only what still clears the [admission rule](#admission-rule).

## Targets and stop rule

- **Gate P governs.** The roadmap defines it: at most 500 µs per complete tick at the p95 of 120-tick batch averages on the accepted host, per aircraft and regime, with p50 and individual-tick tails reported separately and the observed backend recorded ([Gate P](../../ROADMAP.md#phase-h--state-contract-and-measured-headroom) · [method](../research/simulation-state/Gate-P/README.md)). NK neither restates nor relaxes it. Gate P is open.
- **NK's evidence for it.** NK-10 reports that statistic for the native backend on the accepted host, covering airborne, powered-ground, active-wake, electrical-event and sustained-hull-contact cases. The M1 and the Windows workstation are added as scoped observations. The tour figures above are medians of live frames; they do not answer Gate P.
- **Stop rule.** When the native backend passes Gate P for every aircraft and regime it names, and no candidate clears admission, NK ports nothing further for performance. Parity, platform and package work continue.
- **Frame.** VQ owns the per-frame script budget. NK reports the per-frame cost of kernel-facing consumers and does not set that budget.

## Admission rule

This rule selects performance batches inside NK. It does not limit native-first development of new work, or a port made for correctness or maintainability, which the [policy](../decisions/native-execution.md#native-acceleration-keeps-the-reference-as-its-specification) prefers without a budget overrun.

Write no C++ for a performance batch until all five hold. A batch that fails rule 4 after implementation is not merged.

1. **Priced.** A [cost-ledger](#nk-10--cost-ledger) row gives its live cost per regime, from exclusive timers on the production path. Profiler rankings, research-adapter timings and synthetic estimates do not qualify ([measurement rules](../learnings/physics.md#measure-the-complete-workload)).
2. **Not removable.** The record rejects each cheaper option in this order: delete the work; run it on change; run it per frame instead of per tick; compute it once and share the result; fold it into an existing crossing. Port last.
3. **Worth it.** Predicted return is at least 2.5 ms per second of flight (about 10 µs per tick, or 40 µs per frame at 60 FPS) in a regime the standard tour or contact flights exercise, or it removes a single-frame cost of at least 2 ms. Smaller items ship only inside a batch that clears this.
4. **Proven.** At least 12 interleaved A/B blocks through the batch's hook on one binary, both orders. The median block delta is at least three times the median absolute deviation and has the same sign in at least 10 blocks. Report each regime, then confirm live on the intended host. The [switch harness](../../research/native-kernel/ledger/README.md#admission-rule-4-switch-ab-harness) applies this rule; on the Windows workstation its null runs resolve 1.0–4.5 µs per tick.
5. **Reached.** The batch publishes the conditions under which it answers. On the tour flights, in its target regime, it serves at least 99% of the calls that meet those conditions. Counters exposed through the debug bridge report answers and each refusal reason. A frequent refusal path delivers nothing.

<a id="remaining-work"></a>

## Remaining work

| Order | ID | Outcome | Replaces or needs |
| --- | --- | --- | --- |
| 1 | NK-9c | Live native tours at verified 1920×1080 on an idle desktop, with landing and contact cases | Roadmap item; feeds NK-10 |
| 1 | [NK-10](#nk-10--cost-ledger) | A measured split of every tick and frame into kernel, crossing, callback, transaction and observer time | Instrument, Windows rows and [uranio rows](../research/native-kernel/NK-10/README.md#linux-host-rows-3-december) exist; the low-end host has none; NK-12 needs rows with cost observations on and a rendered session |
| 1 | [NK-13](#nk-13--kernel-engineering-baseline) | Pinned flags, protected inlining, warnings, sanitizers and allocation rules for the kernel | Flags and inlining pinned and confirmed by Windows and two Linux builds; CI and macOS pending. The other items are sized in an audit and not started, except the allocation counter, in work |
| 2 | [NK-11](#nk-11--one-tick-one-context) | A steady tick with no kernel-to-GDScript re-entry and no rebuilt plans | Absorbs NK-6x, NK-6y and the tick side of NK-5h-R2. Landed on Windows: NK-11d, the guard call, pre-tick answers, `rotor_momentum`, the tick context and the clear marker (on by default since the owner decision of 3 December). In work: the electric and glow plans, guard coverage |
| 2 | [NK-12](#nk-12--one-endpoint-record) | One native evaluation of each published endpoint, read by every consumer | Absorbs NK-7n and NK-7o. [Inventory](../research/native-kernel/NK-12/README.md) written; not priced, not started |
| 3 | [NK-M1](#nk-m1--mac-guard-and-setup) | Mac start guard without per-tick serialization; setup priced against the loading target | DT-MAC owners |
| 3 | [NK-14](#nk-14--exactness-tax) | A measured decision on the cost of left-first scalar arithmetic | Owner decision before any implementation |
| Always | [NK-P](#platform-evidence-still-needed) | Parity on Linux, Windows and macOS for every merged batch | Each batch |

### NK-9c · Live verification

Follow the first recorded Windows/M1 tours with an idle-desktop Windows repeat at verified 1920×1080, plus P-51 and detailed glow low-approach/contact cases outside the standard tour. Mute output without disabling audio processing.

**Done when:** actual native flight and Windows ground-audio/approach answers are recorded with backend, identities, complete timings and matched counter deltas. Expose the glow worker's `native_render_answers` through `GlowAudioPump.stats()` before claiming live NK-7l coverage. [First tours and limits](../research/god-test/2026-11-28-m1-native-tour.md)

### NK-10 · Cost ledger

The instrument exists and has measured its first rows ([record](../research/native-kernel/NK-10/README.md)): the kernel times 63 bound methods on request (`reset_method_stats`, `method_stats`), and the [ledger tool](../../research/native-kernel/ledger/README.md) times 100 GDScript buckets in a disposable copy. Seven headless Windows rows close within 2% of the independent stopwatch. The candidate is qualified on Windows only.

Open work, in order:

1. **Gate P host rows.** Host (the Gate P host first, then the M1 and the Windows workstation) × aircraft (glow Stik, finite-pack electric, Corsair, Avanti) × regime (airborne, rolling, hull contact). Each row gives the Gate P statistic plus p50/p95/p99 of individual ticks, split into kernel self time, callbacks, crossing and marshalling, GDScript transaction, and observers.
2. **Exact callback time (done on Windows).** The pristine probe switches the kernel timers on; the [rows](../research/native-kernel/NK-10/README.md#exact-callbacks) put the GDScript inside `integrate_tick` at 15.5–44.2 µs airborne and 114.0 µs on the Corsair's runway. Open: the timers' own cost, and an eligible-call counter beside each switch's answer counter so rule 5 can be judged.
3. **Frame path.** Collect the rows of the kernel instances the audio, shadow and statistics owners hold, and time each kernel-facing per-frame consumer and each `stepped` observer by connection in a rendered session. Expose the rows through the debug bridge for NK-9c.
4. **M1 rows.** The copy's rebound receipt fails the macOS admission markers; resolve that with the DT-MAC owners without weakening production admission.
5. **Missing regimes.** Hull contact, lake, active wake and electrical events, and rolling for every aircraft.

**Transaction costs are reported, not changed.** `Simulation` keeps commit, publication, checkpoint and rollback. A large bucket there goes to the owner as a decision.

**Done when:** rows for the Gate P host exist for every aircraft and regime above; buckets sum to within 5% of the independently timed tick; timer overhead is measured with timers on and off; frame rows exist for a rendered session. The ledger is re-run after every merged batch.

### NK-11 · One tick, one context

Priced by the first [NK-10 rows](../research/native-kernel/NK-10/README.md#what-the-rows-say), headless on the Windows workstation, per tick: the configuration and weather guards take 13.6–17.8 µs in the kernel; the airborne post-tick contact filter 16.6–35.4 µs; the glow plan 13.4 µs and the electric plan 8.3 µs; `rotor_momentum` 2.7–3.5 µs; the liquid context 8.3–14.4 µs of GDScript for 0.4 µs of kernel work. GDScript figures carry instrument cost and are upper bounds. The owner directed NK-11 to start on these rows (2026-12-03); rows on the Gate P host still have to confirm them, and each step's rule 4 proof is taken on this workstation until then.

A steady airborne tick makes about a dozen GDScript-to-kernel calls. `Simulation.step` asks three validity checks. `FlightSession._kernel_pre_step` runs the weather and configuration guards, `pre_step` and one to three context setters by family. Then comes `integrate_tick` ([dispatch](../../app/sim/simulation.gd) · [entry point](../../research/native-kernel/src/nk_kernel.cpp)). Inside it the kernel reads about eight model properties and calls `rotor_momentum` every tick. It asks `native_glow_step_plan` or `native_electric_step_plan` every tick; each plan mixes flight-constant data with per-tick conditions. It then calls the post-tick filter, which re-enters the kernel through `clear_contact_step` and applies the session's contact bookkeeping.

| Step | Change | Constraint |
| --- | --- | --- |
| NK-11a | Bind at installation: resolve the model's Callables and hold natively the plan parts that the admitted configuration fixes: glow recording surfaces and finish constants, the liquid context base, contact mode bits and the lake threshold. The per-tick conditions cross as scalars in the tick context: the endpoint tick, engine running, failures, RC track, pending weather reset and hook switches. The electric plan's contact pieces depend on the state; the kernel counts them as NK-6u does. This is NK-6x and NK-6y. | First list, per plan field, whether the guarded configuration or the tick decides it. The guard that refuses a changed root also invalidates the binding. Compare mode bits and the lake threshold at their boundaries; change the configuration and verify that the stale answer is refused. |
| NK-11b | Remove the steady tick's re-entries when the installed callback is the session's own, as NK-6u does for substeps. `rotor_momentum` is pure: answer it natively. Evaluate the clear-contact proof inside `integrate_tick` and return it as a marker; the session applies its pending-contact bookkeeping after the call. | The proof's session conditions cross in the tick context. Every other tick calls the reference callback in reference order. Spies must show that `rotor_momentum` has no side effect and that the bookkeeping matches the reference path field for field. Pack supervision stays a callback: it is an ESC law, and porting it is a separate batch under the admission rule. |
| NK-11c | Fold guards, pre-step and context into the integration call. | Blocked twice. The policy assigns pre-step dispatch to `Simulation`, so an owner decision in the [decision record](../decisions/native-execution.md) comes first. And `pre_tick` mutates session state before integration, while a native refusal must still reach the reference with that advanced state; a design must keep this fallback exact. |
| NK-11b, NK-11e and context steps | Landed on Windows as one batch ([record](../research/native-kernel/NK-11/README.md#batch-of-3-december-guard-call-pre-tick-answers-rotor-momentum-tick-context-clear-marker)): both guards in one kernel call, the pre-tick guard's answers asked once, `rotor_momentum` answered natively, the tick context installed in one call with a tick tag and flag bits, and the clear contact proof inside `integrate_tick` behind a switch, on by default since the owner decision of 3 December. | Rule 4 passes for the pre-tick answers (4.0–7.5 µs per tick), `rotor_momentum` (3.0–4.0), the context on the liquid family (5.0–11.0) and the clear marker (7.5–16.25); the guard call saves 0.5–0.8 µs and ships only inside the batch. The clear marker moves a skipped callback's bookkeeping to the start of publication; the owner recorded that reading in the [decision record](../decisions/native-execution.md#native-acceleration-keeps-the-reference-as-its-specification) on 3 December. The sum on one binary, Linux, macOS and CI are open. |
| NK-11d | Size each contact reach proof to the GDScript reject it replaces: the hull radius plus a rotational chord bound for scenery, the height and bank rejects for the lake. Done on Windows: [record](../research/native-kernel/NK-11/README.md#nk-11d--each-contact-reach-proof-sized-to-the-reject-it-stands-in-for); the switch removes 68–71 µs per runway tick on the Corsair and P-51. | The NK-5d box of three reach radii refused next to runway scenery, so every such tick re-ran the reference contact step. The chord bound assumes `acos` and `cos` accuracy that no platform test checks yet. Linux and macOS are not verified. |
| NK-5h-R2 | With the configuration owners, freeze further roots that cannot change during an accepted flight. Replace property watches only where identity proves the same configuration. | Mutation and alias tests reject a changed root before use. Measure guard cost on a production tick. |

The [design inventory](../research/native-kernel/NK-11/README.md) lists each plan field, context argument and guard root with who decides it, and gives the landing order: `rotor_momentum`, one combined guard call, the electric plan, the glow plan, context from the integration call's own arguments, the clear proof, then guard freezing and a write counter after their owner decisions. `rotor_momentum` must refuse the liquid turbine, whose stage decodes no propeller. The clear proof must take the retractable gear's probe reach from the next aux or refuse those ticks.

Rules for every step: returned arrays are fresh and the kernel never retains or rewrites them, because packed buffers alias ([learning](../learnings/physics.md#a-prepared-model-needs-an-explicit-ownership-boundary)). Checkpoint formats, backend identity and exact replay stay unchanged. Compare liquid and glow ticks through resource events and refusal paths. Measure complete ticks, and time each affected aircraft separately.

**Done when:** on steady airborne tour ticks of the glow and liquid aircraft the counters show no kernel-to-GDScript callback on at least 99% of ticks, and the finite-pack electric shows pack supervision only; `test_native_tick_driver.gd` passes with the extended spies and a detected mutation; the ledger delta clears admission rule 4.

### NK-12 · One endpoint record

The [design inventory](../research/native-kernel/NK-12/README.md) lists every endpoint method, consumer, evaluation count and invalidation, ranks the steps and corrects this section where reading the source disagreed ([list](../research/native-kernel/NK-12/README.md#what-the-plan-text-gets-wrong-or-already-has)). The main ones: no NK-10 row prices NK-12, because the endpoint methods run only with `FlightSession.cost_observations_enabled`, which the probe never sets; the mechanical snapshot is GDScript, so recording it is a port; the record has one home, the session's kernel instance; and the next tick's pre-step evaluates `pre_step_air` again on downwash layouts, so the counter below needs that step or an exclusion. Read the bullets below with those corrections.

`stage_endpoint_air`, `stage_endpoint_facts`, `stage_endpoint_torques` and `stage_endpoint_wash` each recompute `pre_step_air` for the same published endpoint, and each consumer passes the state and aux again ([source](../../research/native-kernel/src/nk_kernel.cpp)).

- **Record.** On first request the kernel evaluates, at most once, what the endpoint's state, aux and time alone determine: `pre_step_air`, compressions, wheel frames and the mechanical snapshot. The key is bit equality of state, aux and time, as today's publication checks compare them; a tick number alone is not a key. The next context, reset, restore or repreparation invalidates the record.
- **Caller inputs stay arguments.** Torques and wash take the caller's rpm; wheel rows take steer, anchors, speeds and brake. They are computed from the cached record plus those arguments and are not stored.
- **Frame snapshot (NK-7n, NK-7o).** One call returns what flight audio reads per frame: mechanical snapshot, airborne clearance, endpoint air, shaft torques and the glow voice's detached telemetry from the admitted glow keys.
- **Decimate observers.** A `stepped` observer whose only consumer runs per frame moves to a per-frame read of the record, following the [accident-ledger precedent](../decisions/damage.md#the-accident-ledger-samples-gear-support-once-per-frame). Observers that carry events, recording or detector state stay per tick. Each move needs its owner's review.
- **Unchanged conditions.** Every answer keeps the [published-endpoint conditions](../learnings/physics.md#native-answers-for-published-endpoints); each refusal reaches the unchanged reference.

**Done when:** the whole consumer output is byte-identical with the record on, off and full-reference, in the air, on the ground, beyond terrain reach, over lake-covered ground and in spatial weather, including a stale or unavailable endpoint; hand-over and rendered PCM match the reference with a running voice; `pre_step_air` runs at most once per published endpoint by counter; hand-over cost per frame is reported separately from worker cost per block; the ledger delta clears rule 4.

### NK-13 · Kernel engineering baseline

These protect every later batch. They are exempt from admission rule 3 and ride the next kernel binary instead of requalifying alone.

- **Pin the build (implemented; Windows verified).** Linux and Windows inherit optimization level, LTO, baseline ISA, visibility and RTTI from godot-cpp's `template_release`. The builders now read the effective flags from the compilation database, record them in the receipt and refuse a build or an installation that differs from the [toolchain lock](../../research/native-kernel/README.md#build-verify-negative-control). The first Linux CI build must confirm the Linux values, which come from GCC's documentation. Changing the lock invalidates every platform's receipt.
- **Protect the hot path's inlining (implemented; Windows verified).** The GCC builders compile the kernel unit with `--param=inline-unit-growth=1000`, pinned in the lock and the receipt like the other flags ([guide](../../research/native-kernel/README.md#build-verify-negative-control)). At the default the unit refused 678 inlinings, and code added anywhere could push a law out of line; with the pin, 37 unrelated bound methods leave 174 of the stage tree's 175 functions byte-identical. **Code placement is not protected:** the linker orders functions by name, so added functions move the laws to other cache-line and page offsets and shift research stage time by 0.5–0.7 µs per tick. Alignment flags, a flattened stage and a separate stage unit did not remove that ([NK-10](../research/native-kernel/NK-10/README.md#the-instruments-cost)). Judge a batch by rule 4 on one binary, never by stage time across two libraries.
- **Reproducible library.** godot-cpp compiles absolute `__FILE__` paths into the library, so two builds of one source in different directories differ in hash. Map the prefixes away and verify equal hashes from two directories.
- **Warnings.** Compile kernel sources with `-Wall -Wextra -Wshadow -Wconversion` as errors; treat godot-cpp headers as system headers.
- **Sanitizers in CI (job added, not yet required).** `native-kernel-ubsan` runs the `devtools.py` UBSan build and its checks on kernel changes. Add it to `CI required` after its first green run ([promotion steps](../../research/native-kernel/README.md#c-development-tools-nk-3)).
- **Godot-free tests.** Add ASan+UBSan unit tests for the pure law headers. One such test runs today.
- **No allocation on a steady tick.** A diagnostic, non-installable build counts `operator new` inside `integrate_tick`; the steady airborne count must be zero. Per-stage vectors and `static thread_local` scratch in the stage, aero, hull and liquid headers become members of the prepared stage.
- **Thread contract.** `glow_voice_render` runs on the audio worker against the object the main thread mutates. State and enforce which members each thread may touch; give the voice renderer state it shares with nothing else.
- **File size.** `nk_kernel.cpp` is a single class that binds about 180 methods. Split bindings by domain, without an ABI change. A separate stage unit bought no speed, so this is for maintenance only.

**Done when:** CI fails on a new warning, a sanitizer report or a steady-tick allocation, and a receipt with unpinned flags cannot install.

### NK-M1 · Mac guard and setup

**Start guard.** `guard_matches` re-encodes the session's `start` with `var_to_bytes` every tick. The [November 29 investigation](https://github.com/bultodepapas/OpenRCsimulator/commit/9b6f00d0a3f425a933d96b8423a724c33ec2311f) reports 17–19 µs per call on Windows, about 14 µs in the GDScript walk, for a 19-key, 632-byte start. The M1 source profile ranks `_start_bytes` as its top steady-flight self function; the Windows probe does not establish an M1 or end-to-end gain.

Three candidates, none implemented or qualified:

1. **Native bounded compare (preferred).** `start` is flat: scalars, short strings and one 13-value state. A kernel call walks it under the same type, length and size bounds and compares each value bitwise with a snapshot taken at preparation. It needs no writer change and allocates nothing. It must accept and refuse exactly as the byte comparison does, including key order and the String/StringName and int/float distinctions.
2. **Freeze and prove by identity.** The writers in [`flight_session.gd`](../../app/sim/flight_session.gd) and [`godtest_driver.gd`](../../app/debug/godtest_driver.gd) must first replace, rather than mutate, the dictionary. Freezing also needs exclusive ownership or state-content protection against existing packed-state aliases and new aliases read from the frozen dictionary; detaching once does not cover later aliases.
3. **Size check, then `var_to_bytes`.** An O(1) key-count check alone does not bound nested values or serialization cost.

The [current guard](../../app/sim/native_macos_domain.gd) bounds types, key/value lengths and state size before encoding. Any replacement keeps its refusal guarantees: that bounded validation, changed-start, alias and stale-session refusal, and acceptance of exactly restored metadata without a new native context. The existing [Mac guard tests](../../research/native-kernel/test_macos_default.gd) cover the last two; a failed read cannot be assumed to retire every caller's guard.

**Done when:** a differential test over mutated starts agrees with the reference guard on every case; full native/reference trajectories match; the M1 ledger row clears rule 4.

**Flight setup.** The measured setup frame spent 183 ms in `native_stage.prepare` and 85–95 ms in `screen_session`; 105,570 cache-safety checks and 507,000 freeze calls were profiled ([profile and limits](../research/god-test/2026-11-28-m1-native-tour.md#where-the-m1-frame-goes)). These items are well under 0.5 s of a 5.8–8.5 s Fly against a 2 s target. Price collision-world validation, weather-container freezing and Mac domain screening, but schedule the work only after the loading owners attribute the rest. Preserve invalid-input refusal and source/configuration identities, and measure Fly-to-ready.

### NK-14 · Exactness tax

Every simulation operation is one inline-assembly instruction, so the compiler cannot fold, reuse or vectorize it ([exactness rule 2](../../research/native-kernel/README.md#exactness-rules-keep-them-when-extending-the-port)). The upside is bounded by the kernel's self time, which NK-10 measures.

1. **Spike.** Build a non-installable diagnostic library with plain `double` and the same floating-point flags. Time kernel self time on finite tapes. Close the question with the number unless the delta alone clears admission rule 3.
2. **Design, only then.** Evaluate each stage with plain `double`; when any value that leaves the evaluation is non-finite, re-evaluate that stage with the strict type. Plain `double` matched every finite result in the original port, and only NaN signs differed on malformed inputs. On today's kernel a plain-`double` diagnostic build agrees on 915,859 of 916,540 oracle comparisons across the 18 gates on Windows, and every difference is a NaN sign or payload, some from finite inputs that overflow. GCC rewrites the scrub `-(a - b) + 0.0` as `0.0 - (a - b)`, which keeps a NaN's sign, so obligation 3 below does not hold as written. By instruction count the cost is operand handling (no memory operands, the left-operand tie, no vectorization), not lost reuse; the timing is still to be taken.
3. **Obligations.** This is unproven until all four hold. The finiteness check covers every output and every value the stage retains between calls. An audit of every branch, comparison, `minf`/`maxf`/`clampf`, `absf`, sign read and bit cast that a NaN can reach shows that none turns a NaN's sign or payload into a finite result; otherwise the fast path is limited to stages with proven finite inputs. The compiler provably keeps the `+ 0.0` sign scrubs and folds no identity the assembly blocks today. The complete oracle with its malformed corpus passes bit-identically on each platform and compiler separately. Record an owner decision first, because this changes an exactness rule.

## Not planned

- **Single-consumer hooks below the admission threshold.**
- **The glow voice's per-sample trigonometry.** It runs on a worker and byte-identical PCM rules out approximation.
- **Fused multiply-add, fast-math, wider vectors or link-time optimization for speed.** Each changes result bits; NK-14 is the only route.
- **A simulation thread.** The [roadmap](../../ROADMAP.md#performance-and-desktop-delivery) gates F6.
- **Ports of UI, orchestration, the simulation transaction or the GDScript reference.**

## Qualification

- Keep a switch back to the reference implementation for each new native answer. Compare the whole consumer output, include a mutation that the comparison detects, and check malformed inputs and refusal boundaries. The stage oracle covers at least 10,000 states. Check exact trajectories, accepted tick counts, actual native calls and checkpoint/fault/restore behavior. [Installer and trajectory gates](../../research/native-kernel/README.md#verification-and-local-installation)
- Rebuild the candidate, run affected suites and the platform's installer gates, and verify the actual install in both the qualification tree and the working app. Bind engine, toolchain, ABI, source/data and library to the receipt. Repeat the applicable release checks against the actual packaged executable. [Native CI](../../.github/workflows/ci.yml) · [Package verification](../../research/native-kernel/README.md#linux-release-packages)
- Record matched live timings and counters on the intended host. Keep per-tick, per-frame and per-audio-block results separate. Compare the same workload, output dimensions and observer configuration. [Measurement rules](../learnings/physics.md#measure-the-complete-workload) · [Published endpoint rules](../learnings/physics.md#native-answers-for-published-endpoints)
- Compare main-thread time per second of flight using accepted tick counts, measured FPS and time in each regime. Report worker time separately. Include parity, mutation, installation and package effort in the next-port decision. [NK-6q](../research/native-kernel/NK-6q/README.md) varied from −16 to +5 µs/tick across individual comparisons, which is why admission rule 4 exists. The [native glow worker block render](../research/native-kernel/NK-7l/README.md) must keep PCM byte-identical; its per-block cost is not main-thread frame cost.
- A `SKIP` is not parity. A native job passes only on its explicit native-success marker.

## Platform evidence still needed

NK-P tracks current platform parity and package qualification. A batch is complete only when its parity test has run natively on Linux, Windows and macOS for the candidate. CI selects jobs by changed scope; a push does not itself establish that a native suite ran. The [November 28 publication renewal](../research/release-readiness/PT1-CI-00/ci-audit-fixtures-2026-11-08.md) covers eight recorded Windows/Linux shaft/weather captures for its stated identities, separately from consumer parity or a release claim.

Linux/WSL passed the nineteen installer gates at `d080ca630`. The [November 29 NK-8c requalification](../research/native-kernel/NK-8c/README.md#scope) adds a current-source WSL rebuild, nineteen installer gates, a detected mutant and native Linux pool wash/torque/stage checks. It establishes that batch’s recorded Linux parity, not Linux timing, all NK-6/7/8 consumers or a package. Other current-candidate batch coverage still needs its own results. The [November 28 physical-M1 source run](../research/god-test/2026-11-28-m1-native-tour.md#native-kernel-on-macos-arm64) passed its 17 oracle gates, mutation and route guards. Corresponding additional batch parity still needs Mac route-aware probes; default library/session admission can otherwise yield `SKIP`. This does not negate the completed oracle roster or qualify a package. Check NK-9a/b consumer parity on both platforms as well. Retain CI results for the specific candidate, and qualify any claimed package independently. [Linux gate record](https://github.com/bultodepapas/OpenRCsimulator/blob/8d4169f8febfd7d78a028eaa817414217a54f24b/docs/plans/native-kernel-roadmap.md#evidence-gaps) · [NK-7m scope](../research/native-kernel/NK-7m/README.md#scope) · [NK-9b scope](../research/native-kernel/NK-9b/README.md#scope) · [Mac source workflow](../../.github/workflows/native-macos.yml)

## Evidence base

The [November 28 Windows profile](https://github.com/bultodepapas/OpenRCsimulator/blob/8d4169f8febfd7d78a028eaa817414217a54f24b/docs/plans/native-kernel-roadmap.md#what-remains) preserves the original headless measurements used to select the NK-6x to NK-7o batches. Live work includes observers and presentation. Existing Windows measurements cover the [substep count](../research/native-kernel/NK-6u/README.md), [clear-contact step](../research/native-kernel/NK-6v/README.md), [shadow terrain sampling](../research/native-kernel/NK-8b/README.md) and [native endpoint smoke wash](../research/native-kernel/NK-8c/README.md) on their recorded workloads. NK-8c retains guarded publication and reference fallback; its headless per-sample comparison does not qualify a rendered plume, per-frame gain or another platform.

The [historical batch-return inventory](https://github.com/bultodepapas/OpenRCsimulator/blob/6bd7e8111a307266a3c59167bda1eaaa5abecff9/docs/plans/native-kernel-roadmap.md#what-is-native-measured-returns) collects NK-3 through NK-9b. Each linked batch receipt owns its measurement. Its 26-item cost/effort ranking mixed dated workloads, unretained headless probes and projected savings; the [current roadmap](../../ROADMAP.md#performance-and-desktop-delivery) reconciles those proposals. NK-6h/i are grounded-only quiet-hull gains; NK-6j also measured an airborne gain. Preserve per-regime evidence when choosing a batch.

SM-26 scheduling and the later F5b glare/twilight and NK-8c wash changes are reconciled in the [presentation profile and subsequent results](global-performance-visual-quality.md#november-28-presentation-and-ground-profile). That guide retains the rejected GDScript uniform cache, proposed emitter/scheduler boundaries and remaining parity/capture gates; the [roadmap](../../ROADMAP.md#performance-and-desktop-delivery) ranks this work alongside native batches.

The [November 29 headless contact split](global-performance-visual-quality.md#november-29-touching-ticks) separates ledger and event-copy costs after the native contact batches. Live confirmation remains open. Extending the gear-support hold to hull events is a decision about event/damage semantics, with owner review and equivalence required before adoption.
