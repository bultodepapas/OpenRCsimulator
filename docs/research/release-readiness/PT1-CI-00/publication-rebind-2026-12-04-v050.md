# v0.5.0 publication fixture source rebind

The [qualification receipt](publication-rebind-2026-12-04-v050.json) binds previously accepted source `b302b701b5b0597b746f3da15b473978402135be` to committed source `8b4a981f5bfa1b91ed3f0af0afbdbbc7cf0ec023`, the prepared v0.5.0 candidate. The strict packer accepted all eight Windows and Linux shaft/weather captures, their source inventories and official Godot engine identities. Each case retains its 25 typed checkpoints and 25 event frames. Only three source pins and the candidate commit changed. Historical values and overlays remain unchanged. The normalized fixture SHA-256 is `e64cc1a0125842f18678be7d175f84c7dac522ba3701f72ebdfd6377265fdabb`.

## Changed sources

- `physics/wheel_profiles.gd`: one added `PROFILE_FILES` entry that maps `guaro3d-twin-porter` to its own wheel-profile file (`01af35249`, GTP-04). The published Stik and P-51 cases do not load that profile.
- `physics/aircraft_data.gd`: a comment about substep counts only (`42a2d31c3`).
- `sim/flight_session.gd`: the NK-11 native-kernel round (`ae6e7ce9a` through `87daf46ef`). It adds the frozen collision world, the native clear-contact marker and shared pre-tick guard answers. The round claims byte-identical behavior with the reference. The identical captures below confirm this only for the published cases.

## Evidence

Both platforms ran `tools/godot/collect_publication_rebind.py` at the candidate with the pinned official Godot 4.8 beta2 (`cafc17a19`). Baseline and candidate traces were byte-identical on each platform and equal to the hashes pinned in `audit_fixture_pack.py`:

| Platform | Shaft | Weather |
| --- | --- | --- |
| Windows 11 x64 (local workstation) | `b0b7a8c1962d42b763ece51e7fddcba7a3a06a6c9af941480e0d920930ab4440` | `486dde6965fe8f8284dd502d3cde5ca4fe70e90590053cc9102e48b1a3d5bd18` |
| Linux x86_64 (Debian 13 LXC guest, headless) | `8fd77590d5ac162777f305530cfe0390fd51187c515f26304bdd0c28f7943456` | `bdf1ca4517ab62bbedef15f9c577d7ee33e6550244ea92718199f8532c9a28ac` |

The engine SHA-256 values were `1a470886…3f42b` for the Windows console executable (`9d735a72…accf2` for its GUI executable) and `34d0599a…c564` for Linux. The [evidence index](publication-rebind-2026-12-04-v050-evidence.json) records archive hashes and dispositions. Both collections are local runs, not GitHub artifacts. Re-extracting both archives and rerunning the pre-rebind packer reproduced the fixture and receipt byte-for-byte. The archives are retained under `D:/OpenRC/nk-hosts/uranio-pub-20261204/publication` on the release workstation.

With the new fixture, the checked shaft and weather tests passed 214 and 313 checks on Windows and on Linux. They reported no engine errors or warnings. The eight packer tests and three collector tests passed on both platforms.

This evidence covers the specified source identities and typed checkpoints and events. It does not establish physical accuracy, native-backend equivalence or universal cross-host bit reproducibility. Integrated CI remains a separate gate.

## Replay the retained collection

Use a clean checkout at `7a597eb6987f13dba7ae43e53bf0e7ed3bfe7a7d`. Its packer and fixture still have the earlier baseline anchors. Extract `pub-windows-evidence.tar.gz` and `pub-linux-evidence.tar.gz` into one fresh directory, which then holds `windows/` and `linux/`. Run with fresh output paths outside `app/`:

```sh
python3 tools/godot/audit_fixture_pack.py \
  --capture-dir <capture-root> \
  --rebind-source-from app/tests/fixtures/publication_fixture_bridge.json \
  --rebind-candidate 8b4a981f5bfa1b91ed3f0af0afbdbbc7cf0ec023 \
  --output <new-fixture-path> \
  --rebind-receipt <new-receipt-path>
```

The normalized fixture and generated receipt must match the committed files byte-for-byte. The current packer intentionally uses the new fixture as its future baseline.
