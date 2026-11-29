# AI flight companions

## Current admission

**Current source pins match the renewed qualification.** Main `3ff0f0837` includes the November 28 renewal for the two previously changed behavior files. The [source comparison and qualification records](research/ai-companions/README.md#source-admission) distinguish matching current inputs from the bounded headless production probe. Aircraft, field, backend and session admission still apply; rendered journeys, audio, long-duration use and packages retain their own gates.

## Use

Follow these steps on a source-matched build that passes admission.

1. Choose **Club field** and a fixed-wing player aircraft on Home.
2. Open **More flight details → Flight companions**, enable companions,
   choose **1–3**, and Apply.
   Start with one; additional aircraft substantially increase CPU cost.
3. Fly. The companions launch airborne in separated circuits north of the runway.
4. **Pause → Session options → Flight companions** shows the current population.
   Apply flight-setting changes, then **Restart flight** to rebuild the roster.
   Status distinguishes flying aircraft, the admitted launch configuration and
   pending changes. A seed-only change also waits for restart. Remove preserves
   the requested settings and does not itself mark them as a changed admission.
   Sound and label settings apply immediately. Changes made here stay with this
   flight unless **Save these settings as the default** is selected.
5. **Remove companions now** immediately clears their sessions, models and audio.
   Restart brings back the configured roster. To keep them off, disable and Apply.
   Restoring a player checkpoint keeps the roster removed; only a new start or
   explicit restart rebuilds it. Pending weather/shaft selection also waits for
   its physical reset. Focus loss and explicit pause survive deferred completion.
   The status updates without replacing unapplied settings. If Remove had focus,
   focus moves to Cancel. Cancel discards the dialog draft.

Home and Pause Help include these controls and their current limits in English
and Spanish.

Off is the default. Each companion uses the bundled Jensen Das Ugly Stik 60,
an experienced circuit controller, independent full aircraft dynamics, and a
bounded spatial engine voice. There are no duplicate cameras or field soundscapes.
Player aircraft selection does not change the AI aircraft.

**Companion engine volume** controls only companion voices; zero mutes them.
**Show companion labels** is Off by default. When enabled, the labels follow the
actual aircraft, respect scene depth and the selected 50–1000 m camera-distance
limit, and disappear for stopped/crashed companions. These controls never select
a camera or change flight dynamics. Apply commits the draft; Cancel discards it.

The seed selects circuit phase/direction and turbulence seeds. Repeating a flight requires matching aircraft data, sources, weather and starting roster. The roster starts at tick zero. Holding or pausing the player clock also pauses companions.

## Current limits

| Setting or behavior | Scope on an admitted build |
| --- | --- |
| Field | Club field only; normal fixed-wing flights |
| Qualification | Exact aircraft, field, pilot/base, solver and declared behavior-manifest sources; 240 Hz and official Godot `4.8.beta2.official.cafc17a19` or the profile-declared `4.8.beta2.openrc_metalfx.unknown` on macOS arm64. Changed or unavailable required sources, engine builds and other tick rates refuse admission |
| Weather | Reference atmosphere and non-spatial weather; mean wind ≤1.5 m/s, gust ≤0.6 m/s, vertical gust magnitude ≤0.15 m/s, turbulence RMS ≤[0.15, 0.15, 0.08] m/s |
| Aircraft/activity/skill | Ugly Stik circuits, experienced pilots |
| Population | Experimental fixed roster of 1–3; higher counts refused |
| Presentation | Immediate engine volume/mute; optional depth-tested labels with a distance limit; English/Spanish controls |
| Avoidance | Wind-aware bank candidates with reaction/response allowance and maneuver hold/release. Horizontal avoidance retains a local-terrain altitude target floor; general containment/recovery remains unqualified |
| Aircraft contact | Disabled; overlapping airplanes do not exchange contact forces |
| Terrain/scenery | Launch checks the nominal circuit corridor against actual session terrain, lake and collision proxies; ordinary contact/crash checks remain active. Only the player changes shared scenery damage |
| Crash/fault fallback | That companion stops, its voice is silenced, and status identifies it; restart or Remove clears it |
| Logging/checkpoints | Optional fixed-roster diagnostic capture links per-aircraft logs; no fleet restore or decision replay. A player-only paired checkpoint cannot save/restore while companions remain |
| Technical routes | Scripted flight, trace/capture, Workshop, synthetic electric demos, experimental aircraft-data routes and Natural Random do not admit companions |

On an unsupported engine, Home keeps the saved preference and turns companions off for that flight. An explicit enabled CLI request fails. Exports need readable qualification sources. The circuit check covers the nominal route only. Avoidance and failures can carry an aircraft outside it, and the experimental count does not guarantee frame rate.

## Developer entry points

Direct launches ignore Home preferences. On an admitted build, request one companion with a fixed seed.

```powershell
.tools/Godot_v4.8-beta2_win64_console.exe --path app -- --quick-flight --companions=1 --companions-seed=20261020
```

`--companions=0` explicitly disables companions. Counts above 3, invalid seeds and
unsupported enabled configurations fail before the flight is accepted.

### Diagnostic capture

Add `--companions-record=<new absolute directory>` to a direct launch with
enabled companions. Quote the whole argument if the path contains spaces:

```powershell
.tools/Godot_v4.8-beta2_win64_console.exe --path app -- --quick-flight --companions=1 "--companions-record=F:/captures/companions-001"
```

The directory must not exist. The recorder starts at the common tick-zero
boundary, writes `manifest.json` and `player.orfl` plus `companion-<slot>.orfl`,
then writes `summary.json` when closed. **F11** marks every stream at the same
tick; **F10** closes the cohort. `FLEET REC` shows elapsed simulation time. Pause
adds no ticks. A normal stop, restart, reconfiguration, removal or flight exit
closes the current capture before sessions are replaced. Restart does not start
another recording or reuse the directory. The path is never saved in preferences.
`--flight-log` and `--companions-record` cannot be used together.

Capture stops automatically after 28,800 accepted ticks (120 simulated seconds).
It permits at most four streams, each using the existing 512 MiB file limit,
16 MiB packet limit and 240-row buffer. Manifest and summary are each limited to
256 KiB. This is an opt-in diagnostic using synchronous existing log writes and
close-time file hashing; recording latency and rendered performance remain
unqualified. Do not use a recording run as the uninstrumented performance baseline.

A writer error, crash, simulation fault, clock mismatch or emitted shared-scenery
damage change closes the cohort as incomplete. Runtime recording errors appear in
status/HUD and the console without stopping flight. An explicitly requested
capture that cannot start refuses the launch. An interrupted process can leave
files without a summary/footer; retain them as incomplete evidence.

The versioned manifest identifies the fixed roster, capture-local generation zero,
engine/build, admitted profiles, selected capture/admission source hashes and
common tick origin. These hashes do not identify the entire application. Exact
session checkpoints/RNG state remain in the `.orfl` headers. The summary records
file hashes, sizes and tick/row counts. Its `complete` flag describes capture
closure and common-clock alignment, not replay verification. Use the existing
[flight-log workflow](FLIGHT-LOGGING.md#export-inspect-and-replay) on **every**
stream to check its footer and exact replay. Capture assumes fixed world geometry;
direct geometry edits without a damage signal are unsupported and are not
detected each tick. It does not restore pilot integrators, replay AI decisions,
reconstruct shared-world events or establish exact fleet equivalence.

### Source and checks

See the [companion architecture](COMPANION-ARCHITECTURE.md) for the source pins, session-clearance checks, tick ownership, restart boundaries and implementation entry points. The [evidence index](research/ai-companions/README.md) links test groups, reproduction tools and measured workloads. The [implementation plan](plans/ai-flight-companions.md) owns proposed activities and acceptance gates.
