# GP123 engine lab: research record (XPL-01 for XPL-06 and XPL-07)

17 December 2026. Scope: the **Engine lab** in Explore This Model for the GP123 V2 opposed twin with its Walbro WJ-71
([plan](../../plans/aircraft-exploration-mode.md)). This record lists what the lab shows, where each number comes
from and which effects are **Measured** (read from the owner's engine file or a primary source) or **Illustrative**
(plausible teaching values that are not measured or simulated). The lab is presentation over measured data, so it is
GDScript; it reads no simulation state and feeds nothing back.

| File | Role |
| --- | --- |
| [engine_lab.py](../../../research/exploration/engine/engine_lab.py) | Blender-side measurement, called by [export_engine_pack.py](../../../research/exploration/export_engine_pack.py); writes the pack's `labs[0].data` and the crank mechanism's `direction` |
| [engine_lab.gd](../../../app/explore/labs/engine_lab.gd) | The lab: clock, controls, views, explanations |
| [engine_lab_model.gd](../../../app/explore/labs/engine_lab_model.gd) | Kinematics, port timing, phases, CDI stages and the illustrative bench |
| [engine_lab_effects.gd](../../../app/explore/labs/engine_lab_effects.gd) | 3D effects under the lab stage |
| [engine_lab_diagram.gd](../../../app/explore/labs/engine_lab_diagram.gd) | Panel diagrams: cycle, ignition, carburettor |
| [derived_parts.py](../../../research/exploration/engine/derived_parts.py) | The added internal parts (below), their fit and clearance checks |
| [test_engine_lab.gd](../../../app/tests/test_engine_lab.gd) | Checks, including the XPL-06 piston gate |

## Measured from the engine file

Source: `engines/GP123_Walbro_WJ71_R7_Escala_Real.blend` (SHA-256 pinned in the exporter), at its assembled rest pose.
Crank angles below are degrees after top dead centre (ATDC) in the engine's true rotation.

| Quantity | Value | How |
| --- | --- | --- |
| Turning direction | The crank action runs 0 to −360° over 48 frames: clockwise seen from behind, the usual tractor rotation. The pack's crank values therefore count down as the engine runs | Crank action keyframes |
| Top dead centre | The file's rest pose (crank value 0): both pistons outermost | Piston track minimum travel |
| Crank radius, rod | 18.5 mm, 64.5 mm (stroke 37.0 mm, rod/stroke 1.74) | Connecting-rod drivers `0.0185·cos(a)`, `asin(0.0185·sin(a)/0.0645)` |
| Piston travel | Exact slider-crank; matches the pack's 72 sampled piston positions within 0.001 mm | test_engine_lab.gd |
| Bore | 45.96 mm across the modelled facets (manual: 46.5 mm); 61.4 cc swept per cylinder (manual: 123 cc for two) | Ray casts at mid-stroke |
| Chamber | 5.65 cc between crown and head at TDC; geometric compression 11.9:1, trapped from exhaust closing 7.6:1 | Ray-cast volume over the bore disc |
| Exhaust port | One window facing the muffler, 14.8 mm tall, 62° (23.7 mm chord). Opens 94.3°, closes 265.7° ATDC (171.4° duration) | Bore-wall ray map, crown edge at TDC |
| Transfer ports | Two windows at ±90° from the exhaust, 9.0 mm tall, 38° (15.0 mm chord). Open 118.4°, close 241.6° ATDC (123.2°); blowdown 24.1° | As above |
| Reed petals | Lift `0.22·(0.3 + 0.7·throttle)·max(0, sin a)` rad: open from BDC to TDC, while the pistons move outward and the crankcase grows | The file's petal drivers (its own law, replayed) |
| Spark | The file's spark meshes show at 28.0° BTDC (±5.7° window) | Spark visibility driver `cos(a − 0.48869) ≥ 0.995` |
| Trigger | The flywheel magnet passes closest to the Hall sensor at 27.9° BTDC | Magnet and sensor centroids about the crank axis |
| Throttle, choke | Shafts turn 8° to 90° and 90° to 5° | The file's drivers (already in the pack's mechanisms) |
| Carburettor bore | Inlet 23.5 mm, venturi throat 18.45 mm at the main nozzle, throttle bore 21.5 mm | Ray casts across the body and adapter about the throttle-plate axis |
| Leads, muffler | HT and sensor lead centrelines; muffler body centre and outlet tube | Tube ring centroids; muffler vertices |

The port timings sit in the usual range for loop-scavenged gasoline two-strokes; GP does not publish them, and the
model is the owner's interpretive 1:1 build, so they are the model's values, not verified engine data.

## Added parts

The file models the transfer channels as voids in the cylinder casting (25–30 mm from the bore axis, 16.4 mm wide,
open through the base gasket into the crankcase mouth, joining the bore at the port window), but not the gas in them;
it has no pulse line to the pump; and its mufflers are empty 0.8 mm cans (64.4 mm long inside, 30.4 mm tall) with a
solid inlet stub. [derived_parts.py](../../../research/exploration/engine/derived_parts.py) generates 13 parts, fitted
to those measurements and exported into the pack with labels ending "(added)":

| Part | Shape | Shown |
| --- | --- | --- |
| Transfer passage ×4 | The gas volume of each cast channel, 0.35 mm inside its walls, from the crankcase mouth (31.5 mm from the crank axis) through the window to the bore | Section view only (translucent) |
| Impulse nipple ×2, impulse line | Brass nipples on the crankcase's lower front face and on the pump cover, joined by a 4 mm hose in front of the carburettor's mounting face | Always (external) |
| Muffler inlet pipe, baffle, outlet pipe ×2 | Inlet pipe under the stub, a plate following the can's measured section 62 % along it with seven 4.4 mm holes, outlet pipe into the 9.4 mm stinger | Section view; ghosted through the can in the lab's exhaust view |

Clearances, checked in the generator by triangle overlap and nearest distance against every other part, and against
the crank, webs, counterweights, rods and pistons at 36 crank angles (values in the pack's lab data):

| Part | Nearest static part | Crank train |
| --- | --- | --- |
| Transfer passages | 0.15 mm (cylinder and crankcase walls of the void they fill), no overlap | 1.61 mm (piston ring passing the window), no overlap at any angle |
| Impulse line | 1.85 mm (pump cover); nipples 1.18 mm (pump diaphragm) and 6.89 mm, seated in their hosts by design | 15.5 mm |
| Muffler interiors | 0.29 mm (inlet pipe to the can), baffle 0.50 mm, outlet 0.54 mm, no overlap | over 28 mm |

The muffler's inlet stub is solid in the model, so the exhaust parcels cross it; the routing through the passages,
pipes, chambers and baffle holes is drawn along these parts' centrelines.

## Sourced facts

| Fact | Source |
| --- | --- |
| Bore 46.5 mm, 123 cc, 1500–8900 rpm, 7300 rpm ground-running limit, 40:1 fuel, needle starting points L 2 and H 1½ turns, clockwise leans | GP instruction manual (see the [Mega Stick evidence register](../mega-stick/2026-12-17-evidence.md)) |
| Twin opposed pistons on crankpins 180° apart move together and fire together | The model's own crank (both pistons reach TDC at the same sample) |
| Battery CDI for RC gasoline engines: 6–12 V input, 10–25 kV output, advance 10° below 2000 rpm and 28–30° above 4000 rpm; Hall sensor and flywheel magnet | [RCEXL A-02 technical data](https://www.mikrocontroller.net/attachment/680382/INSTRUCTIONS_for_Rcexl_Ignitions_ver_2.0.pdf) (a representative RC CDI; GP does not state the GP123's ignition type) |
| Diaphragm carburettor: crankcase pulses drive the pump diaphragm with flap inlet and outlet valves; the metering diaphragm, with atmosphere on its other side, works a lever that opens the inlet needle; a high-speed nozzle with a check valve and an adjustable needle; a primary idle jet behind the closed throttle and secondary jets ahead of it | Walbro patent [US6715737B2](https://patents.google.com/patent/US6715737B2/en) (background and description) |
| Loop (Schnürle) scavenging: fresh charge from the transfers climbs the wall opposite the exhaust, crosses the head and leaves through the exhaust | [Schnuerle porting](https://en.wikipedia.org/wiki/Schnuerle_porting) |

## Illustrative

| Effect | What the lab does |
| --- | --- |
| Engine speed | 1500 rpm at idle to 7300 rpm at full throttle on the butterfly's open area; slower with the choke |
| Ignition advance | The RCEXL curve, capped at the measured 27.9° trigger: the CDI waits after the trigger at low speed |
| Delivery ratio | 0.22 at idle to 0.85 at full throttle; it sets the combustion pressure rise, air flow and scavenging reach |
| Cylinder pressure | Polytropic compression (n 1.3) from 1.02 bar at exhaust closing over the measured volumes, a Wiebe burn of 55° from the spark, blowdown to ambient after the exhaust opens (about 46 bar peak at full throttle, 16 bar at idle) |
| Crankcase pressure | Polytropic compression over the measured swept volume with a crankcase compression ratio of 1.35 until the transfers open, then emptying, then suction below the intake pressure while the reed is open |
| Gas and fuel flow | Parcels ride conveyors whose speed follows each passage's flow, along the cast transfer channels and the added impulse line and muffler interior (above); paths through the crankcase, cylinder and carburettor are drawn |
| Scavenging and flame | The cylinder gas column's fresh/burnt boundary follows the loop path with the transfer flow; the flame is a sphere from the plug growing with the burned fraction |
| Carburettor | Venturi speed and suction follow the illustrative air flow (Bernoulli). The circuit split, mixture (12.5:1 with the manual's needle settings), needle effect and choke enrichment are a calibration, not a flow law |
| CDI internals | "About 300 V" step-up, capacitor and switch stages are generic CDI practice; recharge drawn over 60° of crank |
| Timing of the visible spark and HT pulse | Drawn over a few degrees of crank so they can be seen in slow motion (the real spark lasts well under a millisecond) |
| Pump and metering motion | The glow copies of the pump diaphragm, metering diaphragm and inlet needle move by exaggerated amounts |

## Simulation laws

The flight simulator's glow carburettor ([carburetor.gd](../../../app/physics/glow/carburetor.gd)) belongs to glow
engines; the GP123 flies on an estimated mean-value curve shared with the Big Gasser. Neither carries in-cycle
pressure, port or spark state, so the lab reads no simulation law: every in-cycle quantity above is geometry from the
crank angle (Measured) or the lab's own bench (Illustrative), as the plan's "Bench physics" paragraph requires.

## Interaction and performance

The lab advances on the explorer's 240 Hz tick: its own slow motion (one turn in 30, 10, 4 or 1 s), ±5° steps and a
crank slider; the explorer's **Engine running** also works and is turned the file's way. Every effect and diagram is a
pure function of the crank angle and the controls, so a scrubbed angle and a played one give the same image. On the
development VM (headless, cylinder view, flows on, the engine running) the lab's four ticks and one flush cost about
0.5 ms a frame; most of it is filling about 180 gas parcels.

## Gaps

- GP123 port, ignition and compression data are unpublished; the measured values describe the model.
- The WJ-71's own circuit description was not found; the circuit is generic Walbro diaphragm practice.
- The added parts are fitted to the model, not measured on a GP123; the muffler stub stays solid.
- Gas parcels thin with camera distance (all within 0.32 m, down to a fifth when far) and each view shows only its own flows.
