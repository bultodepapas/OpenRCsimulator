# FT-07: card v7, practical tests and a report that explains

2026-12-25 · **Status: card `ft-card-v7` and the fuller report delivered. All twenty fixed-wing catalog aircraft flown with the whole card, on the native backend on Linux, with the battery a player gets. No pilot has reviewed the results.** [How to run it](../../../../research/flight-test/README.md#benchmarks-understand-an-aircraft) · [the tests](../../../../research/flight-test/README.md#card-v7-additions-ft-07) · full report: [fleet.md](fleet.md) · previous card: [FT-06](../FT-06/README.md).

## What it adds

- **Six tests** a club pilot would ask for: hanging on the propeller, slow nose-high flight, steady slips, releasing the sticks in a turn, one gust, and how long the tank or battery lasts.
- **The older tests in the report.** Cards v3 to v5 measured snap rolls, stall turns, crossed-control stalls, engine failure and more, but the FT-06 report never mentioned them. It now does, grouped by what the pilot is doing.
- **Why it flies this way.** Lift coefficient at the stall, load available at top speed, drag against thrust, what limits the tight turn, roll helix angle, gust relief and where the battery's power goes.
- **Drawings to scale** of the loop and the tightest level turn, against the fleet.
- **What changed.** With `--baseline`, each aircraft lists the report numbers that moved and what else differed between the runs.
- **The player's battery.** `bench.py` flies the finite pack, as the game does. FT-06 flew a constant source.
- **Two plans:** `field` (runway and wind) and `safety` (when things go wrong).

## Where the tests come from

| Source | What it shaped |
| --- | --- |
| [NACA Report 1206](https://ntrs.nasa.gov/api/citations/19930090988/downloads/19930090988.pdf), Pratt and Walker | One-minus-cosine gust, relieved because the aircraft rises with it: `gust` and its check |
| [NACA Report 755](https://ntrs.nasa.gov/api/citations/19930091834/downloads/19930091834.pdf), Gilruth | Roll helix angle pb/2V of at least 0.07 for full-size aircraft, quoted as a reference only |
| [AIAA-82-0406](https://eaa.org/-/media/Files/EAA/EducationResources/SportAviation/2020-12-01-Brent-Jett-180-Back.ashx), Jett | A 45° bank loses the least height when turning back without an engine: compared with `glide_turn` |
| [AIAA 2010-7638](https://m-selig.web.engr.illinois.edu/pubs/Selig-2010-AIAA-2010-7638-PropAeroSim.pdf), Selig | Propeller wake governs hover-like flight: when `hover` is skipped, and when its torque-roll rate is left out |

Files, hashes and how far each was read: [sources.json](sources.json).

## Results

| Aircraft | Stall km/h | Top km/h | Dive km/h | Take-off km/h | Thrust / weight | Vertical m | Full roll s | Turn radius m | Loop entry km/h | Knife-edge | Half energy s | Longest flight min | Crosswind km/h | Cube loading |
| --- | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| Ugly Stick | 35 | 118 | 160 | 53 | 1.46 | no limit | 2.9 | 16 | 45 | 100 % power | 2.4 | – | 17 | 9.1 |
| Ugly Stick · MAX-61FX | 36 | 137 | 178 | 54 | 1.89 | > 541 | 2.4 | 24 | 47 | 50 % power | 2.5 | 74 | 18 | 9.6 |
| Ugly Stick · MAX-55AX | 34 | 140 | – | 51 | 1.53 | no limit | 2.3 | 23 | 45 | – | 2.4 | 86 | 17 | 8.7 |
| Ugly Stick · FS-64V | 34 | 99 | 131 | 50 | 1.70 | no limit | 2.4 | 10 | 44 | 100 % power | 2.5 | 84 | 17 | 8.3 |
| Ugly Stick · Electric 6S | 33 | 127 | 174 | 52 | 1.58 | no limit | 2.8 | 12 | 43 | 100 % power | 2.4 | 82 | 16 | 8.2 |
| Great Planes Extra 300S .60 | 40 | 148 | 242 | 54 | 0.86 | 122 | 1.4 | 35 | 52 | no | 4.5 | 59 | 19 | 11.5 |
| Extra 300 EP | 29 | 106 | 146 | 40 | 1.80 | no limit | 0.7 | 20 | 38 | 100 % power | 2.1 | 62 | 20 | 9.6 |
| Big Gasser 123 | 46 | 160 | 209 | 63 | 2.09 | no limit | 1.1 | 48 | 59 | 100 % power | 2.8 | 84 | 31 | 9.2 |
| Mega Stick | 46 | 182 | 221 | 64 | 2.73 | no limit | 1.4 | 45 | 60 | 100 % power | 2.8 | 82 | 24 | 11.2 |
| Mega Stick · low wing | 46 | 182 | 221 | 65 | 2.66 | no limit | 1.4 | 64 | 60 | 100 % power | 2.9 | 82 | 24 | 11.4 |
| Mega Stick · 5° forward sweep | 45 | 182 | 220 | 62 | 2.75 | no limit | 0.9 | 37 | 59 | 100 % power | 2.8 | 83 | 23 | 11.1 |
| Mega Stick · 7.5° aft sweep | 47 | 182 | 224 | 65 | 2.53 | no limit | 3.0 | 60 | 62 | 100 % power | 3.0 | 80 | 25 | 12.0 |
| Mega Stick · extended wing | 38 | 168 | 207 | 38 | 2.53 | no limit | 3.2 | 37 | 50 | – | 2.5 | 88 | 13 | 6.6 |
| Mega Stick · biplane | 34 | 169 | 209 | 25 | 2.35 | no limit | 1.4 | 41 | 45 | no | 2.7 | 91 | 17 | 4.6 |
| Guaro3d Twin Porter RC | 34 | 100 | 159 | 50 | 1.77 | no limit | 2.2 | 25 | 44 | no | 1.9 | 42 | 15 | 11.3 |
| P-51D Mustang 1/4 | 56 | 210 | 314 | 77 | 1.12 | 406 | 3.7 | 33 | 73 | 100 % power | 5.7 | 84 | 29 | 13.4 |
| F4U-1D Corsair 1/4.5 | 53 | 224 | 297 | 74 | 1.30 | no limit | – | 81 | 69 | – | 5.8 | 88 | – | 12.4 |
| Vantage Jet | 70 | 263 | 393 | 97 | 0.82 | 398 | 1.1 | 67 | 91 | no | 5.5 | 20 | 26 | 19.4 |
| Turbo Lumber Evolution | 31 | 112 | 169 | 44 | 1.11 | > 200 | 1.7 | 12 | 40 | no | 3.0 | 65 | 12 | 11.7 |
| MoonRunner X99 | 32 | 102 | 147 | – | 1.31 | 123 | 3.7 | 8 | 42 | no | 2.4 | 74 | 0 | 4.8 |

A dash means no valid result; [fleet.md](fleet.md) gives the reasons.

## What the fleet teaches

1. **Stopping the engine costs a combustion aircraft 29 to 53 % of its glide.** At idle the propeller still pulls. The MAX-55AX Stik goes from 14.3 to 7.3 to 1, the Big Gasser from 6.3 to 4.2, the P-51 from 11.1 to 7.2. Practising dead-stick landings at idle flatters these aircraft.
2. **Turning back costs least at 45° of bank** in ten of the twelve aircraft that flew the figure, as Jett's analysis predicts, and at 30° in the Twin Porter and the Turbo Lumber (30, 45 and 60° were flown). It costs 13 to 35 m in the glow and gasoline aircraft and 47 m in the jet at idle, without the time to react or line up.
3. **Released in a 20° turn, only the MoonRunner levels itself both ways.** The five Ugly Sticks level from the left and keep the bank to the right. Eight aircraft tighten both ways. Letting go of the sticks is not a recovery.
4. **Full throttle without elevator takes 17 of 20 aircraft past inverted** within 30 s, the MoonRunner in 4.0 s. The Extra 300S .60, the Twin Porter and the P-51 stay below that.
5. **A gust adds load in proportion to its speed.** From 1 to 6 m/s it stays linear in every aircraft: 0.12 to 0.20 g for each m/s at cruise. An aircraft that only rises with the gust would feel more; the flown load is 13 to 47 % lower, because the nose also turns to the wind. If the gust came all at once, the simple formula gives three to six times more.
6. **A fresh battery flies faster than the constant source.** The pack starts above its nominal voltage. The MoonRunner gains 8 km/h of top speed and 38 % of vertical height, the Turbo Lumber 53 %. FT-06 numbers for the five electric aircraft were therefore low for the start of a flight.
7. **Few aircraft turn at the limit of the wing.** In the tightest level turn flown, only the FS-64V Stik and the MoonRunner use more than 80 % of their lift. Eleven others held 80°, the steepest bank tested. Seven lost the 75 or 80° turn with lift to spare; the test does not tell power from control there.

## Open questions about the model

These need a look at the aircraft or a measurement. FT-07 changes no aircraft data.

- **Part-throttle fuel use.** The glow Stiks stay up 74 to 86 minutes at 1.3 Vs, because they use 8 to 16 times less fuel than at full throttle. Pilots size a 12 oz tank for about ten minutes of mixed flying. Later research found [measurements that make this plausible](../../glow-engines/published-bench-tests.md#fuel-in-ordinary-flying): the model may use about 20 % too little at low power, and pilots simply use more throttle.
- **A propeller that stands still has no drag in the model.** The electric aircraft and the Ugly Stick reference glide 8 to 14 to 1 without power, better than a real one would, and turn back on less height. [FT-04](../FT-04/README.md) found this first; the report now says so for each aircraft. [FWU-44a](../../fixed-wing-unification/FWU-44a-stopped-propeller.md) repaired the five electric aircraft afterwards, and their glides are now 5 to 9 to 1. The tables here keep the campaign results. The Ugly Stick 60 reference still lacks the drag.
- **No aircraft completes a snap roll** within 45° on both sides, and only the Big Gasser and the Extra 300 EP made a clean stall turn, once in four tries each. The pilot or the model may be the cause.
- **The Corsair cannot hold a straight slip** at 1.4 Vs, even with a quarter of its rudder: its ailerons spend 71 % of the time at the stop.
- **The P-51 does not recover above 60 m** from a stall with left rudder and crossed ailerons.
- **Most models have no propeller wake over the wing,** and the Twin Porter, the MoonRunner and the jet have none over the tail. Their hover and torque roll cannot be judged.
- **The MAX-55AX stopped with a simulation fault** above 17,000 rpm in this campaign ([FT-06](../FT-06/README.md#findings)). [NITRO-2T-R1](../../glow-engines/NITRO-2T/README.md#speed-range-for-dives-nitro-2t-r1-2026-12-25) repaired it afterwards; the tables above keep the campaign results.

## Hover and harrier

| Result | Aircraft |
| --- | --- |
| Hangs for 12 s | Five Ugly Sticks, Extra 300 EP, Big Gasser, Mega Stick |
| This pilot loses it | P-51, Corsair, Turbo Lumber and the other five Mega Sticks |
| Skipped: too little thrust | Extra 300S .60, Vantage Jet |
| Skipped: no wake on the tail in the model | Twin Porter, MoonRunner |

A sweep of nose attitudes from 15 to 60° (160 passes) found level nose-high flight in five aircraft only, never above 24°: Extra 300 EP, Big Gasser, Turbo Lumber, MoonRunner and the aft-swept Mega Stick. Everywhere else a wing let go first. Real aerobatic models fly steeper harriers, so this is a limit of this pilot or of the post-stall model, not a result about the aircraft.

## Verification

- **The 52 earlier tests are unchanged.** The 29 tests of the FT-06 fleet run compare at zero tolerance on all twenty aircraft: 0 changes in 16,051 values. The other earlier tests use the same code and were not compared one by one.
- **Same numbers on two processors.** Eight aircraft flown with the whole card on an Intel i5-10500 and an AMD Ryzen 5 5500: 0 changes in 14,580 values.
- **Fleet.** 20 of 20 aircraft finished with exit 0 and no script errors, from commit `a1dc29cb8`, on the native backend with the pinned Godot 4.8-beta2. The whole card took under seven minutes with 11 jobs on the Ryzen. Repeating it changed 0 values. The report was written again afterwards with later wording; the flights are the same.
- **Checks.** `test_bench.py` 17, `test_run.py` 15, and the two readers that accept the new card.
- **Report.** Looked at in a desktop and a phone width, in light and dark colors.

## Mistakes corrected on the way

- A plan that ended with `gust` was rejected, because the calm-air setting was still waiting for a reset. The test now resets the session.
- The rudder sentence said that the Ugly Stick rolls against its rudder. It had rolled 218° the right way, and the recorded bank wraps at 180°. The report now follows the roll rate.
- The first `endurance` flights sank slowly and used too little power. The hold now starts from the solved level attitude, and every row is level to within 0.1 m/s.
- A draft of the report said that the engine limits most tight turns. The lift used does not prove that, so it now says only what was measured.

## Limits

- Model predictions on one operating system, Linux. Nothing here is a measurement of a real aircraft.
- `endurance` leaves out take-off, climbs and, for a battery, the change of current as the voltage falls.
- The gust is one shape from two directions, at cruise speed. There is no turbulence and no landing in a crosswind.
- The results include the pilot's technique, above all recoveries, snap rolls, stall turns, hover and harrier.
