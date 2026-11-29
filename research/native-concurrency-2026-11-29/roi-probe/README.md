# X02 incident-ledger component screen

This experiment asks how much recurring hull evidence costs, how much work validation and canonical text contribute, and whether a two-line change to component action copying merits a flight trial. A hosted Linux Godot editor executes the production ledger with the stock Corsair profile. A separate fixture uses the stock Avanti to check mixed actions in the same process. The measurements report elapsed wall time for the ledger loop.

## Inputs and controls

The source is pinned to main `259165077f0dce8a392601b1240e541b93119d9d`. The preparation script verifies the complete app and assets trees, ledger SHA-256 and official editor version. Its generated copy of `incident.gd` lives under ignored `tmp/`. An exact diff moves the deep copy of the per-component action from the unconditional lookup into the branch that writes `scope_clear`. Godot compiles the copy in memory. The production files stay on their ordinary paths.

The deterministic Corsair tape exercises zero, one and three mapped nose probes. Each 48-tick tape has one new contact per active probe, 46 persistent samples and one end. A first depth of 0.006 m establishes a real nonterminal repair before the mild persistent samples. The empty tape still advances the ledger cursor. Every fourth tick runs the public release call. The tapes use constructed measurements and real profiles. Flight incidence requires a separate run.

| Timed arm | What its clock covers |
| --- | --- |
| Current and repeat | Identical stock `_observe_now` calls from independently restored ledgers for A/A variation. |
| Precomputed | Stock `_observe_now` consumes the already validated batch UTF-8 size and every full-precision event SHA-256. The probe also times text preparation separately. The difference from current gives an optimistic estimate of the validation and text work displaced on this corpus. |
| Charged | One enclosing clock covers making the same texts for each tick and consuming them immediately. The extra work of building this receipt belongs to this arm. |
| Public current and copy on mutation | The original and generated ledgers enter the same public `observe` boundary. These two timings isolate the actual conditional-copy candidate. |

The timer includes the dispatch loop, collecting status values and scheduled releases. Both the fixture copying and the full checkpoint and report verification run outside the timed loop. Every cell uses two discarded warmup blocks and twelve measured blocks. A balanced six-arm crossover controls order within each six-block cycle. Each individual arm starts from a separately restored copy of one checked fixture checkpoint and owns its input tape. All timing values are per complete block in microseconds. Each block's tick, event and release counts are fixed by the cell.

Every arm compares the exact Godot-serialized status stream, validated nonempty checkpoint and report with the public stock reference. The raw file includes lifecycle counts, canonical JSON byte totals, matched components and reference digests. A separate three-wheel control verifies the exact commitment ticks 1, 4, 8, 12 and 13, corresponding to contact start, three releases and contact end. It compares the production templates, original canonical JSON and the copy candidate. An invalid event must be refused, and a deliberately mutated digest must turn an exact repeat into a conflicting duplicate.

The stock Avanti's belly witness at 3 m/s gives one repair and two initially clear actions on the same new contact. The control verifies that both ledgers record `scope_clear` for the engine and turbine accessories and a repair for the fuselage, with identical status, nonempty checkpoint and report. No profile was fabricated for this branch.

## Reading the result

Compare the candidate with public current and the precomputed and charged arms with the private current. For the three-hull copy candidate, a screening signal requires a median paired saving above 5% and above the 90th percentile of absolute A/A variation, with at least nine of twelve blocks faster. A matching signal in the empty negative control invalidates that follow-up. These thresholds determine whether to repeat on an actual workload. One runner and twelve same-process blocks do not establish independent-run confidence, target-platform performance or release qualification.

The branch-specific workflow runs one Ubuntu job, imports the complete project with the verified editor, runs the existing incident regression and checks the component probe with the repository runner. Its 14-day artifact includes the source identities, candidate diff, checked logs, raw block samples, control outcomes and reduction. The reduction step also prints all raw timing rows. Preserve the raw JSON and manifest with a dated decision before the artifact expires.

After importing a full checkout, the local commands mirror the workflow. Run from the repository root with the required host admission.

```sh
probe=research/native-concurrency-2026-11-29/roi-probe
output="$(mktemp -d)"
editor="$(app/get-godot.sh)"
python3 "$probe/prepare_probe.py" "$editor" "$output"
python3 tools/godot/run_checked.py --timeout 300 --out-dir "$output" --label incident-probe \
  --require-text 'X02 component screen completed with exact controls' -- \
  "$editor" --headless --path app --audio-driver Dummy --script "$PWD/$probe/incident_probe.gd" -- \
  "--candidate=$output/candidate.gd" "--out=$output/raw.json"
python3 "$probe/reduce.py" "$output"
```
