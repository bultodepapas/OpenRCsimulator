# Apple frame generation in OpenRC · 12 December 2026

**DT-MAC-12a to 12c · Source audit and two portable C++ experiments**

[Implementation sequence](../../plans/apple-frame-generation.md) · [Parent MetalFX contract](../../plans/apple-metalfx.md#7-frame-interpolation-implementation-details) · [November M1 record](DT-MAC-11a/README.md) · [Earlier research](metalfx-frame-generation-2026-11-14.md)

## What the evidence supports

OpenRC already has an experimental MetalFX interpolator, an engine-owned display link and a controller. Continue that work. The unresolved question is how often a **correct, timely image of the aircraft** can be added without delaying the next visible response to the radio.

| Evidence | Result | Limit |
| --- | --- | --- |
| [M1 moving quad](DT-MAC-11a/README.md#L514-L525) | Midpoint mean absolute error (MAE) 0.004253 versus 0.107296 for a crossfade. No untouched sentinel pixels. | One opaque translation with linear tone mapping. |
| [M1 display fixture](DT-MAC-11a/README.md#L845-L851) | At 1920×1080 the actual SDK route recorded 31 generated and 232 real OS presentations in generation 2, zero GPU failures. The synthetic route recorded 144 and 170 using copies. | Counts from a bounded test. Sustained display at twice the real render rate and physical latency remain unmeasured. |
| [Full app](DT-MAC-11a/README.md#L856-L885) | Auto stayed native. A cold Temporal selection compiled 336 pipelines and exceeded confirmation time. Short snapshots showed 42.5 completed real FPS at Home and 46 in flight. FG stayed suspended. | Validation and logging were active. Repeat under steady load on each target GPU. |
| [Later Home and flight trial](DT-MAC-11a/README.md#L952-L971) | Both rejected `transparent_geometry_has_no_motion_vectors`. The project also records 517 policy and 89 adapter checks in the [trial guide](../../../tools/graphics/metalfx/README.md#L349-L384). | A passing controller test cannot prove a displayed pair. |
| [Alpha experiment](DT-MAC-11a/README.md#L1022-L1042) | An offscreen bypass failed eight checks. Full-region MAE reached 0.096158 behind static alpha and 0.112968 for moving alpha, with a 0.04 ceiling. The latter was 0.0089285 from an approximate crossfade. | One Home page held three of 35 entries at offset 32. Lamp, left strobe and left navigation sprite are candidates. Their pixel contribution and a full flight inventory remain unknown. |
| [December M1 Air control](../god-test/2026-12-12-angela-standard/README.md#L1-L14) | Stock Mobile/Metal, 8 GiB, Ugly Stik 60 at 34.3 FPS by day and 36.8 by night in movement phases. The reported window and panel extents differed. | App intervals on a different renderer. They cannot establish the completed-real gate or predict Forward+ interpolation throughput. |
| [This portable run](#portable-experiments) | At a fixed 120 Hz target, 16,666 µs failed and 16,667 µs passed. Both modeled zoom sweeps reset history at every sample. | Engine CPU logic with synthetic inputs. No new Apple device, GPU, macOS build, scanout or flight result. |

## Source identity and ownership

Reviewed [the planning branch before this addition](https://github.com/bultodepapas/OpenRCsimulator/tree/11bb7dd050f4b05565f1def09e1db0210621a5f8) based on [1a9c2ea](https://github.com/bultodepapas/OpenRCsimulator/tree/1a9c2ea3ef9470c8c6e069a1cfc4713e1e917453). Compared with [main at 964432a](https://github.com/bultodepapas/OpenRCsimulator/tree/964432aa7093b2d23c1465de69060efd37f82121), 18 commits beyond that common base. The FG controller, policy and patch series were unchanged in that comparison. Recheck app startup, lighting grants and RT integration on the eventual implementation base. Main was not merged into this branch. Relative links below refer to this branch.

| Stage | Where to read | Consequence for the next change |
| --- | --- | --- |
| Startup and settings | [Trial installation](../../../app/render/frame_generation.gd#L71-L114), [surface events](../../../app/app_root.gd#L365-L400), [Home idle policy](../../../app/app_root.gd#L1577-L1591), [reconstruction policy](../../../app/render/metalfx_policy.gd) | A weak viewport owner prevents duplicate installation. The opt-in controller runs even when paused. Having an owner affects the idle-cap experiment. A suspended trial is a different control from an ordinary launch. |
| Completed real frames | [Policy](../../../app/render/frame_generation_policy.gd#L155-L238), [0013](../../../tools/graphics/metalfx/patches/0013-metalfx-real-completion.patch), [0019](../../../tools/graphics/metalfx/patches/0019-metalfx-conditional-history-reset.patch) | Two-second rolling 30 FPS floor. Require three closed one-second bins each ≥35 to start or recover. A gap or stale observation over 100 ms suspends. Warmup is limited to two seconds and failure backoff lasts five seconds. Preserve generation-checked resets. |
| Interpolation | [0004 bridge](../../../tools/graphics/metalfx/patches/0004-metalfx-frame-inputs.patch#L45-L124), [scene check](../../../tools/graphics/metalfx/patches/0004-metalfx-frame-inputs.patch#L363-L411), [capture](../../../tools/graphics/metalfx/patches/0004-metalfx-frame-inputs.patch#L439-L485) | The Objective-C++ bridge uses ordinary Metal command buffers. The Forward+ path rejects any nonempty alpha list. It captures upscaled HDR color before tone mapping, binds current reversed depth and motion, and alternates real captures. Its unrestricted copy helper returns no recording result. |
| Composition | [0009 checked helpers](../../../tools/graphics/metalfx/patches/0009-metalfx-frame-composition.patch#L7-L62), [constraints](../../../tools/graphics/metalfx/patches/0009-metalfx-frame-composition.patch#L318-L331), [Canvas](../../../tools/graphics/metalfx/patches/0009-metalfx-frame-composition.patch#L715-L730) | The measured route differs from the parent's initial tone-mapped reference. It reuses tone-map settings and redraws Canvas. A non-null compositor, depth of field (DoF), auto-exposure, glow, SMAA, 2D MSAA and other incompatible inputs can veto the pair at different stages. |
| Proof and lifetime | [0006](../../../tools/graphics/metalfx/patches/0006-metalfx-gpu-observation.patch), [0011](../../../tools/graphics/metalfx/patches/0011-metalfx-presentation-adapter.patch#L317-L356), [0017](../../../tools/graphics/metalfx/patches/0017-metal-present-submission-lifetime.patch), [controller proof](../../../app/render/frame_generation.gd#L758-L809) | CPU enqueue, matching GPU completion, composition, conversion, admission, presentation and physical response are distinct. Verify the producing buffer for every stage. The warm history requirement is at least five encodes in the same epoch. |
| Window ownership | [0008](../../../tools/graphics/metalfx/patches/0008-metal-paired-presentation.patch#L938-L1023), [0014](../../../tools/graphics/metalfx/patches/0014-metal-present-callback-lock.patch), [0025](../../../tools/graphics/metalfx/patches/0025-metal-ordinary-drawable-observation.patch#L69-L89), [0026](../../../tools/graphics/metalfx/patches/0026-metal-displaylink-resize.patch) | Startup chooses one owner. After handover the ordinary blit can be consumed without new output when slots or contracts fail. A nonterminal in-flight submission can block subsequent real submissions. A requested link and a live owner need separate identities. This risk comes from code inspection. Reproduce it through fault injection. |
| Presentation decisions | [0015](../../../tools/graphics/metalfx/patches/0015-metal-present-decision-observation.patch), [0016](../../../tools/graphics/metalfx/patches/0016-metal-present-pacing.patch#L284-L292), [controller](../../../app/render/frame_generation.gd#L277-L288) | A scheduled midpoint reserves the paired real for the next tick. The app polls no more than 10 times per second. Fresh aggregate status can coexist with a screen that has stopped advancing. |

## Apple contracts and their practical effect

1. **Device support.** Apple's [feature tables, pp. 2 and 4](https://developer.apple.com/metal/Metal-Feature-Set-Tables.pdf) list MetalFX frame interpolation from Apple5 on Metal 3 and 4. M1 belongs to Apple7. Hardware ray tracing is independent. Check macOS 26 availability, [descriptor support and factory success](https://developer.apple.com/documentation/metalfx/mtlfxframeinterpolatordescriptor.md) for the actual device. Keep the existing Metal 3 path. An eventual Metal 4 port needs its own support query, compiler factory and command model.
2. **Two real inputs.** Apple's [WWDC25 presentation](https://developer.apple.com/videos/play/wwdc2025/211/) describes interpolation from two completed scene samples with motion and depth, UI choices, pacing and a recommended minimum of 30 real FPS. [WWDC26](https://developer.apple.com/videos/play/wwdc2026/357/) identifies the input-latency tradeoff. Both endpoints must exist before constructing their midpoint. The midpoint cannot include a fresh response to a stick input received after both endpoints were sampled.
3. **Resource contract.** Inspect [interpolator properties](https://developer.apple.com/documentation/metalfx/mtlfxframeinterpolatorbase.md) and actual descriptor values. The [previous color](https://developer.apple.com/documentation/metalfx/mtlfxframeinterpolatorbase/prevcolortexture.md) belongs to the last encode in uninterrupted history. Validate [motion texture usage](https://developer.apple.com/documentation/metalfx/mtlfxframeinterpolatorbase/motiontexture.md) and [private output storage](https://developer.apple.com/documentation/metalfx/mtlfxframeinterpolatorbase/outputtexture.md). The [scaler protocol](https://developer.apple.com/documentation/metalfx/mtlfxframeinterpolatablescaler.md) lists Temporal and Temporal Denoised. The current code consumes Temporal output without assigning a scaler object to the descriptor. Treat an explicit binding as a separate experiment.
4. **Coordinates.** Apple defines [motion](https://developer.apple.com/documentation/metalfx/mtlfxframeinterpolatorbase/motionvectorscalex.md) toward the previous pixel, [jitter](https://developer.apple.com/documentation/metalfx/mtlfxframeinterpolatorbase/jitteroffsetx.md) as a sampling offset, [delta time](https://developer.apple.com/documentation/metalfx/mtlfxframeinterpolatorbase/deltatime.md) in seconds and [vertical FOV](https://developer.apple.com/documentation/metalfx/mtlfxframeinterpolatorbase/fieldofview.md) in degrees. Verify the values on asymmetric test images, including sign on each axis and whether the stored motion already contains jitter.
5. **Optional macOS 27 variants.** [Internal previous-color management](https://developer.apple.com/documentation/metalfx/mtlfxframeinterpolatordescriptor/requiresprevcolortexture.md) can be requested by setting the flag to false. Default true still requires the supplied texture. The [view-to-clip matrix](https://developer.apple.com/documentation/metalfx/mtlfxframeinterpolatorbase/viewtoclipmatrix.md) must agree with reversed depth. Test both changes independently. Neither supplies object motion for a moving propeller.
6. **Presentation.** The [requested frame-rate range](https://developer.apple.com/documentation/quartzcore/cametaldisplaylink/preferredframeraterange.md) is advisory. The [present deadline](https://developer.apple.com/documentation/quartzcore/cametaldisplaylink/update/targettimestamp.md) and [predicted display time](https://developer.apple.com/documentation/quartzcore/cametaldisplaylink/update/targetpresentationtimestamp.md) have different meanings. The drawable's [presentedTime](https://developer.apple.com/documentation/metal/mtldrawable/presentedtime.md) is zero for dropped or unpresented work. Count only positive matched reports. Keep [Metal HUD metrics](https://developer.apple.com/documentation/xcode/understanding-metal-performance-hud-metrics) as a cross-check. Use a physical witness for control latency.

## Portable experiments

### Cadence and recovery

The scheduler sees the interval between CPU timestamps sampled in Forward+ before enqueue and retained when graph registration succeeds, converted to float seconds by [MFXFrameTimeline](../../../tools/graphics/metalfx/patches/0004-metalfx-frame-inputs.patch#L269-L287) and [passed through composition](../../../tools/graphics/metalfx/patches/0011-metalfx-presentation-adapter.patch#L41). It compares this with the interval between predicted display targets. The app separately assesses GPU-completed real frames. Even a perfect GPU rate does not guarantee that a given pair passes the timing predicate.

For a measured display period *P*, the first interval test admits the intersection of [2P, 2.1P] and [10 ms, 200 ms]. There are also target-gap, age, proof and deadline checks. In a steady synthetic model with aligned clocks, the nominal real-rate band is [Hz/2.1, Hz/2] subject to those extra constraints. The test below uses fresh scheduler state, a previous real, a first target gap of 2P and an otherwise valid candidate. Each success must commit its matching real on the next tick.

| Target cadence | Approximate real FPS band before absolute interval bounds | Accepted integer µs in this sweep | Samples accepted | Implication |
| --- | ---: | ---: | ---: | --- |
| 60 Hz | 28.57–30 | 33,334–34,999 | 1,666 | No steady overlap with 35 FPS cold start. A diagnostic can still show isolated pairs. |
| 90 Hz | 42.86–45 | 22,223–23,333 | 1,111 | 45 is a laboratory cap. It would need a separate performance objective. |
| 120 Hz | 57.14–60 | 16,667–17,499 | 833 | Primary trial. A 16,666 µs candidate falls just below the lower bound. |
| 144 Hz | 68.57–72 | 13,889–14,583 | 695 | 60 real misses. 72 is absent from the [current cap list](../../../app/app_state/display_preferences.gd#L24). |
| 240 Hz | 114.29–120 | None | 0 | Even 2.1P is below 10 ms. A different measured link rate would be a new row. |

An upper endpoint such as 17,500 µs becomes slightly larger than 17.5 ms after conversion to float, explaining the exact cutoff here. Integer stepping at 60 FPS can alternate between 16,666 and 16,667 µs. The measured window describes the exact inputs tested. **Do not infer a rejection percentage for real gameplay.** The independent cases omit wall-clock scheduling, variable refresh, real queue occupancy and callback jitter. Warm count four, missing GPU success and cancellation between choice and commit were also rejected as expected.

### Pilot camera

The [default profile](../../../app/render/camera/camera_settings.gd#L19-L26) enables pilot autozoom with the constant-span law. The [rig](../../../app/render/camera/camera_rig.gd#L360-L366) updates [vertical FOV from distance](../../../app/render/pilot_camera.gd#L32-L38) using the [reference size](../../../app/spec.gd#L78-L81). The patched timeline treats each exact FOV change as a reset. [0011](../../../tools/graphics/metalfx/patches/0011-metalfx-presentation-adapter.patch#L82-L91) also cancels the previous source.

For a synthetic 1.5 m span, use 600 distances from 100 to 299.67 m at 20 m/s and 60 frames/s, then reverse them. Feed the resulting float vertical FOV directly to the extracted timeline. Hold near, far and aspect constant. Start a new timeline per track.

| Track | Resets including initialization | Longest unchanged epoch | Can reach five encodes on projection continuity alone? |
| --- | ---: | ---: | --- |
| Fixed 50° | 1 | 600 | Yes |
| Approaching | 600 | 1 | No |
| Receding | 600 | 1 | No |

This isolates one reason for starvation even with perfect opaque inputs. It does not exercise Camera3D projection reconstruction, actual vehicle span, camera damping, temporal motion quality or the runtime GPU. Instrument final renderer projections in a normal flight before changing reset semantics.

### How to reproduce

Use a clean temporary workspace. Follow the [engine intake](../../../tools/graphics/metalfx/README.md) with [Godot 4.8-beta2](https://github.com/godotengine/godot/tree/cafc17a192acf67903910a68aeb3c076c0907a4b). For this portable replication apply the [patches](../../../tools/graphics/metalfx/README.md#L24-L50) 0001–0019 followed by 0021, 0024, 0025 and 0026 in that order. Use the prepared tree if the helper already applied these patches. For a manual reproduction on pristine sources, run `git apply --whitespace=error` from the source root with each absolute patch path exactly once. Omit 0020 diagnostics, the separate offscreen alpha bypass, the 0027 RT view and the reduced RT branch. This test only needs the affected source subset. Successful application of 23 patches to that subset says nothing about a complete engine build or release packaging.

On Linux x86-64 with GCC 14.2, the probe exercised **142,505** independently initialized interval cases, five extra boundary/proof checks and three 600-sample projection tracks. Both the optimized run and a second build with `-O1 -fsanitize=undefined -fno-sanitize-recover=all` produced the results above. It uses the real scheduler header and extracts the original timeline struct verbatim. The only stand-in for a Godot call is `Math::is_finite` implemented with `std::isfinite`. Synthetic identity tokens and proof values stand in for GPU objects. Assertions must remain enabled.

Set `GODOT_SOURCE` to the absolute prepared source root and `REPORT` to this Markdown file. Run in empty scratch space.

```sh
: "${GODOT_SOURCE:?set the patched Godot root}" "${REPORT:?set the absolute report path}"
sed -n '/^```cpp$/,/^```$/p' "$REPORT" | sed '1d;$d' > fg_input.cpp
set -eu
sed -n '/^struct MFXFrameTimeline {/,/^};/p' "$GODOT_SOURCE/servers/rendering/renderer_rd/effects/metal_fx.h" > timeline.inc
test -s timeline.inc
c++ -std=c++17 -O2 -Wall -Wextra -Werror -pthread -I"$GODOT_SOURCE" fg_input.cpp -o fg_input
./fg_input
```

Expected SHA-256 values are `0a285e70dfab42dda563a01fabce76a5573c96a1178acee5f1af827ded5958ac` for the scheduler header, `7c97db0c857045781b5c1bc72e653b2d2d702b01fb12badd1d0179014e3e274d` for the extracted timeline and `63e9d618b2865d62670e84943f77b7ec3443b34ff7a5b2c098efff5c02dc62dd` for the following LF-terminated probe.

<details>
<summary>Portable C++ probe used for the two experiments</summary>

```cpp
#include "drivers/metal/openrc_mfx_present_state.h"
#include <algorithm>
#include <cassert>
#include <iostream>
namespace Math { inline bool is_finite(float x) { return std::isfinite(x); } }
#include "timeline.inc"
using namespace OpenRCMetalPresent;

bool pair_at(int hz, int us, unsigned warm = 5, int completed = 1, bool cancel = false) {
    Scheduler s;
    Retired r;
    int pixels[3] = {};
    const double p = 1.0 / hz;
    Job a;
    a.generation = s.current_generation();
    a.frame = 1;
    a.reserved_at = 0.995;
    a.fallback = &pixels[0];
    a.output_lease = std::make_shared<int>(1);
    assert(s.submit(a, 0.996, r));
    auto first = s.choose(0.997, 0.999, 1.0, p, true, r);
    assert(first.kind == Kind::REAL && s.commit(first, 0.998, r));
    r.clear();
    MFXFrameTimeline tl;
    tl.commit(1, 1000000, 50, 0.1f, 21000, 1.6f);
    auto d = tl.decide(2, 1000000 + us, false, 50, 0.1f, 21000, 1.6f);
    assert(!d.reset);
    const double t = 1.0 + 2 * p, dt = d.delta;
    Job b;
    b.generation = s.current_generation();
    b.frame = 2;
    b.epoch = 1;
    b.serial = 2;
    b.fallback = &pixels[0];
    b.generated = &pixels[1];
    b.paired_real = &pixels[2];
    b.output_lease = std::make_shared<int>(2);
    b.proof = std::make_shared<Proof>(1, 2, 1, 2);
    b.proof->warm_count = warm;
    b.proof->encode_result = 1;
    b.proof->sdk_completion = completed;
    b.real_interval = dt;
    b.reserved_at = t - 0.006;
    b.generated_deadline = b.reserved_at + std::min(0.1, std::max(0.01, dt));
    b.real_deadline = b.reserved_at + std::min(0.2, std::max(0.025, dt * 2));
    assert(s.submit(b, t - 0.005, r));
    auto c = s.choose(t - 0.003, t - 0.001, t, p, true, r);
    auto v = s.decision_trace();
    assert(v.deadlines_ready && v.proof_ready == (warm >= 5 && completed == 1));
    assert((c.kind == Kind::GENERATED) == (v.cadence_ready && v.proof_ready));
    if (cancel) {
        assert(c.kind == Kind::GENERATED);
        c.proof->request_cancel();
        assert(!s.commit(c, t - 0.002, r));
        return false;
    }
    assert(s.commit(c, t - 0.002, r));
    if (c.kind == Kind::REAL) { assert(c.texture == &pixels[0]); return false; }
    assert(c.texture == &pixels[1]);
    auto end = s.choose(t + p - 0.003, t + p - 0.001, t + p, p, true, r);
    assert(end.kind == Kind::REAL && end.texture == &pixels[2]);
    assert(s.commit(end, t + p - 0.002, r) && s.cadence_is_primed());
    return true;
}

int main() {
    for (int hz : {60, 90, 120, 144, 240}) {
        int lo = 0, hi = 0, count = 0;
        for (int us = 7500; us <= 36000; ++us) {
            if (!pair_at(hz, us)) continue;
            if (!lo) lo = us;
            hi = us;
            ++count;
        }
        assert(!count || count == hi - lo + 1);
        std::cout << hz << " Hz  " << lo << " .. " << hi << " us  " << count << '\n';
    }
    assert(!pair_at(120, 16666) && pair_at(120, 16667));
    assert(!pair_at(120, 16667, 4) && !pair_at(120, 16667, 5, 0));
    assert(!pair_at(120, 16667, 5, 1, true));
    for (int direction : {0, -1, 1}) {
        bool zoom = direction != 0;
        MFXFrameTimeline tl;
        int resets = 0, run = 0, longest = 0;
        for (int i = 0; i < 600; ++i) {
            const double range = 100 + 20.0 * (direction < 0 ? 599 - i : i) / 60;
            float f = zoom ? std::clamp(360 / std::acos(-1.0) *
                std::atan(1.5 * 1080 / (2 * range * 30)), 6.0, 50.0) : 50.0;
            const auto t = 1000000 + i * 1000000 / 60;
            auto d = tl.decide(i + 1, t, false, f, 0.1f, 21000, 1.6f);
            resets += d.reset;
            run = d.reset ? 1 : run + 1;
            longest = std::max(longest, run);
            tl.commit(i + 1, t, f, 0.1f, 21000, 1.6f);
        }
        std::cout << (direction < 0 ? "approach" : zoom ? "recede" : "fixed") << " resets " << resets
                  << " longest " << longest << '\n';
        assert(resets == (zoom ? 600 : 1) && longest == (zoom ? 1 : 600));
    }
}
```

</details>

## Cost model to test on hardware

The [presentation allocation](../../../tools/graphics/metalfx/patches/0008-metal-paired-presentation.patch#L905-L929), [two captures and one output](../../../tools/graphics/metalfx/patches/0004-metalfx-frame-inputs.patch#L439-L446) and [composition slots](../../../tools/graphics/metalfx/patches/0009-metalfx-frame-composition.patch#L424-L454) give the following packed-image model. Assume all slots live, four-byte SDR composition targets, no aliases or padding, a single layer and no mipmaps. Compute MiB as width × height × bytes per output pixel / 1,048,576.

| Set | Bytes per pixel across the set | 1920×1080 | 2560×1600 | 3840×2160 |
| --- | ---: | ---: | ---: | ---: |
| Four conversion slots × three BGRA8 images | 48 | 94.92 | 187.50 | 379.69 |
| Three RGBA16F images | 24 | 47.46 | 93.75 | 189.84 |
| Two slots × two assumed RGBA8 targets | 16 | 31.64 | 62.50 | 126.56 |
| **Modeled payload** | **88** | **174.02** | **343.75** | **696.09** |

The conversion allocation can occur even on the real-only display-link route. The sums exclude SDK histories, render targets already present, the drawable pool, driver cost and retiring slots during resize. Capture actual formats, alias groups, heap alignment, high-water bytes and pressure before inferring memory impact. No measured allocation saving or FPS gain is claimed.
