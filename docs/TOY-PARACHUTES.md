# Toy parachutes

Fit a small pod under an airplane, load one to twelve toy parachutists and drop them while you fly. **Experimental:** the look, the sound and the feel of Realism still need a pilot's review. Open work is in the [plan](plans/toy-parachute-drop.md).

## Fly with them

1. On Home, choose an airplane and press **Add parachutes** on the right. That is enough: you get three medium toys, released one by one.
2. The same press opens the options: number, size, colors, **One by one** or **All together**, lights, beacon and Realism. **Remove** takes the pod off. On a small window, or with large text, the card is a row that opens a dialog.
3. Fly a pass and press **I** or the [left face button on a gamepad](FIRST-LAUNCH.md#gamepad). The door opens and the toy leaves 0.2 seconds later. With **All together** the rest follow every 0.25 seconds.
4. Restarting the flight fills the pod again. Pausing holds a drop and resuming continues it.

The [Workshop](AIRCRAFT-WORKSHOP.md) sets size and colors for each toy under **Flight setup → Toy parachutes**. There, **All together** is called **Release all in sequence**. Each airplane and each saved build remembers its own load. Exporting a build leaves the load out.

You can also assign a gamepad button or a radio switch in **Settings → Controls**. A switch drops one toy each time you turn it on. A switch that is already on when the flight starts does nothing.

The counter shows how many are left, and a short message says where each toy ended up.

**Six sizes,** measured across the canopy. A bigger toy falls more slowly and drifts farther.

| Tiny | Small | Medium | Large | Extra large | Huge |
| --- | --- | --- | --- | --- | --- |
| 25 cm | 35 cm | 55 cm | 80 cm | 1.1 m | 1.5 m |

The pod shows four places. With more toys, the next one moves into the place that was just emptied.

**At night the toys glow.** The canopy shines in its own colors with a ring of small lights round the hem, a lantern lights the grass below, and the open pod is lit inside. Toys on the ground stay lit, so you can find them. **Lights** offers Auto, Always on and Always off. Light on the ground needs the High renderer. The **Scene lights** setting decides how many toys cast it: four in Automatic, up to twelve at the highest level.

**Each toy also has a blinking beacon** that flashes its canopy, and the grass below, in color. It is on whenever the lights are.

| Option | Choices |
| --- | --- |
| **Beacon** | Rainbow (each flash in the next color), White, Red, Amber, Green, Blue, Off |
| **Blinking** | Slow (once a second), Fast (twice a second), Double flash, Pulse (fades in and out) |

The toys blink one after the other, not all at once. If **Reduce aircraft flashes** is on in the lighting settings, every beacon uses Pulse.

| Where a toy lands | What happens |
| --- | --- |
| Grass, runway, circuit | The canopy collapses and lies there |
| Lake or river | It floats and drifts with the wind |
| Tree | It hangs there. It may slip out later |
| Roof, vehicle, other object | It rests on it, or slides off a steep roof |
| Outside the field | It is reported as drifted away |

**Realism** is off at first. When on, the pod and toys add a little weight and drag, less after each drop. The game refuses it if the load is above 15% of the airplane's weight, so small airplanes carry fewer toys with it. With Realism off, the airplane flies exactly as it does without toys.

## Which airplanes

| Airplanes | Pod |
| --- | --- |
| Ugly Stik family, Extra 300S, Turbo Lumber, P-51D, F4U Corsair, Vantage Jet, Mega Stick (all six), Big Gasser, Impulso XL, A-10 | Yes, at normal size and larger. Each has a minimum size |
| Extra 300 EP, Twin Porter | No: too little room above the ground |
| MoonRunner X99 | No: it lands on its belly |
| Imported and Creator airplanes, helicopters, drones, ground vehicles | No |

It works on every field. Imported Phoenix fields have no trees or roofs that a toy can touch.

## For developers

| Part | Home |
| --- | --- |
| Follows the flight, handles presses, pause, restart and faults | [toy_drop.gd](../app/accessories/parachute/toy_drop.gd) |
| Fall, wind, contact, trees, roofs and water: the reference law and its C++ twin | [toy_parachute.gd](../app/accessories/parachute/toy_parachute.gd) · [toy_drop.hpp](../research/native-kernel/src/toy_drop.hpp) |
| Realism: one force on the airplane, `set_carried_load()`, and the balanced start, `set_start_load()` | [flight_session.gd](../app/sim/flight_session.gd) |
| Models and textures, made in Blender | [Generator](../tools/toy_parachute/README.md) |
| Seat of the pod on each airplane | [toy_parachute_mount.gd](../app/accessories/parachute/toy_parachute_mount.gd) |
| Flight-log events and their replay | [toy_log.gd](../app/accessories/parachute/toy_log.gd) · [log format](FLIGHT-LOGGING.md#toy-parachutes-in-a-log) |
| Drawing, counter, sound and lantern | `app/render/toy_parachute_*.gd` |
| Saved loads: `user://toy_loads.json`, one per airplane (`aircraft:<id>`) or saved build (`build:<uuid>`) | [toy_load_store.gd](../app/app_state/toy_load_store.gd) |
| Home card (the row, options and dialog it shares with the smoke are in [home_option_card.gd](../app/ui/home_option_card.gd)) and Workshop panel | [home_parachutes.gd](../app/ui/home_parachutes.gd) · [workshop_parachutes.gd](../app/ui/workshop_parachutes.gd) |

- Toys move after the airplane's tick is accepted and only read it. A toy fault removes the toys and the flight goes on. [Why](decisions/presentation.md#toy-parachutes-follow-the-flight)
- Launch options for tests: `--toy-parachutes[=tiny,small,medium,large,extra_large,giant]`, one name for each toy, up to twelve; `--toy-batch`, `--toy-lights=auto|on|off`, `--toy-beacon=rainbow|white|red|amber|green|blue|off`, `--toy-blink=slow|fast|double|pulse`, `--toy-realism`.
- **Add an airplane:** run [measure_seats.gd](../research/toy-parachute/measure_seats.gd) with `--only=<id> --map` to see the belly, then `--try=<aft>,<pod size>` to test a place. Nothing may reach into the pod, and it needs more than 30 mm above the line through the wheels. Add the seat and its minimum size to [test_toy_parachute_mount.gd](../app/tests/test_toy_parachute_mount.gd).
- The lights and the beacon are drawing only. Choices that all toys share, with their defaults, are in `SHARED` in [toy_parachute_loadout.gd](../app/accessories/parachute/toy_parachute_loadout.gd).
- A toy that has rested for two seconds is marked `still` in the frame, and the view then updates only its light, its beacon, its near or far model, and what a tree or water still moves. A new effect on resting toys belongs in that branch of `present()` too.
- The two laws must stay bit-identical. Change both, then run the `toy_drop` gate of the [native build](../research/native-kernel/README.md).
- Tests: `app/tests/test_toy_*.gd`. The long ones take `--part=`, so a host can run the parts separately.
