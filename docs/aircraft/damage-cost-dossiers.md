# Author an aircraft damage and cost dossier

Every new configuration needs a versioned financial dossier alongside its [physical aircraft](../AIRCRAFT_CONTRACT.md#stable-physical-identities). A new fixed-wing catalog route also needs its own local game-assessment profile. Describe the installed airframe and assembly basis, covering, propulsion, controls, receiver, onboard power, gear and applicable fuel, turbine or electric equipment. Keep economic fields out of physical v2. Track material/joint evidence and physical uncertainty independently of commercial offers. X-Cell has a separate [terminal-contact preview](../plans/crash-damage-economics.md#x-cell-contact-preview). A verified installation and repair dossier remain open. [Economics plan and acceptance matrix](../plans/crash-damage-economics.md) · [Current profile contract](../research/crash-damage-investigations/CR-40/README.md#authoring-and-regeneration)

## Reconcile the installed build

Use stable inventory, contact and section mappings. Record products/revisions, quantities, inclusions, replacement/repair packages, inspection and salvage restrictions, source dates, currencies, approximations and missing prices. A grouped physical item can cover several purchased units without giving each an independent simulated state. Exclude the transmitter, charger and field tools from onboard loss. Mark virtual balancing mass nonpurchasable. Count each installed item once. Adding both a complete package and the full price of its included equipment overstates loss. [Price and fleet sources](../../research/crash-economics/) · [Original USD catalog and assumptions](../research/crash-damage-investigations/CR-28/README.md)

| Source build | Required authoring |
| --- | --- |
| Baseline variant | In the [research fleet entry](../../research/crash-economics/aircraft-costing.json), declare `inherits`. For hardware replacements provide whole `component_overrides` by existing economic group ID, preserving installed quantity and physical bindings. Pin every affected item in `expected_inventory` with `id`, exact `name`, `mass_kg`, `position_m` and `energy_source`. Pin `id`, `kind`, `engine_name` and `propeller_name` in `expected_propulsion`. Unknown prices, incomplete pins, altered bindings or unreviewed inherited hardware fail generation. Inventory additions/removals or quantity changes require a separate bill of materials. |
| Independent build | Use a `dossier` with exactly `expected_source_sha256`, `lines`, `contact_components`, `propeller_component_id` and `propeller_inspection_ids`. Exclude `inherits`. Review the bill of materials before updating the exact physical-file hash. Use baseline line fields for quantities, physical IDs, evidence kind, notes and any offer, estimate or range. Unknown price has neither offer nor estimate and compiles to `unit_minor: null` plus a missing reason. Map every installed item once. Add assembly labor separately without a salvage binding. Map each hull/gear contact to its economic inspection groups and explicitly bind propeller contact and follow-up inspections. Contact establishes pending inspection only. [Independent Extra dossier](../research/crash-damage-investigations/CR-36b/README.md) · [Contact mapping](../research/crash-damage-investigations/CR-39/README.md) |

Separate whole-build inventory coverage from priced coverage. Completeness needs reconciled inventory and resolved prices. Missing/stale prices leave a gap in the valuation and never become zero. An unrelated missing price need not invalidate a resolved local quote. Neither prices nor complete inventory qualify installation fit, strength, serviceability or partnership.

## Author prices, repairs and alternatives

- Identify compatible product revisions where known. Label all substitutes, estimated allowances and unknowns. For a composite estimate, set `evidence_kind: "estimated"` and `price_constituents: [{"offer_id": "offer-id", "quantity": 1}]`. Each offer ID occurs once with a positive integer count. Exclude a single offer or manual estimate on the same line. The generator sums integer cents and retains URL, date, stock and quantity for each constituent. This represents separately quoted parts. Leave partial packages unpriced, avoid duplicate charges for included servos or a wheel set, and exclude combined propeller/spinner groups from automatic propeller-only billing. [Composite price example](../research/crash-damage-investigations/CR-36d/electric.md)
- Repair recipes in `app/data/economy/repair-recipes.json` declare compatible aircraft and economic component IDs, damage class, material package units, price/provenance and labor policy. The planner needs inspected scope, integer measurements and labor minutes. A shared airframe label, mesh, visual fire or price cannot supply them. Inspection receipts bind frozen incident, source, catalog and revision. Recipe selection is explicit through the inspection/transaction API. [Inspection and repair receipts](../research/crash-damage-investigations/CR-31c/README.md)
- Quote replacement coverage with `component_id:index` tokens, integer cents or null, compatibility/availability and contents/price provenance. Index enumerates fungible quoted units and conveys no physical location, serial number or actuator state. Keep packages disjoint where charged. `Incident.compare_replacements()` reads the alternatives without selecting a package or revising the bill. Keep parts quotes distinct from complete repair or loss. [Replacement comparisons](../research/crash-damage-investigations/CR-31e/README.md)
- Keep service offers outside the installed bill until an explicit, inspected repair recipe applies. Record the exact manufacturer model/part crosswalk and whole-unit price reference. A whole-engine price cannot confer crankshaft or silencer compatibility. Avoid charging service and whole-unit replacement together. The research generator preserves `service_parts`. Runtime generation validates those records without granting applicability or selecting repair. An explicit `replacement_comparable` boolean prevents an unlike-scope quote from overriding a repair. Historical decisions that omit it use their original comparison behavior. [Service prices](../research/crash-damage-investigations/CR-31f/service-prices.md) · [Decision receipts](../research/crash-damage-investigations/CR-31g/README.md)

## Generate and verify both runtime records

1. Refresh the [research catalog](../../research/crash-economics/build_catalog.py) after any edit to `aircraft-costing.json`, including a renewed hash. Edit the [game-profile source](../../research/crash-economics/cost-profiles.json) for changes to damage rules, package choices or allowances. The [runtime generator](../../research/crash-economics/build_runtime.py) produces the legacy catalog, repair recipes and [packaged game-profile companion](../../app/data/economy/cost-profiles.json). Review the catalog and profile diff. Use integer cents for all calculations, normalizing whole-valued JSON amounts at load.
2. The closed legacy catalog validates aircraft route coverage, quantities, disjoint inventory allocations, source hashes, references and declared missing coverage. Its separate historical loader can keep costs after a file-byte change if the reviewed `physical_signature` still agrees on item names, masses, energy sources, contact and propulsion identities. The report discloses that fallback. The generator still requires regeneration. [Legacy loader](../../app/economy/catalog.gd) · [Historical implementation](../research/crash-damage-investigations/CR-29-32/README.md)
3. Current normal-play assessment requires `openrc-cost-profiles v3`, normalized `local-contact-v2` damage rules and an `openrc-aircraft-economics v2` financial dossier. Pin exact reviewed base and registered-pack hashes. Check parent/child coverage, qualified local source/probe mappings, independent per-target responses, service allowances, price provenance, frozen package contents and DIY/shop labor. Keep sold quantities separate from installed quantities and avoid duplicate mass or charges. Even matching IDs or a legacy signature cannot admit arbitrary physical/geometry drift or a Workshop variant. A missing essential price fails its class and fleet coverage. [Profile validator](../../app/economy/cost_profile.gd) · [CR-40 verification and open release gates](../research/crash-damage-investigations/CR-40/README.md)
4. Run the commands below from the repository root. Use the [checked runner](../tools/shared.md#one-godot-script) for `test_economy_catalog.gd`, `test_cost_profiles.gd`, `test_crash_cost_fleet.gd` and `test_crash_cost_common_coverage.gd` in `app/tests/`. The last test checks essential groups independently, every declared zone and archive round trips. Include affected incident, transaction and report consumers.

```sh
python3 research/crash-economics/build_catalog.py
python3 research/crash-economics/build_runtime.py
python3 research/crash-economics/build_catalog.py --check
python3 research/crash-economics/build_runtime.py --check
python3 research/crash-economics/test_runtime_data.py
python3 research/crash-economics/audit_game_costs.py
```

The profile generator refuses a service that costs more than the new part. It also scales the depth limits, which are written for the 2.88 kg Ugly Stik 60, by the size and structure of each airplane. [Damage and costs](../../.agents/skills/openrc-vehicles/references/damage-and-costs.md#rules-for-zones-and-prices) has the rule.

## Cars and boats

Ground vehicles and boats have no contact dossier. Their bill follows the damage values they already show, with prices in [vehicle-costs.json](../../app/data/economy/vehicle-costs.json). [How it works](../../.agents/skills/openrc-vehicles/references/damage-and-costs.md#cars-tracks-and-boats).

## Preserve price and incident identities

Run the [price upkeep audit](../research/crash-damage-investigations/CR-38a/README.md) with an explicit as-of date when adding or refreshing a dossier. Review each observation date, package contents, approximation and gap. The catalog snapshot date does not refresh an older offer. For a price revision, retain the previous snapshot and run the [snapshot comparison](../research/crash-damage-investigations/CR-38b/README.md). Record product, package, seller and terms. Recheck even recent sale quotes.

An offer change cannot change flight physics/replay or reprice a historical incident. A hardware change goes through physical regeneration, mass/CG/inertia, Workshop and conformance checks. Active economic checkpoints pin physical source, catalog, recipes and contact bindings and refuse incompatible refreshes. New reports retain an integrity-checked envelope and active receipt. A replacement-comparison archive records selected costs/unit coverage. Old raw snapshots remain visibly unverified and view-only. Require a positive affected quantity per explicit assessment. Pending total-loss inspection keeps aggregate salvage unknown unless explicitly ineligible. Itemize confirmed reuse credits. [Checkpoint/archive limits](../research/crash-damage-investigations/CR-30c/README.md) · [Salvage and scope](../research/crash-damage-investigations/CR-31h/README.md)

## Heron 110

The three Heron versions share one airframe and differ in engine or motor. All prices are game allowances except two comparisons, seen on 2026-12-30: the float parts add up to the [Hangar 9 HAN6030 1/5 scale float set](https://amainhobbies.com/hangar-9-carbon-cub-15cc-1-5scale-float-set-han6030/p482161) at $269.99 (on backorder), and the G30 engine uses the last list price of a DLE-30, $329.99 (discontinued). Neither is a claim that the part fits.

| Part | Price |
| --- | --- |
| Float, each | $100 |
| Float struts | $39.99 |
| Water rudder, each | $15 |
| Wing half, each | $150 |
| Tail | $90 |
| Fuselage | $250 |

A water landing is free until the floats meet the water at 3.5 m/s or more. That is the [float law's own limit](../../app/physics/twin_floats.gd); it ends the flight and bills the float that hit first.
