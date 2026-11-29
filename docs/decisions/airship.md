# Airship model and authoring

Scope: consequential choices and trade-offs for airship model and authoring. [Decision index](../DECISIONS.md) · [Current roadmap](../../ROADMAP.md). Dated evidence retains its original scope; the linked guides own current operation.

## The Workshop admits the blimp as a second family through format dispatch

**BL-19.** The Workshop's entry points route an `openrc-airship v1` base to family modules (`app/workshop/airship_*.gd`): compiler, capabilities, versions, descriptor, dependencies, mass edits and trial identity. The airship is not added to the fixed-wing aircraft catalog, and it is not translated into fake airplane surfaces ([aircraft contract](../AIRCRAFT_CONTRACT.md#workshop-authoring-standard)).

- **Shared machinery reused.** The store, revisions, recovery, Undo/Redo and presentation profiles work unchanged.
- **Fixed-wing paths untouched.** Their bytes and identities are unchanged; the existing Workshop suites still pass.
- **Similarity is unit-driven.** The size transform is driven by each quantity's declared unit and refuses unknown units, so a new field cannot silently escape scaling.
- **Descriptor derived, not generated.** The blimp's descriptor is derived from its exact base and presentation hash.

Revisit if a third family arrives: then extract an explicit family registry instead of adding more format checks. [Workshop guide](../AIRCRAFT-WORKSHOP.md#rc-blimp-family).

## The RC blimp owns a coupled added-mass law with a declared afterbody loss

**BL-03/BL-05/BL-10.** The airship supplies its own `body_derivative`:

- **Coupled solve.** (M_RB + M_A) ν̇ is solved about a fixed datum, with Kirchhoff momentum transport for calm or steady wind. Inflating scalar mass or using a previous-frame acceleration would misstate stopping and oscillation of a near-neutral hull.
- **Afterbody loss.** Ideal Munk alone made the measured hull diverge in pitch above ~2 m/s. Hopkins' afterbody loss is therefore a declared quantity rather than an undocumented Munk reduction factor. The cancelled load uses the same lateral added mass per length as C_A (Lamb k2 × `hull_scale` × ρπR²), so it never removes more potential load than C_A supplies. The resulting hull is only marginally stable directionally, as real airships are; a gentle proportional pilot holds heading within 0.2° at full-throttle cruise. Fin effectiveness was not retuned to hide this: body interference (raises fin lift) and tail boundary layer (lowers it) are unmeasured (BL-13).
- **Activity routing.** The activity shares the exclusive ground-activity slot in AppRoot. That keeps every existing "no activity running" guard and exit request, but needs no aircraft-catalog entry.

Revisit when measured restoring/turn data (BL-13) or gust admission (BL-14) need a different hull moment accounting. [Plan](../plans/rc-airship.md#14-implementation-status), [BL-12 evidence](../research/rc-airship/BL-12/README.md).
