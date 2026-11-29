# Damage and repair assessment

Scope: consequential choices and trade-offs for damage and repair assessment. [Decision index](../DECISIONS.md) · [Current roadmap](../../ROADMAP.md). Dated evidence retains its original scope; the linked guides own current operation.

## Separate damage evidence, repair assessment and prices

**CR-28…39.** Accepted incidents supply observations; component resolution, repair/salvage estimates and dated commercial prices remain distinct. Unknown structural damage is not silently priced as zero or promoted to measured failure. Coverage groups avoid double-counting variants, and provisional bounds remain labeled. Godot wreck presentation does not feed unqualified state back into flight. [Crash contract](../CRASH-DAMAGE-PLAN.md), [economics decisions and limits](../plans/crash-damage-economics.md).

**CR-40 (2026-11-09).** Admit deterministic local game assessment through a separately generated v3 companion / v2 financial dossier, with exact reviewed installation hashes and a frozen legacy-price-catalog digest. Keep v1 schemas and historical readers closed. Disjoint financial children replace inclusive legacy allocations without changing mass; missing vendor fit may use a labeled authored USD game allowance. The default quote covers assessed local parts/service cash and excludes DIY time. Optional shop labor and package choices bind frozen replayable estimate receipts; automatic estimates stay current-only so render cadence cannot manufacture purchase history. Scoped no-charge rules do not certify reuse or salvage. Whole-build comparisons cannot certify an unresolved incident ceiling. Timed hazards, physical serviceability and the separate X-Cell installation retain their gates. [Contract, evidence and remaining work](../research/crash-damage-investigations/CR-40/README.md).

## The accident ledger samples gear support once per frame

**F1, 2026-11-26; explicit owner decision.** The accident ledger (`economy/incident.gd`) holds ticks whose only events
are persistent gear-support samples and observes them once per frame with each wheel's peak compression. It observes
every other event, a crash or a restore at its own tick, after the held samples. A checkpoint, an evaluation, an
archive flush or a ledger action releases the held samples first. Per tick, the bound, revalidation and SHA-256 of
every sample cost about 0.36 ms of each rolling 240 Hz tick.

Peaks, recommendations and assessed components equal per-tick observation
([test](../../app/tests/test_accident_ledger_hold.gd)). The evidence tick of a held sample and the internal revision
counts are per frame. `has_damage()` can lag by up to one frame. Persistent hull contacts remain per tick. Revisit if
a gear damage rule needs per-tick sample timing.
