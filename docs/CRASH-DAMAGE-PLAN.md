# Crash, damage and destruction

This guide covers fixed-wing contacts, specialty aircraft accident previews and where to change or qualify each behavior. **CR-** owns crash presentation and assessment; **Gate CR remains open** for credible structural outcomes and damaged flight. The [roadmap](../ROADMAP.md) sets project priority; the [track registry](TRACKS.md) assigns interfaces.

| Task | Authoritative guide |
| --- | --- |
| Change contact outcomes, crash effects or their qualification | [Crash realism](plans/crash-realism.md) |
| Change component assessment, repair estimates or economic recovery | [Damage and repair economics](plans/crash-damage-economics.md) |
| Add aircraft bindings, offers or a cost profile | [Damage and cost dossiers](aircraft/damage-cost-dossiers.md) |
| Understand assessment policy and the gear-observation exception | [Damage decisions](decisions/damage.md) |
| Investigate a recorded result | [Crash research](research/crash-damage-investigations/README.md) |

## Current behavior

**Recoverable contact is conditional.** Ordinary interactive airplane flights use soft hull contacts: a supported wingtip brush, tail touch or belly slide may continue; the terminal rule still ends sufficiently energetic new normal impacts or deep crush. Scripted, capture and trace routes, `--soft-contacts=off`, and aircraft using the servo-interval law keep hard hull contacts. Scenery, raised track dirt and water retain separate policies. These are implemented response rules, not a validated safe speed or penetration envelope. [Flight setup](../app/main.gd) · [Contact and continuation contract](plans/crash-realism.md#9-recoverable-contact-and-near-misses--19-november-2026)

A supported **turning ground-prop strike** latches once per flight, stops the engine and lets flight continue. Accepted shaft speed includes powered, coasting and windmilling rotation; stopped-blade phase and partial blade damage are unsupported. The separate observation retained alongside a terminal crash still requires a powered ground disc and does not modify the frozen engine or body. [Session implementation](../app/sim/flight_session.gd) · [Prop guard correction](research/crash-damage-investigations/CR-AUD-2026-11-17/remediation-2026-11-20.md#r1-native-batch--verification)

**Crash presentation** is enabled for ordinary interactive flights and can be disabled with `--crash-effects=off`. The [director](../app/render/crash/director.gd) consumes accepted state; its Godot wreck bodies never decide flight physics.

| Presentation | Implemented scope and limit |
| --- | --- |
| Contact and cause | The diagnostics overlay shows the detected leg, sampled excess travel and aircraft speed for gear-limit crashes. Wheel impact speed and structural failure remain unknown. Recent flight history supplies a separate cause estimate. [Impact snapshot](../app/physics/impact_snapshot.gd) · [Classifier](../app/render/crash/cause.gd) |
| Severity and breakup | Effective-mass/per-kg grading separates normal impact, slapdown and abrasion; staged sections, inventory-based mass/COM, model-part bindings and surface response drive the wreck. C0–C4 grades are uncalibrated presentation categories, not measured strength, repair prices or accepted damaged-flight state. [Severity and breakup contract](plans/crash-realism.md#3-design) |
| Sound, marks and particles | Material-specific chips, ground gouges and short dust puffs follow the impact and supported core slide. GP-19 live-hull observations supply endpoint friction power. Continuous slide audio, measured wear and per-piece tracks remain open. [Visual rules and follow-up](plans/crash-realism.md#local-breakup-and-ground-trails) |
| Energy aftermath | Tagged sources select kerosene fire, glow-fuel staining, estimated gasoline fire or delayed LiPo venting. Accepted fuel state constrains supported source effects. These policies do not establish measured rupture, ignition or thermal-damage laws. [Source policy](plans/crash-realism.md#34-energy-sources-fire-fluid-and-smoke-cr-22b) |

**Scenery damage** commits only after an accepted tick. A per-flight mask removes broken fences, lightweight props and shrubs from later collision queries; the source inventory stays immutable, and large structures retain collision. Compatible checkpoints/reset retain or clear the mask. Proxy geometry and failure cutoffs remain estimates; lodged wrecks, branch mechanics and support-collapse propagation remain open. The landscape track separately owns the [nearby-query cost gate](LANDSCAPE-PLAN.md#open-steps). [CR-17a contract and evidence](research/crash-damage-investigations/CR-17a/README.md)

The [presentation context](../app/render/crash/presentation_context.gd) supplies session, model, field, source and pose/wind providers; Main owns camera/report interaction. Invalid or replacement configuration is refused, and teardown disconnects reset listeners. The player refactor does not attach companion crash effects or qualify a combined fleet budget. [Context integration and checks](research/ai-companions/AFC-20-R1/README.md)

## Remaining work and dependencies

### Accident costs in the current game

Interactive airplane flights have a **preview local game-parts estimate**, independently of crash effects. The [fleet test](../app/tests/test_crash_cost_fleet.gd) covers every fixed-wing catalog configuration and the three Heron floatplanes. Each uses an admitted financial dossier, frozen researched prices or labeled USD game allowances. The X-Cell uses a [separate rotorcraft preview](plans/crash-damage-economics.md#x-cell-contact-preview) for a single terminal strike. Profile coverage does not establish real failure, spare compatibility or complete accident loss. [Current profiles](../app/data/economy/cost-profiles.json) · [Admission and assessment](plans/crash-damage-economics.md#2-existing-behavior-to-preserve-and-improve)

Accepted local contacts and an opt-in gear-compression proxy feed authored rules. Ordinary shallow runway support stays quiet. A local replacement recommendation does not condemn unrelated electronics or servos. Propeller and powertrain follow-up charges have separately authored scopes. Water, missing history and unresolved components remain visible; an unknown amount is not zero. [Observation and component contract](plans/crash-damage-economics.md#4-contact-to-damage-calculation)

Expand the damage breakdown to see available contact readings alongside the assessed parts. The record can include the detected point speed, peak closing and sliding speeds, contact depth, gear compression and propeller strike RPM. Peaks can come from different times. A detached mesh or visible fire never adds a charge.

The X-Cell card shows the struck assembly and available contact readings, including RPM for a rotor strike. A turning rotor can add a game allowance for one pair of blades. Other contacts request inspection. Prices shown for possible replacements are excluded from the subtotal. The full repair total stays unknown. The helicopter saves its own last report, independent of the airplane archive and the crash effects setting.

The quad and blimp show a [compact repair preview](plans/crash-damage-economics.md#specialty-flight-inspections) in their existing menus. The glider shows the affected area on the lesson display. The quad can estimate a propeller set. A pending inspection leaves the total unknown. Restart clears these previews. Use `--accident-report=off` to hide them independently of the [impact effects](plans/crash-realism.md#other-aircraft).

The airplane report shows itemized scope, sources, unresolved decisions and exclusions. The default DIY estimate excludes owner time, commissioning labor, tax, freight and recovery. **Shop labor** uses authored rates and durations. Choosing frozen package alternatives or labor options changes the estimate. Explicit repair recipes remain an API interaction. There is no wallet, realized purchase or persistent spares inventory. An unrelated whole-build price gap need not invalidate a resolved local quote, but the whole-build reference cannot certify an unresolved incident ceiling. [Report implementation](../app/ui/accident_report.gd) · [Accounting rules](plans/crash-damage-economics.md#6-repair-replacement-and-salvage-accounting)

A continuing flight shows a compact damage notice. The full nonterminal card opens after **two seconds of supported rest**, at no more than **0.25 m/s** linear and **0.10 rad/s** angular speed. This is a presentation gate, not damage evidence, and does not pause flight. Movement collapses the settled card to a reopen control. A live terminal card has a **0.6 s** reveal delay, remains until an explicit action and is hidden during Pause. Use **Restart flight**, **Inspect wreck** or **More options**; the latter opens Pause. [Settlement](../app/economy/settlement.gd) · [Report actions](../app/ui/accident_report.gd)

Valuation and archive I/O run outside accepted physics callbacks. Rejected observations do not apply rejected event facts or financial actions; refusal bookkeeping can still mark incomplete coverage or a terminal boundary. A corrupt saved report is disclosed without blocking a new flight; an unsaved report remains available for the session. Historical raw reports are visibly unverified and view-only. `--accident-report=off`, scripted, capture and trace routes allocate neither a report owner nor its extra gear-observer work. [Integration](../app/main.gd) · [History, checkpoint and archive contract](plans/crash-damage-economics.md#41-accepted-event-pipeline)

### Remaining scope

CR-02–05 retain full contact audio/VFX, wreck settling and post-crash recovery/report qualification; the existing card and Inspect/Restart controls cover only part of that work. The wider CR-19 wreck/inspection contract also remains open. The [implementation evidence index](research/crash-damage-investigations/README.md#implementation-evidence) preserves the delivered slices and their reproduction records.

| Work | Dependency and acceptance |
| --- | --- |
| CR-01 diagnostics; E3d3 continuation | Complete supported crossing-time kinematics, exact contact admission, remaining-tick motion and accepted episode/work receipts. Clear geometry, cosmetic marks, local assessment, recovered control and terminal escalation remain distinct outcomes. [Recoverable-contact contract](plans/crash-realism.md#9-recoverable-contact-and-near-misses--19-november-2026) |
| CR-AUD follow-ups | R1–R3 fixes are delivered in source. R1b wheel/scenery capability, R4 contact-time/transient-water policy and R5 presentation follow-ups remain open. Requalify affected native/reference routes and advertised platforms; old software receipts do not close physical or rendered gates. [Current remediation boundary](plans/crash-realism.md#12-cr-aud-remediation--20-november-2026) |
| CR-06–10 structure and breakup | Obtain aircraft-specific material/joint evidence and uncertainty before calibrated failure thresholds. Video outcome classes cannot supply strength data; current sectioned wrecks do not close the structural model. [Realism acceptance](plans/crash-realism.md#5-acceptance) |
| CR-11–15 damaged flight | Depend on accepted contact semantics, H8 state/replay, G4b mass updates and CR-07 strength evidence. Persistent aircraft damage stays off until those prerequisites pass. [Physical extension boundaries](plans/failure-mode.md#wing-separation-and-continued-damaged-flight) |
| CR-16/17 and CR-20–27 | Complete shared terrain/support, tree/lodging, engine-specific damage, replay, report/camera and durability requirements. Finite aftermath, combined effects budgets and target-hardware captures retain separate gates. [Realism work and proof](plans/crash-realism.md#4-steps) |
| CR-28–40 economics | Qualify the complete advertised report journey, identity/recovery cases and fleet/device matrix. Independent structural/thermal validation remains separate from the delivered local preview. [Delivery and release matrix](plans/crash-damage-economics.md#9-delivery-steps-and-acceptance) |
