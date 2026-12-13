# Crash costs in OpenRC Simulator

**CR-40 audit · 13 December 2026** · Source `07cbecdc7e269ed7c1dcccd781448ae8af24b5a6` · Ledger candidate `1a148a60` · Report candidate `c20c07d9`

**The largest realism error is the choice of damage evidence.** At 3,000 rpm the same modeled Stik propeller strike costs $5.39 at 12.00 m/s and $55.39 at 12.01 m/s. The extra centimeter per second triggers two fixed service charges. Changing the propeller price cannot fix that discontinuity. Preserve the cents arithmetic and the separation between physics and prices. Change which observations justify a repair or a replacement.

[Component prices](component-costs.csv) · [Package contents](packages.csv) · [Service exceptions](service-review.csv) · [Market checks](../../../../research/crash-economics/market-review-20261213.csv) · [Delivery order](#delivery-order) · [Reproduction](#verification)

## What changed on this branch

| Priority | Failure reproduced | Candidate and regression |
| --- | --- | --- |
| P1 · checkpoint | A quiet 20% main-wheel compression followed by a held 90% sample left the damage revision at zero until frame release. Main chose a visual-only snapshot before calling the ledger. | [Main](../../../../app/main.gd) now asks [Incident.has_checkpoint_damage](../../../../app/economy/incident.gd) to drain first. The ordinary per-tick predicate keeps its one-frame allowance. The isolated outer gate changed from no envelope to an envelope with 700 cents. [Round-two tests](../../../../app/tests/test_crash_cost_round2.gd) restore that quote. |
| P1 · evidence integrity | A malformed high sample followed by a valid low sample could transfer the high peak into the valid packet. The reverse order could discard good evidence. A change of travel from 0.10 to 0.20 m could divide the old peak by a new limit. | Validate contributors before discarding their identities. Split a run when travel changes. Preserve delayed refusal and valid charges in both orders. Malformed IDs and changing travel are injected boundary tests. There is no evidence the stock producer emits either sequence. |
| P2 · report | A same-incident Shop refresh reset the automatic presentation flag. Motion could no longer dismiss the card. | [Report](../../../../app/ui/accident_report.gd) preserves automatic dismissal through quote refreshes. An explicit reopen still pins the card. [CR-39 test](../../../../app/tests/test_economy_cr39.gd) exercises both cases. |

The fixes leave the solver, event schemas, price books, service amounts and stored receipt formats unchanged. The [current guide](../../../CRASH-DAMAGE-PLAN.md#accident-costs-in-the-current-game) now distinguishes 13 profiles from the eight earlier desktop journeys.

## How an impact becomes a quote

1. **Contact.** [FlightSession](../../../../app/sim/flight_session.gd) publishes accepted observations at 240 Hz. See lines 2642–2681, 2892–2944, 3503–3524 and 4800–4811 at the audit base. The support observer reads committed endpoint compression. [Contact events](../../../../app/sim/aircraft_contact_events.gd) validate tick, lifecycle, binding, event ID and measurements. Interactive play enables the cost observer separately from wreck graphics. Capture, trace and scripted runs bypass the normal reporting path.
2. **Assessment.** The [incident ledger](../../../../app/economy/incident.gd) deduplicates recent evidence and tracks open contacts, summaries, uncertainty and revision-bound decisions. [DamageAssessment](../../../../app/economy/damage_assessment.gd) indexes by probe source and ID and applies component overrides. A closing contact can clear, request service, replace or require inspection. Water, a missing channel or an unresolved grouped count can leave the total unknown. The dedicated strike path charges one declared propeller. It bypasses the generic propeller zone response.
3. **Money.** [Calculator](../../../../app/economy/calculator.gd) prices the assessed scope. [CostTransaction](../../../../app/economy/cost_transaction.gd) creates one coverage token per required replacement unit, tests packages and reconciles the selected receipt. [PackageOptimizer](../../../../app/economy/package_optimizer.gd) is bounded to 64 units, 512 candidates and a default 100,000 search nodes. Its optimum applies only to eligible declared choices. Surplus carries no resale credit. The report can show a known subtotal with a null final total. A complete local quote says nothing about unobserved internals.
4. **Labor and materials.** In the automatic flow sum selected purchases, group services, applicable fees and labor once. All current profiles use $45/h for Shop, minutes per affected financial group and one five-minute setup when work exists. Each work line rounds half up in integer cents. DIY values the owner's time at zero cash. The [recipe planner](../../../../app/economy/repair_planner.gd) separately needs inspected scope and quantities. The [two recipes](../../../../app/data/economy/repair-recipes.json) include a priced film patch and an unpriced structural candidate. A 10 in² film requirement uses 10,000 of 1,833,000 milli-in². At 2,299 cents per roll it allocates 13 cents of consumption rounded up, or $22.99 cash for one roll from empty stock. This calculation cannot establish structural repairability.
5. **Publication.** Main enables worker valuation and archive writes. A nonterminal incident may show a card after two seconds of supported rest at the [settlement thresholds](../../../../app/economy/settlement.gd). The [archive codec](../../../../app/economy/report_archive.gd) protects a frozen latest report at `user://last_accident.json`. The writer uses a temporary file and rename. A [paired checkpoint](../../../../app/economy/checkpoint.gd) also checks the live installation and financial identities. Price refreshes must leave historical amounts frozen.

### What the database contains

The runtime reads versioned local JSON. No live merchant request or SQL service participates in the quote.

| Owner | Role and constraint |
| --- | --- |
| [Observations](../../../../research/crash-economics/catalog.json) and [fleet dossiers](../../../../research/crash-economics/aircraft-costing.json) | CR-28 research prices and the legacy inventory. [build_catalog.py](../../../../research/crash-economics/build_catalog.py) and [build_runtime.py](../../../../research/crash-economics/build_runtime.py) own regeneration. The October 25 legacy snapshot covers 14 routes including X-Cell. |
| [Profile source](../../../../research/crash-economics/cost-profiles.json) and [builder](../../../../research/crash-economics/build_profiles.py) | The generated [v3 companion](../../../../app/data/economy/cost-profiles.json) pins the legacy digest and reviewed physical bytes, including registered pack variants. [Catalog](../../../../app/economy/catalog.gd) and [CostProfile](../../../../app/economy/cost_profile.gd) produce the v2 financial dossier and `local-contact-v2` rules. Financial children can split an inclusive group without adding mass. Unsupported Workshop edits must fail closed. |
| [Statistics](../../../../app/statistics/detector.gd) and [reducer](../../../../app/statistics/reducer.gd) | A crash counter and an economic incident have different lifetimes. A continuing prop strike can cost money without a terminal crash. The last report is a snapshot. There is no wallet, paid invoice, persistent stock ledger or safe join by timestamp alone. |

**Two audits answer different questions.** The [legacy price review](../../../../research/crash-economics/audit_prices.py) as of 2026-12-13 returned 143 observations, 96 unmapped references, 10 incomplete legacy routes and three sale rechecks. All observation dates were within the 90-day review window. This queue cannot establish normal-play coverage. The [new audit](../../../../research/crash-economics/audit_game_costs.py) reads the generated game profiles after checking the source and catalog identities. Of 248 financial rows, 11 carry exact-product prices, 54 use proxies and 183 use estimates. Only 60 have a direct offer key. Five proxies have no such key. The 188 rows without a key can include narrative and composite evidence.

**Date mismatch.** The profile snapshot and global allowance note still say November 9. All 33 rows for Extra EP and Twin Porter contain November 30 notes. Keep per-offer observation, per-rule authorship and book publication dates distinct. An updated header must never reset the age of the underlying evidence.

## Fleet cost table

USD, individual unit price × installed financial quantity, before package substitution or labor. This is a sum of line values. Charging this amount on every crash would be wrong. A direct path is a declared hull or gear mapping, the strike part or a follow-up. It does not guarantee a specific disposition, channel availability or reachability in a flight.

| Profile | Rows | Direct | Exact / proxy / estimate | Individual sum | Value without direct path |
| --- | ---: | ---: | ---: | ---: | ---: |
| Jensen Ugly Stik | 16 | 9 | 1 / 4 / 11 | $954.31 | $293.95 |
| Stik 61FX | 16 | 9 | 1 / 4 / 11 | $954.31 | $293.95 |
| Stik 55AX | 16 | 9 | 1 / 4 / 11 | $954.31 | $293.95 |
| Stik FS-64V | 16 | 9 | 2 / 3 / 11 | $1,260.57 | $293.95 |
| Stik electric 6S | 20 | 12 | 0 / 4 / 16 | $988.78 | $398.94 |
| GP Extra 300S | 21 | 10 | 1 / 2 / 18 | $1,098.29 | $482.93 |
| Extra 300 EP | 15 | 9 | 0 / 0 / 15 | $393.00 | $134.00 |
| Twin Porter | 18 | 18 | 0 / 0 / 18 | $452.00 | $0.00 |
| P-51D | 26 | 15 | 1 / 3 / 22 | $8,936.70 | $2,092.70 |
| F4U Corsair | 31 | 13 | 0 / 11 / 20 | $12,643.87 | $2,992.89 |
| Avanti A200 P100-RX | 20 | 10 | 1 / 3 / 16 | $9,625.12 | $2,245.12 |
| Turbo Lumber | 14 | 8 | 0 / 8 / 6 | $605.83 | $333.91 |
| MoonRunner X99 | 19 | 6 | 3 / 8 / 8 | $1,735.05 | $1,335.19 |

The [registry](../../../../app/app_state/aircraft_catalog.gd) retains three hidden glow installations and ten selectable airplanes. X-Cell is outside the financial model. The 248 rows represent 291 financial units. **111 rows lack a direct event path.** Prioritize inspections for the MoonRunner payload, Corsair controls and Avanti avionics. A nearby probe alone does not warrant billing them. The [Twin Porter](../../../../app/data/aircraft/guaro3d_twin_porter.json) has all rows mapped but uses a single virtual propulsion axis. Record one modeled propeller charge without inventing a left or right failure.

The component CSV uses USD cents. Read multiple service amounts separated by `|` as alternatives by evidence source. Never sum them. Blank offer and service cells indicate missing links or inapplicable actions. Shared setup applies once. The package CSV compares the entire supplied set against its separate prices. The savings for one incident depend on which items actually need replacement.

## What speed actually changes

| Evidence | Current decision | Consequence |
| --- | --- | --- |
| Hull contact | Of 261 hull zones, 240 use penetration depth. For a nonterminal observation below 3 mm the rule clears, from 3 to below 25 mm it services, and at 25 mm it replaces. These zones also authorize replacement on a qualifying terminal impact regardless of depth. | Body speed, scrape duration and absorbed energy do not directly set the service price. A terminal rule can bypass a missing depth channel. |
| Normal-speed profiles | The remaining 21 hull zones use `contact_normal_proxy_mps`. Read per-target overrides. Hull contacts use prior rigid-point speed, hull impacts use detected velocity projected onto the surface normal, and scenery/bank crossings use their own samples. | A value in m/s needs its sample stage. Treat different stages as separate evidence until reconciled. |
| Gear | 36 gear zones use compression divided by travel. Below 0.8 is clear, [0.8, 1) selects service, and at or above 1.0 selects replacement. The terminal override also applies. | A Stik main gear service is $7 and replacement is $35. Both wheels point to the same financial group. Raw compression cannot be merged across different travel limits. |
| Propeller | 12 prop zones. All 39 follow-ups use the same two speed and rpm boundaries across different installations. The strike velocity is rotated body-origin translation. | The propeller itself is separate. At ≤12 m/s **and** ≤6,000 rpm follow-ups clear. At ≥45 m/s **or** ≥20,000 rpm they recommend replacement. Between bands they select service. Missing evidence requires inspection. |

**Measured software outcomes.** Each row below starts a fresh ledger with constructed observations through the production serializers. Prices are USD for local scope. No destructive flight, real failure probability or physically attainable maximum rpm is implied. [Executable cases](../../../../research/crash-economics/probe_cost_boundaries.gd)

| Controlled input | Result | Explanation |
| --- | --- | --- |
| Stik strike at 3,000 rpm, vary translation through 12.00 / 12.01 / 44.99 / 45.00 m/s | $5.39 / $55.39 / $55.39 / $275.38 | Prop only, then two $25 services, then $249.99 engine with muffler plus $20 mount and prop. Speed boundaries are 43.2 and 162 km/h. |
| Stik strike at 5 m/s, vary rpm through 6,000 / 6,001 / 19,999 / 20,000 | Same four totals | Isolates rpm. The last two values are boundary fixtures. |
| Stik spinner at 3 / 24.999 / 25 mm | $22.99 / $22.99 / $10.00 | The service allowance exceeds the part by $12.99. The same isolated inversion exists in the other four Stik profiles and GP Extra. |
| Stik wing, 30 mm, DIY then Shop | $119.99 / $138.74 | (20 + 5) min × $0.75/min adds $18.75. |
| Stik wing, body, tail, main gear, then add 90% nose support | $350 / $357 | $354.98 of individual replacements selects the $350 package. Nose gear is supplied as surplus because the existing decision calls for service. |
| Avanti belly `probe_belly_station_plus_six`, fixed 14 mm, vary normal proxy through 3 / 20 / 37 / 42 m/s | $25 / $1,480 / $4,200 / $4,580 | Structure, turbine and accessories cross different bands. At 20 m/s the fuselage is replaced and both other groups are serviced. |

### Where physics and economics diverge

[HullContact](../../../../app/physics/hull_contact.gd) lines 493–538 evaluate a new flat-ground penetration using previous rigid-point velocity with angular motion and [effective mass](../../../../app/physics/effective_mass.gd). Default terminal criteria include normal-mode energy divided by aircraft mass at least 2.5 J/kg, or penetration beyond 80 mm. Aircraft-specific tolerances and other surfaces have their own rules. A **terminal flight** controls simulation state. A **replacement** requires a decision for the component in question.

[SceneryCollision](../../../../app/sim/scenery_collision.gd) lines 238–279 and 424–434 compute approaching point speed, effective mass and incident energy. A hard terminal obstacle ends the flight for a qualifying inward crossing. For the same Stik wingtip, an isolated hard impact at 0.1 and 30 m/s inward leads by code inspection to the same $119.99 replacement. The corresponding normal energy per kg of effective mass is 0.005 versus 450 J/kg. This is a policy counterexample, separate from the executed fixtures. Keep a stop for flight control independent of the evidence for a purchase.

[ImpactSnapshot](../../../../app/physics/impact_snapshot.gd) lines 110–129 captures detected point velocity. [DamageAssessment](../../../../app/economy/damage_assessment.gd) lines 176–272 can read a prior sample for ongoing contact and a detected sample for terminal impact. Test the same probe and tick as a contact with a subsequent terminal amendment and as a single upgraded publication. Use matched witnesses first. A synthetic 37 versus 20 m/s switch on Avanti demonstrates sensitivity, without proving that a real flight diverges.

Continuing disc contact admits rotation at 300 rpm or above after a power cut. The simultaneous terminal observer also requires a running engine and excludes the water trigger. Compare coasting, powered and stopped rotors at equal geometry before aligning those policies. A disc test alone cannot locate a stationary blade or distinguish twin rotors.

## Price review

The [market review CSV](../../../../research/crash-economics/market-review-20261213.csv) has 34 scope references across 33 vendor URLs. It preserves SKU, sold package, currency, integer minor units, status, use and reason. One battery listing serves two installations. December 13 is the review date. Cached pages have mixed ages and cannot establish the seller's price-effective date or today's stock. USD references exclude added freight and destination taxes. One EUR row retains VAT. Empty amount means unknown. The CSV is outside runtime generation. A scope ID is the subject under review, never authority to charge that row.

| Priority | Evidence and action |
| --- | --- |
| 1 · Extra EP | [Physical inventory](../../../../app/data/aircraft/extra_300_electric.json) names APC 9x6E. The game assigns $6. [APC LP09060E](https://www.apcprop.com/product/9x6e/) lists $3.22 including rings. Check rotation, revision and installed coverage. Promote through the dossier pipeline after review. The single-item difference is −$2.78. |
| 2 · Stik | [APC LP12060](https://www.apcprop.com/product/12x6/) matches $5.39. The prior $33.99 Savox sale link redirected to an archived page. [ServoCity](https://www.servocity.com/sc0252mg-standard-digital-servo/) and [Servos.net](https://servos.net/collections/servos/products/savsc0252mgp-standard-digital-servo) displayed $43.99. The latter was sold out. Four proxies would move the individual reference by $40. These controls have no direct damage rule on Jensen. Keep the [55AX package](https://www.horizonhobby.com/product/55ax-abl-.55-airplane-glow-engine-with-muffler/OSMG0557.html) explicitly approximate for the original 61FX. |
| 3 · Film | [Vortex HANU871](https://vortexhobbies.com/hangar-ultracote-deep-red-hanu871-p-25026.html) displayed $22.99 and [Horizon](https://www.horizonhobby.com/product/ultracote-deep-red/HANU871.html) $19.99. Confirm equivalent roll area, color and stock. A covering roll cannot justify an automatic spinner service of the same amount. |
| 4 · Avanti | The [installation manual, p. 2](https://www.sebart.it/download/AVANTI%20S%20JET%202.2m-Manual%20Intro.pdf#page=2) lists five and three servo positions, two receiver packs and the A200-13 tube. [Jet pump](https://www.powerbox-americas.com/products/powerbox-jet-smokepump) plus an illustrative [gyro](https://www.powerbox-americas.com/collections/igyro-systems/products/powerbox-igyro%E2%84%A23xtra) ([3620](https://www.powerbox-systems.com/en/902/powerbox-igyro-3xtra?languageswitch=1)) total $544 versus $300 for the whole avionics group. Verify actual optional equipment before splitting the row. The [A200-13](https://iminitra.sk/jet-exhaust-pipes--vyfukove-potrubie-pre-turbinu/produkt/7693/559) was €139 gross, unavailable. Exclude the P160–180 tube. |
| 5 · Lumber | [PNP](https://www.horizonhobby.com/product/turbo-timber-evolution-1.5m-pnp-includes-floats/EFL105275B.html) is a $299.99 comparison for fictional hardware. The game package supplies $450.85 of individually priced contents. Keep the receiver and battery outside. Verify bare wing versus included servos before changing the declared contents. |

[All 16 exceptions](service-review.csv) compare one group service to the entire group's individual parts price. Six are spinner-depth rules and ten are strike follow-ups. Some services can involve extra work. The ledger deliberately sets `replacement_comparable = false`. A blanket minimum would discard necessary fees and could turn partial evidence into false certainty.

## Delivery order

### 1. Protect the bill before tuning

- **1a · CR-30 / F1.** Run the two isolated fixes through the pinned complete scene. Start with a quiet wheel, hold the first damaging sample, call Main.checkpoint before frame release, restore into the identical installation and verify $7 exactly once. Repeat on electric Stik and with ordinary low support. Test rejection in both orders, duplicates, different limits and one to four ticks per frame. Preserve full per-tick observation for non-support events.
- **1b · CR-30c / CR-39.** A coalesced wheel peak is stored at the last tick. Replay the original last low packet after a higher earlier peak and check for a conflicting digest. If confirmed, preserve separate bounded raw-event proof and peak provenance. [Incident.archive](../../../../app/economy/incident.gd) also discards the final forced flush result. Test read-only storage followed by immediate restart and exit. Preserve the previous valid file and show unsaved status without blocking restart.
- **1c · UI.** Repeat automatic and manually reopened cards through Shop, package changes and renewed movement. Test English and Spanish at 1920×1080, including keyboard/controller focus, inactive windows and archive recovery. A partial estimate must label its known subtotal and pending scope.

### 2. Repair commercial comparisons

- **2a · CR-38 / AS.** Triage the four most useful sources first, Extra EP propeller, Stik servo, covering film and Avanti avionics. Add dated observations to the [component](../../../../research/crash-economics/price-research-components.json) or [fleet](../../../../research/crash-economics/price-research-fleet.json) input. Pin exact package quantities, inclusions, price terms and stock. Follow the [dossier guide](../../../aircraft/damage-cost-dossiers.md) and compare before/after snapshots. For a new offer ID, update the validated legacy row and companion together. Preserve old reports and reject incompatible active checkpoints.
- **2b · CR-31 / CR-40.** For each flagged service record what a replacement actually displaces. Separate diagnosis already incurred, avoidable materials, external service and refit minutes. Permit a substitution only when inventory, affected quantity, scope and package inclusions agree. Leave unknown work pending. With an approved equivalent spinner, the $10 part can replace $22.99 of avoidable service. With $7 of mandatory inspection, keep the $357 basket and display the reason.
- **2c · CR-31d.** Evaluate replacement and inspected repair combinations together only for explicitly substitutable groups. Constrain by disjoint coverage, cap search, preserve deterministic ties, expose incomplete search and test small cases by exhaustive enumeration. An identical set of lines in a different order must yield the same receipt. Preserve the existing package-only fallback.

### 3. Make contact evidence more realistic

- **3a · SF / CR-33.** Add an opt-in, detached float64 witness to accepted events before changing charges. Carry episode ID, tick, sample stage, probe, obstacle, unit normal, contact arm, velocity, angular velocity, effective mass, surface, normal impulse if solved and dissipated work if supported. Distinguish unknown from measured zero. Mirror the native C++ producer and GDScript reference, compare output on the same accepted tape, and keep offers out of physics and replay identities.
- **3b · CR-33b.** Reuse [ImpactBudget](../../../../app/economy/impact_budget.gd). In one frame of reference use `v_rel = v_CG + ω × r − v_surface`, `v_n = max(0, −v_rel · n)`. For a fixed obstacle use `1/m_eff = 1/m + (r × n)ᵀ I⁻¹ (r × n)`. The isolated normal loss estimate is `0.5 m_eff v_n² (1 − e²)`. At equal 20 m/s point speed, 2 and 20 m/s normal components give 2 and 200 J of incident normal energy for an illustrative 1 kg effective mass. Neither number is an invoice. Allocate simultaneous contacts once against a shared budget. Integrate accepted sliding work separately, never multiplying peak force by an assumed one-tick duration. See [Box2D approach speed](https://box2d.org/documentation/group__events.html) and [impulse semantics](https://box2d.org/documentation/group__collision.html) for event design, with no new engine dependency.
- **3c · CR-07 / CR-33c.** Feed supported intervals into [ComponentResolver](../../../../app/economy/component_resolver.gd) in comparison-only mode. Match Stik wood, Lumber foam and Avanti composite cases by normal speed, point, material and rotation. Vary slide length, wind, rpm, rebound and surface independently. Use source-pinned inspection records and itemized repairs. Hold out whole incidents and airframes to measure false replacement, missed damage, unresolved fraction and absolute error in cents. A contact without calibrated strength evidence stays a game estimate or inspection. Gate separated parts, thermal damage and water independently.
- **3d · CR-40.** Record candidate and current decisions side by side. Promote a rule only after checking boundary ±ε, quiet taxi, hard landing, wingtip scrape, prop coast, glancing obstacle, immersion, two simultaneous probes, bounce, finite pack and restore. Preserve deterministic ordering, single-counted energy and identical flight state with costing off. Keep the old policy and versioned receipt reader available for rollback.

### 4. Measure the cost of correctness

[Rolling benchmark](../../../../research/crash-economics/benchmark_support.gd) · Linux x86-64, Xeon Platinum 8573C, headless Godot 4.7.2. One Stik ledger, three wheels, synthetic constant 20% compression. Excludes sample creation, solver, UI, disk and report pricing. Five warm-up and 40 measured batches of 120 ticks per cadence. Two runs each in base / candidate / candidate / base order, nearest-rank microseconds per tick over batch averages.

| Release interval | Base p50 | Candidate p50 | Base p95 | Candidate p95 |
| --- | ---: | ---: | ---: | ---: |
| 1 tick | 269 / 212 | 307 / 330 | 390 / 229 | 339 / 380 |
| 2 ticks | 155 / 111 | 202 / 170 | 197 / 152 | 386 / 272 |
| 4 ticks | 87 / 67 | 140 / 117 | 180 / 104 | 189 / 140 |

**The corrected merge costs more in these samples.** Even the one-tick control varies. Do not extrapolate a hardware budget from this host. First measure event validation, duplicate proofs, hashing and summary updates separately. A validated compact C++ wheel batch could reuse immutable binding IDs and signed-off travel with exact event checks at the boundary. Retain the current implementation until malformed-input rejection, digest identity, peak decisions and restore parity pass. Do not simply skip validation.

For valuation, profile repeated calculation between `Incident._recalculate`, `CostTransaction.package_candidates` and purchase options. Share a prevalidated base calculation only within the same immutable revision and book hashes. Invalidate on assessment, labor, quote or installation changes. Benchmark a 100-part bill against the plan's proposed 10 ms target. Gate P applies to the **whole tick** at ≤500 µs p95 of 120-tick batch averages on the accepted host. Repeat on Windows, Linux and Apple Silicon with confirmed backend selection, plus the disabled observer control.

## Verification

A focused checkout used repository line-ending attributes. Raw Git blobs use LF where the [checkout rules](../../../../.gitattributes) require CRLF for aircraft. Comparing raw blobs initially caused a false source-hash failure. Normal Git materialization restored the expected hashes without rebinding any aircraft. The following checks run from the repository root.

```sh
E=research/crash-economics
A=docs/research/crash-damage-investigations/CR-40-AUD-2026-12-13
python3 "$E/build_catalog.py" --check
python3 "$E/build_runtime.py" --check
python3 "$E/audit_prices.py" --as-of 2026-12-13 --out .tools/cr40-price-review.json
python3 "$E/audit_game_costs.py" --market "$E/market-review-20261213.csv" --check "$A"
python3 -m unittest discover -s "$E" -p 'test_*.py'
```

Use `--out <new-directory>` instead of `--check "$A"` to export a new table. Keep this dated evidence frozen. The separate market check validates links to scope IDs, currency, amounts, duplicates and required context. It does not visit vendors.

**Observed.** Both generators passed. Python 3.12 passed 90 tests. The [checked runner](../../../tools/shared.md#one-godot-script) passed 18 scripts with 2,719 checks and the 19-case price probe. The common fleet script exercised 13 profiles, 309 zones, 340 target associations and 39 follow-ups. Five new wheel assertions failed on the old behavior and one automatic dismissal assertion failed before its fix. An additional isolated test used the extracted Main checkpoint method with stub visual owners and a real ledger. It reproduced the envelope decision only.

The headless checks used a focused project containing the required sources, physical data, financial files, Spanish translation and original 240 Hz settings on Linux Godot `4.7.2.stable.official.ed1daf0bf`. Full scene dependencies and autoloads were outside the fixture. The repository pins `4.8.beta2.official.cafc17a19`. Full pinned scene restore, CI, native flight parity, rendered acceptance, physical calibration and target-machine timing remain open.

For a complete checkout follow the [runner and pool guide](../../../tools/shared.md#one-godot-script). The commands below are the local path for an unenrolled host without a configured pool. Import a fresh checkout first. Run the benchmark separately from other jobs.

```sh
G="$(app/get-godot.sh)"
run_cost_check() {
  python3 tools/godot/run_checked.py --timeout 180 -- "$G" --headless --path app --audio-driver Dummy --script "$1"
}
for name in cost_profiles cost_transaction crash_cost_fleet crash_cost_incident crash_cost_round2 crash_cost_common_coverage \
  economy_calculator economy_catalog economy_component_resolver economy_cr39 economy_impact_budget economy_inspection \
  economy_package_optimizer economy_repair_details economy_repair_planner economy_replacement_quote economy_report_archive economy_thermal_budget
do
  run_cost_check "res://tests/test_$name.gd" || exit 1
done
run_cost_check "$PWD/research/crash-economics/probe_cost_boundaries.gd" || exit 1
run_cost_check "$PWD/research/crash-economics/benchmark_support.gd"
```

Before merging, also run `test_accident_ledger_hold.gd`, `test_economy_checkpoint.gd`, `test_accident_integration.gd`, `test_crash_cost_producers.gd` and `test_crash_cost_game_flow.gd` against the pinned complete application. Require a real Main checkpoint between the held peak and frame release. The [economics plan](../../../plans/crash-damage-economics.md#9-delivery-steps-and-acceptance) owns release gates.
