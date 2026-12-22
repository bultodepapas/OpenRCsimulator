shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_opaque, fog_disabled;

uniform mat3 aircraft_basis;
uniform vec3 light_direction = vec3(0.0, 1.0, 0.0);
uniform vec2 frame_center;
uniform float frame_size = 2.0;
// SA-03: an articulated part's live transform in the model frame; identity for the static mesh.
uniform mat3 part_basis = mat3(1.0);
uniform vec3 part_origin = vec3(0.0);

// The mask is cached across translations. Store height relative to the root,
// so a landing changes only the receiver, including on a reused frame.
varying float blocker;

void vertex() {
	vec3 p = aircraft_basis * (part_basis * VERTEX + part_origin);
	vec2 ground = p.xz - light_direction.xz * p.y / max(light_direction.y, 0.05);
	vec2 clip = (ground - frame_center) * 2.0 / frame_size;
	// Compatibility render targets flip clip Y: +z must become +V on PlaneMesh.
	// The asymmetric GPU probe guards this mapping (and catches a negated clip.y).
	// Reverse Z. The lowest caster along each ray wins regardless of draw order.
	// Keep geometry beyond the useful contact band inside both clip volumes.
	blocker = p.y;
	float depth = clamp(0.5 - p.y / 32.0, 0.001, 0.999);
	POSITION = vec4(clip, mix(CLIP_SPACE_FAR, 1.0, depth), 1.0);
}

void fragment() {
	// Preserve coverage in alpha. A four-metre band spans the RC models.
	ALBEDO = vec3(clamp(0.5 + blocker * 0.25, 0.0, 1.0));
}
