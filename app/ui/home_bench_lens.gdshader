// Home.5. Reuse the installed lens dome and its depth-tested halo. Only the
// opaque hardware contributes to secondary rays. The halo is an optical cue.
shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, fog_disabled, shadows_disabled, skip_vertex_transform;

#include "res://render/world/engine_srgb.gdshaderinc"
global uniform float world_exposure;
uniform vec3 light_color : source_color = vec3(1.0);
uniform float radiance = 2.5;
uniform float size_m = 0.025;
uniform float display_cap = 2.5;
uniform float effect_gain = 0.0;
uniform bool double_flash = false;

varying float dome;
varying float view_gain;

void vertex() {
	dome = UV2.x;
	// The flange shields the back of both the luminous dome and its halo.
	// A front-facing triangle at the edge of a dome can still be visible
	// from behind the mount. Let that sliver fade into the dark bezel.
	vec3 outward = normalize(MODELVIEW_NORMAL_MATRIX[1]);
	vec3 centre = (MODELVIEW_MATRIX * vec4(0.0, size_m * 0.35, 0.0, 1.0)).xyz;
	float facing = dot(outward, normalize(-centre));
	if (dome > 0.5) {
		view_gain = smoothstep(-0.32, 0.06, facing);
		VERTEX = (MODELVIEW_MATRIX * vec4(VERTEX, 1.0)).xyz;
		NORMAL = normalize(MODELVIEW_NORMAL_MATRIX * NORMAL);
	} else {
		float pixel_m = 2.0 * max(-centre.z, 0.001) / (VIEWPORT_SIZE.y * abs(PROJECTION_MATRIX[1][1]));
		float lens_m = size_m * length(MODELVIEW_MATRIX[1].xyz);
		float diameter = clamp(3.8 * lens_m, 12.0 * pixel_m, 48.0 * pixel_m);
		view_gain = smoothstep(-0.22, 0.4, facing) * min(1.0, lens_m * lens_m / (9.0 * pixel_m * pixel_m));
		VERTEX = centre + vec3(VERTEX.xy * diameter, 0.0);
		NORMAL = vec3(0.0, 0.0, 1.0);
	}
}

void fragment() {
	float shape = 1.0;
	if (dome > 0.5) {
		if (!FRONT_FACING) { discard; }
		shape = 0.4 + 0.6 * sqrt(max(dot(normalize(NORMAL), normalize(VIEW)), 0.0));
	} else {
		vec2 p = UV * 2.0 - 1.0;
		float r2 = dot(p, p);
		// Concentrate the white pulse into a smaller core. Keep the same
		// integrated Gaussian weight and the usual halo for reduced flashes.
		float focus = double_flash && effect_gain > 1.0 ? 4.0 : 1.0;
		shape = (0.24 * focus * exp(-12.0 * focus * r2) + 0.065 * exp(-4.0 * r2)) * (1.0 - smoothstep(0.65, 1.0, r2));
	}
	float energy = min(radiance, min(display_cap, 0.9) / world_exposure) * effect_gain;
	ALBEDO = encode_for_engine(light_color * energy * shape * view_gain);
	ALPHA = 1.0;
}
