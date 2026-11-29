# PT1-CI-00: source-bound fixture reconciliation

The [2026-11-09 identity follow-up](../../ai-companions/AFC-03-R2/README.md)
qualifies the current Session and wheel-reader source pins against the unchanged
typed reference captures on Windows and Linux. Historical family data and source
drift rejection remain intact. The original campaign below remains dated evidence.

The 2026-11-09 v4 follow-up reconstructs `630c8a5d7`'s aero, aircraft-data and
wing-polar sources against candidate `d1806cc26`. The four prior Windows/Linux
weather and shaft captures reproduced byte-for-byte. Across 300 paired endpoints,
only the aero-law declaration and its configuration hash changed; all 300 event
arrays matched. A disposable exact-once observer confirmed that each of the 12
configuration hash inputs changes only that one declaration. The event arrays are
empty, and these short traces do not establish general aerodynamic equivalence.
The bridge retains every original frame, event and reference digest, updates only
the current identity and digest, and adds `physics/wing_polar.gd` to its guarded
source roster. The packer's `--requalify-v4-from` mode takes the prior fixture,
`--capture-dir` and a fresh `--output`. It requires the pinned prior, reconstructed
and candidate captures, typed comparisons and configuration pairs, verifies all
source pins, and refuses an existing output.

2026-11-08. The historical checkpoints and the original fleet and glow identities remain recorded. The publication tests now compare every complete typed checkpoint and the separate event tape after two explicitly checked identity substitutions. This is a bounded software-preservation result, not aircraft validation.

The [compressed evidence](ci-audit-fixtures-2026-11-08.json.gz) (SHA-256 `c6bfd8964c9cb52b5304ef4aed7de3912db6e3730df843ff2dddfbf011b4abe1`) contains 48 raw UTF-8 captures with their original hashes, 59 checked reports and exact log bytes, and nine observer/comparison recipes. Its `captures` entries contain `raw_utf8`; `checks` contain `report_raw_utf8` and base64 log bytes. Their individual hashes were verified after decompression.

## Source and engine identity

The pre-law source is `8ebb252acc341a5a1fc047e6bb931fabdb17b148`; the changed-law base is `75299d6869f0b80f955574ddda8ba95f4b4915f4`. The final tested fixed-wing overlay adds `sim/flight_session.gd` LF-normalized SHA-256 `9b93be96e64e7c8ff425a177fb1590c9032d1de6b2bd6f536fb6a7d836a098cc` and `sim/electric_contact_step.gd` `ef6bf63bd3babd77e44b11deb4e06070885bbdc6c3a7a3913b8e315955213b76`, matching commit `84a0d98d1e1ffaae4950532e653390f5a9abe590`. This is the named base plus those two files, not a claim to have tested every other change in that commit. The 18 listed source/data pins in the [fixture](../../../../app/tests/fixtures/publication_fixture_bridge.json) matched the shared tree after the checks. Script hashes canonicalize CRLF to LF only; aircraft, fuel and wheel-profile data use exact bytes.

The original Windows traces were captured with official Godot `4.8.beta1.official.4d10419ca` and the CRLF fuel registry (`cae59374…`). The current engine is official `4.8.beta2.official.cafc17a19`; the registry pinned for current checkouts is LF (`6f4908ba…`). The fixed-brake engine verifier checked the executable SHA-512 values on Windows and Linux. A disposable Git `checkout-index` test using the repository attributes passed all 18 source pins and the normalized fixture SHA with `core.autocrlf=false` and `true`; this is a targeted checkout test, not a full fresh-clone or release qualification.

## Historical and current observations

- On Windows beta1 with the historical CRLF registry, both original shaft hashes and all four pre-rebinding weather hashes reproduced. At identical source and data, beta1 and beta2 gave byte-and-type-identical complete values at all 150 endpoints. With beta2 fixed, CRLF-to-LF changed the checkpoint configuration and the fuel-registry identity in the model, without changing the other captured fields. The later weather LF rebind is preserved separately.
- On both Windows and Linux beta2/LF, the pre-change and `75299d686` source captures contain 50 shaft and 100 weather checkpoints each. All fields except `configuration` and `aero_loads_law` are byte-identical. The separate 25-sample event tapes are also byte-identical, but **all recorded event arrays are empty**; this does not test event-producing maneuvers.
- `configuration` is an opaque hash. A disposable exact-once observer captured the actual typed hash inputs for six publication cases and eight Linux fleet cases. Repeating the checkpoint/event and fleet-proof captures with the observer preserved their bytes. The checked 60-assertion comparison found only the v2-to-v3 aero declaration, the coefficient-law insertion for non-turbines, and the Stik model data identity change. The original and derived typed arrays and observer recipe are retained in the evidence.
- The changed aero equation multiplies the flap lift-offset couple by the local forward-flow fraction; the propeller table continuation uses a floor no greater than its last authored value. These changes were introduced in `174abfd02`. No numerical difference was observed in these short fixtures; that does not establish equivalence outside them. Each of the Stik, 61FX and FS64V JSON files changed exactly three `source` strings from wake-law v2 to v3; their other typed JSON values were unchanged.
- On Linux, all eight pre-change runway reset proofs reproduced their original frame, setup, refusal and live-configuration pins. The old/current typed comparison found only the embedded checkpoint-configuration identity changed. Current v3 live-configuration pins are separate from the retained originals. A same-source Windows baseline failed the existing platform-specific fleet pins in 16 assertions, so those Linux pins are not claimed to qualify Windows.
- The historical FS64V aircraft byte hash `c42f72ac…` is retained beside current `47c09726…`. On both hosts the fixed historical 2T/4T trials, source-off and moving controls, refusal detail, and all numerical payload values matched; only aircraft/model data identities changed. The real 805-tick native tape and current native diagnostic remain unqualified.

The final overlay comparison found identical full checkpoint, event and configuration captures for both hosts, identical fixed-trial glow payloads, and identical Linux fleet rows, reasons and proof fields. The fleet policy's `original_pin_matches` flag intentionally changed from false to true after its v3 pin update; it is not part of that equality claim.

## Checks and remaining gate

| Check on the named overlay | Result |
| --- | --- |
| Shaft publication, Windows and Linux | 214/214 each |
| Weather publication, Windows and Linux | 313/313 each |
| Linux fleet policy | 535/535; verified-native branches skipped |
| Typed configuration inputs | 60/60 across 14 cases |
| Disposable electric helper source mutation | Rejected: 154 checks, one expected fixture-identity failure |
| Four capture/comparison existing-output controls; optimized Python packer | Rejected as intended; the existing output was unchanged |
| Current Linux glow diagnostic with the existing installed library | Reference fixture passed for both families; 14 checks, two failures at native receipt verification |

The installed library's receipt cites an older `app/data/aircraft/f4u_corsair_250.json`. Its native diagnostic cannot run until the normal NK-3 producer rebuilds and qualifies a library and receipt against the final source. At inspection the locked GCC, SCons and godot-cpp cache were present, but D: had approximately 5.5 GiB available and the official builder requires at least 6 GiB. Its installation gate also requires the fresh family oracles, trajectory and mutant control. No receipt or space guard was bypassed. Native paired runtime-domain refusals, downstream export and required CI on the integrated candidate remain pending.

## Reproduction inputs

The retained capture recipes are [shaft](../../../../tools/godot/audit_fixture_shaft_capture.gd), [weather](../../../../tools/godot/audit_fixture_weather_capture.gd), [fleet](../../../../tools/godot/audit_fixture_fleet_capture.gd), [typed comparison](../../../../tools/godot/audit_fixture_compare.gd), and the fail-closed [fixture packer](../../../../tools/godot/audit_fixture_pack.py). Run the two publication captures with the checked Godot runner, an imported isolated project, and `OPENRC_AUDIT_CAPTURE` naming a fresh output file. The fleet capture must be copied beside `fleet.gd` in a disposable native-kernel snapshot so its relative preload resolves. The packer requires `--capture-dir` and a fresh `--output`; it checks the observed difference boundary and the exact source pins before writing. The compressed evidence also contains the original one-off config observer and comparison scripts, along with the intentionally failed Windows baseline and stale-native receipts. **Those historical one-off scripts predate the output guards: run them only with fresh scratch paths.**

## 2026-11-11 publication source-identity follow-up

The release candidate changed `flight_session.gd` for flap-mix ownership and
`simulation.gd`/`vehicle_model.gd` for the opt-in framed sampled protocol. The
existing source guard therefore refused both publication families. Imported,
isolated projects at baseline `4f0ca86823a2398e668d63abbcb2d09a5a15974d` and
candidate `676be5351357c981d6500b17569aa38615a0c8cb` were tested on Windows and
Linux with Godot `4.8.beta2.official.cafc17a19` and separate profiles.

All four baseline capture files reproduced the v4 candidate hashes in the
packer's `V4_EVIDENCE`; each candidate capture matched its baseline byte for
byte. This compares the complete typed configuration, all 300 checkpoints and
300 event frames across four weather and two shaft cases on each host. The
[qualification receipt](publication-rebind-2026-11-11.json) records the exact
source, engine, capture and checked-log hashes. All 19 guarded source identities
matched the candidate on promotion. Only the candidate commit, three source
pins, Session overlay and helper's fixture hash changed; historical families,
reference commit and the v4 requalification record are unchanged.

The promoted weather and shaft publication suites passed 313/313 and 214/214
checks respectively on each host, with no engine errors. A temporary comment in
the isolated Windows Session source caused the expected identity refusal: 193
checks, one failure, no engine errors; the source was restored byte for byte.
The four imports each reported eight asset-material warnings and no errors.
The event arrays in these short traces are empty, so this establishes bounded
software preservation, not event-producing behavior or physical validation.

## 2026-11-13 guarded Mac route source renewal

The [receipt](publication-rebind-2026-11-13.json) binds the closed baseline
`676be5351357c981d6500b17569aa38615a0c8cb` and capture candidate
`05e01598d2261cea86af3e2ec6024c88ed7530d1` from
[CI run 43474335487](https://github.com/bultodepapas/OpenRCsimulator/actions/runs/43474335487).
All eight Windows/Linux shaft/weather captures reproduced their exact retained
hashes. Full Git app inventories, engine binaries, the 19 source pins, capture
scripts and checked logs were verified before and after each capture. The
strict packer passed; no numerical expectation, event tape or tolerance changed.
Only the Session source pin and overlay, candidate commit and helper fixture
identity were renewed. The fixture SHA-256 is
`2bd4b25090a2681a79ad9f6c3f5902af60bc289c0c14fcb33cfc3781ede49818`.

These captures describe commit `05e01598`, before the separately qualified
companion profile solver-pin renewal. They do not claim a whole-app capture of
that later metadata change. The complete final app receives separate native
qualification and CI. An earlier hosted Windows cohort at `4832cdd7` produced
matching baseline/candidate traces that differed slightly from the retained
Windows turbulent trace; the strict packer refused it. Its cause remains
unknown and its values were not admitted. Two physical Windows queue attempts
failed before producing a runner verdict or Godot capture; neither is numerical
evidence. The original fixture branches remain unchanged.

## 2026-11-15 flight-session source renewal

The [receipt](publication-rebind-2026-11-15.json) binds baseline `05e01598`
and candidate `d61eb083` to [CI run 43717526635](https://github.com/bultodepapas/OpenRCsimulator/actions/runs/43717526635).
All eight Windows and Linux shaft and weather captures reproduced the retained
hashes, and the strict packer verified their checked logs, source inventories
and 19 source pins. Only the Session pin and overlay, candidate commit and
helper fixture identity were renewed; historical families, numerical
expectations and tolerances were preserved. The promoted fixture SHA-256 is
`a790e01d423c70af3112ef9a6f79e7c9aa9c5b4d0fb75adb12f1feb1b6f5f701`.
These are bounded 25-frame software comparisons of the named commits, not
physical validation or evidence for later changes. Artifact IDs and verified
ZIP digests are recorded in the receipt; GitHub artifact retention is limited.

## 2026-11-18 multi-source renewal

The A35 renewal (`85faa626b`, candidate `5b409a03`) promoted fixture `7b51caf5`. The collector, packer and workflow still required the earlier `d61eb083` identity, so later renewals stopped before capturing. They now anchor to each accepted receipt. Servo (`793f76ccc`, `f5c4b97d1`), Creator (`c5f2ceeff`) and EdgeTX (`f8c4ad8dd`) edits changed seven pinned sources. `test_weather_publication` therefore refused the fixture's source identity.

The [receipt](publication-rebind-2026-11-18.json) binds baseline `5b409a03` and candidate `b4ae37fd` to [run 44397493145](https://github.com/bultodepapas/OpenRCsimulator/actions/runs/44397493145). The cold-import bound rose to 30 minutes after the hosted Windows import exceeded 10.

- All eight Windows and Linux shaft and weather captures reproduced the retained hashes. Each baseline/candidate pair was byte-identical.
- The packer now binds any changed pinned sources, not only Session; overlays follow their pins. Its tests cover several changed sources with every forged-evidence case.
- Only the seven source pins, the two overlays, the candidate commit and the helper fixture identity changed. Historical families, numerical expectations and tolerances were preserved.

The promoted fixture SHA-256 is `24bffa86e373599f4c105873d8e791d976d793672010a673200e8d37c669e85a`. Weather and shaft publication then passed 313/313 and 214/214 on Windows. As before, these are bounded 25-frame software comparisons, not physical validation.

## 2026-11-21 collision-audit source renewal

The collision audit changed the pinned `sim/flight_session.gd` file. The [receipt](publication-rebind-2026-11-21.json) binds baseline `b4ae37fd` and candidate `a1663d6b` to [run 44943554546](https://github.com/bultodepapas/OpenRCsimulator/actions/runs/44943554546). All eight Windows and Linux shaft and weather captures reproduced their retained hashes. The strict packer verified the complete source inventories, checked reports and unchanged typed frames.

The renewed fixture is `4b11b8e68e82bc264b268cad67be67e75d81d5431a7655ca08dd5acf8c9420f6`. Only the session source pin and overlay, candidate commit and fixture identity changed. The retained weather and shaft cases exercise 25 frames per case.

## 2026-11-25 native-kernel source renewal

NK-5a and NK-5b (native wing wake and the liquid substep preview) changed the pinned `sim/flight_session.gd` file.
The [receipt](publication-rebind-2026-11-25.json) binds baseline `a1663d6b` and candidate `bb04c9c6` to
[run 45681589641](https://github.com/bultodepapas/OpenRCsimulator/actions/runs/45681589641). All eight Windows and
Linux shaft and weather captures reproduced their retained hashes, and the strict packer verified the source
inventories, checked reports and unchanged typed frames.

The renewed fixture is `bd4acbf7710aed1431415bdab13a65ec816d286c938b4c8ab0dbecc5622b9979`. Only the session source
pin and overlay, candidate commit and fixture identity changed.

## 2026-11-25 native contact reach renewal

NK-5d (native contact reach in the session's contact resolution) changed the pinned `sim/flight_session.gd` again.
The [receipt](publication-rebind-2026-11-25-nk5d.json) binds baseline `bb04c9c6` and candidate `d4e04360` to
[run 45707240000](https://github.com/bultodepapas/OpenRCsimulator/actions/runs/45707240000). All eight Windows and
Linux shaft and weather captures reproduced their retained hashes, and the strict packer verified the source
inventories, checked reports and unchanged typed frames.

The renewed fixture is `4a3f0c36fa759968d990a97a591eaea7b2d1bb6c69fadd859dece76c688e4cb3`. Only the session source
pin and overlay, candidate commit and fixture identity changed.

## 2026-11-28 v0.4.0 native-kernel renewal

The native batches from NK-5e to NK-9b changed the pinned `sim/flight_session.gd` and `sim/simulation.gd` files.
- The [receipt](publication-rebind-2026-11-28.json) binds baseline `d4e04360` and candidate `8d4169f8` to
  [run 46158202470](https://github.com/bultodepapas/OpenRCsimulator/actions/runs/46158202470).
- GitHub's artifact digests are `98f960bf…` (Windows) and `b8633926…` (Linux).
- All eight Windows and Linux shaft and weather captures reproduced their retained hashes.
- The strict packer verified the source inventories, checked reports and unchanged typed frames.

The renewed fixture is `5a8192c8be94d40bf5464de53ac67c330504eda0d10d49bd9235581a12da3ef1`. Only the two source pins,
the session overlay, the candidate commit and the fixture identity changed.

## 2026-11-29 NK-8c publication source renewal

NK-8c added the exhaust-smoke wash getter to `sim/flight_session.gd`. The receipt binds the previously
qualified source `8d4169f8` and main `9b6f00d0` to the two platform manifests below. The strict packer
accepted all eight shaft and weather captures for these sources. Each of the six cases reproduced its 25
typed checkpoints and 25 event frames on each host. [Qualification receipt](publication-rebind-2026-11-29.json)

| Native collection | Job | Artifact ID | ZIP SHA-256 |
| --- | --- | --- | --- |
| Linux attempt 1, accepted | [141256191420](https://github.com/bultodepapas/OpenRCsimulator/actions/runs/46234108875/job/141256191420) | 15300605957 | `a0b8b2327036bb930bd21105cd28afe5be79e5f2a85c997f3658f8f25bf4f938` |
| Windows attempt 1, rejected | [141256191188](https://github.com/bultodepapas/OpenRCsimulator/actions/runs/46234108875/job/141256191188) | 15300146244 | `b01f08bff7af0185515ba49ebdc1599b2221c4b2b9c825682d0d43c58ca55e72` |
| Windows attempt 2, accepted | [141278374014](https://github.com/bultodepapas/OpenRCsimulator/actions/runs/46234108875/job/141278374014) | 15303125934 | `4b2e1ded3dfeb48e3cf272e851f9ef4a20a7d60339241f06ade472a3733f9cb3` |

On Windows attempt 1, both source revisions produced the same turbulent trajectory. Its state differed from
the retained record at ticks 9–24, beginning with body roll and pitch rates. All event frames matched. The
cause of the difference between Windows attempts remains unresolved. One same-source repeat was declared before
the second Windows job. [Repeat decision](https://github.com/bultodepapas/OpenRCsimulator/pull/25#issuecomment-7252923536)

The renewed fixture is `7f31ef5c966c5c3c5d7f9f9f3fb9b89e7efc21f0a35fe62d592e16b90d916b8a`. Its only
changed fields are the candidate commit, Session pin and Session overlay. The capture jobs exercised the
pre-promotion source. Ordinary shaft and weather tests through the updated loader and integrated CI remain pending.

The [retained original archives](publication-rebind-2026-11-29-evidence/README.md) preserve both accepted cohorts and the rejected first Windows attempt beyond hosted artifact expiration. Collector reconstruction tests passed 3/3 and packer tests passed 8/8 after promotion; all 19 on-disk source pins match, including the exact CRLF data files. The separate [water-checkpoint test correction](water-checkpoint-2026-11-29.md) passed its 16 checks and both existing field-audio suites in the pinned engine. These focused results do not replace integrated CI.

[Independent implementation and native-result review](main-repair-independent-2026-11-29.md) approves this narrow repair for publication with its ordinary CI gates intact.
