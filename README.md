# OpenRC Simulator

**Experimental PC VR · Portable Hangar 03** · [Windows x64](https://github.com/bultodepapas/OpenRCsimulator/releases/download/xr-hangar-03/OpenRC-VR-Hangar-03-Windows-x64.zip) · [Linux x86-64](https://github.com/bultodepapas/OpenRCsimulator/releases/download/xr-hangar-03/OpenRC-VR-Hangar-03-Linux-x86_64.zip) · [First steps and controls](docs/plans/virtual-reality.md#what-is-ready-for-volunteers)

Extract one ZIP. Open `Start OpenRC VR.cmd` on Windows or run `sh start-vr.sh` on Linux. Highly experimental. Headset behavior is unverified.

**Your RC club, on your computer.** Roll an aerobat over the runway, race a boat across the lake, lift a floatplane off the water, chase gates with an FPV quad or go bashing with a monster truck. It’s free, with [open-source code](#license), for Windows, Linux and macOS. Play with a keyboard, a gamepad or your own transmitter.

[![Animation: the Manta 720 race boat turns across the Club lake with the low sun shining on the water behind it](docs/media/play-manta-lake.webp)](#download-and-fly)

*The Manta 720 Nitro at full throttle on the Club lake, just before sunset.*

**[Download and play](#download-and-fly)** · [Your first flight](#your-first-flight) · [What to try](#what-to-try-next) · [Aircraft](#aircraft) · [Boats, cars and FPV](#more-to-drive-and-fly) · [Skins](#skins) · [Places and weather](#landscapes) · [Player guide](docs/FIRST-LAUNCH.md) · [Website](https://bultodepapas.github.io/OpenRCsimulator/?utm_source=github&utm_medium=referral&utm_campaign=readme&utm_content=hero)

## New in v0.9.0

| Take off from water | Race on the lake |
| --- | --- |
| ![Animation: the Heron 110 floatplane planes across the lake, lifts off and climbs over the bank](docs/media/play-heron-takeoff.webp) | ![Animation: chasing the Manta 720 race boat past the buoys at sunset, with three white wakes behind it](docs/media/play-manta-buoy.webp) |
| **Heron 110.** A 2.79 m floatplane with a gasoline, nitro or electric motor. Add power gently, wait for the floats to plane, then ease the stick back. | **Sprint 460 and Manta 720.** Find them in **Hangar → Boats**. **Space** arms, **W** is power, **A/D** steer and **T** starts a time trial. |
| **Bring out the big jet** | **Throw it around** |
| ![Animation: the A-10 Thunderbolt II banks hard over the field with its wheels up](docs/media/play-a10-turn.webp) | ![Animation: the red, white and blue Impulso XL rolls over Club field, showing its checkered underside](docs/media/play-impulso-rolls.webp) |
| **A-10 Thunderbolt II.** 2.78 m, two turbines and about 28 kg with full tanks. **G** pulls the wheels up and **F** moves the flaps. | **Impulso XL.** A 1.50 m electric 3D aerobat. Start on Normal rates, then switch to Full when you’re ready. |

**Spin on the spot.** The Névé 360 Trail has a motor for each track. Release the throttle and hold **A** or **D**.

![Animation: the red Névé 360 Trail spins in place on its two tracks and drives off across the grass](docs/media/play-neve-spin.webp)

[Everything new in this version](https://github.com/bultodepapas/OpenRCsimulator/blob/v0.9.0/docs/releases/v0.9.0.md)

## Download and fly

**v0.9.0 · Early alpha · About 1.5 GB per platform.** On Windows, choose Setup or the ZIP. If you use a ZIP, extract all of it, keep the files together and launch the simulator. You don’t need to install Godot.

| Platform | Download and launch |
| --- | --- |
| **Windows · x86_64** | [Download Setup](https://bultodepapas.github.io/OpenRCsimulator/en.html?download=windows-setup&release=v0.9.0&utm_source=github&utm_medium=referral&utm_campaign=readme&utm_content=download_windows_setup#download) · Install or update, with a Start menu shortcut.<br>[Download ZIP](https://bultodepapas.github.io/OpenRCsimulator/en.html?download=windows&release=v0.9.0&utm_source=github&utm_medium=referral&utm_campaign=readme&utm_content=download_windows#download) · Portable. Extract it and open `OpenRC Simulator.exe`. |
| **Linux · x86_64** | [Download ZIP](https://bultodepapas.github.io/OpenRCsimulator/en.html?download=linux&release=v0.9.0&utm_source=github&utm_medium=referral&utm_campaign=readme&utm_content=download_linux#download) · Run `openrc-simulator.x86_64`. |
| **macOS · Apple Silicon / Intel** | [Download ZIP](https://bultodepapas.github.io/OpenRCsimulator/en.html?download=macos&release=v0.9.0&utm_source=github&utm_medium=referral&utm_campaign=readme&utm_content=download_macos#download) · [Install the complete folder and open the app](docs/FIRST-LAUNCH.md#install-on-macos). |

[Direct downloads](https://github.com/bultodepapas/OpenRCsimulator/releases/tag/v0.9.0) · [First-launch help](docs/FIRST-LAUNCH.md) · [Latest release](https://github.com/bultodepapas/OpenRCsimulator/releases/latest)

This is an early alpha. The handling comes from estimates and published data, not from measured models. If you fly RC in real life, [tell us how your model compares](#help-shape-the-flight-model).

<details>
<summary>Checksums, platform permissions and updating from v4.0.2</summary>

Windows offers [Setup or a portable ZIP](docs/FIRST-LAUNCH.md#windows-setup-or-portable-zip) with the same game. Both are unsigned, and so are the other archives. The macOS app is ad-hoc signed and has not been notarized. See the first-launch guide for platform permissions.

[Checksums](https://github.com/bultodepapas/OpenRCsimulator/releases/download/v0.9.0/SHA256SUMS) · [Release manifest](https://github.com/bultodepapas/OpenRCsimulator/releases/download/v0.9.0/release-manifest.json) · [Linux ABI report](https://github.com/bultodepapas/OpenRCsimulator/releases/download/v0.9.0/linux-abi.json) · [Download checks and first launch](docs/FIRST-LAUNCH.md#1-download-and-check) · [Release notes](https://github.com/bultodepapas/OpenRCsimulator/blob/v0.9.0/docs/releases/v0.9.0.md)

If you use v4.0.2, download v0.9.0 manually. The in-app update notice follows semantic version ordering, and the earlier 4.x number was a mistake.

</details>

## Your first flight

1. On **Home**, select **Ugly Stick** and **Club field**. Choose **Start: in the air**, **Calm** and **Day**.
2. Check your controls, press **Fly**, then press **2** for the chase camera. Try a gentle turn and level the wings again.
3. Press **1** to fly from the ground, where a real RC pilot stands. **C** and **Shift+C** cycle the cameras, **Esc** pauses and **R** restarts.

| Pick your plane on Home | Follow it in chase view |
| --- | --- |
| ![Home with the Ugly Stick selected, calm daytime conditions and an airborne start](docs/media/v0614-home.png) | ![Chase camera behind the Ugly Stick climbing away from Club field](docs/media/v0614-chase.png) |

### Bring your transmitter

| Controls | Getting ready |
| --- | --- |
| **USB RC transmitter** | Connect in USB joystick mode with RF modules off. Select the radio profile and calibrate using the guide for your build. After saving calibration, move throttle away from low and back to low to arm. Transmitter rates and curves remain yours. |
| **Gamepad** | Mapped pads have a Mode 2 starting layout. Check the displayed bindings and remap buttons as needed. |
| **Keyboard** | **← / →** roll, **↓ / ↑** pitch, **A / D** steer the rudder and **W / S** adjust throttle. Press **↓** to pull back. |

[Radio setup for this release](https://github.com/bultodepapas/OpenRCsimulator/blob/v0.9.0/docs/FIRST-LAUNCH.md#radio-setup) covers calibration. [Controls, rates, trims and equipment](docs/FIRST-LAUNCH.md#3-fly). Controller compatibility depends on the device, firmware and operating system.

![The on-screen stick display, keyboard guide and wind indicator at Club field in low evening light](docs/media/v0614-controls.png)

*Watch the stick display at the bottom right to see your inputs. The wind indicator is at the top right.* [Screenshot details](docs/media/README.md#readme-gallery)

## What to try next

| If you like… | Try this |
| --- | --- |
| Touch-and-goes | Choose **Club field** and **Start: runway**. Fly a circuit and line up with the grass strip again. |
| Aerobatics | Take up the **Extra 300 EP** or the **Big Gasser 123**. Press **2** twice for a chase camera that banks with the airplane. |
| Warbirds | Stop the **F4U Corsair** on the ground and press **O** to fold or spread its wings. Spread and lock them before takeoff. |
| Water | Pick a boat in **Hangar → Boats**, or take off from the lake in the **Heron 110**. |
| Short takeoffs | Load the **Turbo Lumber**, press **F** for flaps and see how little runway you need. |
| Something different | Hand-launch the **MoonRunner X99** flying wing, or hang in a thermal with the **Soaring Trainer**. |
| Flying with friends | [Invite up to three friends](services/multiplayer/PLAY.md) to fly the Ugly Stik at Club field. |
| Racing against the clock | Pick the [ION R5](#fpv-racing-and-rc-blimp) and fly three laps through the gates. |
| Taking things apart | Select the **Mega Stick** and open **Explore This Model** for an exploded view of its parts. |
| Driving | [Take a monster truck](#more-to-drive-and-fly) around the dirt circuit, or spin the **Névé 360 Trail** on its tracks. |

> **What is in your download?** The pictures and lists below follow current development, which can run ahead of the published build. The [release notes](https://github.com/bultodepapas/OpenRCsimulator/releases/latest) describe each build.

## Aircraft

The **Ugly Stick** is the reference model, and every other aircraft is experimental. Names link to each model's guide, with its equipment and known limits.

| Aircraft | Size and power | Why fly it |
| --- | --- | --- |
| **[Ugly Stick](docs/UGLY-STIK-PLAN.md)** | 1.52 m · .61 glow | The classic sport model, and the best place to start |
| **[Ugly Stick Electric 6S](docs/UGLY-STIK-PLAN.md#stock-configurations)** | 1.52 m · 6S electric | The same airframe on a 4,000 mAh pack |
| **[Extra 300S .60](docs/EXTRA-300-PLAN.md)** | 1.63 m · .61 glow | An aerobatic taildragger that gets lighter as it burns fuel |
| **[Extra 300 EP](research/extra-300-electric/README.md)** | 1.03 m · 3S electric | A small, light balsa aerobat with working servo linkages |
| **[Impulso XL](assets/aircraft/impulso-xl/README.md)** | 1.50 m · 6S electric | A light 3D aerobat for hovers and harriers |
| **[Big Gasser 123](docs/plans/big-gasser.md)** | 2.64 m · 123 cc gasoline | Giant-scale aerobatics |
| **[Mega Stick](docs/plans/mega-stick.md)** | 2.06 m · 123 cc twin | Six wing layouts, including a biplane and a 3.07 m extended wing |
| **[P-51D Mustang 1/4](docs/P51-PLAN.md)** | 2.82 m · 120 cc gasoline | Flaps, retracts and warbird manners |
| **[F4U-1D Corsair 1/4.5](docs/F4U-PLAN.md)** | 2.78 m · Moki S250 radial | Folding wings, flaps, retracts, tailhook and 13 paint schemes |
| **[Vantage Jet](docs/AVANTI-S-PLAN.md)** | 2.00 m · JetCat P100-RX turbine | Turbine spool-up, flaps and retracts |
| **[A-10 Thunderbolt II](research/a10-thunderbolt/README.md)** | 2.78 m · two JetCat P100-RX turbines | A heavy scale jet with four flap panels, retracts and 8 L of fuel |
| **[Heron 110](docs/plans/floatplane.md#fly-the-prototype)** | 2.79 m · gasoline, nitro or electric | Takeoffs and landings on the Club lake |
| **[Turbo Lumber Evolution](docs/TIMBER-INTEGRATION-PLAN.md)** | 1.55 m · 4S electric | Short takeoffs and landings |
| **[Twin Porter RC](docs/plans/guaro3d-twin-porter.md)** | 1.60 m · 4S electric twin | Two propellers on a slim utility wing |
| **[MoonRunner X99](docs/X8-PLAN.md)** | 2.12 m · 6S electric pusher | A flying wing with elevons and a simulated hand launch |

[![Animation: a red and white Extra 300 EP rolls above the Kamo river in Kyoto with the low sun behind the city](docs/media/flight-roll-kyoto.webp)](#landscapes)

*Rolling the 1.03 m Extra 300 EP over the river in Kyoto · Pontocho.*

| | |
| --- | --- |
| ![P-51D Mustang banking against a golden-hour sun](docs/media/flight-p51-golden-hour.webp)<br>**P-51D Mustang**, 2.82 m and 120 cc, at golden hour | ![Big Gasser 123 with a faceted diamond finish under dark storm clouds](docs/media/flight-big-gasser-storm.webp)<br>**Big Gasser 123** in its DIAMOND finish, in an electrical storm |
| ![F4U Corsair in Navy blue climbing past the setting sun](docs/media/flight-corsair-golden-hour.webp)<br>**F4U Corsair**, with a big radial and folding wings | ![Mega Stick silhouetted over an orange valley at blue hour](docs/media/flight-mega-stick-blue-hour.webp)<br>**Mega Stick** in the last light of the day |
| ![Twin Porter RC above the clubhouse, pits and car park at Club field](docs/media/flight-twin-porter-club-field.webp)<br>**Twin Porter RC** passing the pits | ![MoonRunner X99 flying wing banking above the club buildings](docs/media/flight-moonrunner-club-field.webp)<br>**MoonRunner X99**, all wing |
| ![Extra 300S standing on its wingtip, seen from below](docs/media/flight-extra-300s-knife-edge.webp)<br>**Extra 300S .60** on its wingtip | ![Yellow and black Ugly Stick flying toward the camera with the sun behind it](docs/media/flight-ugly-stick-sunset.webp)<br>**Ugly Stick** heading home at sunset |

Every picture on this page comes from the simulator or its models, with the on-screen display hidden and high graphics settings. [How they were made](docs/media/README.md)

<details>
<summary>More studio views</summary>

| | | |
| --- | --- | --- |
| ![Vantage Jet, studio view](docs/media/studio-sebart-avanti-s-a200-p100rx.png)<br>Vantage Jet | ![Turbo Lumber Evolution, studio view](docs/media/studio-turbo-lumber-evolution.png)<br>Turbo Lumber Evolution | ![F4U Corsair in its Midnight scheme, studio view](docs/media/studio-f4u-corsair-250.png)<br>F4U Corsair |
| ![P-51D Mustang, studio view](docs/media/studio-p51d-mustang-120.png)<br>P-51D Mustang | ![Extra 300S, studio view](docs/media/studio-gp-extra-300s-60.png)<br>Extra 300S .60 | ![Ugly Stick, studio view](docs/media/studio-jensen-das-ugly-stik-60.png)<br>Ugly Stick |

</details>

## Skins

![Animation: the Mega Stick in the same pose while its covering changes through seven finishes, from translucent red film to marbled colors, shark teeth, goldfish, feathers and racing stripes](docs/media/skins-mega-stick.webp)

*Seven of the Mega Stick's 62 finishes: Stik Rubí y Cromo, Derrame Cromático, Tigres Voladores, Acuario cristal, Águila de Luz, Curare Jade and Azul y oro. On the translucent ones you can see the wooden structure through the film.*

Choose **Change skin** on Home to try paint schemes on the workbench before you fly. Most vehicles have several looks, from club-field classics to chrome, carbon and faceted diamond. Paint never changes how a model flies.

### Make a model your own

The experimental **Aircraft Workshop** lets you customize paint, smoke and lights, adjust the setup, save your builds and take them on test flights. You can also export a build and share it. The options depend on the aircraft.

| Appearance | Flight setup |
| --- | --- |
| ![Workshop appearance page with paint and registration controls](docs/media/ui-workshop-appearance.png) | ![Workshop flight-setup page with airframe scale and mass settings](docs/media/ui-workshop-setup.png) |

**Bring your own model.** Open **Workshop → Create aircraft… → Import** and choose a Phoenix RC `.mod` from your installation, a ClearView aircraft ZIP, an STL or a self-contained GLB. Review the proposed setup before the test flight. [Aircraft Creator guide](docs/AIRCRAFT-WORKSHOP.md#aircraft-creator-experimental)

[Workshop guide](docs/AIRCRAFT-WORKSHOP.md) · [Supported adjustments](docs/AIRCRAFT-WORKSHOP.md#supported-adjustments). The Workshop explores simulated setups. It does not certify a real build.

## More to drive and fly

<a id="fpv-racing-and-rc-blimp"></a>

Open the **Hangar** on Home, pick one and go. All of these are experimental.

| ION R5 · FPV racing quad | 5 m RC blimp · Tiburón Blanco |
| --- | --- |
| ![ION R5 with four propellers, a forward-facing camera and a battery strapped to the top](site/assets/ion-r5-studio.webp) | ![Tiburón Blanco blimp with a shark-mouth paint scheme and gondola below the envelope](site/assets/rc-blimp-studio.webp) |
| Fly this 5-inch, 6S quad through its onboard camera, in Acro or self-levelling Angle mode. At Club field, **T** selects a course, including Tower Sprint. Arm on the pad at low throttle, press **G** and wait for **GO**. Fly the gates in order for three laps to set a local time. | Start on the wheels or release the blimp at **6 m**. Set the ballast and a steady wind in the pause menu, then tilt the electric rotors to climb or brake. |

[ION R5 model](research/drone-racing/DR-29/ION_R5.md) · [Race courses and records](docs/plans/drone-racing.md) · [Blimp guide](docs/plans/rc-airship.md#15-bl-20-stock-blimp-launch-and-flight-audit)

<a id="other-experimental-activities"></a>

| Helicopter | Bisonte MT8 | MONSTER CAR 2 |
| --- | --- | --- |
| [![HX-700 helicopter model used by the X-Cell trainer](docs/media/studio-xcell-60-research.png)](docs/HELICOPTER.md) | [![Bisonte MT8 monster truck](docs/media/studio-mt8-bisonte.png)](research/rc-monster-truck/README.md) | [![MONSTER CAR 2 monster truck](docs/media/studio-monster-car-2.png)](research/rc-monster-truck/README.md) |
| **[X-Cell .60 Trainer](docs/HELICOPTER.md).** Practice hovering from the pad or start in the air. It uses X-Cell .60 physics with an HX-700 body. | **[Electric 4WD](research/rc-monster-truck/README.md).** Jumps, a dirt circuit, the lake shore, and damage when it goes wrong. | **[Nitro 4WD](research/rc-monster-truck/README.md).** The loud one, with a fuel tank to watch. |

**Also in the Hangar:** the **[Sprint 460 and Manta 720](docs/plans/rc-speedboat.md)** boats for timed laps on the lake, the **[Névé 360 Trail](docs/plans/rc-tracked-groomer.md#rcv-53b-in-openrc)** on tracks, the **Sendero 318**, a 1:10 crawler for slow, technical driving, and the **Soaring Trainer** glider.

## Landscapes

| Club field | Kyoto · Pontocho | Green paradise |
| --- | --- | --- |
| ![Club field runway and surrounding scenery](docs/media/landscape-club-field.png) | ![Extra 300 EP above the Kamo river and the Kyoto skyline after sunset](docs/media/flight-extra-300-ep-kyoto.webp) | ![Green paradise, a flat grass landscape](docs/media/landscape-green-paradise.png) |
| Your home club: grass runway, pits, pilots, trees, a lake and night lighting. | An experimental city field with a turf strip beside the river, among buildings made from Kyoto's open 3D city model. | Flat grass in every direction. Nothing to hit but the ground. |

**Pick your sky.** Fly in the day, at dawn, golden hour, sunset, blue hour or under a full moon. Choose clear air, fair-weather cumulus, overcast or an electrical storm, then set the wind, gusts and turbulence.

![Extra 300S with blue light strips under its wings, flying under the stars](docs/media/flight-night-lights.webp)

**Bring a Phoenix field.** Open **Home → Flight → Import scenery** to use a panorama you own. Some calibrated sites offer a runway trial in calm conditions, and the others open as previews. [Scenery import guide](docs/PHOENIX-SCENERY.md)

[Landscape guide](docs/LANDSCAPES.md) · [Weather](docs/WIND-ATMOSPHERE-REFERENCE.md) · [Lighting and time of day](docs/LIGHTING.md) · [Kyoto data credits: PLATEAU, GSI and Copernicus](app/landscapes/kyoto_pontocho/NOTICE.txt)

<a id="current-features"></a>

## For people who fly the real thing

- **Stand where the pilot stands.** The ground view has manual and automatic zoom, and an optional ground-shadow aid helps you judge height. Chase, fly-by, orbit, close-up and nose cameras are one key away.
- **Use your own radio.** Your transmitter keeps its rates and curves. The EdgeTX guide covers stick calibration and switches for gear, flaps, smoke and restart. [Radio setup](docs/FIRST-LAUNCH.md#radio-setup)
- **Manage the whole model.** Depending on the aircraft: flaps, retracts, brakes, glow starts and idle, fuel that runs out and packs that sag.
- **Feel the air.** Stalls, ground effect, wind, gusts and turbulence act on the model. The physics runs 240 times a second, whatever your frame rate.
- **Practice the bad days.** Try a model that is out of trim, or rehearse an emergency.
- **Review your flying.** See local flight statistics and on-screen overlays. In fixed-wing flights **F10** records a log and **F11** marks a maneuver. [Flight logging](docs/FLIGHT-LOGGING.md)
- **Share the sky.** An experimental option adds one to three Ugly Stik companions flying circuits at Club field. [Companion setup](docs/AI-FLIGHT-COMPANIONS.md#current-admission)

**Graphics that fit your computer.** Automatic graphics recommends settings, or you can choose between Standard and High yourself. Graphics settings never change the physics.

**Nine languages:** English, Español, 简体中文, Português (Brasil), Deutsch, Français, Italiano, Русский and 日本語.

### Help shape the flight model

If you fly RC, your experience is what this project needs most. Tell us the build, aircraft, controller and operating system. Then describe the maneuver, your inputs, what you expected and what happened. A flight log with a marker makes it much easier to investigate.

**[Send pilot feedback](https://github.com/bultodepapas/OpenRCsimulator/issues/new?template=pilot_feedback.md)** · **[Report a bug](https://github.com/bultodepapas/OpenRCsimulator/issues/new?template=bug_report.md)** · [How pilots can contribute](CONTRIBUTING.md#help-as-a-pilot)

This is an early alpha. Handling, takeoffs and landings, controller compatibility and performance still need testing by pilots on real machines. Collisions and repair costs are estimates, and flying on with structural damage is unfinished. [Roadmap](ROADMAP.md)

## Roadmap and donations

The [current roadmap](ROADMAP.md) owns engineering priorities and acceptance gates. ArduPilot / Mission Planner SITL integration is a longer-term product proposal; it is not available in the current download.

We also want to bring OpenRC Simulator to **Steam**. Steam could make updates and installation easier, help more pilots discover the project, grow the community and give the developer better usage analytics. Steam could also support future public multiplayer. The Linux, Windows and Apple Silicon downloads include [experimental multiplayer for up to four pilots](services/multiplayer/PLAY.md) for private invitations. A Linux computer hosts the room.

The first donation goal is Steam's [**US$100 app submission fee**](https://partner.steamgames.com/doc/gettingstarted/appfee). If donations exceed that goal, the remaining funds will pay for AI model tokens to help develop and improve the simulator. **[Donate via PayPal](https://www.paypal.com/paypalme/bultodepapas).** Every contribution helps; thank you for supporting the project.

<p align="center">
  <a href="https://www.paypal.com/paypalme/bultodepapas">
    <img src="https://img.shields.io/badge/Donate%20via-PayPal-0070BA?logo=paypal&amp;logoColor=white&amp;style=for-the-badge" alt="Donate via PayPal">
  </a>
</p>

## Sponsors and supporters

<a id="development-support"></a>

<p align="center">
  <a href="https://openai.com/">
    <picture>
      <source media="(prefers-color-scheme: dark)" srcset="site/assets/brands/openai/OAI_OpenAI_Wordmark_White.svg">
      <img src="site/assets/brands/openai/OAI_OpenAI_Wordmark_Black.svg" alt="OpenAI" width="220">
    </picture>
  </a>
</p>

<p align="center">
  <strong>Thank you, OpenAI, for supporting open source.</strong><br>
  OpenAI provides a <strong>ChatGPT Pro subscription</strong> to support the maintainer's open-source projects, including OpenRC Simulator.<br>
  This in-kind support helps us build, experiment and share with the RC community.<br>
  <strong>AI development contributor: <a href="https://openai.com/codex/">Codex by OpenAI</a>.</strong>
</p>

### Partners

Thank you to the manufacturers who have granted permission for product representations. Their permissions have specific scopes; integration may still be pending.

| Savox | SonicModell |
| --- | --- |
| <a href="https://www.teamsavox.com/"><picture><source media="(prefers-color-scheme: dark)" srcset="site/assets/brands/savox/TeamSavox-Logo-Mono-White.png"><img src="site/assets/brands/savox/TeamSavox-Logo-LightBG.webp" alt="Savox" width="180"></picture></a> | [<img src="site/assets/brands/sonicmodell/sonicmodell-logo.png" alt="SonicModell" width="180">](https://www.sonicmodell.com/) |
| Product representations authorized; [servo catalogue integration planned](docs/plans/savox-servos.md). | Appearance, names and branding for the covered models, including Skyhunter models; integration pending. |

| Hitec RCD | FLYWING |
| --- | --- |
| [<img src="site/assets/brands/hitec/hitec-radio-logo-footer.png" alt="Hitec RCD" width="180">](https://www.hitecrcd.com/) | [<img src="site/assets/brands/flywing/flywing-logo.png" alt="FLYWING" width="180">](https://flywingrc.com/) |
| Published servo products may be featured with official product links; integration pending. | Names, simplified exterior models and real color schemes within the agreed terms; models pending. |

| Radiolink | Jumper RC |
| --- | --- |
| <a href="https://www.radiolink.com/"><picture><source media="(prefers-color-scheme: dark)" srcset="site/assets/brands/radiolink/radiolink-logo-dark.png"><img src="site/assets/brands/radiolink/radiolink_logo.webp" alt="Radiolink" width="180"></picture></a> | [<img src="site/assets/brands/jumper/jumper-rc-logo.png" alt="Jumper RC" width="180">](https://www.jumper-rc.com/) |
| Supports development with a T12D transmitter. The simulator includes a selectable Radiolink T16D on-screen transmitter, and field pilots hold a simplified T12D model. | Donated a radio for EdgeTX and simulator development. Three stock liveries carry its logo: Jumper RC T15 (Extra 300S), Verde Neón Carbono (Vantage Jet) and Jump Run (Twin Porter). |

Further permissions cover **[GEMFAN](https://www.gemfanhobby.com/)** propeller names/representations and **[KONTRONIK](https://www.kontronik.com/)** independently recreated product models. **[Leomotion Drives](https://www.leomotiondrives.com/)** permits selected representations with render approval before publication. These integrations are pending.

Manufacturer permissions do not imply financial sponsorship or validation of the flight models. [Permission scopes, conditions and logo sources](site/BRANDS.md) remain authoritative.

### Community support

[<img src="site/assets/brands/revoc/revoc-custom-logo.png" alt="REVOC Custom" width="180">](https://shop.revoc.eu/)

Thank you to **REVOC Custom** for its community-supporter acknowledgment and to **[Aloft Hobbies](https://alofthobbies.com/)** for sharing the project and offering knowledge and feedback. These acknowledgments do not promise funding, hardware or product-representation rights.

Pilot reports, real-world measurements, translations, licensed assets and development time all help. [Ways to contribute](CONTRIBUTING.md).

---

## Develop and contribute

**Start at the [documentation index](docs/README.md).** It routes developers and AI agents to the current guide, source owner and evidence for each task. Read only the relevant subject and its scoped instructions.

The production application is in `app/`. Godot runs the application and rendering; the shared float64 simulation has a GDScript reference and qualified C++ backends. [Architecture](docs/STACK.md) owns the current engine, vehicle boundaries and platform/backend distinctions. The three.js experiment in `prototypes/stage0/three/` is frozen.

- [Developer setup](docs/TOOLS.md#developer-setup) — pinned tools, imports and launch.
- [Contributing](CONTRIBUTING.md) — change and verification workflow.
- [Agent instructions and skills](AGENTS.md#tools) · [Subagent roles](docs/SUBAGENTS.md) · [Shared test machines](docs/tools/test-hosts.md)
- [Shared vehicle development](docs/plans/one-engine.md) — where to fix a behavior seen on one model and how to verify it across vehicles and desktops.
- [Current roadmap](ROADMAP.md) — evidence-backed priorities, dependencies and remaining acceptance gates.
- [Decisions](docs/DECISIONS.md) — consequential choices, rationale and trade-offs.

Current source, configuration and accepted data establish implemented behavior. Dated investigations qualify only their recorded inputs; the release notes establish what a downloaded build contains.

## License

Project code is [MIT](LICENSE); see [the exact software and resource scope](LICENSING.md). Models, textures, images, recordings and other resources retain [their own licenses and permissions](ASSET-LICENSES.md). Names, logos and official identity follow [the trademark policy](TRADEMARKS.md).

For new reserved artwork, its rights holder keeps ownership and agrees the permitted official-release uses. Asset use in independent forks needs its own permission unless an existing license or law permits it. Existing open resources and valid earlier grants remain effective. Contributors can use [the asset permission record](docs/ASSET-PERMISSION.md); the current register identifies limited and unresolved cases without inventing broader rights.
