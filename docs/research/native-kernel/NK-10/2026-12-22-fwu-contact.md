# FWU-61 · Hull contact and wheel support · 22 December 2026

Primis dropped from 12 over-budget runs to zero in sustained inverted
contact. The reduced 61FX left just **11.12 µs** of margin in its slower
run. On DEVIL the first campaign missed budget twice on the Corsair.
All 16 runs met budget on a quieter repeat with the same build.

## Why the session changed

The [original ledger](2026-12-22-fwu-hull.md#contact-costs) measured
163 µs per 61FX tick on Primis in event validation alone. The
[normalizer](../../../../app/physics/aircraft_contact_contract.gd) had
already verified the hull bindings, point indices and unique active and
ended IDs. The [journal builder](../../../../app/sim/aircraft_contact_events.gd)
now uses those results and checks finite measurements as it copies them.
It still emits every accepted tick's contacts. Both native and reference
flights use this journal. The native stage, contact forces, substeps and
crash thresholds stayed unchanged.

Restore and damage input still require full checks. In v2 wheel support
records, positive compression means new or persistent support and zero
means ended. Previously a contradictory restore could create a false
persistent contact or an extra release. A held frame peak could also
mask zero compression on a persistent sample. Both paths now refuse
these records. Valid producer output is unchanged. A three-probe test
covers all 64 pairs of active sets. A separate comparison of the ordered
results, including detached vectors, yielded identical serialized bytes.

## Sustained hull timing

Each pair gives the p95 of 20 consecutive 120-tick means in µs per
complete tick, one value per timer-off flight. Apply the
[500 µs budget](../../../../ROADMAP.md#phase-h--state-contract-and-measured-headroom)
to each run. Change compares the two medians. Reduced Stiks omit
slipstream, propeller normal force and P-factor. Two repeats give
limited precision.

| Host | Aircraft | Before | After | Change |
| --- | --- | ---: | ---: | ---: |
| Primis | Ugly Stik | 579.4 / 553.1 | 407.1 / 412.7 | −27.6% |
| Primis | Ugly Stik reduced | 584.4 / 588.2 | 422.4 / 393.2 | −30.4% |
| Primis | Stik 61FX | 665.1 / 629.0 | 473.0 / 481.9 | −26.2% |
| Primis | Stik 61FX reduced | 640.2 / 662.4 | 475.2 / 488.9 | −26.0% |
| Primis | Stik 6S pack | 606.9 / 590.3 | 431.6 / 421.0 | −28.8% |
| Primis | Stik 6S pack reduced | 566.3 / 613.2 | 434.4 / 450.7 | −25.0% |
| Primis | Corsair | 467.6 / 474.5 | 361.7 / 375.8 | −21.7% |
| Primis | Avanti | 439.8 / 430.9 | 359.7 / 358.6 | −17.5% |
| DEVIL | Ugly Stik | 373.4 / 380.7 | 277.5 / 276.1 | −26.6% |
| DEVIL | Ugly Stik reduced | 371.8 / 374.7 | 278.3 / 275.5 | −25.8% |
| DEVIL | Stik 61FX | 433.3 / 435.4 | 330.7 / 324.7 | −24.6% |
| DEVIL | Stik 61FX reduced | 432.6 / 422.3 | 326.7 / 322.6 | −24.1% |
| DEVIL | Stik 6S pack | 390.9 / 386.6 | 304.9 / 303.2 | −21.8% |
| DEVIL | Stik 6S pack reduced | 397.8 / 396.4 | 303.7 / 301.5 | −23.8% |
| DEVIL | Corsair | 299.2 / 293.9 | 252.8 / 250.3 | −15.2% |
| DEVIL | Avanti | 288.9 / 288.2 | 250.6 / 242.7 | −14.5% |

The [Primis baseline](2026-12-22-fwu-contact-primis-before.csv)
and [candidate](2026-12-22-fwu-contact-primis.csv) ran in one exclusive
turn on the i5-9500T. Individual ticks still reached 2,029 µs after the
change, up from 1,518 µs. The highest individual-tick p95 fell from
694 to 515 µs. The batch budget does not bound individual ticks.

DEVIL compares the [earlier Ryzen 9 5900X baseline](2026-12-22-fwu-windows-hull.csv)
with the [full repeat](2026-12-22-fwu-contact-windows.csv). In the
[first candidate campaign](2026-12-22-fwu-contact-windows-first.csv)
Corsair reached 842.22 and 1,488.35 µs with a 212,145 µs single tick.
Avanti also slowed to 424.93 and 368.76 µs. Other CPU work was visible
afterwards. Its contribution during the runs is unknown. The largest
single tick on the repeat was 888 µs.

## Verification and limits

Use the same [inverted fixture](../../../../research/native-kernel/ledger/README.md#sustained-hull-contact)
and [Windows setup](2026-12-22-fwu-windows.md#verification), including
the 61FX −0.10 rad start. Run `e6a3694e6` before and overlay just
`app/physics/aircraft_contact_contract.gd`, `app/sim/aircraft_contact_events.gd`
and `app/economy/incident.gd` from `a8e474583` afterwards. This isolates
the aircraft changes from concurrent ground-vehicle work. The solver
SHA-256 changed from
`bad5c90d6c36d02e7d5abedfc995a18941d1b81a7f1aa97f8074edf8ef50623d`
to `dfa728e649302c8658c0da34ac14178885aae55851f302460d9178ea5f7a4ac5`.

Each headless Godot 4.8-beta2 campaign used production trim at 240 Hz,
2,400 settling ticks and 2,400 sampled ticks. Two timer-off flights,
one timed flight and one force witness per configuration gave 76,800
sampled native stage answers with zero faults. Both Windows attempts
also passed native stage (104), session (368) and replay (319) checks.
The reducer reproduced the CSVs and a separate calculation reproduced
every batch p95. Comparing within each platform across solver identities
gave identical aircraft inputs, solved starts, trajectory fingerprints
and all 19,200 unrounded contact endpoints per campaign. The Windows and
Linux worlds differ.

## Takeoff, landing and crash checks

- [Takeoff roll](../../../../app/tests/test_takeoff_roll.gd) released every
  anchor. The Ugly Stik lifted off at 2.575 s, 27.89 m and 22.27 m/s.
  The one-dimensional integral using the flight's pitch gave 28.02 m.
  The fixed-attitude prediction was 31.06 m.
- [Level drops](../../../../app/tests/test_touchdown.gd) at 0.5, 1 and
  2 m/s gained no energy in a tick. Restitution ranged from 0.304 to
  0.322. The worst 240 to 480 Hz difference in the test's combined
  height and vertical speed metric was 0.0000493 against 0.0002.
- [Approaches](../../../../app/tests/test_landing_maneuver.gd) with
  tail wake in both directions at 240 and 480 Hz completed without
  a crash or fault. At 240 Hz the east and west rollouts were 86.26
  and 86.32 m. Across all four flights wheel sink stayed below 0.346 m/s,
  compression below 35.50 mm and runway margin above 5.37 m. All held
  idle at rest for at least 2 s. Refinement moved touchdown by at most
  4.79 cm and the stop by at most 3.57 cm. Initial penetration was
  rejected before stepping.
- With [soft contacts](../../../../app/tests/test_soft_contacts.gd)
  enabled, a Stik wingtip brush reached 6.2 mm penetration and continued.
  The Avanti belly slide at 1 m/s sink slowed to 0.04 m/s in 6 s.
  A 10 m/s nose-in identified the spinner and terminated on impact.
  Deep crush terminated independently of speed.
- The [rotating impact test](../../../../app/tests/test_dynamic_mass_contact.gd)
  separates point velocity about the datum from effective mass about
  the center of gravity. At 3 m/s normal speed, 3 kg effective mass and
  4 kg total mass, both formulations gave 3.375 J/kg before rebound.
  Tangential motion at 80 m/s did not turn a 1 m/s brush into a crash.
  Persistent contact did not count a second impact.

The 21 focused headless scripts passed 3,595 checks including 319
[native replay](../../../../app/tests/test_native_replay.gd) checks.
The [native clearance test](../../../../app/tests/test_native_clear_contact.gd)
matched reference bookkeeping in 33,000 random steps. Fifteen parked,
taxi and takeoff sequences matched byte for byte each tick across the
two native reach settings and the reference. The
[native hull comparison](../../../../app/tests/test_native_hull_rows.gd)
observed loaded contacts on the Corsair and Turbo Lumber. These are
separate from the timing flights.

The [soft-hull terminal test](../../../../app/physics/hull_contact.gd)
needs penetration at the accepted endpoint. A rotating probe can enter
and leave between two clear endpoints. Reconstructing a crossing from
poses for an observed impact does not resolve that case. The level
[61FX drop](2026-12-22-fwu-hull.md#what-carried-the-aircraft) also remains
unsupported. These tests establish software behavior only. Impact
timing costs, physical calibration, pilot acceptance and the rest of
Gate P remain open.
