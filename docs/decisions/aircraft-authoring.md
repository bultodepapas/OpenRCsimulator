# Aircraft authoring and identity

Scope: consequential choices and trade-offs for aircraft authoring and identity. [Decision index](../DECISIONS.md) · [Current roadmap](../../ROADMAP.md). Dated evidence retains its original scope; the linked guides own current operation.

## Strict aircraft data and reusable capability admission

**AS-06…14.** `openrc-aircraft v2` quantities carry units and provenance, with explicit capabilities and module combinations. New sources declare physical IDs; historical ID-less v2 data retain compatibility identities. Shared admission classifies the same model for flight and Workshop, while numerical feasibility still requires validation. New topologies such as elevons, tailless airframes and pushers extend the contract instead of masquerading as conventional tails or creating aircraft-ID branches. V1 remains an explicit historical reader. [Aircraft contract](../AIRCRAFT_CONTRACT.md), [shared admission](../research/aircraft-standardization/AS-06-14/README.md#shared-flight-admission-as-0714-r1-2026-10-26), [X8 topology](../research/skywalker-x8/X8-04/README.md).

## Stock selection does not redefine technical aircraft identity

**EL1e-STIK, 2026-11-08.** Keep the prescribed basic Stik as the default and common test reference; substituting the finite 61FX would change its dynamics and saved identities despite the similar engine name. A separate player-selection filter reduces stock Stiks to basic and experimental Electric 6S while retaining all finite-glow technical IDs, tests and saved bases. Preserve a hidden saved selection until an explicit successful stock-choice/Fly save. One electric ID owns ideal and finite-pack modes; Workshop remains explicitly ideal until its separate pack-editing contract exists. Use an independent closed model overlay to preserve basic manifest bytes; share the unchanged donor wheel profile by a closed key alias to keep the global registry and saved dependency hashes intact. This decision does not promote estimated hardware or waive source/replay/native guards. [Current Stik guide](../UGLY-STIK-PLAN.md#stock-configurations), [implementation and limits](../research/propulsion/ugly-stik-implementation-2026-11-08.md).

## Home lists every vehicle; the aircraft catalog stays aircraft-only

**UI-39, 2026-11-12.** Owner request: select the RC cars, the FPV quad and the RC blimp in Home like any aircraft, and remove the RC garage page. A Home-only roster (`app_state/vehicle_roster.gd`) lists the stock aircraft, then those vehicles. The aircraft catalog is not extended: physics, trim, flight preparation, Workshop and the `[flight] aircraft` / `[liveries]` preferences rely on it being aircraft-only. Home keeps the last aircraft while a vehicle is selected. Fly starts the vehicle in its existing exclusive activity slot. Its setup, wind and start stay in the activity's own menu; the car's in-activity garage is unchanged. The selection persists in the additive `[flight] home_vehicle` and `airship_skin` keys. The blimp's skins are its paints. Revisit this when a vehicle needs Home launch options (start, conditions, failures); give it its own admission rather than borrowing the airplane rules. [Menu plan](../plans/menu-redesign.md).

## Declarative imported models retain authored identity

**AS-09/10 / CR-09c / F4U.** Generated manifests bind source bytes, pivots, hinges, crash sections and supported articulations so shared consumers need no per-aircraft assembly logic. Geometry and animation share their authored kinematics with physical contacts where applicable. Whole-airframe livery GLBs are an accepted F4U delivery tradeoff, not a universal requirement; capacity, paint lists and export poses belong in the aircraft's contract. [Imported construction](../research/aircraft-standardization/AS-09-10-import/README.md), [F4U livery rationale](../research/f4u-corsair/F4U-16/README.md), [delivery guide](../aircraft/BLENDER-AIRCRAFT-DELIVERY.md).

## One Workshop pipeline; separate physical and appearance builds

**AE-12/13/24 / AS.** Compose capability-based transforms and generated descriptors across the fleet instead of copying formulas or editor screens for each aircraft. Physical builds pin their base, dependencies and compiler; presentation revisions remain independently immutable. Old builds are readable without silent rebasing, and fixed-station mass editing does not authorize arbitrary component relocation. This makes ordinary aircraft additions data/asset work while preserving replay identity. [Workshop contract](../AIRCRAFT-WORKSHOP.md), [mass-editing decision](../research/aircraft-editor/AE-12-13/README.md).

## Reuse source assets without erasing their terms

Suitable supplied or freely obtainable assets take precedence over recreating equivalents. Their source identity, conversion and redistribution terms remain distinct from the project's MIT code license. An owner's aircraft-specific name or clearance decision does not clear every downloaded model. The [aircraft licensing record](../AIRCRAFT-LICENSING.md) owns those cases, and the [source-delivery index](../../assets/source-deliveries/README.md) owns the asset references. Revisit a source when its suitability, provenance or distributable form changes.
