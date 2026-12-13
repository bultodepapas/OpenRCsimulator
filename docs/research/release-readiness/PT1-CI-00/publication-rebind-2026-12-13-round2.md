# Round 2 shaft and weather publication qualification

The controller recovery and native admission fixes changed one of the 19 sources in the publication fixture, `sim/flight_session.gd`. The [qualification receipt](publication-rebind-2026-12-13-round2.json) binds baseline `8b4a981f5bfa1b91ed3f0af0afbdbbc7cf0ec023` to candidate `71fc8c8168ab300c339672968cec25ffa26a9b53`. The strict packer verified all eight captures against the frozen traces for their platforms, including 25 typed checkpoints and 25 event frames per case. The new fixture SHA-256 is `6331ce45c0357419c021af1b958abf3a8e93aeaeecc97b41633d75429b6cf1f3`.

Both hosts used the official Godot 4.8 beta2 at `cafc17a19` for two cold imports and four headless captures. Linux ran in the owner's Debian 13 x86_64 guest CT206. Windows ran on the owner's DEVIL workstation under an exclusive testqueue attempt. Its snapshot recorded a single deletion of `tools/godtest/godtest.cmd`, an unrelated launcher that the installed worker could not snapshot consistently. The launcher stayed outside the attempt. Before and after each capture, the collector verified the full tracked application against Git, the 19 pins, the capture script and the engine. The [evidence index](publication-rebind-2026-12-13-round2-evidence.json) records the attempt, source manifest, archive locations and SHA-256 values.

With the new fixture, the app tree was `f8e1dd095e88f49ce53fd5c82398fee093e5128c`. Shaft passed 214 checks and weather passed 313 on each platform, with zero engine errors or warnings in the four checked runs. The packer, collector and admitted-adapter suites passed 19 Python tests on each platform.

To reproduce the fixture and receipt, check out `71fc8c8168ab300c339672968cec25ffa26a9b53`. Extract the two retained archives into a fresh directory and run the following command with unused output paths.

```sh
python3 tools/godot/audit_fixture_pack.py \
  --capture-dir <archive-root> \
  --rebind-source-from app/tests/fixtures/publication_fixture_bridge.json \
  --rebind-candidate 71fc8c8168ab300c339672968cec25ffa26a9b53 \
  --output <fixture-output> --rebind-receipt <receipt-output>
```

Two independent extractions reproduced both committed files byte-for-byte.
