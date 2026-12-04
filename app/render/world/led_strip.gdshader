// FIELD-WORLD-PLAN FW-62: a self-luminous LED strip as a ribbon along a centre line. Each vertex sits on the line;
// NORMAL carries the across-strip direction and UV.x the side (−1/+1). The ribbon is `width_m` wide up close and held
// at `min_px` pixels in the current camera far away, its radiance scaled by the width ratio so flux is conserved
// (like render/world/light_sprite.gdshader). Capped on screen against the eye's adaptation (`world_exposure`), and
// encoded for the engine's ALBEDO linearisation.
shader_type spatial;
// Add light without covering the aircraft with an opaque, dim ribbon at dusk (FW-62-R1).
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, fog_disabled, shadows_disabled, skip_vertex_transform;
#include "res://render/world/engine_srgb.gdshaderinc"

global uniform float world_exposure;

uniform vec3 light_color : source_color = vec3(0.12, 0.72, 1.0);
uniform float radiance = 1.0;
uniform float width_m = 0.015;
uniform float min_px = 2.0;
uniform float display_cap = 2.0;
// FW-35b: the root-frame side the strip faces (belly strips −Y, top strips +Y); it is seen only from that side.
uniform vec3 face_dir = vec3(0.0, -1.0, 0.0);

varying float gain;
varying float underside;
varying float physical_lens;

void vertex() {
	physical_lens = UV2.x;
	// TANGENT carries the local skin normal for physical-kit halos. NORMAL remains across the tape.
	vec3 outward = UV2.y > 0.5 && physical_lens < 0.5 ? TANGENT : face_dir;
	float halo_height = 0.0012 + min(width_m * 0.16, 0.0024) + 0.0001;
	vec3 centre = (MODELVIEW_MATRIX * vec4(VERTEX + outward * halo_height * UV2.y * (1.0 - UV2.x), 1.0)).xyz;
	vec3 side_vector = mat3(MODELVIEW_MATRIX) * NORMAL;
	vec3 side = normalize(side_vector);
	float physical_width = width_m * length(side_vector);
	// The pilot zoom and viewport size change every frame. A fixed 50-degree reference made a two-pixel strip
	// almost eighteen pixels wide at six degrees, pushing it through and outside the wing.
	float depth_scale = PROJECTION_MATRIX[3][3] == 0.0 ? max(-centre.z, 0.001) : 1.0;
	float metres_per_pixel = 2.0 * depth_scale / (VIEWPORT_SIZE.y * abs(PROJECTION_MATRIX[1][1]));
	float width = max(physical_width, min_px * metres_per_pixel);
	if (physical_lens > 0.5) {
		VERTEX = centre;
		NORMAL = normalize(MODELVIEW_NORMAL_MATRIX * NORMAL);
		gain = 1.0;
	} else {
		VERTEX = centre + side * UV.x * width * 0.5;
		NORMAL = vec3(0.0, 0.0, 1.0);
		gain = physical_width / width;
		gain *= mix(1.0, 1.0 - 0.85 * smoothstep(3.0, 10.0, physical_width / metres_per_pixel), UV2.y);
	}
	// Seen only from the side it faces (the belly for underside strips), even if sub-pixel wing depth rounds to a tie.
	vec3 facing = normalize(MODELVIEW_NORMAL_MATRIX * outward);
	// Keep the upper/lower orientation cue on its installed side when wing depth
	// rounds to a tie in a distant pilot view, including the physical lenses.
	vec3 to_camera = PROJECTION_MATRIX[3][3] == 0.0 ? normalize(-centre) : vec3(0.0, 0.0, 1.0);
	underside = min(dot(facing, to_camera), dot(normalize(MODELVIEW_NORMAL_MATRIX * face_dir), to_camera));
}

void fragment() {
	float shape = 1.0;
	if (physical_lens > 0.5) {
		if (!FRONT_FACING || underside <= 0.0) { discard; }
		shape = 0.4 + 0.6 * sqrt(max(dot(normalize(NORMAL), normalize(VIEW)), 0.0));
	}
	float cap = physical_lens > 0.5 ? min(display_cap, 0.9) : display_cap;
	ALBEDO = encode_for_engine(light_color * min(radiance * gain, cap / world_exposure) * shape);
	ALPHA = physical_lens > 0.5 ? 1.0 : exp(-4.0 * UV.x * UV.x) * smoothstep(0.0, 0.15, underside);
}
