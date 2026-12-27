# Branch integration, 27 December 2026

The [roadmap](../../ROADMAP.md) sets priorities. The [plan index](../plans/README.md#proposed-features) lists the recovered designs and what to establish first. Use this record to find an older implementation, check what reached the game or recover a specific test.

## Scope and recovery

The [snapshot](https://github.com/bultodepapas/OpenRCsimulator/blob/5dbe912c2f43705378634bae7211430ecddc2dbd/heads.tsv) lists all 100 GitHub heads and full commit IDs. The default branch was [main at c6755aea3](https://github.com/bultodepapas/OpenRCsimulator/commit/c6755aea374cdf82243150e9b0fd4d98f2da351a). GitHub Pages publishes from the root of `gh-pages` on its own history. Of the other 98 tips, 16 were already ancestors and 82 had separate commits. We compared the changed paths from each merge base against main, then checked candidates against their current owners. Different commit IDs can contain equivalent work.

The tag `archive/branches-2026-12-27` keeps the development histories reachable independently of main. Its tree contains the inventory only. To inspect the old FPV prototype, for example, use the commit in the second command. Substitute any full ID from the inventory for a different source.

```sh
git fetch origin tag archive/branches-2026-12-27
git show 1aaf422e8ecbdbf2105f227a552724030385967a:docs/plans/universal-fpv.md
```

The 13 internal pull requests below identify the original discussions. The six contributions from forks (#39–44) are separate from this inventory. Release tags retain their exact builds. The [November review](branch-review-2026-11-28.md) describes the earlier baseline.

## What reached main

- **CR-39 and CR-40.** Ported the [wheel and checkpoint correction](https://github.com/bultodepapas/OpenRCsimulator/commit/1a148a607b112985290acf5091e83ef67a58539e) and the automatic report fix from `c20c07d98`. Invalid wheel peaks and changes of travel limit now split batches. Saving observes pending damage. A price refresh keeps a manually opened report pinned and lets an automatic one close when motion resumes. The [audit tool](../../research/crash-economics/audit_game_costs.py) derives tables from the installed profiles. The old price tables stay with their source revision.
- **Proposals.** Recovered the AERIS, soaring, EDF, afterburner, handheld, achievements, finishes, decals, wingtip sparks and photographic site designs. The two multiplayer proposals now share a [comparison](../plans/multiplayer/history.md). No service, new aircraft, network protocol or artwork was enabled.
- **Delivery.** Restored [v0.6.8 notes](../releases/v0.6.8.md) from the published tag. The v0.6.7 candidate remains on its tag. Old release probes and experimental CI workflows depend on specific source identities.

## Engineering follow-up

| Area and source | Reuse and first check |
| --- | --- |
| [Physics recheck](https://github.com/bultodepapas/OpenRCsimulator/blob/e38780796ed1c91c5996e954ae012c39bcc05b2d/external%20Audits/PHYSICS-RECHECK-2026-12-13.md) and [candidate replays](https://github.com/bultodepapas/OpenRCsimulator/blob/e38780796ed1c91c5996e954ae012c39bcc05b2d/external%20Audits/PHYSICS-SOLUTIONS-2026-12-13.md) | The 77 entries include model limitations, questions and a closed case. Reproduce fuel restore and Twin Porter launch first. Repeat quad energy, brake and runway cases against the later vehicle laws. Keep probes outside `app/` and use the [checked runner](../tools/shared.md#one-godot-script) on matched builds. |
| [A36 #17](https://github.com/bultodepapas/OpenRCsimulator/pull/17), [native audit #28](https://github.com/bultodepapas/OpenRCsimulator/pull/28) and FWU-41 | Keep the power bound, blimp energy boundary and body-load refactor separate. Require exact replay for a pure refactor, matched reference/native tests for changed laws and fresh solver identities. The later [study results](flight-dynamics/rc-studies-2026-12-25.md#changes-from-these-studies) supersede earlier thrust assumptions. |
| [Helicopter #16](https://github.com/bultodepapas/OpenRCsimulator/pull/16) and [vehicle unification #27](https://github.com/bultodepapas/OpenRCsimulator/pull/27) | Current code already decodes lake geometry, shares deflection packing and checks ORFL short writes. Retain the [helicopter admission tests](../plans/helicopter.md) and [ONE sequence](../plans/one-engine.md). Recheck each remaining control witness before porting a draft. |
| [FPV #32](https://github.com/bultodepapas/OpenRCsimulator/pull/32) and [Workshop #15](https://github.com/bultodepapas/OpenRCsimulator/pull/15) | Compare cockpit and tail mounts, glass, OSD and the optional native evaluator against [current FPV gates](../plans/universal-fpv.md#open). Reuse the Stik wheel preview and selection fixtures only after checking the current Workshop build identity, undo, trial exit and save/reload. The prototype supplies no physical fit evidence. |
| [EDF #18](https://github.com/bultodepapas/OpenRCsimulator/pull/18) and [multicore #34](https://github.com/bultodepapas/OpenRCsimulator/pull/34) | [EDF planning math](../../research/edf-propulsion/README.md) is available offline. Keep synthetic worker and latency results separate from [whole-session performance](../plans/multicore-performance.md). The tree-offset case already has [translated-origin coverage](../../app/tests/test_scenery_loader.gd). |
| [Graphics #22](https://github.com/bultodepapas/OpenRCsimulator/pull/22) and [native visuals #25](https://github.com/bultodepapas/OpenRCsimulator/pull/25) | Preserve the recorded weather, camera and device. Compare current shader and quality policy in moving views at 1080p before adopting old changes. Use the [low-end](../plans/low-end-gpu-performance.md) and [menu](../plans/menu-performance.md) plans for current acceptance. |
| [Debug tooling #10](https://github.com/bultodepapas/OpenRCsimulator/pull/10), [CI #21](https://github.com/bultodepapas/OpenRCsimulator/pull/21) and [observability #33](https://github.com/bultodepapas/OpenRCsimulator/pull/33) | Reproduce lost reports, default-log failures and queue recovery on [current tools](../plans/test-fleet.md). Exercise stale leases and interrupted supervisors. Preserve the [required CI checks](../plans/release-ci-efficiency.md) while comparing candidate selection with full runs. |
| [Statistics recovery](https://github.com/bultodepapas/OpenRCsimulator/blob/582621abca109bb775380b7e49a334680293fdc9/docs/research/flight-statistics/45229b16-review.md) and [telemetry follow-up](https://github.com/bultodepapas/OpenRCsimulator/blob/2186d2d42246e8bb52cf934f29b8c70d1b3a2c84/docs/research/telemetry/TELEM-AUDIT-2026-11-22/follow-up-2026-11-24.md) | Interrupt deletion and recovery together and verify unrelated flights survive. Check stale summaries against current storage. Separately test missing and expired rollup inputs and publisher discovery at 4,999, 5,000 and 5,001 records. These are historical witnesses to repeat. |

## Verification

On the isolated Linux checkout, the added tests first exposed bad wheel peaks, a changing travel limit and incorrect report dismissal. The new checkpoint predicate was also absent. With both fixes, the pinned 4.8-beta2 checked runner passed 890 assertions across ten scripts. These cover incident evidence, held loads and their serialization, CR-39, second-round costs, game flow, settlement, report behavior, checkpoints and accident integration. Scenes used the GDScript reference. Native rolling cost, pilot experience and package qualification remain open.

All 91 crash-economics Python tests passed. Fresh export and read-back agreed on 20 profiles and 418 component rows. The audit validated the format of 34 dated market entries. Eight AERIS tests and its reference study passed, EDF calculations matched, four LAN models reproduced their JSON, the public packet checks passed and the sparks model produced 194 packets. These offline checks do not qualify any proposed runtime.

## Source disposition

Each link selects the original tree. “Retain as evidence” keeps the experiment or report on the archive tag. “Use current owner” directs future changes to a later implementation or plan. Only the selected material above was brought forward from divergent histories.

| Original GitHub head | Disposition |
| --- | --- |
| [`audit/ci-quality-performance-overhaul-2026-11-22`](https://github.com/bultodepapas/OpenRCsimulator/tree/1ea0affbd4013480805def174266c4b22728f183) (#21) | Retain as evidence for test selection and trace coverage |
| [`audit/collision-damage-2026-11-17`](https://github.com/bultodepapas/OpenRCsimulator/tree/8fdb1be6727e0620cdf04df303f3cff4454d6743) | Use current owner CR-AUD for contact and damage |
| [`audit/consolidated-retest-2026-12-13`](https://github.com/bultodepapas/OpenRCsimulator/tree/9d6a46cc60798005d9b2b114bc44a1980ef78d2a) | Already in main history |
| [`audit/cpu-gpu-optimization-2026-11-19`](https://github.com/bultodepapas/OpenRCsimulator/tree/3967f0020145821ea12c357b2f64745aff1a1a7b) | Use current owner VQ for measured rendering cost |
| [`audit/crash-costs-2026-12-13`](https://github.com/bultodepapas/OpenRCsimulator/tree/bb9aa824c7489728d9706dcf07bcc79eb7470796) | Port ledger, report, tests and audit tool |
| [`audit/game-controls-2026-11-21`](https://github.com/bultodepapas/OpenRCsimulator/tree/3095afd95220232e8e659d53635acab5104ee94c) | Use current owner ONE-5a for control cases |
| [`audit/godot-native-bottlenecks-2026-12-11`](https://github.com/bultodepapas/OpenRCsimulator/tree/3f1a9cb0cb064ede8da2a06803fd8c6a0e7fddb7) | Use current owners NK and ONE for runtime boundaries |
| [`audit/godtest-main-2026-11-22`](https://github.com/bultodepapas/OpenRCsimulator/tree/cf939b82922ea3ae93e2293d67361640fc476e35) | Retain as evidence for offline counterexamples |
| [`audit/graphics-performance-technologies-2026-11-15`](https://github.com/bultodepapas/OpenRCsimulator/tree/0ccfa7d11cb5f24f8d84cf71738a7cdd4e8a6836) | Retain as evidence for renderer experiments |
| [`audit/low-end-performance-2026-12-07`](https://github.com/bultodepapas/OpenRCsimulator/tree/468553361df1371217c695c644b7f2800a6ee42f) | Use current owner VQ for Intel qualification |
| [`audit/main-checkpoint-2026-11-29`](https://github.com/bultodepapas/OpenRCsimulator/tree/129e9e0ccc13e605ae8d9ef413dda0d719d43227) | Water regression covered on main. Retire the hash-specific workflow |
| [`audit/mcp-observability-master-2026-11-29`](https://github.com/bultodepapas/OpenRCsimulator/tree/b9110e7bc69e1c1edaacca8960c7657abc38a772) (#33) | Retain as evidence for queue failure and recovery tests |
| [`audit/menu-performance-2026-12-10`](https://github.com/bultodepapas/OpenRCsimulator/tree/513eb661a19aa33517ae61711496cdbbe97073df) | Use current owners UI and DT for transition tests |
| [`audit/native-physics-10-specialists-2026-11-28`](https://github.com/bultodepapas/OpenRCsimulator/tree/6a3cbf73609e36a2e5d257e83d17102ab86f126a) (#28) | Retain as evidence for numerical checks |
| [`audit/native-visual-cohesion-2026-11-28`](https://github.com/bultodepapas/OpenRCsimulator/tree/eb8f43705d0c429ab7247b0dba0e3ab50d6a7ce1) (#25) | Retain as evidence for weather and terrain comparisons |
| [`audit/native-visual-followup-2026-11-28`](https://github.com/bultodepapas/OpenRCsimulator/tree/db992f9da589117969b0057ef7092146c887f2d3) | Contained in the visual cohesion review |
| [`audit/nvidia-dlss-reflex-2026-12-06`](https://github.com/bultodepapas/OpenRCsimulator/tree/78a55683ee61aa0494601773cfaab3bfac2175d6) | Retain as evidence for device-specific reconstruction trials |
| [`audit/performance-consolidation-2026-11-15`](https://github.com/bultodepapas/OpenRCsimulator/tree/2961387f105b0c362776d2afdb8236eed1593c6e) | Retain as evidence for performance comparisons |
| [`audit/physics-math-aero-2026-11-21`](https://github.com/bultodepapas/OpenRCsimulator/tree/09d6fc6b716a714b85d4b04f5f40363cc49d140c) (#17) | Retain as evidence for A36 comparisons |
| [`audit/physics-recheck-2026-12-13`](https://github.com/bultodepapas/OpenRCsimulator/tree/e38780796ed1c91c5996e954ae012c39bcc05b2d) | Retain as evidence for the 77-entry review and trial patches |
| [`audit/shadows-2026-11-17`](https://github.com/bultodepapas/OpenRCsimulator/tree/f5d3c92059a1de0d5741619e9964449c1cb5f037) | Use current shadow and lighting plans |
| [`audit/swarm-physics-fps-2026-11-28`](https://github.com/bultodepapas/OpenRCsimulator/tree/f104b39a37377d0864b54a41766bba3f14979d3a) | Retain as evidence for profiling hypotheses |
| [`audit/swarm-systems-fps-2026-11-28-r2`](https://github.com/bultodepapas/OpenRCsimulator/tree/cf8b1242cd5aa4cb0cdc47f0c774e4edc55a9172) | Retain as evidence for profiling hypotheses |
| [`audit/telemetry-2026-11-22`](https://github.com/bultodepapas/OpenRCsimulator/tree/2186d2d42246e8bb52cf934f29b8c70d1b3a2c84) | Use current owner TELEM and recheck conditional cases |
| [`audit/telemetry-release-readiness-20261118`](https://github.com/bultodepapas/OpenRCsimulator/tree/e9683dcfc12acce33e5e333a63214adcb58c30f1) | Use current owner TELEM and recheck conditional cases |
| [`audit/ugly-stik-flight-physics-2026-11-15`](https://github.com/bultodepapas/OpenRCsimulator/tree/5a37347a7e397d82ff1ebdb97e5dd83fef308bac) | Use current owners US and FWU for Stik behavior |
| [`audit/vehicle-system-unification-2026-11-22`](https://github.com/bultodepapas/OpenRCsimulator/tree/e26d5d92aa9b05fa062b49e0f6a6941617beb55e) (#27) | Shared ORFL and control packing already ported |
| [`audit/windows-testqueue-20261114`](https://github.com/bultodepapas/OpenRCsimulator/tree/7226470ff3feadd3f9a1df79b5b889b8feeade94) | Use current owner TQ for Windows admission |
| [`ci/early-aircraft-checks`](https://github.com/bultodepapas/OpenRCsimulator/tree/23ac2e62038f05d9e5b72825aeae6aa1999e30ff) | Fleet and solver checks now in production source guards |
| [`ci/local-checks`](https://github.com/bultodepapas/OpenRCsimulator/tree/d48dbeb9f3fc5ec3d798bf04760d6e90fc17f6c3) | Already in main history |
| [`ci/solver-067`](https://github.com/bultodepapas/OpenRCsimulator/tree/c24adca9be9539880b0257ec49f3d5a41a68c5f2) | Retain as evidence for the isolated solver experiment |
| [`ci/ui-sky-066`](https://github.com/bultodepapas/OpenRCsimulator/tree/0d9b9e114f0b6409d8b6f1e07c10fe043fb51d52) | Retain as evidence for presentation tick selection |
| [`ci/visual-imports-066`](https://github.com/bultodepapas/OpenRCsimulator/tree/0d98218504212b4b1977e26dc21ee5616a67cb58) | Use current capture groups and repeatability checks |
| [`ci/visual-repeatability`](https://github.com/bultodepapas/OpenRCsimulator/tree/c3c60975ba7d11bcb4e2a9532eb466992b9a412e) | Use current capture groups and repeatability checks |
| [`codex/godtest-audit-and-plans-2026-12-07`](https://github.com/bultodepapas/OpenRCsimulator/tree/4138e178091407c49427eb312c5ee2db290bd65c) | Retain GOD-PC physical course prototypes for later evaluation |
| [`codex/tools-review-20261107`](https://github.com/bultodepapas/OpenRCsimulator/tree/644f4e7370fc4d0cb4efe254b25cebd4ea329b70) (#10) | Retain as evidence for debug and report contracts |
| [`docs/aeris-120-3d-gas-plan-20261115`](https://github.com/bultodepapas/OpenRCsimulator/tree/fb779ba1eefa2c879c5a2891ad4c49a2c38ff0ed) | Recover proposal and link original evidence |
| [`docs/clarify-asset-licenses-2026-11-16`](https://github.com/bultodepapas/OpenRCsimulator/tree/71df295b572caa97e33cf11de059a07a07c05ff4) | Already in main history |
| [`docs/current-guide-and-roadmap-2026-11-28`](https://github.com/bultodepapas/OpenRCsimulator/tree/54dbc43d883f2749acfaf7194cae349d14c7b515) | Already in main history |
| [`docs/glider-soaring-plan-20261115`](https://github.com/bultodepapas/OpenRCsimulator/tree/9cfd3aacfd7fa16cf79ca876465e86a2ce78f059) | Recover proposal and link original evidence |
| [`docs/graphics-main-reconciliation-2026-11-22`](https://github.com/bultodepapas/OpenRCsimulator/tree/a194e96a1808b137b93da35f1b10c3b7980f2412) | Already in main history |
| [`docs/platform-renderers-2026-12-10`](https://github.com/bultodepapas/OpenRCsimulator/tree/5d4cbeadddf65afaecac9d9d605ef85c3523d193) | Use current desktop and rendering policies |
| [`docs/sun-atmosphere-realism-20261115`](https://github.com/bultodepapas/OpenRCsimulator/tree/3c9aa2e981b87349ae3c4c2b4b9e4c60917940d0) | Retain as evidence for solar and atmosphere experiments |
| [`experiment/concurrency-roi-2026-11-29`](https://github.com/bultodepapas/OpenRCsimulator/tree/40758c760bf5c861e9a5d47d42ac56b65739b105) | Retain as evidence for concurrency and scheduling tests |
| [`experiment/latency-audit-2026-11-30`](https://github.com/bultodepapas/OpenRCsimulator/tree/b01857c520f3b39159a7f4df25502be1ec7dc02b) | Retain as evidence for concurrency and scheduling tests |
| [`experiment/latency-deadlines-2026-11-30`](https://github.com/bultodepapas/OpenRCsimulator/tree/77cddcbd807daab082f1b5b4bc74b81377e28ba9) | Retain as evidence for concurrency and scheduling tests |
| [`experiment/native-opportunities-2026-11-30`](https://github.com/bultodepapas/OpenRCsimulator/tree/07dd54ff30661c23be2143609eeb2b51409053ee) | Retain as evidence for concurrency and scheduling tests |
| [`feat/aircraft-lighting-integration-20261203`](https://github.com/bultodepapas/OpenRCsimulator/tree/0a8a40deb4767f167fc9cc89698fc7225f0f6ff5) | Keep native nitro voice candidate. Home summary path has since changed |
| [`feat/aircraft-physical-leds-2026-11-30`](https://github.com/bultodepapas/OpenRCsimulator/tree/6135e5963d0b5668582bf99a1e5c452d54b12357) | Already in main history |
| [`feat/fpv-stock-nose-continuation-20261128`](https://github.com/bultodepapas/OpenRCsimulator/tree/a002003bfb5f3b3a6269e13a5024fc79f6e63afe) | Already in main history |
| [`feat/universal-fpv-runtime-20261128`](https://github.com/bultodepapas/OpenRCsimulator/tree/783a3224ad85d9c7f56a2dcd4ad5fac938c5ea27) | Already in main history |
| [`feature/fpv-universal-native`](https://github.com/bultodepapas/OpenRCsimulator/tree/1aaf422e8ecbdbf2105f227a552724030385967a) (#32) | Keep cockpit, tail, optics and OSD candidates for separate trials |
| [`feature/toy-parachute-drop`](https://github.com/bultodepapas/OpenRCsimulator/tree/39847e4b1ca1240a1f2e5d65ff63f578c63692dd) | Use current parachute plan to avoid default flight regressions |
| [`fix/fpv-battery-power-2026-11-16`](https://github.com/bultodepapas/OpenRCsimulator/tree/4212dbb1ed518fa30fa5e9dd1529507e92105165) | Keep one-RC battery and brake proposal separate from later DR laws |
| [`fix/megatron-godtest-recovery`](https://github.com/bultodepapas/OpenRCsimulator/tree/f78c1fcc90638c239ca3b7a548edbf2c706a87d1) | Use current GOD-14 recovery and Home transition checks |
| [`fwu-12-13-qualification`](https://github.com/bultodepapas/OpenRCsimulator/tree/23f175940f36ba7fd6d06728c593ac5ea8580f8a) | Shared parser and tests carried forward in 22d806a40 |
| [`fwu-41-body-law`](https://github.com/bultodepapas/OpenRCsimulator/tree/abde3fe037fe4891e2ee58db6041b201066f8ec0) | Keep body-load refactor for parity trial |
| [`graphics-audit`](https://github.com/bultodepapas/OpenRCsimulator/tree/eabf3f1109f5e069c99ceb066809cc29fa0bf3f2) (#22) | Retain as evidence for automatic quality and device comparisons |
| [`heli-native-lake`](https://github.com/bultodepapas/OpenRCsimulator/tree/ef87c8b1cbfbc05a82df54e92ccac46b0baea71d) (#16) | Native lake capability now in the helicopter stage |
| [`plan/aircraft-achievements-2026-12-12`](https://github.com/bultodepapas/OpenRCsimulator/tree/582621abca109bb775380b7e49a334680293fdc9) | Recover proposal and link original evidence |
| [`plan/apple-metal-ray-tracing-2026-12-12`](https://github.com/bultodepapas/OpenRCsimulator/tree/265526c2907f20e60c82969f909c6aca756d3f62) | Use current Apple and ray tracing plans. Retain Metal RT and frame generation designs |
| [`plan/desktop-installers-updates-2026-12-12`](https://github.com/bultodepapas/OpenRCsimulator/tree/c5eb5e09e58bccc3c9bcc92ded1ba87bf6bd7d39) | Use current installers and updates plans. Preserve Steam proposal |
| [`plan/ground-realism-airfield-to-farmland`](https://github.com/bultodepapas/OpenRCsimulator/tree/6270005dd208cf1c45195a9ad153f939d78afda7) | Use current ground surface plan. Recheck terrain joins on Club |
| [`plan/instant-home-vehicle-switching`](https://github.com/bultodepapas/OpenRCsimulator/tree/b72580b09a8496e9b2e6c338f52f34a9d733a195) | Already in main history |
| [`plan/multiplayer-public-airshow-beta`](https://github.com/bultodepapas/OpenRCsimulator/tree/9e786d8030aece9ba81befcfc6fa0a092f1c258b) | Recover proposal and link original evidence |
| [`plan/multiplayer-zero-budget-2026-11-15`](https://github.com/bultodepapas/OpenRCsimulator/tree/2f656ebf66c450d48cdb1db5e1b3930529f25343) | Recover proposal and link original evidence |
| [`plan/native-ambient-balloon-2026-12-11`](https://github.com/bultodepapas/OpenRCsimulator/tree/01c3b63f6df8af9aae5e91e3c7c385a436e199e6) | Already in main history |
| [`plan/native-cpp-shadows-2026-12-11`](https://github.com/bultodepapas/OpenRCsimulator/tree/3d94371b6c090b16c80956bc94edd36145656173) | Already in main history |
| [`plan/one-engine-vehicle-unification-2026-12-11`](https://github.com/bultodepapas/OpenRCsimulator/tree/2edd641c59bd7f07929f3d968c26d643fed24718) | Already in main history |
| [`plan/photorealistic-flying-sites-2026-11-18`](https://github.com/bultodepapas/OpenRCsimulator/tree/7339bcc966bd7311d82bb6e49204f10517d21e80) | Recover proposal and link original evidence |
| [`plan/radio-display-edgetx-2026-11-18`](https://github.com/bultodepapas/OpenRCsimulator/tree/2e4b6bc06f0519d1ca09afb2d02eba7b4ab0965f) | Use current six-face EdgeTX plan and pinned host observations |
| [`plan/ray-traced-realism-audit-2026-12-13`](https://github.com/bultodepapas/OpenRCsimulator/tree/856cb670f118d5eae4909610363c3f4c2a2d7ff9) | Already in main history |
| [`plan/sponsor-decal-workshop-2026-11-18`](https://github.com/bultodepapas/OpenRCsimulator/tree/6ac2f0955aba3420d5c5d04c3e9ea1e9f7ac51f1) | Recover proposal and link original evidence |
| [`plan/universal-fpv-gimbal-2026-11-22`](https://github.com/bultodepapas/OpenRCsimulator/tree/4017d34a13d405f8a3a5350c0c8ad77272a5a3a0) | Already in main history |
| [`plan/vehicle-selector-performance-2026-11-17`](https://github.com/bultodepapas/OpenRCsimulator/tree/add7ddaeaa47c333ca15fa79d5edb25bbb8778e1) | Use current Home switching and menu timing plans |
| [`plan/wingtip-sparks-2026-12-12`](https://github.com/bultodepapas/OpenRCsimulator/tree/db3492164294d0a829b123fd60e14d5e5d537f90) | Recover proposal and link original evidence |
| [`plan/workshop-aircraft-attachments-2026-11-19`](https://github.com/bultodepapas/OpenRCsimulator/tree/6ee8857cec7ebb4cba8c8604d8b7158bca9578b5) (#15) | Retain AE-27 wheel selection and preview prototype |
| [`plan/workshop-experience-2026-12-11`](https://github.com/bultodepapas/OpenRCsimulator/tree/f47d37682935f5b0e5d9956fbad7ee94ddb3335e) | Use current Workshop editor. Retain recovery and qualification scenarios |
| [`qualification/dt-mac-stock-20261212`](https://github.com/bultodepapas/OpenRCsimulator/tree/6a5f5ad799fd90df1b13cfd64726432efc708481) | Already in main history |
| [`ray-tracing`](https://github.com/bultodepapas/OpenRCsimulator/tree/47468d9cca1ea22b49569f99aea8a2fb66e00bd6) | Use current VQ-RT execution plan |
| [`release-check/v0.3.3-d11g`](https://github.com/bultodepapas/OpenRCsimulator/tree/69e96093a6a3f558ade881ebf32d7b8890c4f103) | Retain as evidence for version-specific delivery checks |
| [`release-check/v0.3.4-companions`](https://github.com/bultodepapas/OpenRCsimulator/tree/002db86dd910045348acf00ff421acaa8d70a154) | Retain as evidence for version-specific delivery checks |
| [`release-check/v0.3.4-d11g`](https://github.com/bultodepapas/OpenRCsimulator/tree/1a4403b5a2faecad8ae1fe0700bdd277d01f4b4d) | Retain as evidence for version-specific delivery checks |
| [`release-check/v0.3.5-full-source`](https://github.com/bultodepapas/OpenRCsimulator/tree/618b9c1a4c8d7a90093e35dca04723113f9ba2a9) | Retain as evidence for version-specific delivery checks |
| [`release-check/v0.3.5-qualification`](https://github.com/bultodepapas/OpenRCsimulator/tree/9e55d25fb2969d8dcadcb5f0b89e108b44444b06) | Retain as evidence for version-specific delivery checks |
| [`release/v0.5.0`](https://github.com/bultodepapas/OpenRCsimulator/tree/5f917eaefbeedd17ceb8e4178594bbb77add0ed4) | Already in main history |
| [`release/v0.6.6`](https://github.com/bultodepapas/OpenRCsimulator/tree/6482d328367b6c7d901ccff387cfc618fa430018) | Preserve original release tag |
| [`release/v0.6.7`](https://github.com/bultodepapas/OpenRCsimulator/tree/cae070219b28a7a4fefe4fdd0a2004cf7c7693ea) | Preserve original release tag |
| [`release/v0.6.8`](https://github.com/bultodepapas/OpenRCsimulator/tree/7e20fc8ec37fd835860a6b32cdfe7c830f2fb129) | Recover published release notes and preserve tag |
| [`research/advanced-multicore-performance-2026-11-29`](https://github.com/bultodepapas/OpenRCsimulator/tree/bedee5a6b8af4d3981599fde52866c1a4ccc4eb2) | Retain as evidence for scheduling comparisons |
| [`research/agent-storage-lifecycle-2026-11-15`](https://github.com/bultodepapas/OpenRCsimulator/tree/066b57097f539c6800315c915d1ee29469902bd2) | Keep storage policy study separate from operational cleanup |
| [`research/aircraft-fidelity-2026-11-29`](https://github.com/bultodepapas/OpenRCsimulator/tree/d1eb34b31e129a7eec8f3bd7d567bb9a4cf2de48) | Retain as evidence for authoring and fidelity experiments |
| [`research/atomic-agent-skills-2026-12-03`](https://github.com/bultodepapas/OpenRCsimulator/tree/6ea480ccea8af6ed3b3dd924d49cccb44fe9ab08) | Keep the skill-management experiment separate from current agent instructions |
| [`research/edf-propulsion-2026-11-21`](https://github.com/bultodepapas/OpenRCsimulator/tree/aaa219960a47eb173a5358b770c3912d570a6647) (#18) | Recover proposal and link original evidence |
| [`research/handheld-controller-automation-2026-11-20`](https://github.com/bultodepapas/OpenRCsimulator/tree/a8304a897bb5d6f0500e8e2c9090fa29f1a126d0) | Recover proposal and link original evidence |
| [`research/jet-afterburner-2026-11-15`](https://github.com/bultodepapas/OpenRCsimulator/tree/324416ebbdba0e0246324a951a4331d135054c73) | Recover proposal and link original evidence |
| [`research/multicore-engineering-2026-11-29`](https://github.com/bultodepapas/OpenRCsimulator/tree/ec41217051c5f566bd2e94ebea46a9cdbe645261) (#34) | Contained in advanced multicore research |
| [`research/native-concurrency-2026-11-29`](https://github.com/bultodepapas/OpenRCsimulator/tree/b37d8114e623647b60600b143664d0633d041f2e) | Use current multicore plan. Preserve native probes |
