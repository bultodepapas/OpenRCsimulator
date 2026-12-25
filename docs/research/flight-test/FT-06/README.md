# FT-06: card v6, character tests and benchmark plans

2026-12-25 · **Status: card `ft-card-v6` and `bench.py` delivered. All twenty fixed-wing catalog aircraft flown on the native backend on Linux with the `character` plan. No pilot has reviewed the results.** [How to run it](../../../../research/flight-test/README.md#benchmarks-understand-an-aircraft) · [the tests](../../../../research/flight-test/README.md#card-v6-additions-ft-06) · full report: [fleet.md](fleet.md) · previous card: [FT-05](../FT-05/README.md).

## What it answers

Cards v1 to v5 measure whether the physics changed. FT-06 adds the questions a pilot asks about an aircraft: how slow and how fast it flies, how far it climbs straight up, how fast it dives, how tight it turns, what a small stick movement does, whether it holds knife-edge with and without rudder, how it behaves with the sticks released on vertical lines, and how fast it loses energy.

- **Twelve tests** in `card_character.gd`, each with parameters that can be set from the command line or a plan file.
- **Eight plans** in `research/flight-test/benchmarks/`, from `quick` to `full` (all 52 tests).
- **A report** in English or Spanish: one HTML page, a Markdown version and the values as JSON. Each sentence comes from a fixed rule applied to a valid result.

## Where the tests come from

| Source | What it shaped |
| --- | --- |
| [FAA AC 23-8C](https://www.faa.gov/documentLibrary/media/Advisory_Circular/AC_23-8C.pdf), flight test guide | Stalls entered from about 1.5 Vs with a slow deceleration: `slow_flight`, `flaps_effect` |
| [NASA CR-194608](https://ntrs.nasa.gov/api/citations/19940014975/downloads/19940014975.pdf), agility metrics | Time to bank, time to load factor and excess power: `roll_feel`, `pitch_feel`, the energy curve |
| [Dantsker et al., 2019](http://rtsl-edge.cs.illinois.edu/UAV/inc/FlightTestAutomation_AIAA-Aviation-2019.pdf) | Automated idle descents, stalls and control steps on aircraft of this size, so the card could be repeated on a real model |
| [F3A trimming chart](https://www.mat.uc.pt/~pedro/aeromodelismo/artigos/trimming.txt) and [Fly RC](https://www.flyrc.com/aerobatic-trimming/) | Hands-off up-lines and down-lines, and rudder coupling in knife-edge: `trim_lines`, the mixes in the report |
| [JATM 1150](https://jatm.com.br/jatm/article/download/1150/867/5960) | Read for flying-quality levels. Those levels are written for full-size aircraft, so the report does not grade with them |
| [RCUniverse discussion](https://www.rcuniverse.com/forum/aerodynamics-76/2697818-wing-loading.html) | Wing cube loading as a size-independent number for modellers. A convention, not a measurement |

[sources.json](sources.json) records the local copies.

## Results

| Aircraft | Stall km/h | Top km/h | Dive km/h | Take-off km/h | Thrust / weight | Vertical m | Full roll s | Turn radius m | Loop entry km/h | Knife-edge | Half energy s | Cube loading |
| --- | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| Ugly Stick | 35 | 118 | 160 | 53 | 1.46 | no limit | 2.9 | 16 | 45 | 100 % power | 2.4 | 9.1 |
| Ugly Stick · MAX-61FX | 36 | 137 | 178 | 54 | 1.89 | > 541 | 2.4 | 24 | 47 | 50 % power | 2.5 | 9.6 |
| Ugly Stick · MAX-55AX | 34 | 140 | – | 51 | 1.53 | no limit | 2.3 | 23 | 45 | – | 2.4 | 8.7 |
| Ugly Stick · FS-64V | 34 | 99 | 131 | 50 | 1.70 | no limit | 2.4 | 10 | 44 | 100 % power | 2.5 | 8.3 |
| Ugly Stick · Electric 6S | 33 | 122 | 168 | 51 | 1.44 | no limit | 2.8 | 9 | 43 | 100 % power | 2.5 | 8.2 |
| Great Planes Extra 300S .60 | 40 | 148 | 242 | 54 | 0.86 | 122 | 1.4 | 35 | 52 | no | 4.5 | 11.5 |
| Extra 300 EP | 29 | 102 | 141 | 40 | 1.68 | no limit | 0.7 | 18 | 38 | 100 % power | 2.2 | 9.6 |
| Big Gasser 123 | 46 | 160 | 209 | 63 | 2.09 | no limit | 1.1 | 48 | 59 | 100 % power | 2.8 | 9.2 |
| Mega Stick | 46 | 182 | 221 | 64 | 2.73 | no limit | 1.4 | 45 | 60 | 100 % power | 2.8 | 11.2 |
| Mega Stick · low wing | 46 | 182 | 221 | 65 | 2.66 | no limit | 1.4 | 64 | 60 | 100 % power | 2.9 | 11.4 |
| Mega Stick · 5° forward sweep | 45 | 182 | 220 | 62 | 2.75 | no limit | 0.9 | 37 | 59 | 100 % power | 2.8 | 11.1 |
| Mega Stick · 7.5° aft sweep | 47 | 182 | 224 | 65 | 2.53 | no limit | 3.0 | 60 | 62 | 100 % power | 3.0 | 12.0 |
| Mega Stick · extended wing | 38 | 168 | 207 | 38 | 2.53 | no limit | 3.2 | 37 | 50 | – | 2.5 | 6.6 |
| Mega Stick · biplane | 34 | 169 | 209 | 25 | 2.35 | no limit | 1.4 | 41 | 45 | no | 2.7 | 4.6 |
| Guaro3d Twin Porter RC | 34 | 96 | 159 | 50 | 1.76 | no limit | 2.2 | 23 | 44 | no | 2.0 | 11.3 |
| P-51D Mustang 1/4 | 56 | 210 | 314 | 77 | 1.12 | 406 | 3.7 | 33 | 73 | 100 % power | 5.7 | 13.4 |
| F4U-1D Corsair 1/4.5 | 53 | 224 | 297 | 74 | 1.30 | no limit | – | 81 | 69 | – | 5.8 | 12.4 |
| Vantage Jet | 70 | 263 | 393 | 97 | 0.82 | 398 | 1.1 | 67 | 91 | no | 5.5 | 19.4 |
| Turbo Lumber Evolution | 31 | 108 | 167 | 43 | 1.03 | 130 | 1.7 | 12 | 40 | no | 3.2 | 11.7 |
| MoonRunner X99 | 32 | 95 | 147 | – | 1.13 | 90 | 3.7 | 8 | 42 | no | 2.5 | 4.8 |

A dash means that no valid result exists, or that the roll was not finished in five seconds (Corsair). [fleet.md](fleet.md) gives the reasons. "> n" means that the aircraft was still climbing when the test ended.

## Findings

1. **The MAX-55AX Stik stops with a simulation fault above 17,000 rpm.** A full-throttle vertical dive or a full-throttle knife-edge without rudder reaches it, on both backends. The engine data in `app/data/glow/os_max_55ax_candidate.json` ends at that speed. The 61FX had the same fault, repaired for that engine only. Not repaired here; repaired later by [NITRO-2T-R1](../../glow-engines/NITRO-2T/README.md#speed-range-for-dives-nitro-2t-r1-2026-12-25).
2. **Load factors were too high on aircraft that carry liquid fuel.** The card divided by the reference mass, which leaves out the fuel of the Vantage Jet (11 %), the P-51 and the Corsair (1.7 %). Card v6 uses the mass flown at each instant. The Vantage Jet's loop peak falls from 9.01 to 8.11 g. The flights are the same; only the reported number was wrong. Earlier baselines keep the old values.
3. **The MoonRunner slips through its turns.** It has no rudder, and its radius is about 28 % larger than a coordinated turn at the same bank. It also cannot hold a vertical up-line.
4. **The MoonRunner dives faster at idle than at full throttle.** Past its pitch speed the propeller brakes.
5. **The Corsair does not finish a roll in five seconds at its cruise speed.** Full aileron gives 57 °/s to the left and 80 °/s to the right at 23 m/s, and about 120 °/s at 50 m/s.
6. **The .60 Extra 300S cannot hold knife-edge at any throttle flown,** even with full rudder, and climbs only a short vertical. Its static thrust is 0.86 of its weight.

## Verification

- **The 40 earlier tests fly the same.** Card v5 (frozen from `1a1cb39c0`) and card v6 compared at zero tolerance on three aircraft: Ugly Stick 0 changes, Corsair 12, Vantage Jet 12 of about 1,400 values each. The 24 changes are all load factors, from finding 2.
- **Repeatable.** The same plan flown twice on the P-51 gives 0 changes in 286 values.
- **Fleet.** 20 of 20 aircraft finished with exit 0 and no script errors, on the native backend with the pinned Godot 4.8-beta2. Most tests without a valid result are the aircraft's answer: no flaps, no power-on stall break, a stall not recovered, a line it cannot hold. The exceptions are the MAX-55AX fault in finding 1 and four holds that the pilot did not settle (knife-edge on the MAX-55AX, the Corsair and the extended-wing Mega Stick; the 45° cruise turn of the Twin Porter).
- **Cross-checks in every report.** Turn radius against V²/(g·tan bank), load factor against 1/cos bank, and drag while slowing against drag in the idle dive. The last one mixes two propeller states, so tens of percent are normal.
- `test_bench.py` (8 checks) and `test_run.py` (13 checks) pass.

## A mistake corrected on the way

The first version of `turn_envelope` started at each aircraft's cruise speed. It reported that the Vantage Jet stalls out of 70° turns, but at that bank its stall speed is already above its start speed, so the entry failed and not the aircraft. The test now enters at 0.9 Vmax, and the jet holds 80°. Every value here comes from the corrected test.

## Limits

- Model predictions on one platform, Linux. Nothing here is a measurement of a real aircraft.
- Words such as "gentle" or "quick" come from `LIMITS` in `character.py`. They are reading aids chosen for models of 1.3 to 3 m, not a published scale.
- The results include the pilot's technique, above all pull-out height, loop size and stall recovery.
- `Vs` estimates still use the reference mass, because changing them would change the flights of the earlier tests.
- Not covered: wind, crosswind landings, hover, harrier and torque rolls, helicopters and multirotors.
