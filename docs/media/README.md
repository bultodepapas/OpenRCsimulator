# Presentation media

## README gallery

The [root README](../../README.md) uses three of these four unedited 1280×720 PNGs (Home, Chase and Controls) from the [v0.6.14 visual capture run](https://github.com/bultodepapas/OpenRCsimulator/actions/runs/50562848350) at `c69691162`. The screenshots come from the tagged source running in CI. The runway and chase views show the same scripted Ugly Stick takeoff at 0 and 10 seconds in Godot 4.8 beta2 with llvmpipe. Home and Controls are separate interface captures. The originals in `captures-app` matched their scenario and UI SHA-256 records.

| View | Source frame | SHA-256 prefix |
| --- | --- | --- |
| [Runway](v0614-runway.png) | `closeup/t000.0.png` | `d98d3ed79d87ce5a` |
| [Home](v0614-home.png) | `ui-home-en.png` | `0236be1d90f5b7d1` |
| [Chase](v0614-chase.png) | `chase/t010.0.png` | `49a72a9f50da035d` |
| [Controls](v0614-controls.png) | `ui-hint-en.png` | `d95c7ab5ec241aa5` |

### Clips for v0.9.0

Made on 2026-12-30 from the Linux package that CI built at `cd422e574`. The v0.9.0 tag has the same game files; it only changes the time limits in `app/test.sh`. Godot 4.8 beta2 ran the package with the Compatibility renderer on a software driver (Mesa llvmpipe) at 1280×720, with Scene detail Extreme, Aircraft detail Full, Skin quality High, Ground and Shadows Ultra and Photographic daylight. The sky is fair-weather cumulus.

A script gave stick inputs to the running simulator at 30 frames per simulated second and placed its own camera, with the interface hidden. The airplanes flew on the GDScript reference physics. The clips play at simulated speed, and the last 8 frames fade into the first 8 so that they loop. The smaller clips were scaled to 800×450, and the Névé clip to 640×360. There are no color or content edits. The clips show appearance only: they are not evidence of flight accuracy or frame rate.

| Clip | View | SHA-256 prefix |
| --- | --- | --- |
| [play-manta-lake.webp](play-manta-lake.webp) | Manta 720 Nitro turning on the Club lake, low sun behind; 17:36 | `6d3990dc603bf16d` |
| [play-heron-takeoff.webp](play-heron-takeoff.webp) | Heron 110 G30 taking off from the Club lake; default daylight | `ebc4d5b9d8ecca51` |
| [play-manta-buoy.webp](play-manta-buoy.webp) | Manta 720 Nitro from behind, passing the buoys; 17:44 | `9bb644ef32e57588` |
| [play-a10-turn.webp](play-a10-turn.webp) | A-10 Thunderbolt II, wheels up, in a steep turn over Club field; 17:36 | `d14f881e17dc3899` |
| [play-impulso-rolls.webp](play-impulso-rolls.webp) | Impulso XL rolling over Club field; 17:20 | `1bda9dff2668e895` |
| [play-neve-spin.webp](play-neve-spin.webp) | Névé 360 Trail turning on the spot, then driving off; 17:20 | `ec03cf8d568ddf59` |

### High-detail flight gallery

Captured on 2026-12-22 on native Windows with an RTX 3090, from source `7ddc5a357` and Godot 4.8 beta2. The capture copy set the renderer to Forward+. Window 2560×1440, render scale 1.5, MSAA 8×, with Scene detail Extreme, Aircraft detail Full, Skin quality High, Ground and Shadows Ultra, Photographic daylight and High lens effects.

Scripted stick inputs flew each model in the running simulator. The flight was paused for each picture, with an orbit camera and the interface hidden. The stills were scaled to 1920×1080 and saved as WebP, with no color or content edits. These pictures show appearance only: they are not evidence of flight accuracy or frame rate.

| Image | View | SHA-256 prefix |
| --- | --- | --- |
| [flight-roll-kyoto.webp](flight-roll-kyoto.webp) | Extra 300 EP, Radiolink T16D livery, rolling over Kyoto · Pontocho; golden hour | `039e440d39067d41` |
| [skins-mega-stick.webp](skins-mega-stick.webp) | Mega Stick, seven finishes in one pose over Club field | `aa6e382e23a3458a` |
| [flight-extra-300-ep-kyoto.webp](flight-extra-300-ep-kyoto.webp) | Extra 300 EP, Radiolink T16D livery, Kyoto · Pontocho; sunset | `12cf8ca0706639a2` |
| [flight-p51-golden-hour.webp](flight-p51-golden-hour.webp) | P-51D Mustang, Club field; golden hour | `0911e314e04c75fb` |
| [flight-corsair-golden-hour.webp](flight-corsair-golden-hour.webp) | F4U Corsair, Club field; golden hour | `436835f589b23d24` |
| [flight-mega-stick-blue-hour.webp](flight-mega-stick-blue-hour.webp) | Mega Stick, Stik Rubí y Cromo; blue hour | `98e55cf7ee0a240a` |
| [flight-big-gasser-storm.webp](flight-big-gasser-storm.webp) | Big Gasser 123, DIAMOND; electrical storm | `2dede2e2fa3e6721` |
| [flight-twin-porter-club-field.webp](flight-twin-porter-club-field.webp) | Twin Porter RC, Noche de Marfil; golden hour | `7836a3e3b7ca5051` |
| [flight-moonrunner-club-field.webp](flight-moonrunner-club-field.webp) | MoonRunner X99; golden hour | `0ff2184617568ace` |
| [flight-extra-300s-knife-edge.webp](flight-extra-300s-knife-edge.webp) | Extra 300S .60, Jumper RC T15; golden hour | `e62da0c0dd00d470` |
| [flight-ugly-stick-sunset.webp](flight-ugly-stick-sunset.webp) | Ugly Stick, Honeybee covering; golden hour | `685c50441d95297b` |
| [flight-night-lights.webp](flight-night-lights.webp) | Extra 300S .60 with its light strips on; night | `3ee5f5d1b2869263` |

- **Roll animation.** 96 frames, one every 8 physics ticks (30 frames per second of simulated time), at 1280×720. The last 8 frames fade into the first 8 so that it loops.
- **Skins animation.** Seven paused flights in the same pose, cropped to the aircraft, with short cross-fades between them. The background moves slightly because each finish was flown separately.
- **Liveries.** The partner liveries shown are recorded in [brand permissions](../../site/BRANDS.md). The FAUXRARI and JETI finishes were left out because no permission is recorded there.

### Earlier captures

The original gallery contains **16 images captured on 2026-10-28 and 2026-10-29 (local time) at 1920×1080**: ten model views and six application screenshots. All use native Windows Godot 4.8-beta1, Compatibility/OpenGL and an NVIDIA GeForce RTX 3090. The application's 3D render scale was 1.0. The images are unedited PNGs, copied directly from the capture output.

[readme-captures.json](readme-captures.json) records image hashes, model identities, capture-tool hashes and the studio source state. [readme-gameplay.json](readme-gameplay.json) records application capture times and camera settings; per-image session details override the original session details when present. The receipts identify development captures from separate sessions, not a pristine release build. They do not establish physics accuracy or hardware-performance qualification.

| Application view | Capture |
| --- | --- |
| Home: MoonRunner X99 selected, Club field, Day | [ui-home-moonrunner-x99.png](ui-home-moonrunner-x99.png) |
| Workshop: stock Stik appearance | [ui-workshop-appearance.png](ui-workshop-appearance.png) |
| Workshop: stock Stik flight setup | [ui-workshop-setup.png](ui-workshop-setup.png) |
| MoonRunner X99 airborne over Club field | [flight-moonrunner-x99.png](flight-moonrunner-x99.png) |
| Club field overview | [landscape-club-field.png](landscape-club-field.png) |
| Green paradise overview | [landscape-green-paradise.png](landscape-green-paradise.png) |

The MoonRunner X99 image comes from a simulated flight, paused at tick 4667 (19.4458 s) with the close-up camera and HUD hidden. The landscape pair uses the same elevated camera position and angles; these are scenery overviews, not pilot-eye views. Home and Workshop are interface captures. The debug sessions used isolated profiles and exited without a crash or leaked objects.

Supporter marks retain their original sources and acknowledgment scopes in [BRANDS.md](../../site/BRANDS.md). Aircraft asset terms remain in [aircraft licensing](../AIRCRAFT-LICENSING.md); a screenshot is not a license determination.

## Aircraft stills

Production builders supply the current geometry and materials. A separate studio camera fits each model with a 12% image margin, neutral lights and a dark background. These views do not depict flown maneuvers.

| Model | Current studio view |
| --- | --- |
| Jensen Das Ugly Stik 60 | [View](studio-jensen-das-ugly-stik-60.png) |
| Great Planes Extra 300S .60 | [View](studio-gp-extra-300s-60.png) |
| P-51D Mustang 1/4 | [View](studio-p51d-mustang-120.png) |
| F4U-1D Corsair 1/4.5 | [View](studio-f4u-corsair-250.png) |
| Vantage Jet | [View](studio-sebart-avanti-s-a200-p100rx.png) |
| Turbo Lumber Evolution | [View](studio-turbo-lumber-evolution.png) |
| MoonRunner X99 | [View](studio-moonrunner-x99.png) |
| X-Cell research trainer, HX-700 visual surrogate | [View](studio-xcell-60-research.png) |
| Bisonte MT8 | [View](studio-mt8-bisonte.png) |
| MONSTER CAR 2 | [View](studio-monster-car-2.png) |

All 13 playable catalog/ground configurations were rendered and inspected. The README retains one view per airframe or vehicle; the three additional glow Stik configurations share its visual family, so their redundant images stay outside Git. All ten retained model views were checked for clipping and missing geometry.

## Reproduce

Use the pinned engine and imported assets. Coordinate rendered processes and imports with other work in the same checkout. Keep raw attempts under ignored `tmp/`; retain only images used by the README.

From the repository root in PowerShell:

```powershell
$ReadmeGodot = (Resolve-Path '.tools/Godot_v4.8-beta1_win64_console.exe').Path
$ReadmeOutput = Join-Path (Get-Location) 'tmp/readme-studio-new'
python tools/godot/run_checked.py --label readme-studio --timeout 1200 --require-text 'README_RENDER_OK' -- $ReadmeGodot --path app --rendering-method gl_compatibility --rendering-driver opengl3 --audio-driver Dummy --script (Resolve-Path 'tools/readme/capture_aircraft.gd').Path -- "--out-dir=$ReadmeOutput" --stills-only
```

The output directory must be fresh and empty. By default the helper follows `Catalog.flyable_ids()`, then adds both trucks. Use repeated or comma-separated `--aircraft=ID` arguments to select the views needed for publication or retry a model. Omitting `--stills-only` also captures 72 orbit frames per vehicle; this is an optional studio animation.

For application screenshots use the [debug bridge](../../tools/debug/README.md), with its isolated profile and explicit session port:

```powershell
$env:OPENRC_GODOT = $ReadmeGodot
python tools/debug/debugctl.py launch --resolution 1920x1080 --port 47880
$env:OPENRC_DEBUG_BRIDGE = '47880'
python tools/debug/debugctl.py window
python tools/debug/debugctl.py eval 'expr=tree.root.scaling_3d_scale'
python tools/debug/debugctl.py screenshot format=png path=C:/DEVELOPMENT/OpenRCsimulator/tmp/readme-home-new.png
```

Use the returned port if launch selected another. Wait for the intended scene/model to finish loading. Require a 1920×1080 viewport and screenshot response; omit `max_width` to avoid downscaling. Drive Home, Workshop and flight through the bridge and inspect every image. An attached controller can trigger a recovery pause: select Keyboard in the isolated profile or satisfy the controller's arming flow before flight capture. Stop only the session you launched.

For the matching landscape overview, after entering a flight and hiding overlays, set `flight._camera.set_meta('pilot_station', [-120.0, 0.0, 0.0])`, `flight._rig.look_height = 85.0` and `flight._rig.look = Vector2(10.0, -25.0)` through the bridge. Reapply after changing landscape. Record the actual engine, renderer, viewport, scale, active landscape, flight state and source context with each refresh.

Package the selected studio run and separately captured application images:

```powershell
python tools/readme/package_media.py $ReadmeOutput docs/media --image tmp/readme-home-new.png=ui-home-moonrunner-x99.png
```

Repeat `--image SOURCE=NAME` for other screenshots. The packager preserves PNG bytes, verifies capture hashes and dimensions, and writes `studio-<catalog-id>.png` plus `readme-captures.json`. Supplied screenshots do not inherit studio-session provenance; update their separate `readme-gameplay.json` receipt. Selective runs retain separate studio sessions. If animation frames exist, the new GIF is `aircraft-tour-current.gif`; the historical GIF and manifest remain unchanged. Pillow is provided by the existing [visual environment](../../app/tests/visual-env.sh).

## Historical media

The original [manifest.json](manifest.json), eight 960×540 stills and [aircraft-tour.gif](aircraft-tour.gif) retain their 2026-10-16 provenance: source `404bb1bfd225f25159a03d60dfebdf89622936e6`, native Windows Godot 4.7.2, Compatibility/OpenGL, RTX 3090. The tour has 576 frames at 800×450, 60 ms per frame, 34.56 s total, with 64-color undithered frames. It predates the Corsair and MoonRunner X99. [flight.png](flight.png) and [flight.json](flight.json) retain the earlier Stik flight capture. These files are no longer used by the root README.

Earlier UI and landscape evidence stays with [UI-33](../research/menu-investigations/UI-33/README.md), [AE-24](../research/aircraft-editor/AE-24/README.md), [AE-12/13](../research/aircraft-editor/AE-12-13/README.md) and [L21–L24](../research/landscape-upgrade/L21-24/README.md). Website partner/support-strip captures remain in [site/](site/), with verification in the [website guide](../../site/README.md#web-06--manufacturer-acknowledgments-2026-10-17).
