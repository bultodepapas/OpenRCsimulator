# PT1-CI-00 / Vehicle audit: shaft and weather checkpoints

[Hosted run 52747702140](https://github.com/bultodepapas/OpenRCsimulator/actions/runs/52747702140)
compared `59505e3ef` and `aead7bd7b` on Windows and Linux with Godot 4.8 beta2.
The [qualification receipt](publication-fwu-2026-12-30-vehicle-audit.json) binds
eight captures to their source inventories. All cases retained the same event
frames and the original historical fixture.

Both families changed, because the [vehicle audit](../../vehicle-fleet-2026-12-30/README.md)
repaired the data of the two airplanes they fly:

| Family | Airplane | Typed differences | What changed |
| --- | --- | --- | --- |
| Shaft | P-51 | 2,018 on Linux, 2,012 on Windows | Lateral derivatives, the body's yaw term and the integrated state |
| Weather | Ugly Stik | 4,160 on each | Propeller normal-force and P-factor tables, and the integrated state |

In a Linux control, the new code with the old data of both airplanes reproduced
both old captures byte for byte. The code changes of the audit are therefore
neutral for these inputs, and the data explains every difference. The comparison
tests publication consistency. Physical accuracy still requires independent
evidence.

To reproduce, use the [capture and typed comparison procedure](publication-fwu-2026-12-19.md)
with the two artifacts from this run. Supply the prior `publication_fwu.json`
from the captured candidate, before promotion. Use fresh output paths.

```sh
git show aead7bd7b:app/tests/fixtures/publication_fwu.json > "$captures/prior.json"
python3 tools/godot/audit_fixture_pack.py --capture-dir "$captures" \
  --qualify-audit-from "$captures/prior.json" --output "$captures/audit.json" \
  --rebind-receipt "$captures/receipt.json"
```
