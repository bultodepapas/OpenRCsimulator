# Aircraft smoke in flight and Workshop

In flight, ordinary exhaust follows the aircraft's accepted propulsion state. Show smoke requires a pilot request and an authored outlet. Both are visual effects. The smoke service reads flight and weather observations without consuming fluid or changing mass, forces, controls or physical replay identity. [Workshop controls](AIRCRAFT-WORKSHOP.md#supported-adjustments) · [Smoke qualification](SMOKE-PLAN.md) · [Tools and captures](../tools/smoke/README.md)

Stock internal-combustion exhaust (`source_exhaust`) is rendered distinctly from theatrical show smoke (`show_exhaust` / wingtip / tail). Using a deterministic, tick-driven state machine (`ExhaustState` in `smoke_system.gd`), it produces a pale misty startup cloud on ground start or restart (fuller and longer on the F4U radial), a light warm-up haze, a darker rich combustion puff on rapid throttle opening, a brief bluish overrun wisp on sharp throttle chop, and subtle low-RPM firing cadence. Family-specific cloud presets give translucent grey-blue gasoline exhaust (Mustang, Corsair, Big Gasser) and pale oil-mist glow exhaust (Ugly Stik 2T/4T) with shorter lifetime, narrower width, dynamic jet speed, exit-cone spread, thermal buoyancy, and rapid shear-layer mixing driven by `exhaust_params` in `profile_process.gdshader`. Translucent v2+ `source` exhaust skips the ground-shadow pass (`draw_pass_2`) and transitions smoothly from round billowing puffs while parked to a continuous trail in flight. All show emitters and v1 profiles keep `exhaust_params` at zero.

Dynamic exhaust oil and carbon soot marks (`ExhaustOilMarks` / `OilMarkState` in [`exhaust_oil_marks.gd`](../app/render/exhaust_oil_marks.gd) and [`exhaust_oil_marks.gdshader`](../app/render/exhaust_oil_marks.gdshader)) accumulate downstream of combustion exhaust outlets strictly as presentation state driven by accepted 240 Hz observations, with zero shader `TIME`, zero physics mutation, and no changes to `PRESENTATION_SOURCE_PATHS_V3`. Each combustion outlet conforms one mesh patch onto fixed exterior airframe skin using local-space BVHs (`AircraftDetail.scuff_faces`), skipping moving hinges, doors, gear, hardware and cutouts. Deposits grow faster during cold starts and throttle snaps, combining dark carbon soot, glossy wet oil rivulets, micro-droplet spatter, and airflow-driven creep (`flow_phase`). Oil and soot persist after engine shutdown while fresh wetness slowly relaxes, reset clean on flight restart, hide when `AircraftDetail.level() == "low"`, and allocate nothing on electric or turbine aircraft.

<a id="avanti--ventage-jet-show-smoke-sm-11-r1"></a>

## Runtime selection and fleet coverage

Stock show smoke starts off. Press **H** in an unpaused flight with no radio connected. A connected controller uses its semantic smoke action or assigned AUX. **J** opens assignment on supported configurations. After assignment or reconnection, return the smoke control to OFF before rearming. [Flight controls](FIRST-LAUNCH.md) · [Smoke AUX](../app/input/smoke_aux.gd)

| Aircraft | Stock smoke and authored capability |
| --- | --- |
| Big Gasser 123 | Light exhaust and show smoke share a provisional outlet. The stock pump stays armed at idle and ramps from 8% to 28% throttle with a running engine. Workshop profiles keep their authored behavior. [Installation and controls](research/big-gasser/2026-12-16-realism.md) |
| Ugly Stick, including the 61FX, 55AX and FS-64V glow variants | Ordinary exhaust and the requested show pump share the estimated muffler outlet. The configurations share the visual model and identify their own propulsion installation. |
| P-51D Mustang | Faint gasoline exhaust and the show pump share the estimated RC canister opening at the radiator exit. The decorative stacks supply no source. [Installation evidence](research/p51-realism/P51-11a/README.md#engine-smoke-p51-v12) |
| F4U Corsair | Gasoline appearance and a requested pump share the estimated left middle stack exit. Its direction and the smoke preset are presentation estimates. [Corsair outlet](research/f4u-corsair/F4U-10/README.md) |
| Vantage Jet | Stock white tailpipe show smoke requires a request and a running turbine. The separately authored wingtip and tail show mounts can operate independently in Workshop. |
| Extra 300S and electric Turbo Lumber Evolution | No stock plume. The Extra lacks a verified exhaust outlet and the electric installation has no combustion exhaust. |
| Ugly Stick · Electric 6S, Extra 300 EP, Twin Porter, Mega Stick family, MoonRunner X99 and historical Skywalker X8 | No stock plume. The Mega Stick's gasoline exhaust is not authored as a source yet (MGS-11). |
| MoonRunner X99 and historical Skywalker X8 | Both companions have empty smoke slot lists. [MoonRunner overlay](../assets/aircraft/moonrunner-x99-overlay/customization-bindings.json) · [Base bindings](../assets/aircraft/customization-bindings.json) |
| X-Cell research activity with HX-700 surrogate | The helicopter activity explicitly reports unavailable smoke. HELI still needs to establish the propulsion/geometry pairing and an outlet. Rotor RPM alone supplies neither. [Activity](../app/helicopter_main.gd) |

### Show outlets (SM-28)

Every airplane has show outlets, which Home and Workshop offer. Positions are authored from the model. They describe where a smoke canister could sit, not equipment that the real airplane carries.

| Outlet | Where | Airplanes |
| --- | --- | --- |
| Wingtips | Trailing edge of each tip, about 10 mm clear | All |
| Tail | Behind the rudder | All with a tail |
| Motor | Under the cowl or belly behind the motor | GP Extra 300S, Extra 300 EP, Stick Electric 6S. On the Turbo Lumber it sits behind the landing gear, and on the X99 and X8 just ahead of the pusher motor |
| Motor, two outlets | Under each nacelle (Twin Porter) or at the opening of each muffler (Mega Stick family) | Twin Porter, six Mega Sticks |
| Exhaust | The shared engine or turbine outlet of the table above | Ugly Stick, Big Gasser, P-51D, F4U, Vantage Jet |

[`test_smoke_outlets.gd`](../app/tests/test_smoke_outlets.gd) builds every airplane and measures each outlet against its meshes: distance to the surface, mirrored tips at the trailing edge, a free first metre of jet, and an outlet near a motor on every electric. The Big Gasser's estimated exhaust anchor hangs 24 mm below its cowl, because the model draws no pipe there.

A Workshop trial owns its appearance, including an empty smoke selection or all-disabled entries. An invalid profile cannot substitute stock smoke. `--smoke=off` suppresses both runtimes. Stock selection skips scripted, capture, trace and donor-visual routes. An explicit trial profile can render in technical routes. `--smoke-pump=on` sets the keyboard-side request. `--smoke-backend=legacy` selects the old stock comparison for a matching single `glow_prop` exhaust. Legacy also checks the accepted running state. Its pump additionally uses RPM and throttle. Selecting one runtime allocates only its own pools. [Stock selection](../app/render/smoke/stock_profile.gd) · [Flight setup](../app/main.gd)

<a id="add-smoke-on-home-sm-27"></a>

## Add smoke on Home (SM-27)

On Home, press **Add smoke** under the parachutes. One press adds a red, white and blue trail from the wingtips and tail, or from the wingtips and motor on a flying wing, and opens the options. Use **H** in keyboard flight, RB/R1 on a gamepad, or the switch assigned to smoke. Each airplane remembers its own choice. **Remove** returns to the standard smoke in the table above.

| Option | Choices |
| --- | --- |
| **Outlet** | Wingtips and tail, Wingtips, Tail, Exhaust, Motor. Only those the airplane has |
| **Colors** | Tricolor, White, Red, Blue, Green, Sunset, Candy, Rainbow |
| **Size** | Small, Medium, Large |
| **Duration** | 2, 4 or 6 seconds |
| **Style** | Continuous or Puffs |

Several outlets share out the colors. A single outlet shows them one after the other. Each stream asks for at most 40 puffs a second, and gives fuller puffs when the shared pool allows fewer.

An airplane without an authored outlet would explain why the card is unavailable. Workshop builds keep the smoke of their own profile. Lessons and Natural Random use the standard smoke.

The choice is one entry per airplane in the `[smoke]` section of the preferences. [Choice and outlets](../app/app_state/smoke_choice.gd) · [Renderer profile](../app/render/smoke/home_profile.gd) · [Card](../app/ui/home_smoke.gd), which shares its [base](../app/ui/home_option_card.gd) with the parachutes · [Test](../app/tests/test_home_smoke.gd), run in parts with `--part=card`, `layouts` or `flight`. Do not add this to `stock_profile.gd`: its hash is part of every saved build's appearance.

## Profiles and visual controls

The [presentation validator](../app/workshop/presentation.gd) reads versions 1–4 and defaults new profiles to v4. V2 introduced the current smoke fields. V3 adds lighting and v4 adds mechanical audio. V1 retains its `amount` policy, historical motion and equal allocation, with up to three show entries and one source entry. Later versions admit eight registered entries with any four enabled. They retain `amount` for compatibility and use `density` and `emission_rate_hz` to control new puffs.

| Optional smoke field in v2 and later | Allowed values | Default | Meaning |
| --- | --- | --- | --- |
| `density` | 0–2 | 1 | Optical fullness. Zero suppresses visible births. |
| `emission_rate_hz` | 1–240 | 48 | Requested puffs per second before capacity limits. |
| `jet_speed_mps` | 0–30 | 0.65 | Initial outward speed. |
| `dispersion_m2_s` | 0–2 | 0.1 | Visual cross-section growth. |
| `buoyancy_mps` | −2–3 | 0.27 | Vertical drift that decays with age. |
| `turbulence_mps` | 0–5 | 0.22 | Amplitude of the shared visual curl field. |
| `drag_s` | 0.05–3 | 0.12 | Time scale for relaxation toward ambient motion. A visual estimate; it was 0.4 before SM-28, which dragged smoke several metres along with the airplane. |
| `velocity_inheritance` | 0–1 | 1 | Fraction of outlet carrier velocity retained at birth. |
| `palette_mode` | `step` or `smooth` | `step` | Smooth interpolates RGB in linear light and alpha linearly. |
| `phase_offset_s` | 0–60 | 0 | Offset in the repeating emission palette. |

Choose a registered emitter, preset or individual color in **Workshop → Smoke**. The profile holds sRGB hex swatches, up to eight palette colors and ribbon, cloud or fan shapes. Puffs retain their birth RGB. `width_m` (0.01–2 m) sets plume width separately from the physical bore. `lifetime_s` (0.1–8 s) sets how long an existing puff lasts. Burst duration sets the window for new births. The schema accepts 0.05–8 s for a burst, pulse period or multicolor palette step. Pulse duty is 0.01–1. Visible trail length also depends on aircraft motion, wind and resolved spacing. [Smoke editor](../app/ui/workshop_customization.gd)

## Flight observations and lifecycle

The [flight activity](../app/main.gd) observes accepted requests, source kind/running state, estimated level and propeller wash. The default [presentation cadence](../app/render/presentation_cadence.gd) samples the latest accepted endpoint once per rendered frame. Discontinuities and the 0.1 s bound force an observation. `--presentation-cadence=0` samples every accepted tick. The bounded tapes retain **observed** changes until the displayed aircraft reaches their tick. A cut and restart between two observations can escape the default sampler. The [240 Hz scheduler](../app/render/smoke/profile_smoke_schedule.gd) preserves timing for the tape it receives.

Ambient wind is sampled at the accepted aircraft position each presented interval: `_render_wind` converts `FlightSession.wind_at(time)` from NED. Uniform weather needs no more. With spatial weather, v2 and later profiles also read the wind at three older points of the plume, one per frame, so high and low smoke drift apart. Scripted flight supplies zero render wind. [Weather query](../app/sim/flight_session.gd)

For v2+ on a running installation with slipstream data, the wash observer can reuse native stage data when cost observations are enabled and the published state and time match. Spatial weather, a different endpoint or an unavailable publication use the reference calculation from datum air, density and propeller thrust and torque. Both paths rotate the wake along the propeller axis using the accepted attitude and clamp its speed to 0–30 m/s. Model scale applies only to geometry. V1 has zero wash. The legacy backend samples its reference wash at presented time. [Wash calculation](../app/render/smoke/smoke_wash.gd) · [Source observations](../app/render/smoke/smoke_system.gd)

| Event | Presentation behavior |
| --- | --- |
| Show request released | Hold and pulse stop. A triggered independent burst can finish. A source or source-gated burst cancels when its effective signal falls to zero. Ordinary exhaust has its own running/load gate. |
| Cut, depletion, crash or fault | A stopped source disables its exhaust and source-required show births. An independent show mount can still operate after a cut. Crash or fault suppresses all new births. |
| Stop emission / offscreen | Stop cancels every burst. Existing puffs continue drifting while presentation time advances, including when birth LOD reaches zero, until their lifetime and the final update margin expire. |
| Pause | Puff age, schedules and palette phase freeze. Flight waits through a fractional clock rollback after resume until displayed time catches up. Workshop preview has its own clock, illustrative running-source sample and wind. |
| Reset / checkpoint restore / rewind / teleport | Reset clears history and primes the outlet pose. It recreates the bounded GPU pools because a simple particle restart could leave one old frame visible on Compatibility. An interval over 24 ticks or 0.1 s also resets. A physical checkpoint carries no smoke history. |

The runtime exposes `configure`, `play`, `pause`, `stop`, `reset`, `advance`, `budget_info` and `get_plume_bounds`. Reset is required before reconfiguration. Each enabled outlet has one world-space GPU batch with a fixed particle allocation. V2+ demand is requested rate × lifetime, rounded up. All emitters together have at most 768 slots. `budget_info()` reports requested and resolved rates, allocations and saturation. Distance LOD thins births while the pool remains allocated. From v2 on, thinned births keep an even spacing and each remaining puff carries more smoke, so the line keeps its look. The process shader sweeps births across consecutive outlet poses, adds carrier, jet and source wash, then relaxes toward wind with visual curl and rise. V1 draws by view depth. Later profiles draw in lifetime order to keep the outlet attached on the measured Compatibility renderer. [Renderer](../app/render/smoke/profile_smoke.gd) · [Process shader](../app/render/smoke/profile_process.gdshader) · [Same-draw comparison](research/smoke-investigations/SM-16-23/README.md#live-outlet-attachment-and-draw-order-decision)

**The puff (SM-28, v2 and later).** Each puff starts as a thin jet, mixes to the plume's core width in a few tenths of a second and then spreads by dispersion. It reaches back along the flown path to the previous birth, so a fast airplane draws a line and not beads. A tiling billow texture gives it volume and breaks up old smoke. Its light wraps around and passes through when the sun is behind. The drawn shape ends where the smoke is too thin to see, and it fades within a metre of the camera. Unchanged inputs skip the scheduler, and an emitter with nothing in the air is not updated. The draw shader lives inside `profile_smoke.gd`, because that script is already in the closed source set of every companion. V1 profiles keep their old look. The look and `MOTOR_JET_MPS` are visual estimates.

### Air, light and shadow (SM-29, SM-30)

These apply to v2 and later profiles in fixed-wing flight. Nothing here reaches the simulation. Vehicles that supply no `pose.air`, and the Workshop preview, keep the plain drift.

| Part | What the puffs do |
| --- | --- |
| Wingtip vortices | [`smoke_air.gd`](../app/render/smoke/smoke_air.gd) follows the drawn wingtips and works out the circulation from the lift that holds and turns the airplane, `L = ρ V b₀ Γ` with `b₀ = πb/4`. Tip smoke curls round its vortex, and the whole trail sinks. A hard pull curls it more, and inverted flight turns it the other way. The pair rolls up, draws in, widens its core and stops sinking near the ground. |
| Flying through old smoke | The nearest wake that passed at least 0.5 s after a puff was born also moves it: the vortex pair, and a propeller jet that keeps its momentum while it widens and slows. The jet also mixes the smoke, which spreads and thins it. |
| Spread | Turbulent dispersion after Taylor: width grows with age at first and with its square root later. Wind scales spread and swirl, from 0.55 in calm air through 1 at 3 m/s to 2. The visual eddies drift with the wind. |
| Trail | Each puff reaches back to the one before it. That line starts with the speed difference between the two and is carried by the same air, so a trail that turns or curls stays whole. It also holds for a parked airplane, whose smoke only the jet and the wind draw out. |
| Billows (SM-30) | All puffs of a stream read one billow pattern that is fixed to the flown path, so puffs that overlap show one body of smoke. Billows eat the smoke from its rim and reach the middle only when it is old. Wider billows fade in as the trail widens. |
| Fading (SM-30) | Smoke thins because it spreads. The added fade starts at 40 % of its life and only hides the end. A far trail is never drawn thinner than about 1.5 pixels; it gets fainter instead. |
| Ground | Smoke rolls along the ground and does not sink through it. |
| Light | A trail is lit as a tube and not puff by puff: its far side is darker, and more so where more puffs overlap. Light is absorbed along its way through the smoke (Beer and Lambert), with a softer share for repeated scattering and more light passing onwards than back (Henyey and Greenstein). |
| Shadow | Smoke low enough to matter dims the ground along the Sun cue's light. It is a second draw of each puff on level ground at the airplane's position. It exists only while the airplane shows its Sun cue and Scene detail is Medium or higher. |

The path has up to 40 nodes, one each 0.25 s or sooner while rolling, joined by cubics. It is stored in air axes, so uniform wind resends no node. Each step takes place and time in its middle, and each vortex turns the puff by the exact angle where the other has carried it halfway. A puff leaves with the outlet's speed at its own instant, not with the frame's mean. This keeps the motion alike at 30, 60 and 144 FPS. The wind response, turbulence, core growth, jet widening and light coefficients are published or visual estimates. No measurement of a model's smoke supports them. Tail and motor smoke does not feel the jet it is born in, except through the existing source wash. Clouds do not shade smoke, one wake crossing at a time acts on a puff, and other airplanes do not disturb it. [Test](../app/tests/test_smoke_air.gd) · [Why the puffs stay on the GPU](SMOKE-PLAN.md#sm-29-puffs-on-the-gpu)

## Authoring outlets and sources

1. Identify the physical installation and the supported effect. The accepted solver kind (`glow_prop`, `electric_prop` or `turbine`) is distinct from the appearance preset. For example, the P-51's solver uses `glow_prop` and its appearance follows its gasoline installation. Leave source capability empty where evidence is missing.
2. Edit the [family bindings](../assets/aircraft/customization-bindings.json) or registered family overlay. Give each outlet a stable `id`, `label`, `kind`, `role`, `pair`, `radius_m` (0.0001–0.1 m), `emissions_preset`, `activation_policy` and `provenance` (`authored`, `estimated` or `measured`). The allowed presets are `glow_two_stroke`, `glow_four_stroke`, `glow_installation`, `gasoline_two_stroke`, `turbine_show` and `independent_show`. [Slot validator](../app/render/aircraft_customization.gd)
3. Bind the outlet using the table below. Apply datum/CG conversion at the model root. Keep positive uniform scale for the bore radius and normalize direction when extracting it. Missing nodes, mismatched source kinds, nonuniform scale, reflection or shear suppress the affected outlet.
4. Follow the [model-package regeneration order](aircraft/model-packages.md#regenerate-and-verify) and verify generated companions and proofs. Exercise a shared-engine/two-outlet fixture, missing mounts, scale, accepted cut/depletion and both preview and Test fly. The [qualification plan](SMOKE-PLAN.md) specifies placement tolerances, fleet coverage and the fresh-checkout test.

| Outlet | Binding |
| --- | --- |
| Independent show mount | `node_path`, local `position_m`, normalized `direction`, `independent_request`. A locally mounted source-gated device also supplies `source_id`, `source_kind` and `source_and_request`. |
| Motor show mount | As an independent show mount, with the unpaired role `motor`. An airplane may have several. |
| Ordinary exhaust | `source_id`, `source_kind`, stable `anchor_id`, unpaired `exhaust` role and `source_running`. |
| Show pump sharing a physical outlet | Same source and anchor, `kind=show` and `source_and_request`. Several outlets can share one accepted source. |

The model adapter publishes `airplane["smoke_sources"][source_id]` with `kind` and an `anchors` map. Each anchor contains render-space `position` and `direction` vectors local to its attachment, with an optional `Node3D` for articulation. `$propulsion` resolves to the installed `physical_propulsion_id`. The legacy adapter maps `exhausts[0]` to `physical_exit`. `resolve_smoke_bindings` validates and caches handles through `smoke_transforms`. `update_smoke_transforms` uses the handles for moving parts. Invalidate the cache on binding replacement. Each additional independent engine requires its own accepted observation. [Resolver](../app/render/aircraft_customization.gd) · [Two-outlet fixture](../app/tests/test_smoke_bindings.gd)

## Migration, proofs and onboarding

Stored revisions are immutable. Historical profile absence decodes as v1. `validate_stored` can retain a bounded future record as unavailable. Stale pins prevent launch. `migrate_v1(profile, old_bindings, new_bindings)` proposes a new v2 revision for review, preserving the family, model hash, selected IDs and outlet kinds. The report lists old/new pins, presets, policies, defaults and legacy amounts. Density and motion need visual review. The editor can propose this migration with the currently supplied companion when it matches the original. A stale customized smoke selection needs its original companion. Reviewed copy checks compatible slots and reports skips. Editing appearance preserves the physical recipe identity. [Migration](../app/workshop/presentation.gd) · [Reviewed copy](../app/workshop/profile_transfer.gd) · [Rebind restrictions](../app/workshop/presentation_rebind.gd)

Generated v4 companions retain the v3 outlet descriptor. Presentation proof v3 covers 28 ordered text paths. The development validator checks their LF-normalized hashes. Record the flight activity and native backend identity separately when qualifying a build. Exports require the closed proof table. Earlier readers retain their own inventories. The proof declares engine compatibility `4.8.0`. The actual executable is the pinned prerelease in the [setup guide](TOOLS.md#developer-setup). Adding a texture requires a raw-byte proof path, source/license and import receipt. The current raw-asset list is empty. [Generator](../research/aircraft-standardization/build_customization.py) · [Proof reader](../app/render/presentation_sources.gd)
