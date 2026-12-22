// The ground in a grove stays cooler even without a direct sun. The second
// term attenuates directional light only, independently of sky fill and fog.
uniform sampler2D grove_map : hint_default_black, filter_linear_mipmap, repeat_disable;
uniform vec4 grove_bounds = vec4(0.0);
uniform vec3 grove_clear = vec3(0.0);
uniform bool grove_projected = false;
varying float grove_light;

vec3 grove_floor(vec3 colour, vec2 world_xz, vec3 to_sun, out float transmission) {
	transmission = 1.0;
	if (!openrc_ground_ultra || grove_bounds.z == 0.0) return colour;
	vec2 uv = (world_xz - grove_bounds.xy) * grove_bounds.zw;
	vec2 dx = dFdx(uv);
	vec2 dy = dFdy(uv);
	vec2 offset = world_xz - grove_clear.xy;
	if (dot(offset, offset) < grove_clear.z) return colour;
	vec2 cover = textureGrad(grove_map, uv, dx, dy).rg;
	if (grove_projected && to_sun.y > 0.08) {
		// Integrate coverage up the light ray through representative crown
		// heights. Limit the reach and fade the estimate at the horizon.
		vec2 ray = to_sun.xz / max(to_sun.y, 0.42) * grove_bounds.zw;
		float lower = textureGrad(grove_map, uv + 5.0 * ray, dx, dy).r;
		float middle = textureGrad(grove_map, uv + 8.0 * ray, dx, dy).r;
		float upper = textureGrad(grove_map, uv + 11.0 * ray, dx, dy).r;
		float canopy = 0.22 * lower + 0.42 * middle + 0.36 * upper;
		transmission -= (OUTPUT_IS_SRGB ? 0.44 : 0.76) * smoothstep(0.02, 0.52, canopy)
			* smoothstep(0.08, 0.38, to_sun.y);
	}
	vec3 shade = OUTPUT_IS_SRGB ? vec3(0.64, 0.68, 0.74) : vec3(0.36, 0.42, 0.51);
	// Decaying leaves warm the soil near the trunks. Low coppice casts
	// contact shade at its roots, never an eleven-metre crown projection.
	float litter = smoothstep(0.22, 0.96, cover.r);
	vec3 mulch = OUTPUT_IS_SRGB ? vec3(1.28, 0.91, 0.76) : vec3(1.65, 0.82, 0.57);
	colour *= mix(vec3(1.0), mulch, litter);
	return colour * mix(vec3(1.0), shade, max(cover.r, cover.g));
}
