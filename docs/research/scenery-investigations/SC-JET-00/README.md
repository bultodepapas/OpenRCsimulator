# SC-JET-00 · Will a high jet fit in the Club sky?

[Implementation plan](../../../plans/ambient-airliner.md) · [C++17 study](../../../../research/scenery/airliner/AirlinerLab.cpp) · [Interactive study](../../../../research/scenery/airliner/Airliner-Study.html) · [Balloon experiments](../SC-BAL-00/README.md)

Reviewed against [OpenRC c90b481](https://github.com/bultodepapas/OpenRCsimulator/tree/c90b4813d45373e7d04a2f52046f0fe35b1cf72a). The tests cover scheduling, double-precision perspective and simplified advection. The branch contains no runtime jet. All graphics budgets are targets.

The [joint review](../SC-SKY-00/README.md) supersedes the radial proxy recommendation. The radial results below remain reproducible comparison cases.

## Reproduce from the repository root

```sh
set -eu
out=$(mktemp -d)
src=research/scenery/airliner/AirlinerLab.cpp
g++ -std=c++17 -O2 -ffp-contract=off -Wall -Wextra -Werror -pedantic "$src" -o "$out/jet"
"$out/jet" > "$out/reference"
cat "$out/reference"
g++ -std=c++17 -O1 -g -ffp-contract=off -Wall -Wextra -Werror -pedantic \
    -no-pie -fsanitize=address,undefined -fno-omit-frame-pointer \
    -fno-sanitize-recover=all "$src" -o "$out/check"
ASAN_OPTIONS=detect_leaks=0 "$out/check" > "$out/checked"
cmp "$out/reference" "$out/checked"
```

Observed on Linux x86-64 with GCC 14.2. Both runs passed and stdout matched. Leak detection was disabled. Use tolerances for floating-point comparisons across other platforms.

## What changed after testing

**The far plane loses an entire class of passes.** The [fixed north view](../../../../app/scenery/postcards.gd) has pitch `p = atan2(6.3,300)`. For a center at fixed height `h` above the eye, camera-space vertical coordinate `y` and depth `z` satisfy `h = y*cos(p) + z*sin(p)`. At the top of a 50° frame, `y = z*tan(25°)`. Substituting 10,666.3 m gives `z_min = 21,893.052 m`. This exceeds the [21,000 m limit](../../../../app/spec.gd). This argument applies to this particular eye and pitch.

For an eastbound center 24 km north in calm air, the fixed camera places the jet at pixel (960, 54.189) and depth 24,218.653 m. Radial compression to 18 km changes depth to 16,598.557 m. The center has 173.452 seconds in the angular frame. This is a good test of a very thin line near the top edge. The centered lens in the plan measures a different projection.

**Preserving position can still break trail age.** Take two vertices with original clip w of 12 and 36 km, compression factors 1 and 0.5, and ages 0 and 90 s. At equal screen weights the expected age is 22.5 s. Ordinary perspective interpolation using compressed w returns 36 s. Interpolating both scaled age and scale, then dividing, gives 22.5 s. This synthetic stress case checks the formula. In a second test, adjacent stations on the 9 km pass straddle the 18 km boundary. The uncorrected midpoint bias drops to 0.003564 s. Both corrected cases match the double reference within 10⁻¹¹ s. Actual shader precision, near-plane clipping and depth order need captures.

**Random headings hid one-way traffic.** With a positive closest offset on every route, `north*east_speed - east*north_speed` always has the same sign. The independent audit prompted a separate sign draw. The table reports the corrected run.

| Test with seeds 0–127 and slots 1–144, wind 12 m/s toward the south | Result |
| --- | ---: |
| Complete reservations examined | 18,432 |
| Clockwise / reverse | 9,229 / 9,203 |
| Distant offsets | 12,932 |
| Clear / short / broken / continuous | 7,301 / 3,769 / 4,587 / 2,775 |
| Extreme intervals between centers | 480 / 720 s |
| Positive-duration center intersections ignoring far depth | 9,692 |
| Intersections during body opacity above 0.5 | 9,483 |
| Intersections found at 1 Hz / entirely beyond far plane | 9,680 / 9,680 |
| Clockwise / reverse among those samples' passes | 4,802 / 4,878 |
| Maximum sampled displacement after projection, doubles | 5.08 × 10⁻¹³ px |

For a straight trajectory each side of a fixed frustum yields a linear time inequality. Intersect them with the pass window. This found 12 brief crossings missed by sampling once per second. These are opportunities for a center to enter the frame. Terrain, clouds, contrast, body extent and player gaze affect sightings. A separate startup test found 68 of 128 seeds already inside a reservation at time zero.

The executable also checks 10,000 tick queries against a history scan, including the 1,024 s clock boundary. It tests signed wind drift, the first wingspan of clear air, short expiry, a gap tied to emission time, old ice after exit and invalid winds. Its clock fixture uses 240 Hz.

## Independent design review and disposition

A fresh-context Astra 6.3 review challenged the written proposal and the two studies. Four findings changed the deliverable.

| Finding | Response and evidence still needed |
| --- | --- |
| A 0.31 px strip can pass between samples | Expand the raster footprint and integrate true coverage once. Still requires an in-engine AA-off pan |
| The original interpolation test overstated ordinary errors | Added the adjacent-station case above. Retain the homogeneous correction |
| A 360p lens picked a different silhouette than a 1080p lens | Render both canvases at 1080p, blend the detail transition, attenuate the distant mark by projected size and offer an 8× inspection crop |
| After departure, the surviving ice was outside the fixed frame | Added a lens that follows a specific emission and an expiry assertion. The independent jet and trail culling test remains a runtime gate |

## Inspect the illustration

Download the HTML and open locally. Pause or seek to +38 s. Try **Broken trail**, **Long** and **Clear air** without moving the camera. For the scale check choose still air, distant view and **Closest approach**. The readouts should give 26.26 km and 1.66 px, with 14.7 px at the narrow lens. The lens readout is normalized to 1080p.

To check the ice after the jet disappears, choose **Broken trail**, **12 m/s south** and **Follow ice from +132 s**. At +192 s, the jet has left, but this parcel is 60 seconds old and has drifted 720 m south. Scrub to +222 s to see the tracked parcel expire. Other, younger sections can still be present outside the crop.

The drawing uses two fixed east–west tracks and 400 diagnostic line samples. It illustrates wind and projection without a scheduler, cloud masking or game renderer. A local canvas harness exercised 648 combinations of three views, four profiles, three winds, two directions and nine times for finite readouts. It also checked playback, the centered distant values, lens controls, drift and expiry. The C++ test above is the reproducible numerical reference.

## External evidence and design limits

| Reference | Design decision |
| --- | --- |
| [EUROCONTROL aircraft database](https://learningzone.eurocontrol.int/Ilp/Customs/ATCPFDB/details.aspx?ICAO=A320) | Use indicative A320 dimensions and 450 kt cruise speed as scale references. Create original artwork |
| [FAA overview](https://www.faa.gov/contrails) | Contrails are ice crystals. Upper-air conditions vary along a route. Give a dry segment a stable location and avoid inferring it from ground humidity |
| [Aircraft Contrails Factsheet, figure 1](https://www.faa.gov/sites/faa.gov/files/regulations_policies/policy_guidance/envir_policy/contrails.pdf#page=2) | Use roughly a wingspan of separation for an initial visual cue. The chosen gap and lifetimes are adjustable |
| [Schumann, 2012, CoCiP](https://gmd.copernicus.org/articles/5/543/2012/gmd-5-543-2012.html) | Carry earlier plume segments with the air. This study assumes one constant wind and omits atmospheric microphysics and shear |
| [Godot 4.8 sky shader documentation](https://docs.godotengine.org/en/4.8/tutorials/shaders/shader_reference/sky_shader.html) | Changing sky uniforms can trigger radiance updates. Keep traffic in small spatial draws and profile on the pinned build |
