# RCV-51 · Wheel, water and collision audio · 16 December 2026

Both cars use the [RCV-50 powertrain voices](../RCV-50/README.md) and the same [contact mixer](../../../../app/audio/car_foley.gd). The nitro player trim moves from −4 to −8 dB after listening at 4 m. This keeps the engine prominent while making the suspension and water easier to hear. All levels and thresholds are listening estimates.

## What drives the sound

- Accepted observations at 240 Hz retain load peaks until the next mix. A 50 ms airborne interval releases the suspension. Wheel loading on return sets the landing level. A real rebound can produce another touchdown during bump suppression. Hull support prevents false takeoffs. Wheel unloading fades out the road while the motor can keep spinning.
- Wheel rotation controls rolling pitch. Loaded wheels supply slip and mud coverage. A brief rubber chirp is reserved for substantial dry sliding. Grass, dirt and hard ground follow the existing road sample at the car center. This cannot resolve a left/right grass and pavement split.
- A water crossing gets one trimmed splash. Occupancy rearms after leaving water, even if the driver stops and restarts in it. Motion and exposed wheel immersion feed a separate spray loop. The same entry detector works with visual effects disabled.
- On a wall strike the [material lookup](../../../../app/audio/car_contact_material.gd) checks loaded hubs and hull probes against nearby course and scenery boxes using the solver's overlap function. The deepest overlap selects the material. Tree trunks and posts knock, wire rattles, metal rings and circuit barriers get a stone accent. Unclassified scenery gets the shell alone. The resulting classification is approximate for simultaneous contacts. Dissipated wall power drives sustained scraping.
- Godot mixes five possible loops, four reusable impact players and one water-entry player. Silent loops stop. Recordings load when audio is enabled, apart from the two splash resources also used by wet effects. The aircraft bank's guarded loop constructor keeps source samples unchanged. The existing generator supplies motor, scrub and low impact energy. Audio reads detached state and never changes physics, replay or model data.

## Research and selection

Three reviews covered 25 investigations each across impact candidates, rolling and wet recordings, and implementations and tools. These were 75 evaluations, including alternatives and techniques. Only a subset was auditioned. The [source ledger](../../../../research/audio/RCV-51/sources.json) records each selected input, download, SHA-256 and stated CC0 license. [Runtime credits](../../../../app/assets/audio/cars/LICENSE.txt) accompany the edits. Hard rolling reuses the [landing gear recording](../../../../app/assets/audio/landing_gear/LICENSE.txt).

| Listening or engineering question | Choice |
| --- | --- |
| Can a small car make a recognizable rail sound? | Keep the ringing decay from [JoMungus's RC impact](https://freesound.org/people/JoMungus/sounds/726486/). The attack sounded distorted, so pair the decay with a short [metal transient](https://freesound.org/people/loganzsound/sounds/873430/). Use separate [oak](https://freesound.org/people/Anthousai/sounds/406281/) and [chain-link](https://freesound.org/people/sadc0415/sounds/236970/) recordings. |
| How should the tires and landings read? | [Forza Motorsport 2](https://media.gdcvault.com/gdc07/slides/S3852i1.pdf) separates grip, rolling and debris. [San Francisco Rush](https://www.gamedeveloper.com/game-platforms/classic-postmortem-atari-games-i-san-francisco-rush-extreme-racing-i-) uses loss of road rumble to signal flight. The [Godot forum](https://forum.godotengine.org/t/trigger-an-event-on-landing/21020) illustrates why landing needs a transition. Use bicycle tire and landing proxies. Reduce wind on grass and control isolated pebble peaks on dirt. |
| How should layers change? | The [FMOD discussion](https://qa.fmod.com/t/correct-way-of-sending-parameters-to-fmod-choppy-sound/20905) informed short gain and pitch ramps. [Source](https://github.com/ValveSoftware/source-sdk-2013/blob/master/src/game/server/physics.cpp#L2510) models continuous friction separately. [VDrift](https://github.com/VDrift/vdrift/blob/master/docs/Car_sounds.md) shares road assets. The existing Godot players cover these needs without new runtime dependencies. |
| Which libraries are suitable? | [Kenney](https://kenney.nl/assets/impact-sounds) offers a CC0 alternative for generic objects. Direct recordings offered closer matches. Excluded the [Sonniss GDC bundle](https://sonniss.com/gdc-bundle-license/) because this repository distributes source sounds. Several inputs are lossy previews. Bicycle, board, toy, footsteps and traffic recordings are proxies for parts of the sound. |

## Reproduction and scope

Install [the pinned recording dependencies](../../../../tools/audio/requirements-recordings.txt) and run the [importer](../../../../tools/audio/import_car_foley.py) without `--check` to regenerate 14 mono 22,050 Hz WAVs. To verify them and capture the [listening sequence](../../../../research/rc-monster-truck/rcv51/preview.gd), use an imported checkout on an admitted test host with an existing scratch directory and an unused output prefix.

```sh
python3 tools/audio/import_car_foley.py --check
python3 tools/godot/run_checked.py --label rcv51 --timeout 200 -- \
  "$(app/get-godot.sh)" --headless --path app --audio-driver Dummy \
  --script "$PWD/research/rc-monster-truck/rcv51/preview.gd" -- --output="$PWD/tmp/rcv51"
```

The capture uses a stationary listener 4 m from the car and scripted inputs. Listen for pavement and a skid, grass, dirt, takeoff, landing, mud, water and finally equal-load wood, wire and rail strikes. The contact track turns the procedural generator down to isolate the recordings. Timing varies with driver scheduling. The three 44.1 kHz mono mixdowns had no discarded capture frames. Hardware latency, generator underruns and real-world levels require separate measurements.

Godot 4.8 beta 2 headless with Dummy audio, isolated project copies. Ángela M1 passed [56 contact checks](../../../../app/tests/test_rcv_car_foley.gd), including a solver observation against a trunk, 53 shared voice checks and 23 nitro checks. Primis Linux passed 22 effects activity, 88 wet effects and 37 scenery collision checks. The [driving comparison](../../../../app/tests/test_rcv_car_audio_activity.gd) matched both cars' state arrays after 96 ticks with and without audio. These focused checks do not qualify full CI, backend parity or frame performance. Synchronized truck recordings, physical device latency and listening from moving cameras remain open.
