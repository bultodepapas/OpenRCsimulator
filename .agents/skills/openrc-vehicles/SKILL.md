---
name: openrc-vehicles
description: Build, change or finish any OpenRC vehicle, including airplanes, gliders, floatplanes, helicopters, multirotors, blimps, cars, tracked vehicles and boats. Covers physics, model, paint, damage, repair costs, registration and checks.
---

# Build a vehicle for OpenRC

Read this page, then only the reference for your family. Each reference says what to copy, what to read, what to skip and which numbers should stop you.

## 1. Pick the family

| Vehicle | Reference | What a new one costs |
| --- | --- | --- |
| Airplane | [Airplanes and gliders](references/airplanes.md) | Data, a model and registration. No new code when the laws exist |
| Variant: other engine, wing or battery | Same, and [overlays](../../../docs/aircraft/model-packages.md) | Least work. Shares the model |
| Glider | Same | Data, plus code: only one ID is supported |
| Floatplane | [Boats and floatplanes](references/boats-and-floatplanes.md#floatplane), after the airplane steps | Data, plus a session that is written for the Heron |
| Boat | [Boats and floatplanes](references/boats-and-floatplanes.md#boat) | Data, a model script and branches in four files |
| Car, crawler, tracks | [Ground vehicles](references/ground-vehicles.md) | Data, a model and an adapter. Physics is shared |
| Quad, blimp | [Rotors and blimps](references/rotor-and-airship.md) | Data, plus a catalog that holds one entry today |
| Helicopter | [Same](references/rotor-and-airship.md#helicopter) | Loader and session must be generalized first |

All vehicles also use [looks and sound](references/looks-and-sound.md), [damage and costs](references/damage-and-costs.md) and [registration](references/registration.md).

## 2. Settle before you start

- **Is it new or a variant?** Same airframe with different power is a variant.
- **What real vehicle is it?** Name the model, scale and equipment. Find its manual, weight, balance point, throws, engine and propeller. Search the [reference index](../../../docs/research/aircraft-reference-index.md) before you download anything.
- **May we use the model, the name and the paint?** Record author and licence for everything that is not ours. Ask the owner when it is unclear.
- **Does it need a law we do not have?** Say so early. That is a separate physics change with its own checks, and its owner is in [track ownership](../../../docs/TRACKS.md).
- **Who else is working on it?** Run `git status`. Aircraft data, costs and catalogs are often being edited by another session.

## 3. Order of work

1. **Measure** the shape from the visual master or drawings.
2. **Generate the data** from a script with `--check`. Never edit its output.
3. **Check the numbers** against the bands in your reference before anything flies.
4. **Export, import and bind the model.** The model and the physics use the same measurements.
5. **Add the catalog or roster entry.** The cost tools and the status script refuse an ID that is not there.
6. **Add damage and costs**, once the data is final.
7. **Fill the other registries** and run the generators [in order](references/registration.md#2-generate-in-this-order).
8. **Fly it**, then compare speeds, rates and takeoff with the real one.
9. **Finish** with the list in section 6.

Steps 2 and 4 meet often. A changed measurement goes back to step 2, and the hashes after it are renewed once at the end.

## 4. Physics rules for every vehicle

- **One description of the vehicle.** Mass, balance point, inertia, wheels, hull points and propeller come from one set of measurements. Physics, model, damage and costs all read them.
- **Every number has a unit, a kind and a source.** Mark estimates as `estimated`. Never tune a number in silence until it feels right.
- **Derive, do not borrow.** A coefficient carries the shape of the vehicle it came from. If you must borrow, say from which one and what it leaves wrong.
- **Shared physics stays shared.** If a law is wrong on yours, check it on another vehicle and fix the law. Do not add a branch for one ID.
- **Constants sized for one vehicle hide in shared code.** Water volume, damage energy, gearing and hull depth have caught us. Compare them with your weight and size.
- **Sign checks first.** Push each control by hand and look: nose, bank, yaw, steering, reverse, propeller and wheels.
- **Weight must hold it.** At rest, the supports, the water or the lift must equal the weight, with the sag you expect.
- **Energy runs out** unless the family documents that it does not.
- **Simulation numbers are float64**, at a fixed 240 Hz. Invalid data refuses to run.
- **Do not edit `app/physics`, `app/sim` or `app/failures` casually.** One comment there invalidates the AI pilots and old replays.
- **Say what is estimated** in the status note the player reads.

## 5. What usually goes wrong

1. **It works for you and is missing elsewhere.** Most registries fail silently. Run the status script.
2. **A generated file is stale.** Later edits to the data break costs, FPV, the Workshop and the mass report.
3. **Two sources disagree.** Coefficients and wing strips, or model and physics, describe different aircraft.
4. **The propeller, a wheel or a wire turns the wrong way.** Look at each one, slowly.
5. **A gentle belly landing ends the flight, or costs $900.** Try the four landings in [damage and costs](references/damage-and-costs.md#airplane).
6. **A hit is billed to the wrong part.** Read each zone as a pilot would.
7. **Text appears only in English.** Eight languages need it, including the text inside the scene.
8. **It flies on the slow backend.** Check which one ran.
9. **The full suite fails on another vehicle's list.** Read the assertion before you add your ID.

The [fleet audit of 30 December 2026](../../../docs/research/vehicle-fleet-2026-12-30/README.md) shows each of these in a real vehicle, and lists which are still open. The vehicles we recommend copying have gaps too, so do not copy a listed defect.

## 6. A finished vehicle

```sh
python3 .agents/skills/openrc-vehicles/scripts/vehicle_status.py YOUR-ID
```

- [ ] The status script shows no `MISSING` or `STALE`. Each `optional` was a decision
- [ ] Every generator passes `--check`, and its check runs in `tools/ci/check-sources.sh`
- [ ] Numbers are inside the bands, or explained
- [ ] It starts, moves, turns, stops, resets and replays. A flying one also takes off, stalls and lands
- [ ] Damage and cost match what a pilot would expect, or the family has none
- [ ] It was seen on a real display at 1920×1080: Home, flight, FPV, each paint, propeller and wheels
- [ ] It was heard
- [ ] Its own tests, and the shared tests it can affect, pass on a [suitable host](../../../docs/tools/test-hosts.md)
- [ ] The backend that ran is recorded
- [ ] Its README, track row and licence row exist

In the handover, state what you ran and what nobody has checked: flight feel, sound, hardware and platforms. Tests do not prove realism.

## Read and skip

**Read:** [AGENTS.md](../../../AGENTS.md), your reference, the files it names, and the README of the vehicle you copy.

**Skip at first:** the roadmap, the standardization, one-engine and aircraft-creator plans, the F4U and Timber handoffs, and dated research. They describe other work or past builds.

When a guide disagrees with the code, the code is what runs. Fix the guide in the same change, and report a bug you do not own.
