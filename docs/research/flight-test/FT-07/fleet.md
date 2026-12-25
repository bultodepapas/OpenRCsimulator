# Aircraft character

Predictions of the simulator's model, not measurements of a real aircraft. ft-card-v7, commit `a1dc29cb8b`.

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

## Ugly Stick

### Speed and energy

- **Speeds.** It stalls at 35 km/h and reaches 118 km/h level: top speed is 3.4 times the stall, a normal speed range.
- **Dive.** Straight down it reaches 160 km/h and stops accelerating. Leave 44 m to pull out.
- **Vertical.** It climbs straight up without limit and settles at 57 km/h.
- **Energy.** It slows down at once. With the throttle closed it loses half its energy in 2.4 s. Best glide is 9.1 to 1.

### Slow flight and stall

- **Slow flight.** Under power it still holds height at 35 km/h, with the nose 12° up.
- **Stall.** The stall bites: 82° of bank to the left in the first second and 34 m lost before it flies again.
- **Stall in a turn.** Pulled too hard in a 45° turn it tightens into the turn, 58° in the first second, and loses up to 25 m.
- **Stall with crossed controls.** Half rudder with opposite aileron makes the stall worse: it rolls 131° in the first second and loses up to 134 m. Do not do it on final.
- **Spin.** It spins, losing about 31 m per turn, and comes out within 0.2 turns.

### Everyday handling

- **Pitch.** At cruise speed, 10 % of elevator adds 0.3 g. At 50 % the wing stalls: pull gently.
- **Roll.** Calm in roll: a full roll takes 2.9 s at cruise speed, and it turns 18° more after you centre the stick.
- **Rudder.** Rudder alone rolls it the same way: 218° of bank in under three seconds, with up to 24° of sideslip.
- **Everyday turns.** A 30° turn is 71 m across and takes 15 s; it costs 1.8 km/h and 12 % of elevator.
- **Tight turns.** At full throttle it holds 80° of bank without sinking: 16 m of radius, 6.3 g and 110° per second.
- **Throttle.** Opened to full throttle without touching the elevator, it pulls up so hard that it goes past inverted in 6.0 s. Add power with some down elevator ready.
- **Hands off in level flight.** After a touch of elevator and aileron, ten seconds alone leave it at 8° of bank and 0.5 m below its height.
- **Hands off in a turn.** Released at 20° of bank, to the right it keeps the bank, to the left it levels itself. The worst side loses 9 m in ten seconds.

### Aerobatics

- **Loop.** From 80 % of top speed a tight loop is 44 m tall and takes 4.6 s. The slowest clean loop starts at 45 km/h.
- **Outside loop.** It completes an outside loop, 48 m deep, reaching -3.7 g.
- **Immelmann and split S.** An Immelmann gains 40 m. A split S from cruise speed loses 38 m: have more than that below you.
- **Slow and point rolls.** A 4.3 s slow roll wanders 1.6 m in height with corrections. In a four-point roll it overshoots a stop by up to 6°.
- **Snap roll.** The snap starts, at up to 281° per second, but the rotation dies 288° before the turn is complete on its worse side.
- **Knife-edge.** With rudder it holds knife-edge from 100 % throttle, using 22 % of the rudder stick. Without rudder it loses 10 m in 1.2 s. The rudder also rolls it the same way: 137 % of the rudder's stick in aileron corrects it. It pulls toward the belly: a 5 % mix of up elevator corrects it.
- **Inverted.** Upside down it needs 6 % of down elevator to stay level.
- **Stall turn.** This pilot got no clean pivot in 4 tries: full rudder at walking pace was not enough by itself.
- **Hands off on vertical lines.** The nose drifts going up 6° per second toward the canopy; going down 16° per second toward the canopy.
- **Hover.** It hangs on the propeller at 77 % throttle, holding 54 % of aileron against the engine torque. The torque-roll rate is left out: this model has no propeller wake over the wing to slow it.
- **Harrier.** This pilot could not hold a harrier: a wing let go first.

### Field and wind

- **Take-off and landing.** It lifts off at 53 km/h after 12 m. Come in at 45 km/h; it then rolls 83 m.
- **Going around.** Going around from 3 m it dips to 1.6 m and is back at 15 m in 3.4 s, even opening the throttle slowly.
- **Crosswind.** In a steady slip at 49 km/h it holds its track against 17 km/h of crosswind, with 14° of bank.
- **Gusts.** A gust of 11 km/h from below adds 0.55 g and lifts it 1.8 m. The same gust from the side tips it 8°, sticks released.

### When the engine stops

- **Engine out in the climb.** If the engine stops in a full-power climb, 2.0 s without lowering the nose ends in a stall and 111 m lost ten seconds after the cut.
- **Turning back.** With the engine stopped, turning around costs at least 10 m, at 45° of bank.
- **Dead-stick landing.** It glides 10.3 to 1 with the engine stopped at 49 km/h and touches at 48 km/h. The propeller stands still and this model gives it no drag, so a real one glides less.

### Why it flies this way

- **Why it stalls there: CL max 1.06.** Each dm² of wing carries 62 g, and this is the most the wing can lift. With 20 % less weight the stall would drop from 35 to 31 km/h.
- **How hard it can pull: 11 g.** The load the wing can make at top speed before it stalls: the square of top speed over stall speed. Pull with care when fast. The simulator does not check whether the real structure would hold.
- **What stops it accelerating: 64 %.** Drag at top speed as a share of its weight. Standing still the engine pulls 146 % of the weight, but the propeller or fan loses thrust with speed until both meet.
- **Lift used in the tight turn: 58 %.** Of the most the wing can give, in the tightest level turn. It held the steepest bank tested, so it may turn tighter.
- **How well the ailerons work: 0.160.** The wing tip's sideways speed over flight speed at full aileron (pb/2V). It compares aircraft of any size and speed. For full-size aircraft NACA asked for at least 0.07.
- **How it takes a gust: 0.55 g.** If the same gust hit all at once it would add 2.0 g. This one builds up in 0.5 s, and the aircraft starts rising with it in 0.15 s. Simple theory for that gives 0.70 g; turning its nose to the wind changes it a little.

### Checks and gaps

- _Turn radius against V²/(g·tan bank), worst turn: -7.4 %._
- _Load factor against 1/cos bank, worst turn: 7.1 %._
- _Drag from slowing down against drag from the idle dive (the idling propeller pushes in one and brakes in the other: tens of % are normal): 12.9 %._
- _Load of the gust from below against an aircraft that only rises with it (turning its nose to the wind relieves it: 10 to 50 % less is normal): -21.3 %._
- No valid result: flaps_effect (this aircraft has no flaps); endurance (this aircraft's fuel use is not modelled).

## Ugly Stick · MAX-61FX

### Speed and energy

- **Speeds.** It stalls at 36 km/h and reaches 137 km/h level: top speed is 3.8 times the stall, a wide speed range.
- **Dive.** Straight down it reaches 178 km/h and stops accelerating. Leave 54 m to pull out.
- **Vertical.** From 123 km/h it goes 541 m straight up in 25 s and is still climbing at 68 km/h.
- **Energy.** It slows down at once. With the throttle closed it loses half its energy in 2.5 s. Best glide is 12.5 to 1.
- **Endurance.** Level at 47 km/h it stays up 74 min and 4.7 min at full throttle, keeping 20 % in reserve. A normal flight falls in between. The slow figure rests on the engine model's part-throttle fuel use, which has not been checked against a measurement.

### Slow flight and stall

- **Slow flight.** Under power it still holds height at 36 km/h, with the nose 12° up.
- **Stall.** The stall bites: 85° of bank to the left in the first second and 31 m lost before it flies again.
- **Stall in a turn.** Pulled too hard in a 45° turn it tightens into the turn, 62° in the first second, and loses up to 23 m.
- **Stall with crossed controls.** Half rudder with opposite aileron makes the stall worse: it rolls 55° in the first second and loses up to 21 m. Do not do it on final.
- **Spin.** It spins, losing about 31 m per turn, and comes out within 0.4 turns.

### Everyday handling

- **Pitch.** At cruise speed, 10 % of elevator adds 0.5 g. None of the pulls stalled the wing.
- **Roll.** Calm in roll: a full roll takes 2.4 s at cruise speed, and it turns 19° more after you centre the stick.
- **Rudder.** Rudder alone rolls it the same way: 252° of bank in under three seconds, with up to 25° of sideslip.
- **Everyday turns.** A 30° turn is 135 m across and takes 21 s; it costs 0.8 km/h and 6 % of elevator.
- **Tight turns.** At full throttle it holds 80° of bank without sinking: 24 m of radius, 6.0 g and 90° per second.
- **Throttle.** Opened to full throttle without touching the elevator, it pulls up so hard that it goes past inverted in 8.1 s. Add power with some down elevator ready.
- **Hands off in level flight.** After a touch of elevator and aileron, ten seconds alone leave it at 9° of bank and 2.3 m below its height.
- **Hands off in a turn.** Released at 20° of bank, to the right it keeps the bank, to the left it levels itself. The worst side loses 14 m in ten seconds.

### Aerobatics

- **Loop.** From 80 % of top speed a tight loop is 46 m tall and takes 4.1 s. The slowest clean loop starts at 47 km/h.
- **Outside loop.** It completes an outside loop, 52 m deep, reaching -3.8 g.
- **Immelmann and split S.** An Immelmann gains 43 m. A split S from cruise speed loses 36 m: have more than that below you.
- **Slow and point rolls.** A 4.1 s slow roll wanders 1.5 m in height with corrections. In a four-point roll it overshoots a stop by up to 5°.
- **Snap roll.** The snap starts, at up to 328° per second, but the rotation dies 126° before the turn is complete on its worse side.
- **Knife-edge.** With rudder it holds knife-edge from 50 % throttle, using 53 % of the rudder stick. Without rudder it loses 10 m in 1.2 s. The rudder also rolls it the same way: 82 % of the rudder's stick in aileron corrects it.
- **Inverted.** Upside down it needs 7 % of down elevator to stay level.
- **Stall turn.** This pilot got no clean pivot in 4 tries: full rudder at walking pace was not enough by itself.
- **Hands off on vertical lines.** The nose drifts going up 6° per second toward the canopy; going down 13° per second toward the canopy.
- **Hover.** It hangs on the propeller at 44 % throttle, holding 53 % of aileron against the engine torque. The torque-roll rate is left out: this model has no propeller wake over the wing to slow it.
- **Harrier.** This pilot could not hold a harrier: a wing let go first.

### Field and wind

- **Take-off and landing.** It lifts off at 54 km/h after 13 m. Come in at 47 km/h; it then rolls 84 m.
- **Going around.** Going around from 3 m it dips to 1.4 m and is back at 15 m in 3.4 s, even opening the throttle slowly.
- **Crosswind.** In a steady slip at 50 km/h it holds its track against 18 km/h of crosswind, with 14° of bank.
- **Gusts.** A gust of 11 km/h from below adds 0.51 g and lifts it 1.7 m. The same gust from the side tips it 6°, sticks released.

### When the engine stops

- **Engine out in the climb.** If the engine stops in a full-power climb, 2.0 s without lowering the nose ends in a stall and 81 m lost ten seconds after the cut.
- **Turning back.** With the engine stopped, turning around costs at least 16 m, at 45° of bank.
- **Dead-stick landing.** It glides 6.6 to 1 with the engine stopped at 50 km/h and touches at 48 km/h. At idle the propeller still helps: 12.5 to 1.

### Why it flies this way

- **Why it stalls there: CL max 1.05.** Each dm² of wing carries 65 g, and this is the most the wing can lift. With 20 % less weight the stall would drop from 36 to 32 km/h.
- **How hard it can pull: 14 g.** The load the wing can make at top speed before it stalls: the square of top speed over stall speed. Pull with care when fast. The simulator does not check whether the real structure would hold.
- **What stops it accelerating: 71 %.** Drag at top speed as a share of its weight. Standing still the engine pulls 189 % of the weight, but the propeller or fan loses thrust with speed until both meet.
- **Lift used in the tight turn: 43 %.** Of the most the wing can give, in the tightest level turn. It held the steepest bank tested, so it may turn tighter.
- **How well the ailerons work: 0.130.** The wing tip's sideways speed over flight speed at full aileron (pb/2V). It compares aircraft of any size and speed. For full-size aircraft NACA asked for at least 0.07.
- **How it takes a gust: 0.51 g.** If the same gust hit all at once it would add 2.6 g. This one builds up in 0.5 s, and the aircraft starts rising with it in 0.12 s. Simple theory for that gives 0.77 g; turning its nose to the wind changes it a little.
- **What speed costs: 16.1 times.** Fuel or charge used per minute at full throttle, against the slowest speed tested (47 km/h).

### Checks and gaps

- _Turn radius against V²/(g·tan bank), worst turn: 3.2 %._
- _Load factor against 1/cos bank, worst turn: -3.5 %._
- _Drag from slowing down against drag from the idle dive (the idling propeller pushes in one and brakes in the other: tens of % are normal): -23.0 %._
- _Load of the gust from below against an aircraft that only rises with it (turning its nose to the wind relieves it: 10 to 50 % less is normal): -33.8 %._
- No valid result: stall_power_on (no stall break within 40 s); knife_edge_full_rudder (left 100 %: bank -78.0°, vertical speed 19.69 m/s, rudder saturated 96 % ); flaps_effect (this aircraft has no flaps).

## Ugly Stick · MAX-55AX

### Speed and energy

- **Speeds.** It stalls at 34 km/h and reaches 140 km/h level: top speed is 4.0 times the stall, a wide speed range.
- **Vertical.** It climbs straight up without limit and settles at 44 km/h.
- **Energy.** It slows down at once. With the throttle closed it loses half its energy in 2.4 s. Best glide is 14.3 to 1.
- **Endurance.** Level at 45 km/h it stays up 86 min and 5.4 min at full throttle, keeping 20 % in reserve. A normal flight falls in between. The slow figure rests on the engine model's part-throttle fuel use, which has not been checked against a measurement.

### Slow flight and stall

- **Slow flight.** Under power it still holds height at 34 km/h, with the nose 12° up.
- **Stall.** The stall bites: 79° of bank to the left in the first second and 24 m lost before it flies again.
- **Stall in a turn.** Pulled too hard in a 45° turn it may roll either way, 55° in the first second, and loses up to 21 m.
- **Stall with crossed controls.** Half rudder with opposite aileron makes the stall worse: it rolls 52° in the first second and loses up to 18 m. Do not do it on final.
- **Spin.** It spins, losing about 26 m per turn, and comes out within 0.4 turns.

### Everyday handling

- **Pitch.** At cruise speed, 10 % of elevator adds 0.5 g. None of the pulls stalled the wing.
- **Roll.** Calm in roll: a full roll takes 2.3 s at cruise speed, and it turns 19° more after you centre the stick.
- **Rudder.** Rudder alone rolls it the same way: 255° of bank in under three seconds, with up to 25° of sideslip.
- **Everyday turns.** A 30° turn is 136 m across and takes 22 s; it costs 0.6 km/h and 6 % of elevator.
- **Tight turns.** At full throttle it holds 80° of bank without sinking: 23 m of radius, 6.1 g and 91° per second.
- **Throttle.** Opened to full throttle without touching the elevator, it pulls up so hard that it goes past inverted in 8.8 s. Add power with some down elevator ready.
- **Hands off in level flight.** After a touch of elevator and aileron, ten seconds alone leave it at 8° of bank and 1.7 m below its height.
- **Hands off in a turn.** Released at 20° of bank, to the right it keeps the bank, to the left it levels itself. The worst side loses 14 m in ten seconds.

### Aerobatics

- **Loop.** From 80 % of top speed a tight loop is 44 m tall and takes 4.0 s. The slowest clean loop starts at 45 km/h.
- **Outside loop.** It completes an outside loop, 51 m deep, reaching -3.9 g.
- **Immelmann and split S.** An Immelmann gains 41 m. A split S from cruise speed loses 34 m: have more than that below you.
- **Slow and point rolls.** A 4.1 s slow roll wanders 1.5 m in height with corrections. In a four-point roll it overshoots a stop by up to 5°.
- **Snap roll.** The snap starts, at up to 319° per second, but the rotation dies 102° before the turn is complete on its worse side.
- **Inverted.** Upside down it needs 6 % of down elevator to stay level.
- **Stall turn.** This pilot got no clean pivot in 4 tries: full rudder at walking pace was not enough by itself.
- **Hands off on vertical lines.** The nose drifts going up 6° per second toward the canopy; going down 12° per second toward the canopy.
- **Hover.** It hangs on the propeller at 62 % throttle, holding 54 % of aileron against the engine torque. The torque-roll rate is left out: this model has no propeller wake over the wing to slow it.
- **Harrier.** This pilot could not hold a harrier: a wing let go first.

### Field and wind

- **Take-off and landing.** It lifts off at 51 km/h after 14 m. Come in at 45 km/h; it then rolls 84 m.
- **Going around.** Going around from 3 m it dips to 1.5 m and is back at 15 m in 3.7 s, even opening the throttle slowly.
- **Crosswind.** In a steady slip at 48 km/h it holds its track against 17 km/h of crosswind, with 14° of bank.
- **Gusts.** A gust of 11 km/h from below adds 0.50 g and lifts it 1.7 m. The same gust from the side tips it 6°, sticks released.

### When the engine stops

- **Engine out in the climb.** If the engine stops in a full-power climb, 2.0 s without lowering the nose ends in a stall and 89 m lost ten seconds after the cut.
- **Turning back.** With the engine stopped, turning around costs at least 13 m, at 45° of bank.
- **Dead-stick landing.** It glides 7.3 to 1 with the engine stopped at 48 km/h and touches at 47 km/h. At idle the propeller still helps: 14.3 to 1.

### Why it flies this way

- **Why it stalls there: CL max 1.04.** Each dm² of wing carries 60 g, and this is the most the wing can lift. With 20 % less weight the stall would drop from 34 to 31 km/h.
- **How hard it can pull: 16 g.** The load the wing can make at top speed before it stalls: the square of top speed over stall speed. Pull with care when fast. The simulator does not check whether the real structure would hold.
- **What stops it accelerating: 74 %.** Drag at top speed as a share of its weight. Standing still the engine pulls 153 % of the weight, but the propeller or fan loses thrust with speed until both meet.
- **Lift used in the tight turn: 40 %.** Of the most the wing can give, in the tightest level turn. It held the steepest bank tested, so it may turn tighter.
- **How well the ailerons work: 0.130.** The wing tip's sideways speed over flight speed at full aileron (pb/2V). It compares aircraft of any size and speed. For full-size aircraft NACA asked for at least 0.07.
- **How it takes a gust: 0.50 g.** If the same gust hit all at once it would add 2.8 g. This one builds up in 0.5 s, and the aircraft starts rising with it in 0.11 s. Simple theory for that gives 0.79 g; turning its nose to the wind changes it a little.
- **What speed costs: 15.8 times.** Fuel or charge used per minute at full throttle, against the slowest speed tested (45 km/h).

### Checks and gaps

- _Turn radius against V²/(g·tan bank), worst turn: 3.4 %._
- _Load factor against 1/cos bank, worst turn: -3.5 %._
- _Load of the gust from below against an aircraft that only rises with it (turning its nose to the wind relieves it: 10 to 50 % less is normal): -37.1 %._
- No valid result: knife_edge (right 50 %: bank 89.8°, vertical speed -0.71 m/s, rudder saturated 0 % ; left 50 %: bank -89.9°, vertical speed -0.70 m/s, rudder saturated 0 % ); knife_edge_full_rudder (right 100 %: bank 71.3°, vertical speed 17.01 m/s, rudder saturated 98 % ); dive (100pct: simulation fault: step rejected: RK joint stage evaluation is nonfinite or malformed; dive tick 824: simulation fault: step rejected: RK joint stage evaluation is nonfinite or malformed); knife_edge_no_rudder (right: simulation fault: step rejected: RK joint stage evaluation is nonfinite or malformed; left: simulation fault: step rejected: RK joint stage evaluation is nonfinite or malformed); flaps_effect (this aircraft has no flaps).

## Ugly Stick · FS-64V

### Speed and energy

- **Speeds.** It stalls at 34 km/h and reaches 99 km/h level: top speed is 3.0 times the stall, a normal speed range.
- **Dive.** Straight down it reaches 131 km/h and stops accelerating. Leave 46 m to pull out.
- **Vertical.** It climbs straight up without limit and settles at 48 km/h.
- **Energy.** It slows down at once. With the throttle closed it loses half its energy in 2.5 s. Best glide is 9.0 to 1.
- **Endurance.** Level at 44 km/h it stays up 84 min and 10.2 min at full throttle, keeping 20 % in reserve. A normal flight falls in between. The slow figure rests on the engine model's part-throttle fuel use, which has not been checked against a measurement.

### Slow flight and stall

- **Slow flight.** Under power it still holds height at 33 km/h, with the nose 12° up.
- **Stall.** The stall bites: 83° of bank to the left in the first second and 27 m lost before it flies again.
- **Stall in a turn.** Pulled too hard in a 45° turn it may roll either way, 65° in the first second, and loses up to 24 m.
- **Stall with crossed controls.** Half rudder with opposite aileron makes the stall worse: it rolls 140° in the first second and loses up to 41 m. Do not do it on final.
- **Spin.** It spins, losing about 34 m per turn, and comes out within 0.3 turns.

### Everyday handling

- **Pitch.** At cruise speed, 10 % of elevator adds 0.5 g. None of the pulls stalled the wing.
- **Roll.** Calm in roll: a full roll takes 2.4 s at cruise speed, and it turns 21° more after you centre the stick.
- **Rudder.** Rudder alone rolls it the same way: 255° of bank in under three seconds, with up to 25° of sideslip.
- **Everyday turns.** A 30° turn is 137 m across and takes 22 s; it costs 0.4 km/h and 6 % of elevator.
- **Tight turns.** At full throttle it holds 80° of bank without sinking: 10 m of radius, 6.2 g and 139° per second.
- **Throttle.** Opened to full throttle without touching the elevator, it pulls up so hard that it goes past inverted in 23.4 s. Add power with some down elevator ready.
- **Hands off in level flight.** After a touch of elevator and aileron, ten seconds alone leave it at 6° of bank and 3.8 m above its height.
- **Hands off in a turn.** Released at 20° of bank, to the right it keeps the bank, to the left it levels itself. The worst side loses 26 m in ten seconds.

### Aerobatics

- **Loop.** From 80 % of top speed a tight loop is 32 m tall and takes 4.0 s. The slowest clean loop starts at 44 km/h.
- **Outside loop.** It completes an outside loop, 42 m deep, reaching -3.2 g.
- **Immelmann and split S.** An Immelmann gains 28 m. A split S from cruise speed loses 32 m: have more than that below you.
- **Slow and point rolls.** A 4.1 s slow roll wanders 0.5 m in height with corrections. In a four-point roll it overshoots a stop by up to 5°.
- **Snap roll.** The snap starts, at up to 315° per second, but the rotation dies 167° before the turn is complete on its worse side.
- **Knife-edge.** With rudder it holds knife-edge from 100 % throttle, using 44 % of the rudder stick. Without rudder it loses 10 m in 1.3 s. The rudder also rolls it the same way: 94 % of the rudder's stick in aileron corrects it.
- **Inverted.** Upside down it needs 6 % of down elevator to stay level.
- **Stall turn.** This pilot got no clean pivot in 4 tries: full rudder at walking pace was not enough by itself.
- **Hands off on vertical lines.** The nose drifts going up 7° per second toward the canopy; going down 15° per second toward the canopy.
- **Hover.** It hangs on the propeller at 50 % throttle, holding 54 % of aileron against the engine torque. The torque-roll rate is left out: this model has no propeller wake over the wing to slow it.
- **Harrier.** This pilot could not hold a harrier: a wing let go first.

### Field and wind

- **Take-off and landing.** It lifts off at 50 km/h after 14 m. Come in at 44 km/h; it then rolls 88 m.
- **Going around.** Going around from 3 m it dips to 1.5 m and is back at 15 m in 3.8 s, even opening the throttle slowly.
- **Crosswind.** In a steady slip at 47 km/h it holds its track against 17 km/h of crosswind, with 15° of bank.
- **Gusts.** A gust of 11 km/h from below adds 0.55 g and lifts it 1.4 m. The same gust from the side tips it 5°, sticks released.

### When the engine stops

- **Engine out in the climb.** If the engine stops in a full-power climb, 2.0 s without lowering the nose ends in a stall and 84 m lost ten seconds after the cut.
- **Dead-stick landing.** It glides 4.2 to 1 with the engine stopped at 47 km/h and touches at 41 km/h. At idle the propeller still helps: 9.0 to 1.

### Why it flies this way

- **Why it stalls there: CL max 1.04.** Each dm² of wing carries 57 g, and this is the most the wing can lift. With 20 % less weight the stall would drop from 34 to 30 km/h.
- **How hard it can pull: 9 g.** The load the wing can make at top speed before it stalls: the square of top speed over stall speed. Pull with care when fast. The simulator does not check whether the real structure would hold.
- **What stops it accelerating: 56 %.** Drag at top speed as a share of its weight. Standing still the engine pulls 170 % of the weight, but the propeller or fan loses thrust with speed until both meet.
- **Lift used in the tight turn: 85 %.** Of the most the wing can give, in the tightest level turn. The wing is close to its limit: more power would not tighten the turn much.
- **How well the ailerons work: 0.129.** The wing tip's sideways speed over flight speed at full aileron (pb/2V). It compares aircraft of any size and speed. For full-size aircraft NACA asked for at least 0.07.
- **How it takes a gust: 0.55 g.** If the same gust hit all at once it would add 3.0 g. This one builds up in 0.5 s, and the aircraft starts rising with it in 0.10 s. Simple theory for that gives 0.81 g; turning its nose to the wind changes it a little.
- **What speed costs: 8.2 times.** Fuel or charge used per minute at full throttle, against the slowest speed tested (44 km/h).

### Checks and gaps

- _Turn radius against V²/(g·tan bank), worst turn: 5.1 %._
- _Load factor against 1/cos bank, worst turn: -6.2 %._
- _Drag from slowing down against drag from the idle dive (the idling propeller pushes in one and brakes in the other: tens of % are normal): -29.7 %._
- _Load of the gust from below against an aircraft that only rises with it (turning its nose to the wind relieves it: 10 to 50 % less is normal): -31.9 %._
- No valid result: glide_turn (30°: circle completed, bank -18.1° ; 45°: circle completed, bank -19.3° ); flaps_effect (this aircraft has no flaps).

## Ugly Stick · Electric 6S

### Speed and energy

- **Speeds.** It stalls at 33 km/h and reaches 127 km/h level: top speed is 3.9 times the stall, a wide speed range.
- **Dive.** Straight down it reaches 174 km/h and stops accelerating. Leave 46 m to pull out.
- **Vertical.** It climbs straight up without limit and settles at 58 km/h.
- **Energy.** It slows down at once. With the throttle closed it loses half its energy in 2.4 s. Best glide is 11.1 to 1.
- **Endurance.** Level at 42 km/h it stays up 82 min and 4.7 min at full throttle, keeping 20 % in reserve. A normal flight falls in between.

### Slow flight and stall

- **Slow flight.** Under power it still holds height at 33 km/h, with the nose 12° up.
- **Stall.** It drops a wing in the stall, but you can catch it: 26° of bank to the right in the first second and 18 m lost before it flies again.
- **Stall in a turn.** Pulled too hard in a 45° turn it may roll either way, 62° in the first second, and loses up to 24 m.
- **Stall with crossed controls.** Half rudder with opposite aileron makes the stall worse: it rolls 136° in the first second and loses up to 50 m. Do not do it on final.
- **Spin.** It spins, losing about 26 m per turn, and comes out within 0.3 turns.

### Everyday handling

- **Pitch.** At cruise speed, 10 % of elevator adds 0.3 g. At 50 % the wing stalls: pull gently.
- **Roll.** Calm in roll: a full roll takes 2.8 s at cruise speed, and it turns 12° more after you centre the stick.
- **Rudder.** Rudder alone rolls it the same way: 222° of bank in under three seconds, with up to 24° of sideslip.
- **Everyday turns.** A 30° turn is 71 m across and takes 15 s; it costs 1.8 km/h and 10 % of elevator.
- **Tight turns.** At full throttle it holds 80° of bank without sinking: 12 m of radius, 8.2 g and 150° per second.
- **Throttle.** Opened to full throttle without touching the elevator, it pulls up so hard that it goes past inverted in 7.4 s. Add power with some down elevator ready.
- **Hands off in level flight.** After a touch of elevator and aileron, ten seconds alone leave it at 6° of bank and 1.1 m below its height.
- **Hands off in a turn.** Released at 20° of bank, to the right it keeps the bank, to the left it levels itself. The worst side loses 9 m in ten seconds.

### Aerobatics

- **Loop.** From 80 % of top speed a tight loop is 44 m tall and takes 4.2 s. The slowest clean loop starts at 43 km/h.
- **Outside loop.** It completes an outside loop, 46 m deep, reaching -4.0 g.
- **Immelmann and split S.** An Immelmann gains 41 m. A split S from cruise speed loses 34 m: have more than that below you.
- **Slow and point rolls.** A 4.3 s slow roll wanders 1.2 m in height with corrections. In a four-point roll it overshoots a stop by up to 6°.
- **Snap roll.** The snap starts, at up to 310° per second, but the rotation dies 286° before the turn is complete on its worse side.
- **Knife-edge.** With rudder it holds knife-edge from 100 % throttle, using 14 % of the rudder stick. Without rudder it loses 10 m in 1.2 s. The rudder also rolls it the same way: 163 % of the rudder's stick in aileron corrects it. It pulls toward the belly: a 7 % mix of up elevator corrects it.
- **Inverted.** Upside down it needs 2 % of down elevator to stay level.
- **Stall turn.** This pilot got no clean pivot in 4 tries: full rudder at walking pace was not enough by itself.
- **Hands off on vertical lines.** The nose drifts going up 3° per second toward the canopy; going down 10° per second toward the canopy.
- **Hover.** It hangs on the propeller at 75 % throttle, holding 47 % of aileron against the engine torque. The torque-roll rate is left out: this model has no propeller wake over the wing to slow it.
- **Harrier.** This pilot could not hold a harrier: a wing let go first.

### Field and wind

- **Take-off and landing.** It lifts off at 52 km/h after 10 m. Come in at 43 km/h; it then rolls 49 m.
- **Going around.** Going around from 3 m it dips to 1.9 m and is back at 15 m in 3.1 s, even opening the throttle slowly.
- **Crosswind.** In a steady slip at 46 km/h it holds its track against 16 km/h of crosswind, with 14° of bank.
- **Gusts.** A gust of 11 km/h from below adds 0.56 g and lifts it 1.8 m. The same gust from the side tips it 7°, sticks released.

### When the engine stops

- **Engine out in the climb.** If the engine stops in a full-power climb, 2.0 s without lowering the nose ends in a stall and 94 m lost ten seconds after the cut.
- **Turning back.** With the engine stopped, turning around costs at least 9 m, at 45° of bank.
- **Dead-stick landing.** It glides 10.6 to 1 with the engine stopped at 46 km/h and touches at 44 km/h. The propeller stands still and this model gives it no drag, so a real one glides less.

### Why it flies this way

- **Why it stalls there: CL max 1.09.** Each dm² of wing carries 56 g, and this is the most the wing can lift. With 20 % less weight the stall would drop from 33 to 29 km/h.
- **How hard it can pull: 15 g.** The load the wing can make at top speed before it stalls: the square of top speed over stall speed. Pull with care when fast. The simulator does not check whether the real structure would hold.
- **What stops it accelerating: 76 %.** Drag at top speed as a share of its weight. Standing still the engine pulls 158 % of the weight, but the propeller or fan loses thrust with speed until both meet.
- **Lift used in the tight turn: 71 %.** Of the most the wing can give, in the tightest level turn. It held the steepest bank tested, so it may turn tighter.
- **How well the ailerons work: 0.154.** The wing tip's sideways speed over flight speed at full aileron (pb/2V). It compares aircraft of any size and speed. For full-size aircraft NACA asked for at least 0.07.
- **How it takes a gust: 0.56 g.** If the same gust hit all at once it would add 2.3 g. This one builds up in 0.5 s, and the aircraft starts rising with it in 0.14 s. Simple theory for that gives 0.73 g; turning its nose to the wind changes it a little.
- **Where the battery goes: 57 %.** The part of the battery's power that pushes the aircraft at twice the stall speed. The rest is lost in the propeller, the motor and the speed controller.
- **What speed costs: 17.4 times.** Fuel or charge used per minute at full throttle, against the slowest speed tested (42 km/h).

### Checks and gaps

- _Turn radius against V²/(g·tan bank), worst turn: 5.2 %._
- _Load factor against 1/cos bank, worst turn: -5.9 %._
- _Drag from slowing down against drag from the idle dive (the idling propeller pushes in one and brakes in the other: tens of % are normal): 14.4 %._
- _Load of the gust from below against an aircraft that only rises with it (turning its nose to the wind relieves it: 10 to 50 % less is normal): -23.4 %._
- No valid result: knife_edge_full_rudder (right 100 %: bank 71.0°, vertical speed 17.05 m/s, rudder saturated 95 % ; left 100 %: bank -70.9°, vertical speed 17.27 m/s, rudder saturated 92 % ); flaps_effect (this aircraft has no flaps).

## Great Planes Extra 300S .60

### Speed and energy

- **Speeds.** It stalls at 40 km/h and reaches 148 km/h level: top speed is 3.7 times the stall, a wide speed range.
- **Dive.** Straight down it reaches 242 km/h and was still accelerating in one of the dives when the height ran out. Leave 66 m to pull out.
- **Vertical.** From 134 km/h it goes 122 m straight up in 6 s before it runs out of speed.
- **Energy.** It keeps its speed for a moment. With the throttle closed it loses half its energy in 4.5 s. Best glide is 13.2 to 1.
- **Endurance.** Level at 52 km/h it stays up 59 min and 7.3 min at full throttle, keeping 20 % in reserve. A normal flight falls in between. It goes farthest at 64 km/h. The slow figure rests on the engine model's part-throttle fuel use, which has not been checked against a measurement.

### Slow flight and stall

- **Slow flight.** Under power it still holds height at 42 km/h, with the nose 13° up.
- **Stall.** The stall is gentle: 11° of bank in the first second and 32 m lost before it flies again.
- **Stall in a turn.** Pulled too hard in a 45° turn it rolls out of the turn, 45° in the first second, and loses up to 24 m.
- **Stall with crossed controls.** With half rudder and opposite aileron the stall stays mild: 27° in the first second and 33 m lost.
- **Spin.** Full rudder and elevator did not hold it in a spin.

### Everyday handling

- **Pitch.** At cruise speed, 10 % of elevator adds 0.6 g. At 50 % the wing stalls: pull gently.
- **Roll.** Quick in roll: a full roll takes 1.4 s at cruise speed, and it turns 35° more after you centre the stick.
- **Rudder.** Rudder alone rolls it the opposite way: 12° of bank in under three seconds, with up to 30° of sideslip.
- **Everyday turns.** A 30° turn is 161 m across and takes 24 s; it costs 1.7 km/h and 5 % of elevator.
- **Tight turns.** At full throttle it holds 75° of bank without sinking: 35 m of radius, 4.1 g and 61° per second.
- **Throttle.** Opened to full throttle without touching the elevator, it ends climbing at 18°.
- **Hands off in level flight.** After a touch of elevator and aileron, ten seconds alone leave it at 29° of bank and 26.3 m below its height.
- **Hands off in a turn.** Released at 20° of bank, it tightens the turn. The worst side loses 20 m in ten seconds.

### Aerobatics

- **Loop.** From 80 % of top speed a tight loop is 49 m tall and takes 4.8 s. The slowest clean loop starts at 52 km/h.
- **Outside loop.** It completes an outside loop, 52 m deep, reaching -5.2 g.
- **Immelmann and split S.** An Immelmann gains 47 m. A split S from cruise speed loses 42 m: have more than that below you.
- **Slow and point rolls.** A 4.1 s slow roll wanders 3.3 m in height with corrections. In a four-point roll it overshoots a stop by up to 1°.
- **Snap roll.** The snap starts, at up to 248° per second, but the rotation dies 50° before the turn is complete on its worse side.
- **Knife-edge.** It does not hold knife-edge even with rudder: at full throttle it sinks 13.0 m/s. Without rudder it loses 10 m in 1.2 s.
- **Inverted.** Upside down it needs 11 % of down elevator to stay level.
- **Stall turn.** This pilot got no clean pivot in 4 tries: full rudder at walking pace was not enough by itself.
- **Hands off on vertical lines.** The nose drifts going up 5° per second toward the canopy; going down 20° per second toward the canopy.
- **Harrier.** This pilot could not hold a harrier: a wing let go first.

### Field and wind

- **Take-off and landing.** It lifts off at 54 km/h after 22 m. Come in at 52 km/h; it then rolls 106 m.
- **Going around.** Going around from 3 m it dips to 0.4 m and is back at 15 m in 4.6 s, even opening the throttle slowly.
- **Crosswind.** In a steady slip at 56 km/h it holds its track against 19 km/h of crosswind, with 9° of bank.
- **Gusts.** A gust of 11 km/h from below adds 0.40 g and lifts it 2.0 m. The same gust from the side tips it 2°, sticks released.

### When the engine stops

- **Engine out in the climb.** If the engine stops in a full-power climb, it still flies after 2.0 s without a reaction.
- **Turning back.** With the engine stopped, turning around costs at least 15 m, at 45° of bank.
- **Dead-stick landing.** It glides 8.4 to 1 with the engine stopped at 56 km/h and touches at 54 km/h. At idle the propeller still helps: 13.2 to 1.

### Why it flies this way

- **Why it stalls there: CL max 1.03.** Each dm² of wing carries 80 g, and this is the most the wing can lift. With 20 % less weight the stall would drop from 40 to 36 km/h.
- **How hard it can pull: 14 g.** The load the wing can make at top speed before it stalls: the square of top speed over stall speed. Pull with care when fast. The simulator does not check whether the real structure would hold.
- **What stops it accelerating: 42 %.** Drag at top speed as a share of its weight. Standing still the engine pulls 86 % of the weight, but the propeller or fan loses thrust with speed until both meet.
- **Lift used in the tight turn: 37 %.** Of the most the wing can give, in the tightest level turn. The next steeper bank was lost with lift still to spare, so the wing is not the limit. This test does not tell power from control.
- **How well the ailerons work: 0.205.** The wing tip's sideways speed over flight speed at full aileron (pb/2V). It compares aircraft of any size and speed. For full-size aircraft NACA asked for at least 0.07.
- **How it takes a gust: 0.40 g.** If the same gust hit all at once it would add 2.4 g. This one builds up in 0.5 s, and the aircraft starts rising with it in 0.13 s. Simple theory for that gives 0.75 g; turning its nose to the wind changes it a little.
- **What speed costs: 7.9 times.** Fuel or charge used per minute at full throttle, against the slowest speed tested (52 km/h).

### Checks and gaps

- _Turn radius against V²/(g·tan bank), worst turn: 2.1 %._
- _Load factor against 1/cos bank, worst turn: -2.4 %._
- _Drag from slowing down against drag from the idle dive (the idling propeller pushes in one and brakes in the other: tens of % are normal): -11.7 %._
- _Load of the gust from below against an aircraft that only rises with it (turning its nose to the wind relieves it: 10 to 50 % less is normal): -46.6 %._
- No valid result: flaps_effect (this aircraft has no flaps); hover (static thrust is 0.86 of the weight: it cannot hang on the propeller).

## Extra 300 EP

### Speed and energy

- **Speeds.** It stalls at 29 km/h and reaches 106 km/h level: top speed is 3.7 times the stall, a wide speed range.
- **Dive.** Straight down it reaches 146 km/h and stops accelerating. Leave 36 m to pull out.
- **Vertical.** It climbs straight up without limit and settles at 60 km/h.
- **Energy.** It slows down at once. With the throttle closed it loses half its energy in 2.1 s. Best glide is 8.3 to 1.
- **Endurance.** Level at 38 km/h it stays up 62 min and 4.8 min at full throttle, keeping 20 % in reserve. A normal flight falls in between.

### Slow flight and stall

- **Slow flight.** Under power it still holds height at 29 km/h, with the nose 13° up.
- **Stall.** The stall bites: 46° of bank to the left in the first second and 53 m lost before it flies again.
- **Stall in a turn.** Pulled too hard in a 45° turn it may roll either way, 66° in the first second, and loses up to 26 m.
- **Stall with crossed controls.** Half rudder with opposite aileron makes the stall worse: it rolls 70° in the first second and loses up to 49 m. Do not do it on final.
- **Spin.** Full rudder and elevator did not hold it in a spin.

### Everyday handling

- **Pitch.** At cruise speed, 10 % of elevator adds 0.8 g. At 25 % the wing stalls: pull gently.
- **Roll.** Very quick in roll: a full roll takes 0.7 s at cruise speed, and it turns 64° more after you centre the stick.
- **Rudder.** Rudder alone rolls it the opposite way: 17° of bank in under three seconds, with up to 40° of sideslip.
- **Everyday turns.** A 30° turn is 63 m across and takes 15 s; it costs 1.7 km/h and 5 % of elevator.
- **Tight turns.** At full throttle it holds 75° of bank without sinking: 20 m of radius, 4.2 g and 81° per second.
- **Throttle.** Opened to full throttle without touching the elevator, it pulls up so hard that it goes past inverted in 5.9 s. Add power with some down elevator ready.
- **Hands off in level flight.** After a touch of elevator and aileron, ten seconds alone leave it at 41° of bank and 24.3 m below its height.
- **Hands off in a turn.** Released at 20° of bank, it tightens the turn. The worst side loses 26 m in ten seconds.

### Aerobatics

- **Loop.** From 80 % of top speed a tight loop is 31 m tall and takes 3.5 s. The slowest clean loop starts at 38 km/h.
- **Outside loop.** It completes an outside loop, 27 m deep, reaching -4.5 g.
- **Immelmann and split S.** An Immelmann gains 30 m. A split S from cruise speed loses 23 m: have more than that below you.
- **Slow and point rolls.** A 4.0 s slow roll wanders 0.8 m in height with corrections. In a four-point roll it overshoots a stop by up to 1°.
- **Snap roll.** The snap starts, at up to 259° per second, but the rotation dies 120° before the turn is complete on its worse side.
- **Knife-edge.** With rudder it holds knife-edge from 100 % throttle, using 57 % of the rudder stick. Without rudder it loses 10 m in 1.2 s.
- **Inverted.** Upside down it needs 3 % of down elevator to stay level.
- **Stall turn.** This pilot got a clean pivot in 1 of 4 tries.
- **Hands off on vertical lines.** The nose drifts going up 4° per second toward the canopy; going down 19° per second toward the canopy.
- **Hover.** It hangs on the propeller at 69 % throttle, holding 50 % of aileron against the engine torque. The torque-roll rate is left out: this model has no propeller wake over the wing to slow it.
- **Harrier.** It flies nose-high at 24° and 39 km/h without rocking its wings.

### Field and wind

- **Take-off and landing.** It lifts off at 40 km/h after 6 m. Come in at 38 km/h; it then rolls 42 m.
- **Going around.** Going around from 3 m it dips to 1.9 m and is back at 15 m in 3.1 s, even opening the throttle slowly.
- **Crosswind.** In a steady slip at 41 km/h it holds its track against 20 km/h of crosswind, with 22° of bank.
- **Gusts.** A gust of 11 km/h from below adds 0.49 g and lifts it 1.8 m. The same gust from the side tips it 3°, sticks released.

### When the engine stops

- **Engine out in the climb.** If the engine stops in a full-power climb, 1.0 s without lowering the nose ends in a stall and 36 m lost ten seconds after the cut.
- **Turning back.** With the engine stopped, turning around costs at least 10 m, at 45° of bank.
- **Dead-stick landing.** It glides 8.0 to 1 with the engine stopped at 41 km/h and touches at 39 km/h. The propeller stands still and this model gives it no drag, so a real one glides less.

### Why it flies this way

- **Why it stalls there: CL max 1.03.** Each dm² of wing carries 42 g, and this is the most the wing can lift. With 20 % less weight the stall would drop from 29 to 26 km/h.
- **How hard it can pull: 13 g.** The load the wing can make at top speed before it stalls: the square of top speed over stall speed. Pull with care when fast. The simulator does not check whether the real structure would hold.
- **What stops it accelerating: 66 %.** Drag at top speed as a share of its weight. Standing still the engine pulls 180 % of the weight, but the propeller or fan loses thrust with speed until both meet.
- **Lift used in the tight turn: 34 %.** Of the most the wing can give, in the tightest level turn. The next steeper bank was lost with lift still to spare, so the wing is not the limit. This test does not tell power from control.
- **How well the ailerons work: 0.408.** The wing tip's sideways speed over flight speed at full aileron (pb/2V). It compares aircraft of any size and speed. For full-size aircraft NACA asked for at least 0.07.
- **How it takes a gust: 0.49 g.** If the same gust hit all at once it would add 2.9 g. This one builds up in 0.5 s, and the aircraft starts rising with it in 0.11 s. Simple theory for that gives 0.80 g; turning its nose to the wind changes it a little.
- **Where the battery goes: 53 %.** The part of the battery's power that pushes the aircraft at twice the stall speed. The rest is lost in the propeller, the motor and the speed controller.
- **What speed costs: 12.9 times.** Fuel or charge used per minute at full throttle, against the slowest speed tested (38 km/h).

### Checks and gaps

- _Turn radius against V²/(g·tan bank), worst turn: 1.6 %._
- _Load factor against 1/cos bank, worst turn: -1.9 %._
- _Drag from slowing down against drag from the idle dive (the idling propeller pushes in one and brakes in the other: tens of % are normal): 12.0 %._
- _Load of the gust from below against an aircraft that only rises with it (turning its nose to the wind relieves it: 10 to 50 % less is normal): -38.7 %._
- No valid result: knife_edge_full_rudder (right 100 %: bank 33.3°, vertical speed 12.77 m/s, rudder saturated 90 % ; left 100 %: bank -23.3°, vertical speed 11.24 m/s, rudder saturated 92 % ); spin_inverted (right inverted spin not recovered ; left inverted spin not recovered ); flaps_effect (this aircraft has no flaps).

## Big Gasser 123

### Speed and energy

- **Speeds.** It stalls at 46 km/h and reaches 160 km/h level: top speed is 3.5 times the stall, a wide speed range.
- **Dive.** Straight down it reaches 209 km/h and stops accelerating. Leave 72 m to pull out.
- **Vertical.** It climbs straight up without limit and settles at 95 km/h.
- **Energy.** It slows down at once. With the throttle closed it loses half its energy in 2.8 s. Best glide is 6.3 to 1.
- **Endurance.** Level at 59 km/h it stays up 84 min and 12.0 min at full throttle, keeping 20 % in reserve. A normal flight falls in between.

### Slow flight and stall

- **Slow flight.** Under power it still holds height at 46 km/h, with the nose 13° up.
- **Stall.** It drops a wing in the stall, but you can catch it: 29° of bank to the left in the first second and 34 m lost before it flies again.
- **Stall in a turn.** Pulled too hard in a 45° turn it rolls out of the turn, 49° in the first second, and loses up to 22 m.
- **Stall with crossed controls.** With half rudder and opposite aileron the stall stays mild: 31° in the first second and 30 m lost.
- **Spin.** Full rudder and elevator did not hold it in a spin.

### Everyday handling

- **Pitch.** At cruise speed, 10 % of elevator adds 0.6 g. At 25 % the wing stalls: pull gently.
- **Roll.** Quick in roll: a full roll takes 1.1 s at cruise speed, and it turns 42° more after you centre the stick.
- **Rudder.** Rudder alone rolls it hardly at all: 2° of bank in under three seconds, with up to 39° of sideslip.
- **Everyday turns.** A 30° turn is 160 m across and takes 23 s; it costs 2.1 km/h and 5 % of elevator.
- **Tight turns.** At full throttle it holds 75° of bank without sinking: 48 m of radius, 4.1 g and 52° per second.
- **Throttle.** Opened to full throttle without touching the elevator, it pulls up so hard that it goes past inverted in 7.8 s. Add power with some down elevator ready.
- **Hands off in level flight.** After a touch of elevator and aileron, ten seconds alone leave it at 31° of bank and 34.4 m below its height.
- **Hands off in a turn.** Released at 20° of bank, it tightens the turn. The worst side loses 30 m in ten seconds.

### Aerobatics

- **Loop.** From 80 % of top speed a tight loop is 64 m tall and takes 5.0 s. The slowest clean loop starts at 59 km/h.
- **Outside loop.** It completes an outside loop, 57 m deep, reaching -4.5 g.
- **Immelmann and split S.** An Immelmann gains 63 m. A split S from cruise speed loses 49 m: have more than that below you.
- **Slow and point rolls.** A 4.1 s slow roll wanders 1.2 m in height with corrections. In a four-point roll it overshoots a stop by up to 1°.
- **Snap roll.** The snap starts, at up to 170° per second, but the rotation dies 109° before the turn is complete on its worse side.
- **Knife-edge.** With rudder it holds knife-edge from 100 % throttle, using 62 % of the rudder stick. Without rudder it loses 10 m in 1.2 s.
- **Inverted.** Upside down it needs 5 % of down elevator to stay level.
- **Stall turn.** This pilot got a clean pivot in 1 of 4 tries.
- **Hands off on vertical lines.** The nose drifts going up 5° per second toward the canopy; going down 14° per second toward the canopy.
- **Hover.** It hangs on the propeller at 35 % throttle, holding 97 % of aileron against the engine torque. With the ailerons released, engine torque turns it at 56° per second.
- **Harrier.** This pilot could not hold a harrier: a wing let go first.

### Field and wind

- **Take-off and landing.** It lifts off at 63 km/h after 13 m. Come in at 59 km/h; it then rolls 98 m.
- **Going around.** Going around from 3 m it dips to 1.2 m and is back at 15 m in 3.0 s, even opening the throttle slowly.
- **Crosswind.** In a steady slip at 64 km/h it holds its track against 31 km/h of crosswind, with 20° of bank.
- **Gusts.** A gust of 11 km/h from below adds 0.43 g and lifts it 1.8 m. The same gust from the side tips it 2°, sticks released.

### When the engine stops

- **Engine out in the climb.** If the engine stops in a full-power climb, 2.0 s without lowering the nose ends in a stall and 38 m lost ten seconds after the cut.
- **Turning back.** With the engine stopped, turning around costs at least 35 m, at 45° of bank.
- **Dead-stick landing.** It glides 4.2 to 1 with the engine stopped at 64 km/h and touches at 55 km/h. At idle the propeller still helps: 6.3 to 1.

### Why it flies this way

- **Why it stalls there: CL max 1.02.** Each dm² of wing carries 103 g, and this is the most the wing can lift. With 20 % less weight the stall would drop from 46 to 41 km/h.
- **How hard it can pull: 12 g.** The load the wing can make at top speed before it stalls: the square of top speed over stall speed. Pull with care when fast. The simulator does not check whether the real structure would hold.
- **What stops it accelerating: 76 %.** Drag at top speed as a share of its weight. Standing still the engine pulls 209 % of the weight, but the propeller or fan loses thrust with speed until both meet.
- **Lift used in the tight turn: 35 %.** Of the most the wing can give, in the tightest level turn. The next steeper bank was lost with lift still to spare, so the wing is not the limit. This test does not tell power from control.
- **How well the ailerons work: 0.398.** The wing tip's sideways speed over flight speed at full aileron (pb/2V). It compares aircraft of any size and speed. For full-size aircraft NACA asked for at least 0.07.
- **How it takes a gust: 0.43 g.** If the same gust hit all at once it would add 1.8 g. This one builds up in 0.5 s, and the aircraft starts rising with it in 0.17 s. Simple theory for that gives 0.67 g; turning its nose to the wind changes it a little.
- **What speed costs: 6.9 times.** Fuel or charge used per minute at full throttle, against the slowest speed tested (59 km/h).

### Checks and gaps

- _Turn radius against V²/(g·tan bank), worst turn: 0.9 %._
- _Load factor against 1/cos bank, worst turn: -1.2 %._
- _Drag from slowing down against drag from the idle dive (the idling propeller pushes in one and brakes in the other: tens of % are normal): -7.4 %._
- _Load of the gust from below against an aircraft that only rises with it (turning its nose to the wind relieves it: 10 to 50 % less is normal): -35.4 %._
- No valid result: stall_power_on (no stall break within 40 s); knife_edge_full_rudder (right 100 %: bank 65.6°, vertical speed 21.22 m/s, rudder saturated 97 % ); flaps_effect (this aircraft has no flaps).

## Mega Stick

### Speed and energy

- **Speeds.** It stalls at 46 km/h and reaches 182 km/h level: top speed is 3.9 times the stall, a wide speed range.
- **Dive.** Straight down it reaches 221 km/h and stops accelerating. Leave 58 m to pull out.
- **Vertical.** It climbs straight up without limit and settles at 128 km/h.
- **Energy.** It slows down at once. With the throttle closed it loses half its energy in 2.8 s. Best glide is 6.7 to 1.
- **Endurance.** Level at 60 km/h it stays up 82 min and 10.1 min at full throttle, keeping 20 % in reserve. A normal flight falls in between. It goes farthest at 74 km/h.

### Slow flight and stall

- **Slow flight.** Under power it still holds height at 46 km/h, with the nose 12° up.
- **Stall.** It drops a wing in the stall, but you can catch it: 22° of bank to the left in the first second and 33 m lost before it flies again.
- **Stall with crossed controls.** Half rudder with opposite aileron makes the stall worse: it rolls 77° in the first second and loses up to 36 m. Do not do it on final.
- **Spin.** Full rudder and elevator did not hold it in a spin.

### Everyday handling

- **Pitch.** At cruise speed, 10 % of elevator adds 0.6 g. At 25 % the wing stalls: pull gently.
- **Roll.** Quick in roll: a full roll takes 1.4 s at cruise speed, and it turns 25° more after you centre the stick.
- **Rudder.** Rudder alone rolls it the same way: 70° of bank in under three seconds, with up to 27° of sideslip.
- **Everyday turns.** A 30° turn is 134 m across and takes 21 s; it costs 1.2 km/h and 6 % of elevator.
- **Tight turns.** At full throttle it holds 80° of bank without sinking: 45 m of radius, 5.8 g and 64° per second.
- **Throttle.** Opened to full throttle without touching the elevator, it pulls up so hard that it goes past inverted in 4.8 s. Add power with some down elevator ready.
- **Hands off in level flight.** After a touch of elevator and aileron, ten seconds alone leave it at 26° of bank and 13.1 m below its height.
- **Hands off in a turn.** Released at 20° of bank, to the right it tightens the turn, to the left it keeps the bank. The worst side loses 41 m in ten seconds.

### Aerobatics

- **Loop.** From 80 % of top speed a tight loop is 67 m tall and takes 4.6 s. The slowest clean loop starts at 60 km/h.
- **Outside loop.** It completes an outside loop, 78 m deep, reaching -3.5 g.
- **Immelmann and split S.** An Immelmann gains 65 m. A split S from cruise speed loses 48 m: have more than that below you.
- **Slow and point rolls.** A 4.1 s slow roll wanders 2.2 m in height with corrections. In a four-point roll it overshoots a stop by up to 3°.
- **Snap roll.** The snap starts, at up to 203° per second, but the rotation dies 304° before the turn is complete on its worse side.
- **Knife-edge.** With rudder it holds knife-edge from 100 % throttle, using 26 % of the rudder stick. Without rudder it loses 10 m in 1.3 s. The rudder also rolls it the same way: 31 % of the rudder's stick in aileron corrects it.
- **Inverted.** Upside down it needs 6 % of down elevator to stay level.
- **Hands off on vertical lines.** The nose drifts going up 7° per second toward the canopy; going down 11° per second toward the canopy.
- **Hover.** It hangs on the propeller at 23 % throttle, holding 64 % of aileron against the engine torque. The torque-roll rate is left out: this model has no propeller wake over the wing to slow it.
- **Harrier.** This pilot could not hold a harrier: a wing let go first.

### Field and wind

- **Take-off and landing.** It lifts off at 64 km/h after 12 m. Come in at 60 km/h; it then rolls 102 m.
- **Going around.** Going around from 3 m it dips to 1.6 m and is back at 15 m in 2.7 s, even opening the throttle slowly.
- **Crosswind.** In a steady slip at 65 km/h it holds its track against 24 km/h of crosswind, with 11° of bank.
- **Gusts.** A gust of 11 km/h from below adds 0.47 g and lifts it 1.6 m. The same gust from the side tips it 4°, sticks released.

### When the engine stops

- **Engine out in the climb.** If the engine stops in a full-power climb, 2.0 s without lowering the nose ends in a stall and 19 m lost ten seconds after the cut.
- **Dead-stick landing.** It glides 4.2 to 1 with the engine stopped at 65 km/h and touches at 56 km/h. At idle the propeller still helps: 6.7 to 1.

### Why it flies this way

- **Why it stalls there: CL max 1.03.** Each dm² of wing carries 105 g, and this is the most the wing can lift. With 20 % less weight the stall would drop from 46 to 41 km/h.
- **How hard it can pull: 16 g.** The load the wing can make at top speed before it stalls: the square of top speed over stall speed. Pull with care when fast. The simulator does not check whether the real structure would hold.
- **What stops it accelerating: 87 %.** Drag at top speed as a share of its weight. Standing still the engine pulls 273 % of the weight, but the propeller or fan loses thrust with speed until both meet.
- **Lift used in the tight turn: 38 %.** Of the most the wing can give, in the tightest level turn. It held the steepest bank tested, so it may turn tighter.
- **How well the ailerons work: 0.284.** The wing tip's sideways speed over flight speed at full aileron (pb/2V). It compares aircraft of any size and speed. For full-size aircraft NACA asked for at least 0.07.
- **How it takes a gust: 0.47 g.** If the same gust hit all at once it would add 1.6 g. This one builds up in 0.5 s, and the aircraft starts rising with it in 0.19 s. Simple theory for that gives 0.61 g; turning its nose to the wind changes it a little.
- **What speed costs: 8.1 times.** Fuel or charge used per minute at full throttle, against the slowest speed tested (60 km/h).

### Checks and gaps

- _Turn radius against V²/(g·tan bank), worst turn: 1.7 %._
- _Load factor against 1/cos bank, worst turn: -1.8 %._
- _Drag from slowing down against drag from the idle dive (the idling propeller pushes in one and brakes in the other: tens of % are normal): -24.0 %._
- _Load of the gust from below against an aircraft that only rises with it (turning its nose to the wind relieves it: 10 to 50 % less is normal): -23.0 %._
- No valid result: stall_power_on (no stall break within 40 s); stall_turn (right_0.35Vs: no up-line, not recovered ; left_0.35Vs: no up-line, not recovered ); glide_turn (45°: circle completed, bank 34.6° ; 60°: circle completed, bank 39.4° ); stall_turning (45_right: not recovered ; stall_turning 45_right: stopped at the 60 m floor after 10.3 s); flaps_effect (this aircraft has no flaps).

## Mega Stick · low wing

### Speed and energy

- **Speeds.** It stalls at 46 km/h and reaches 182 km/h level: top speed is 3.9 times the stall, a wide speed range.
- **Dive.** Straight down it reaches 221 km/h and stops accelerating. Leave 58 m to pull out.
- **Vertical.** It climbs straight up without limit and settles at 126 km/h.
- **Energy.** It slows down at once. With the throttle closed it loses half its energy in 2.9 s. Best glide is 6.7 to 1.
- **Endurance.** Level at 60 km/h it stays up 82 min and 10.0 min at full throttle, keeping 20 % in reserve. A normal flight falls in between. It goes farthest at 74 km/h.

### Slow flight and stall

- **Slow flight.** Under power it still holds height at 47 km/h, with the nose 12° up.
- **Stall.** It drops a wing in the stall, but you can catch it: 24° of bank to the left in the first second and 41 m lost before it flies again.
- **Stall with crossed controls.** Half rudder with opposite aileron makes the stall worse: it rolls 74° in the first second and loses up to 61 m. Do not do it on final.
- **Spin.** Full rudder and elevator did not hold it in a spin.

### Everyday handling

- **Pitch.** At cruise speed, 10 % of elevator adds 0.6 g. At 25 % the wing stalls: pull gently.
- **Roll.** Quick in roll: a full roll takes 1.4 s at cruise speed, and it turns 36° more after you centre the stick.
- **Rudder.** Rudder alone rolls it the same way: 13° of bank in under three seconds, with up to 29° of sideslip.
- **Everyday turns.** A 30° turn is 133 m across and takes 21 s; it costs 1.3 km/h and 6 % of elevator.
- **Tight turns.** At full throttle it holds 75° of bank without sinking: 64 m of radius, 4.2 g and 45° per second.
- **Throttle.** Opened to full throttle without touching the elevator, it pulls up so hard that it goes past inverted in 5.1 s. Add power with some down elevator ready.
- **Hands off in level flight.** After a touch of elevator and aileron, ten seconds alone leave it at 30° of bank and 24.0 m below its height.
- **Hands off in a turn.** Released at 20° of bank, it tightens the turn. The worst side loses 43 m in ten seconds.

### Aerobatics

- **Outside loop.** It completes an outside loop, 81 m deep, reaching -3.5 g.
- **Immelmann and split S.** An Immelmann gains 67 m. A split S from cruise speed loses 49 m: have more than that below you.
- **Slow and point rolls.** A 4.1 s slow roll wanders 2.8 m in height with corrections. In a four-point roll it overshoots a stop by up to 2°.
- **Snap roll.** The snap starts, at up to 202° per second, but the rotation dies 296° before the turn is complete on its worse side.
- **Knife-edge.** With rudder it holds knife-edge from 100 % throttle, using 30 % of the rudder stick. Without rudder it loses 10 m in 1.3 s.
- **Inverted.** Upside down it needs 4 % of down elevator to stay level.
- **Stall turn.** This pilot got no clean pivot in 4 tries: full rudder at walking pace was not enough by itself.
- **Hands off on vertical lines.** The nose drifts going up 5° per second toward the canopy; going down 13° per second toward the canopy.
- **Hover.** This pilot could not keep it hanging on the propeller: it lasted 14.4 s.
- **Harrier.** This pilot could not hold a harrier: a wing let go first.

### Field and wind

- **Take-off and landing.** It lifts off at 65 km/h after 12 m. Come in at 60 km/h; it then rolls 102 m.
- **Going around.** Going around from 3 m it dips to 1.5 m and is back at 15 m in 2.7 s, even opening the throttle slowly.
- **Crosswind.** In a steady slip at 65 km/h it holds its track against 24 km/h of crosswind, with 11° of bank.
- **Gusts.** A gust of 11 km/h from below adds 0.50 g and lifts it 1.9 m. The same gust from the side tips it 1°, sticks released.

### When the engine stops

- **Engine out in the climb.** If the engine stops in a full-power climb, 2.0 s without lowering the nose ends in a stall and 21 m lost ten seconds after the cut.
- **Dead-stick landing.** It glides 4.2 to 1 with the engine stopped at 65 km/h and touches at 56 km/h. At idle the propeller still helps: 6.7 to 1.

### Why it flies this way

- **Why it stalls there: CL max 1.04.** Each dm² of wing carries 107 g, and this is the most the wing can lift. With 20 % less weight the stall would drop from 46 to 41 km/h.
- **How hard it can pull: 15 g.** The load the wing can make at top speed before it stalls: the square of top speed over stall speed. Pull with care when fast. The simulator does not check whether the real structure would hold.
- **What stops it accelerating: 86 %.** Drag at top speed as a share of its weight. Standing still the engine pulls 266 % of the weight, but the propeller or fan loses thrust with speed until both meet.
- **Lift used in the tight turn: 27 %.** Of the most the wing can give, in the tightest level turn. The next steeper bank was lost with lift still to spare, so the wing is not the limit. This test does not tell power from control.
- **How well the ailerons work: 0.292.** The wing tip's sideways speed over flight speed at full aileron (pb/2V). It compares aircraft of any size and speed. For full-size aircraft NACA asked for at least 0.07.
- **How it takes a gust: 0.50 g.** If the same gust hit all at once it would add 1.6 g. This one builds up in 0.5 s, and the aircraft starts rising with it in 0.20 s. Simple theory for that gives 0.60 g; turning its nose to the wind changes it a little.
- **What speed costs: 8.2 times.** Fuel or charge used per minute at full throttle, against the slowest speed tested (60 km/h).

### Checks and gaps

- _Turn radius against V²/(g·tan bank), worst turn: 0.9 %._
- _Load factor against 1/cos bank, worst turn: -1.4 %._
- _Drag from slowing down against drag from the idle dive (the idling propeller pushes in one and brakes in the other: tens of % are normal): -23.2 %._
- _Load of the gust from below against an aircraft that only rises with it (turning its nose to the wind relieves it: 10 to 50 % less is normal): -17.2 %._
- No valid result: stall_power_on (no stall break within 40 s); loop (sideslip above 10°: rolling departure, not a clean loop); glide_turn (45°: circle completed, bank 33.1° ; 60°: circle completed, bank 39.1° ); stall_turning (45_right: not recovered ; stall_turning 45_right: stopped at the 60 m floor after 10.8 s); flaps_effect (this aircraft has no flaps).

## Mega Stick · 5° forward sweep

### Speed and energy

- **Speeds.** It stalls at 45 km/h and reaches 182 km/h level: top speed is 4.0 times the stall, a wide speed range.
- **Dive.** Straight down it reaches 220 km/h and stops accelerating. Leave 57 m to pull out.
- **Vertical.** It climbs straight up without limit and settles at 128 km/h.
- **Energy.** It slows down at once. With the throttle closed it loses half its energy in 2.8 s. Best glide is 6.8 to 1.
- **Endurance.** Level at 59 km/h it stays up 83 min and 10.0 min at full throttle, keeping 20 % in reserve. A normal flight falls in between. It goes farthest at 72 km/h.

### Slow flight and stall

- **Slow flight.** Under power it still holds height at 46 km/h, with the nose 12° up.
- **Stall.** It drops a wing in the stall, but you can catch it: 30° of bank to the left in the first second and 46 m lost before it flies again.
- **Stall with crossed controls.** Half rudder with opposite aileron makes the stall worse: it rolls 66° in the first second and loses up to 59 m. Do not do it on final.
- **Spin.** Full rudder and elevator did not hold it in a spin.

### Everyday handling

- **Pitch.** At cruise speed, 10 % of elevator adds 0.6 g. At 25 % the wing stalls: pull gently.
- **Roll.** Very quick in roll: a full roll takes 0.9 s at cruise speed, and it turns 56° more after you centre the stick.
- **Rudder.** Rudder alone rolls it hardly at all: 2° of bank in under three seconds, with up to 29° of sideslip.
- **Everyday turns.** A 30° turn is 134 m across and takes 21 s; it costs 1.2 km/h and 6 % of elevator.
- **Tight turns.** At full throttle it holds 80° of bank without sinking: 37 m of radius, 6.8 g and 77° per second.
- **Throttle.** Opened to full throttle without touching the elevator, it pulls up so hard that it goes past inverted in 5.2 s. Add power with some down elevator ready.
- **Hands off in level flight.** After a touch of elevator and aileron, ten seconds alone leave it at 30° of bank and 42.9 m below its height.
- **Hands off in a turn.** Released at 20° of bank, it tightens the turn. The worst side loses 41 m in ten seconds.

### Aerobatics

- **Outside loop.** It completes an outside loop, 78 m deep, reaching -3.6 g.
- **Immelmann and split S.** An Immelmann gains 66 m. A split S from cruise speed loses 47 m: have more than that below you.
- **Slow and point rolls.** A 4.1 s slow roll wanders 2.5 m in height with corrections. In a four-point roll it overshoots a stop by up to 1°.
- **Snap roll.** The snap starts, at up to 266° per second, but the rotation dies 283° before the turn is complete on its worse side.
- **Knife-edge.** With rudder it holds knife-edge from 100 % throttle, using 32 % of the rudder stick. Without rudder it loses 10 m in 1.3 s.
- **Inverted.** Upside down it needs 4 % of down elevator to stay level.
- **Stall turn.** This pilot got no clean pivot in 4 tries: full rudder at walking pace was not enough by itself.
- **Hands off on vertical lines.** The nose drifts going up 5° per second toward the canopy; going down 13° per second toward the canopy.
- **Hover.** This pilot could not keep it hanging on the propeller: it lasted 14.2 s.
- **Harrier.** This pilot could not hold a harrier: a wing let go first.

### Field and wind

- **Take-off and landing.** It lifts off at 62 km/h after 11 m. Come in at 59 km/h; it then rolls 101 m.
- **Going around.** Going around from 3 m it dips to 1.6 m and is back at 15 m in 2.7 s, even opening the throttle slowly.
- **Crosswind.** In a steady slip at 63 km/h it holds its track against 23 km/h of crosswind, with 11° of bank.
- **Gusts.** A gust of 11 km/h from below adds 0.49 g and lifts it 1.9 m. The same gust from the side tips it 2°, sticks released.

### When the engine stops

- **Engine out in the climb.** If the engine stops in a full-power climb, 2.0 s without lowering the nose ends in a stall and 15 m lost ten seconds after the cut.
- **Dead-stick landing.** It glides 4.2 to 1 with the engine stopped at 63 km/h and touches at 55 km/h. At idle the propeller still helps: 6.8 to 1.

### Why it flies this way

- **Why it stalls there: CL max 1.05.** Each dm² of wing carries 104 g, and this is the most the wing can lift. With 20 % less weight the stall would drop from 45 to 40 km/h.
- **How hard it can pull: 16 g.** The load the wing can make at top speed before it stalls: the square of top speed over stall speed. Pull with care when fast. The simulator does not check whether the real structure would hold.
- **What stops it accelerating: 88 %.** Drag at top speed as a share of its weight. Standing still the engine pulls 275 % of the weight, but the propeller or fan loses thrust with speed until both meet.
- **Lift used in the tight turn: 44 %.** Of the most the wing can give, in the tightest level turn. It held the steepest bank tested, so it may turn tighter.
- **How well the ailerons work: 0.442.** The wing tip's sideways speed over flight speed at full aileron (pb/2V). It compares aircraft of any size and speed. For full-size aircraft NACA asked for at least 0.07.
- **How it takes a gust: 0.49 g.** If the same gust hit all at once it would add 1.6 g. This one builds up in 0.5 s, and the aircraft starts rising with it in 0.19 s. Simple theory for that gives 0.62 g; turning its nose to the wind changes it a little.
- **What speed costs: 8.3 times.** Fuel or charge used per minute at full throttle, against the slowest speed tested (59 km/h).

### Checks and gaps

- _Turn radius against V²/(g·tan bank), worst turn: 2.2 %._
- _Load factor against 1/cos bank, worst turn: -2.4 %._
- _Drag from slowing down against drag from the idle dive (the idling propeller pushes in one and brakes in the other: tens of % are normal): -23.8 %._
- _Load of the gust from below against an aircraft that only rises with it (turning its nose to the wind relieves it: 10 to 50 % less is normal): -20.5 %._
- No valid result: stall_power_on (no stall break within 40 s); loop (sideslip above 10°: rolling departure, not a clean loop); glide_turn (45°: circle completed, bank 36.2° ; 60°: circle completed, bank 40.2° ); stall_turning (45_right: not recovered ; stall_turning 45_right: stopped at the 60 m floor after 10.7 s); flaps_effect (this aircraft has no flaps).

## Mega Stick · 7.5° aft sweep

### Speed and energy

- **Speeds.** It stalls at 47 km/h and reaches 182 km/h level: top speed is 3.8 times the stall, a wide speed range.
- **Dive.** Straight down it reaches 224 km/h and stops accelerating. Leave 59 m to pull out.
- **Vertical.** It climbs straight up without limit and settles at 123 km/h.
- **Energy.** It slows down at once. With the throttle closed it loses half its energy in 3.0 s. Best glide is 6.7 to 1.
- **Endurance.** Level at 62 km/h it stays up 80 min and 10.0 min at full throttle, keeping 20 % in reserve. A normal flight falls in between. It goes farthest at 76 km/h.

### Slow flight and stall

- **Slow flight.** Under power it still holds height at 48 km/h, with the nose 12° up.
- **Stall.** It drops a wing in the stall, but you can catch it: 29° of bank to the right in the first second and 28 m lost before it flies again.
- **Stall with crossed controls.** Half rudder with opposite aileron makes the stall worse: it rolls 85° in the first second and loses up to 47 m. Do not do it on final.
- **Spin.** Full rudder and elevator did not hold it in a spin.

### Everyday handling

- **Pitch.** At cruise speed, 10 % of elevator adds 0.6 g. At 25 % the wing stalls: pull gently.
- **Roll.** Slow in roll: a full roll takes 3.0 s at cruise speed, and it turns 9° more after you centre the stick.
- **Rudder.** Rudder alone rolls it the same way: 28° of bank in under three seconds, with up to 30° of sideslip.
- **Everyday turns.** A 30° turn is 129 m across and takes 21 s; it costs 1.4 km/h and 6 % of elevator.
- **Tight turns.** At full throttle it holds 75° of bank without sinking: 60 m of radius, 4.4 g and 48° per second.
- **Throttle.** Opened to full throttle without touching the elevator, it pulls up so hard that it goes past inverted in 5.0 s. Add power with some down elevator ready.
- **Hands off in level flight.** After a touch of elevator and aileron, ten seconds alone leave it at 9° of bank and 5.7 m below its height.
- **Hands off in a turn.** Released at 20° of bank, it tightens the turn. The worst side loses 47 m in ten seconds.

### Aerobatics

- **Immelmann and split S.** An Immelmann gains 64 m. A split S from cruise speed loses 56 m: have more than that below you.
- **Slow and point rolls.** A 4.4 s slow roll wanders 3.2 m in height with corrections. In a four-point roll it overshoots a stop by up to 3°.
- **Snap roll.** Full elevator and rudder do not stall the wing at the entry speed: it makes a barrel roll, not a snap.
- **Knife-edge.** With rudder it holds knife-edge from 100 % throttle, using 24 % of the rudder stick. Without rudder it loses 10 m in 1.3 s. The rudder also rolls it the same way: 29 % of the rudder's stick in aileron corrects it.
- **Inverted.** Upside down it needs 5 % of down elevator to stay level.
- **Stall turn.** This pilot got no clean pivot in 4 tries: full rudder at walking pace was not enough by itself.
- **Hands off on vertical lines.** The nose drifts going up 5° per second toward the canopy; going down 13° per second toward the canopy.
- **Hover.** This pilot could not keep it hanging on the propeller: it lasted 15.0 s.
- **Harrier.** This pilot could not hold a harrier: a wing let go first.

### Field and wind

- **Take-off and landing.** It lifts off at 65 km/h after 13 m. Come in at 62 km/h; it then rolls 87 m.
- **Going around.** Going around from 3 m it dips to 1.4 m and is back at 15 m in 2.8 s, even opening the throttle slowly.
- **Crosswind.** In a steady slip at 67 km/h it holds its track against 25 km/h of crosswind, with 11° of bank.
- **Gusts.** A gust of 11 km/h from below adds 0.50 g and lifts it 1.9 m. The same gust from the side tips it 2°, sticks released.

### When the engine stops

- **Engine out in the climb.** If the engine stops in a full-power climb, 2.0 s without lowering the nose ends in a stall and 26 m lost ten seconds after the cut.
- **Dead-stick landing.** It glides 4.3 to 1 with the engine stopped at 66 km/h and touches at 58 km/h. At idle the propeller still helps: 6.7 to 1.

### Why it flies this way

- **Why it stalls there: CL max 1.04.** Each dm² of wing carries 113 g, and this is the most the wing can lift. With 20 % less weight the stall would drop from 47 to 42 km/h.
- **How hard it can pull: 15 g.** The load the wing can make at top speed before it stalls: the square of top speed over stall speed. Pull with care when fast. The simulator does not check whether the real structure would hold.
- **What stops it accelerating: 82 %.** Drag at top speed as a share of its weight. Standing still the engine pulls 253 % of the weight, but the propeller or fan loses thrust with speed until both meet.
- **Lift used in the tight turn: 30 %.** Of the most the wing can give, in the tightest level turn. The next steeper bank was lost with lift still to spare, so the wing is not the limit. This test does not tell power from control.
- **How well the ailerons work: 0.151.** The wing tip's sideways speed over flight speed at full aileron (pb/2V). It compares aircraft of any size and speed. For full-size aircraft NACA asked for at least 0.07.
- **How it takes a gust: 0.50 g.** If the same gust hit all at once it would add 1.5 g. This one builds up in 0.5 s, and the aircraft starts rising with it in 0.21 s. Simple theory for that gives 0.59 g; turning its nose to the wind changes it a little.
- **What speed costs: 7.9 times.** Fuel or charge used per minute at full throttle, against the slowest speed tested (62 km/h).

### Checks and gaps

- _Turn radius against V²/(g·tan bank), worst turn: 1.3 %._
- _Load factor against 1/cos bank, worst turn: -2.0 %._
- _Drag from slowing down against drag from the idle dive (the idling propeller pushes in one and brakes in the other: tens of % are normal): -22.3 %._
- _Load of the gust from below against an aircraft that only rises with it (turning its nose to the wind relieves it: 10 to 50 % less is normal): -14.5 %._
- No valid result: stall_power_on (no stall break within 40 s); loop (sideslip above 10°: rolling departure, not a clean loop); inverted_speeds (start: inverted hold not achieved: |bank| 178.7°, vertical speed 3.02 m/s ); outside_loop (sideslip above 10°: rolling departure, not a clean loop); glide_turn (45°: circle completed, bank 31.5° ); stall_turning (45_right: not recovered ; stall_turning 45_right: stopped at the 60 m floor after 7.4 s); stall_held (wings_level: not recovered ; stall_held wings_level: stopped at the 60 m floor after 26.2 s); flaps_effect (this aircraft has no flaps).

## Mega Stick · extended wing

### Speed and energy

- **Speeds.** It stalls at 38 km/h and reaches 168 km/h level: top speed is 4.4 times the stall, a wide speed range.
- **Dive.** Straight down it reaches 207 km/h and stops accelerating. Leave 55 m to pull out.
- **Vertical.** It climbs straight up without limit and settles at 115 km/h.
- **Energy.** It slows down at once. With the throttle closed it loses half its energy in 2.5 s. Best glide is 8.8 to 1.
- **Endurance.** Level at 50 km/h it stays up 88 min and 9.1 min at full throttle, keeping 20 % in reserve. A normal flight falls in between. It goes farthest at 62 km/h.

### Slow flight and stall

- **Slow flight.** Under power it still holds height at 39 km/h, with the nose 11° up.
- **Stall.** The stall bites: 69° of bank to the left in the first second and 144 m lost before it flies again.
- **Stall with crossed controls.** Half rudder with opposite aileron makes the stall worse: it rolls 59° in the first second and loses up to 125 m. Do not do it on final.
- **Spin.** Full rudder and elevator did not hold it in a spin.

### Everyday handling

- **Pitch.** At cruise speed, 10 % of elevator adds 0.7 g. At 50 % the wing stalls: pull gently.
- **Roll.** Slow in roll: a full roll takes 3.2 s at cruise speed, and it turns 12° more after you centre the stick.
- **Rudder.** Rudder alone rolls it the same way: 32° of bank in under three seconds, with up to 27° of sideslip.
- **Everyday turns.** A 30° turn is 135 m across and takes 21 s; it costs 0.6 km/h and 5 % of elevator.
- **Tight turns.** At full throttle it holds 80° of bank without sinking: 37 m of radius, 6.0 g and 72° per second.
- **Throttle.** Opened to full throttle without touching the elevator, it pulls up so hard that it goes past inverted in 5.3 s. Add power with some down elevator ready.
- **Hands off in level flight.** After a touch of elevator and aileron, ten seconds alone leave it at 5° of bank and 3.8 m below its height.
- **Hands off in a turn.** Released at 20° of bank, to the right it tightens the turn, to the left it keeps the bank. The worst side loses 26 m in ten seconds.

### Aerobatics

- **Immelmann and split S.** An Immelmann gains 53 m. A split S from cruise speed loses 46 m: have more than that below you.
- **Slow and point rolls.** A 4.4 s slow roll wanders 4.3 m in height with corrections. In a four-point roll it overshoots a stop by up to 4°.
- **Snap roll.** Full elevator and rudder do not stall the wing at the entry speed: it makes a barrel roll, not a snap.
- **Inverted.** Upside down it needs 6 % of down elevator to stay level.
- **Hands off on vertical lines.** The nose drifts going up 6° per second toward the canopy; going down 11° per second toward the canopy.
- **Hover.** This pilot could not keep it hanging on the propeller: it lasted 6.7 s.
- **Harrier.** This pilot could not hold a harrier: a wing let go first.

### Field and wind

- **Take-off and landing.** It lifts off at 38 km/h after 5 m. Come in at 50 km/h; it then rolls 94 m.
- **Going around.** Going around from 3 m it dips to 1.9 m and is back at 15 m in 2.7 s, even opening the throttle slowly.
- **Crosswind.** In a steady slip at 54 km/h it holds its track against 13 km/h of crosswind, with 5° of bank.
- **Gusts.** A gust of 11 km/h from below adds 0.56 g and lifts it 1.5 m. The same gust from the side tips it 2°, sticks released.

### When the engine stops

- **Engine out in the climb.** If the engine stops in a full-power climb, 2.0 s without lowering the nose ends in a stall and 10 m lost ten seconds after the cut.
- **Dead-stick landing.** It glides 4.9 to 1 with the engine stopped at 54 km/h and touches at 48 km/h. At idle the propeller still helps: 8.8 to 1.

### Why it flies this way

- **Why it stalls there: CL max 1.07.** Each dm² of wing carries 76 g, and this is the most the wing can lift. With 20 % less weight the stall would drop from 38 to 34 km/h.
- **How hard it can pull: 19 g.** The load the wing can make at top speed before it stalls: the square of top speed over stall speed. Pull with care when fast. The simulator does not check whether the real structure would hold.
- **What stops it accelerating: 93 %.** Drag at top speed as a share of its weight. Standing still the engine pulls 253 % of the weight, but the propeller or fan loses thrust with speed until both meet.
- **Lift used in the tight turn: 32 %.** Of the most the wing can give, in the tightest level turn. It held the steepest bank tested, so it may turn tighter.
- **How well the ailerons work: 0.206.** The wing tip's sideways speed over flight speed at full aileron (pb/2V). It compares aircraft of any size and speed. For full-size aircraft NACA asked for at least 0.07.
- **How it takes a gust: 0.56 g.** If the same gust hit all at once it would add 2.4 g. This one builds up in 0.5 s, and the aircraft starts rising with it in 0.13 s. Simple theory for that gives 0.75 g; turning its nose to the wind changes it a little.
- **What speed costs: 9.7 times.** Fuel or charge used per minute at full throttle, against the slowest speed tested (50 km/h).

### Checks and gaps

- _Turn radius against V²/(g·tan bank), worst turn: 3.6 %._
- _Load factor against 1/cos bank, worst turn: -3.5 %._
- _Drag from slowing down against drag from the idle dive (the idling propeller pushes in one and brakes in the other: tens of % are normal): -21.9 %._
- _Load of the gust from below against an aircraft that only rises with it (turning its nose to the wind relieves it: 10 to 50 % less is normal): -25.6 %._
- No valid result: stall_power_on (no stall break within 40 s); loop (sideslip above 10°: rolling departure, not a clean loop); knife_edge (right 100 %: bank 91.1°, vertical speed 3.22 m/s, rudder saturated 17 % ; left 100 %: bank -90.3°, vertical speed 1.24 m/s, rudder saturated 0 % ); outside_loop (sideslip above 10°: rolling departure, not a clean loop); stall_turn (right_0.35Vs: no pivot in 6 s (nose not 70° down), not recovered ; left_0.35Vs: no pivot in 6 s (nose not 70° down), not recovered ); glide_turn (30°: circle completed, bank 24.3° ; 45°: circle completed, bank 32.4° ); stall_turning (45_right: not recovered ; 45_left: not recovered ); flaps_effect (this aircraft has no flaps).

## Mega Stick · biplane

### Speed and energy

- **Speeds.** It stalls at 34 km/h and reaches 169 km/h level: top speed is 4.9 times the stall, a wide speed range.
- **Dive.** Straight down it reaches 209 km/h and stops accelerating. Leave 48 m to pull out.
- **Vertical.** It climbs straight up without limit and settles at 110 km/h.
- **Energy.** It slows down at once. With the throttle closed it loses half its energy in 2.7 s. Best glide is 10.8 to 1.
- **Endurance.** Level at 45 km/h it stays up 91 min and 9.1 min at full throttle, keeping 20 % in reserve. A normal flight falls in between. It goes farthest at 69 km/h.

### Slow flight and stall

- **Slow flight.** Under power it still holds height at 35 km/h, with the nose 14° up.
- **Stall.** The stall bites: 56° of bank to the left in the first second and 48 m lost before it flies again.
- **Stall with crossed controls.** Half rudder with opposite aileron makes the stall worse: it rolls 54° in the first second and loses up to 58 m. Do not do it on final.
- **Spin.** Full rudder and elevator did not hold it in a spin.

### Everyday handling

- **Pitch.** At cruise speed, 10 % of elevator adds 0.6 g. At 50 % the wing stalls: pull gently.
- **Roll.** Quick in roll: a full roll takes 1.4 s at cruise speed, and it turns 26° more after you centre the stick.
- **Rudder.** Rudder alone rolls it the same way: 56° of bank in under three seconds, with up to 27° of sideslip.
- **Everyday turns.** A 30° turn is 137 m across and takes 22 s; it costs 0.6 km/h and 6 % of elevator.
- **Tight turns.** At full throttle it holds 80° of bank without sinking: 41 m of radius, 5.8 g and 67° per second.
- **Throttle.** Opened to full throttle without touching the elevator, it pulls up so hard that it goes past inverted in 4.9 s. Add power with some down elevator ready.
- **Hands off in level flight.** After a touch of elevator and aileron, ten seconds alone leave it at 21° of bank and 13.4 m below its height.
- **Hands off in a turn.** Released at 20° of bank, to the right it tightens the turn, to the left it keeps the bank. The worst side loses 26 m in ten seconds.

### Aerobatics

- **Immelmann and split S.** An Immelmann gains 47 m. A split S from cruise speed loses 34 m: have more than that below you.
- **Slow and point rolls.** A 4.1 s slow roll wanders 4.9 m in height with corrections. In a four-point roll it overshoots a stop by up to 4°.
- **Snap roll.** The snap starts, at up to 150° per second, but the rotation dies 323° before the turn is complete on its worse side.
- **Knife-edge.** It does not hold knife-edge even with rudder: at full throttle it sinks 0.4 m/s. Without rudder it loses 10 m in 1.2 s. The rudder also rolls it the same way: 8 % of the rudder's stick in aileron corrects it. It pulls toward the canopy: a 6 % mix of down elevator corrects it.
- **Inverted.** Upside down it needs 12 % of down elevator to stay level.
- **Hands off on vertical lines.** The nose drifts going up 8° per second toward the canopy; going down 11° per second toward the canopy.
- **Hover.** This pilot could not keep it hanging on the propeller: it lasted 8.4 s.
- **Harrier.** This pilot could not hold a harrier: a wing let go first.

### Field and wind

- **Take-off and landing.** It lifts off at 25 km/h after 3 m. Come in at 45 km/h; it then rolls 90 m.
- **Going around.** Going around from 3 m it dips to 1.8 m and is back at 15 m in 2.7 s, even opening the throttle slowly.
- **Crosswind.** In a steady slip at 48 km/h it holds its track against 17 km/h of crosswind, with 6° of bank.
- **Gusts.** A gust of 11 km/h from below adds 0.51 g and lifts it 1.5 m. The same gust from the side tips it 4°, sticks released.

### When the engine stops

- **Engine out in the climb.** If the engine stops in a full-power climb, 2.0 s without lowering the nose ends in a stall and 4 m lost ten seconds after the cut.
- **Dead-stick landing.** It glides 6.0 to 1 with the engine stopped at 48 km/h and touches at 46 km/h. At idle the propeller still helps: 10.8 to 1.

### Why it flies this way

- **Why it stalls there: CL max 1.06.** Each dm² of wing carries 61 g, and this is the most the wing can lift. With 20 % less weight the stall would drop from 34 to 31 km/h.
- **How hard it can pull: 24 g.** The load the wing can make at top speed before it stalls: the square of top speed over stall speed. Pull with care when fast. The simulator does not check whether the real structure would hold.
- **What stops it accelerating: 84 %.** Drag at top speed as a share of its weight. Standing still the engine pulls 235 % of the weight, but the propeller or fan loses thrust with speed until both meet.
- **Lift used in the tight turn: 23 %.** Of the most the wing can give, in the tightest level turn. It held the steepest bank tested, so it may turn tighter.
- **How well the ailerons work: 0.318.** The wing tip's sideways speed over flight speed at full aileron (pb/2V). It compares aircraft of any size and speed. For full-size aircraft NACA asked for at least 0.07.
- **How it takes a gust: 0.51 g.** If the same gust hit all at once it would add 2.4 g. This one builds up in 0.5 s, and the aircraft starts rising with it in 0.13 s. Simple theory for that gives 0.75 g; turning its nose to the wind changes it a little.
- **What speed costs: 9.9 times.** Fuel or charge used per minute at full throttle, against the slowest speed tested (45 km/h).

### Checks and gaps

- _Turn radius against V²/(g·tan bank), worst turn: 1.1 %._
- _Load factor against 1/cos bank, worst turn: -1.1 %._
- _Drag from slowing down against drag from the idle dive (the idling propeller pushes in one and brakes in the other: tens of % are normal): -25.6 %._
- _Load of the gust from below against an aircraft that only rises with it (turning its nose to the wind relieves it: 10 to 50 % less is normal): -32.0 %._
- No valid result: stall_power_on (no stall break within 40 s); loop (sideslip above 10°: rolling departure, not a clean loop); outside_loop (sideslip above 10°: rolling departure, not a clean loop); stall_turn (right_0.35Vs: no up-line, not recovered ; left_0.35Vs: no up-line, not recovered ); glide_turn (45°: circle completed, bank 38.6° ; 60°: circle completed, bank 51.1° ); stall_turning (45_right: not recovered ; 45_left: not recovered ); flaps_effect (this aircraft has no flaps).

## Guaro3d Twin Porter RC

### Speed and energy

- **Speeds.** It stalls at 34 km/h and reaches 100 km/h level: top speed is 3.0 times the stall, a normal speed range.
- **Dive.** Straight down it reaches 159 km/h and stops accelerating. Leave 30 m to pull out.
- **Vertical.** It climbs straight up without limit and settles at 53 km/h.
- **Energy.** It slows down at once. With the throttle closed it loses half its energy in 1.9 s. Best glide is 10.8 to 1.
- **Endurance.** Level at 44 km/h it stays up 42 min and 4.4 min at full throttle, keeping 20 % in reserve. A normal flight falls in between.

### Slow flight and stall

- **Slow flight.** Under power it still holds height at 34 km/h, with the nose 12° up.
- **Stall.** It drops a wing in the stall, but you can catch it: 40° of bank to the right in the first second and 14 m lost before it flies again.
- **Stall in a turn.** Pulled too hard in a 45° turn it may roll either way, 62° in the first second, and loses up to 22 m.
- **Stall with crossed controls.** Half rudder with opposite aileron makes the stall worse: it rolls 65° in the first second and loses up to 18 m. Do not do it on final.
- **Spin.** It spins, losing about 26 m per turn, and comes out within 0.2 turns.

### Everyday handling

- **Pitch.** At cruise speed, 10 % of elevator adds 0.2 g. At 50 % the wing stalls: pull gently.
- **Roll.** Calm in roll: a full roll takes 2.2 s at cruise speed, and it turns 32° more after you centre the stick.
- **Rudder.** Rudder alone rolls it the same way: 40° of bank in under three seconds, with up to 23° of sideslip.
- **Tight turns.** At full throttle it holds 70° of bank without sinking: 25 m of radius, 3.2 g and 62° per second.
- **Throttle.** Opened to full throttle without touching the elevator, it ends climbing at 42°.
- **Hands off in level flight.** After a touch of elevator and aileron, ten seconds alone leave it at 36° of bank and 5.2 m below its height.
- **Hands off in a turn.** Released at 20° of bank, it tightens the turn. The worst side loses 27 m in ten seconds.

### Aerobatics

- **Loop.** From 80 % of top speed a tight loop is 46 m tall and takes 5.2 s. The slowest clean loop starts at 44 km/h.
- **Outside loop.** It completes an outside loop, 41 m deep, reaching -4.3 g.
- **Immelmann and split S.** An Immelmann gains 43 m. A split S from cruise speed loses 30 m: have more than that below you.
- **Slow and point rolls.** A 4.3 s slow roll wanders 11.2 m in height with corrections. In a four-point roll it overshoots a stop by up to 3°.
- **Snap roll.** Full elevator and rudder do not stall the wing at the entry speed: it makes a barrel roll, not a snap.
- **Knife-edge.** It does not hold knife-edge even with rudder: at full throttle it sinks 19.4 m/s. Without rudder it loses 10 m in 1.0 s. The rudder also rolls it the same way: 9 % of the rudder's stick in aileron corrects it.
- **Inverted.** Upside down it needs 9 % of down elevator to stay level.
- **Stall turn.** This pilot got no clean pivot in 4 tries: full rudder at walking pace was not enough by itself.
- **Hands off on vertical lines.** The nose drifts going up 46° per second toward the belly; going down 37° per second toward the canopy.
- **Harrier.** This pilot could not hold a harrier: a wing let go first.

### Field and wind

- **Take-off and landing.** It lifts off at 50 km/h after 9 m. Come in at 44 km/h; it then rolls 27 m.
- **Going around.** Going around from 3 m it dips to 1.7 m and is back at 15 m in 3.2 s, even opening the throttle slowly.
- **Crosswind.** In a steady slip at 48 km/h it holds its track against 15 km/h of crosswind, with 8° of bank.
- **Gusts.** A gust of 11 km/h from below adds 0.48 g and lifts it 1.9 m. The same gust from the side tips it 6°, sticks released.

### When the engine stops

- **Engine out in the climb.** If the engine stops in a full-power climb, 2.0 s without lowering the nose ends in a stall and 112 m lost ten seconds after the cut.
- **Turning back.** With the engine stopped, turning around costs at least 11 m, at 30° of bank.
- **Dead-stick landing.** It glides 10.2 to 1 with the engine stopped at 47 km/h and touches at 44 km/h. The propeller stands still and this model gives it no drag, so a real one glides less.

### Why it flies this way

- **Why it stalls there: CL max 1.17.** Each dm² of wing carries 64 g, and this is the most the wing can lift. With 20 % less weight the stall would drop from 34 to 30 km/h.
- **How hard it can pull: 9 g.** The load the wing can make at top speed before it stalls: the square of top speed over stall speed. Pull with care when fast. The simulator does not check whether the real structure would hold.
- **What stops it accelerating: 68 %.** Drag at top speed as a share of its weight. Standing still the engine pulls 177 % of the weight, but the propeller or fan loses thrust with speed until both meet.
- **Lift used in the tight turn: 37 %.** Of the most the wing can give, in the tightest level turn. The next steeper bank was lost with lift still to spare, so the wing is not the limit. This test does not tell power from control.
- **How well the ailerons work: 0.252.** The wing tip's sideways speed over flight speed at full aileron (pb/2V). It compares aircraft of any size and speed. For full-size aircraft NACA asked for at least 0.07.
- **How it takes a gust: 0.48 g.** If the same gust hit all at once it would add 1.9 g. This one builds up in 0.5 s, and the aircraft starts rising with it in 0.16 s. Simple theory for that gives 0.68 g; turning its nose to the wind changes it a little.
- **Where the battery goes: 39 %.** The part of the battery's power that pushes the aircraft at twice the stall speed. The rest is lost in the propeller, the motor and the speed controller.
- **What speed costs: 9.5 times.** Fuel or charge used per minute at full throttle, against the slowest speed tested (44 km/h).

### Checks and gaps

- _Turn radius against V²/(g·tan bank), worst turn: 1.3 %._
- _Load factor against 1/cos bank, worst turn: -1.5 %._
- _Drag from slowing down against drag from the idle dive (the idling propeller pushes in one and brakes in the other: tens of % are normal): 68.9 %._
- _Load of the gust from below against an aircraft that only rises with it (turning its nose to the wind relieves it: 10 to 50 % less is normal): -29.2 %._
- No valid result: inverted_speeds (start: inverted hold not achieved: |bank| 175.6°, vertical speed -2.75 m/s ); inverted_turn (right: bank 134.7°, vertical speed -12.41 m/s ; left: bank -133.4°, vertical speed -15.51 m/s ); turn_gentle (45°: not sustained (bank 56°, -5.4 m/s vertical) ); flaps_effect (this aircraft has no flaps); hover (this aircraft's model has no propeller wake over the tail, so a hover would test the model and not the aircraft).

## P-51D Mustang 1/4

### Speed and energy

- **Speeds.** It stalls at 56 km/h and reaches 210 km/h level: top speed is 3.7 times the stall, a wide speed range.
- **Dive.** Straight down it reaches 314 km/h and was still accelerating in one of the dives when the height ran out. Leave 95 m to pull out.
- **Vertical.** From 189 km/h it goes 406 m straight up in 22 s before it runs out of speed.
- **Energy.** It keeps its speed for a moment. With the throttle closed it loses half its energy in 5.7 s. Best glide is 11.1 to 1.
- **Endurance.** Level at 73 km/h it stays up 84 min and 10.0 min at full throttle, keeping 20 % in reserve. A normal flight falls in between.

### Slow flight and stall

- **Slow flight.** Under power it still holds height at 57 km/h, with the nose 12° up.
- **Stall.** The stall bites: 95° of bank to the left in the first second and 55 m lost before it flies again.
- **Stall in a turn.** Pulled too hard in a 45° turn it may roll either way, 99° in the first second, and loses up to 70 m.
- **Spin.** It spins, losing about 55 m per turn, and comes out within 0.5 turns.
- **Flaps.** Full flap lowers the stall from 56 to 50 km/h and the take-off run from 36 to 27 m. Lowered hands off, it balloons 22 m: be ready to push.

### Everyday handling

- **Pitch.** At cruise speed, 10 % of elevator adds 0.3 g. At 50 % the wing stalls: pull gently.
- **Roll.** Slow in roll: a full roll takes 3.7 s at cruise speed, and it turns 18° more after you centre the stick.
- **Rudder.** Rudder alone rolls it the same way: 57° of bank in under three seconds, with up to 29° of sideslip.
- **Everyday turns.** A 30° turn is 199 m across and takes 26 s; it costs 2.8 km/h and 12 % of elevator.
- **Tight turns.** At full throttle it holds 80° of bank without sinking: 33 m of radius, 6.9 g and 82° per second.
- **Throttle.** Opened to full throttle without touching the elevator, it ends climbing at 45°.
- **Hands off in level flight.** After a touch of elevator and aileron, ten seconds alone leave it at 7° of bank and 4.8 m below its height.
- **Hands off in a turn.** Released at 20° of bank, to the right it tightens the turn, to the left it keeps the bank. The worst side loses 22 m in ten seconds.

### Aerobatics

- **Loop.** From 80 % of top speed a tight loop is 106 m tall and takes 6.8 s. The slowest clean loop starts at 73 km/h.
- **Outside loop.** It completes an outside loop, 118 m deep, reaching -4.6 g.
- **Immelmann and split S.** An Immelmann gains 98 m. A split S from cruise speed loses 74 m: have more than that below you.
- **Slow and point rolls.** A 4.4 s slow roll wanders 1.3 m in height with corrections. In a four-point roll it overshoots a stop by up to 7°.
- **Snap roll.** The snap starts, at up to 300° per second, but the rotation dies 64° before the turn is complete on its worse side.
- **Knife-edge.** With rudder it holds knife-edge from 100 % throttle, using 20 % of the rudder stick. Without rudder it loses 10 m in 1.2 s. The rudder also rolls it the same way: 115 % of the rudder's stick in aileron corrects it. It pulls toward the canopy: a 8 % mix of down elevator corrects it.
- **Inverted.** Upside down it needs 11 % of down elevator to stay level.
- **Stall turn.** This pilot got no clean pivot in 4 tries: full rudder at walking pace was not enough by itself.
- **Hands off on vertical lines.** The nose drifts going up it stays put; going down 16° per second toward the canopy.
- **Hover.** This pilot could not keep it hanging on the propeller: it lasted 0.9 s.
- **Harrier.** This pilot could not hold a harrier: a wing let go first.

### Field and wind

- **Take-off and landing.** It lifts off at 77 km/h after 35 m. Come in at 73 km/h; it then rolls 171 m.
- **Going around.** Going around from 3 m it touches the ground before it climbs: decide earlier.
- **Crosswind.** In a steady slip at 79 km/h it holds its track against 29 km/h of crosswind, with 15° of bank.
- **Gusts.** A gust of 11 km/h from below adds 0.49 g and lifts it 2.1 m. The same gust from the side tips it 5°, sticks released.

### When the engine stops

- **Engine out in the climb.** If the engine stops in a full-power climb, it still flies after 2.0 s without a reaction.
- **Turning back.** With the engine stopped, turning around costs at least 34 m, at 45° of bank.
- **Dead-stick landing.** It glides 7.2 to 1 with the engine stopped at 79 km/h and touches at 67 km/h. At idle the propeller still helps: 11.1 to 1.

### Why it flies this way

- **Why it stalls there: CL max 1.02.** Each dm² of wing carries 157 g, and this is the most the wing can lift. With 20 % less weight the stall would drop from 56 to 50 km/h.
- **How hard it can pull: 14 g.** The load the wing can make at top speed before it stalls: the square of top speed over stall speed. Pull with care when fast. The simulator does not check whether the real structure would hold.
- **What stops it accelerating: 47 %.** Drag at top speed as a share of its weight. Standing still the engine pulls 112 % of the weight, but the propeller or fan loses thrust with speed until both meet.
- **Lift used in the tight turn: 76 %.** Of the most the wing can give, in the tightest level turn. It held the steepest bank tested, so it may turn tighter.
- **How well the ailerons work: 0.132.** The wing tip's sideways speed over flight speed at full aileron (pb/2V). It compares aircraft of any size and speed. For full-size aircraft NACA asked for at least 0.07.
- **How it takes a gust: 0.49 g.** If the same gust hit all at once it would add 1.4 g. This one builds up in 0.5 s, and the aircraft starts rising with it in 0.22 s. Simple theory for that gives 0.56 g; turning its nose to the wind changes it a little.
- **What speed costs: 8.4 times.** Fuel or charge used per minute at full throttle, against the slowest speed tested (73 km/h).

### Checks and gaps

- _Turn radius against V²/(g·tan bank), worst turn: 1.3 %._
- _Load factor against 1/cos bank, worst turn: -1.4 %._
- _Drag from slowing down against drag from the idle dive (the idling propeller pushes in one and brakes in the other: tens of % are normal): -8.3 %._
- _Load of the gust from below against an aircraft that only rises with it (turning its nose to the wind relieves it: 10 to 50 % less is normal): -13.3 %._
- No valid result: stall_cross_controlled (left: not recovered ; stall_cross_controlled left: stopped at the 60 m floor after 8.2 s).

## F4U-1D Corsair 1/4.5

### Speed and energy

- **Speeds.** It stalls at 53 km/h and reaches 224 km/h level: top speed is 4.2 times the stall, a wide speed range.
- **Dive.** Straight down it reaches 297 km/h and was still accelerating in one of the dives when the height ran out. Leave 86 m to pull out.
- **Vertical.** It climbs straight up without limit and settles at 33 km/h.
- **Energy.** It keeps its speed for a moment. With the throttle closed it loses half its energy in 5.8 s. Best glide is 10.3 to 1.
- **Endurance.** Level at 69 km/h it stays up 88 min and 8.8 min at full throttle, keeping 20 % in reserve. A normal flight falls in between. It goes farthest at 85 km/h.

### Slow flight and stall

- **Slow flight.** Under power it still holds height at 54 km/h, with the nose 12° up.
- **Stall.** The stall bites: 74° of bank to the left in the first second and 37 m lost before it flies again.
- **Stall in a turn.** Pulled too hard in a 45° turn it tightens into the turn, 78° in the first second, and loses up to 58 m.
- **Stall with crossed controls.** Half rudder with opposite aileron makes the stall worse: it rolls 76° in the first second and loses up to 50 m. Do not do it on final.
- **Spin.** It spins, losing about 53 m per turn, and comes out within 0.6 turns.
- **Flaps.** Full flap lowers the stall from 53 to 46 km/h and the take-off run from 30 to 23 m. Lowered hands off, it balloons 20 m: be ready to push.

### Everyday handling

- **Pitch.** At cruise speed, 10 % of elevator adds 0.2 g. None of the pulls stalled the wing.
- **Roll.** Very slow in roll at cruise speed: full aileron reaches 80° per second and does not finish a roll in five seconds. Fly faster to roll.
- **Rudder.** Rudder alone rolls it the same way: 87° of bank in under three seconds, with up to 27° of sideslip.
- **Everyday turns.** A 30° turn is 160 m across and takes 23 s; it costs 3.0 km/h and 26 % of elevator.
- **Tight turns.** At full throttle it holds 75° of bank without sinking: 81 m of radius, 4.5 g and 42° per second.
- **Throttle.** Opened to full throttle without touching the elevator, it pulls up so hard that it goes past inverted in 11.4 s. Add power with some down elevator ready.
- **Hands off in level flight.** After a touch of elevator and aileron, ten seconds alone leave it at 0° of bank and 1.0 m below its height.
- **Hands off in a turn.** Released at 20° of bank, to the right it tightens the turn, to the left it keeps the bank. The worst side loses 32 m in ten seconds.

### Aerobatics

- **Loop.** From 80 % of top speed a tight loop is 103 m tall and takes 6.6 s. The slowest clean loop starts at 69 km/h.
- **Outside loop.** It completes an outside loop, 136 m deep, reaching -4.5 g.
- **Immelmann and split S.** An Immelmann gains 82 m. A split S from cruise speed loses 118 m: have more than that below you.
- **Slow and point rolls.** A 4.9 s slow roll wanders 5.5 m in height with corrections. In a four-point roll it overshoots a stop by up to 9°.
- **Snap roll.** Full elevator and rudder do not stall the wing at the entry speed: it makes a barrel roll, not a snap.
- **Inverted.** Upside down it needs 32 % of down elevator to stay level.
- **Hands off on vertical lines.** The nose drifts going up 1° per second toward the belly; going down 11° per second toward the canopy.
- **Hover.** This pilot could not keep it hanging on the propeller: it lasted 2.0 s.
- **Harrier.** This pilot could not hold a harrier: a wing let go first.

### Field and wind

- **Take-off and landing.** It lifts off at 74 km/h after 29 m. Come in at 69 km/h; it then rolls 123 m.
- **Going around.** Going around from 3 m it dips to 0.5 m and is back at 15 m in 3.7 s, even opening the throttle slowly.
- **Gusts.** A gust of 11 km/h from below adds 0.44 g and lifts it 2.0 m. The same gust from the side tips it 6°, sticks released.

### When the engine stops

- **Engine out in the climb.** If the engine stops in a full-power climb, it still flies after 2.0 s without a reaction.
- **Turning back.** With the engine stopped, turning around costs at least 29 m, at 45° of bank.
- **Dead-stick landing.** It glides 7.3 to 1 with the engine stopped at 75 km/h and touches at 65 km/h. At idle the propeller still helps: 10.3 to 1.

### Why it flies this way

- **Why it stalls there: CL max 1.09.** Each dm² of wing carries 149 g, and this is the most the wing can lift. With 20 % less weight the stall would drop from 53 to 48 km/h.
- **How hard it can pull: 18 g.** The load the wing can make at top speed before it stalls: the square of top speed over stall speed. Pull with care when fast. The simulator does not check whether the real structure would hold.
- **What stops it accelerating: 54 %.** Drag at top speed as a share of its weight. Standing still the engine pulls 130 % of the weight, but the propeller or fan loses thrust with speed until both meet.
- **Lift used in the tight turn: 28 %.** Of the most the wing can give, in the tightest level turn. The next steeper bank was lost with lift still to spare, so the wing is not the limit. This test does not tell power from control.
- **How well the ailerons work: 0.084.** The wing tip's sideways speed over flight speed at full aileron (pb/2V). It compares aircraft of any size and speed. For full-size aircraft NACA asked for at least 0.07.
- **How it takes a gust: 0.44 g.** If the same gust hit all at once it would add 1.3 g. This one builds up in 0.5 s, and the aircraft starts rising with it in 0.23 s. Simple theory for that gives 0.54 g; turning its nose to the wind changes it a little.
- **What speed costs: 9.9 times.** Fuel or charge used per minute at full throttle, against the slowest speed tested (69 km/h).

### Checks and gaps

- _Turn radius against V²/(g·tan bank), worst turn: 2.6 %._
- _Load factor against 1/cos bank, worst turn: -3.0 %._
- _Drag from slowing down against drag from the idle dive (the idling propeller pushes in one and brakes in the other: tens of % are normal): -9.1 %._
- _Load of the gust from below against an aircraft that only rises with it (turning its nose to the wind relieves it: 10 to 50 % less is normal): -19.2 %._
- No valid result: knife_edge (right 50 %: bank 91.1°, vertical speed -0.65 m/s, rudder saturated 0 % ; left 50 %: bank -90.6°, vertical speed -0.57 m/s, rudder saturated 0 % ); inverted_speeds (start: inverted hold not achieved: |bank| 120.8°, vertical speed -14.50 m/s ); inverted_turn (left: bank -134.7°, vertical speed 3.63 m/s ); stall_turn (right_0.35Vs: no up-line, not recovered ; left_0.35Vs: no up-line, not recovered ); sideslip (rudder_25: not a steady straight slip (turning -12.8°/s, full aileron 71 %) ; rudder_50: not a steady straight slip (turning 41.8°/s, full aileron 88 %) ).

## Vantage Jet

### Speed and energy

- **Speeds.** It stalls at 70 km/h and reaches 263 km/h level: top speed is 3.7 times the stall, a wide speed range.
- **Dive.** Straight down it reaches 393 km/h and was still accelerating in one of the dives when the height ran out. Leave 130 m to pull out.
- **Vertical.** From 237 km/h it goes 398 m straight up in 12 s before it runs out of speed.
- **Energy.** It keeps its speed for a moment. With the throttle closed it loses half its energy in 5.5 s. Best glide is 9.3 to 1.
- **Endurance.** Level at 91 km/h it stays up 20 min and 6.6 min at full throttle, keeping 20 % in reserve. A normal flight falls in between. It goes farthest at 140 km/h.

### Slow flight and stall

- **Slow flight.** Under power it still holds height at 71 km/h, with the nose 11° up.
- **Stall.** The stall is gentle: 0° of bank in the first second and 48 m lost before it flies again.
- **Stall in a turn.** Pulled too hard in a 45° turn it rolls out of the turn, 50° in the first second, and loses up to 48 m.
- **Stall with crossed controls.** With half rudder and opposite aileron the stall stays mild: 39° in the first second and 55 m lost.
- **Spin.** Full rudder and elevator did not hold it in a spin.
- **Flaps.** Full flap lowers the stall from 70 to 55 km/h and the take-off run from 70 to 40 m. Lowered hands off, it balloons 18 m: be ready to push.

### Everyday handling

- **Pitch.** At cruise speed, 10 % of elevator adds 0.8 g. At 25 % the wing stalls: pull gently.
- **Roll.** Quick in roll: a full roll takes 1.1 s at cruise speed, and it turns 45° more after you centre the stick.
- **Rudder.** Rudder alone rolls it the same way: 157° of bank in under three seconds, with up to 22° of sideslip.
- **Everyday turns.** A 30° turn is 277 m across and takes 31 s; it costs 3.2 km/h and 4 % of elevator.
- **Tight turns.** At full throttle it holds 80° of bank without sinking: 67 m of radius, 5.9 g and 53° per second.
- **Throttle.** Opened to full throttle without touching the elevator, it pulls up so hard that it goes past inverted in 10.1 s. Add power with some down elevator ready.
- **Hands off in level flight.** After a touch of elevator and aileron, ten seconds alone leave it at 31° of bank and 36.9 m below its height.
- **Hands off in a turn.** Released at 20° of bank, to the right it tightens the turn, to the left it keeps the bank. The worst side loses 14 m in ten seconds.

### Aerobatics

- **Loop.** From 80 % of top speed a tight loop is 132 m tall and takes 7.2 s. The slowest clean loop starts at 91 km/h.
- **Outside loop.** It completes an outside loop, 124 m deep, reaching -5.7 g.
- **Immelmann and split S.** An Immelmann gains 132 m. A split S from cruise speed loses 96 m: have more than that below you.
- **Slow and point rolls.** A 4.1 s slow roll wanders 1.9 m in height with corrections. In a four-point roll it overshoots a stop by up to 2°.
- **Snap roll.** The snap starts, at up to 234° per second, but the rotation dies 293° before the turn is complete on its worse side.
- **Knife-edge.** It does not hold knife-edge even with rudder: at full throttle it sinks 8.3 m/s. Without rudder it loses 10 m in 1.3 s. The rudder also rolls it the same way: 15 % of the rudder's stick in aileron corrects it.
- **Inverted.** Upside down it needs 4 % of down elevator to stay level.
- **Stall turn.** This pilot got no clean pivot in 4 tries: full rudder at walking pace was not enough by itself.
- **Hands off on vertical lines.** The nose drifts going up 6° per second toward the canopy; going down 11° per second toward the canopy.
- **Harrier.** This pilot could not hold a harrier: a wing let go first.

### Field and wind

- **Take-off and landing.** It lifts off at 97 km/h after 68 m. Come in at 91 km/h; it then rolls 122 m.
- **Going around.** Going around from 3 m it touches the ground before it climbs: decide earlier.
- **Crosswind.** In a steady slip at 98 km/h it holds its track against 26 km/h of crosswind, with 12° of bank.
- **Gusts.** A gust of 11 km/h from below adds 0.40 g and lifts it 2.0 m. The same gust from the side tips it 6°, sticks released.

### When the engine stops

- **Engine out in the climb.** If the engine stops in a full-power climb, it still flies after 2.0 s without a reaction.
- **Turning back.** With the engine stopped, turning around costs at least 47 m, at 45° of bank.
- **Dead-stick landing.** It glides 8.7 to 1 with the engine stopped at 98 km/h and touches at 76 km/h. The turbine was at idle, because the simulator cannot cut a running one yet.

### Why it flies this way

- **Why it stalls there: CL max 0.69.** Each dm² of wing carries 163 g, and this is the most the wing can lift. With 20 % less weight the stall would drop from 70 to 63 km/h.
- **How hard it can pull: 14 g.** The load the wing can make at top speed before it stalls: the square of top speed over stall speed. Pull with care when fast. The simulator does not check whether the real structure would hold.
- **What stops it accelerating: 64 %.** Drag at top speed as a share of its weight. Standing still the engine pulls 82 % of the weight, but the propeller or fan loses thrust with speed until both meet.
- **Lift used in the tight turn: 58 %.** Of the most the wing can give, in the tightest level turn. It held the steepest bank tested, so it may turn tighter.
- **How well the ailerons work: 0.242.** The wing tip's sideways speed over flight speed at full aileron (pb/2V). It compares aircraft of any size and speed. For full-size aircraft NACA asked for at least 0.07.
- **How it takes a gust: 0.40 g.** If the same gust hit all at once it would add 1.6 g. This one builds up in 0.5 s, and the aircraft starts rising with it in 0.20 s. Simple theory for that gives 0.60 g; turning its nose to the wind changes it a little.
- **What speed costs: 3.0 times.** Fuel or charge used per minute at full throttle, against the slowest speed tested (91 km/h).

### Checks and gaps

- _Turn radius against V²/(g·tan bank), worst turn: 1.1 %._
- _Load factor against 1/cos bank, worst turn: -1.5 %._
- _Drag from slowing down against drag from the idle dive (the idling propeller pushes in one and brakes in the other: tens of % are normal): -0.9 %._
- _Load of the gust from below against an aircraft that only rises with it (turning its nose to the wind relieves it: 10 to 50 % less is normal): -33.7 %._
- No valid result: spin_inverted (right inverted spin not recovered ; left inverted spin not recovered ); hover (static thrust is 0.82 of the weight: it cannot hang on the propeller).

## Turbo Lumber Evolution

### Speed and energy

- **Speeds.** It stalls at 31 km/h and reaches 112 km/h level: top speed is 3.6 times the stall, a wide speed range.
- **Dive.** Straight down it reaches 169 km/h and stops accelerating. Leave 27 m to pull out.
- **Vertical.** From 101 km/h it goes 200 m straight up in 25 s and is still climbing at 11 km/h.
- **Energy.** It keeps its speed for a moment. With the throttle closed it loses half its energy in 3.0 s. Best glide is 13.9 to 1.
- **Endurance.** Level at 40 km/h it stays up 65 min and 4.6 min at full throttle, keeping 20 % in reserve. A normal flight falls in between.

### Slow flight and stall

- **Slow flight.** Under power it still holds height at 30 km/h, with the nose 12° up.
- **Stall.** It runs out of elevator before the wing lets go: it mushes down wings level instead of breaking.
- **Stall with crossed controls.** With half rudder and opposite aileron the stall stays mild: 21° in the first second and 2 m lost.
- **Spin.** Full rudder and elevator did not hold it in a spin.

### Everyday handling

- **Pitch.** At cruise speed, 10 % of elevator adds 0.1 g. None of the pulls stalled the wing.
- **Roll.** Quick in roll: a full roll takes 1.7 s at cruise speed, and it turns 40° more after you centre the stick.
- **Rudder.** Rudder alone rolls it the same way: 54° of bank in under three seconds, with up to 15° of sideslip.
- **Everyday turns.** A 30° turn is 54 m across and takes 13 s; it costs 1.3 km/h and 27 % of elevator.
- **Tight turns.** At full throttle it holds 80° of bank without sinking: 12 m of radius, 6.8 g and 134° per second.
- **Throttle.** Opened to full throttle without touching the elevator, it pulls up so hard that it goes past inverted in 4.5 s. Add power with some down elevator ready.
- **Hands off in level flight.** After a touch of elevator and aileron, ten seconds alone leave it at 34° of bank and 3.4 m below its height.
- **Hands off in a turn.** Released at 20° of bank, it tightens the turn. The worst side loses 16 m in ten seconds.

### Aerobatics

- **Loop.** From 80 % of top speed a tight loop is 39 m tall and takes 4.5 s. The slowest clean loop starts at 40 km/h.
- **Outside loop.** It completes an outside loop, 51 m deep, reaching -3.9 g.
- **Immelmann and split S.** An Immelmann gains 37 m. A split S from cruise speed loses 29 m: have more than that below you.
- **Slow and point rolls.** A 4.3 s slow roll wanders 4.1 m in height with corrections. In a four-point roll it overshoots a stop by up to 3°.
- **Snap roll.** Full elevator and rudder do not stall the wing at the entry speed: it makes a barrel roll, not a snap.
- **Knife-edge.** It does not hold knife-edge even with rudder: at full throttle it sinks 20.7 m/s. Without rudder it loses 10 m in 1.2 s. The rudder also rolls it the same way: 14 % of the rudder's stick in aileron corrects it. It pulls toward the canopy: a 32 % mix of down elevator corrects it.
- **Inverted.** Upside down it needs 45 % of down elevator to stay level.
- **Stall turn.** This pilot got no clean pivot in 4 tries: full rudder at walking pace was not enough by itself.
- **Hover.** This pilot could not keep it hanging on the propeller: it lasted 0.5 s.
- **Harrier.** This pilot could not hold a harrier: a wing let go first.

### Field and wind

- **Take-off and landing.** It lifts off at 44 km/h after 10 m. Come in at 40 km/h; it then rolls 66 m.
- **Going around.** Going around from 3 m it dips to 1.8 m and is back at 15 m in 3.5 s, even opening the throttle slowly.
- **Crosswind.** In a steady slip at 44 km/h it holds its track against 12 km/h of crosswind, with 6° of bank.
- **Gusts.** A gust of 11 km/h from below adds 0.37 g and lifts it 2.1 m. The same gust from the side tips it 5°, sticks released.

### When the engine stops

- **Engine out in the climb.** If the engine stops in a full-power climb, 2.0 s without lowering the nose ends in a stall and 3 m lost ten seconds after the cut.
- **Turning back.** With the engine stopped, turning around costs at least 7 m, at 30° of bank.
- **Dead-stick landing.** It glides 13.7 to 1 with the engine stopped at 43 km/h and touches at 41 km/h. The propeller stands still and this model gives it no drag, so a real one glides less.

### Why it flies this way

- **What sets its slowest speed: CL 1.46.** Each dm² of wing carries 67 g. The elevator runs out before the wing stalls, so this is the lift the elevator can ask for, not the most the wing could give.
- **How hard it can pull: 13 g.** The load the wing can make at top speed before it stalls: the square of top speed over stall speed. Pull with care when fast. The simulator does not check whether the real structure would hold.
- **What stops it accelerating: 49 %.** Drag at top speed as a share of its weight. Standing still the engine pulls 111 % of the weight, but the propeller or fan loses thrust with speed until both meet.
- **Lift used in the tight turn: 62 %.** Of the most the wing can give, in the tightest level turn. It held the steepest bank tested, so it may turn tighter.
- **How well the ailerons work: 0.305.** The wing tip's sideways speed over flight speed at full aileron (pb/2V). It compares aircraft of any size and speed. For full-size aircraft NACA asked for at least 0.07.
- **How it takes a gust: 0.37 g.** If the same gust hit all at once it would add 1.8 g. This one builds up in 0.5 s, and the aircraft starts rising with it in 0.17 s. Simple theory for that gives 0.66 g; turning its nose to the wind changes it a little.
- **Where the battery goes: 53 %.** The part of the battery's power that pushes the aircraft at twice the stall speed. The rest is lost in the propeller, the motor and the speed controller.
- **What speed costs: 14.3 times.** Fuel or charge used per minute at full throttle, against the slowest speed tested (40 km/h).

### Checks and gaps

- _Turn radius against V²/(g·tan bank), worst turn: 4.4 %._
- _Load factor against 1/cos bank, worst turn: -4.3 %._
- _Drag from slowing down against drag from the idle dive (the idling propeller pushes in one and brakes in the other: tens of % are normal): 7.6 %._
- _Load of the gust from below against an aircraft that only rises with it (turning its nose to the wind relieves it: 10 to 50 % less is normal): -43.9 %._
- No valid result: inverted_speeds (start: inverted hold not achieved: |bank| 179.0°, vertical speed 1.58 m/s ); inverted_turn (left: bank -134.8°, vertical speed 1.55 m/s ); spin_inverted (right inverted spin not recovered ; left inverted spin not recovered ); trim_lines (up: no steady line; released with the nose still moving); flaps_effect (this aircraft has no flaps).

## MoonRunner X99

### Speed and energy

- **Speeds.** It stalls at 32 km/h and reaches 102 km/h level: top speed is 3.2 times the stall, a normal speed range.
- **Dive.** Straight down it reaches 147 km/h and stops accelerating. Leave 29 m to pull out.
- **Vertical.** From 92 km/h it goes 123 m straight up; then the controls no longer hold the line and the nose falls away.
- **Energy.** It slows down at once. With the throttle closed it loses half its energy in 2.4 s. Best glide is 9.0 to 1.
- **Endurance.** Level at 42 km/h it stays up 74 min and 9.0 min at full throttle, keeping 20 % in reserve. A normal flight falls in between.

### Slow flight and stall

- **Slow flight.** Under power it still holds height at 30 km/h, with the nose 10° up.
- **Stall.** It runs out of elevator before the wing lets go: it mushes down wings level instead of breaking.
- **Stall in a turn.** Pulled too hard in a 45° turn it may roll either way, 176° in the first second, and loses up to 35 m.
- **Stall with crossed controls.** With half rudder and opposite aileron the stall stays mild: 16° in the first second and 2 m lost.
- **Spin.** Full rudder and elevator did not hold it in a spin.

### Everyday handling

- **Pitch.** At cruise speed, 10 % of elevator adds 0.2 g. At 50 % the wing stalls: pull gently.
- **Roll.** Slow in roll: a full roll takes 3.7 s at cruise speed, and it turns 3° more after you centre the stick.
- **Rudder.** The rudder stick does almost nothing: turn it with the ailerons.
- **Everyday turns.** A 30° turn is 73 m across and takes 18 s; it costs 1.0 km/h and 12 % of elevator.
- **Tight turns.** At full throttle it holds 80° of bank without sinking: 8 m of radius, 6.9 g and 162° per second.
- **Throttle.** Opened to full throttle without touching the elevator, it pulls up so hard that it goes past inverted in 4.0 s. Add power with some down elevator ready.
- **Hands off in level flight.** After a touch of elevator and aileron, ten seconds alone leave it at 1° of bank and 0.9 m above its height.
- **Hands off in a turn.** Released at 20° of bank, it levels itself. The worst side loses 1 m in ten seconds.

### Aerobatics

- **Loop.** From 80 % of top speed a tight loop is 37 m tall and takes 4.6 s. The slowest clean loop starts at 42 km/h.
- **Outside loop.** It completes an outside loop, 52 m deep, reaching -3.5 g.
- **Immelmann and split S.** An Immelmann gains 28 m. A split S from cruise speed loses 46 m: have more than that below you.
- **Slow and point rolls.** A 4.5 s slow roll wanders 14.6 m in height with corrections. In a four-point roll it overshoots a stop by up to 2°.
- **Snap roll.** Full elevator and rudder do not stall the wing at the entry speed: it makes a barrel roll, not a snap.
- **Knife-edge.** It does not hold knife-edge even with rudder: at full throttle it sinks 34.4 m/s. Without rudder it loses 10 m in 1.4 s. It pulls toward the canopy: a 28 % mix of down elevator corrects it.
- **Inverted.** Upside down it needs 46 % of down elevator to stay level.
- **Stall turn.** This pilot got no clean pivot in 4 tries: full rudder at walking pace was not enough by itself.
- **Harrier.** This pilot could not hold a harrier: a wing let go first.

### Field and wind

- **Crosswind.** It cannot slip, so in a crosswind it has to land pointing into the wind.
- **Gusts.** A gust of 11 km/h from below adds 0.59 g and lifts it 1.8 m. The same gust from the side tips it 5°, sticks released.

### When the engine stops

- **Engine out in the climb.** If the engine stops in a full-power climb, 2.0 s without lowering the nose ends in a stall and 52 m lost ten seconds after the cut.

### Why it flies this way

- **What sets its slowest speed: CL 0.83.** Each dm² of wing carries 42 g. The elevator runs out before the wing stalls, so this is the lift the elevator can ask for, not the most the wing could give.
- **How hard it can pull: 10 g.** The load the wing can make at top speed before it stalls: the square of top speed over stall speed. Pull with care when fast. The simulator does not check whether the real structure would hold.
- **What stops it accelerating: 56 %.** Drag at top speed as a share of its weight. Standing still the engine pulls 131 % of the weight, but the propeller or fan loses thrust with speed until both meet.
- **Lift used in the tight turn: 97 %.** Of the most the wing can give, in the tightest level turn. The wing is close to its limit: more power would not tighten the turn much.
- **How well the ailerons work: 0.214.** The wing tip's sideways speed over flight speed at full aileron (pb/2V). It compares aircraft of any size and speed. For full-size aircraft NACA asked for at least 0.07.
- **How it takes a gust: 0.59 g.** If the same gust hit all at once it would add 2.7 g. This one builds up in 0.5 s, and the aircraft starts rising with it in 0.11 s. Simple theory for that gives 0.78 g; turning its nose to the wind changes it a little.
- **Where the battery goes: 64 %.** The part of the battery's power that pushes the aircraft at twice the stall speed. The rest is lost in the propeller, the motor and the speed controller.
- **What speed costs: 8.3 times.** Fuel or charge used per minute at full throttle, against the slowest speed tested (42 km/h).

### Checks and gaps

- _Turn radius against V²/(g·tan bank), worst turn: 27.9 %._
- _Load factor against 1/cos bank, worst turn: -15.0 %._
- _Drag from slowing down against drag from the idle dive (the idling propeller pushes in one and brakes in the other: tens of % are normal): 15.7 %._
- _Load of the gust from below against an aircraft that only rises with it (turning its nose to the wind relieves it: 10 to 50 % less is normal): -24.5 %._
- No valid result: turn_60 (left: bank -54.8°, vertical speed 0.06 m/s); takeoff (no qualified runway start for this aircraft); landing (no qualified runway start for this aircraft); inverted_speeds (start: inverted hold not achieved: |bank| 138.0°, vertical speed -26.32 m/s ); inverted_turn (right: bank 136.2°, vertical speed -1.32 m/s ); glide_turn (60°: circle completed, bank 53.7° ); dead_stick_landing (no qualified runway start for this aircraft); go_around (no qualified runway start for this aircraft); trim_lines (up: no steady line; released with the nose still moving); flaps_effect (this aircraft has no flaps); hover (this aircraft's model has no propeller wake over the tail, so a hover would test the model and not the aircraft).
