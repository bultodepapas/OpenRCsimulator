# Independent rendering verification — 29 November 2026

Requested model/effort GPT-6.2 Astra ultra. No independently exposed effective-routing proof. The machine-readable ledger is the authoritative per-finding disposition. Its source verdicts concern the named files and snapshots.

## What the verifier independently checked

Compared the original audit baseline 71306784, audit a46dc92c, staged follow-up db992f9da, latest reviewed main d57e8b44 and combined branch 1d93f9075. At d57e8b44 all 13 original shader blobs still matched 71306784 and the three follow-up builders were unchanged. At 33d3947a3 app + assets differed from d57e8b44 only on the ten original shader files, whose bytes matched a46dc92c. New upstream 4.0.1 app metadata, camera rig, field and meadow, atmosphere, world and smoke mechanics require current-main qualification.

For historical evidence I read 13 complete original ZIPs directly, checked the raw digest, git source identities, identical matched camera and scene controls, natural exit, native PNG dimensions and four-sample MSAA, recomputed PNG repeat hashes, decoded all unique A/B originals and counted changed RGB pixels. Throughput used 30 positive wall intervals per launch (discard the first of 31), paired 2/1 and 3/4. Thus 52 processes, 26 pairs and 1,560 post-warm-up intervals. The first attempt's two baseline rotor guard failures and the repeat Forward+ lily cancellation do not qualify as four-process comparisons.

| Historical control | Independent native result | Paired throughput change |
|---|---|---|
| GL rotor | Three previously blank poses gained 48, 45, 48 pixels; face-on exact | +4.584%, +3.936% |
| FP rotor | Same poses gained 52, 55, 52 pixels; face-on exact | −5.426%, −2.263% |
| GL lily | Crest 284,002, trough 270,249, field 30,688 pixels changed; calm exact | Initial +1.424%, −0.199%; repeat −0.234%, +4.114% |
| FP lily | Crest 410,625, trough 355,767, field 33,592; calm exact | Initial −2.454%, −2.482% |
| GL final rain vs original | Medium volume 9,128, 12 m 55 pixels; near/off exact | +2.110%, +0.628% |
| FP final rain vs original | Medium volume 8,787, 12 m 54 pixels; near/off exact | +2.172%, +1.368% |
| GL final vs width-only rain | All four views exactly repeat across all four blocks | +3.920%, +3.067% |
| FP final vs width-only rain | Same exact control | +1.241%, −2.673% |

Original to width-only rain initial GL −0.010%, −1.780%; repeat GL −6.146%, −0.389%. Initial FP −1.181%, −6.091%; repeat FP +0.601%, +2.809%. Independent workers are separate observations. Source proofs cover instance uniform finite clipping, scaled plant height and quotient-rule projected angular speed. Independent arithmetic on the source parameters reproduces 240 lily cases (108 original failures; max error 4.97e−7 m), 48 rain-width cases (eight original failures; max error 5.02e−9 m), and 533 angular speeds (403 original failures, max relative error 5.20e−7). Transform-feedback return counts sum to 76,960 (47,872 positive + 29,088 zero). Qualifying the shaders on this historical measured fixture does not establish physical-device cost, target VRAM or whole-flight FPS.

## Candidate review

Accept all three db992f9da production shader bytes for the audit branch. Promote the two new color conversions only as experiments against historical accepted art. The three terrain fog guards implement an exact zero-lobe optimization on the supported finite inputs. They may remove source work, with physical performance open. Read the acceptance policy in the companion ledger. The final treatment field A/B includes both pigment and fog guards. This permits treatment comparison, not isolation of runtime cost by individual edit.

I independently decoded the lossless original 1280×720 LU-22-R2 and LU-28 references from d57e8b44 and native 1920×1080 PNGs from historical run 46172321068. Reference, GL and FP dry/exposed-bank mean RGB respectively: (85.60,76.73,49.82), (83.74,75.71,50.43), (154.86,145.62,127.33); sky around (136,160,183). Median respectively (51.09,66.84,29.94), (50.21,66.26,30.00), (136.00,143.43,108.61); adjacent road (61.62,63.28,66.56), (60.58,62.99,66.99), (58.01,58.01,59.00). Reference lake half-open ROIs (600,666,760,702) and (640,60,740,88); highway (1216,548,1224,552) and (1216,576,1224,580). Scale ×1.5 for 1080p. The terrain version before the comment correction matched the PBR/lighting author's receipt. A comment edit changed that file's SHA; verify actual extracted GLSL identity or rerun with exact final source.

The current-main experiment matrix has 24 current-main cumulative, four before-treatment field and six three-shader ablation jobs. All treat test-only orchestration separately from native production render updates. The historical component reviewer rejects d57e8b44; the current reader must verify the full 15 delta roster, the three substituted shader hashes, the 12 candidate-held differences, the actual per-process captured shader identity and original A/B/B/A bytes/numbers.

Original first-audit deferred L2/W2: already-lit bed through lit water; W3: GGX D/G clamps; AVI1: rotor tint doubled in script mesh builder; AVI2: spatial vegetation wind sampling. These have no new qualified treatment in this continuation. Original ART-01/02/03, W4, ATM2/3 art/camera hypotheses remain conditional. The earlier ledger attributes implemented original ten shaders to its own campaign.

Official coordinate/color and clipping contracts: https://docs.godotengine.org/en/latest/tutorials/shaders/shader_reference/spatial_shader.html and OpenGL 4.6 §13.7 https://registry.khronos.org/OpenGL/specs/gl/glspec46.core.pdf .

This report was reconstructed from retained independent tool output after a temporary workspace reset. Historical source and raw image calculations above preceded the reset. Current hosted campaign results will be audited separately at their actual source identities.

The final atmosphere and aviation author reports arrived after the workspace reset. The complete claim intake totals 27 dispositions. I read d57e8b44’s presentation_cadence.gd, which defaults to one observer flush per render frame for consecutive ticks, with immediate per-tick, gap/forced and 0.1 s exceptions; a four-tick extrapolation from the published per-sampled-call smoke benchmark is unjustified. The projected Stik result independently reconstructs to 17.648434 px/30.680046 degrees at the specified distance. The project’s windsock equilibrium and shutter examples are stated as model arithmetic. Both atmosphere LUT examples and the adjacent-float rotor transition were independently recalculated from stock source. No additional changes are justified from these observations without tailored images or timing.
