# Hunt for bugs across the whole fleet

Use this when the task is "play the game and find what is wrong", not one scenario. The [first campaign](../../../../docs/research/god-test/2027-01-01-vehicle-playthrough.md) shows the result to aim for.

## Before the first run

1. **Check that the checkout tests what you think.** `Native physics is not running` in the log means old native libraries and about twice the physics cost. A GLB newer than its `.godot/imported/*.md5` means a stale import, and its vehicle can lose its model. Run the import step. Rebuild the libraries on the test machine if the disk here is full.
2. **Freeze the source.** Other sessions edit this tree all day. Run from a clean export of one commit plus your own changes, and note the commit.
3. **Pick the settings on purpose.** `--graphics automatic` turns adaptive resolution and VSync off so runs can be compared. To test what a player on a UHD 630 gets, add `--render-scale 75 --dynamic-resolution-fps 30 --dynamic-resolution-source rendered_frame_interval`. Do not compare the two sets.
4. **Fly one vehicle before the fleet.** A wrong option or a pilot fault otherwise costs an hour.

## Run

- `godtest vehicles <id>` per vehicle, in separate runs, lets others use the machine in between. Newest vehicles first.
- Vary `--time`, `--sky`, `--weather` and `--landscape` only after each vehicle has one calm daytime run to compare with.
- GodTest cannot judge a picture or a menu. Play by hand through the [debug bridge](../../openrc-debug/SKILL.md) too, and look at every screenshot.
- Write each finding down when you confirm it: severity, numbers, cause, how to reproduce.

## Is it the game or the test?

Most surprises in the first campaign came from the test. Rule it out before reporting.

| You see | Check first |
| --- | --- |
| A constant frame rate, even when paused | The display. Measure an empty Godot window with VSync on and off. |
| A long frame in one run only | First use of a shader: every GodTest case starts with an empty game profile. Measure it cold and warm, as below. |
| An airplane hits the trees or never recovers | The pilot. Trace angle of attack, rates and height every 0.3 s with `research/performance/godtest/test_workout.gd`, and try the same manoeuvre with the sticks released. |
| A picture that does not match the settings | Time. Home needs about 4 s to apply a new time of day. |
| No gain after a physics or script fix | The route. `--vehicle=` and other direct starts draw at full resolution; start from Home to get a player's settings, then compare simulated with real time. |
| A suite fails only here | A stale import or another session's half-finished edit. Run it on a clean copy. |

## Find the cause of a first-use freeze

On Compatibility, the driver compiles a shader the first time something is drawn. The game then stops, often for seconds, and never again on that computer. Repeating the action hides the fault.

1. Give the game its own `--profile` **and** its own `MESA_SHADER_CACHE_DIR`. Both caches matter.
2. Build a seed: play everything up to the suspect moment, then quit. Copy the seed for every trial, because each trial spoils its copy.
3. Hide all the parts that appear at that moment (`visible`, or `layers = 0` when the game sets `visible` itself). Trigger it. Then show them one at a time and read `frames` after each.
4. Warm the guilty part behind the loading screen, in the **real scene**, at the **same 3D scale**, with the **same lights**. Anything else compiles a different variant and fixes nothing.
5. Ask whether it needs to be drawn at all. A light that nobody can see by day still costs a shader for every material it reaches.
6. For a particle, draw a `MultiMesh` of one with the emitter's mesh, colours and custom data. A copied emitter does not run while loading holds the flight, so it draws nothing.
7. Measure what the fix adds to loading. Drop it if it costs more than it saves.

A completely empty cache needs over 5 GB of memory. On a 6 GB guest, start once to reach Home, quit, and start again.

## Share the machine

- A guard or cleanup command must match **your own folder**, never "any Godot". A broad pattern stopped another session's job.
- Hold the host's lock for one run at a time.
- Save summaries and logs before deleting the workspace. Unmount your bind mounts first, and leave the guest as you found it.
