# VQ-RTL-E2b · Flag handoff

[Plan](../../../plans/optional-ray-tracing.md#63-engine-lane-and-integrated-shadows) · [Windows results](flag.json)

`--rt_flag=native` requests the [native flag predictor](../../../../research/performance/raytracing/realism/e2-cloth.patch) for Full whole-field captures. The main thread still owns the nodes. It submits one set of transforms after validating all eight outputs. A missing method, malformed batch or nonfinite transform selects the script calculation on the same grid. The observer switch takes precedence. A frozen grid issues no second batch. Keep the windsock and normal flights on their existing paths.

Run [motion proxies](../../../../app/tests/test_rt_motion_proxies.gd) on the complete experimental editor. The RTX 3090 passed 44 checks including 256 changing flag grids and rotations. All 2,048 transforms matched exactly. The partial response triggered one fallback. Aggregate script and native times over these calls were 2,334 and 2,071 µs. This short fixture cannot establish a flight speedup.

Run the [Club comparison](../../../../research/performance/raytracing/realism/README.md#paired-gpu-cost) as an ordinary 1080p capture at 21:00 with the Stik at 5 m, elevation 20°, `--rt=full --rt_quality=high --rt_realism=combined --rt_profile=on`. Repeat with `--rt_flag=native`. The PNGs matched exactly and the native arm reported one batch without fallback. Live CPU qualification, Home navigation and wider scene ownership remain open.

## Native light selection

[Seeded comparison](light-selection.json) · [Run](../../../../research/performance/raytracing/realism/README.md#native-light-selection)

`--rt_slots=native` lets the engine choose the final light reservations and order. The existing controller still reads the world, filters invalid candidates, computes scores and submits one list. The native method receives only plain rows. Before enabling it, two known answers check tie-breaking, previous membership and reservation policy. Each frame the script checks length, indices, uniqueness, reservations and displaced IDs before touching any entry. On rejection it runs the original selector with the untouched inputs. An audit request keeps the script in control.

The [Linux editor](../VQ-RTL-H3/README.md#native-flight-editor) matched all 2,048 seeded lists and 16,027 selected entries, including hysteresis, dropped counts and reservations. Six malformed batches used the reference result on the same call. A wrong tie-break at startup disabled consumption. The C++ method rejected four malformed inputs. The startup probes and structural checks cannot detect arbitrary semantic changes in a future implementation. Repeat the ordered comparison for each editor.

Headless lights, priority, flight session, motion proxy and engine scene checks passed on both the official editor (177, 76, 69, 41, 299) and the research editor (176, 76, 69, 44, 299). The headless fallbacks differ. Only the research editor exposes the engine scene methods while the dummy renderer is unavailable. The timing totals in the fixture include scoring and follow a fixed execution order. They cannot establish a flight CPU improvement.

### Night in the Club

The [three runs](slots-night.json) used the same scripted 21:00 comparison as the flag trial on Uranio. Use project 7a37d45a3 with the controller, flight session and light selection files from e5eb17de2. The scripted capture used the reference backend at tick zero. The native slot method ran inside the Linux editor with Vulkan synchronization validation.

The script, native and observer arms produced identical PNGs and final ordered light lists. All three listed 14 lights, of which 13 reached the last view's buffer. See [last-view membership](../VQ-RTL-E2a/README.md#last-view). Native selection returned 258 batches and 3,612 entries without fallback. Enabling the observer alongside it restored script ownership and matched every batch. There were no validation errors.

The light selection p95 was 761, 688 and 751 µs respectively. These are single scripted runs with validation and different cache states. Keep the native trial opt-in pending live CPU measurements.
