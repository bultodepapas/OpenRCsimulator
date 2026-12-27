# VQ-RTL-D7 · Maximum trial

[Plan](../../../plans/optional-ray-tracing.md#64-later-tiers) · [Windows captures](settings.json) · [Research launch](../../../../research/performance/raytracing/realism/README.md#maximum-trial)

The optional Maximum level keeps High's 16/4/1 ray counts. It adds combined lighting, including lit hits, the reflected field, filtered diffuse replacement, the solar disc, material response and traced water. No other optional array, temporal filter, vendor SDK or probe cache is enabled by this choice. The renderer and device still have to pass ordinary Full admission. Maximum does not change the separate Scene lights level.

On the RTX 3090, the 08:00 Club lake rendered at 1920×1080 with 4× MSAA. Two launches used the same schema-1 display file with Full and Maximum. Without the opt-in, the image matched direct High exactly. With the opt-in, it matched the earlier direct combined image exactly and the renderer reported 166 lit instances. Both launches preserved the file hash. All captures emitted eight Windows shader diagnostics for `OpVectorExtractDynamic`. Both saved launches passed self-test. The tested-hardware flag was false.

The display and settings checks exercise round trips for each mode, refusal on unsupported engines, Restore, language changes and saved fallback. The application keeps the requested level even while showing the effective High fallback. These checks do not qualify a new default or establish a frame budget.

[Maximum timing at the lake](../VQ-RTL-V2/README.md#maximum-at-the-lake) exceeds the RTX 3090 allowance in all three rounds. Keep the trial opt-in.
