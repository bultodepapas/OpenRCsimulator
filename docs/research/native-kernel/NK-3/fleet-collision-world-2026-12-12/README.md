# NK-3 · Club runway refusal proofs after the pilot-bay update

The Linux native fleet check rejected eight expected crosswind runway refusals in the P-51D, Avanti and Turbo Lumber. Both hull settings failed. The Turbo Lumber also exercises its pack and ideal batteries. The baseline and the Mac solo renewal each reported the same 25 failed assertions out of 638. [Baseline Linux job](https://github.com/bultodepapas/OpenRCsimulator/actions/runs/48983854947/job/150664683832) · [Mac renewal Linux job](https://github.com/bultodepapas/OpenRCsimulator/actions/runs/48989361689/job/150681752492)

## What changed

On Linux x86_64, the pinned beta2 editor captured all eight reference-owned reset proofs twice on source `3e03a052d`. The control used `app/data/scenery/default.json` from the parent of `4aea8e32d`. The candidate used the current file. Those were the only differing game inputs. The control reproduced the previous V7 typed proof, refusal and row in all eight cases. The checked capture released the temporary SceneTree before exit.

The existing typed comparator passed 460 checks. Only the checkpoint configuration at live-configuration index 2 and the detached world's digest at index 7 changed. The physical frame, setup proof, failure outcome, refusal ownership and every other live field remained byte-identical. The V8 producer and campaign reader bind the new exact digests. These cases still count as refused starts and earn no native-flight credit. [Comparison receipt](fleet-comparison.json) · [V7 observation](../fleet-collision-world-2026-11-25/README.md)

The rebuilt native Linux job passed fleet qualification on the revised pins. On the merged game source, a fresh install of the same qualified Linux library also passed all 368 session checks with native execution confirmed. [Linux qualification](https://github.com/bultodepapas/OpenRCsimulator/actions/runs/49001120819/job/150719486440)

## Reproduce

Decompress the [control](baseline-fleet.json.gz) and [candidate](candidate-fleet.json.gz) into two fresh files. Set `OPENRC_AUDIT_LEFT` and `OPENRC_AUDIT_RIGHT` to their absolute paths and `OPENRC_AUDIT_COMPARISON` to a fresh JSON output. Use the pinned editor with the checked headless runner and the [two-index comparator](../fleet-collision-world-2026-11-18/compare_fleet.gd).

To recapture, use a disposable copy for each scenery version. Set `OPENRC_FLEET_SCRIPT` to the absolute path of the V7 fleet producer from `3e03a052d` and `OPENRC_AUDIT_CAPTURE` to a fresh output. Run the [reference capture](../fleet-collision-world-2026-11-25/fleet_capture.gd) through the same checked runner. The original pins match on the control. Run the [fleet policy](../../../../../research/native-kernel/test_fleet.gd) with a matching native install and `--require-runtime-domain` to cover both backend requests and the forged-proof controls.
