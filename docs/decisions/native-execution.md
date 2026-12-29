# Native execution and qualification

Scope: consequential choices and trade-offs for native execution and qualification. [Decision index](../DECISIONS.md) · [Current roadmap](../../ROADMAP.md). Dated evidence retains its original scope; the linked guides own current operation.

## Native acceleration keeps the reference as its specification

**SF-08 / NK-3…6; owner directions through 2026-11-26.** Prefer the qualified native backend for supported production flight, performance and flight-feel work, while retaining GDScript as the specification, verification oracle, explicit reference choice, unsupported-case path and exact-replay backend for reference recordings, including older logs without a backend field. Exact replay of a native recording requires its matching native identity. Verify the actual backend and refusal reason; requesting native is not native coverage. The [current native guide](../../research/native-kernel/README.md#normal-flight-backend-selection) owns platform/domain/package admission. This avoids separate, competing inventories of supported aircraft and operating systems.

The initial SF-08 evaluator-only and blanket-port deferrals were superseded by staged promotion. On 26 November the owner selected a native core: for an eligible stage it owns, C++ may integrate the whole tick, including RK4, substeps and declared events, calling any remaining callbacks in reference order. `Simulation` retains the commit, publication, checkpoint and rollback transaction and handles ticks unanswered by native. Preserve float64, exact arithmetic, byte parity, reference selection and backend/replay identities. [NK-6a rationale and proof](../research/native-kernel/NK-6a/README.md) · [Current dispatch boundary](../STACK.md#native-backend-policy).

**NK-11 step 6, 2026-12-03; explicit owner decision.** A post-tick callback the kernel proves clear may be skipped and its bookkeeping applied at the start of publication. The condition: the installed post-tick callback is the session's own contact step (`_resolve_mass_contact_step` or `_resolve_collision_step` of the installed session, whose script is exactly `flight_session.gd`, not a derived class), and the kernel proves that tick's contact step clear. `integrate_tick` then skips the callback and writes a marker carrying the tick; the session applies the callback's own clear-path bookkeeping from it at the start of `_on_sim_stepped`, or of `_on_sim_faulted` when the tick faults. Only session state is written; `Simulation` keeps commit, publication, checkpoint and rollback. A marker of another tick is ignored; any other callback and every unproved tick call the callback in reference order. `FlightSession.native_clear_marker_enabled` (on by default) restores the callback on every tick. [Proof and measurements](../research/native-kernel/NK-11/README.md#batch-of-3-december-guard-call-pre-tick-answers-rotor-momentum-tick-context-clear-marker).

The 20 November development preference does not require first exceeding the 500 µs budget. Native is preferred where correctness, maintainability and supported-platform qualification justify it; GDScript remains appropriate for the reference, transaction, orchestration and UI. The owner's requirement is that a fallback from requested native physics be visible to the player beyond a log message; qualification must check that disclosure. A microbenchmark does not establish complete-session or product benefit, and qualified native development does not close Gate P. [Shared rules](../../AGENTS.md#native-development) · [Owner requirement and legacy-route audit](../research/legacy-modes-audit-2026-11-20/README.md).

Platform exactness remains deliberate. The Windows port retained engine-matching math: no fused `sincos`, the engine's lerp order and SSE2 square-root behavior. Its retained byte-identical result did not use the proposed NaN-class tolerance tier. Keep source/data/toolchain/library receipts and platform-specific artifacts; do not silently weaken parity to admit a new build. [Windows qualification](../research/native-kernel/NK-4/README.md) · [Original SF-08 rationale](../research/simulation-foundation/README.md#6-backend-policy-sf-08).

The Apple port uses a screened domain rather than relabeling failed fleet rows as qualified. The [later default decision](native-execution.md#default-to-native-physics-on-supported-apple-silicon-flights) removes the initial performance marker requirement while retaining identity and runtime guards. A changed on-disk receipt cannot qualify a different library already loaded in the process. A separately prepared native Mac bundle binds the signed dylib, qualification manifest and final bundle receipt under a distinct identity; reusing a reference-only identity would make replay ambiguous. Generic universal Mac exports remain reference-only. Public native Developer ID distribution, sustained target-host acceptance and physical validation are separate gates; the [later source tour](../research/god-test/2026-11-28-m1-native-tour.md) provides scoped M1 performance evidence. The original [source-default evidence](../research/native-kernel/DT-MAC-04n4/README.md) and [later normal-route/R10 evidence](../research/desktop-delivery-investigations/DT-MAC-11a/README.md#2026-11-16-owner-directed-native-default) retain their actual audio, packaging and live-test scope.

## Native integration for ground vehicles

[RCV-46](../plans/rc-native-dynamics.md) keeps the existing ground evaluator ABI.
Its C++ RK4 entry can reuse the session's first derivative only when the base
ground session owns the installed stage and policy. Wrapped stages must see
every evaluation so a later rejection can still abort the tick. Nitro retains
its separate midpoint update and sends only body values to the shared solve.
Both operations preserve the existing numerical policies. The integration
adapter and binary digests distinguish builds. Keep the two desktop artifacts
separate until [ONE-7c](../plans/one-engine-propulsion.md#native-cutover)
qualifies their combined build and packaging.

**Apple Silicon ground vehicles, 2026-12-24.** Use the [verified ground
extension](../../research/rc-monster-truck/native/README.md#apple-silicon-releases)
by default on arm64. The M1 driving trials showed a large improvement with the
native evaluator. Godot signs the library again during export, so the ground
session records the signed library identity. Intel and failed admission keep the
reference solver. This choice leaves graphics defaults and aircraft selection
unchanged.

## Default to native physics on supported Apple Silicon flights

**DT-MAC-11a, 2026-11-16; explicit owner decision.** Normal macOS ARM64
Home and Quick Flight sessions request the native evaluator without requiring a
performance-promotion marker. Keep the stock production-trim domain, immutable
live configuration, exact engine/OS/library/source identities, package receipts,
applicable engine-pair binding and runtime guards. Unsupported or unavailable
native configurations retain reference fallback; explicit reference selection
remains authoritative. Low-level technical tools keep their reference default.

This is a product-default policy, not a claim of higher FPS or a passed performance
campaign. Preserve the failed performance screen and the separate qualification
tools. Public Developer ID distribution remains deferred. Measurement and package
limits belong in [DT-MAC-11a](../research/desktop-delivery-investigations/DT-MAC-11a/README.md).

## A native flight freezes its guarded configuration

**F1 / NK-6p, 2026-11-27; explicit owner decision.** Once the kernel accepts a fixed-wing native stage, the
session's guarded containers become read-only all the way down: the aircraft dictionary, the hull contact and the lake
(`NativeConfiguration.freeze_guarded`). Godot cannot make a container writable again. The configuration guard
therefore proves each frozen root's shape by its identity and drops its deep comparison per tick (16–42 → 6–8 µs).
A later container write fails where it is made, as an engine read-only error, instead of faulting the next native
tick. Packed arrays are the exception: the engine shares a packed array's buffer with every alias, so an element
write changes it in place even under a read-only parent. Each packed leaf therefore keeps a bitwise watch, and such
a write still faults the next native tick. Replacing a root with another instance still refuses the tick. Writable
containers keep the guard's comparison.

No production code writes these containers after setup. The guard's own tests turn the freeze off to keep covering
that comparison ([test](../../app/tests/test_native_frozen_configuration.gd)). Revisit if a feature must edit the
aircraft during a native flight: it should replace the dictionary at an accepted boundary instead.

## A session's collision world is frozen on acceptance

**NK-11h, 2026-12-03; explicit owner decision.** `FlightSession.set_collision_world` keeps a detached copy of the
world and makes its containers read-only: the world, its proxies array, every proxy and the bins
(`FlightSession._freeze_collision_world`), on every backend. The native contact reach proofs copy the proxy bounds
once and then follow the world by identity; the freeze makes that identity prove the bounds. A per-tick content watch
is not practical: the stock world holds 6,139 proxies and 5 MB, and one engine deep compare takes 18.9 ms.
`NativeStage` prepares the reach world only when the world, its proxies array and every proxy are read-only; any other
world gets no scenery proof, and the reference sweeps run. Packed arrays (a bin's index list, a proxy's string lists)
stay writable in place through an alias, as under NK-6p. No proof reads them, and the reference sweep uses the bins
only to choose candidates, which it tests against the frozen bounds.

Only a replacement changes the world: `set_collision_world` with a new world (mid-flight only with the same identity),
or the automatic macOS context's own frozen world. Either is a new instance, so the next proof prepares it again.
Test hook: `FlightSession.freeze_collision_world` (off keeps the world writable and the proofs refused)
([test](../../app/tests/test_native_frozen_world.gd)). Revisit if scenery must move in place during a flight.

## A native flight freezes its weather containers

**NK-11i, 2026-12-03; explicit owner decision.** Once the kernel accepts a native stage, fixed-wing or helicopter,
`NativeStage` makes the live weather providers' guarded containers read-only all the way down: the field's `_config`
and `_atmosphere`, the spatial field's `_config` and the thermal field's `_config` (`NativeWeather.freeze_providers`),
at the moment NK-6p freezes the aircraft. The weather guard's plan then proves each frozen root by its identity, as the
configuration guard does since NK-6p, and keeps its watches for packed leaves and for every root that is not frozen.
The providers' own `_apply_config`, called from their static `build` before installation, is their only writer; the
helicopter's publication rollback replaces a value only when it differs from its guard copy. A new provider
(`setup_weather`) or a replaced container is a new instance, which the guard refuses until the stage is prepared again.

Test hook: `NativeWeather.freeze_weather_containers` (off keeps the providers writable and the guard's deep
comparison). Switch: `NativeStage.native_weather_frozen_enabled` chooses between the frozen plan and the snapshot plan,
both built at preparation ([test](../../app/tests/test_native_frozen_weather.gd)). Revisit if weather must change in
place during a native flight: it should install a new provider at an accepted boundary instead.

## Gate P targets

**NK-10 / FWU-61, owner direction on 22 December 2026.** Use Primis and Uranio on Linux and DEVIL on Windows for [Gate P](../../ROADMAP.md#phase-h--state-contract-and-measured-headroom). The original Linux KVM remains part of the [October record](../research/simulation-state/Gate-P/README.md). Current [host rules](../tools/test-hosts.md#benchmark-turns) exclude benchmarking on Megatrón. Keep comparisons on one physical host and report each target separately. Revisit the baseline if its hardware or execution environment changes.

## Track drives require an explicit native capability

**RCV-53b, 2026-12-29.** The [Névé](../plans/rc-tracked-groomer.md#rcv-53b-in-openrc) uses the ground chassis state layout. The first tracked extension links the rotors but lacks the per-belt overrun limit and low-speed rolling law. Earlier builds also steer the front wheels and let four rotors spin independently. Select the reference evaluator and integrator for a tracked model whenever the verified extension lacks `evaluate_tracks_v2`. Record the actual backend in the session and retain native execution for supported cars. This check can retire when every loadable ground extension understands the track constraints.
