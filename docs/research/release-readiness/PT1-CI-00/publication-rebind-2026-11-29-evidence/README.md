# Retained publication capture cohorts

These are the exact original GitHub artifact ZIPs from [run 46234108875](https://github.com/bultodepapas/OpenRCsimulator/actions/runs/46234108875), including the rejected Windows attempt. The [manifest](manifest.json) records the original archive hashes, sizes, source commits, job IDs and cohort decisions. No archive was rebuilt or edited.

| Archive | Cohort | Disposition |
| --- | --- | --- |
| [15300605957.zip](15300605957.zip) | Complete Linux attempt 1 | Accepted |
| [15300146244.zip](15300146244.zip) | Complete Windows attempt 1 | Rejected: turbulent typed values differ from the historical Windows record |
| [15303125934.zip](15303125934.zip) | Complete Windows attempt 2 | Accepted under the predeclared one-repeat policy |

The [qualification receipt](../publication-rebind-2026-11-29.json) uses the complete Linux attempt-1 and Windows attempt-2 cohorts. Every accepted raw capture reproduces the historical retained digest. The first Windows cohort has identical baseline/candidate captures, but fails the unchanged historical comparison. The cause of that variation remains unproven.

## Replay the recorded qualification

Use the packer, prior fixture and source from a clean checkout at `9b6f00d0a3f425a933d96b8423a724c33ec2311f`. Later source promotions intentionally advance the packer's prior anchors. Verify the ZIPs against this manifest, extract the complete accepted Linux ZIP under a fresh `linux/` directory and the complete accepted Windows ZIP under its sibling `windows/`, then run:

```sh
python3 tools/godot/audit_fixture_pack.py \
  --capture-dir /tmp/qualified-publication-captures \
  --rebind-source-from app/tests/fixtures/publication_fixture_bridge.json \
  --rebind-candidate 9b6f00d0a3f425a933d96b8423a724c33ec2311f \
  --output /tmp/qualified-publication-fixture.json \
  --rebind-receipt /tmp/qualified-publication-receipt.json
```

Use fresh output paths. The generated fixture must be 76,942 bytes with SHA-256 `7f31ef5c966c5c3c5d7f9f9f3fb9b89e7efc21f0a35fe62d592e16b90d916b8a`. The receipt must match the linked 11,054-byte record, SHA-256 `7c49e3d73bc22d906a982b17f6f11f7f190615011343df93da82368c85e3ede9`. Repeating this procedure with the complete first Windows ZIP must fail the Windows weather comparison; it must not write qualified outputs.

This is typed checkpoint/event and source-identity evidence. It does not measure flight physics accuracy, graphics performance, or universal cross-host bit reproducibility.
