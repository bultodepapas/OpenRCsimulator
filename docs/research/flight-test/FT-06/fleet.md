# Aircraft character

Predictions of the simulator's model, not measurements of a real aircraft. ft-card-v6, commit `1a1cb39c0a`.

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

## Ugly Stick

- **Speeds.** It stalls at 35 km/h and reaches 118 km/h level: top speed is 3.4 times the stall, a normal speed range.
- **Slow flight.** Under power it still holds height at 35 km/h, with the nose 12° up.
- **Stall.** The stall bites: 82° of bank to the left in the first second and 34 m lost before it flies again.
- **Pitch.** At cruise speed, 10 % of elevator adds 0.3 g. At 50 % the wing stalls: pull gently.
- **Roll.** Calm in roll: a full roll takes 2.9 s at cruise speed, and it turns 18° more after you centre the stick.
- **Everyday turns.** A 30° turn is 71 m across and takes 15 s; it costs 1.8 km/h and 12 % of elevator.
- **Tight turns.** At full throttle it holds 80° of bank without sinking: 16 m of radius, 6.3 g and 110° per second.
- **Vertical.** It climbs straight up without limit and settles at 57 km/h.
- **Dive.** Straight down it reaches 160 km/h and stops accelerating. Leave 44 m to pull out.
- **Loop.** From 80 % of top speed a tight loop is 44 m tall and takes 4.6 s. The slowest clean loop starts at 45 km/h.
- **Knife-edge.** With rudder it holds knife-edge from 100 % throttle, using 22 % of the rudder stick. Without rudder it loses 10 m in 1.2 s. The rudder also rolls it the same way: 137 % of the rudder's stick in aileron corrects it. It pulls toward the belly: a 5 % mix of up elevator corrects it.
- **Inverted.** Upside down it needs 6 % of down elevator to stay level.
- **Hands off on vertical lines.** The nose drifts going up 6° per second toward the canopy; going down 16° per second toward the canopy.
- **Energy.** It slows down at once. With the throttle closed it loses half its energy in 2.4 s. Best glide is 9.1 to 1.
- **Take-off and landing.** It lifts off at 53 km/h after 12 m. Come in at 45 km/h; it then rolls 83 m.
- **Spin.** It spins, losing about 31 m per turn, and comes out within 0.2 turns.
- **Hands off in level flight.** After a touch of elevator and aileron, ten seconds alone leave it at 8° of bank and 0.5 m below its height.
- _Turn radius against V²/(g·tan bank), worst turn: -7.4 %._
- _Load factor against 1/cos bank, worst turn: 7.1 %._
- _Drag from slowing down against drag from the idle dive (the idling propeller pushes in one and brakes in the other: tens of % are normal): 12.9 %._
- No valid result: flaps_effect (this aircraft has no flaps).

## Ugly Stick · MAX-61FX

- **Speeds.** It stalls at 36 km/h and reaches 137 km/h level: top speed is 3.8 times the stall, a wide speed range.
- **Slow flight.** Under power it still holds height at 36 km/h, with the nose 12° up.
- **Stall.** The stall bites: 85° of bank to the left in the first second and 31 m lost before it flies again.
- **Pitch.** At cruise speed, 10 % of elevator adds 0.5 g. None of the pulls stalled the wing.
- **Roll.** Calm in roll: a full roll takes 2.4 s at cruise speed, and it turns 19° more after you centre the stick.
- **Everyday turns.** A 30° turn is 135 m across and takes 21 s; it costs 0.8 km/h and 6 % of elevator.
- **Tight turns.** At full throttle it holds 80° of bank without sinking: 24 m of radius, 6.0 g and 90° per second.
- **Vertical.** From 123 km/h it goes 541 m straight up in 25 s and is still climbing at 68 km/h.
- **Dive.** Straight down it reaches 178 km/h and stops accelerating. Leave 54 m to pull out.
- **Loop.** From 80 % of top speed a tight loop is 46 m tall and takes 4.1 s. The slowest clean loop starts at 47 km/h.
- **Knife-edge.** With rudder it holds knife-edge from 50 % throttle, using 53 % of the rudder stick. Without rudder it loses 10 m in 1.2 s. The rudder also rolls it the same way: 82 % of the rudder's stick in aileron corrects it.
- **Inverted.** Upside down it needs 7 % of down elevator to stay level.
- **Hands off on vertical lines.** The nose drifts going up 6° per second toward the canopy; going down 13° per second toward the canopy.
- **Energy.** It slows down at once. With the throttle closed it loses half its energy in 2.5 s. Best glide is 12.5 to 1.
- **Take-off and landing.** It lifts off at 54 km/h after 13 m. Come in at 47 km/h; it then rolls 84 m.
- **Spin.** It spins, losing about 31 m per turn, and comes out within 0.4 turns.
- **Hands off in level flight.** After a touch of elevator and aileron, ten seconds alone leave it at 9° of bank and 2.3 m below its height.
- _Turn radius against V²/(g·tan bank), worst turn: 3.2 %._
- _Load factor against 1/cos bank, worst turn: -3.5 %._
- _Drag from slowing down against drag from the idle dive (the idling propeller pushes in one and brakes in the other: tens of % are normal): -23.0 %._
- No valid result: stall_power_on (no stall break within 40 s); flaps_effect (this aircraft has no flaps).

## Ugly Stick · MAX-55AX

- **Speeds.** It stalls at 34 km/h and reaches 140 km/h level: top speed is 4.0 times the stall, a wide speed range.
- **Slow flight.** Under power it still holds height at 34 km/h, with the nose 12° up.
- **Stall.** The stall bites: 79° of bank to the left in the first second and 24 m lost before it flies again.
- **Pitch.** At cruise speed, 10 % of elevator adds 0.5 g. None of the pulls stalled the wing.
- **Roll.** Calm in roll: a full roll takes 2.3 s at cruise speed, and it turns 19° more after you centre the stick.
- **Everyday turns.** A 30° turn is 136 m across and takes 22 s; it costs 0.6 km/h and 6 % of elevator.
- **Tight turns.** At full throttle it holds 80° of bank without sinking: 23 m of radius, 6.1 g and 91° per second.
- **Vertical.** It climbs straight up without limit and settles at 44 km/h.
- **Loop.** From 80 % of top speed a tight loop is 44 m tall and takes 4.0 s. The slowest clean loop starts at 45 km/h.
- **Inverted.** Upside down it needs 6 % of down elevator to stay level.
- **Hands off on vertical lines.** The nose drifts going up 6° per second toward the canopy; going down 12° per second toward the canopy.
- **Energy.** It slows down at once. With the throttle closed it loses half its energy in 2.4 s. Best glide is 14.3 to 1.
- **Take-off and landing.** It lifts off at 51 km/h after 14 m. Come in at 45 km/h; it then rolls 84 m.
- **Spin.** It spins, losing about 26 m per turn, and comes out within 0.4 turns.
- **Hands off in level flight.** After a touch of elevator and aileron, ten seconds alone leave it at 8° of bank and 1.7 m below its height.
- _Turn radius against V²/(g·tan bank), worst turn: 3.4 %._
- _Load factor against 1/cos bank, worst turn: -3.5 %._
- No valid result: knife_edge (right 50 %: bank 89.8°, vertical speed -0.71 m/s, rudder saturated 0 % ; left 50 %: bank -89.9°, vertical speed -0.70 m/s, rudder saturated 0 % ); dive (100pct: simulation fault: step rejected: RK joint stage evaluation is nonfinite or malformed; dive tick 824: simulation fault: step rejected: RK joint stage evaluation is nonfinite or malformed); knife_edge_no_rudder (right: simulation fault: step rejected: RK joint stage evaluation is nonfinite or malformed; left: simulation fault: step rejected: RK joint stage evaluation is nonfinite or malformed); flaps_effect (this aircraft has no flaps).

## Ugly Stick · FS-64V

- **Speeds.** It stalls at 34 km/h and reaches 99 km/h level: top speed is 3.0 times the stall, a normal speed range.
- **Slow flight.** Under power it still holds height at 33 km/h, with the nose 12° up.
- **Stall.** The stall bites: 83° of bank to the left in the first second and 27 m lost before it flies again.
- **Pitch.** At cruise speed, 10 % of elevator adds 0.5 g. None of the pulls stalled the wing.
- **Roll.** Calm in roll: a full roll takes 2.4 s at cruise speed, and it turns 21° more after you centre the stick.
- **Everyday turns.** A 30° turn is 137 m across and takes 22 s; it costs 0.4 km/h and 6 % of elevator.
- **Tight turns.** At full throttle it holds 80° of bank without sinking: 10 m of radius, 6.2 g and 139° per second.
- **Vertical.** It climbs straight up without limit and settles at 48 km/h.
- **Dive.** Straight down it reaches 131 km/h and stops accelerating. Leave 46 m to pull out.
- **Loop.** From 80 % of top speed a tight loop is 32 m tall and takes 4.0 s. The slowest clean loop starts at 44 km/h.
- **Knife-edge.** With rudder it holds knife-edge from 100 % throttle, using 44 % of the rudder stick. Without rudder it loses 10 m in 1.3 s. The rudder also rolls it the same way: 94 % of the rudder's stick in aileron corrects it.
- **Inverted.** Upside down it needs 6 % of down elevator to stay level.
- **Hands off on vertical lines.** The nose drifts going up 7° per second toward the canopy; going down 15° per second toward the canopy.
- **Energy.** It slows down at once. With the throttle closed it loses half its energy in 2.5 s. Best glide is 9.0 to 1.
- **Take-off and landing.** It lifts off at 50 km/h after 14 m. Come in at 44 km/h; it then rolls 88 m.
- **Spin.** It spins, losing about 34 m per turn, and comes out within 0.3 turns.
- **Hands off in level flight.** After a touch of elevator and aileron, ten seconds alone leave it at 6° of bank and 3.8 m above its height.
- _Turn radius against V²/(g·tan bank), worst turn: 5.1 %._
- _Load factor against 1/cos bank, worst turn: -6.2 %._
- _Drag from slowing down against drag from the idle dive (the idling propeller pushes in one and brakes in the other: tens of % are normal): -29.7 %._
- No valid result: flaps_effect (this aircraft has no flaps).

## Ugly Stick · Electric 6S

- **Speeds.** It stalls at 33 km/h and reaches 122 km/h level: top speed is 3.7 times the stall, a wide speed range.
- **Slow flight.** Under power it still holds height at 33 km/h, with the nose 12° up.
- **Stall.** It drops a wing in the stall, but you can catch it: 25° of bank to the right in the first second and 15 m lost before it flies again.
- **Pitch.** At cruise speed, 10 % of elevator adds 0.3 g. At 50 % the wing stalls: pull gently.
- **Roll.** Calm in roll: a full roll takes 2.8 s at cruise speed, and it turns 12° more after you centre the stick.
- **Everyday turns.** A 30° turn is 71 m across and takes 15 s; it costs 1.7 km/h and 10 % of elevator.
- **Tight turns.** At full throttle it holds 80° of bank without sinking: 9 m of radius, 8.3 g and 172° per second.
- **Vertical.** It climbs straight up without limit and settles at 55 km/h.
- **Dive.** Straight down it reaches 168 km/h and stops accelerating. Leave 46 m to pull out.
- **Loop.** From 80 % of top speed a tight loop is 42 m tall and takes 4.2 s. The slowest clean loop starts at 43 km/h.
- **Knife-edge.** With rudder it holds knife-edge from 100 % throttle, using 16 % of the rudder stick. Without rudder it loses 10 m in 1.3 s. The rudder also rolls it the same way: 160 % of the rudder's stick in aileron corrects it. It pulls toward the belly: a 7 % mix of up elevator corrects it.
- **Inverted.** Upside down it needs 3 % of down elevator to stay level.
- **Hands off on vertical lines.** The nose drifts going up 3° per second toward the canopy; going down 11° per second toward the canopy.
- **Energy.** It slows down at once. With the throttle closed it loses half its energy in 2.5 s. Best glide is 11.1 to 1.
- **Take-off and landing.** It lifts off at 51 km/h after 10 m. Come in at 43 km/h; it then rolls 49 m.
- **Spin.** It spins, losing about 26 m per turn, and comes out within 0.3 turns.
- **Hands off in level flight.** After a touch of elevator and aileron, ten seconds alone leave it at 6° of bank and 1.1 m below its height.
- _Turn radius against V²/(g·tan bank), worst turn: 7.4 %._
- _Load factor against 1/cos bank, worst turn: -8.5 %._
- _Drag from slowing down against drag from the idle dive (the idling propeller pushes in one and brakes in the other: tens of % are normal): 15.8 %._
- No valid result: flaps_effect (this aircraft has no flaps).

## Great Planes Extra 300S .60

- **Speeds.** It stalls at 40 km/h and reaches 148 km/h level: top speed is 3.7 times the stall, a wide speed range.
- **Slow flight.** Under power it still holds height at 42 km/h, with the nose 13° up.
- **Stall.** The stall is gentle: 11° of bank in the first second and 32 m lost before it flies again.
- **Pitch.** At cruise speed, 10 % of elevator adds 0.6 g. At 50 % the wing stalls: pull gently.
- **Roll.** Quick in roll: a full roll takes 1.4 s at cruise speed, and it turns 35° more after you centre the stick.
- **Everyday turns.** A 30° turn is 161 m across and takes 24 s; it costs 1.7 km/h and 5 % of elevator.
- **Tight turns.** At full throttle it holds 75° of bank without sinking: 35 m of radius, 4.1 g and 61° per second.
- **Vertical.** From 134 km/h it goes 122 m straight up in 6 s before it runs out of speed.
- **Dive.** Straight down it reaches 242 km/h and was still accelerating in one of the dives when the height ran out. Leave 66 m to pull out.
- **Loop.** From 80 % of top speed a tight loop is 49 m tall and takes 4.8 s. The slowest clean loop starts at 52 km/h.
- **Knife-edge.** It does not hold knife-edge even with rudder: at full throttle it sinks 13.0 m/s. Without rudder it loses 10 m in 1.2 s.
- **Inverted.** Upside down it needs 11 % of down elevator to stay level.
- **Hands off on vertical lines.** The nose drifts going up 5° per second toward the canopy; going down 20° per second toward the canopy.
- **Energy.** It keeps its speed for a moment. With the throttle closed it loses half its energy in 4.5 s. Best glide is 13.2 to 1.
- **Take-off and landing.** It lifts off at 54 km/h after 22 m. Come in at 52 km/h; it then rolls 106 m.
- **Spin.** Full rudder and elevator did not hold it in a spin.
- **Hands off in level flight.** After a touch of elevator and aileron, ten seconds alone leave it at 29° of bank and 26.3 m below its height.
- _Turn radius against V²/(g·tan bank), worst turn: 2.1 %._
- _Load factor against 1/cos bank, worst turn: -2.4 %._
- _Drag from slowing down against drag from the idle dive (the idling propeller pushes in one and brakes in the other: tens of % are normal): -11.7 %._
- No valid result: flaps_effect (this aircraft has no flaps).

## Extra 300 EP

- **Speeds.** It stalls at 29 km/h and reaches 102 km/h level: top speed is 3.5 times the stall, a normal speed range.
- **Slow flight.** Under power it still holds height at 29 km/h, with the nose 13° up.
- **Stall.** The stall bites: 49° of bank to the left in the first second and 49 m lost before it flies again.
- **Pitch.** At cruise speed, 10 % of elevator adds 0.8 g. At 25 % the wing stalls: pull gently.
- **Roll.** Very quick in roll: a full roll takes 0.7 s at cruise speed, and it turns 64° more after you centre the stick.
- **Everyday turns.** A 30° turn is 64 m across and takes 15 s; it costs 1.6 km/h and 5 % of elevator.
- **Tight turns.** At full throttle it holds 75° of bank without sinking: 18 m of radius, 4.2 g and 85° per second.
- **Vertical.** It climbs straight up without limit and settles at 59 km/h.
- **Dive.** Straight down it reaches 141 km/h and stops accelerating. Leave 36 m to pull out.
- **Loop.** From 80 % of top speed a tight loop is 30 m tall and takes 3.6 s. The slowest clean loop starts at 38 km/h.
- **Knife-edge.** With rudder it holds knife-edge from 100 % throttle, using 62 % of the rudder stick. Without rudder it loses 10 m in 1.2 s.
- **Inverted.** Upside down it needs 3 % of down elevator to stay level.
- **Hands off on vertical lines.** The nose drifts going up 2° per second toward the canopy; going down 20° per second toward the canopy.
- **Energy.** It slows down at once. With the throttle closed it loses half its energy in 2.2 s. Best glide is 8.3 to 1.
- **Take-off and landing.** It lifts off at 40 km/h after 6 m. Come in at 38 km/h; it then rolls 42 m.
- **Spin.** Full rudder and elevator did not hold it in a spin.
- **Hands off in level flight.** After a touch of elevator and aileron, ten seconds alone leave it at 41° of bank and 24.3 m below its height.
- _Turn radius against V²/(g·tan bank), worst turn: 1.7 %._
- _Load factor against 1/cos bank, worst turn: -2.2 %._
- _Drag from slowing down against drag from the idle dive (the idling propeller pushes in one and brakes in the other: tens of % are normal): 11.7 %._
- No valid result: flaps_effect (this aircraft has no flaps).

## Big Gasser 123

- **Speeds.** It stalls at 46 km/h and reaches 160 km/h level: top speed is 3.5 times the stall, a wide speed range.
- **Slow flight.** Under power it still holds height at 46 km/h, with the nose 13° up.
- **Stall.** It drops a wing in the stall, but you can catch it: 29° of bank to the left in the first second and 34 m lost before it flies again.
- **Pitch.** At cruise speed, 10 % of elevator adds 0.6 g. At 25 % the wing stalls: pull gently.
- **Roll.** Quick in roll: a full roll takes 1.1 s at cruise speed, and it turns 42° more after you centre the stick.
- **Everyday turns.** A 30° turn is 160 m across and takes 23 s; it costs 2.1 km/h and 5 % of elevator.
- **Tight turns.** At full throttle it holds 75° of bank without sinking: 48 m of radius, 4.1 g and 52° per second.
- **Vertical.** It climbs straight up without limit and settles at 95 km/h.
- **Dive.** Straight down it reaches 209 km/h and stops accelerating. Leave 72 m to pull out.
- **Loop.** From 80 % of top speed a tight loop is 64 m tall and takes 5.0 s. The slowest clean loop starts at 59 km/h.
- **Knife-edge.** With rudder it holds knife-edge from 100 % throttle, using 62 % of the rudder stick. Without rudder it loses 10 m in 1.2 s.
- **Inverted.** Upside down it needs 5 % of down elevator to stay level.
- **Hands off on vertical lines.** The nose drifts going up 5° per second toward the canopy; going down 14° per second toward the canopy.
- **Energy.** It slows down at once. With the throttle closed it loses half its energy in 2.8 s. Best glide is 6.3 to 1.
- **Take-off and landing.** It lifts off at 63 km/h after 13 m. Come in at 59 km/h; it then rolls 98 m.
- **Spin.** Full rudder and elevator did not hold it in a spin.
- **Hands off in level flight.** After a touch of elevator and aileron, ten seconds alone leave it at 31° of bank and 34.4 m below its height.
- _Turn radius against V²/(g·tan bank), worst turn: 0.9 %._
- _Load factor against 1/cos bank, worst turn: -1.2 %._
- _Drag from slowing down against drag from the idle dive (the idling propeller pushes in one and brakes in the other: tens of % are normal): -7.4 %._
- No valid result: stall_power_on (no stall break within 40 s); flaps_effect (this aircraft has no flaps).

## Mega Stick

- **Speeds.** It stalls at 46 km/h and reaches 182 km/h level: top speed is 3.9 times the stall, a wide speed range.
- **Slow flight.** Under power it still holds height at 46 km/h, with the nose 12° up.
- **Stall.** It drops a wing in the stall, but you can catch it: 22° of bank to the left in the first second and 33 m lost before it flies again.
- **Pitch.** At cruise speed, 10 % of elevator adds 0.6 g. At 25 % the wing stalls: pull gently.
- **Roll.** Quick in roll: a full roll takes 1.4 s at cruise speed, and it turns 25° more after you centre the stick.
- **Everyday turns.** A 30° turn is 134 m across and takes 21 s; it costs 1.2 km/h and 6 % of elevator.
- **Tight turns.** At full throttle it holds 80° of bank without sinking: 45 m of radius, 5.8 g and 64° per second.
- **Vertical.** It climbs straight up without limit and settles at 128 km/h.
- **Dive.** Straight down it reaches 221 km/h and stops accelerating. Leave 58 m to pull out.
- **Loop.** From 80 % of top speed a tight loop is 67 m tall and takes 4.6 s. The slowest clean loop starts at 60 km/h.
- **Knife-edge.** With rudder it holds knife-edge from 100 % throttle, using 26 % of the rudder stick. Without rudder it loses 10 m in 1.3 s. The rudder also rolls it the same way: 31 % of the rudder's stick in aileron corrects it.
- **Inverted.** Upside down it needs 6 % of down elevator to stay level.
- **Hands off on vertical lines.** The nose drifts going up 7° per second toward the canopy; going down 11° per second toward the canopy.
- **Energy.** It slows down at once. With the throttle closed it loses half its energy in 2.8 s. Best glide is 6.7 to 1.
- **Take-off and landing.** It lifts off at 64 km/h after 12 m. Come in at 60 km/h; it then rolls 102 m.
- **Spin.** Full rudder and elevator did not hold it in a spin.
- **Hands off in level flight.** After a touch of elevator and aileron, ten seconds alone leave it at 26° of bank and 13.1 m below its height.
- _Turn radius against V²/(g·tan bank), worst turn: 1.7 %._
- _Load factor against 1/cos bank, worst turn: -1.8 %._
- _Drag from slowing down against drag from the idle dive (the idling propeller pushes in one and brakes in the other: tens of % are normal): -24.0 %._
- No valid result: stall_power_on (no stall break within 40 s); stall_turning (45_right: not recovered ; stall_turning 45_right: stopped at the 60 m floor after 10.3 s); flaps_effect (this aircraft has no flaps).

## Mega Stick · low wing

- **Speeds.** It stalls at 46 km/h and reaches 182 km/h level: top speed is 3.9 times the stall, a wide speed range.
- **Slow flight.** Under power it still holds height at 47 km/h, with the nose 12° up.
- **Stall.** It drops a wing in the stall, but you can catch it: 24° of bank to the left in the first second and 41 m lost before it flies again.
- **Pitch.** At cruise speed, 10 % of elevator adds 0.6 g. At 25 % the wing stalls: pull gently.
- **Roll.** Quick in roll: a full roll takes 1.4 s at cruise speed, and it turns 36° more after you centre the stick.
- **Everyday turns.** A 30° turn is 133 m across and takes 21 s; it costs 1.3 km/h and 6 % of elevator.
- **Tight turns.** At full throttle it holds 75° of bank without sinking: 64 m of radius, 4.2 g and 45° per second.
- **Vertical.** It climbs straight up without limit and settles at 126 km/h.
- **Dive.** Straight down it reaches 221 km/h and stops accelerating. Leave 58 m to pull out.
- **Knife-edge.** With rudder it holds knife-edge from 100 % throttle, using 30 % of the rudder stick. Without rudder it loses 10 m in 1.3 s.
- **Inverted.** Upside down it needs 4 % of down elevator to stay level.
- **Hands off on vertical lines.** The nose drifts going up 5° per second toward the canopy; going down 13° per second toward the canopy.
- **Energy.** It slows down at once. With the throttle closed it loses half its energy in 2.9 s. Best glide is 6.7 to 1.
- **Take-off and landing.** It lifts off at 65 km/h after 12 m. Come in at 60 km/h; it then rolls 102 m.
- **Spin.** Full rudder and elevator did not hold it in a spin.
- **Hands off in level flight.** After a touch of elevator and aileron, ten seconds alone leave it at 30° of bank and 24.0 m below its height.
- _Turn radius against V²/(g·tan bank), worst turn: 0.9 %._
- _Load factor against 1/cos bank, worst turn: -1.4 %._
- _Drag from slowing down against drag from the idle dive (the idling propeller pushes in one and brakes in the other: tens of % are normal): -23.2 %._
- No valid result: stall_power_on (no stall break within 40 s); loop (sideslip above 10°: rolling departure, not a clean loop); stall_turning (45_right: not recovered ; stall_turning 45_right: stopped at the 60 m floor after 10.8 s); flaps_effect (this aircraft has no flaps).

## Mega Stick · 5° forward sweep

- **Speeds.** It stalls at 45 km/h and reaches 182 km/h level: top speed is 4.0 times the stall, a wide speed range.
- **Slow flight.** Under power it still holds height at 46 km/h, with the nose 12° up.
- **Stall.** It drops a wing in the stall, but you can catch it: 30° of bank to the left in the first second and 46 m lost before it flies again.
- **Pitch.** At cruise speed, 10 % of elevator adds 0.6 g. At 25 % the wing stalls: pull gently.
- **Roll.** Very quick in roll: a full roll takes 0.9 s at cruise speed, and it turns 56° more after you centre the stick.
- **Everyday turns.** A 30° turn is 134 m across and takes 21 s; it costs 1.2 km/h and 6 % of elevator.
- **Tight turns.** At full throttle it holds 80° of bank without sinking: 37 m of radius, 6.8 g and 77° per second.
- **Vertical.** It climbs straight up without limit and settles at 128 km/h.
- **Dive.** Straight down it reaches 220 km/h and stops accelerating. Leave 57 m to pull out.
- **Knife-edge.** With rudder it holds knife-edge from 100 % throttle, using 32 % of the rudder stick. Without rudder it loses 10 m in 1.3 s.
- **Inverted.** Upside down it needs 4 % of down elevator to stay level.
- **Hands off on vertical lines.** The nose drifts going up 5° per second toward the canopy; going down 13° per second toward the canopy.
- **Energy.** It slows down at once. With the throttle closed it loses half its energy in 2.8 s. Best glide is 6.8 to 1.
- **Take-off and landing.** It lifts off at 62 km/h after 11 m. Come in at 59 km/h; it then rolls 101 m.
- **Spin.** Full rudder and elevator did not hold it in a spin.
- **Hands off in level flight.** After a touch of elevator and aileron, ten seconds alone leave it at 30° of bank and 42.9 m below its height.
- _Turn radius against V²/(g·tan bank), worst turn: 2.2 %._
- _Load factor against 1/cos bank, worst turn: -2.4 %._
- _Drag from slowing down against drag from the idle dive (the idling propeller pushes in one and brakes in the other: tens of % are normal): -23.8 %._
- No valid result: stall_power_on (no stall break within 40 s); loop (sideslip above 10°: rolling departure, not a clean loop); stall_turning (45_right: not recovered ; stall_turning 45_right: stopped at the 60 m floor after 10.7 s); flaps_effect (this aircraft has no flaps).

## Mega Stick · 7.5° aft sweep

- **Speeds.** It stalls at 47 km/h and reaches 182 km/h level: top speed is 3.8 times the stall, a wide speed range.
- **Slow flight.** Under power it still holds height at 48 km/h, with the nose 12° up.
- **Stall.** It drops a wing in the stall, but you can catch it: 29° of bank to the right in the first second and 28 m lost before it flies again.
- **Pitch.** At cruise speed, 10 % of elevator adds 0.6 g. At 25 % the wing stalls: pull gently.
- **Roll.** Slow in roll: a full roll takes 3.0 s at cruise speed, and it turns 9° more after you centre the stick.
- **Everyday turns.** A 30° turn is 129 m across and takes 21 s; it costs 1.4 km/h and 6 % of elevator.
- **Tight turns.** At full throttle it holds 75° of bank without sinking: 60 m of radius, 4.4 g and 48° per second.
- **Vertical.** It climbs straight up without limit and settles at 123 km/h.
- **Dive.** Straight down it reaches 224 km/h and stops accelerating. Leave 59 m to pull out.
- **Knife-edge.** With rudder it holds knife-edge from 100 % throttle, using 24 % of the rudder stick. Without rudder it loses 10 m in 1.3 s. The rudder also rolls it the same way: 29 % of the rudder's stick in aileron corrects it.
- **Inverted.** Upside down it needs 5 % of down elevator to stay level.
- **Hands off on vertical lines.** The nose drifts going up 5° per second toward the canopy; going down 13° per second toward the canopy.
- **Energy.** It slows down at once. With the throttle closed it loses half its energy in 3.0 s. Best glide is 6.7 to 1.
- **Take-off and landing.** It lifts off at 65 km/h after 13 m. Come in at 62 km/h; it then rolls 87 m.
- **Spin.** Full rudder and elevator did not hold it in a spin.
- **Hands off in level flight.** After a touch of elevator and aileron, ten seconds alone leave it at 9° of bank and 5.7 m below its height.
- _Turn radius against V²/(g·tan bank), worst turn: 1.3 %._
- _Load factor against 1/cos bank, worst turn: -2.0 %._
- _Drag from slowing down against drag from the idle dive (the idling propeller pushes in one and brakes in the other: tens of % are normal): -22.3 %._
- No valid result: stall_power_on (no stall break within 40 s); loop (sideslip above 10°: rolling departure, not a clean loop); stall_turning (45_right: not recovered ; stall_turning 45_right: stopped at the 60 m floor after 7.4 s); flaps_effect (this aircraft has no flaps).

## Mega Stick · extended wing

- **Speeds.** It stalls at 38 km/h and reaches 168 km/h level: top speed is 4.4 times the stall, a wide speed range.
- **Slow flight.** Under power it still holds height at 39 km/h, with the nose 11° up.
- **Stall.** The stall bites: 69° of bank to the left in the first second and 144 m lost before it flies again.
- **Pitch.** At cruise speed, 10 % of elevator adds 0.7 g. At 50 % the wing stalls: pull gently.
- **Roll.** Slow in roll: a full roll takes 3.2 s at cruise speed, and it turns 12° more after you centre the stick.
- **Everyday turns.** A 30° turn is 135 m across and takes 21 s; it costs 0.6 km/h and 5 % of elevator.
- **Tight turns.** At full throttle it holds 80° of bank without sinking: 37 m of radius, 6.0 g and 72° per second.
- **Vertical.** It climbs straight up without limit and settles at 115 km/h.
- **Dive.** Straight down it reaches 207 km/h and stops accelerating. Leave 55 m to pull out.
- **Inverted.** Upside down it needs 6 % of down elevator to stay level.
- **Hands off on vertical lines.** The nose drifts going up 6° per second toward the canopy; going down 11° per second toward the canopy.
- **Energy.** It slows down at once. With the throttle closed it loses half its energy in 2.5 s. Best glide is 8.8 to 1.
- **Take-off and landing.** It lifts off at 38 km/h after 5 m. Come in at 50 km/h; it then rolls 94 m.
- **Spin.** Full rudder and elevator did not hold it in a spin.
- **Hands off in level flight.** After a touch of elevator and aileron, ten seconds alone leave it at 5° of bank and 3.8 m below its height.
- _Turn radius against V²/(g·tan bank), worst turn: 3.6 %._
- _Load factor against 1/cos bank, worst turn: -3.5 %._
- _Drag from slowing down against drag from the idle dive (the idling propeller pushes in one and brakes in the other: tens of % are normal): -21.9 %._
- No valid result: stall_power_on (no stall break within 40 s); loop (sideslip above 10°: rolling departure, not a clean loop); knife_edge (right 100 %: bank 91.1°, vertical speed 3.22 m/s, rudder saturated 17 % ; left 100 %: bank -90.3°, vertical speed 1.24 m/s, rudder saturated 0 % ); stall_turning (45_right: not recovered ; 45_left: not recovered ); flaps_effect (this aircraft has no flaps).

## Mega Stick · biplane

- **Speeds.** It stalls at 34 km/h and reaches 169 km/h level: top speed is 4.9 times the stall, a wide speed range.
- **Slow flight.** Under power it still holds height at 35 km/h, with the nose 14° up.
- **Stall.** The stall bites: 56° of bank to the left in the first second and 48 m lost before it flies again.
- **Pitch.** At cruise speed, 10 % of elevator adds 0.6 g. At 50 % the wing stalls: pull gently.
- **Roll.** Quick in roll: a full roll takes 1.4 s at cruise speed, and it turns 26° more after you centre the stick.
- **Everyday turns.** A 30° turn is 137 m across and takes 22 s; it costs 0.6 km/h and 6 % of elevator.
- **Tight turns.** At full throttle it holds 80° of bank without sinking: 41 m of radius, 5.8 g and 67° per second.
- **Vertical.** It climbs straight up without limit and settles at 110 km/h.
- **Dive.** Straight down it reaches 209 km/h and stops accelerating. Leave 48 m to pull out.
- **Knife-edge.** It does not hold knife-edge even with rudder: at full throttle it sinks 0.4 m/s. Without rudder it loses 10 m in 1.2 s. The rudder also rolls it the same way: 8 % of the rudder's stick in aileron corrects it. It pulls toward the canopy: a 6 % mix of down elevator corrects it.
- **Inverted.** Upside down it needs 12 % of down elevator to stay level.
- **Hands off on vertical lines.** The nose drifts going up 8° per second toward the canopy; going down 11° per second toward the canopy.
- **Energy.** It slows down at once. With the throttle closed it loses half its energy in 2.7 s. Best glide is 10.8 to 1.
- **Take-off and landing.** It lifts off at 25 km/h after 3 m. Come in at 45 km/h; it then rolls 90 m.
- **Spin.** Full rudder and elevator did not hold it in a spin.
- **Hands off in level flight.** After a touch of elevator and aileron, ten seconds alone leave it at 21° of bank and 13.4 m below its height.
- _Turn radius against V²/(g·tan bank), worst turn: 1.1 %._
- _Load factor against 1/cos bank, worst turn: -1.1 %._
- _Drag from slowing down against drag from the idle dive (the idling propeller pushes in one and brakes in the other: tens of % are normal): -25.6 %._
- No valid result: stall_power_on (no stall break within 40 s); loop (sideslip above 10°: rolling departure, not a clean loop); stall_turning (45_right: not recovered ; 45_left: not recovered ); flaps_effect (this aircraft has no flaps).

## Guaro3d Twin Porter RC

- **Speeds.** It stalls at 34 km/h and reaches 96 km/h level: top speed is 2.9 times the stall, a normal speed range.
- **Slow flight.** Under power it still holds height at 34 km/h, with the nose 12° up.
- **Stall.** It drops a wing in the stall, but you can catch it: 38° of bank to the right in the first second and 14 m lost before it flies again.
- **Pitch.** At cruise speed, 10 % of elevator adds 0.2 g. At 50 % the wing stalls: pull gently.
- **Roll.** Calm in roll: a full roll takes 2.2 s at cruise speed, and it turns 32° more after you centre the stick.
- **Tight turns.** At full throttle it holds 70° of bank without sinking: 23 m of radius, 3.2 g and 65° per second.
- **Vertical.** It climbs straight up without limit and settles at 56 km/h.
- **Dive.** Straight down it reaches 159 km/h and stops accelerating. Leave 30 m to pull out.
- **Loop.** From 80 % of top speed a tight loop is 45 m tall and takes 5.3 s. The slowest clean loop starts at 44 km/h.
- **Knife-edge.** It does not hold knife-edge even with rudder: at full throttle it sinks 20.9 m/s. Without rudder it loses 10 m in 1.0 s. The rudder also rolls it the same way: 9 % of the rudder's stick in aileron corrects it.
- **Hands off on vertical lines.** The nose drifts going up 50° per second toward the belly; going down 38° per second toward the canopy.
- **Energy.** It slows down at once. With the throttle closed it loses half its energy in 2.0 s. Best glide is 10.8 to 1.
- **Take-off and landing.** It lifts off at 50 km/h after 9 m. Come in at 44 km/h; it then rolls 28 m.
- **Spin.** It spins, losing about 26 m per turn, and comes out within 0.2 turns.
- **Hands off in level flight.** After a touch of elevator and aileron, ten seconds alone leave it at 36° of bank and 5.2 m below its height.
- _Turn radius against V²/(g·tan bank), worst turn: 1.8 %._
- _Load factor against 1/cos bank, worst turn: -2.0 %._
- _Drag from slowing down against drag from the idle dive (the idling propeller pushes in one and brakes in the other: tens of % are normal): 71.8 %._
- No valid result: inverted (inverted hold not achieved: |bank| 178.0°, vertical speed 4.63 m/s ); turn_gentle (45°: not sustained (bank 58°, -2.4 m/s vertical) ); flaps_effect (this aircraft has no flaps).

## P-51D Mustang 1/4

- **Speeds.** It stalls at 56 km/h and reaches 210 km/h level: top speed is 3.7 times the stall, a wide speed range.
- **Slow flight.** Under power it still holds height at 57 km/h, with the nose 12° up.
- **Stall.** The stall bites: 95° of bank to the left in the first second and 55 m lost before it flies again.
- **Pitch.** At cruise speed, 10 % of elevator adds 0.3 g. At 50 % the wing stalls: pull gently.
- **Roll.** Slow in roll: a full roll takes 3.7 s at cruise speed, and it turns 18° more after you centre the stick.
- **Everyday turns.** A 30° turn is 199 m across and takes 26 s; it costs 2.8 km/h and 12 % of elevator.
- **Tight turns.** At full throttle it holds 80° of bank without sinking: 33 m of radius, 6.9 g and 82° per second.
- **Vertical.** From 189 km/h it goes 406 m straight up in 22 s before it runs out of speed.
- **Dive.** Straight down it reaches 314 km/h and was still accelerating in one of the dives when the height ran out. Leave 95 m to pull out.
- **Loop.** From 80 % of top speed a tight loop is 106 m tall and takes 6.8 s. The slowest clean loop starts at 73 km/h.
- **Knife-edge.** With rudder it holds knife-edge from 100 % throttle, using 20 % of the rudder stick. Without rudder it loses 10 m in 1.2 s. The rudder also rolls it the same way: 115 % of the rudder's stick in aileron corrects it. It pulls toward the canopy: a 8 % mix of down elevator corrects it.
- **Inverted.** Upside down it needs 11 % of down elevator to stay level.
- **Hands off on vertical lines.** The nose drifts going up it stays put; going down 16° per second toward the canopy.
- **Energy.** It keeps its speed for a moment. With the throttle closed it loses half its energy in 5.7 s. Best glide is 11.1 to 1.
- **Take-off and landing.** It lifts off at 77 km/h after 35 m. Come in at 73 km/h; it then rolls 171 m.
- **Spin.** It spins, losing about 55 m per turn, and comes out within 0.5 turns.
- **Hands off in level flight.** After a touch of elevator and aileron, ten seconds alone leave it at 7° of bank and 4.8 m below its height.
- **Flaps.** Full flap lowers the stall from 56 to 50 km/h and the take-off run from 36 to 27 m. Lowered hands off, it balloons 22 m: be ready to push.
- _Turn radius against V²/(g·tan bank), worst turn: 1.3 %._
- _Load factor against 1/cos bank, worst turn: -1.4 %._
- _Drag from slowing down against drag from the idle dive (the idling propeller pushes in one and brakes in the other: tens of % are normal): -8.3 %._

## F4U-1D Corsair 1/4.5

- **Speeds.** It stalls at 53 km/h and reaches 224 km/h level: top speed is 4.2 times the stall, a wide speed range.
- **Slow flight.** Under power it still holds height at 54 km/h, with the nose 12° up.
- **Stall.** The stall bites: 74° of bank to the left in the first second and 37 m lost before it flies again.
- **Pitch.** At cruise speed, 10 % of elevator adds 0.2 g. None of the pulls stalled the wing.
- **Roll.** Very slow in roll at cruise speed: full aileron reaches 80° per second and does not finish a roll in five seconds. Fly faster to roll.
- **Everyday turns.** A 30° turn is 160 m across and takes 23 s; it costs 3.0 km/h and 26 % of elevator.
- **Tight turns.** At full throttle it holds 75° of bank without sinking: 81 m of radius, 4.5 g and 42° per second.
- **Vertical.** It climbs straight up without limit and settles at 33 km/h.
- **Dive.** Straight down it reaches 297 km/h and was still accelerating in one of the dives when the height ran out. Leave 86 m to pull out.
- **Loop.** From 80 % of top speed a tight loop is 103 m tall and takes 6.6 s. The slowest clean loop starts at 69 km/h.
- **Inverted.** Upside down it needs 32 % of down elevator to stay level.
- **Hands off on vertical lines.** The nose drifts going up 1° per second toward the belly; going down 11° per second toward the canopy.
- **Energy.** It keeps its speed for a moment. With the throttle closed it loses half its energy in 5.8 s. Best glide is 10.3 to 1.
- **Take-off and landing.** It lifts off at 74 km/h after 29 m. Come in at 69 km/h; it then rolls 123 m.
- **Spin.** It spins, losing about 53 m per turn, and comes out within 0.6 turns.
- **Hands off in level flight.** After a touch of elevator and aileron, ten seconds alone leave it at 0° of bank and 1.0 m below its height.
- **Flaps.** Full flap lowers the stall from 53 to 46 km/h and the take-off run from 30 to 23 m. Lowered hands off, it balloons 20 m: be ready to push.
- _Turn radius against V²/(g·tan bank), worst turn: 2.6 %._
- _Load factor against 1/cos bank, worst turn: -3.0 %._
- _Drag from slowing down against drag from the idle dive (the idling propeller pushes in one and brakes in the other: tens of % are normal): -9.1 %._
- No valid result: knife_edge (right 50 %: bank 91.1°, vertical speed -0.65 m/s, rudder saturated 0 % ; left 50 %: bank -90.6°, vertical speed -0.57 m/s, rudder saturated 0 % ).

## Vantage Jet

- **Speeds.** It stalls at 70 km/h and reaches 263 km/h level: top speed is 3.7 times the stall, a wide speed range.
- **Slow flight.** Under power it still holds height at 71 km/h, with the nose 11° up.
- **Stall.** The stall is gentle: 0° of bank in the first second and 48 m lost before it flies again.
- **Pitch.** At cruise speed, 10 % of elevator adds 0.8 g. At 25 % the wing stalls: pull gently.
- **Roll.** Quick in roll: a full roll takes 1.1 s at cruise speed, and it turns 45° more after you centre the stick.
- **Everyday turns.** A 30° turn is 277 m across and takes 31 s; it costs 3.2 km/h and 4 % of elevator.
- **Tight turns.** At full throttle it holds 80° of bank without sinking: 67 m of radius, 5.9 g and 53° per second.
- **Vertical.** From 237 km/h it goes 398 m straight up in 12 s before it runs out of speed.
- **Dive.** Straight down it reaches 393 km/h and was still accelerating in one of the dives when the height ran out. Leave 130 m to pull out.
- **Loop.** From 80 % of top speed a tight loop is 132 m tall and takes 7.2 s. The slowest clean loop starts at 91 km/h.
- **Knife-edge.** It does not hold knife-edge even with rudder: at full throttle it sinks 8.3 m/s. Without rudder it loses 10 m in 1.3 s. The rudder also rolls it the same way: 15 % of the rudder's stick in aileron corrects it.
- **Inverted.** Upside down it needs 4 % of down elevator to stay level.
- **Hands off on vertical lines.** The nose drifts going up 6° per second toward the canopy; going down 11° per second toward the canopy.
- **Energy.** It keeps its speed for a moment. With the throttle closed it loses half its energy in 5.5 s. Best glide is 9.3 to 1.
- **Take-off and landing.** It lifts off at 97 km/h after 68 m. Come in at 91 km/h; it then rolls 122 m.
- **Spin.** Full rudder and elevator did not hold it in a spin.
- **Hands off in level flight.** After a touch of elevator and aileron, ten seconds alone leave it at 31° of bank and 36.9 m below its height.
- **Flaps.** Full flap lowers the stall from 70 to 55 km/h and the take-off run from 70 to 40 m. Lowered hands off, it balloons 18 m: be ready to push.
- _Turn radius against V²/(g·tan bank), worst turn: 1.1 %._
- _Load factor against 1/cos bank, worst turn: -1.5 %._
- _Drag from slowing down against drag from the idle dive (the idling propeller pushes in one and brakes in the other: tens of % are normal): -0.9 %._

## Turbo Lumber Evolution

- **Speeds.** It stalls at 31 km/h and reaches 108 km/h level: top speed is 3.5 times the stall, a normal speed range.
- **Slow flight.** Under power it still holds height at 31 km/h, with the nose 13° up.
- **Stall.** It runs out of elevator before the wing lets go: it mushes down wings level instead of breaking.
- **Pitch.** At cruise speed, 10 % of elevator adds 0.1 g. None of the pulls stalled the wing.
- **Roll.** Quick in roll: a full roll takes 1.7 s at cruise speed, and it turns 40° more after you centre the stick.
- **Everyday turns.** A 30° turn is 54 m across and takes 13 s; it costs 1.3 km/h and 27 % of elevator.
- **Tight turns.** At full throttle it holds 80° of bank without sinking: 12 m of radius, 6.5 g and 133° per second.
- **Vertical.** From 97 km/h it goes 130 m straight up in 14 s before it runs out of speed.
- **Dive.** Straight down it reaches 167 km/h and stops accelerating. Leave 27 m to pull out.
- **Loop.** From 80 % of top speed a tight loop is 37 m tall and takes 4.5 s. The slowest clean loop starts at 40 km/h.
- **Knife-edge.** It does not hold knife-edge even with rudder: at full throttle it sinks 22.1 m/s. Without rudder it loses 10 m in 1.2 s. The rudder also rolls it the same way: 14 % of the rudder's stick in aileron corrects it. It pulls toward the canopy: a 32 % mix of down elevator corrects it.
- **Inverted.** Upside down it needs 46 % of down elevator to stay level.
- **Energy.** It keeps its speed for a moment. With the throttle closed it loses half its energy in 3.2 s. Best glide is 13.9 to 1.
- **Take-off and landing.** It lifts off at 43 km/h after 10 m. Come in at 40 km/h; it then rolls 65 m.
- **Spin.** Full rudder and elevator did not hold it in a spin.
- **Hands off in level flight.** After a touch of elevator and aileron, ten seconds alone leave it at 34° of bank and 3.4 m below its height.
- _Turn radius against V²/(g·tan bank), worst turn: 6.2 %._
- _Load factor against 1/cos bank, worst turn: -6.2 %._
- _Drag from slowing down against drag from the idle dive (the idling propeller pushes in one and brakes in the other: tens of % are normal): 8.0 %._
- No valid result: trim_lines (up: no steady line; released with the nose still moving); flaps_effect (this aircraft has no flaps).

## MoonRunner X99

- **Speeds.** It stalls at 32 km/h and reaches 95 km/h level: top speed is 2.9 times the stall, a normal speed range.
- **Slow flight.** Under power it still holds height at 30 km/h, with the nose 10° up.
- **Stall.** It runs out of elevator before the wing lets go: it mushes down wings level instead of breaking.
- **Pitch.** At cruise speed, 10 % of elevator adds 0.2 g. At 50 % the wing stalls: pull gently.
- **Roll.** Slow in roll: a full roll takes 3.7 s at cruise speed, and it turns 3° more after you centre the stick.
- **Everyday turns.** A 30° turn is 73 m across and takes 18 s; it costs 1.0 km/h and 12 % of elevator.
- **Tight turns.** At full throttle it holds 80° of bank without sinking: 8 m of radius, 6.2 g and 155° per second.
- **Vertical.** From 85 km/h it goes 90 m straight up; then the controls no longer hold the line and the nose falls away.
- **Dive.** Straight down it reaches 147 km/h and stops accelerating. Leave 28 m to pull out.
- **Loop.** From 80 % of top speed a tight loop is 34 m tall and takes 4.6 s. The slowest clean loop starts at 42 km/h.
- **Knife-edge.** It does not hold knife-edge even with rudder: at full throttle it sinks 33.8 m/s. Without rudder it loses 10 m in 1.4 s. It pulls toward the canopy: a 28 % mix of down elevator corrects it.
- **Inverted.** Upside down it needs 41 % of down elevator to stay level.
- **Energy.** It slows down at once. With the throttle closed it loses half its energy in 2.5 s. Best glide is 9.0 to 1.
- **Spin.** Full rudder and elevator did not hold it in a spin.
- **Hands off in level flight.** After a touch of elevator and aileron, ten seconds alone leave it at 1° of bank and 0.9 m above its height.
- _Turn radius against V²/(g·tan bank), worst turn: 28.0 %._
- _Load factor against 1/cos bank, worst turn: -15.0 %._
- _Drag from slowing down against drag from the idle dive (the idling propeller pushes in one and brakes in the other: tens of % are normal): 15.6 %._
- No valid result: takeoff (no qualified runway start for this aircraft); landing (no qualified runway start for this aircraft); trim_lines (up: no steady line; released with the nose still moving); flaps_effect (this aircraft has no flaps).
