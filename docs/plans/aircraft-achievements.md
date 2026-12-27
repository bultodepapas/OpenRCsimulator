# Aircraft achievements and exclusive finishes

> **Proposal** · [Original design and evidence](https://github.com/bultodepapas/OpenRCsimulator/blob/582621abca109bb775380b7e49a334680293fdc9/docs/plans/aircraft-achievements.md). Use the [plan index](README.md#proposed-features) for dependencies and scope.

**UI-FS-07 · Proposed implementation · 12 December 2026**

[Statistics upgrade](https://github.com/bultodepapas/OpenRCsimulator/blob/582621abca109bb775380b7e49a334680293fdc9/docs/plans/flight-statistics-upgrade.md) · [First four materials](earned-aircraft-finishes.md) · [Five proposed effects](aircraft-effects.md) · [Visual references](https://github.com/bultodepapas/OpenRCsimulator/blob/582621abca109bb775380b7e49a334680293fdc9/docs/research/earned-finishes-2026-12-12.md) · [Statistics audit](https://github.com/bultodepapas/OpenRCsimulator/blob/582621abca109bb775380b7e49a334680293fdc9/docs/research/flight-statistics/2026-12-12-achievement-audit.md) · [Parent acceptance criteria](flight-statistics.md#11-measurable-acceptance-criteria) · [Owners](../TRACKS.md) · [Project priorities](../../ROADMAP.md)

A pilot returns to Home with nine successful Corsair landings. On the next flight they make one controlled touch-and-go, then abandon the approach and return home. Once the statistics save succeeds, the aircraft card reads **Gold earned · 10 successful landings**. The pilot can inspect the finish, equip it or keep flying in their current paint. The other aircraft still have their own totals.

[Rewards](#the-first-four-finishes) · [Save behavior](#progress-and-files) · [GLB capacity](#raise-the-glb-limit-and-keep-the-gallery-independent) · [Delivery sequence](#delivery-sequence) · [Acceptance cards](#acceptance-cards) · [Other aircraft and blimp](#beyond-the-first-corsair)

Start with this complete journey. A second copy of the flight detector or a separate writable inventory would give us two ways to disagree with Statistics. Use the existing local history for all four initial rewards once [saved identity, recovery and metric checks](https://github.com/bultodepapas/OpenRCsimulator/blob/582621abca109bb775380b7e49a334680293fdc9/docs/plans/flight-statistics-upgrade.md) pass. The [executable audit](https://github.com/bultodepapas/OpenRCsimulator/blob/582621abca109bb775380b7e49a334680293fdc9/docs/research/flight-statistics/45229b16-review.md) shows why a valid file and a displayed total alone cannot authorize paint.

**Five additional designs are selected.** [Sun Eater](aircraft-effects.md#e1-sun-eater) leads The Last White Bird, The Pilot Inside, Reactor Green and Private Thunderstorm. The [separate engineering plan](aircraft-effects.md) owns their visual effects, new geometry reviews, fallbacks and qualification. Their [trial thresholds](aircraft-effects.md#e7-proposed-achievement-bindings) remain open. Sun Eater can enter optical prototyping now. Gold remains the first production check of saved access.

## The first four finishes

Each row is independent and uses the same pilot's retained lifetime records for `f4u-corsair-250`. The thresholds are inclusive. A pilot with 20 hours gets both time finishes, even if they have never equipped Diamond.

| Finish and proposed paint ID | Exact condition | Art direction for the F4U |
| --- | --- | --- |
| **Gold** · `earned_gold` | 10 successful landings, M5 | Mirror-polished warm gold. A bright glint travels over the cowl and gull bends. Ten satin tail cuts and two ink bars remain legible at different scales. |
| **Diamond** · `earned_diamond` | 5 airborne hours, M1, 4,320,000 ticks | Clear crystal coating with a recessed layer of cut facets. A white front reflection floats over small spectral flashes. Dark underside lozenges show the bank. |
| **Liquid Metal** · `earned_liquid` | 20 airborne hours, M1, 17,280,000 ticks | Broad moving ripples bend silver reflections. A current splits at the cowl and curls around the gull elbows. The graphite belly and panel seams stay fixed. |
| **Lava** · `earned_lava` | 20 fully observed flights ending in a crash | A slow incandescent current splits around black basalt islands. Orange branches cool behind moving white-hot cores. Pale tips stay distinct. |

**Gold follows the existing landing definition.** One full stop or one confirmed touch-and-go earns one landing. A bounce, first contact or unresolved approach earns zero. A valid touch-and-go survives a later accident. No streak requirement. Training goals for consecutive clean stops remain separate.

**Lava is a collection extra.** Count each distinct `kind=flight` record with `outcome=crashed`, `complete_observation=true` and positive credited airborne time once. A ground-only spawn accident has no such flight. A survivable gear-up slide, component damage, Restart and a process interruption cannot qualify by themselves. Escalation that closes the flight as crashed counts once. This differs deliberately from the broader M7 accident count. Show both definitions in Statistics. Use “20 flights ended in a crash” in the gallery.

The first release fixture gates these four paints. Admit each of the five additional effects independently after its own review. Lava is the sole exception for accidents under [R11](flight-statistics.md#optional-practice-and-recognition-p1). Keep Lava out of the mastery percentage, pinned goals, reminders and accident presentation. Make its condition discoverable on request. Never invite a pilot to crash or celebrate the impact. A collector still has an incentive to crash deliberately. During testing, ask what they would do at 19. If it changes how they fly, test a separately versioned alternative that counts 20 flights ending in either a clean stop or a crash. That changes the condition and stays outside the baseline.

## What the pilot sees

1. **Home → Aircraft → Paint.** Show the current scheme in the preview and preserve the delivered ordering in the picker. Add an “Earned finishes” group after stock options with a thumbnail, lock icon, condition, exact progress and a link to this aircraft's lifetime statistics. Locked cards are focusable for inspection. Only unlocked cards can request a try-on and save. Confirm the selection after authorization, preview validation and a successful preference write. There is no automatic repaint.
2. **Statistics → Aircraft → Achievements.** Show the model, lifetime scope and saved totals even when the nearby statistics filter is set to Session. A short breakdown can say “7 of 10 · 4 stops + 3 touch-and-goes”. For time use whole elapsed seconds rounded down and a fractional final second when needed. Never show 100% on a locked card. Unsupported measurements show “Landing detection unavailable for this model” with no empty progress bar.
3. **During flight.** Leave the HUD and controls alone. Pause can show a clearly labelled live estimate and “Pending save”. After the flight, show at most one optional summary on Home with “View finishes” and “Later”. Unlock messages and the single optional tracked goal default off. Turning them off preserves counting and access. Group simultaneous unlocks. On upgrade, populate the gallery silently.
4. **Comprehension.** Use the existing translation and focus systems. Example pairs are “Earned” / “Desbloqueada”, “Pending save” / “Pendiente de guardar”, “Successful landings” / “Aterrizajes exitosos”. Provide a label and a distinct pattern for each finish. Preserve controller focus on return, reduced motion and the user's text scale. No new popup during a crash, replay or save recovery.

At six airborne minutes per flight, Diamond takes 50 flights and Liquid takes 200 on one aircraft. Treat these as examples, not average pilot behavior. A first-landing stamp and one-hour and ten-hour marks in the logbook can make the long stretch visible without another set of textures.

## Progress and files

### Reuse the profile

| Location | Owner and contents |
| --- | --- |
| `user://flight_statistics/snapshot_a.bin` and `snapshot_b.bin` | Existing [store](../../app/statistics/store.gd). Its verified, fence-safe history is the only durable proof. Keep the current lock, checksums, recovery, deletion receipts and pilot ID. Never load a slot directly from the menu. |
| `user://settings.cfg` | Existing [preferences](../../app/app_state/preferences.gd). Reuse `[liveries]` for the requested paint per aircraft. Add a small optional `[achievements]` section for display choices only. |
| `res://data/aircraft_achievements.json` | Proposed packaged, versioned rules. Each definition binds one stable rule ID to a catalog aircraft, a metric, an integer threshold, a paint ID, an optional tracking flag and localized copy keys. No scripts or user-provided paths. |
| [Vehicle paints](../../app/data/vehicle_paints.json) | Stock artwork and bindings. Availability is resolved separately. An installed texture cannot confer ownership. |

Example of settings after a pilot chooses Gold and opts into messages. Existing preferences must survive a round trip.

```ini
[liveries]
f4u-corsair-250="earned_gold"

[achievements]
show_messages=true
tracked_rule="f4u.diamond.v1"
```

Example rules for a content test. Use a closed metric enumeration, resolve copy through the stable rule ID and reject duplicate bindings. Every reserved paint must have exactly one valid rule for its aircraft. Treat malformed or missing rules as unavailable. A missing catalog must never turn an earned paint into ordinary stock.

```json
{
  "version": 1,
  "aircraft_id": "f4u-corsair-250",
  "rules": [
    {"id":"f4u.gold.v1",    "metric":"landings",        "min":10,       "paint":"earned_gold",    "track":true},
    {"id":"f4u.diamond.v1", "metric":"airborne_ticks",  "min":4320000,  "paint":"earned_diamond", "track":true},
    {"id":"f4u.liquid.v1",  "metric":"airborne_ticks",  "min":17280000, "paint":"earned_liquid",  "track":true},
    {"id":"f4u.lava.v1",    "metric":"crashed_flights", "min":20,       "paint":"earned_lava",    "track":false}
  ]
}
```

Pin the meaning of each released rule. Preserve old IDs and their original earning paths when adding harder variants. Keep the raw catalog ID captured on launch. Apply only [reviewed identity aliases](../../app/statistics/aircraft_identity.gd) within their namespace. Production uses bare IDs. A synthetic `stock:` ID, display name, shared mesh, manufacturer, or copied build cannot join two aircraft's totals. A repainted plane retains its progress.

### Derive access from a confirmed save

1. **Admit the activity once.** Accept player-controlled stock launches through Home, including air starts, Natural Random and failure practice under their recorded context. Restrict release one to the F4U. Count accepted simulator time regardless of frame rate. Pauses, ground support, crash presentation, background menus and unobserved gaps add nothing. Exclude trials, sandbox restores until Restart, scripted or automated runs, replays, companions and imported variants. Fix [admission and profile gaps](https://github.com/bultodepapas/OpenRCsimulator/blob/582621abca109bb775380b7e49a334680293fdc9/docs/research/flight-statistics/2026-12-12-achievement-audit.md#repair-order) first.
2. **Reduce the saved record set.** Extend [the reducer](../../app/statistics/reducer.gd) with a shared pure contribution function. Compute only the three achievement metrics, grouped by canonical aircraft, once on verified open or recovery. Include confirmed time and M5 from the acknowledged prefix of active or interrupted records. Apply the stricter completion rule only to Lava. Use the [tick conversion and historical coverage policy](https://github.com/bultodepapas/OpenRCsimulator/blob/582621abca109bb775380b7e49a334680293fdc9/docs/research/flight-statistics/2026-12-12-achievement-audit.md#time-at-the-threshold). Preserve raw values for history.
3. **Publish after commit.** Add a service-owned immutable view with pilot, open-instance token, durable store generation, rules version, availability, totals and earned IDs. Prepare a matching projection from each detached candidate during the existing write pass. Release it on the main thread only after successful worker join or synchronous commit. Share this publication path with recovery, reset and deletion. Discard obsolete callbacks by token and generation. Never read worker-owned data before join. A current save for the previous aircraft still belongs to that aircraft. An active record replaces its previous contribution. It never gets added twice. Use a fresh open token after recovery even if a backup has the same or a lower generation.
4. **Separate persistence from display.** Bind progress to the last confirmed view. A flight event, dirty bit, sequence, live summary or preference cannot grant a paint. Compare earned sets for one optional end-of-flight message, coalescing changes from checkpoints since launch. On cancellation resume with provisional growth only. On discard recompute from the last confirmed view. On ambiguous publication freeze changes until a verified reopen. While a publication is uncertain, retire earned tokens and block new selection or launches with those tokens until reconciliation. No toast for snapshots already present at open, resets, loads or recovery.
5. **Keep work out of the flight loop.** Do not add an achievement step observer, a physics callback, a serializer or a texture load to the tick path. Pair projection with existing validation off the main thread for large histories. At first support a single linear fold with bounded per-aircraft output, no history copies or sorting. If measurements require incremental updates, retain uncapped totals, subtract the prior active contribution before adding its replacement and compare every result with a full rebuild. Keep thresholds and UI orchestration in GDScript. If profiling identifies a material cost in bulk reduction, compare a native C++ batch against the pure reference on the exact same records before committing to a new native interface.

### Recovery, deletion and portability

| Action | Expected behavior |
| --- | --- |
| Upgrade from a valid older profile | Compute the four rewards from eligible records already present. No fabricated dates or retroactive claims of undocumented conditions. No new schema or save file required for the first four. |
| Reset session, aircraft counters or pilot counters | Keep finishes and lifetime progress. Starting a session never generates an unlock by itself. |
| Delete one aircraft's history | Preview the affected finish names and state that they will lock again. Cancel is initially focused. After the deletion fence commits, invalidate the old view and recompute only from verified survivors. Other aircraft keep their progress. |
| Delete all pilot history | Remove all derived access. Leave the separate settings, builds, recordings, radio profiles and imported skins intact. A saved locked preference resolves to factory without rewriting the file. When access is earned again, keep the current preview until an explicit selection or the next normal preference load. Explicitly choosing a different paint replaces that preference. |
| Read-only store, lock contention, unavailable survivors or future schema | Protect data. For release one, temporarily disable earned selection and render factory for an earned request until exclusive access and verification return. Show “Progress unavailable”, preserve ordinary choices and never overwrite the profile. Only supported, verified, fence-safe read-only history may be displayed. Incompatible payloads expose no records or aircraft names. |
| Missing art, damaged slot or interrupted upgrade | Keep entitlement separate from rendering. For a verified grant try a qualified static rendition of the same ID, then clean factory. Skip both earned renditions if verification is lost. Explain any history loss after verified recovery. Never bypass a deletion fence, trust a cached grant or combine two slots. |

This is a local collection. A settings edit or a copied `.orskin` cannot unlock an official ID through supported game paths. A modified executable or rewritten local history is outside that guarantee. Keep direct downloads fully functional offline. The [Steam proposal](https://github.com/bultodepapas/OpenRCsimulator/blob/c5eb5e09e58bccc3c9bcc92ded1ba87bf6bd7d39/docs/plans/desktop-installation/steam.md) defers platform achievements and Cloud. Any later bridge needs explicit account binding, deletion semantics and separate opt-in. Never import platform flags as local proof.

## Paint and Workshop integration

### Raise the GLB limit and keep the gallery independent

**Plan for 32 model-based liveries per airframe.** The [F4U-20 upgrade](../research/f4u-corsair/F4U-20/README.md) already raised the project limit from 8 to 16. It bounds the optional GLB list in a v2 manifest. The gallery already merges that list with registry paints and custom kits. Give the gallery room for more than 32 entries. Model count, gallery size and loaded textures have different costs.

| Choice | What changes | When to use it |
| --- | --- | --- |
| Four new GLBs | 13 → 17 GLBs. Each includes the aircraft, import sidecar and separate hash. The authoring pipeline and manifest identity change. | A specific finish requires an independently authored material setup that the stock paint path cannot reproduce on the same rig. |
| Four registry paints | 13 GLBs plus four paints give 17 choices before custom skins. Keep the verified Midnight model, default hash and generated manifest. | Recommended for these four. Test one finish on the actual mesh before producing the remaining maps. |
| Mixed | An individual earned finish may migrate to a GLB while retaining its rule and paint ID. Only one provider can own each ID at a time. | A comparison on Low and high settings shows a meaningful improvement worth the additional package cost. |

The [13 current GLBs](../../app/assets/aircraft/f4u-corsair-250/) total **262.74 MiB** in the source tree at the audited commit. The median is 20,415,824 bytes. Four copies at that size would add about **77.88 MiB** before imports. This is a sizing example. Measure the actual exported size, first-use time and peak memory of each prototype before choosing. The [export plugin](https://github.com/bultodepapas/OpenRCsimulator/blob/582621abca109bb775380b7e49a334680293fdc9/app/addons/aircraft_contract/export_plugin.gd#L52-L55) keeps GLBs and sidecars as proof alongside imported scenes. F4U-20 recorded 714 MB of imported scenes for its 13 schemes. The raw source estimate excludes that cost. Raising a validator constant alone ships no extra models.

**07c.1 · AS and F4U, independent capacity change.** In a separate change raise `LIVERY_LIMIT` in [Python generation](https://github.com/bultodepapas/OpenRCsimulator/blob/582621abca109bb775380b7e49a334680293fdc9/research/aircraft-standardization/build_models.py#L25-L26) and [GDScript validation](https://github.com/bultodepapas/OpenRCsimulator/blob/582621abca109bb775380b7e49a334680293fdc9/app/aircraft/model_manifest.gd#L13-L15) to 32, and update the [package contract](../aircraft/model-packages.md#bind-paint-and-lighting). Add a parity test. Both accept valid lists of 2, 13, 16, 17, 31 and 32 and reject 1, 33, duplicate IDs, duplicate paths and mismatched defaults. Keep ID and label length bounds, sidecar validation and first-entry invariants. Run a 64-card gallery stress case independently. Revisit the GLB bound with evidence if actual content needs more. Old binaries must keep their matching assets.

**Changing the validator also changes asset identities.** [The F4U manifest](https://github.com/bultodepapas/OpenRCsimulator/blob/582621abca109bb775380b7e49a334680293fdc9/app/data/aircraft_models/f4u-corsair-250.json#L217) pins `model_manifest.gd`. Four other base manifests pin it too, for Extra 300 Electric, Vantage Jet, Skywalker X8 and Turbo Lumber. Include the [MoonRunner overlay](https://github.com/bultodepapas/OpenRCsimulator/blob/582621abca109bb775380b7e49a334680293fdc9/app/data/aircraft_model_overlays/moonrunner-x99.json#L138) and [both overlay proofs](https://github.com/bultodepapas/OpenRCsimulator/blob/582621abca109bb775380b7e49a334680293fdc9/research/aircraft-standardization/build_overlay_proof.py#L12-L17). Regenerate affected proofs, model manifests, customization and Workshop descriptors in dependency order. Compare old and new slot and rig identities before renewing [FPV](https://github.com/bultodepapas/OpenRCsimulator/blob/582621abca109bb775380b7e49a334680293fdc9/app/render/camera/fpv_stock_mounts.gd#L30), shadow and [Workshop](https://github.com/bultodepapas/OpenRCsimulator/blob/582621abca109bb775380b7e49a334680293fdc9/app/data/workshop/f4u-corsair-250.json#L122) pins. Exercise saved builds and [procedural](https://github.com/bultodepapas/OpenRCsimulator/blob/582621abca109bb775380b7e49a334680293fdc9/app/aircraft/procedural_skin.gd#L67) and [electric Stik](https://github.com/bultodepapas/OpenRCsimulator/blob/582621abca109bb775380b7e49a334680293fdc9/app/aircraft/stik_electric_skin.gd#L21) custom kits across the upgrade. Accept an old/new hash pair only after proving identical relevant bindings. Never bypass hash checks. Keep this migration independently reversible. Registry-only rewards can proceed even if the migration needs longer.

**07c.2 · Content owners.** Use the [material plan](earned-aircraft-finishes.md) and [source mesh evidence](https://github.com/bultodepapas/OpenRCsimulator/blob/582621abca109bb775380b7e49a334680293fdc9/docs/research/earned-finishes-2026-12-12.md#what-the-source-mesh-proves) before authoring any maps. Keep the [13 delivered entries](https://github.com/bultodepapas/OpenRCsimulator/blob/582621abca109bb775380b7e49a334680293fdc9/app/data/aircraft_models/f4u-corsair-250.json#L275-L367) in author order. Add an empty-base family to the registry for the paint route. [AirplaneBuilder](https://github.com/bultodepapas/OpenRCsimulator/blob/582621abca109bb775380b7e49a334680293fdc9/app/render/airplane.gd#L92-L128) applies registry paints on the default asset. The applied `vehicle_paint` ID distinguishes these finishes. For a new GLB extend the [source inventory](https://github.com/bultodepapas/OpenRCsimulator/blob/582621abca109bb775380b7e49a334680293fdc9/research/f4u-corsair/F4U-03/manifest.py#L79-L106) first. The current installer can remove unlisted GLBs. Then follow [installation](../../research/f4u-corsair/F4U-16/install_liveries.py) and [compilation](https://github.com/bultodepapas/OpenRCsimulator/blob/582621abca109bb775380b7e49a334680293fdc9/research/f4u-corsair/F4U-05/compile_model.py#L93-L117). Preserve frozen sources, record new provenance separately, verify identical shape and articulation, rerun F0 for each alternate GLB, regenerate manifests and thumbnails, and requalify manifest-dependent Workshop and shadow bindings. Generate thumbnails keyed by paint content for registry entries. Preserve those paths in [VehiclePaint](https://github.com/bultodepapas/OpenRCsimulator/blob/582621abca109bb775380b7e49a334680293fdc9/app/render/vehicle_paint.gd#L38-L45) and expose them through [the builder](https://github.com/bultodepapas/OpenRCsimulator/blob/582621abca109bb775380b7e49a334680293fdc9/app/render/airplane.gd#L335-L345). Keep official grant checks identical for both providers and avoid layering a registry paint over a different GLB.

**07c.3 · UI.** List 13 originals, the first four earned cards, then each admitted effect and installed custom entries. Test 22 stock and earned entries together before adding custom ones. Keep [one thumbnail request per frame](https://github.com/bultodepapas/OpenRCsimulator/blob/582621abca109bb775380b7e49a334680293fdc9/app/ui/livery_picker.gd#L180-L188). Prioritize visible cards, bound cached bytes, cancel pending work on close, and load the full asset only for an authorized choice. Test controller focus and scrolling with 17, 32, 33 and 64 mixed cards. Preserve an unknown or retired selection's safe fallback.

**One resolver for every route.** Propose `resolve_finish(aircraft_id, requested_id, purpose, view)` returning the effective paint, reason, progress and view token. Keep physical asset lookup separate. Reserve the `earned_` prefix across all stock producers and validate collisions in CI. Pass authorized choices to builders as immutable values, with no scene-tree lookup or disk access from rendering. Reject reserved names without a matching current aircraft, paint and view. Ordinary paint remains independent of profile availability.

| Boundary | Change and regression check |
| --- | --- |
| [Home](https://github.com/bultodepapas/OpenRCsimulator/blob/582621abca109bb775380b7e49a334680293fdc9/app/ui/home.gd#L2075-L2138) and [picker](../../app/ui/livery_picker.gd) | Key the availability cache by aircraft and view revision. Separate inspection from selection. An unauthorized click must preserve the current choice, focus, preview and file bytes. Move the [early selection and save](https://github.com/bultodepapas/OpenRCsimulator/blob/582621abca109bb775380b7e49a334680293fdc9/app/app_root.gd#L1449-L1510) after authorization and candidate validation. Restore the prior accepted preview if settings cannot be saved. |
| [Preview lifecycle](../../app/ui/home_scene.gd) and [resource selection](../../app/ui/home_preview_resources.gd) | Use thumbnails for locked cards. On delete, restore, import or model switch, invalidate queued requests and parked previews. A stale async completion cannot put the old finish back. Retain default GLB preload. Queue only the selected authorized template and its dependencies. Recheck the parked model before adoption and [relighting](https://github.com/bultodepapas/OpenRCsimulator/blob/582621abca109bb775380b7e49a334680293fdc9/app/ui/home_scene.gd#L710-L730). Include content identity, effective tier and view revision in the model cache key. |
| [Launch](https://github.com/bultodepapas/OpenRCsimulator/blob/582621abca109bb775380b7e49a334680293fdc9/app/app_root.gd#L1779-L1814) and [flight](https://github.com/bultodepapas/OpenRCsimulator/blob/582621abca109bb775380b7e49a334680293fdc9/app/main.gd#L938-L945) | Recheck the actual route aircraft for Home, Natural Random preview and staged launch, including the last step before handing off the model. Guard direct `--livery` and variant combinations. Missing context refuses reserved IDs. Preserve standard CLI behavior and custom skins. |
| [Render](https://github.com/bultodepapas/OpenRCsimulator/blob/582621abca109bb775380b7e49a334680293fdc9/app/render/vehicle_paint.gd#L70-L178) | Guard initial build and direct reapplication. Require the expected material coverage and textures before reporting success. Rebuild cleanly on failure. A partial paint, zero bound materials or stale metadata must never appear as equipped. Test [shadow proxy](https://github.com/bultodepapas/OpenRCsimulator/blob/582621abca109bb775380b7e49a334680293fdc9/app/render/aircraft_shadow_proxy.gd#L18-L32) eligibility explicitly because the base GLB still identifies as Midnight. |
| [Workshop](../../app/workshop/presentation.gd) and [imports](../../app/aircraft/custom_skin.gd) | Keep existing trials, thumbnails and draft bases on factory paint. Tell the pilot this when entering with an earned finish. Never export grants, flatten earned textures into a custom kit or accept a label as entitlement. Preserve independent user artwork. Recheck the owning profile on any future [Workshop handoff](https://github.com/bultodepapas/OpenRCsimulator/blob/f47d37682935f5b0e5d9956fbad7ee94ddb3335e/docs/plans/workshop-experience.md). |

### Launch checks and failure handling

1. **Parse once.** [Shell selection](https://github.com/bultodepapas/OpenRCsimulator/blob/582621abca109bb775380b7e49a334680293fdc9/app/app_root.gd#L706-L710) can use the first aircraft option while [flight parsing](https://github.com/bultodepapas/OpenRCsimulator/blob/582621abca109bb775380b7e49a334680293fdc9/app/main.gd#L3621-L3626) can take the last. Resolve one final aircraft and purpose for both. Refuse ambiguous repeated options on earned routes. Test duplicate aircraft and livery arguments in both orders, variant plus earned, a foreign model, alias collisions, layers, `same_as` and a stock entry referencing a reserved template. Validate the full binding graph before any load.
2. **Verify at handoff.** Check before requesting resources, before constructing the model and [after the last staged wait](https://github.com/bultodepapas/OpenRCsimulator/blob/582621abca109bb775380b7e49a334680293fdc9/app/app_root.gd#L1963-L1969) while Home can still recover. Verify the same pilot, aircraft, request and current authorization. Resolve again if the view changed. Cancel a stale request and roll back through the existing launch path. Keep ordinary launches and unrelated custom skins working.
3. **Distinguish the failure.** Locked, revoked, missing-purpose and unsupported requests cannot load full earned content. Refuse an explicit unauthorized selection. An unavailable saved preference uses factory without overwriting the request. A valid grant with a visual fault follows [the rendition fallback](earned-aircraft-finishes.md#f1-establish-a-reversible-material-path). Display the effective result. A shader failure cannot change statistics.
4. **Keep Workshop independent.** The [authored slot checks](https://github.com/bultodepapas/OpenRCsimulator/blob/582621abca109bb775380b7e49a334680293fdc9/app/render/aircraft_customization.gd#L535-L555) require standard albedo materials. Preserve the [factory build for Workshop](https://github.com/bultodepapas/OpenRCsimulator/blob/582621abca109bb775380b7e49a334680293fdc9/app/main.gd#L3727-L3732). Never stack a custom kit over earned shader materials or weaken the slot contract.

## Delivery sequence

Use [the statistics upgrade](https://github.com/bultodepapas/OpenRCsimulator/blob/582621abca109bb775380b7e49a334680293fdc9/docs/plans/flight-statistics-upgrade.md) for U0–U6 and [the material plan](earned-aircraft-finishes.md) for F0–F7. Each row is a separate review. Start the material experiments in parallel with the save repairs using disposable fixtures. Only a verified saved view can feed the player-facing route. Keep the parent [UI-FS release order](flight-statistics.md#8-implementation-phases).

| Order | Owner and dependency | Work and exit test |
| --- | --- | --- |
| **07a.1** | Statistics and QA · U0–U1 | Freeze inputs, profile boundaries and performance controls. Reproduce the audit cases. Future data and automation expose no player records. |
| **07a.2** | Store and shell · U2 | Prove normal and uncertain saves, decision ownership, normalized sessions, reset and deletion. No old grant or discarded tail survives reopen. |
| **07a.3** | Physics/session and reducer · U3 | Qualify F4U time, landings and crashed-flight evidence. Keep other aircraft and unverified classifications unavailable. |
| **07b.1** | Rules and UI · U4 after 07a | Validate four rules. Publish the saved view. Test independent aircraft, simultaneous grants, disabled rules, historical coverage and the live/saved distinction. Pass the JSON thresholds and saved-view portions of the [acceptance cards](#acceptance-cards) before integrating equip. |
| **07b.2** | Service and platform · U5 | Recheck load, 50-row pages, writer delay and the A10 budgets. Measure candidate native reduction only if the remaining cost justifies it. |
| **07c.1** | Asset owners · independent | Test the proposed 32-GLB capacity migration and all affected identities separately. Registry finishes have no dependency on raising this cap. |
| **07c.2** | Art and render · F0–F1 | Verify the imported surface inventory. Stage static and advanced materials safely. Protected parts and a second instance remain unchanged. |
| **07c.3** | Home and flight · after 07b.1 and 07c.2 | Install the resolver and mixed gallery. Prove denial before any full asset loads, including cached models, variants and direct launch. |
| **07c.4** | Full team · F2, F7 | Deliver Gold alone. Start at nine, perform one controlled touch-and-go, save, equip and launch. Reopen, reset counters, then delete history and verify factory fallback. Complete case E through the actual picker and launch routes. |
| **07d.1** | Art and shadows · F3, F7 | Compare Diamond's apparent depth with a genuinely transparent inset. Ship the clear coating over an opaque backing by default. A winning inset remains experimental pending its separate geometry review. |
| **07d.2** | Render and accessibility · F4 | Qualify shared phase, stopped Home, optional inspection, reduced motion, reduced flashes, seek, capture, impact and clock wrap. This can proceed alongside Diamond. |
| **07d.3** | Art · F5 then F6, repeat F7 for each | Prove Liquid against Chrome, then Lava against a fixed crust at noon and dusk. Release each independently. A failed incentive review holds Lava only. |
| **07d.4** | Effect owners · [E0–E7](aircraft-effects.md#delivery-order) | Begin with the Sun Eater cowl test. Prove the other four effects independently and reuse the verified saved-view route. Check appearance, cost, visibility and access for each effect before release. |
| **07e** | QA and desktop · U6 and F7 | Qualify installs, upgrades, failure and rollback across Windows, Linux and macOS. Rerun [integration checks](../tools/shared.md#verification-scope) on the integrated tip. Complete all acceptance cards and applicable A1–A12 gates before public rollout. Retain measurements, pilot results and captures separately. Update player documentation only when shipped. |
| **07f** | Fleet owners · after 07e | Qualify a second fixed-wing installation, then the independent BL observer. Give each model original art and a capability check. |

**Rollback.** Turn off an expensive rendition first if a measured fallback passes. Disable a faulty rule through the common resolver. Preserve the prefix guard, settings and flight ledger. Re-enabling rebuilds from retained evidence. A downgrade must open the original supported schema, ignore unknown display keys and safely resolve unknown paint.

### Acceptance cards

These are proposed tests. Use temporary profiles. `L` is saved M5, `T` is accepted airborne ticks and `C` is qualifying crashed flights. The JSON is an independent threshold fixture for the rule evaluator. It deliberately starts after record classification.

```json
[
  {"L":9,  "T":4319999,  "C":19, "expected":[]},
  {"L":10, "T":4319999,  "C":19, "expected":["earned_gold"]},
  {"L":9,  "T":4320000,  "C":19, "expected":["earned_diamond"]},
  {"L":9,  "T":17279999, "C":20, "expected":["earned_diamond","earned_lava"]},
  {"L":0,  "T":17280000, "C":0,  "expected":["earned_diamond","earned_liquid"]},
  {"L":10, "T":17280000, "C":20, "expected":["earned_gold","earned_diamond","earned_liquid","earned_lava"]},
  {"L":11, "T":17280001, "C":21, "expected":["earned_gold","earned_diamond","earned_liquid","earned_lava"]}
]
```

| Case | Exercise | Required result |
| --- | --- | --- |
| A | Nine Corsair stops plus a Stik stop. Follow with a Corsair bounce, confirmed touch-and-go and terminal crash in that flight. | No cross-credit. After confirmation, Corsair L=10, C=1. Two semantic landing messages do not make eleven. |
| B | Hold the writer one tick short, cross the threshold, join the older job, then fail the next save. Test Retry, Cancel and Discard separately. | No premature access. Only a durable crossing grants. Retry delivers one result. Discard retains only the saved prefix. |
| C | Restore a checkpoint, replay, switch to a trial, return to the parent and repeat 100 times. Include a refused restart. | No replay credit, duplicate subscriptions or changed physics bytes. A true physics-only restore stays excluded until Restart. |
| D | At 19 qualifying crashes, try a taxi accident, a survivable scrape, debris contacts, a reset, then a fully observed crashed flight. | Only the last flight makes twenty. No crash overlay, suggestion or extra M7 record for escalation. |
| E | Equip, reset each scope, delete with cleanup pending, relaunch from a corrupt slot. Attempt a stale cached selection, edited preferences, direct CLI and same-named custom paint. | Never restore deleted access. Ordinary stock and custom choices remain usable. No unauthorized preview, flight or saved selection. |
| F | Load a long legacy history twice, cross two thresholds before returning to Home, then relaunch with messages enabled. | Historical rewards appear silently. One grouped message at most for new results. No duplicate grants or synthetic earned dates. |

Extend `test_flight_statistics_*` and `test_statistics_delete_commit.gd`. Add a pure `test_aircraft_achievements.gd` and an integration `test_earned_paint_routes.gd` under [app/tests](../../app/tests/). Preserve the strict 13-entry prefix in [the livery test](https://github.com/bultodepapas/OpenRCsimulator/blob/582621abca109bb775380b7e49a334680293fdc9/app/tests/test_aircraft_liveries.gd#L118-L124). Add a mixed picker case for 13 delivered, four earned and one custom choice. Reuse `test_livery_picker.gd`, `test_vehicle_paint.gd`, `test_custom_skin.gd`, `test_ui_home_preview_cache.gd`, `test_flight_loading_cancel_wait.gd`, `test_workshop_presentation.gd` and `test_aircraft_shadow_proxy.gd`.

Test at 1920 × 1080 first with 100% and 200% text, then larger displays and 1280 × 720. Use native Retina output on Apple Silicon where applicable. Compare the same flight and Home → Paint → Fly → Home with the feature off and on. Record p50/p95/p99 CPU and GPU times, peak RAM/VRAM, texture requests and input latency on a 5900X/RTX 3090, M1 Air and Intel integrated graphics. Require zero extra simulation subscriptions, zero locked full-texture loads and no new synchronous disk reads per card. Retain the parent [A10 budgets](flight-statistics.md#11-measurable-acceptance-criteria). A headless pass cannot establish visual or timing acceptance.

## Beyond the first Corsair

| Concept | Trigger | Evidence needed |
| --- | --- | --- |
| **Repair Shop** · Ugly Stik | First clean full stop | Existing completed flight. A cream fabric finish with one bright stitched patch. |
| **Carbon Ribbon** · Vantage Jet | Three confirmed touch-and-goes and a full stop in the same flight | One fully observed completed record with `touch_and_go >= 3`. Three unrelated records fail. |
| **Porcelain** · P-51 | Five clean completions in a row | Resolve the restart and incident-order issues in the audit first. Blue ceramic scallops over warm white. |
| **Field Notes** · Turbo Lumber | Clean stops at three different fields | Verify stable accepted field identities before counting. Different seeds on one field still mean one field. |
| **Polar Night** · MoonRunner | One hour airborne | Qualify the gearless clearance path first. Keep landing goals hidden until support review. |
| **Cloud Atlas** · RC blimp | One hour of unsupported flight | BL adapter, elapsed time independent of the input tape, cream contour lines over a deep blue envelope. |
| **Silk Mooring** · RC blimp | Ten gentle, controlled returns to rest | BL-reviewed gear support, descent and dwell rules. Use a knotted copper band around the gondola. |

**Blimp integration.** The [airship session](https://github.com/bultodepapas/OpenRCsimulator/blob/582621abca109bb775380b7e49a334680293fdc9/app/sim/airship/session.gd#L282-L333) observes contacts before emitting `tick_advanced`. Retain that order and consume a detached accepted result exactly once, including terminal contact. Wire its own start, ground release, airborne release, hold, reset, fault, restore and trial lifecycle into a family-neutral statistics interface. Keep collision and contact laws in BL. Exclude replay even if it uses the same step function. A parked blimp earns nothing. Do not infer hours from the 30-minute control tape. Test near-neutral hover, wind drift, wheel rest, hard hull impact, water, obstacle, repeat reset and 61 minutes across multiple sessions. Support `rc-blimp-5m` through [AirshipCatalog](../../app/vehicles/airship/airship_catalog.gd) and its own `airship_skin` preference. Keep blimp landings and rates out of fixed-wing denominators. This is separate from ambient balloons.

## Design references

| Evidence | Decision for OpenRC |
| --- | --- |
| [RealFlight 7.5 manual, Challenges](https://forums.realflight.com/downloads/RealFlight%207.5%20Manual.pdf#page=178) shows progress beside medals and separates aircraft types. | Put the condition and progress beside the selected aircraft. |
| [War Thunder customization](https://wiki.warthunder.com/530-vehicle-customization) ties earned camouflage to the vehicle. | Bind official finishes to the aircraft that earned them. No purchase path. |
| [Forza Motorsport Update 6](https://support.forza.net/hc/en-us/articles/27283008634515-Forza-Motorsport-Update-6-0-Release-Notes-March-11-2024) removed level restrictions on performance parts. | Keep all flying, tuning and learning capabilities available. |
| [Rare's Captaincy review](https://www.seaofthieves.com/community/forums/topic/150880/an-update-on-captaincy-and-milestones) reduced costly milestones after feedback, including time on fire. | Test long goals and unintended incentives independently. |
| [iRacing incident accounting](https://support.iracing.com/support/solutions/articles/31000156960-iracing-how-to-safety-rating) groups escalating impacts. | Let the existing flight outcome settle the crash once. |
| [Xbox accessibility guidance](https://learn.microsoft.com/en-us/xbox/accessibility/accessibility-feature-tags) covers alternatives to color. | Distinguish both lock state and aircraft orientation with text or shape. |
| [Steamworks statistics](https://partner.steamgames.com/doc/features/achievements) describes offline caching and cross-machine merging. | Preserve local play and decide conflict rules before any external synchronization. |
