// Direct sunlight on a lawn (render/ground.gdshader, render/near_grass.gdshader). A flat Lambert receiver takes the
// cosine of the sun's zenith angle: 0.10 at a 6 deg golden-hour sun, so the lawn barely shows the sun and anything's
// shadow on it (traced or mapped) barely darkens it. Real blades stand near vertical and intercept a low beam almost
// head-on: a canopy of randomly oriented leaves projects G = 0.5 of its area toward any sun direction (Ross-Nilson
// spherical leaf distribution). `strength` scales that floor (0: flat Lambert, 1: the full G). It fades to zero as the
// sun reaches the horizon, so night and a set sun stay dark; above the floor (sun higher than about 27 deg at the
// default) nothing changes. `up` is the sun's height as a cosine and `facing` the signed cosine to the bumped surface.
// The fade follows `up`: by `facing`, every blade that leans away lost the floor at once and the lawn broke into dark
// specks. A leaning blade now loses up to half of it, gradually. Estimate, owner review 2026-12-13 (fence shadows invisible on the grass at golden hour).
float grass_canopy_nl(float facing, float up, float strength) {
	return max(facing, strength * 0.5 * smoothstep(0.0, 0.1, up) * mix(0.5, 1.0, smoothstep(-0.35, min(up, 0.05), facing)));
}
