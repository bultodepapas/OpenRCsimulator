# Flight-model choices

Scope: consequential choices and trade-offs for flight-model choices. [Decision index](../DECISIONS.md) · [Current roadmap](../../ROADMAP.md). Dated evidence retains its original scope; the linked guides own current operation.

## Extend aerodynamic regimes without hiding missing physics

**D9 / D11 / E0a2c / EX-14.** Retain the attached-flow oracle where applicable and use local force/moment laws outside it, with shared physical definitions and consistency checks at regime joins. Aircraft-specific opt-in terms preserve unrelated configurations while new laws qualify. A static fit cannot replace downwash dynamics or establish spin behavior: the Stik's retained post-stall blend and the Extra's fitted polar are separate decisions. The withdrawn P51-22 wing-in-jet repair hypothesis is not an outstanding requirement; its corrected pilot diagnosis remains in evidence. [E0a2c](../research/aero-consistency/E0a2c/README.md), [D8b-R2d](../research/flight-robustness/D8b-R2/analog/README.md), [EX-14h](../research/extra-300-realism/EX-14/README.md#ex-14h--post-stall-wing-polar), [P51-22 correction](../research/p51-realism/P51-22/README.md#resolution--2026-10-16).

**EX-14i.** Admit an explicit, estimated separated-wing force-offset couple for conventional wings without flaps. Preserve attached-flight behavior and expose the remaining hands-off stall and spiral-spin limits; a previously rotating trajectory is not independent evidence for keeping a missing section moment. [Mechanism and comparisons](../research/extra-300-realism/EX-14/README.md#ex-14i--separated-wing-force-offset-2026-11-09).

**D11i / v0.2.2 (2026-11-10).** The owner authorized a 30% elevator-moment consistency band for the electric Stik, guarded by equality with the donor's raw aerodynamic and reference data in both electrical modes. This accepts a known discrepancy between internal models while retaining explicit lineage rejection and the other aircraft's existing bands. It does not qualify physical elevator response. [Scope and limits](../UGLY-STIK-PLAN.md#limits-and-acceptance).

## Share mechanics while keeping propulsion sources distinct

**G2 / NITRO / AV.** Electrical, turbine, two-stroke and true four-stroke sources retain their own power and lifecycle laws; supported coupled routes solve shaft/body reactions at the same integration stages. Installed profiles bind source data and calibration instead of borrowing a rating as installed performance. This permits shared mechanics without pretending all legacy routes use the newest shaft model. [Propulsion contract](../PROPULSION-CORE-PLAN.md), [glow guide](../GLOW-ENGINES.md), [turbine coupling](../research/turbine-realism/AV-20/README.md).

## Keep finite resources and mass properties physically coherent

**FUEL-00-R1 / FUEL-12 / BAT-13.** The fixed solver datum is the authored reference-inventory CG, not `plan_cg` or the current fill-dependent CG. Fuel changes mass, CG, inertia, contact response and source state through the accepted transaction. Eligible catalog aircraft with `battery_data` use finite packs by default, superseding the earlier ideal-default recommendation; declared ideal/fixed-voltage routes remain explicit exceptions. Pickup geometry and chemistry are not inferred from a generic fuel label. The [fuel standard](../FUEL-SYSTEM.md) and [battery specification](../research/battery/BAT-04/specification.md) own exact semantics; [Workshop](../AIRCRAFT-WORKSHOP.md) owns its source exceptions.

## Admit the Twin Porter with an explicit equal-drive approximation

**GTP-03 (2026-11-30).** The first experimental Guaro3d Twin Porter uses the existing electric stage with one equivalent centerline drive and two synchronized visual rotors. Two identical, co-rotating motors at equal duty, RPM and axial inflow retain Kv, halve resistance, and double no-load current, rotating inertia and each represented Ct/Cp coefficient. One shared pack supplies the combined demand. This preserves the qualified native/reference state and replay contracts while the aircraft becomes available for flight.

The approximation does not admit independent-engine failure, differential thrust, separate wakes, outboard rotor contacts or thermal/current-limit claims. The physical inventory includes both drives. The estimated installation is sized against primary motor-class data and the production half-power launch policy; the author's print model identifies neither installed hardware nor flight coefficients. Full repeated propulsors remain a separate capability. [Specification, provenance and evidence](../plans/guaro3d-twin-porter.md).

## Version physical weather separately from visual atmosphere

**M5 / VAL-AUD-R09.** The common environment supplies density and wind to each physical consumer at its declared stage and position, while preserving ground velocity. Telemetry retains its declared sample timing, including the distinction between stage loads and accepted endpoint state. Spatial weather uses an explicit versioned, hashed experimental configuration and matched surface-load differences; visual clouds, sky and lighting do not create a second force system. This preserves reference scenarios and makes unsupported domains rejectable. [Wind guide](../WIND-ATMOSPHERE-REFERENCE.md), [spatial weather scope](../WIND-ATMOSPHERE-REFERENCE.md#evidence-wind-implementation-m5-w05d-r1), [bounded ISA integration](../research/physics-audit-2026-10-14/remediation/R09/integration.md).

**M5-W-AUD-14/22/27.** Admit the bounded transverse band as an explicitly authored flat-site exercise. Store its speed, normal, origin, width and signed amplitude in the world weather identity so a mast, aircraft and replay all encounter the same wave. Keep the existing turbulence spectrum and thermal law for production. A candidate spectrum needs improvement on independent winds and cross-station loads, and a terrain law needs directional velocity measurements at its own site. Neither a one-point fit nor a single hill transect establishes those gates. [Flight and field comparisons](../plans/rc-airfield-wind.md#public-field-comparisons-and-release-decisions)
