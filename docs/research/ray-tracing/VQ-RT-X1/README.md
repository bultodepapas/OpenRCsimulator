# VQ-RT-X1: the engine lane on Windows, first RTX 3090 row — 12 December 2026

[Plan](../../../plans/optional-ray-tracing.md#65-platforms) · [Lane patches](../../../../tools/graphics/raytracing/README.md) · [Linux paired runs](../VQ-RT-E3/README.md#paired-runs) · [E4 engine scene](../VQ-RT-E4/README.md) · [Build and identities](windows-rtx3090.json) · [Results](windows-rtx3090-results.json)

**Result:** the ray-tracing lane, patches 0001 to 0011, builds on Windows with MinGW and runs on the RTX 3090. All 41 steps of the evidence run passed: the known-answer fixture, the feature-off capture identical to the official engine, seven probes, game captures with the full traced scene, and three interleaved rounds of flight cost. Everything traced costs 0.25 ms per frame at 1920×1080. Nothing is delivered to players; this is the first qualified development row on Windows, not a package.

![Ugly Stik on the Club field with every delivered term traced](windows-rtx3090-day-closeup.jpg)

| Identity | Value |
| --- | --- |
| Host | Windows 11 26H2, NVIDIA GeForce RTX 3090 24 GiB, driver 621.40, Ryzen 9 5900X, 64 GiB; display 3840×2160 at 30 Hz, runs windowed at 1920×1080 |
| Engine | Pinned Godot `cafc17a19` with patches 0001 to 0011, editor target, built with GCC 15.2 MinGW-w64 already on the machine; full build 16 minutes at 12 jobs |
| Application | Working tree of 2026-12-12 with a regenerated customization registry; imported by the lane editor without script errors |
| Admission | Reserved through the host's test-queue authority for the import and for the whole evidence run |

## Checks

| Check | Result |
| --- | --- |
| Known-answer fixture | 90 of 90 on the official engine and on the lane |
| Feature-off game capture | SHA-256 `d6bf815a…` on both engines: byte-identical on Windows as on Linux |
| Sun probe, integrated seam | IoU 0.840 against the shadow map, 1,866 and 137 differing pixels, umbra 0.348 against 0.327: the same numbers as on the RTX 3060 Ti |
| Engine scene, MultiMesh, ownership, specular, hit colour and lamp-grain probes | All pass; the hit-colour and specular readings equal the Linux ones |
| Game with the full scene | Controller active on the engine scene: 86 aircraft parts, 11 static objects and 14 batches marked; 550 TLAS instances from 329 BLAS, none failed or dropped; 108 instances traced in full and left to the engine's ownership |
| Contended runs | None |

![The car park without tracing and with the engine-owned scene](windows-rtx3090-car-park.jpg)

## Flight cost

Scripted uncapped flight over the Club field, 1920×1080, 4× MSAA, 15 seconds after 3 seconds of warm-up, one discarded warm-up per state, three interleaved rounds. Frame p50 in milliseconds:

| State | Round 1 | Round 2 | Round 3 | Mean | Over off |
| --- | ---: | ---: | ---: | ---: | ---: |
| Startup setting off | 1.343 | 1.346 | 1.341 | 1.343 | — |
| Setting on, nothing traced | 1.343 | 1.347 | 1.348 | 1.346 | 0.003 |
| Aircraft shadow, script-built scene | 1.378 | 1.384 | 1.377 | 1.380 | 0.036 |
| Aircraft shadow, engine-built scene with ownership | 1.442 | 1.450 | 1.465 | 1.452 | 0.109 |
| Engine scene with the static world and batches | 1.540 | 1.528 | 1.545 | 1.538 | 0.194 |
| The same with 4 ambient rays and 1 specular ray | 1.588 | 1.600 | 1.589 | 1.592 | 0.249 |

- The idle cost is nil, as on Linux after patch 0005.
- **The engine-built scene costs three times the script-built one for the aircraft alone**, 0.11 ms against 0.04 ms. The engine merges 86 instance bounds into 16 spheres and builds 131 TLAS instances; the script registry used one sphere and 7 instances. This is the first thing to tune in the engine scene.
- The whole delivered ladder costs a quarter of a millisecond on this card, at about 640 frames per second. The frame is CPU-bound at this resolution, so this says little about 4K.

## Second run: night, 1440p and 4K

Same build, application re-synced with the shutdown-deadlock fix; 59 of 59 steps passed, none contended. [Results](windows-rtx3090-results-run2.json).

**Night.** Six dark-night captures with field lights and the fire, three on the official engine and three on the lane with lights and world traced, all exited by themselves in 19 to 28 seconds, and each quit trace reaches its last line. The hang after night captures is gone.

![Night: aircraft close-up, pilot station, pavilion and fire, normal renderer left and traced right](windows-rtx3090-night.jpg)

- Traced, the landing gear throws a shadow from the aircraft's own lights, and the pilot station shadows its red lamp.
- The pavilion's window spill shows on the porch floor and on the ground in front of it in both renderers.
- **The strobe's lamp wash does not show in the aircraft close-up**, in either renderer, although the capture is taken at a flash. It showed on the Linux host the day before. The lighting code was being changed by another session during these runs; not investigated here.
- With the sun down the controller is suspended for the sun and traces 7 lights: the landing lights with reserved places, then field lamps.

**Flight cost at higher resolutions**, same protocol as above, frame p50 in milliseconds over the setting-off run of the same resolution:

| State | 2560×1440 | 3840×2160 |
| --- | ---: | ---: |
| Startup setting off | 1.773 | 3.272 |
| Setting on, nothing traced | −0.004 | +0.013 |
| Aircraft shadow, script-built scene | +0.111 | +0.152 |
| Aircraft shadow, engine-built scene | +0.204 | +0.361 |
| Engine scene with the static world and batches | +0.355 | +0.660 |
| The same with 4 ambient rays and 1 specular ray | +0.440 | +0.744 |

- At 4K the whole ladder costs 0.74 ms on a 3.27 ms frame, about 289 frames per second instead of 344. It stays inside the plan's 1.5 ms limit for the first tiers on this card.
- The engine-built scene's extra cost over the script-built one grows with resolution, from 0.07 ms at 1080p to 0.21 ms at 4K. That is cost per fragment, which is what patch 0013 addresses.
- The 4K rows ran full screen on the 3840×2160 display; the engine reported that window and viewport size.

![In flight with everything traced: chase and fly-by views](windows-rtx3090-flight.jpg)

## Third run: patches 0012 and 0013

Lane rebuilt with patches 0001 to 0013 in 3 minutes, no new warning; 39 of 39 steps passed. [Results](windows-rtx3090-results-run3.json).

- The shader of patch 0013 compiled on its first run. The known-answer fixture passes 90 of 90 and the feature-off capture is again byte-identical to the official engine.
- The bounds probe gives identical images with the bound tests on and off, so the new enclosing bound and the merged spheres hide nothing. The engine-scene, MultiMesh, ownership, hit-colour, lamp-grain and sun probes pass with the same readings as before.
- A night close-up with everything traced exits by itself in 30 seconds on this build. That does not show patch 0012 worked: the same capture exits without it on this machine, and the patch was later [retired](../2026-12-12-test-host-crashes.md#the-shutdown-deadlock).
- In the game with the static world the engine now publishes 12 spheres instead of 16 and reuses the reduction while nothing moves. The enclosing bound has a radius of 83 m there, the whole field, so it only helps when the aircraft is alone in the scene.

Flight cost at 1920×1080, same protocol, frame p50 over the setting-off run of the same session:

| State | Patches 0001–0011 | Patches 0001–0013 |
| --- | ---: | ---: |
| Startup setting off, absolute | 1.343 | 1.362 |
| Setting on, nothing traced | +0.003 | +0.014 |
| Aircraft shadow, script-built scene | +0.036 | +0.050 |
| Aircraft shadow, engine-built scene | +0.109 | +0.093 |
| Engine scene with the static world and batches | +0.194 | +0.173 |
| The same with 4 ambient rays and 1 specular ray | +0.249 | +0.207 |

- Patch 0013 lowers the engine scene's cost by 0.02 to 0.04 ms at this resolution. The two sessions' baselines differ by 0.02 ms, so the gain is real but small here.
- The engine-built scene still costs about twice the script-built one for the aircraft alone. What remains is on the trace side: 131 TLAS instances, one per mesh surface, where the script registry had 7 merged parts.
- The gain at 4K, where the bound tests weigh more, has not been measured with this build.

## Fourth run: 4K cost with patch 0013, carried lamps, current scenery

Same build, patches 0001 to 0013, with the application at commit `953a55cce`; 38 of 38 steps passed. [Results](windows-rtx3090-results-run4.json).

Flight cost at 3840×2160 full screen, same protocol, frame p50 over the setting-off run of the same session:

| State | Patches 0001–0011 | Patches 0001–0013 |
| --- | ---: | ---: |
| Startup setting off, absolute | 3.272 | 3.176 |
| Setting on, nothing traced | +0.013 | +0.040 |
| Aircraft shadow, script-built scene | +0.152 | +0.186 |
| Aircraft shadow, engine-built scene | +0.361 | +0.268 |
| Engine scene with the static world and batches | +0.660 | +0.470 |
| The same with 4 ambient rays and 1 specular ray | +0.744 | +0.491 |

- With patch 0013 everything traced costs 0.49 ms at 4K instead of 0.74 ms, a third less. The engine-built scene now costs 1.4 times the script-built one for the aircraft alone, down from 2.4 times, so merging surfaces into fewer TLAS instances is no longer urgent.
- The two sessions used different application commits and their baselines differ by 0.1 ms; the script-built rows, which patch 0013 does not touch, moved by 0.03 ms.
- The feature-off capture is byte-identical to the official engine on the newer application.
- Day views of the reworked clubhouse and pit shelters trace without errors: 553 TLAS instances, 329 BLAS, 28 batch items, as before.
- Carried lamps at night: a strobe flash changes only the bulbs and their halos, in both renderers. [Reading and picture](../../../plans/night-flight-lighting.md#lamps-that-light-their-surroundings-fw-rgb-18). The traced mode was suspended in those captures, because a dark night has no sun or moon shadow to own; it still traced seven lamps, and the landing beam shows the gear's traced shadow.

## Fifth run: the lane without patch 0012 and with patch 0014

Lane rebuilt without the retired patch 0012 and with [patch 0014](../../../../tools/graphics/raytracing/README.md#patches), the fix for the exit that never finishes; application with its own exit wait. 41 of 41 steps passed. [Results](windows-rtx3090-results-run5.json).

- The upstream reproduction script exits 5 of 5 times on this build, on 24 threads.
- Known-answer fixture 90 of 90; feature-off capture byte-identical to the official engine; all seven probes pass with the earlier readings.
- Three night close-ups exit by themselves, two on the lane with everything traced (27 to 29 s) and one on the official engine (19 s).

Flight cost at 1920×1080 on this final patch set, frame p50 over the setting-off run (1.358 ms): nothing traced +0.003, aircraft with the script-built scene +0.041, aircraft with the engine-built scene +0.077, with the static world and batches +0.143, with 4 ambient rays and 1 specular ray +0.177 ms.

## Seventh run: patch 0015 on Windows

Lane rebuilt with [patch 0015](../../../../tools/graphics/raytracing/README.md#patches), partially covering casters, in under three minutes; 47 of 47 steps passed. Run 6 is the [official-engine comparison](../VQ-RT-S3/README.md).

- Known-answer fixture 90 of 90; feature-off capture byte-identical to the official engine; the foliage probe passes its 39 checks with the Linux readings (coverage 0.5 gives 0.504 of the opaque shadow, 0.25 gives 0.258); the seven earlier probes pass.
- Flight cost at 1920×1080 with nothing marked as foliage is unchanged: everything traced +0.186 ms over 1.370 ms, against +0.177 ms before the patch.
- Night and blue-hour captures with the carried lamps traced by role are in the [N2 comparison](../VQ-RT-N1/windows-rtx3090-lamps-by-role-2026-12-12.jpg).

## Not done

- No validation layers on this machine.
- No export template, no package, no DLSS combination, no native-kernel or replay check on the lane build.
- `build_lane.ps1` assumes MSVC and an `F:` drive and does not work on this machine as written; the MinGW route is recorded in the build file above.
