# Source-order tree bounds: preregistered component discriminator

Owner: NC-P1 investigation, coordinating SC-02/SC-08 and PT tooling. Source:
`d2203ae6201db9bfaed8649d77181bb6d54869f0`. Experimental implementation stays
outside `app/`. This document is the frozen experiment protocol, not a second
implementation plan; the authoritative plan is `docs/plans/native-concurrency.md`
on `research/native-concurrency-2026-11-29`.

## Question and scope

Does a per-validation, source-order tree bound reduce the complete public
`SceneryLoader.load_from()` cost for stock Club scenery enough to justify a
production-path experiment? Retained Windows studies show a material enclosing
collision-acquisition/install parent, but do not attribute its cost to this scan.

The source has 170 ordinary-instance placements and 1,680 trees; fleet, lines,
flowers, earlier geometric refusals and their ordering keep their current rules.
The baseline checks each relevant placement against every tree until a hit.
The candidate builds contiguous blocks of 32 original points once per validate,
retains separate component minima/maxima, and culls blocks using the **same
native Godot Vector2 squared-distance arithmetic** against a clamped point.
Surviving leaves retain the original strict `distance_squared_to(t) < r*r`
predicate with a binary64 radius. Below 64 trees, nonfinite projected points or
nonfinite radius, it falls back to the original loop. There is no sorting,
global state, persistent cache, worker, resource sharing, or physics change.

This is a minimal imported Godot project with 25 unmodified source/input files
and a separate candidate copy of one loader. It is **not the full app**, a
native flight, a package, rendered loading, or target-host acceptance. The
native simulation backend is neither used nor replaced. Current GDScript
orchestration already owns this validation; the test invokes the engine's
native vector operations. No engine or dependency pin is changed.

## Frozen observations

| Axis | Protocol |
| --- | --- |
| Host | One GitHub-hosted Ubuntu 24.04 x86-64 job; CPU/affinity/kernel recorded |
| Engine | Official Godot `4.8.beta2.official.cafc17a19`; getter archive and executable SHA-512, exact version and commit checked |
| Inputs | Exact Git blob bytes from the pinned source; original catalog, prefab dependencies, field, scenery and all six parked metadata files |
| Arms | A1/A2 are identical source; B has only exact-once injected bounds seams |
| Process order | Block 1 A1/B/A2; block 2 B/A2/A1; block 3 A2/A1/B; nine fresh processes, sequential |
| Layout | Authored stock; same 1,680 trees deterministically shuffled with seed 230117 |
| Entry points | Public `load_from` (file read + parse + validation) and `validate` (already-parsed source); each includes fresh bounds construction in B |
| Repetitions | 10 warmups + 60 recorded calls for each of four cells in each process |
| Scope | Repeated warm component calls, not cold filesystem or cold application startup |
| Cost | Direct per-call microseconds; per-process p50 and nearest-rank p95; GNU time wall/user/system/RSS plus Godot static-memory observations |
| Observer | Exact typed result SHA after every call, outside that call's timer; included in whole-process resource costs |

Both arms retain actual `ParkedAircraft.info()` read/parse/copy work. No metadata
cache is added. The result variable owns its previous result until the next
assignment; this same ownership and allocation pattern is held in every arm.
The shuffled layout is an adverse control: the spatially coherent source order
helps contiguous bounds, so a shuffled equivalent must not be hidden or pooled.
Its outcomes may support or contradict general adoption.

## Correctness and adversarial controls

The untimed process compares the **full typed serialized output** of both public
validators, including ordered refusals, valid → invalid → valid behavior,
off-origin baseline semantics, missing metadata, invalid placement width,
invalid JSON, missing file, runway-before-tree refusal and a real tree collision.
Fourteen public typed pairs and 4,160 generated helper decisions are retained.
Thirteen named numeric/exceptional cases cover strict equality, binary64 radius,
float32 projection/subtraction, negative coordinates, huge values, nonfinite
fallback and a partial final block. Numeric traps put the target in the 65th
slot after two distant blocks and explicitly require eligible bounds, rather
than accidentally testing only the small-input fallback.

The constructed raw-double-bound and inclusive-leaf predicates are
counterexamples demonstrating why those rewrites are wrong. They are **not** a
claim that whole-program candidate mutation testing was performed. Counted
stock/shuffled comparisons use a separate untimed reconstruction; they are
algorithmic counts corroborated from source, not intrusive counters from the
timed candidate. Both distinctions remain explicit in the report.

Each timed row must match its retained typed correctness oracle, field and raw
input identities. Source files and engine are verified before and after;
positive samples, exact roster, engine hash, labels, process order, distinct PIDs
and matched A/A controls are required. All engine/script diagnostics go through
the existing checked runner. Original app sources and native guards are untouched.

## Decision registered before execution

Advance a **stock component candidate** only if, in all three blocks, public
`load_from` p50 improves by more than `max(5%, 2 × maximum matched A/A p50 spread)`
and its per-process p95 does not regress. This is an allocation screen, not a
statistical confidence interval or product acceptance.

Any typed mismatch stops the candidate. A shuffled regression prevents general
adoption and requires either rejecting the technique or a separately reviewed,
measured fallback; do not tune a chunk size against these results and call it
independent validation. A successful screen still requires a qualified normal
audio Home → Fly trace on the supported target platform, including full cache
acquisition/install, invalid/custom fields and unchanged collision/native tape.
No fraction of the historical collision parent is assumed removable.

## Reproduction

From the experiment commit, with a fresh output directory:

```sh
PROBE=research/native-concurrency-2026-11-30/scenery-probe
python3 "$PROBE/prepare_probe.py" --repo "$PWD" --out tmp/scenery-component
python3 "$PROBE/run_probe.py" --out tmp/scenery-component --engine "$(app/get-godot.sh)"
python3 "$PROBE/reduce.py" tmp/scenery-component
```

The workflow keeps a source ZIP, raw durations and typed oracles, identities,
all checked logs/verdicts and process resource records. It removes only its own
generated component import cache after a successful protocol. The official
4.7.2 executable available in the lead's workspace may be used for a separately
labelled development correctness smoke; it is excluded from the registered
performance evidence and cannot satisfy the pinned-engine gate.
