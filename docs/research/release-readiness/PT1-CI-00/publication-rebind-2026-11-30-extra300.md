# Extra 300 publication fixture source rebind

The [qualification receipt](publication-rebind-2026-11-30-extra300.json) binds previously accepted source `9b6f00d0a3f425a933d96b8423a724c33ec2311f` to committed source `b302b701b5b0597b746f3da15b473978402135be`. The strict packer accepted all eight Windows and Linux shaft/weather captures, their source inventories and official Godot engine identities. Each case retains its 25 typed checkpoints and 25 event frames. Only the wheel-profile source pin and candidate commit changed. Historical values and overlays remain unchanged.

[Hosted run 46462131120](https://github.com/bultodepapas/OpenRCsimulator/actions/runs/46462131120) supplied the accepted Linux archive and a rejected Windows archive, both verified against GitHub's SHA-256 digests. On Windows the baseline and candidate were identical to each other but the turbulent case differed from the accepted historical record at ticks 9 through 24. There were 52 typed float differences. Events, the other weather cases and both shaft captures matched. This exactly repeats the previously [rejected Windows cohort](publication-rebind-2026-11-29-evidence/README.md). The cause remains unresolved, and no identity gate was changed.

A separate local Windows 11 x64 collector run with the pinned official engine reproduced both historical baseline and candidate captures exactly. The [evidence index](publication-rebind-2026-11-30-extra300-evidence.json) records host provenance, archive hashes and dispositions. Full archives, the checked comparison and the normalized fixture are retained under `F:/OpenRC/evidence/extra-300-ep-20261130/publication`. The local ZIP preserves collector output bytes but is not a GitHub artifact. Re-extracting the accepted archives and rerunning the packer at `b302b701b5b0597b746f3da15b473978402135be` reproduced the fixture and receipt byte-for-byte. The normalized fixture SHA-256 is `f9cd2c8793e0661cfa7b6b5c2c3ff2ad353d80432e62d7baef388bffc4c3359a`.

This evidence covers the specified source identities and typed checkpoints and events. It does not establish physical accuracy or universal cross-host bit reproducibility. Checked Windows shaft and weather tests passed 214 and 313 checks respectively. Integrated CI remains a separate gate.

## Replay the retained collection

Use a clean checkout at `b302b701b5b0597b746f3da15b473978402135be`. Its packer and fixture have the earlier baseline anchors. Extract `15400866082.zip` under a fresh `linux/` directory and `local-windows-20261130.zip` under a sibling `windows/` directory. Both archives are in the retained F: evidence directory above. Run with fresh output paths outside `app/`:

```sh
python3 tools/godot/audit_fixture_pack.py \
  --capture-dir <capture-root> \
  --rebind-source-from app/tests/fixtures/publication_fixture_bridge.json \
  --rebind-candidate b302b701b5b0597b746f3da15b473978402135be \
  --output <new-fixture-path> \
  --rebind-receipt <new-receipt-path>
```

The normalized fixture and generated receipt must match the retained files byte-for-byte. The current packer intentionally uses the new fixture as its future baseline.
