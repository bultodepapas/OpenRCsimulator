# PT1-CI-00 / FWU-60 shaft and weather checkpoints

The [receipt](publication-fwu-2026-12-19.json) binds the earlier
[historical reference](publication-rebind-2026-12-13-round2.md) at
`71fc8c816` to `afa56b531`. The new fixture adds the FWU aircraft responses
separately. The historical fixture remains byte-identical. The loader checks
its original and reference frames, the shared event tape, the 19 current
source pins and all 25 live checkpoints per case against the new tape.

[Hosted collection](https://github.com/bultodepapas/OpenRCsimulator/actions/runs/50490860960)
supplied Linux attempt 1 and Windows attempt 2. All eight captures also match
the [earlier collection](https://github.com/bultodepapas/OpenRCsimulator/actions/runs/50437534984)
at `8c3d33c69`. Windows attempt 1 was rejected. Compared with the accepted
pair, 52 historical turbulent and 124 candidate gusty float values differed in
state, previous state or last loads. Maximum absolute differences were
6.94e-18 and 1.54e-20 respectively. The cause is unresolved. The baseline
also shows the [previously observed Windows variation](publication-rebind-2026-11-30-extra300.md).
No tolerance was applied.

Both platforms show 2,105 typed changes for shaft and 4,223 for weather.
The P-51 and Stik aircraft identities, lateral derivatives, induced maps,
control surfaces and tail camber changed. The Stik also changed propeller
forces and slipstream. The changes affect checkpoint configuration, initial
trim commands, integrated state, previous state, auxiliary and continuous
variables and loads. Events are empty throughout. This comparison cannot
qualify event-producing behavior or physical accuracy.

Two Linux Godot 4.8 beta2 controls separated publication from model changes.
Starting with the candidate and substituting only the old
`app/sim/flight_session.gd` reproduced the complete new shaft and weather
capture files byte for byte. Keeping the candidate session and substituting
the historical physics files, wheel profiles and both aircraft JSON files
reproduced both historical captures byte for byte. Neither publication test
nor its capture script changed. Checked Linux tests passed 214 shaft and
313 weather checks. The hosted Windows evidence here covers captures.

Extract the accepted archives under `linux/` and `windows/` in a fresh
capture directory. Run the checked `tools/godot/audit_fixture_compare.gd`
with `-- --bind-inputs` for each baseline and candidate pair. Set
`OPENRC_AUDIT_LEFT` and `OPENRC_AUDIT_RIGHT` to their absolute paths and
`OPENRC_AUDIT_COMPARISON` to the absolute output path
`<capture-dir>/<platform>-<family>-diff.json`. Reproduce with fresh outputs.

```sh
python3 tools/godot/audit_fixture_pack.py --capture-dir "$captures" \
  --qualify-fwu-from app/tests/fixtures/publication_fixture_bridge.json \
  --output "$captures/fwu.json" --rebind-receipt "$captures/receipt.json"
```

For a later source-only rebind use `--rebind-source-from` with
`app/tests/fixtures/publication_fwu.json`. Both platforms must reproduce
the accepted current frames and events exactly.
