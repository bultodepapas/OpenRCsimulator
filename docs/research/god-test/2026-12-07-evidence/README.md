# Portable evidence — deeper GOD TEST audit

Read the [7 December audit](../2026-12-07-deep-code-audit.md) for findings GDT-16–29,
source identity, acceptance and limits. The [structured findings](findings.json)
distinguish reproduced Python boundaries from source-only paths.

## Reproduce from a checkout

Use Python 3.12 and the audio checker dependency declared in
[tools/audio/requirements.txt](../../../../tools/audio/requirements.txt).
The fixture imports come from this checkout. First follow the shared
[scratch setup](../../../../research/god-test/README.md#scratch-setup), including
the temporary-directory environment used by the audio fixture. From the repository
root, in a POSIX shell:

```sh
python3 -B research/god-test/2026-12-07/reproduce_runner_contracts.py --repo . --work-dir "$OPENRC_AUDIT_SCRATCH"
python3 -B research/god-test/2026-12-07/reproduce_cancellation.py --repo . --work-dir "$OPENRC_AUDIT_SCRATCH"
python3 -B research/god-test/2026-12-07/reproduce_agent_contracts.py --repo . --work-dir "$OPENRC_AUDIT_SCRATCH"
python3 -B research/god-test/2026-12-07/reproduce_audio_admission.py --repo .
```

Every probe emits JSON. Runner/cancellation/agent scripts use disposable temporary
subdirectories of the requested scratch parent; the audio fixture uses the standard
temporary-directory facility. No existing user profile is read or edited. These
scripts mock child/session/network boundaries and do not run Godot, a device or a
remote job. The audio analyze-only counterexample records an intercepted engine
invocation; it does not permit an actual engine start.

Exit zero means the baseline controls passed and the recorded defect behavior was
observed where asserted. These are research reproducers, not production tests that
assert fixed behavior. After a repair, replace the relevant defect expectation with
a focused check in the owning test suite. Inspect each emitted verdict as well as
the exit status. Some original probes print observations without asserting every
defect; their successful exit establishes completion, not that all defects remain.

## Outputs

| Output | Evidence |
|---|---|
| [runner-results.json](runner-results.json) | Suite roster, snapshot receipt, fixed-wing identity and launch-publication controls. |
| [cancellation-results.json](cancellation-results.json) | Actual campaign loop with mocked first-case readiness interruption. |
| [agent-results.json](agent-results.json) | Crawl pagination and per-command cursor gap; lower-priority budget/reserved-field observations. |
| [audio-results.json](audio-results.json) | Native-driver/peak metadata contradictions and analyze-only engine invocation. |
| [Original evidence rerun](original-evidence-rerun.json), [workflow rerun](original-workflow-rerun.json), [runner rerun](original-runner-rerun.json) | Fresh outputs from the three 6 December scripts; their original retained outputs stay unchanged in the earlier evidence directory. |
| [verification.json](verification.json) | 343 existing tests and all seven old/new reproduction commands. |
| [document-validation.json](document-validation.json) | Local links/anchors, JSON/catalog/finding counts, source paths, retained hashes, Python syntax and whitespace checks for the documentation branch. |

Historical absolute paths and fake driver/process identities in these JSON files are
fixture context, not real sessions or files to reopen. Synthetic fixtures may use
native-looking labels; they do not establish native execution. A full checkout is
the portable input; a sparse checkout must materialize the listed imports and their
tool dependencies. The [original audit evidence](../2026-12-06-evidence/README.md)
retains its own dates and source-bound outputs.
