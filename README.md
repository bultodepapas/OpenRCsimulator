# OpenRC Simulator

Fly radio-controlled airplanes, race FPV drones and drive monster trucks. Free for Windows, Linux and macOS, with [open-source code](#license). Play with a USB transmitter, gamepad or keyboard.

**[Download and fly](#download-and-fly)** · [First flight](#your-first-flight) · [Aircraft](#aircraft) · [FPV racing and RC blimp](#fpv-racing-and-rc-blimp) · [Player guide](docs/FIRST-LAUNCH.md) · [Website](https://bultodepapas.github.io/OpenRCsimulator/?utm_source=github&utm_medium=referral&utm_campaign=readme&utm_content=hero)

[![A red and white Ugly Stick ready for takeoff on the grass runway at Club field](docs/media/v0614-runway.png)](#download-and-fly)

## Download and fly

**v0.6.14 · Early alpha · About 2.1 GB per platform.** Extract the whole ZIP, keep the files together and launch the simulator. You don’t need to install Godot.

| Platform | Download and launch |
| --- | --- |
| **Windows · x86_64** | [Download ZIP](https://bultodepapas.github.io/OpenRCsimulator/en.html?download=windows&release=v0.6.14&utm_source=github&utm_medium=referral&utm_campaign=readme&utm_content=download_windows#download) · Open `OpenRC Simulator.exe`. |
| **Linux · x86_64** | [Download ZIP](https://bultodepapas.github.io/OpenRCsimulator/en.html?download=linux&release=v0.6.14&utm_source=github&utm_medium=referral&utm_campaign=readme&utm_content=download_linux#download) · Run `openrc-simulator.x86_64`. |
| **macOS · Apple Silicon / Intel** | [Download ZIP](https://bultodepapas.github.io/OpenRCsimulator/en.html?download=macos&release=v0.6.14&utm_source=github&utm_medium=referral&utm_campaign=readme&utm_content=download_macos#download) · [Install the complete folder and open the app](docs/FIRST-LAUNCH.md#install-on-macos). |

[Direct downloads](https://github.com/bultodepapas/OpenRCsimulator/releases/tag/v0.6.14) · [First-launch help](docs/FIRST-LAUNCH.md) · [Latest release](https://github.com/bultodepapas/OpenRCsimulator/releases/latest)

**New in v0.6.14.** Fly the Big Gasser 123 or try six Mega Stick variants, from a high wing to a biplane. Updated propeller airflow and elevator response can change how familiar aircraft handle.

Flight models are experimental. [Tell us how your aircraft handles](#help-shape-the-flight-model) if you fly RC in real life.

<details>
<summary>Checksums, platform permissions and updating from v4.0.2</summary>

Archives are unsigned. The macOS app is ad-hoc signed and has not been notarized. See the first-launch guide for platform permissions.

[Checksums](https://github.com/bultodepapas/OpenRCsimulator/releases/download/v0.6.14/SHA256SUMS) · [Release manifest](https://github.com/bultodepapas/OpenRCsimulator/releases/download/v0.6.14/release-manifest.json) · [Linux ABI report](https://github.com/bultodepapas/OpenRCsimulator/releases/download/v0.6.14/linux-abi.json) · [Download checks and first launch](docs/FIRST-LAUNCH.md#1-download-and-check) · [Release notes](https://github.com/bultodepapas/OpenRCsimulator/blob/v0.6.14/docs/releases/v0.6.14.md)

If you use v4.0.2, download v0.6.14 manually. The in-app update notice follows semantic version ordering, and the earlier 4.x number was a mistake.

</details>

## Your first flight

1. On **Home**, select **Ugly Stick** and **Club field**. Choose **Start: in the air**, **Calm** and **Day**.
2. Check your controls, press **Fly**, then press **2** for the chase camera. Try a gentle turn and level the wings again.
3. Press **1** to fly from the ground pilot’s view. Use **C** and **Shift+C** to cycle cameras, **Esc** to pause and **R** to restart.

| Pick your plane on Home | Follow it in chase view |
| --- | --- |
| ![Home with the Ugly Stick selected, calm daytime conditions and an airborne start](docs/media/v0614-home.png) | ![Chase camera behind the Ugly Stick climbing away from Club field](docs/media/v0614-chase.png) |

### Bring your transmitter

| Controls | Getting ready |
| --- | --- |
| **USB RC transmitter** | Connect in USB joystick mode with RF modules off. Select the radio profile and calibrate using the guide for your build. After saving calibration, move throttle away from low and back to low to arm. Transmitter rates and curves remain yours. |
| **Gamepad** | Mapped pads have a Mode 2 starting layout. Check the displayed bindings and remap buttons as needed. |
| **Keyboard** | **← / →** roll, **↓ / ↑** pitch, **A / D** steer the rudder and **W / S** adjust throttle. Press **↓** to pull back. |

[Radio setup for this release](https://github.com/bultodepapas/OpenRCsimulator/blob/v0.6.14/docs/FIRST-LAUNCH.md#radio-setup) covers calibration. [Controls, rates, trims and equipment](docs/FIRST-LAUNCH.md#3-fly). Controller compatibility depends on the device, firmware and operating system.

![The on-screen stick display, keyboard guide and wind indicator at Club field in low evening light](docs/media/v0614-controls.png)

*Watch the stick display at the bottom right to see your inputs. The wind indicator is at the top right.* [Screenshot details](docs/media/README.md#readme-gallery)

## What to try next

| If you like… | Try this |
| --- | --- |
| Touch-and-goes | Choose **Club field** and **Start: runway**. Fly a circuit and line up with the grass strip again. |
| Aerobatics | Try the **Big Gasser 123**. Press **2** twice for a chase camera that banks with the airplane. |
| Warbirds | Stop the **F4U Corsair** on the ground and press **O** to fold or spread its wings. Spread and lock them before takeoff. |
| Racing against the clock | Pick the [ION R5](#fpv-racing-and-rc-blimp) and try a three-lap run through the gates. |
| Building and painting | [Open the Workshop](#make-a-model-your-own) to change the look and setup of your aircraft. |
| Driving | [Take a monster truck](#other-experimental-activities) around the driving course. |

[Roadmap and donations](#roadmap-and-donations) · [Supporters](#sponsors-and-supporters) · [For developers](#develop-and-contribute)

The gallery below follows current development. Check the [release notes](https://github.com/bultodepapas/OpenRCsimulator/releases/latest) for your download.

## Aircraft

Home offers stock airplane configurations with different installations and airframes. The basic Ugly Stick is the reference model; the other choices are experimental. Each guide covers the model's equipment and handling limits.

### MoonRunner X99

**2.12 m · 6S electric pusher · elevons.** Start in the air or choose a simulated hand launch and fly the wing from release. [MoonRunner guide](docs/X8-PLAN.md) · [Model and asset pipeline](tools/aircraft/moonrunner/README.md).

| MoonRunner X99 over Club field | MoonRunner X99 model close-up |
| --- | --- |
| ![MoonRunner X99 in a simulator flight over Club field](docs/media/flight-moonrunner-x99.png) | ![MoonRunner X99 model with swept wings, winglets and rear propeller](docs/media/studio-moonrunner-x99.png) |

### Extra 300 EP

![The Extra 300 EP with its red-and-white covering and clear canopy](research/extra-300-electric/studio.webp)

Roger Hardie's 1.03 m balsa aerobat flies on a 3S pack and an APC 9×6E propeller. The four control surfaces drive visible servo arms, rods and clevises. Its flight model is experimental. [Airframe and flight-test notes](research/extra-300-electric/README.md)

### Sport models, warbirds and jet

<table>
  <tr>
    <td width="33%" align="center" valign="top">
      <a href="docs/UGLY-STIK-PLAN.md"><img src="docs/media/studio-jensen-das-ugly-stik-60.png" alt="Red and white Jensen Das Ugly Stik 60, studio model view" width="288"></a><br>
      <a href="docs/UGLY-STIK-PLAN.md"><strong>Jensen Das Ugly Stik 60</strong></a><br>
      1.52 m · .61 glow · tricycle gear<br>
      The reference sport model.
    </td>
    <td width="33%" align="center" valign="top">
      <a href="docs/EXTRA-300-PLAN.md"><img src="docs/media/studio-gp-extra-300s-60.png" alt="Great Planes Extra 300S, studio model view" width="288"></a><br>
      <a href="docs/EXTRA-300-PLAN.md"><strong>Extra 300S .60</strong></a><br>
      1.63 m · .61 glow · taildragger<br>
      An aerobatic airframe with finite fuel.
    </td>
    <td width="33%" align="center" valign="top">
      <a href="docs/TIMBER-INTEGRATION-PLAN.md"><img src="docs/media/studio-turbo-lumber-evolution.png" alt="Turbo Lumber Evolution, studio model view" width="288"></a><br>
      <a href="docs/TIMBER-INTEGRATION-PLAN.md"><strong>Turbo Lumber Evolution</strong></a><br>
      1.55 m · 4S electric · fixed wheels<br>
      Finite battery or optional ideal supply.
    </td>
  </tr>
  <tr>
    <td align="center" valign="top">
      <a href="docs/P51-PLAN.md"><img src="docs/media/studio-p51d-mustang-120.png" alt="P-51D Mustang warbird, studio model view" width="288"></a><br>
      <a href="docs/P51-PLAN.md"><strong>P-51D Mustang 1/4</strong></a><br>
      2.82 m · 120 cc gasoline<br>
      Flaps and retractable taildragger gear.
    </td>
    <td align="center" valign="top">
      <a href="docs/F4U-PLAN.md"><img src="docs/media/studio-f4u-corsair-250.png" alt="F4U Corsair in its Midnight paint scheme, current studio model view" width="288"></a><br>
      <a href="docs/F4U-PLAN.md"><strong>F4U-1D Corsair 1/4.5</strong></a><br>
      2.78 m · Moki S250 radial<br>
      Flaps, retracts, folding wings and 13 paint schemes.
    </td>
    <td align="center" valign="top">
      <a href="docs/AVANTI-S-PLAN.md"><img src="docs/media/studio-sebart-avanti-s-a200-p100rx.png" alt="Vantage Jet, studio model view" width="288"></a><br>
      <a href="docs/AVANTI-S-PLAN.md"><strong>Vantage Jet</strong></a><br>
      2.00 m · JetCat P100-RX turbine<br>
      Spooling turbine, flaps and retracts.
    </td>
  </tr>
</table>

**Ugly Stick · Electric 6S** is the second Stik in the Home selector. It shares the 1.52 m airframe with the pictured glow trainer and pairs a 540 Kv motor with a 12×8 electric propeller. Normal flight draws from a 4,000 mAh pack by default. The Workshop trial uses fixed voltage. [Stik configurations](docs/UGLY-STIK-PLAN.md#stock-configurations)

At **Club field**, geared airplanes offer runway or airborne starts. At **Green paradise**, they start airborne; MoonRunner X99 retains its hand-launch option. Aircraft equipment varies: use the in-game control guide for the selected model.

[Full-size model views and capture details](docs/media/README.md#aircraft-stills). Studio views show the current models; the MoonRunner X99 flight image comes from the running simulator.

## FPV racing and RC blimp

In v0.6.14, open **Home → Vehicles**, select **ION R5** or **RC blimp**, then choose **Fly**. Both are experimental.

| ION R5 · FPV racing quad | 5 m RC blimp · Tiburón Blanco |
| --- | --- |
| ![ION R5 with four propellers, a forward-facing camera and a battery strapped to the top](site/assets/ion-r5-studio.webp) | ![Tiburón Blanco blimp with a shark-mouth paint scheme and gondola below the envelope](site/assets/rc-blimp-studio.webp) |
| Fly this 5-inch, 6S quad from its onboard camera in Acro or self-levelling Angle mode. At Club field, **T** selects a course, including Tower Sprint. Arm on the pad at low throttle, press **G** and wait for **GO**. Fly the gates in order for three laps to set a local time. | Start on the wheels or release the blimp at **6 m**. Use the pause menu to set ballast and steady wind, then tilt the electric rotors to climb or brake. Home offers three finishes: **Tiburón Blanco**, **Histórico** and **Cromo Carbono Azul**. |

[ION R5 model](research/drone-racing/DR-29/ION_R5.md) · [Race courses and records](docs/plans/drone-racing.md) · [Current blimp launch and start behavior](docs/plans/rc-airship.md#15-bl-20-stock-blimp-launch-and-flight-audit). Both images are studio views of the models included in the simulator.

## Current features

| For the pilot | What you can explore |
| --- | --- |
| **Fly from the flightline** | Ground-pilot, chase, fly-by, orbit and close-up cameras; manual/automatic zoom and a ground-shadow aid. |
| **Set up your controls** | Calibrate and remap a radio or gamepad. The EdgeTX USB Joystick (Classic) guide walks through stick calibration and checks switches for gear, flaps, smoke and restart. [Radio setup](docs/FIRST-LAUNCH.md#radio-setup) |
| **Manage the model** | Aircraft-specific flaps, retracts, brakes, glow-engine controls, fuel and electric batteries. Source/configuration determines which equipment is available. |
| **Change the conditions** | Wind, gusts, turbulence and atmosphere settings; separate day, dusk and night lighting. Restart repeats the selected conditions. |
| **Practice and review** | Optional trim and emergency practice, local flight statistics, flight overlays, and fixed-wing logs: **F10** records, **F11** marks a maneuver. [Flight logging](docs/FLIGHT-LOGGING.md) |
| **Companion circuits** | Experimental settings support one to three Ugly Stik companions at Club field. Current source pins match the renewed qualification. Aircraft, field, backend and session checks retain a bounded operating envelope; rendered and package acceptance remain separate. [Current admission and setup](docs/AI-FLIGHT-COMPANIONS.md#current-admission) |
| **Hear and see the aircraft** | Positional engine/propeller sounds, field ambience, aircraft lights and supported exhaust/show-smoke effects. |
| **Choose the graphics** | Automatic graphics recommends settings and shows how much confidence to place in the estimate. Standard and High/Forward+ modes are available. Developers can also build a separate [Windows NVIDIA edition](tools/graphics/native/README.md) with DLSS, DLAA and Reflex. |

The current interface offers **English, Español, 简体中文, Português (Brasil), Deutsch, Français, Italiano, Русский and 日本語**. The v0.6.14 download includes all nine.

### Make a model your own

The experimental **Aircraft Workshop** lets you save local builds, adjust supported setup parameters, customize supported paint/smoke/lighting options and launch test flights. You can compare changes and export/import builds. Available adjustments depend on the aircraft.

To bring in your own model, open **Workshop → Create aircraft… → Import**. Choose a Phoenix RC `.mod` from your installation, a ClearView aircraft ZIP, an STL or a self-contained GLB. Review the proposed OpenRC setup before a test flight. Saved Creator aircraft reopen in the Workshop. [Aircraft Creator guide](docs/AIRCRAFT-WORKSHOP.md#aircraft-creator-experimental)

| Appearance | Flight setup |
| --- | --- |
| ![Workshop appearance page with paint and registration controls](docs/media/ui-workshop-appearance.png) | ![Workshop flight-setup page with airframe scale and mass settings](docs/media/ui-workshop-setup.png) |

[Workshop guide](docs/AIRCRAFT-WORKSHOP.md) · [Supported adjustments](docs/AIRCRAFT-WORKSHOP.md#supported-adjustments). These tools explore simulated configurations; they do not certify a real build.

## Landscapes

**Club field** has the runway, flightline, vegetation, lake, buildings and night fixtures. **Green paradise** offers an open, flat grass surface without scenery obstacles or a lake. Select the landscape on Home; to change it after flying, return to Home first.

For a Phoenix panorama, open **Home → Flight → Import scenery**. The calibrated revisions of Airfield, Aircraft Carrier X98, Frönäs, Farmland and Aero Club Dolores offer a runway trial in calm conditions. Other site revisions open as previews. [Scenery import guide](docs/PHOENIX-SCENERY.md)

| Club field | Green paradise |
| --- | --- |
| ![Club field runway and surrounding scenery, captured in the application](docs/media/landscape-club-field.png) | ![Green paradise flat grass landscape, captured in the application](docs/media/landscape-green-paradise.png) |

*Matching elevated views captured in the running simulator. Green paradise intentionally has no scenery obstacles.*

[Landscape guide](docs/LANDSCAPES.md) · [Weather](docs/WIND-ATMOSPHERE-REFERENCE.md) · [Time of day](docs/TIME-OF-DAY-PLAN.md). Natural Random briefings use Club field; RC-car courses are separate.

### Display targets

Apple Silicon with a Retina display has a separate target: native panel pixels for full-screen output and the internal 3D result after MetalFX where available. Record output, drawable and internal dimensions separately; macOS display scaling can make them differ. See the [display policy](AGENTS.md#display-resolution-priorities).

For other displays, **1920×1080 is the primary development target** for clarity, visual quality and performance. Higher resolutions, including 1440p and 4K, come next; 720p is the fallback priority. These are targets, not a hardware-performance guarantee. [Resolution policy](AGENTS.md#display-resolution-priorities).

### Help shape the flight model

RC experience is especially valuable here. Tell us the build, aircraft, controller and operating system, then describe the maneuver, your inputs, expected response and observed response. A flight log with a maneuver marker makes feedback easier to investigate.

**[Send pilot feedback](https://github.com/bultodepapas/OpenRCsimulator/issues/new?template=pilot_feedback.md)** · **[Report a bug](https://github.com/bultodepapas/OpenRCsimulator/issues/new?template=bug_report.md)** · [How pilots can contribute](CONTRIBUTING.md#help-as-a-pilot).

Handling, takeoffs/landings, controller compatibility and target-machine performance still need evaluation. Collision and repair-cost models are estimates, and flyable structural damage remains unfinished. [Roadmap](ROADMAP.md).

## Other experimental activities

<table>
  <tr>
    <td width="33%" align="center" valign="top">
      <a href="docs/HELICOPTER.md"><img src="docs/media/studio-xcell-60-research.png" alt="HX-700 visual surrogate used by the X-Cell helicopter research trainer" width="288"></a><br>
      <a href="docs/HELICOPTER.md"><strong>RC Helicopter Research Trainer</strong></a><br>
      X-Cell .60 reference physics with HX-700 surrogate visuals. Ground-pad or hover starts.
    </td>
    <td width="33%" align="center" valign="top">
      <a href="research/rc-monster-truck/README.md"><img src="docs/media/studio-mt8-bisonte.png" alt="Bisonte MT8 RC monster truck, studio model view" width="288"></a><br>
      <a href="research/rc-monster-truck/README.md"><strong>Bisonte MT8</strong></a><br>
      Selectable in Home beside the aircraft, with its own driving course and keyboard or gamepad controls.
    </td>
    <td width="33%" align="center" valign="top">
      <a href="research/rc-monster-truck/README.md"><img src="docs/media/studio-monster-car-2.png" alt="MONSTER CAR 2 RC truck, studio model view" width="288"></a><br>
      <a href="research/rc-monster-truck/README.md"><strong>MONSTER CAR 2</strong></a><br>
      The second truck adds nitro propulsion and fuel state.
    </td>
  </tr>
</table>

The X-Cell .60 trainer above is the playable helicopter. The advanced HX-700 candidate remains a laboratory project.

## Roadmap and donations

The [current roadmap](ROADMAP.md) owns engineering priorities and acceptance gates. ArduPilot / Mission Planner SITL integration is a longer-term product proposal; it is not available in the current download.

We also want to bring OpenRC Simulator to **Steam**. Steam could make updates and installation easier, help more pilots discover the project, grow the community and give the developer better usage analytics. Its services could also help with a future online multiplayer implementation; multiplayer is not available yet.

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
