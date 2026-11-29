# Water checkpoint test follows current audio ownership

The old water-checkpoint assertion expects the legacy lake player to report a paused playback. Main deliberately stops that player after configuring the current field soundscape, introduced in [d8f2b37d](https://github.com/bultodepapas/OpenRCsimulator/commit/d8f2b37dbf380bd2d64735ff0d40dd8ba0a78656). The pinned engine returns a false pause flag when no playback exists. The old assertion therefore fails while the retired player behaves as intended. [Original unit-7 failure](https://github.com/bultodepapas/OpenRCsimulator/actions/runs/46233525914/job/141255643597) · [Pinned playback implementation](https://github.com/godotengine/godot/blob/cafc17a192acf67903910a68aeb3c076c0907a4b/scene/audio/audio_stream_player_internal.cpp)

The test retains its 16 checks. It verifies the actual field soundscape's shoreline anchor and Environment bus, and requires the retired loop to have neither a pending play request nor an allocated playback during hold and release. The original water-effect elapsed-time freeze, subsequent progression and duplicate-splash checks remain. The test does not restart the old audio loop or change any runtime audio or water behavior.

Hold and release have distinct contracts: the effect follows the set of user holds, while flight audio follows simulation pause. Releasing a hold does not itself resume the simulation. This correction therefore does not claim that an audible shoreline recording resumes immediately after release.

## Pinned native-engine validation

[Run 46243311128, job 141284755443](https://github.com/bultodepapas/OpenRCsimulator/actions/runs/46243311128/job/141284755443) tested exact commit `129e9e0ccc13e605ae8d9ef413dda0d719d43227`, based on main `9b6f00d0`. Its only application change is the corrected test, SHA-256 `eb41f061437a12ac7269b271ae7af6afc3307d14b75a4b3c647d5eb171528bef`. The pinned Linux engine is `4.8.beta2.official.cafc17a19`, executable SHA-256 `34d0599a1f17acc76583610969878065d1b1701615af77271e32201351b9c564`.

| Checked invocation | Result |
| --- | --- |
| Project import | Natural exit 0; no errors; eight existing OBJ ambient-material warnings |
| `test_water_checkpoint.gd` | 16 checks, zero failures; natural exit 0; no errors |
| `test_field_site_audio.gd` | Actual recorded-voice pause checks passed; natural exit 0; no errors or warnings |
| `test_field_audio_flight.gd` | Field ambience ownership and all 129 recordings verified; natural exit 0; no errors |

The two flight fixtures explicitly used the GDScript reference physics backend because the optional native stage library was absent; each retained its corresponding warning. This validates the changed test and its audio consumers in the native engine, not installed-kernel physics, audible output, FPS or full CI.

The [original artifact](water-checkpoint-2026-11-29.zip) retains all four checked reports, complete engine logs, source hashes and JUnit output. GitHub artifact `15303272770` is 26,340 bytes, SHA-256 `8b5abb1b736afe00b768f951f16312bb6afc4d58d829cd98ff3839dd3bcf8e96`. The workflow checks the approved test digest before import and the tracked/untracked source state afterward. Full integrated CI remains a separate gate.
