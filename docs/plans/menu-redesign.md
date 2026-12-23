# Menu design and acceptance

UI-20…40. An aircraft-led RC club experience: a believable field, a well-lit model, a clear route to flight and an interface that leaves the world visible.

**Status.** The core redesign is in source: grounded Home, bounded navigation, 1080p reference scaling, graphite and green glass theme, sectioned Pause, Settings categories, Hangar with filters and Help tabs. Open: extended native, accessibility and first-time-user acceptance, and the remaining [UI-40 steps](#11-ui-30-audit-repairs). The [product shell page](../MENU-PLAN.md) describes current behavior and saved state. This page holds the design rules and what is left.

UI owns `app/app_root.*`, `app/ui/`, shell preferences, localization and UI tests. Coordinate scenery with [SC](../SCENERY-PLAN.md), [L/LU](../LANDSCAPE-PLAN.md) and [FW](../FIELD-WORLD-PLAN.md), lighting with [LGT/TOD](dynamic-lighting.md), rendering with [VQ](global-performance-visual-quality.md), controllers with [D6-GP](controller-support.md) and Workshop with [AE](aircraft-editor.md). [Ownership registry](../TRACKS.md).

## Design rules

- The first screen shows which aircraft is selected, where the session takes place and how to start. One dominant action per screen.
- **Home and Pause fit without page scrolling at default text**, from 720p to fullscreen 4K. Catalogs, Help, dense settings and enlarged text may scroll inside their body with title, exit and primary action pinned.
- Controls cover at most about 25% of the image. Wider screens show more world, not wider paragraphs.
- Fly launches the accepted configuration without another confirmation unless something would be lost or is invalid. Typing or changing a selector never launches.
- Blocking reasons stay next to Fly. Full limitations sit behind details.
- Focus uses shape as well as color and stays distinct from selection. Disabled reasons work with keyboard focus. Tooltips supplement visible labels.
- Input isolation changes at once. Animation never delays Fly, Back or an error. Reduced motion removes travel and moving reflections. Opaque panels must look equally coherent.
- Presentation never changes simulation state, model scale, hinge names or aircraft geometry.
- Avoid nested cards, decorative telemetry, airline-scale buildings and copied commercial branding.

### Framing contract

- Frame the aircraft at about **38–48% of screen width** at 16:9, centered around 65–72% of the width, with nose, wings, tail and rotor clear of panels and edges.
- Project geometry bounds into the free rectangle after reserving UI. Fit by camera position, aim and lens, never by model scale. Reframe on aircraft, aspect or layout changes, with cached bounds.
- Keep ground contact, the runway and a club landmark recognizable. Keep sun, trunks and building edges off labels and the silhouette.
- Derive contact from wheel, hull or skid data. A bounding-box minimum is wrong when a propeller or rotor defines it. A display pose never implies ground capability.
- Fix exposure before adding bloom. Canopy, wings and fuselage must read by day, at sunset and at night.

[UI-25-R3](home-showcase.md) owns the moving camera and its open trials.

### Color and surfaces

[`ui_theme.gd`](../../app/ui/ui_theme.gd) owns every color, size and state. The design intent:

- Neutral black panels, charcoal cards and near-white text. Fluorescent green marks the accent, toggles, sliders and selection. Red is only for destructive and error states, amber for caution.
- Primary actions are dark translucent glass with a thin luminous rim. Disabled actions are flat gray.
- [`crystal.gdshader`](../../app/ui/shaders/crystal.gdshader) draws the glass as a noninteractive layer under native text, focus and shadows. It is stylized light, not refraction. It uses no screen copy, background blur or shader clock, and its event-driven tweens stop at rest or when hidden.
- Hover and focus share one color transition. The native focus marker appears immediately. A cancelled press gives no confirmation. No control moves or scales.
- Screen-specific style overrides keep ownership. The shader adapts CC0/MIT code, and its notice ships in every desktop export.

UI-22-R4…R12 evidence: [crystal and sources](../research/menu-investigations/README.md#ui-22-r4--crystal-lighting-and-finite-motion-2026-10-24) · [twenty studies](../research/menu-investigations/UI-22-R6/README.md) · [ten variants](../research/menu-investigations/README.md#ui-22-r9--ten-thinner-glass-variants-2026-10-24) · [interaction](../research/menu-investigations/README.md#ui-22-r10--hover-focus-and-activation-feedback-2026-10-24) · [bounded work](../research/menu-investigations/README.md#ui-22-r11--bounded-work-and-equivalent-shader-output-2026-10-24) · [HUD sharing](../research/flight-overlays/HUD-01-10/README.md#shared-glass-and-classic-faces-2026-10-31-hud-13-r10--ui-22-r12). Contrast checks sample translucent text over white, not every composited scene.

### Scale and text

- The reference canvas is 1920×1080, with compact reflow below 1500×850 logical pixels. [`ui_scale.gd`](../../app/ui/ui_scale.gd) applies `max(1, min(width / 1920, height / 1080))` once through native canvas scaling. Do not multiply by Windows DPI. Native 3D resolution stays independent.
- User text scale is separate, 100–200%. At 150–200% stack labels and values, wrap buttons and scroll only detail bodies.
- Essential glyphs should measure about 18 px at 1080p and 36 px at 4K, and at least 17 px at 720p. Measure rendered ink, not the nominal size. [XAG 101](https://learn.microsoft.com/en-us/xbox/accessibility/xbox-accessibility-guidelines/101)
- Test English, Spanish and 30–40% pseudolocalization with long names, units and errors. A live language switch keeps focus, draft and selection.

## 7. Screen flows and behavior

| Screen | Rules that bind new work |
| --- | --- |
| Hangar | Name, selection and focus update at once, loading separately. Latest request wins. Preview failure and flight validity stay distinct |
| Practice | Natural Random, failure practice and trim practice. No invented career or achievements |
| Parachutes card | On Flight, under Field & weather. One press adds the default load and opens its options, folding Field & weather to its heading. [Layout and rules](toy-parachute-drop.md#tpd-14--home-card-saving-and-controls) |
| Conditions | Home edits apply to the next flight. A staged edit must keep the active weather and failures until restart. Cancel preserves accepted state |
| Workshop | AE owns its [interface contract](aircraft-editor.md#59-menus-workflow-and-visual-design). It reuses this shell, theme and scale, and never overwrites stock data |
| Pause | Keeps the frozen pilot view. Restart, exit and vehicle change confirm only for real loss. Focus loss never resumes automatically. Transmitter axes never navigate menus |
| Reports and errors | Keep uncertainty and source identity. Long errors stay recoverable. Nonblocking notices never cover Fly or take focus |

### Settings and Controls

Settings has six categories in one [draft and transaction](../../app/ui/settings_screen.gd), with title, Back and Keep/Revert pinned. Display changes persist only after Keep and revert after 15 s of real time, including while paused. Controls keeps its own store, capture and Save/Cancel, with live feedback beside the edited channel. Consistent visuals do not mean merging the stores. No dummy controls.

## 10. Acceptance and completion

Visual gates, judged on full frames, 100% crops and a navigation recording at real display size:

1. The design rules above hold at 720p, 1080p, 1440p and true fullscreen 4K in English and Spanish.
2. The aircraft is completely framed and grounded, with the runway and a club landmark identifiable behind the UI.
3. Day, sunset and night keep a readable model without black silhouettes, broken transparency or floating shadows.
4. The hierarchy still reads with opaque panels and reduced motion.

Contrast on the composited scene: at least 4.5:1 for text and 3:1 for focus and essential boundaries, including bright clouds, foliage, dropdowns and disabled states. [XAG 102](https://learn.microsoft.com/en-us/xbox/accessibility/xbox-accessibility-guidelines/102) is guidance, not certification.

| Axis | Cases still to complete |
| --- | --- |
| Resolution | 720p, 1080p, 1440p, real 4K, 16:10, 21:9 and 1024×576 recovery. A 4K window clamped by the OS is not a pass |
| Window and text | Maximize, fullscreen Keep/Revert and live resize. Text at 100, 125, 150 and 200%. Windows DPI 100–200% and moving between monitors |
| Screens | Every screen at 720p and 4K in both languages, the densest also at 200% |
| Input | Mouse, keyboard only, Xbox and DualSense, hot-plug, focus loss and radio isolation |
| State | Whole roster, pending and failed preview, dirty draft, recording or save failure, crash and disconnected controller |

Walk Home → vehicle → conditions → Fly → Pause → Settings → Resume → Home with keyboard and gamepad. Check that simulation ticks do not advance in Pause. Then verify a fresh Windows export at native 4K.

First-time users: at least three people select a vehicle, edit conditions, find Controls, change language, return from Pause and switch aircraft mid-flight. Target at least 90% unassisted completion and no critical loss or resume error.

### Performance and release

Optional glass and motion may add at most 1 ms at p95, measured over at least 300 warm frames on the same host, scene and resolution. Measure native first feedback and selection stalls too. A catalog selection must run one Home layout: [`test_home_selection_refresh.gd`](../../app/tests/test_home_selection_refresh.gd). [Menu performance](menu-performance.md) owns idle and paused cost.

## 11. UI-30 audit repairs

Rules for every repair:

1. Recovery comes before polish. No route may leave the simulation paused without a visible screen or calibration card.
2. Browsing never overwrites a saved choice as a side effect.
3. One interaction pattern per control type. The label says what happens.
4. Use the space where the user compares content.
5. Every visible surface joins the shell's stack, theme, text scale and translation.

A mid-flight aircraft switch takes at most three activations from Pause. Every current vehicle shows in the Hangar without scrolling at 1080p default text. Re-capture each closed finding with the same [audit case](../research/menu-investigations/UI-30/README.md).

| Repair | Delivered | Open |
| --- | --- | --- |
| UI-31 · Recovery | [Evidence](../research/menu-investigations/UI-31/README.md) | Native device and visual qualification |
| UI-32 · Persistence | [Evidence](../research/menu-investigations/UI-32/README.md) | Keep legacy preference files readable |
| UI-33/34 · Flight selection | [Vocabulary](../research/menu-investigations/UI-33/README.md), [Pause switch](../research/menu-investigations/UI-34a/README.md), [catalog](../research/menu-investigations/UI-34b-d/README.md) | Large-text details card, blocked-Fly explanation and favourite builds through the trial route |
| UI-35 · Dialogs | [Modals](../research/menu-investigations/UI-35/README.md), [wide canvas and fades](../research/menu-investigations/UI-35c/README.md) | VC-2/9/10, dirty-draft confirmation, composited contrast and focus in every dialog. One dismiss action, scrolling body, primary action last, height ≤88% of the canvas. Escape releases the field, then the popup, then confirms a dirty draft |
| UI-36/37 · Settings and overlays | [Settings](../research/menu-investigations/UI-36/README.md) | Common units, onboarding, staged weather, overlay text at 150/200%, translated vehicle Pause, rotorcraft arming |
| UI-38 · Acceptance | | Re-run the audit on native Windows at 1440p, 4K and 21:9, with owner review and first-time-user logs |
| UI-39 · Vehicle catalog | [Decision](../decisions/aircraft-authoring.md#home-lists-every-vehicle-the-aircraft-catalog-stays-aircraft-only), [switching](instant-home-vehicle-switching.md) | Native 4K and 720p framing for cars, quad and blimp |

**UI-40** delivered its first pass of Pause, accident card, paint panel, player text, Settings, Help, Workshop tabs, Hangar and wind presets. The [step matrix](../research/menu-investigations/UI-40/README.md#91-estado-de-implementación), [specification](../research/menu-investigations/UI-40/redesign.md) and [owner decisions D-1…D-9](../research/menu-investigations/UI-40/README.md#10-decisiones-pendientes-del-dueño) are in Spanish. Still open:

| Step | Open work |
| --- | --- |
| UI-40a | Scope labels, airborne relaunch (D-4) |
| UI-40c | Change skin from Pause and Workshop |
| UI-40d–e | Solver path still shown in Pause, shared `Widgets.help()` on other screens |
| UI-40f–g | Units in Interface, one switch style everywhere, scenery import as a shell screen |
| UI-40h, UI-40j | Link from Help to Radio & controls, explained Workshop presets, color picker, Library as a screen |
| UI-40l | Single first-flight hint and HUD radio only with radio input (HUD owner) |
| UI-40m | Acceptance with people |
| UI-40n | Full destination menu (D-6) |
| UI-40o-2 | Hangar thumbnails, favourites, and a trial with 50 and 200 entries |
| UI-40p | "Not configured or not calibrated" state in the input chip |
| UI-40q | One Field & weather center. Wind "on restart" from Pause needs the simulation owner: [`flight_session.gd`](../../app/sim/flight_session.gd) accepts new weather only at tick zero |
| UI-40r | With the camera and HUD owners |

Optional background blur needs matched GPU, CPU and memory measurements with opaque and reduced-motion controls. Safe-margin controls are not implemented.

## Delivered steps

| Step | Evidence |
| --- | --- |
| UI-20, UI-20-R1/R2 | [Audit](../research/menu-investigations/UI-20/README.md) · [references and licenses](../research/menu-investigations/UI-20-R2/README.md) |
| UI-21 | [Shared screens](../research/menu-investigations/UI-21/README.md) |
| UI-22…26 | [Shell and display recovery](../research/menu-investigations/UI-22-26-R1/README.md) · [native 720p–4K matrix](../research/menu-investigations/UI-25-R2/README.md) |
| UI-23-R4/R5 | [Live reflow](../research/menu-investigations/UI-23-R4/README.md) · [theme and layout cost](../research/menu-investigations/UI-23-R5/README.md) |
| UI-28-R3 | [Feedback, mute and focus](../research/menu-investigations/UI-28-R3/README.md) |
| UI-29-R3 | [Navigation and visual review](../research/menu-investigations/UI-29-R3/README.md) |
| UI-05-R2/R3 | [Model reuse](../research/menu-investigations/UI-05-R2/README.md) · [asynchronous loading](../research/menu-investigations/UI-05-R3/README.md) |

Whole-game volume belongs to [AUD-12b](audio-realism.md) and overlays to [UI-27](flight-overlays.md). Retire this page into [MENU-PLAN](../MENU-PLAN.md) once acceptance is complete.

<a id="12-home-to-flight-loading-ui-34c-and-dt-11a"></a>
<a id="selected-preparation-while-home-is-visible"></a>
<a id="acceptance-and-stop-conditions"></a>

UI-34c and DT-11a live in the [Home-to-flight loading contract](home-to-flight-loading.md), including [preparation while Home is visible](home-to-flight-loading.md#selected-preparation-while-home-is-visible) and [acceptance](home-to-flight-loading.md#acceptance-and-stop-conditions).
