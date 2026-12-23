# Toy parachutes

Fit a small pod under an airplane, load one to four toy parachutists and drop them while you fly. **Experimental:** the look, the sound and the feel of Realism still need a pilot's review. Open work is in the [plan](plans/toy-parachute-drop.md).

## Fly with them

1. On Home, choose an airplane and press **Add parachutes** on the right. That is enough: you get three medium toys, released one by one.
2. The same press opens the options: number, size, colors, **One by one** or **All together**, lights and Realism. **Remove** takes the pod off. On a small window, or with large text, the card is a row that opens a dialog.
3. Fly a pass and press **I**. The door opens and the toy leaves 0.2 seconds later. With **All together** the rest follow every 0.25 seconds.
4. Restarting the flight fills the pod again. Pausing holds a drop and resuming continues it.

The [Workshop](AIRCRAFT-WORKSHOP.md) sets size and colors for each toy under **Flight setup → Toy parachutes**. There, **All together** is called **Release all in sequence**. Each airplane and each saved build remembers its own load. Exporting a build leaves the load out.

You can also assign a gamepad button or a radio switch in **Settings → Controls**. A switch drops one toy each time you turn it on. A switch that is already on when the flight starts does nothing.

The counter shows how many are left, and a short message says where each toy ended up.

| Where a toy lands | What happens |
| --- | --- |
| Grass, runway, circuit | The canopy collapses and lies there |
| Lake or river | It floats and drifts with the wind |
| Tree | It hangs there. It may slip out later |
| Roof, vehicle, other object | It rests on it, or slides off a steep roof |
| Outside the field | It is reported as drifted away |

**Realism** is off at first. When on, the pod and toys add a little weight and drag, less after each drop. The game refuses it if the load is above 15% of the airplane's weight. With Realism off, the airplane flies exactly as it does without toys.

## Which airplanes

| Airplanes | Pod |
| --- | --- |
| Ugly Stik family, Extra 300S, Turbo Lumber, P-51D, F4U Corsair, Vantage Jet, Mega Stick (all six), Big Gasser | Yes, at normal size and larger. Each has a minimum size |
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
| Home card and Workshop panel | [home_parachutes.gd](../app/ui/home_parachutes.gd) · [workshop_parachutes.gd](../app/ui/workshop_parachutes.gd) |

- Toys move after the airplane's tick is accepted and only read it. A toy fault removes the toys and the flight goes on. [Why](decisions/presentation.md#toy-parachutes-follow-the-flight)
- Launch options for tests: `--toy-parachutes[=small,medium,large]`, `--toy-batch`, `--toy-lights=auto|on|off`, `--toy-realism`.
- **Add an airplane:** run [measure_seats.gd](../research/toy-parachute/measure_seats.gd) with `--only=<id> --map` to see the belly, then `--try=<aft>,<pod size>` to test a place. Nothing may reach into the pod, and it needs more than 30 mm above the line through the wheels. Add the seat and its minimum size to [test_toy_parachute_mount.gd](../app/tests/test_toy_parachute_mount.gd).
- The two laws must stay bit-identical. Change both, then run the `toy_drop` gate of the [native build](../research/native-kernel/README.md).
- Tests: `app/tests/test_toy_*.gd`. The long ones take `--part=`, so a host can run the parts separately.
