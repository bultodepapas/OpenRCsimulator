# Companion admission and session architecture

The experimental controller flies an airborne Ugly Stik circuit at Club field when the source profile and the individual session pass admission. For the working tree’s availability, weather limits and player controls, see the [companion guide](AI-FLIGHT-COMPANIONS.md#current-admission). The [roadmap](../ROADMAP.md) owns priority and release gates.

## Source identity

Aircraft profile v2 binds a versioned behavior manifest of sixteen selected source
files, including admission, launch/status integration, observation, static checks
and seed allocation. Its UTF-8 source hashes normalize CRLF to LF and reject bare CR; the pre-existing
raw pilot/base gates retain their exact-byte rules. User presentation settings and
unlisted render/audio assets do not invalidate this manifest. A build may supply
an [automatically verified binding](../tools/companions/README.md#automatic-qualification)
for the exact Main, AppRoot and solver hashes. The loader checks its profile hash
and records the binding digest alongside the original profile and manifest
digests. All other source pins remain fixed. This explicit dependency set offers
bounded compatibility checks and assumes trusted build inputs. Admission
assumes source files remain stable in the running process. Compiled exports without
the required readable sources remain outside qualification.

Profiles are checked before admission and in-place reconfiguration. Main checks the profile during preflight and again through manager configuration.
They bind both the wrapper and the actual inherited circuit script; a missing,
extra or mismatched dependency refuses admission.
Each newly loaded companion verifies its accepted aircraft data against that
qualification. The field comparison includes normalized geometry, so retaining
the `default` ID after editing the field cannot reuse the qualification. The
records describe only the existing two-minute calm/gentle circuit matrix. Stall,
approach and maneuver-entry speeds remain unknown; long-duration qualification
remains a separate gate. Profile values do not retune the pilot or aircraft.

The [solver digest](../app/ai/companions/profile_loader.gd) separately normalizes both CRLF and bare CR to LF. Flight logs retain the raw source fingerprints. Renew hashes only after qualifying the changed sources and retaining baseline and candidate evidence.

## Session clearance

Before accepting candidates, the manager checks each spawn is at least 30 m from the player. Then `airspace.gd` checks every requested altitude band
against continuous obstacle bounds. It uses a 10 m radial allowance, 2 m vertical
allowance, a sphere enclosing accepted hull/gear/propeller contact geometry, and
2 m additional obstacle clearance. These allowances are engineering estimates,
not guaranteed tracking bounds or a rendered-mesh certification. Terrain uses
the existing analytic height bound; lake water includes the maximum wave height.
People and shelter/pavilion proxy footprints receive a conservative 30 m
horizontal exclusion at every altitude, as does the pilot station. These proxies
do not describe a complete authored pits zone. A collision-disabled world is an
explicit empty inventory, with terrain and pilot-station checks still active.

The check runs once at admission and records the actual consumed bounds, terrain,
lake and corridor identity in detached `status().airspace_report` diagnostics.
Malformed inventories and obstructed corridors refuse the proposed roster before an in-place manager reconfiguration replaces any agents. During a flight restart, Main frees the previous manager before trying to rebuild the roster. This proves clearance of the nominal corridor only:
avoidance, recovery, failures and arbitrary player encounters can leave it.
Trajectory containment, general field keepout metadata and moving obstacles remain
open gates. Source qualification alone never claims session clearance.

## Tick ownership and lifecycle

The runtime composes the companion nodes programmatically;
there is no second Main scene per airplane. Every AI session owns its own
`VehicleModel`. The kernel remains unchanged.

The player keeps its original tick driver. On planning ticks, `before_step`
captures tick N states; the player's successful `stepped` signal plans every AI
against that same snapshot, then advances each once. Between planning ticks, each
agent validates and stages its held command without recomputing observations.
Aircraft planning runs at 60 Hz and aircraft physics at 240 Hz. A rejected player
step never advances companions. Player damage is mirrored after all AI finish that
tick, for use at the next boundary. Remove disconnects all three player observers;
reconfiguring the same manager reconnects them once.

External Session controls describe the last accepted tick after rejection and
during pause/fault notifications. The precommit `before_step` notification may
observe the attempted packet. Crash countdown/reset remains independent. Accepted
transition receipts distinguish start, restore and pending configuration, with
generations that invalidate stale companion callbacks. The paired Main checkpoint
facade refuses a live fleet; an accepted direct Session/debug restore removes it.
Removal from an AI callback stops the cohort immediately and defers disposal
until the active stack unwinds. Incomplete capture boundaries remain explicit.

## Seed allocation

The seed selects starting phase/direction and per-aircraft turbulence seeds.
Turbulence uses `openrc-companion-seeds v1`: a separate domain, stable actor IDs,
and bounded collision retries exclude the player's and earlier actors' seeds and
actual initial RNG states. Capture metadata retains the resolved seeds and nonces.
This prevents identical starting realizations for the fixed roster; it does not
prove statistical independence. Calm v1 weather gains no turbulence state.

## Controller and avoidance

The current controller predicts eight seconds at 0.25-second intervals using
exact constant-turn segment displacement plus wind. Prediction and ordinary
control share the snapshot's nominal bank, including heading correction and
clamped trim speed. Synchronized interval closest approach includes allowances
for both arcs' chord deviation and the vertical forecast's reaction-time kink.
Reported forecast minima are conservative interval bounds in the Club coordinate
domain; diagnostic distance traces remain endpoint samples.
It scores eleven bank choices
from −25° to +25° plus the nominal turn against all prepared threats. A 0.9-second
reaction allowance, 0.75-second bank-response ramp, two-second minimum hold and
one-second clear interval limit late reactions and oscillation. Missing observations
preserve an already-held maneuver until its hold and clear dwell expire; otherwise
no-traffic circuit commands retain the base's existing law. Traffic-feasible
searched turns precede steering preferences; an unsafe held turn yields to a
feasible alternative. When no searched turn is feasible, selection maximizes the
worst traffic margin, with 2 m retarget hysteresis for an already-held turn.
This is best effort, not qualified recovery. Terrain recovery remains independent;
static candidate-path feasibility is still open. Invalid/low-speed predictions retain the
legacy response. These are approximate forecasts; the predicted vertical rate is
held only over the reaction interval, and neither model-error bounds nor arbitrary
player maneuvers are qualified. Diagnostic traces are optional, bounded and off by
default. Controller latch state v2 supports research checkpoint continuation and
refuses v1 states from the previous predictor.

## Implementation entry points

| File | Responsibility |
| --- | --- |
| [config.gd](../app/ai/companions/config.gd) | Bounded settings and explicit CLI overlay |
| [profile_loader.gd](../app/ai/companions/profile_loader.gd) | Launch-time validation of aircraft, controller, solver, field and engine qualification |
| [airspace.gd](../app/ai/companions/airspace.gd) | Continuous static circuit clearance and person/shelter footprint exclusions at admission |
| [traffic_index.gd](../app/ai/companions/traffic_index.gd) | Bounded swept-bounds candidate query, tested independently; runtime integration pending |
| [static_trajectory.gd](../app/ai/companions/static_trajectory.gd) | Continuous obstacle/protected-footprint and terrain clearance for bounded geometric paths; controller integration pending |
| [fleet_record.gd](../app/ai/companions/fleet_record.gd) | Fixed-roster capture manifest, common-clock monitoring and bounded existing per-session writers |
| [Aircraft](../app/data/ai/companions/aircraft/) and [field](../app/data/ai/companions/fields/) profiles | Source-bound Stik/Club profiles and measured circuit scope |
| [pilot.gd](../app/ai/companions/pilot.gd) | Float64 guidance, control demands and proximity response |
| [circuit_controller.gd](../app/ai/companions/circuit_controller.gd) | Source-bound original circuit guidance and legacy low-speed fallback |
| [manager.gd](../app/ai/companions/manager.gd) | Stable tick snapshots, population ownership, scenery-mask publication |
| [agent.gd](../app/ai/companions/agent.gd) | One external-driver session and its render/audio adapter |
| [observation_airdata.gd](../app/ai/companions/observation_airdata.gd) | Airspeed-only snapshot calculation, with a bit-parity regression against the authoritative physics airdata calculation |
| [flight_session.gd](../app/sim/flight_session.gd) | Validated external commands, spawn and single-tick seam |
| [presentation_context.gd](../app/render/crash/presentation_context.gd) | Explicit session/model/field and pose/wind inputs for the existing player crash director; companion attachment and global effect budgets pending |
| [main.gd](../app/main.gd) | Launch/refusal, deferred restart, status and checkpoint boundary |
| [companions_dialog.gd](../app/ui/companions_dialog.gd) | Draft settings; Home/Pause owners perform persistence |
