// Sun-faded paint on the Club circuit's existing tyre and concrete assets.
// Keep the source UVs, compressed normal maps and packed AO/roughness maps.
shader_type spatial;
render_mode cull_disabled;

uniform sampler2D base_map : source_color, filter_linear_mipmap_anisotropic;
uniform sampler2D normal_map : hint_normal, filter_linear_mipmap_anisotropic;
uniform sampler2D arm_map : filter_linear_mipmap_anisotropic;
uniform vec3 red : source_color = vec3(0.72, 0.15, 0.06);
uniform vec3 ivory : source_color = vec3(0.87, 0.82, 0.68);
uniform bool concrete = false;
// The flight batch stores the same layer number in each instance.
uniform float tyre_layer = -1.0;
// An interpolated 2 can round just below the stripe boundary on a triangle.
varying flat float layer;
varying vec3 local;

void vertex() {
	local = VERTEX;
	layer = tyre_layer < 0.0 ? INSTANCE_CUSTOM.r : tyre_layer;
}

void fragment() {
	vec3 base = texture(base_map, UV).rgb;
	vec2 arm = texture(arm_map, UV).rg;
	NORMAL_MAP = texture(normal_map, UV).rgb;
	AO = arm.x;
	ROUGHNESS = arm.y;
	// Recessed tread and chipped concrete retain less pigment. The same
	// mip chain that softens the base texture filters the wear pattern.
	float wear = smoothstep(0.34, 0.94, arm.x) * (0.62 + 0.38 * arm.y);
	if (concrete) {
		// Fitted barriers are centred in local coordinates. A rubbed stripe
		// follows the top edge, leaving the supplier's old patchwork visible.
		float px = max(fwidth(local.y), 0.001);
		float band = 1.0 - smoothstep(0.042 - px, 0.042 + px, abs(local.y - 0.20));
		ALBEDO = mix(base, red, band * wear * 0.85);
		ALBEDO *= 0.64 + 0.36 * smoothstep(-0.27, -0.07, local.y);
	} else {
		// The tyre's axis is local Z. Leave the bead black and build up
		// clay on the bottom tyre where it meets the turf.
		float tread = smoothstep(0.207, 0.275, length(local.xy));
		float rim = 1.0 - smoothstep(0.056, 0.083, abs(local.z));
		vec3 paint = mix(red, ivory, mod(layer, 2.0));
		float pigment = tread * wear * (0.58 + 0.32 * rim);
		ALBEDO = mix(base, paint, pigment) * (0.68 + 0.32 * rim);
		if (layer < 0.5) {
			ALBEDO *= 1.0 - 0.54 * smoothstep(0.01, 0.08, local.z);
		}
		ROUGHNESS = mix(ROUGHNESS, 0.82, pigment);
	}
}
