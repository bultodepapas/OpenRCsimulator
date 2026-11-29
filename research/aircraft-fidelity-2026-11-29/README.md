# AS-VF-00 reproducible aircraft resource probes

See the [dated investigation](../../docs/research/aircraft-fidelity-2026-11-29/README.md), [implementation plan](../../docs/plans/aircraft-visual-fidelity.md), [primary-source ledger](../../docs/research/aircraft-fidelity-2026-11-29/sources.md) and [unperformed hardware campaign](../../docs/research/aircraft-fidelity-2026-11-29/hardware-campaign.md).

## Scope

The retained evidence was collected against source `259165077f0dce8a392601b1240e541b93119d9d` with Godot `4.8.beta2.official.cafc17a19`. It describes raw GLBs and isolated headless imports. It does not render the game, measure target GPU performance, validate appearance, add quality settings or modify assets.

| File | Purpose |
| --- | --- |
| `asset_inventory.py` | Read all tracked runtime-aircraft GLBs; count active-scene geometry, parts, surfaces and images; hash geometry/image content; estimate hypothetical mip costs |
| `run_import_probe.py` | Build a fresh isolated project using selected assets and their checked-in import parameters; run the pinned engine through the checked runner |
| `inspect_import.gd` | Inspect public rendering-server packed arrays and LODs; deduplicate resource identities; compare editor controls with direct runtime conversion |
| `summarize_evidence.py` | Cross-check input hashes and raw/import counts, negative controls and packed-byte accounting; derive compact tables |
| `evidence/` | Original raw JSON, import manifest, engine logs/receipts, imported-file hashes, environment limitations and derived summary |

The raw reader reuses the existing [F4U-04 GLB preflight reader](../f4u-corsair/F4U-04/preflight_glb.py). It adds bounded PNG/JPEG/WebP dimension inspection and does not decode full images. Unsupported external/sparse/compressed cases are reported rather than silently counted as complete. The import probe uses [run_checked.py](../../tools/godot/run_checked.py), an isolated profile and fresh import cache; it never launches the full `app/` project.

## Reproduce on Linux

Use a clean dedicated checkout with the source assets materialized, Python 3 and the repository-pinned engine. The fresh raw inventory expects all 22 tracked `app/assets/aircraft/**/*.glb` files; a sparse checkout with missing blobs is reported as incomplete. Do not substitute an installed older engine. Allow a few minutes and enough scratch space for copied models and generated import caches.

From the repository root:

```bash
aircraft_probe_root="$(mktemp -d /tmp/openrc-aircraft-fidelity.XXXXXX)"
aircraft_probe_godot="$(bash app/get-godot.sh)"

python research/aircraft-fidelity-2026-11-29/asset_inventory.py \
  --out "$aircraft_probe_root/asset-inventory.json"

python research/aircraft-fidelity-2026-11-29/run_import_probe.py \
  --godot "$aircraft_probe_godot" \
  --out "$aircraft_probe_root/import-probe"

python research/aircraft-fidelity-2026-11-29/summarize_evidence.py \
  --inventory "$aircraft_probe_root/asset-inventory.json" \
  --imports "$aircraft_probe_root/import-probe/import-census.json" \
  --manifest "$aircraft_probe_root/import-probe/manifest.json" \
  --out "$aircraft_probe_root/summary.json"
```

All output paths must be new. `run_import_probe.py` rejects an output under `app/`. Its default imports seven source scenes plus three additional Corsair editor controls, then inspects two Corsair runtime routes: twelve cases total. `--only corsair` is available for a smaller structural diagnostic, but the 110-check full summarizer requires all ten editor-input cases and fails its input-roster check for that subset. A subset probe is not a fleet reproduction.

The engine import and census have 600/300-second watchdogs. Success requires the checked runner to accept both processes and the census to emit its exact completion line. A timeout, missing input, malformed buffer or reported failure is not a successful measurement. Inspect each retained receipt and log, not merely the process exit status.

The reproduction records the checkout's current HEAD. On this research branch that will differ from the pre-commit collection baseline; compare exact asset, sidecar, script, engine and reader hashes to establish byte identity of those recorded inputs. The summary checks consistency among the retained records; the census does not independently embed the manifest digest or attest the copied GLB bytes consumed by the engine. A later code or asset revision is a new experiment even if counts happen to match. Preserve its own manifest and do not overwrite the original evidence.

## Evidence files and interpretation

| Artifact | Meaning |
| --- | --- |
| [asset-inventory.json](evidence/asset-inventory.json) | Full 22-file raw source inventory, input/script/reader hashes, per-image roles and dimensions, accessor content groups |
| [import-manifest.json](evidence/import-manifest.json) | Original runner `manifest.json`, copied without alteration; engine, inputs, sidecars, scripts and twelve case definitions |
| [import-census.json](evidence/import-census.json) | All main/shadow surface buffers, LOD edge lengths and index counts; single load/build observations explicitly labelled |
| [summary.json](evidence/summary.json) | Derived checks and numerical tables; includes hashes of its inputs and reducer |
| [imported-files.json](evidence/imported-files.json) | Isolated generated import-file sizes and hashes; not export-package or residency measurements |
| [import-report.json](evidence/import-report.json), [import-engine.log](evidence/import-engine.log) | Checked engine import completion and diagnostics |
| [census-report.json](evidence/census-report.json), [census-engine.log](evidence/census-engine.log) | Checked census completion and diagnostics |
| [environment.json](evidence/environment.json) | Actual environment and unavailable target-device access |

The runner receipts retain their original scratch paths as provenance; those paths are not portable deliverables. The corresponding logs, manifest and results were copied here. Generated `.scn` caches, copied binary GLBs and profile directories remain disposable and are not committed.

Triangle totals count active scene instances, while unique packed bytes deduplicate mesh resources. The stored minimum LOD count chooses each surface's smallest retained index set independently; it does not simulate a camera or establish that all surfaces select that level together. Extra LOD indices remain alongside the full vertex data. Shadow buffers are tracked separately and deduplicated by shadow-resource identity.

Full-mip texture numbers are analytical costs for RGBA8 and a hypothetical 4×4/16-byte block format. They do not assert the platform's actual format, residency, shader behavior or image quality. Content hashes identify repeated payloads but do not prove whole-livery interchangeability. The direct runtime GLTF probes do not exercise OpenRC's custom Creator builder.

The new report uses the final **R2** probe after independent review of resource deduplication and malformed-index checks. No GPU/RTX/M1 speedup, full application correctness, pilot acceptance or sustained thermal result is claimed. Use the [device campaign](../../docs/research/aircraft-fidelity-2026-11-29/hardware-campaign.md) for those questions.
