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
