# VQ-RTL-E2a · Static caster decisions

13 December 2026 · [Plan](../../../plans/ray-traced-realism.md) · [Run](../../../../research/performance/raytracing/realism/README.md#static-caster-audit) · [Windows receipt](gates.json)

The observer predicts ordered mark, coverage, coverage removal and unmark operations on a snapshot of instance and base IDs. It consults no scene objects. Only the original controller submits renderer changes. The snapshot includes the previously marked base and coverage, so the comparison checks one transition at a time. It cannot detect an error shared by both inputs or prove an independently maintained world state.

The Windows RTX 3090 ran the pinned 0019 editor with the experiments through S1, N1, M3b and E2a. Six transitions produced eleven matching operations. The two runs used the same instances. Every corresponding image matched, including a repeated entry, a missing base, an unchanged gate, a mesh replacement and a people batch with coverage. Disabling and enabling again with a deliberately corrupted prediction registered exactly one mismatch. A partial row returned the invalid result.

The test measures a static gate decision, without transfer of ownership. Dynamic proxies, world generations, transform uploads, scene retirement and CPU cost remain separate gates.
