# Fixed-wing fleet ledger (FWU-00/02)

`fleet_ledger.py` reads every `openrc-aircraft v2` airplane file under `app/data/aircraft` and reports which optional physics keys each carries. Presence of a key is not proof of a consumer. Plan: [fixed-wing physics unification](../../docs/plans/fixed-wing-physics-unification.md); audit: [fleet audit](../../docs/research/fixed-wing-unification/2026-12-16-fleet-audit.md).

```sh
python3 research/fixed-wing-unification/fleet_ledger.py                      # Markdown tables (--json OUT also)
python3 research/fixed-wing-unification/fleet_ledger.py --check [--report-only]
python3 research/fixed-wing-unification/fleet_ledger.py --write-profile research/fixed-wing-unification/fleet_profile.json
```

`--check` exits 1 on a new or removed aircraft file, a changed key set, or an applicable tier-0 mechanism that is absent without a waiver (2 on unreadable data). `--report-only` prints the same findings and exits 0.

| `fleet_profile.json` field | Meaning |
| --- | --- |
| `mechanisms.CODE` | `tier` 0 (baseline) or 1; `applies_to` is `all`, `propeller` (has `propulsion.propeller`) or `conventional_tail` (has `aero.surfaces.horizontal`) |
| `descriptive` | Engine-route codes (SH, GI, FC): recorded in `present`, never required |
| `aircraft.STEM.present` | Sorted mechanism codes the file carries today |
| `aircraft.STEM.waivers.CODE` | `{status, reason}` for each absent applicable tier-0 code; status `gap` (open), `waived` or `not_applicable` |

A data change updates the profile in the same commit: run `--write-profile`, which refreshes `present`, keeps existing waivers and drops those for mechanisms now present. Then review any new `gap` and replace its reason with the real one. Tests: `python3 -m unittest research/fixed-wing-unification/test_fleet_ledger.py`.

## Tail camber scan (FWU-33)

`tail_camber_scan.gd` runs the Big Gasser record's isolated tail normal-force scan on one airplane's own free tail and prints, for each camber fraction 0…1, the least small-signal elevator authority past the tail stall and the peak normal-force gain at a given deflection. The rule is the first tenth with positive authority. It reproduces the Gasser table with `res://data/aircraft/big_gasser_123.json 30`.

```sh
"$(app/get-godot.sh)" --headless --path app --script "$PWD/research/fixed-wing-unification/tail_camber_scan.gd" -- res://data/aircraft/gp_extra_300s_60.json 23.921943
```

`stik-lateral/derive_lateral.py` derives the Ugly Stik's lateral-directional oracle by the ex05 rule and writes scratch candidates outside `app/` for the [Stik lateral oracle study](../../docs/research/fixed-wing-unification/FWU-stik-lateral-oracle-study.md) (`--out DIR`, `--modes`). It changes no shipped bytes and no `--check`.

`fwu41/` holds the prototypes of the [FWU-41 slender-body design study](../../docs/research/fixed-wing-unification/FWU-41-slender-body-design.md): `body_law.py` (the candidate law), `fleet.py`, `analysis.py`, `spiral.py` (needs numpy), `converge.py` and `letko_validate.py`. They are analysis tools, not generators; the record lists the commands. `fwu41/knife_edge.py` adds the reduced knife-edge model and law C of the [FWU-41b large-sideslip study](../../docs/research/fixed-wing-unification/FWU-41b-large-sideslip-side-force.md).

`fwu45/` holds the prototypes of the [FWU-45 spin and tail-wake study](../../docs/research/fixed-wing-unification/FWU-45-spin-and-tail-wake-study.md): `spin_model.py` (reduced loads with the candidate terms), `spin_balance.py` (steady-spin equilibria), `measured_state.py`, `reference_spins.py`, `fleet_tails.py`, `damping.py` and `rotary.py`; pure Python, run from the repository root as the record lists.
