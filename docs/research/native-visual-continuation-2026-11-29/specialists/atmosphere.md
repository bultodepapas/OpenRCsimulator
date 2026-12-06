# Atmosphere, weather and shutter effects

Role 7 reviewed `1d93f9075`, including main's flowing twilight changes at `243c635d2`. These two findings have source and scalar evidence. Rendered magnitude, target-device cost and pilot visibility are open. Run `python3 /path/to/atmosphere/witness.py` from the checkout to repeat the controlled measurements.

## Mixed-source twilight at the field horizon

**The sky and ground fog use different directional colors when both the Sun and Moon contribute a horizon glow.** SkyState computes both sources, orders them by luminance and retains the weaker one above a relative floor of 0.0001 (`app/render/world/sky_state.gd:263–291,307–322,384–391`). The sky evaluates both profiles (`app/render/sky.gdshader:83–94,183–185,199–201`). Ground evaluates only the dominant one and approaches full fog at its rim (`app/render/ground.gdshader:254–262,382–386`, `app/spec.gd:26–27,39–48`). Ridge, countryside, lake bank and water likewise use one. The Atmosphere single and batched material uploads provide the dominant lobe (`app/render/atmosphere.gd:604–647`), while the sky separately receives both (`825–860`). Main's batch preserves the existing behavior. Water retains the stepped probe cadence during flowing twilight (`app/render/world/world.gd:1305–1326`).

With opposed horizontal east/west directions, the sky's lobe toward the secondary source exceeds the ground term by the full secondary amplitude. The stock table gives the following linear luminances for a controlled unit-flux full moon and reference haze without eclipse. These are lobe contributions before exposure and tonemapping. They do not represent measured pixels.

| Apparent Sun / Moon elevation | Dominant lobe Y | Secondary lobe Y missing from ground |
| --- | ---: | ---: |
| −14° / +14° | 2.63404e−6, Sun | 2.10364e−6, Moon |
| −14.5° / +14.5° | 2.00943e−6, Moon | 7.07614e−7, Sun |
| +45° / −14° | 8.88256e−2, Sun | 0 |

**First experiment.** Capture the stock reference-field Harvest evening from `app/tests/test_world_moon_light.gd:15–20,34–43,62–88` on 2026-09-26, 19:00–22:00 local. Record both lobes and choose two nearly balanced states across the dominant-source handover. Capture the same 1080p pilot view toward each source and an orthogonal control on Compatibility and Forward+. Include a flat outer rim and a backed ridge, identical exposure within each baseline/candidate pair, identical camera/seed/tick and masks for stars, discs and field lights. Compare the exact-horizontal linear directional targets as well as the adjacent image samples. The candidate should reproduce the sky's lobe term at the fully fogged rim while retaining finite-distance attenuation, the sky's elevation gradient and existing daytime/moon-off results. Determine which components cause any remaining contrast. The separate sky aureoles, sky gradient, exposure, finite terrain silhouette angle and surface radiance are material controls. While the second lobe is active a candidate can add a uniform branch, angular shader work and host uniform writes. Compare warmed CPU refresh, frame times and pass timings. Keep water on its intended update cadence. Physical aerial perspective integrates scattering over the segment before each surface. [Hillaire, EGSR 2020, §§3 and 5](https://sebh.github.io/publications/egsr2020.pdf) · [Bruneton's finite-point radiance reference](https://ebruneton.github.io/precomputed_atmospheric_scattering/atmosphere/functions.glsl.html)

## Tail rotor shutter at one complete revolution

The fragment shader adds two complete traversals when a two-LED rotor describes one revolution. An infinitesimal additional resolved sweep paints full-height stationary spots at both end phases. The shader returns a spot for any remainder up to twice its angular edge (`app/render/rotor/heli_night_rotor.gdshader:33–47`), while the zero remainder contributes exactly zero (`83–95`). The active all-lights helicopter path provides shaft speed and phase (`app/helicopter_main.gd:362–389,523`, `app/render/rotor/heli_night_lights.gd:86–92,133–145`), and the material uses a 1/60 s shutter (`app/render/rotor/heli_night_rotor.gd:62–75`). The HX-700's 2,100 rpm main design speed and 4.9230771 ratio place the first two boundaries within the configured tail speed range.

| Binary32 absolute shaft speed (rad/s) | Residual sweep (rad) | End-phase coverage before gain/cap |
| ---: | ---: | ---: |
| 376.991119385 | 0 | 2 |
| 376.991149902 | 4.76837158e−7 | 3 |

For either sign of rotation, a box shutter averaging a bounded two-emitter footprint in [0,2] can change by at most 2 epsilon / (sweep + epsilon), or about 1.52e−7 of a single-emitter unit for this pair. This is a normalized physical integral. The raw shader coverage precedes the temporal and screen-area gain, the display cap, raster coverage and pixel filtering. These can conceal or reduce the change. [Pharr, Jakob and Humphreys, camera time sampling](https://pbr-book.org/4ed/Cameras_and_Film/Camera_Interface)

A candidate could integrate the existing finite angular emitter profile across the signed shutter interval using a periodic antiderivative. Compare against dense shutter quadrature before selecting a formula. Hold the actual tail annulus at a fixed phase and unsaturated gain/exposure. Test both directions, upper and lower rotor sides, several phase-to-pixel offsets, zero, 3,600 and 7,200 tail rpm and both adjacent float32 values and practical offsets of ±0.5 and ±5 rpm. Check the low-span threshold, both sides of each whole turn, pilot viewing distance and the cost of any added fragment arithmetic. The existing CPU test helper saturates to 1 after a full turn, so it cannot detect this fragment discontinuity (`app/render/rotor/heli_night_rotor.gd:211–236`).

## Cloud and rain research

The native sky already composites height-ordered weather decks and limits its three-sample relief to qualifying background fragments (`app/render/sky.gdshader:215–281,284–314`, `app/render/cloud_relief.gdshaderinc:5–25`). Guerrilla's production presentation describes the extra lighting, weather integration and target-specific optimization required for volumetric clouds. Garg and Nayar's measured streak appearances establish dependencies on viewing direction, illumination and drop oscillation. Those sources support future visual comparisons. They supply no timing evidence for replacing OpenRC's cloud or rain representation. The twilight horizon pair is the highest-value immediate experiment in this review. [Schneider, Nubis SIGGRAPH course](https://advances.realtimerendering.com/s2017/) · [Garg and Nayar, rain rendering pipeline](https://www.cs.columbia.edu/CAVE/databases/rain_streak_db/rain_database.html)
