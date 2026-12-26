# PT1-CI-00 / P51-27 shaft checkpoints

[Hosted run 51882128477](https://github.com/bultodepapas/OpenRCsimulator/actions/runs/51882128477)
compared `d4aff1934` and `dccf13787` on Windows and Linux with Godot 4.8 beta2.
The [qualification receipt](publication-fwu-2026-12-26.json) binds eight captures
to their source inventories. The weather family is byte-identical on both
systems. All cases retained the same event frames and the original historical
fixture. The two Mustang shaft cases changed in both integrators.

The typed comparisons found 2,017 differences on Linux and 2,016 on Windows.
The configuration changes are the P51-27 lateral derivatives, aileron
effectiveness, residual body terms and their identities. The 25 checkpoints
per case change configuration and integrated simulation values. In a Linux
control, restoring only the old Mustang data reproduced the complete old
shaft capture. Restoring only the old flight session reproduced the complete
new capture. This isolates the intended [aircraft update](https://github.com/bultodepapas/OpenRCsimulator/commit/601016374)
for these inputs. The comparison tests publication consistency. Physical
accuracy still requires independent evidence.

To reproduce, use the [capture and typed comparison procedure](publication-fwu-2026-12-19.md)
with the two artifacts from this run. Supply the prior `publication_fwu.json`
from the captured candidate, before promotion. Use fresh output paths.

```sh
git show dccf13787:app/tests/fixtures/publication_fwu.json > "$captures/prior.json"
python3 tools/godot/audit_fixture_pack.py --capture-dir "$captures" \
  --qualify-p51-from "$captures/prior.json" --output "$captures/p51.json" \
  --rebind-receipt "$captures/receipt.json"
```

After promotion the checked Linux scripts passed 214 shaft and 313 weather
checks. The collector and packer passed 14 Python tests.
