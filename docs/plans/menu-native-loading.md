# Native loading investigation for the first controllable flight

UI-34c / DT-11a · FlightSession, native kernel and loading owners · [Phase 4 of the menu plan](menu-performance.md#phase-4--shorten-the-measured-transition) · [Test procedure](menu-performance-tests.md)

Does a successful field install repeat enough native setup to matter to the whole launch? Start with observation in `Main`. Change the fixed-wing setup transaction only if repeated, successful, equivalent work is material. The existing [loading contract](home-to-flight-loading.md#intended-experience-and-transaction) owns release, cancellation and validation. This proposal changes no physics, public ABI or backend policy.

## 4A. Split elapsed waiting from CPU work

1. **Get a clean pair.** Use the [same launch recipe](menu-performance-tests.md#rendered-home-and-fly), once immediate and once after a stable 5 s selection. Compare each dwell only against its own control. Separate process-first from repeat results. Retain the actual renderer, audio driver and [backend status](../../app/sim/flight_session.gd#L784-L790). A native request can fall back. Source/editor and exported-package costs have different identity checks.
2. **Use the existing receipt.** [Main](../../app/main.gd#L1015-L1044) already reports `finish_setup_usec`. [The probe](../../research/performance/loading_probe.gd#L172-L179) copies `startup_preparation_metrics`. Add optional spans there first, alongside existing fields. Keep clocks, counters and trace switches outside simulation state. Preserve [AppRoot phase accounting](../../app/app_root.gd#L2029-L2052). `checkpoint_wait_usec` is distinct from `work_usec`. Work can include asynchronous waits.
3. **Trace both owners.** [Main owns the wait](../../app/main.gd#L1017-L1030) because the detached session may disappear. A detailed diagnostic build can split [the session's finish](../../app/sim/flight_session.gd#L1638-L1675) into reservation conflict, owned solve wait, result placement, aircraft validation, trim release and [initial reset](../../app/sim/flight_session.gd#L1754-L1768). Retain cancellation checks at every existing boundary. Compare worker starts, adoption and outcomes against the stable setup key.
4. **Choose the next experiment.** Long wait plus regular frame progress suggests contention, a cache miss or late admission. Check whether one exact solve survived Home → Fly. A long synchronous validation span warrants method-level sampling. A short setup with long draw intervals belongs to the [renderer investigation](loading-screen-responsiveness.md). Do not sum overlapping world, worker and finish intervals.

## 4B. Count calls at the boundary

A single successful [`set_field`](../../app/sim/flight_session.gd#L2067-L2099) can request **three** stage refreshes. Assignment runs GDScript property setters. [Lake and track installation](../../app/sim/flight_session.gd#L2102-L2148) can add two more, including accepted empty contexts. The table follows the ordinary, valid, detached, tick-zero route. It does not predict five successful native prepares.

| Call site in order | State written before refresh | What to count |
| --- | --- | --- |
| [`ground_surfaces` setter](../../app/sim/flight_session.gd#L1466-L1476) | Ground rectangles installed | First request inside field |
| [`airframe_surfaces` setter](../../app/sim/flight_session.gd#L1483-L1495) | Duplicated airframe table and reconstructed hull when eligible | Second request inside field |
| [End of `set_field`](../../app/sim/flight_session.gd#L2087-L2099) | Registry, field ID, detached runway and installation flag committed | Third request with complete field |
| [Lake then track](../../app/main.gd#L1103-L1128) | Bank bounds, hull or track context, post-step changes | Two independent outcomes, including refusals |
| [Collision world through weather](../../app/main.gd#L1134-L1186) | Camera obstacles, session collision state, failures, trim and weather | Separate work. Count cache key, decode, copy, install and pending reset |
| [Preparing start](../../app/main.gd#L1194-L1237) and [effects](../../app/main.gd#L1291-L1299) | Fuel choice, attachment, hold, second reset and later soft-hull policy | Keep attribution outside the field total |

The first request sees new ground with the previous hull. The second sees the rebuilt hull. [Native configuration checks both against live state](../../app/sim/native/native_configuration.gd#L104-L126). Save each outcome before [the next attempt clears the reason](../../app/sim/flight_session.gd#L795-L815).

On [automatic macOS](../../app/main.gd#L642-L649), [admission and screening](../../app/sim/native_stage.gd#L410-L440) precede the library check. The [stock screen](../../app/sim/native_macos_domain.gd#L188-L223) requires lake and collision data that [Main installs later](../../app/main.gd#L1103-L1139). Expect zero C++ `prepare_stage` calls inside this first `set_field`. Time refused screens, including stock file loads. Count [re-screening during freeze](../../app/sim/native_macos_domain.gd#L256-L258) separately when reached. Verify the eligible stock flight again after reset.

**Instrumentation order**

- **Level 1, shell only.** Place monotonic start/end stamps around each existing call in Main. Capture booleans even when the caller currently ignores them, as for `set_field`. Preserve short-circuit order. Record skipped calls separately. Sample status after the timer, before freeing a rejected session. Record existing success, failure, cancellation and shutdown paths.
- **Level 2, qualified diagnostic build.** Separate [refresh request, guard, previous callback restoration, candidate preparation, install and tick context](../../app/sim/flight_session.gd#L795-L845). A request may stop at a reference selection, active reset, live macOS guard, missing model, pending reset or unsupported track. Count each reason. Keep the exact production script. [Native dispatch checks script identity](../../app/sim/native_stage.gd#L484-L512).
- **Level 3, only after attribution.** Split [admission, ClassDB creation, ABI/law checks, configuration snapshot, C++ call and subsequent guards](../../app/sim/native_stage.gd#L410-L546). [`prepare_stage` is bound directly](../../research/native-kernel/src/nk_kernel.cpp#L1518-L1524). [Method statistics](../../research/native-kernel/src/nk_kernel.cpp#L4894-L4921) alone cannot time it. Start at the call boundary. Use a native sampling profile for `decode_stage` and scratch allocations only if that call dominates.

Proposed diagnostic fields under `startup_preparation_metrics`, absent by default, per launch only.

| Data | Contract |
| --- | --- |
| `setup_spans` | Bounded rows with launch-local sequence, parent, operation, start and end in monotonic µs, outcome and reason code. Preserve repeated names. Close spans on error. Mark overflow and discard incomplete timing evidence. |
| `backend_counts` | By caller, count refresh requests, guard exits, candidate prepare calls, entries to C++, successful installs and successful tick contexts. Keep refusals distinguishable from missing observations. |
| `backend_before` / `backend_after` | Requested mode, actual identity and reason from the session, including failed admission. Retain source/package identity in the run manifest. |

Collect scalar data locally, aggregate after the stage, serialize once outside timing. No per-frame log, global collector, synchronous file writes, worker-to-UI callbacks or per-tick counters. [Failed handoffs](../../research/performance/loading_probe.gd#L134-L145) can dispose the candidate before the success report exists. Copy bounded partial spans to a surviving launch owner before teardown. Mark an interrupted span incomplete, retain the rejection and emit failure diagnostics separately after timing. Never feed them to the successful-run reader. Preserve the existing sound tracing switch independently. Compare observers on/off. If they change stage order or dominate a span, discard that attribution.

## 4C. Account for verification before changing C++

[The build's mirrored inputs](../../research/native-kernel/build.py#L39-L53) include `flight_session.gd` and `native_stage.gd`. Even timing-only edits there can invalidate the installed native receipt. [Source verification](../../app/sim/native_stage.gd#L1588-L1620) may hash every mirrored input again on an admitted source path. Release templates take package-specific paths. macOS also checks the selected native identity. Measure calls, files checked and time per path separately. Cached library availability cannot prove that verification was skipped.

For edits to mirrored inputs or the native binary, rebuild and requalify the matching variants with [the native verification workflow](../../research/native-kernel/README.md#verification-and-local-installation). Keep the pinned toolchain and floating-point rules. Compare actual installed identities on both sides. Discard a timing comparison if one side silently used reference. Never skip hash, ABI, law, domain or package checks to improve a timing.

[The C++ method](../../research/native-kernel/src/nk_kernel.cpp#L3144-L3181) resets readiness, tick context and scratch, decodes a candidate and moves it into a mutable session-owned model. Do not share this object with Home, another flight or a speculative worker. If profiles point to decode, first reduce unnecessary complete calls. Only then consider local capacity reuse with explicit reset, stale-value tests and a measured peak-memory bound. A C++ rewrite of menu widgets has no evidence behind it.

## 4D. The smallest conditional change

**Entry condition.** Repeated successful native setup within `set_field` accounts for a material portion of an actual launch or a named hitch. Prove no intermediate reader, callback, diagnostic, guard or failed prepare changes the externally visible result. Otherwise keep the baseline and pursue the larger measured cost.

1. Restrict the experiment to a positively identified **first**, detached, valid, ordinary fixed-wing install at tick zero, outside reset publication. Require a qualified native route with repeated successful prepares in the baseline. Exclude automatic macOS, reference, replacements, live setters, replay, imported overrides, special routes and known refusal paths. Reject the change if eligibility depends on knowing a future prepare result.
2. Keep table loading and both builders ahead of any mutation. Factor internal assignment helpers only if they preserve the existing guards, surface ownership, airframe copy, hull preparation and registry ordering. Public property setters still refresh immediately. Do not add a session-wide suppression flag that can survive an early return.
3. Use the helpers for this eligible path only. Preserve ground → airframe → registry → ID → detached runway → installed. Request one refresh at the original final site. Keep lake, track, collision, weather, both resets and later soft-hull changes separate. Never carry a partially prepared callback through a yield.
4. Compare 3 → 1 **requests inside that success path**, then compare actual C++ calls and the complete workload. Preserve the old error and fallback semantics, including [a deliberately pending weather reset](../../app/sim/flight_session.gd#L545-L568). If equivalent failure behavior cannot be proven, drop the batch. Track any ignored imported-field error separately from the optimization.

## 4E. Native merge conditions

**Test the first call in isolation.** [`runway()`](../../app/tests/test_native_session.gd#L71-L84) already combines field and lake installation and resets. [`reprepare()`](../../app/tests/test_native_session.gd#L322-L356) exercises a replacement. Start a fresh production `FlightSession` per backend, select the backend before setup, then require flyable, detached, tick zero and `_field_installed == false`. Snapshot immediately before and after `set_field` alone, ahead of lake, track, another reset or a soft-hull change. Repeat through staged Main to verify actual admission.

| Exercise | Required result |
| --- | --- |
| First valid field, same field, different field, direct property write | Assert return, arrays, registry, hull, field ID, runway, backend identity and reason. For native require `owns_stage(session)` and `configuration_matches(session)`. Assert 3 → 1 requests only for admitted installs. Match every excluded path's baseline counts. |
| Late refusal after an earlier success | In disposable diagnostic builds force the same final guard failure at the completed field in both variants. [Guarded roots and weather can freeze before refusal](../../app/sim/native_stage.gd#L534-L546). Compare owner identity and read-only state within each run, per-attempt reasons, final fallback and [restored stage or body loads and rotor callbacks](../../app/sim/native_stage.gd#L303-L321). Reject any changed ownership or recovery. |
| Bad first field vs bad replacement | First installation preserves the existing error and pause. Replacement preserves the installed state. Capture each return and reason. Include a malformed imported table. |
| Empty, valid and stale lake, empty and enabled track, changed collision data | Exact baseline acceptance or refusal and identity. No silent native promotion, invalid-context reuse or new unsupported route. |
| Cancel, invalid setup, reset rejection, stale callback, raw removal | No leaked worker, active callback on discarded owner, partial publication or lost rollback. Test again after the first tick on Apple Silicon using its qualified path. |
| Matched reference and native | Extend [the existing reprepare cases](../../app/tests/test_native_session.gd#L322-L356), including the 24-step continuation. Compare reset loads, accepted bytes, events and checkpoint continuation. Run [the applicable replay and numerical checks](../tools/physics.md) and native release gates. Keep unchanged goldens. |

On a qualified Linux native run require clean checked exits and the explicit [stage](../../app/tests/test_native_stage.gd#L270-L275), [session](../../app/tests/test_native_session.gd#L642-L648) and [replay](../../app/tests/test_native_replay.gd#L333-L337) markers `NK3_NATIVE_STAGE_NATIVE verdict=pass`, `NK3_NATIVE_SESSION_NATIVE verdict=pass` and `NK3_NATIVE_REPLAY_NATIVE verdict=pass`. A skip or fallback only covers its own branch. Verify each additional OS and package separately. Roll back the narrow implementation commit on any identity, byte, continuation, recovery or whole-journey regression.
