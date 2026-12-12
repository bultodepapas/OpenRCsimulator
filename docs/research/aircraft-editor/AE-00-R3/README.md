# AE-00-R3 · Workshop design review and restart experiments

12 December 2026 · [Proposal reviewed](https://github.com/bultodepapas/OpenRCsimulator/commit/930d6dce4c1f0e5f5aff3a8c4dafa1ff5d046742) · [Runtime under test](https://github.com/bultodepapas/OpenRCsimulator/commit/e6e15d3726db167c92e6148bd1af7262a11efedd) · [Revised plan](../../../plans/workshop-experience.md) · [Acceptance cards](../../../plans/workshop-qualification.md)

**Decision.** Start with a narrow reader repair and its companion UI regression. The original nine-change sequence bundled experiments with release obligations. Keep the four milestones, separate the implementation reviews and withhold the creative extensions until the existing editor is reliable.

## What changed the recommendation

Two separate Godot processes used the same disposable profile. One applied solid `#327DE8FF` to the first registered region, changed the draft name and waited for the real 750 ms debounce. It did this first without a save and then in an independent case with a named original. The other process opened each editor on Jensen, inspected the recovery dialog, and invoked Restore when enabled. This checks actual restart and the restoration handler. It does not simulate a power cut or human input.

| Build | Unmodified source, new and edited | Overlay dispatch alone | Dispatch and selection guard |
| --- | --- | --- | --- |
| Jensen | Both restored | Both restored | Both restored |
| Electric 6S | Records exist, incompatible, Restore disabled | Both restored | Both restored |
| MoonRunner X99 | Records exist, incompatible, Restore disabled | Both restored with one engine error each | Both restored without those errors |
| RC blimp | Both records absent | Both absent | Both absent |

**Why a green assertion was insufficient.** [DraftStore](../../../../app/workshop/draft_store.gd) checks every current companion through the base registry. [The first experiment](../../../../research/aircraft-editor/AE-00-R3/overlay-preflight.patch) used the existing closed overlay list and verified model hash. The UI then showed the correct paint, but [restore_editor_state](../../../../app/ui/workshop_customization.gd) attempted to select item zero on an empty smoke palette during preflight. The checker caught two `OptionButton` bounds errors on MoonRunner. The [second experiment](../../../../research/aircraft-editor/AE-00-R3/restore-selection.patch) handles the empty selection and repopulates options for a valid outlet before restoring its step. Reject the first patch on its own.

**Limits.** These are research patches against exact source files. Neither patch is enabled in the application. The second still requires pending-color, cross-outlet, invalid-step, changed-proof, full-fleet and package tests. Check selector validity before mutating the live panel. Keep the separate preflight panel as a guard. The combined experiment leaves blimp recovery, master-slider behavior and downgrade protection open. It also leaves the independent Electric 6S smoke preview and flight paths unchanged.

### What the probes actually measured

- The [original journey diagnostic](../AE-00-R2/README.md) again recorded 95 assertions, 84 passes and 11 failures, zero engine errors and two native fallback warnings. This preserves the original failure list. Two checks express proposed smoke behavior. A non-null flight is preliminary evidence only. Require an installed candidate, advancing accepted ticks and a successful return for release.
- The [restart and version probe](../../../../research/aircraft-editor/AE-00-R3/restart_and_versions.gd) made 12 seed assertions. They check setup, save and timer delivery. The separate inspection made 30 assertions, including eight restore outcomes and eight named-state controls. The baseline missed eight assertions, the overlay experiment four plus two engine errors, and the combined experiment four with zero engine errors. **All three inspection runs return a failure status.** Several assertions exercise the same cause. The two probes overlap and their counts cannot be added as unique defects.
- Restoration checks the selected base, first region and color, name, detached ID and revision, dirty state and completion of review. The named-state controls check the library count and, when applicable, original name and revision. Full arbitrary buffer, all-region, all-revision and package equivalence remain F1 work.
- **Evaluator transition.** Save a generic Jensen and add elevator multiplier 1.10. The real editor signal still carries its saved compiler. [Trial.freeze](../../../../app/workshop/trial.gd) correctly refuses the incompatible version. An experimental detached payload with current compiler, no ancestor and empty display baseline freezes as Unsaved. Save a copy produces its own revision and freezes as Saved. Starting at 1.05 and changing to 1.10 keeps the surface evaluator and freezes as Modified. The original manifest and revision 1 hashes match before and after both tests. This proves a payload option for F4. It does not implement the proposed retry button or prove a start.
- **Edit conflict.** After an invalid elevator field emitted `text_changed`, a global slider gesture changed the text to `1.2` and made the editor valid. [The setter](../../../../app/ui/workshop.gd) clears both invalid and pending child fields. The intended master reset of accepted overrides is already tested. Guard only the unresolved values. This test drives control signals directly. Device event ordering remains open.
- **Downgrade hazard.** In a new synthetic directory the probe copied a real v1 record as backup and changed only the primary envelope version to an unknown version. The old reader selected the backup. Discard with the selected digest removed the unreviewed primary. No v2 blimp writer ships today. This is a demonstrated migration hazard if a future writer reuses that directory. A true old → new → old → new package test is still required.
- **Smoke policy.** The v4 validator accepted four Jensen show entries and a disabled source. Enabling the fifth failed. This corrects a stale three-show limit carried over from v1. See [versioned smoke behavior](../../../SMOKE.md). This check covers validation, not rendered output.

[Named observations](observations.txt) preserve the diagnostic results without paths or local IDs. [Run ledger](checks.csv) separates the unmodified checkout and both experimental copies. Each checked-runner row retains the script, mode, verdict, exit, error and warning counts and log SHA-256. The hash identifies that run. Rerun by case and compare individual outcomes because path and startup diagnostics can differ.

## Review decisions

The review challenged the complete proposal. The following decisions reflect the verified scope. “Source risk” means there is a plausible failure path and the release test is still required.

| Concern and evidence | Decision and next proof |
| --- | --- |
| 1 · Downgrade, synthetic reproduction. [Draft selection and discard](../../../../app/workshop/draft_store.gd) | Keep the blimp writer outside the legacy recovery directory. Disabling it must preserve new records. F3 |
| 2 · Structural validity vs current availability. [Stored profiles](../../../../app/workshop/presentation.gd) and [manifest backups](../../../../app/workshop/store.gd) | Unify provider selection only. A readable future primary cannot silently fall through to an older compatible backup. F1 |
| 3 · Nested Quit, source risk. [Workshop](../../../../app/ui/workshop.gd) closes Creator before later [AppRoot](../../../../app/app_root.gd) decisions | Count editor dirtiness independently. Defer disposal and backup cleanup through the final recorder and statistics decisions. No confirmed permanent loss. F6 |
| 4 · Trial readiness. [Qualification](../../../../app/workshop/start_qualification.gd) runs a real reference reset before checking elapsed time | Never qualify per gesture. Instrument acknowledgement, startup and rejection separately. Preserve the previous world until commit. F4/P6 |
| 5 · Pending text, reproduced | Resolve conflicting fields before coalescing. Preserve accepted master reset and Undo. F7/P2 |
| 6 · Earlier proof was narrower than the player journey | Retain the original report. Add independent process boundaries and receipts. Installed-state, rendered and device checks remain open. F1–F4 |
| 7 · Performance gates. [Menu protocol](../../../plans/menu-performance.md) requires stronger pairing | Use five fresh and five warm comparisons, absolute input latency, first correct image and observer-off controls. Measure before promoting C++ or workers. P1–P6 |
| 8 · Thumbnail latency and identity, source risk. [Selection](../../../../app/ui/workshop.gd) loads before [thumbnail cache lookup](../../../../app/ui/workshop_thumbnail.gd) | Debounce before load and freeze. Recheck revision and proof before publishing matched text and pixels. P5 |
| 9 · Smoke limits and [discontinuity reset](../../../../app/render/smoke/profile_smoke.gd) | Separate schedule, frame sample and retained particle history. Defer arbitrary seeking. F8/C3–C4 |
| 10 · [Whole-policy transfer](../../../../app/workshop/profile_transfer.gd) and [stock-scale comparison](../../../../app/ui/workshop_preview.gd) | Review exact source and destination. Separate applied from fitted. Start with named regions and a same-scale toggle. Picking remains conditional. F5/C1–C2 |
| 11 · Saved A, changed B. [Compiler selection](../../../../app/workshop/compiler.gd), reproduced | Preserve pin refusal. Make detached retry explicit. Start with a static comparison and observed pass under one evaluator. F4/C5 |
| 12 · Mixed release gates and vehicle routes. [Home](../../../../app/ui/home.gd) and [AE-09f](../../../plans/aircraft-editor.md#597-interface-delivery-and-verification) | Separate personal play from the 54-cell qualification matrix, retain both human thresholds, use the actual vehicle route and qualify one family at a time. C6–C7 |

**Current main.** The review integrated 44 commits after the prior base without overlapping the nine original Workshop files. They include controller startup changes, manual approach restrictions, native packet work and additional [Workshop measurements](../../menu-investigations/2026-12-12-menu-performance/README.md). Keep the recorded Linux and Windows same-size Creator return results as regression controls only. A headless run here supplies no new GPU performance measurement.

## Reproduction

Linux x86-64, Godot `4.8.beta2.official.cafc17a19`, headless, Dummy audio. The local host had no configured test pool. Use the [checked runner and host rules](../../../tools/shared.md#one-godot-script). Begin at the branch root with full aircraft authoring inputs including `assets/aircraft` and the pinned engine. Preserve a clean checkout. The following commands use a fresh disposable directory per invocation and keep the logs for inspection.

```bash
set -eu
engine="$(app/get-godot.sh)"
root="$PWD"
tools="$root/research/aircraft-editor/AE-00-R3"
probe="$tools/restart_and_versions.gd"
scratch="$(mktemp -d)"
python3 tools/godot/run_checked.py --timeout 1200 -- "$engine" --headless --path app --audio-driver Dummy --import
check_arm() {
  local arm="$1" project="$2" mode code
  export XDG_DATA_HOME="$(mktemp -d)"
  export OPENRC_R3_TOKEN="$(python3 -c 'import secrets; print(secrets.token_hex(16))')"
  for mode in seed inspect; do
    code=0
    python3 tools/godot/run_checked.py --out-dir "$scratch/$arm-$mode" --timeout 185 \
      --require-text "AE-00-R3 $mode checks=" -- "$engine" --headless --path "$project" \
      --audio-driver Dummy --script "$probe" -- "$mode" || code=$?
    printf '%s %s exit=%s\n' "$arm" "$mode" "$code"
    if [ "$mode" = seed ] && [ "$code" != 0 ]; then return "$code"; fi
  done
}
check_arm baseline "$root/app"
mkdir "$scratch/copy"
cp -a "$root/app" "$root/assets" "$scratch/copy/"
(
  cd "$scratch/copy"
  echo '301af2394084de6860eaf891adf6204fece59ea6e41173ff0905eec334939d3a  app/workshop/draft_store.gd' | sha256sum -c -
  patch -p1 -F0 < "$tools/overlay-preflight.patch"
)
check_arm overlay "$scratch/copy/app"
(
  cd "$scratch/copy"
  echo '92bdfd075227cbf549db7e07e96c52143b199f40b736bd42de7398e775d1b05d  app/ui/workshop_customization.gd' | sha256sum -c -
  patch -p1 -F0 < "$tools/restore-selection.patch"
)
check_arm combined "$scratch/copy/app"
printf 'Inspect each report and engine log under %s\n' "$scratch"
```

The loop continues after a red inspection to collect all three outcomes. Its own exit is not a test verdict. Check `ok`, `complete`, per-case results and error counts in each child report. Missing markers, unrelated errors and timeouts are inconclusive. Do not add deliberately red diagnostics to default CI. Move individual fixed cases to their owning suites.

For existing suites use `python3 tools/godot/run_checked.py --timeout 240 -- "$engine" --headless --path "$project" --audio-driver Dummy --script "res://tests/$script"` with the corresponding arm and a fresh absolute `XDG_DATA_HOME` per run. For the baseline journey script use the [R2 recipe](../AE-00-R2/README.md#reproduction) with a 230-second timeout.

**Companion checks.** All 20 existing Godot suites selected for this review passed on the integrated baseline. They overlap the earlier 60 and are reported separately. All three generation checks passed in the checkout with authoring sources. The customization suite passed 18 tests, descriptor checkout passed 8 and `python3 research/native-kernel/test_verification.py` passed 37 checks of verification logic. Passing this Python suite does not install a native library. The existing Workshop starts suite passed 471 checks across 22 frozen variants. The combined experimental copy passed the MoonRunner overlay (55), draft (108), recovery UI (75) and smoke control (31) assertions. They leave the four red diagnostic cases above open.

**Verification limits.** Some first attempts lacked the authoring tree in a sparse checkout. The generator and fixture errors cleared when the actual files were present. A preliminary harness used spaces in two test directory names rejected by the store. The final probe uses safe names. No storage or validation rule was relaxed. Only the final stable fixtures count. The native stage was unavailable here. The installed compiler was GCC 14.2 versus the [locked 13.3 toolchain](../../../../research/native-kernel/toolchain-lock.json). Native installation, performance, package downgrade, device, visual and pilot sign-off remain open.
