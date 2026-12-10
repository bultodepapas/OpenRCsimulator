# Menu route and statistics regressions

UI-34c / DT-11a and UI-FS · [Focused tests](menu-performance-tests.md#focused-regressions) · [Phase plan](menu-performance.md) · [Priorities](../../ROADMAP.md)

These are proposed additions based on source inspection at `05ca6ce7`. No new cases have run. Run each case against the baseline and its patch. Record the first failed invariant and the final state. Treat a missed setup condition as inconclusive.

## 2F and 4 · UI owns route admission

Use the [tracked shell](../../app/tests/test_flight_loading.gd#L87-L142) and [held scene fixture](../../app/tests/test_flight_loading.gd#L814-L879) in a private profile. Start a fresh instance per case. Record Home identity, selection, preference contents, screen stack and creation counts before each action.

1. Start on Club with a flyable airplane. Enable staged loading, set prefetch to `scene` with zero delay and install `SceneLoadGate` before adding the shell. Use `mark_home_drawn()` only in headless tests.
2. Require `gate.entered.try_wait()` within the fixture's 2,400-frame bound. Keep the worker blocked until the specified interleaving. Bound every subsequent wait. On release, including cleanup after failure, set `app.scene_load_gate = null` **before** calling `gate.release.post()` once. Retain `gate` locally. The [first worker already holds its callable](../../app/tests/test_flight_loading.gd#L104-L111). Leaving the factory armed would send a retry into [a second semaphore wait](../../app/tests/test_flight_loading.gd#L10-L18).
3. Dispatch through the visible Home control. Respect disabled state. Emitting `pressed` directly on a disabled button bypasses the guard. Repeat with real keyboard and controller input in the [rendered shell](menu-performance-tests.md#rendered-home-and-fly).
4. After release, use [the bounded helpers](../../app/tests/test_flight_loading.gd#L195-L210) and check the intended destination independently. Loading can be idle while a route still waits. Shut down preparation and check worker release before freeing the fixture.

### R1 · Fly during a pending route

The [current competing launch](../../app/tests/test_flight_loading.gd#L864-L879) calls the shell directly. [Home](../../app/ui/home.gd#L2603-L2624) disables Fly before emitting. The [shell guard](../../app/app_root.gd#L1570-L1575) can return without clearing that latch.

1. Open [Natural Random](../../app/app_root.gd#L3175-L3203). While `_home_preparation_route_pending` is true, attempt Fly. Repeat separately for [Workshop](../../app/app_root.gd#L3827-L3868).
2. Require feedback before the wait and zero flight creations. Release the gate, verify one destination, press Back and require the original Home with usable focus, enabled Fly and `_fly_sent == false`.
3. Press Fly once. Require one creation and `last_flight_loading.status == "ready"` within 2,400 frames. Count any further gated loads as a fixture failure. Block conflicting input before latching or restore the button on refusal.

### R2 · Selection changes during Drive or FPV launch

[Drive](../../app/app_root.gd#L978-L1018) reads the car after waiting. [FPV](../../app/app_root.gd#L1183-L1218) selects a default quad. [Selection changes](../../app/app_root.gd#L1292-L1324) can still arrive during the wait.

1. With the airplane worker held, choose car A and Drive. Attempt car B, then repeat with a switch to an airplane. Repeat from the multirotor into a car.
2. If edits are blocked, require exactly the original vehicle, paint and field after release. If an edit commits, invalidate the pending launch and preserve the latest selection on Home. Never start another vehicle implicitly. Check the ground activity slot separately from `flight_creations`.
3. Exercise explicit vehicle-ID calls separately. Keep the [staged airship](../../app/app_root.gd#L1048-L1088) as a control for acknowledgement and cancellation.

### R3 · Cancel after helicopter detachment

[The helicopter path](../../app/app_root.gd#L1693-L1730) checks cancellation before waiting for the common airplane scene. The loop only rechecks tree membership. [Later rollback](../../app/app_root.gd#L1824-L1872) could hide a needless construction.

1. Select a valid helicopter while the airplane gate is held. Fly and wait for loading acknowledgement, detached Home scene, busy preparation and zero candidates. Advance one frame to enter the wait.
2. Cancel, then release. Repeat with Quit. Recheck cancellation after the wait and before creation. Require zero added `flight_creations`, no published flight, no launch preference write and no residual worker.
3. Cancel must restore the same Home, preview, focus and successful retry. Quit must commit once after drain. Count [busy adoption](../../app/ui/home_flight_preparation.gd#L119-L125) separately from actual common-scene reuse. A helicopter consumes none.

## 2F · UI and simulation own preparation lifetime

Extend the [A → B → A fixture](../../app/tests/test_home_flight_preparation.gd#L153-L177) with [real Stik arguments](../../app/tests/test_launch_trim_cache.gd#L19-L48) and the [managed cache](../../app/sim/launch_trim_cache.gd#L159-L220). Compare deltas in `menu_starts`, `menu_adoptions` and entries with Home counters. A returned pending ticket can represent an existing worker.

- **R4 · Invalidation.** Change [aircraft or activity](../../app/ui/home.gd#L1761-L1796) with unchanged launch settings. Exercise A → B → A, completed A → B, battery changes and return from an activity. Observe committed selection as well as `launch_setup_changed`. Restore the production 350 ms delay and require the latest eligible intent, no stale result and one solve for matching adoption.
- **R5 · Busy reservation.** Hold another reservation through the first speculative attempt. [Home latches the intent](../../app/ui/home_flight_preparation.gd#L103-L116) even on a skip. Release without changing selection. If retry is enabled, allow one retry on release after rechecking eligibility. Otherwise record the skip and verify foreground Fly succeeds. No per-frame retries or duplicate workers.
- **R6 · Complete but owned.** Reach `trim_ready && trim_active` with no Fly. Independently enter Workshop, Natural Random, ground activity or Quit. Repeat with owner removal and a paused tree. [The cache](../../app/sim/launch_trim_cache.gd#L239-L262) and [Home](../../app/ui/home_flight_preparation.gd#L137-L182) must both release before [shutdown](../../app/app_root.gd#L638-L654) finishes. Exercise completion immediately before and after wake registration. Keep polling where release cannot wake the owner.

## 2A and 2E · UI-FS owns history and live status

### S1 · Hidden cards and locale

Use [Home](../../app/tests/test_ui_home.gd) with the [real service](../../app/statistics/service.gd#L643-L682). At 0, 100 and 1,000 records capture full-query totals outside the measured path. Compare every [displayed field](../../app/ui/home.gd#L1734-L1753) against those totals. Count zero history records materialized for cards. Count cold validation and scans separately.

Select airplane → car → ES → EN. Require the unsupported message, disabled aircraft statistics and no remembered-aircraft query on translation. Reselect the airplane. Delete selected history in [the isolated store](../../app/tests/test_statistics_delete_ui.gd#L159-L201), go Back, reveal Practice and reopen the app. Check pilot and aircraft totals after each reveal. Include refused, pending and unavailable deletion outcomes.

### S2 · Page boundaries and writer completion

1. Extend the [52-record fixture](../../app/tests/test_ui_statistics.gd#L181-L213). Start collapsed with zero detail rows fetched. Expand the first record, visit page 2 and return. Require 50 then 2 rows, stable IDs, restored expansion and valid focus. Repeat with sequenced data in newest-first order.
2. From page 2 remove the last two records in the fixture, update counts and signal the new revision. Require page 1 of 1. Check [empty-state logic](../../app/ui/statistics_screen.gd#L494-L501), [row indexing and expansion pruning](../../app/ui/statistics_screen.gd#L550-L630) and [page navigation](../../app/ui/statistics_screen.gd#L861-L864). Use global counts and page-local offsets. An off-page ID is still valid.
3. Finish a pending write with [unchanged revision](../../app/statistics/service.gd#L595-L610), then inject a failed write and successful retry. Require correct pending status, durable tick, error text and [management availability](../../app/statistics/service.gd#L709-L711) after each signal. Refresh live status independently of cached page data. Preserve focus and expansion.

## Run and verify

Use the [test admission and runner instructions](menu-performance-tests.md#focused-regressions). For example, after adding R1–R3, the Linux pool CLI invocation from the repository root is

```bash
python3 tools/testqueue/testctl.py pool run --platform linux \
  --script res://tests/test_flight_loading.gd --require 'Flight loading:' --require ' checks, 0 failed'
```

Inspect the [final summary](../../app/tests/test_flight_loading.gd#L917-L921) for exactly zero failures. Retain each new case label, terminal counts, runner status and diagnostics. A passing original suite cannot establish coverage of these additions.
