# GOD TEST audit reproducers

These dated Python probes retain the inputs and controls behind the
[6 December code audit](../../docs/research/god-test/2026-12-06-code-audit.md) and
[7 December deeper audit](../../docs/research/god-test/2026-12-07-deep-code-audit.md).
They are research inputs, separate from the production
[GOD TEST commands](../../tools/godtest/README.md).

| Collection | Reproduction and retained results |
|---|---|
| [2026-12-06](2026-12-06/) | [Original evidence guide](../../docs/research/god-test/2026-12-06-evidence/README.md): phase/result integrity, runner boundaries and CLI workflow contracts. |
| [2026-12-07](2026-12-07/) | [Deeper evidence guide](../../docs/research/god-test/2026-12-07-evidence/README.md): process handoff, cancellation, suite/snapshot/identity admission, log coverage and audio analysis. |

Use a checkout of the reviewed source and the commands in the selected evidence
guide. All retained probes use temporary synthetic fixtures and mocked process or
bridge boundaries; they do not launch Godot or qualify real devices. Their purpose
is to reproduce recorded defects with valid controls. Exit zero is not evidence of
a production repair; read the structured verdicts and each guide's limits.

The [hardening plan](../../docs/plans/god-test-hardening.md) owns remediation and
acceptance. The [functional expansion plan](../../docs/plans/god-test-expansion.md)
and [scenario catalog](../../docs/plans/god-test-scenario-catalog.json) describe
proposed settings, display, audio and developer/agent workflows, not executable
current manifests.

## Scratch setup

Run from a temporary shell and select scratch before the evidence-guide commands.
The scripts that accept `--work-dir` create disposable children there; the older
probes and audio fixture use Python's temporary-directory environment. Configure
both so all fixtures use the selected volume. The scripts remove their own
temporary children; remove the empty scratch parent after use.

On Linux/macOS, in a POSIX shell:

```sh
export OPENRC_AUDIT_SCRATCH="$(mktemp -d "${TMPDIR:-/tmp}/openrc-godtest-audit.XXXXXX")"
export TMPDIR="$OPENRC_AUDIT_SCRATCH"
```

On the owner's Windows workstation, use F: (or mounted U:, with D: as fallback),
following the [scratch rule](../../docs/TOOLS.md#scratch-and-caches). In PowerShell:

```powershell
$auditScratch = Join-Path 'F:\openrc-scratch' ('godtest-audit-' + [guid]::NewGuid().ToString('N'))
New-Item -ItemType Directory -Path $auditScratch | Out-Null
$env:OPENRC_AUDIT_SCRATCH = $auditScratch
$env:TMP = $auditScratch
$env:TEMP = $auditScratch
$env:TMPDIR = $auditScratch
```

The evidence guides show POSIX command syntax. In PowerShell, use the installed
Python 3.12 command and `--work-dir "$env:OPENRC_AUDIT_SCRATCH"` where requested.
The repository path may stay on C:; scratch, temporary capture files and generated
fixture copies must use the selected scratch volume.
