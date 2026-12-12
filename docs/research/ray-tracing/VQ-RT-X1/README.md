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

## Not done

- No night run: the game could hang at exit after a night capture. [Cause and fix](../2026-12-12-test-host-crashes.md#the-shutdown-deadlock) are in the application; the engine-side patch 0012 is not built.
- No validation layers on this machine.
- No 2560×1440 or 3840×2160 row, no export template, no package, no DLSS combination, no native-kernel or replay check on the lane build.
- `build_lane.ps1` assumes MSVC and an `F:` drive and does not work on this machine as written; the MinGW route is recorded in the build file above.
