# AE-00-R2 · What the Workshop actually carries into flight

**11 December 2026, Bogotá** · [Source 17f6ee2e](https://github.com/bultodepapas/OpenRCsimulator/commit/17f6ee2ec0837edb33b856741c8e8c661d6a7593) · [Delivery plan](../../../plans/workshop-experience.md) · [Acceptance cards](../../../plans/workshop-qualification.md) · [Diagnostic](../../../../research/aircraft-editor/AE-00-R2/workshop_journeys.gd)

**Recommendation.** Repair the family lookup and recovery path first. A player can paint and save every selectable base in this sample, yet two fresh airplane snapshots fail compatibility and the blimp cannot write a recovery snapshot. On Electric 6S, applying Twin Ribbons changes a working airborne trial into a refused one.

## Test scope

Linux x86-64, official `4.8.beta2.official.cafc17a19`, headless, Dummy audio, reference GDScript physics. The engine reported that the native stage was unavailable at launch. The diagnostic used English, a requested 1920×1080 root and a 150% text case. It checks scene state and control visibility. No fresh GPU image, actual display size, FPS gain, native parity, physical measurement or pilot acceptance follows from this run. The [setup](../../../media/ui-workshop-setup.png) and [appearance](../../../media/ui-workshop-appearance.png) images were reviewed as prior design references. A local display could not initialize.

The separate diagnostic completed **95 assertions, 84 passed and 11 failed**. The checked process exited 1 with zero engine errors and two native fallback warnings. This is an intentionally red baseline. Each failed assertion below is attributed once. Several share a cause. The code references use line numbers from the pinned tree.

| Observed behavior | Failed assertions | Reproducer and source | Next gate |
| --- | ---: | --- | --- |
| Electric 6S and MoonRunner painted drafts exist but fail compatibility | 2 | Apply blue to the first paint region, explicitly flush, read back. Both report a missing customization companion. [Draft store](../../../../app/workshop/draft_store.gd) 157–166 and 508–524 queries the base registry, unlike [trial](../../../../app/workshop/trial.gd) 58–85. [Restore UI](../../../../app/ui/workshop.gd) 3637 and 3671 checks compatibility | F1 |
| Electric 6S Twin Ribbons has no preview pool and refuses Test fly | 2 | Both entries freeze. [Preview](../../../../app/ui/workshop_preview.gd) 1292–1317 and [flight](../../../../app/main.gd) 1248–1265 look up the base companion again. [Builder](../../../../app/render/airplane.gd) 143–163 already resolves the verified overlay. Jensen with the same preset and Electric 6S with an empty smoke list both fly and return | F2 |
| Blimp recovery fails before first save and after named save | 2 | Paint, scale to 0.6, flush. [Draft encoding](../../../../app/workshop/draft_store.gd) 332–352 calls [fixed-wing export](../../../../app/workshop/bundle.gd) 224–267. Save, rename and flush again. [UI](../../../../app/ui/workshop.gd) 3531–3550 compares with the recipe-only version instead of [family dispatch](../../../../app/workshop/compiler.gd) 152–164 | F3 |
| Blimp comparison and precision disagree with its data | 2 | The formatter returns `0.00` for the synthetic 0.001 kg / three-decimal input. All values fails the family-specific comparison check. [UI](../../../../app/ui/workshop.gd) 2064–2070, 2127–2132 and 3012–3045 vs [airship summary](../../../../app/workshop/airship_compiler.gd) 224–247 | F5 |
| A valid refusal is hidden | 1 | Select Runway on MoonRunner, compact View, Test fly. No flight starts, the reason mentions landing gear and the trial button remains visible, but the status label is hidden. [UI](../../../../app/ui/workshop.gd) 551–558, 586–623, 638–645 and [host](../../../../app/app_root.gd) 3994–3999 | F4/F7 |
| Two smoke controls give surprising results | 2 | Alternating Tips stays amber/blue at ticks 0, 120 and 240 under constant request. With Pastel Cloud, adding a fifth color changes 1.1 s to 0.5 s. [Preset and palette edits](../../../../app/ui/workshop_customization.gd) 508–520, 740–769 and [scheduler](../../../../app/render/smoke/profile_smoke_schedule.gd) 267–288, 332–343 | F8 |

The two smoke assertions encode proposed product expectations. The underlying behavior is observed. The name “Alternating Tips” could also be changed if a fixed two-color design is intentional. There is no random failure or measured particle timing claim here.

**Controls and limits.** All 11 stock cases compiled, accepted the first registered solid region, saved a named record and read back its presentation. Ten fixed-wing exports produced bytes. Blimp export refused a non-fixed-wing ID. These export observations sit outside the assertion count. This probe directly invokes autosave and recovery preflight in one process. It does not establish restoration through a real restart, power-loss durability, every alternate paint, actual emission or a global smoke-off run.

## Selectable fleet

[Catalog](../../../../app/app_state/aircraft_catalog.gd) 23–184 and 193–283, [Library filter](../../../../app/ui/workshop.gd) 2487–2496, [generated descriptors](../../../../app/data/workshop/), [registry](../../../../app/data/aircraft_customization.json), [overlays](../../../../app/data/aircraft_customization_overlays/) and [airship presentation](../../../../app/data/airships/rc-blimp-5m-presentation.json) were reconciled against the diagnostic.

- **14 fixed-wing descriptor files** cover 13 current technical configurations plus historical `skywalker-x8`. The three hidden finite-glow configurations use the Jensen visual. The stock picker exposes 10 airplanes and adds the blimp through its own provider. The X-Cell rotorcraft has a separate route. File count cannot close the twenty-airframe onboarding gate.
- **Nine base visual records and two overlays** include the historical X8 visual. The overlays are Electric 6S and MoonRunner. The blimp derives its own descriptor and defaults to Tiburón Blanco. All counts below apply to the stock Workshop base.

**Reading the table.** Each registration mount below accepts up to 12 characters subject to glyph checks. Smoke counts are authored show/source outlets. Lighting is the number reported available by the preview when all 13 custom zones were requested. The final column lists exposed compiler transform flags. It excludes measured-component eligibility and any guarantee that a combination qualifies to fly. “Controls” includes the three individual conventional throws on these airplanes.

| Base | Solid regions | Registration | Smoke | Lights | Transform flags |
| --- | --- | --- | --- | --- | --- |
| Ugly Stick | Body, wing, tip, tail | Yes | 4/1 | 11 | Scale, weight, power, tank, controls |
| Ugly Stick Electric 6S | Body, wing, tip, tail | Yes | 3/0 | 11 | Controls |
| Extra 300S | Body, wing, tip, tail | Yes | 3/0 | 11 | Tank, controls |
| Extra 300 EP | Body, cowl, wing, tail | No | 0/0 | 11 | Controls |
| Twin Porter | Ivory, navy, orange | No | 0/0 | 11 | Controls |
| P-51D Mustang | Body, wing, tip, tail | No | 4/1 | 10 | Tank, controls |
| F4U Corsair | Body, wing, tip, tail | Yes | 4/1 | 11 | Tank, controls |
| Vantage Jet | Body, wing, tail | No | 4/0 | 11 | Tank, controls |
| Turbo Lumber | Body, wing, tip, tail | Yes | 3/0 | 10 | Controls |
| MoonRunner X99 | Body, wing | No | 0/0 | 11 | None of the sampled flags |
| RC blimp | Envelope, fins, gondola, stripe, pods, rudders | Yes | 0/0 | 13 | Scale, weight, power, fin travel |

**Missing fittings.** Eight airplanes reported no dorsal or ventral strobe. P-51 lacked those two and its belly strip. Turbo Lumber lacked tail navigation and left/right strobes. The blimp reported no missing zones. Check [rig capability semantics](../../../../app/render/lighting/aircraft_lighting_rig_3d.gd) 399–450. A valid profile with a missing fitting is a supported partial result. The report does not establish that each bulb looks attached at every distance or that a scene light received power or a shadow budget.

## System inventory and integration risks

| Area | What exists at this revision | What still needs a decision or test |
| --- | --- | --- |
| Entry, history, editing | [Workshop host](../../../../app/ui/workshop.gd) with six pages, Library, Creator, numeric buffers, 32 history entries and compact View/Edit. [Root](../../../../app/app_root.gd) 3898–3934 accepts Home and eligible Pause | [Home](../../../../app/ui/home.gd) 1135–1136 distinguishes selected activities from the remembered aircraft. Root uses the aircraft ID. Exercise Home blimp and truck selections before changing routing |
| Paint, skins and Home | [Stock paints](../../../../app/data/vehicle_paints.json), [Corsair manifest](../../../../app/data/aircraft_models/f4u-corsair-250.json) with 13 livery records, [11 kit entries](../../../../app/assets/skin-kit/models.json) including HX-700, [custom import](../../../../app/ui/skin_tools.gd) and [four blimp skins](../../../../app/vehicles/airship/airship_catalog.gd) | [Workshop preview](../../../../app/ui/workshop_preview.gd) 168–187 calls the default builder. Home skin, stock GLB choice and Workshop region override need distinct identities. Avoid silently baking a Home preference into a variant |
| Color and print | [Inspector](../../../../app/ui/workshop_customization.gd) 7, 75–116 and 522–527 has seven swatches, Stock and an eight-digit input. Smoke has a picker. [Presentation](../../../../app/workshop/presentation.gd) supports solid paint, registered text and opaque six- or eight-digit paint | Expose the shared picker in Appearance. Preserve raw invalid fields and the source texture. Test glyphs, supported slots and per-instance material isolation |
| Lights and FX | [Lighting profile](../../../../app/render/lighting/lighting_profile.gd) has inherit, disabled, five named looks plus Custom, eight patterns, four reactive signals, up to 32 cues / 14,400 ticks and two enabled effects. [Sequence editor](../../../../app/ui/workshop_lighting_sequence.gd), [physical LED work](../../night-flight-lighting/physical-led-qualification-2026-12-03.md) and [scene budgeting](../../../../app/render/lighting/lighting_scene_budget.gd) already exist | Preview 429–435 supplies exposure and effect permission. [Flight](../../../../app/main.gd) 1619–1630 also supplies reactive signals. Compare on matching inputs before promising parity |
| Smoke and audio | Nine presets, up to eight palette colors, ribbon/cloud/fan and hold/burst/pulse. Correction from [AE-00-R3](../AE-00-R3/README.md) · Three show entries plus one source applies to v1. Versions 2–4 allow eight registered entries with at most four enabled. Stationary and six-second illustrative pass share a 240 Hz presentation playhead with lights. [Mechanical audio](../../../servo-retract-audio-implementation.md) follows real motion | Keep source vs show separate. [Transfer](../../../../app/workshop/profile_transfer.gd) 71–78 and 134–136 emits mechanical audio and source-policy reasons that the UI label map at 3258–3277 does not fully name |
| Setup, trial, analysis | [Parameters](../../../../app/workshop/parameters.gd), [mass edits](../../../../app/workshop/mass_edit.gd), [airship compiler](../../../../app/workshop/airship_compiler.gd), [bounded experiments](../../../../app/workshop/experiments.gd) and [start qualification](../../../../app/workshop/start_qualification.gd) | Fixed-wing scale limits 10–500% apply only where supported. Blimp 40–200% uses a different law. The selected battery and wind can differ from a normal session. Root 3924–3929, 3982–3995 and 4260–4268 use different sources. [Airship activity](../../../../app/vehicles/airship/airship_scene.gd) 93 and 432 initially chooses [calm](../../../../app/vehicles/airship/airship_hud.gd). Verify the displayed context against the installed one |
| Library and trial return | Immutable revisions, 96-character names, 256 favorites, filter and fuzzy search, unavailable records, thumbnail cancellation, backups, trash, profile transfer and bounded JSON. Root 4034–4074 and 4309–4358 restores the previous screen stack and world | Trial eligibility, recovery, readback and sharing are distinct. Preserve conflict detection and explicit return on startup failure. Verify paused audio, trace and [statistics exclusion](../../../../app/app_root.gd) at 4423 |
| Creator | [Wizard](../../../../app/ui/aircraft_creator.gd) supports STL, GLB, ClearView and Phoenix with separate installation, source, draft and candidate paths. Imported material or one solid color. A [published revision](../../../../app/workshop/creator/published_trial.gd) still has its own start gate | **Source risk** at Workshop 2305–2335 and 2787–2793 with Root 5419. A Creator close can precede a canceled stock or trace guard. Reproduce under F6. No permanent data loss established |

## Reproduction

Use the [tool guide](../../../TOOLS.md#aircraft-workshop) and [checked-runner rules](../../../tools/shared.md#one-godot-script). The following Bash example assumes an unenrolled Linux host without a configured pool. Use a disposable data directory with a normalized absolute path. The diagnostic writes only isolated test variants and temporary app state there. The caller owns cleanup after retaining the reports.

```sh
set -eu
engine="$(app/get-godot.sh)"
python3 tools/godot/run_checked.py --timeout 1000 -- "$engine" --headless --path app --audio-driver Dummy --import
python3 research/aircraft-standardization/build_models.py --check
python3 research/aircraft-standardization/build_customization.py --check
python3 research/aircraft-editor/build_descriptors.py --check
python3 research/aircraft-standardization/test_customization.py
python3 research/aircraft-editor/test_descriptor_checkout.py
probe="$PWD/research/aircraft-editor/AE-00-R2/workshop_journeys.gd"
python3 tools/godot/run_checked.py --timeout 90 -- "$engine" --headless --path app --audio-driver Dummy --check-only --script "$probe"
data="$(mktemp -d)"
XDG_DATA_HOME="$data" OPENRC_WORKSHOP_PROBE=isolated python3 tools/godot/run_checked.py \
  --timeout 180 --require-text 'AE-00-R2 complete' -- "$engine" --headless --path app \
  --audio-driver Dummy --script "$probe"
```

On this baseline expect the last command to exit 1. Read `engine.log` through the completion marker and `report.json` for errors and warnings. Treat missing completion, a different failure signature or a script error as a separate investigation. Counts depend on the current roster and successful branches. As fixes land, promote the individual assertions into their owning suites and compare outcomes by name.

### Existing checks and repeatability

All three generator checks passed. The customization and checkout tests passed 18 and 8 tests respectively. The [suite ledger](suites.csv) records 60 distinct scripts under [app/tests](../../../../app/tests/), including 42 with `workshop` in their name and 18 adjacent suites. All 60 passed on their final checked run. [Start assessment](../../../../app/tests/test_workshop_starts.gd) reported 471 checks on 22 frozen variants. This includes technical half-power assessment and runway refusals. The stock editor exposes two choices.

For each ledger row, run `python3 tools/godot/run_checked.py --timeout "$timeout_s" -- "$engine" --headless --path app --audio-driver Dummy --script "res://tests/$script"` with a fresh absolute `XDG_DATA_HOME`. The ledger keeps the checked verdict, exit, warnings, errors and SHA-256 of the original per-attempt report as a receipt. Paths, timestamps and run IDs make those hashes run-specific. Compare verdicts and inputs across machines. These focused source checks exclude full CI, the optional abrupt-writer campaign and fresh package testing.

**Earlier attempts.** The cold asset import exceeded 240 s and a preliminary parse before it finished could not preload scenery. A longer checked import and subsequent parse passed. Six initial suites failed with a data root containing a parent-directory segment. Preview reported zero failed assertions but the runner caught two cleanup errors. Staging, interruptions, Creator publication and two skin suites also failed. All six passed unchanged using clean `mktemp -d` roots. Treat the path sensitivity as a harness observation. The initial lighting probe bypassed version promotion and left the profile inherited. The committed diagnostic goes through the panel's own commit path and checks that 13 requested zones were reported. Only the corrected results are counted.

### Integration update

The plan branch includes [aa864511](https://github.com/bultodepapas/OpenRCsimulator/commit/aa8645113c5dc299ae110422e3ba7bc65da78bc5). The delta from the suite baseline added documentation and unrelated tests without changing production code or the 60 selected scripts. The three generator checks, both Python suites and the journey diagnostic were repeated after the fast-forward. The ordered pass, failure, capability and export observations matched exactly, with the same 11 failed assertions. The [URANIO report](../../menu-investigations/2026-12-12-menu-performance/README.md) and [measurements](../../menu-investigations/2026-12-12-menu-performance/uranio-workshop.json) establish a useful control. After a same-size Creator return on RTX 3060 Ti Forward+ at 1920×1080, the stationary child update indicator went from 12/12 to 0/12 while playback retained 12/12 updates. Root draws continued. Day, orbit and night child texture hashes matched. This result belongs to that recorded fixture and hardware. P3 protects it and targets unmeasured cases such as other hosts and compact transitions.
