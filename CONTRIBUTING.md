# Contributing to OpenRC Simulator

Start with a small, reproducible improvement. The simulator lives in `app/`; `prototypes/stage0/three/` is frozen. Start at the [master documentation index](docs/README.md) for the relevant subject, then follow [developer setup](docs/TOOLS.md#developer-setup) and [repository rules](AGENTS.md).

## Help as a pilot

Use a [published test build](https://github.com/bultodepapas/OpenRCsimulator/releases) and include its version, aircraft, operating system and controller when [opening an issue](https://github.com/bultodepapas/OpenRCsimulator/issues/new/choose).

For handling feedback, describe the maneuver, speed if known, stick input, expected response and actual response. Identify the real RC aircraft used for comparison. Record a fixed-wing [flight log with F10 and maneuver markers with F11](docs/FLIGHT-LOGGING.md#quick-start), or a diagnostic CSV trace with **T**. For visibility feedback, include a screenshot, resolution and auto-zoom (**Z**) state. The [player guide](docs/FIRST-LAUNCH.md) explains frame-time reports.

## Make a change

1. Check the [roadmap](ROADMAP.md) and the linked plan for your topic. Open an issue before investing in a large change.
2. Keep the change focused, on `main` or a branch. Preserve other people's work in progress and stage only your files.
3. Test what the change can affect, following the [verification scope](docs/tools/shared.md#verification-scope). Narrow edits do not need the full local suite; CI runs it.
4. In the commit or pull request, explain the problem, the new behavior and how you checked it. Add the plan step if there is one, and list pending checks such as a real radio, GPU or operating system.
5. Resolve failed required CI jobs before calling the change verified. Changes to paths, ignore rules or generated files also need a check from a fresh clone.

If you learned something that could catch the next person, add it to [Learnings](docs/LEARNINGS.md#keeping-this-useful).

## Preserve the simulation contract

The [simulation boundaries](AGENTS.md#simulation-and-verification) apply to every contribution: float64 state, a fixed 240 Hz clock, one `VehicleModel` per session, validated aircraft data with units and sources, and generated files changed only through their generators. The [architecture guide](docs/STACK.md#boundaries-and-data-flow) explains the design, and the [track registry](docs/TRACKS.md) shows who owns each area.

## Assets and research

Keep dated evidence and primary sources in `docs/research/`, and experiments, generators and measurement reducers in `research/`. Pin dependency versions. Reuse suitable free assets with redistribution rights; include their license, provenance and processing steps. Keep reference scans with unclear redistribution rights out of commits.

Before adding a third-party asset or expanding its distribution, complete its [permission and release record](docs/AIRCRAFT-LICENSING.md#permission-request-and-release-record). For a partner model, agree the [public-source or optional-pack route](docs/AIRCRAFT-LICENSING.md#partner-delivery-routes) before committing supplied files.

Code and covered technical documentation use MIT, subject to component-specific terms. Artwork is a separate contribution: follow [the licensing scope](LICENSING.md), [asset register](ASSET-LICENSES.md) and [identity policy](TRADEMARKS.md). For new reserved work, complete [the asset permission record](docs/ASSET-PERMISSION.md) with the actual rights holder before publishing it. A DCO, credit, submission or delivery alone does not provide the missing asset grant.

Creators can retain ownership and grant the identified operator nonexclusive official-release rights. Decide editable source, GitHub hosting/forks, free or paid builds, optimization, kits, skins and media separately. Do not upload source-private files to a public commit, issue, attachment or LFS object. Preserve existing open licenses and earlier grants. Submitted skins are reviewed; inclusion is not automatic and needs the relevant permission.

For a private permission request, contact [the maintainer](mailto:bultodepapas@gmail.com) with an asset identifier and the proposed scope. Do not attach a private delivery until its supply route has been agreed. Publish only the authorized scope summary and credit.

For a new landscape, follow the [landscape contributor guide](docs/LANDSCAPES.md). Green paradise demonstrates the folder, field data and adapter interface; add one explicit registry entry, keep Club field available, and verify loading, switching, lighting and exported resources.

## Documentation

Write in English and update the page that already owns the subject. The [documentation index](docs/README.md) finds it, and [documentation maintenance](docs/DOCUMENTATION.md) covers writing, evidence and link checks.

## Releases

`app/export.sh` builds Windows, Linux and macOS packages, runs a trimmed-flight smoke test on the exported Linux binary, and checks packaged resources and metadata. CI exports on `main`, `v*` tags and manual dispatch; only `v*` tags publish releases. Numeric `vX.Y.Z` tags publish stable releases; suffixed tags such as `vX.Y.Z-rc.N` publish prereleases using `docs/releases/<tag>.md`. Release tags identify the tested code and must stay fixed. See [release commands and sequence](docs/TOOLS.md#release-sequence).
