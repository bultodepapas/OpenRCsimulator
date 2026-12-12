# Desktop delivery experiments

**DT-09 / DT-UPD-01 · 12 December 2026** · [Installation results](../../../docs/research/desktop-delivery-investigations/DT-UPD-01/installation.md) · [Update results](../../../docs/research/desktop-delivery-investigations/DT-UPD-01/updates.md) · [Plan](../../../docs/plans/desktop-installation/plan.md)

These are offline diagnostics with synthetic packages, a simulated website and disposable Linux directories. No game, signing key or native installer is included. They make no GitHub changes or network requests. Run only on a trusted checkout. The release probes import code from the selected source tree.

## Reproduce the baseline

Run from the repository root. The recorded results use the implementation at [e6e15d3](https://github.com/bultodepapas/OpenRCsimulator/tree/e6e15d3726db167c92e6148bd1af7262a11efedd). For later comparisons, preserve these scripts separately and pass the path to a trusted checkout of that revision in place of `.` for the first two probes. The old commit lacks these new scripts.

~~~sh
lab=research/github-updates/desktop-delivery
python3 -B "$lab/check_delivery.py" .
node "$lab/check_links.cjs" .
/usr/bin/python3 -B "$lab/check_xdg.py"
~~~

Use Python 3.11 or newer and Node.js with built-ins. The independent Linux menu experiment needs Python with PyGObject and Gio, `desktop-file-validate`, `/usr/bin/env` and an executable temporary filesystem. On some systems the default `/tmp` is mounted noexec. Select a private executable scratch location via `TMPDIR`. No display or physical radio is required.

| Experiment | Scope and expected observation |
| --- | --- |
| [Release checks](check_delivery.py) | Uses [v0.5.3 asset metadata](v053-assets.json) with a synthetic body. Adds one extra file at a time and checks the existing publisher and synthetic package fixtures. No public archive was downloaded or rehashed. |
| [Link dispatch](check_links.cjs) | Executes the website's existing dispatcher against an in-memory DOM. The pinned baseline includes an unwanted ZIP redirect when `kind=setup`. Change expectations when setup routing ships. |
| [XDG launch](check_xdg.py) | Isolates each HOME and XDG data root in a fresh process. A tiny script writes a label. The experiment selects A, B and A, refuses altered B, launches A again, removes the disposable copy and checks two sentinels. On GIO 2.84.4, a literal percent passed validation but failed direct GIO lookup. A different GIO version may pass. Two `env` cases test an alternative without a shell in the desktop entry. |

[Recorded baseline](observations.txt) includes software versions and the regression summaries. [Published release](https://github.com/bultodepapas/OpenRCsimulator/releases/tag/v0.5.3) · [Release metadata source](https://api.github.com/repos/bultodepapas/OpenRCsimulator/releases/tags/v0.5.3).

## Linux interruption experiment

[Source](check_cutover.py) · [Expected transcript](cutover.txt). Requires Linux, a libc with `renameat2` and a local filesystem supporting directory exchange. Missing support is a failed precondition. Use test storage only. To compare two volumes, run the following command once per temporary root.

~~~sh
lab=research/github-updates/desktop-delivery
python3 -B "$lab/check_cutover.py"
~~~

To repeat the recorded comparison, set `TMPDIR` to an existing writable directory on the desired volume and run from the project root. The output file and all generated fixture trees are temporary.

~~~sh
set -eu
lab=research/github-updates/desktop-delivery
scratch=$(mktemp -d)
trap 'rm -f "$scratch/run.txt" && rmdir "$scratch"' EXIT
findmnt -T "$scratch" -n -o FSTYPE
for trial in $(seq 1 10); do
  TMPDIR="$scratch" python3 -B "$lab/check_cutover.py" > "$scratch/run.txt"
  cmp "$lab/cutover.txt" "$scratch/run.txt"
done
~~~

Each run deliberately interrupts a child between two renames as a control. The child also stops at five boundaries for each of two alternative switches. The parent verifies a coherent target and selects the expected version twice. It simulates a trusted independent recovery process with a known transaction. Real power loss, storage write reordering, concurrent writers, native executable identity, actual Home, a real game profile and signed updates are outside scope.

## Notice and handoff review

[Second review and results](../../../docs/research/desktop-delivery-investigations/DT-UPD-01/notice-handoff.md) · [Proposed acceptance cases](../../../docs/plans/desktop-installation/notice-and-handoff.md#acceptance-cases)

Run from a trusted Linux checkout with the [pinned Godot engine and imported project](../../../docs/tools/shared.md). Use a fresh data root for each checked run. The game suites and the new locked-preferences case use a loopback HTTP fixture. [The notice diagnostic](notice_baseline.gd) calls the checker directly with synthetic responses and intercepts browser requests. A successful diagnostic reproduces existing behavior, including known defects. [The pack probe](check_pck_tail.py) uses a synthetic embedded pack, with no signing tool.

~~~sh
set -eu
lab=research/github-updates/desktop-delivery
engine="$(app/get-godot.sh)"
logs="$(mktemp -d)"
echo "$logs"
for script in res://tests/test_update_check.gd res://tests/test_ui_update_notice.gd "$PWD/$lab/notice_baseline.gd"
do
  XDG_DATA_HOME="$(mktemp -d "$logs/profile-XXXXXX")" python3 tools/godot/run_checked.py \
    --out-dir "$logs" --timeout 215 -- "$engine" --headless --path app --audio-driver Dummy --script "$script"
done
python3 -B "$lab/check_pck_tail.py" .
node "$lab/check_links.cjs" .
node "$lab/check_links.cjs" . --handoff
python3 -B -m unittest tools.release.test_manifest tools.release.test_publish \
    tools.release.test_macos_reference_receipt tools.telemetry.test_release_gate
node --test site/test_downloads.cjs
python3 -B -m unittest discover -s research/github-updates -p 'test_*.py'
~~~

The archived [first review transcript](observations.txt) predates the additional route cases. The expanded dispatch diagnostic tests the current script against both old and proposed query strings. An old script should remain inert for an installer-only selector.

## Existing regression suites

The recorded baseline uses six release modules, the website dispatcher and the [earlier offline comparison](../README.md#run-the-isolated-checks). Run on Linux with Git, zip, readelf and the Python dependency pinned in [requirements.txt](../requirements.txt). The release tests use temporary fixtures and a simulated publisher.

~~~sh
python3 -B -m unittest tools.release.test_elf_audit tools.release.test_legal_manifest \
    tools.release.test_legal_notices tools.release.test_macos_reference_receipt \
    tools.release.test_manifest tools.release.test_publish
node --test site/test_downloads.cjs
python3 -B -m unittest discover -s research/github-updates -p 'test_*.py'
~~~

## Independent review controls

[Review and interpretation](../../../docs/research/desktop-delivery-investigations/DT-UPD-01/adversarial-review.md) · [Python controls](check_review.py) · [Website controls](check_links.cjs) · [Expected transcript](review-observations.txt)

The inspected revision is [3c42d69](https://github.com/bultodepapas/OpenRCsimulator/tree/3c42d699145f96e882e65809dbeb896449ad66ca). Run from this revised checkout, which adds the controls alongside the same implementation. Use the Linux interruption prerequisites above, a readable procfs, Git, Node and an executable temporary volume. Python starts a temporary copy of `/usr/bin/sleep`. The publication case uses the repository's local Git fixture with a mocked GitHub command runner.

~~~sh
set -eu
lab=research/github-updates/desktop-delivery
scratch=$(mktemp -d)
trap 'rm -f "$scratch/result.txt" && rmdir "$scratch"' EXIT
findmnt -T "$scratch" -n -o FSTYPE
{
  TMPDIR="$scratch" python3 -B "$lab/check_review.py"
  node "$lab/check_links.cjs" . --review
} > "$scratch/result.txt"
diff -u "$lab/review-observations.txt" "$scratch/result.txt"
~~~

Repeat with `TMPDIR` on each volume. A `CONTROL` line records an expected counterexample or discriminating observation on the reviewed inputs. The `MODEL` line illustrates a recovery strategy with a simulated abandoned temporary entry. Matching results on ext4 and tmpfs establish reproducibility within this scope. If the implementation changes and rejects a former counterexample, reassess the finding before changing the expectation.
