# Current-main component performance evidence

The independent component reader in `research/performance/review_native_followup.py` now recognizes the experiment using three shaders from main `d57e8b44cd7a8179788e84397de333a93c9ceab6` against their candidate versions. Both arms keep the other twelve reviewed candidate shader changes. The A arm is assembled on the candidate runtime rather than a whole checkout of main. Use “three-shader ablation on the candidate runtime” as the index comparison label. Each block's receipt now identifies the material resource path and its shader file digest as read by the native process. This identifies the bound source file. It does not hash compiled GPU machine instructions.

The independent allowlist has fifteen literal paths. Additional checks compare the Git diff, the recorded 15/3/12 rosters, the top-level and summary plans, block observations, fixed viewport, driver and environment settings, and native fixture SHA-256 `40f09fbfba5ca814f3a41b513e8705b1e9c87ad55564e5a349e755764f252581`. The full runtime manifest's file set and SHA-256 values are checked against the named Git tree. The reader asks Git to materialize each blob using the candidate's attributes and Linux checkout EOL semantics, covering binary assets, nested attributes, and explicit CRLF files. It can run from a sparse checkout if all requested objects are available. Python 3.11+ and a Git build supporting `--attr-source` are required for this path.

## Verification

- The actual frozen native fixture digest matches the reader constant.
- Both original→final and width-only→final historical OpenGL rain archives reproduced the previously stored review JSON byte for byte. Their review digests are `89fafd3e7892a47d8e94dfe535fcf04457bdb44b83383b7f2ad575f4d6969502` and `466b06fe2d193ccae82cddf23715e4d198a35a2981c73ff46fd4a2b6789bb42e`.
- All 7,858 files in the real hosted `db992f9da` candidate-runtime manifest matched the filtered Git blob bytes. The archive's manifest digest was `48286b240b2afc0592dd5faaeeba4ed0109f29ea37b2b7e7bb1342166532e08b`, and independent local verification took 136.2 seconds with lazy fetching disabled. A corruption of the first digest and an omitted runtime roster were rejected.
- Injected duplicates/changes in the raw 15-, three- and twelve-path lists, launch order, worker thread limit, or frozen component fixture were rejected. A comparison with thirteen runtime changes was rejected. The correct baseline/candidate shader digests passed all four simulated capture records, and swapping them failed for all four. This last check used existing measurement records with the newly required field supplied for the parser test.
- The historical summarizer was copied byte-identically from the earlier research workspace, SHA-256 `d308291b9425aed49e37a9f0ebf4efb5c8569508f90d83ffe0d442df0d57b141`. Eleven currently cached review records produced 44 per-launch rows in memory. The summarizer consumes verified records and inherits comparison labels from its index.
- The source reader parsed and passed whitespace checks. Verification ran without launching a simulator. The working tree changes await the lead’s publication.

## Replay commands

From a checkout containing the measured candidate Git object, the named baseline, the applicable reader, and the objects under `app/` and `assets/`, provide the exact artifact and candidate full SHA. Use the audit graphics Python environment for the reader. Its Python environment must include Pillow and NumPy.

```sh
GIT_NO_LAZY_FETCH=1 "$audit_python" research/performance/review_native_followup.py \
  "$artifact_zip" "$candidate_sha" "$new_review_json"
python3 research/performance/summarize_native_followup.py "$review_index" "$new_tables_directory"
```

The earlier recovery verified 16 original GitHub ZIP digests, 735 original members and 258 PNG references, which resolved to 46 unique PNG files. Three incomplete artifacts remain excluded. Thirteen complete historical comparisons contain 52 launches and 26 within-job pairs. The earlier raw bundle on root tmpfs was lost in the host reset. Its source archives and GitHub identities are described in `recovered-performance.md`. This source-tool update did not recreate or publish the historical bundle. Native measurements from the current-main experiment require its real completed raw archives.
