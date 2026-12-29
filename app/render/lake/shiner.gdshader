// Opaque geometry goes into the same screen copy that the lake refracts.
shader_type spatial;
render_mode cull_disabled, world_vertex_coords;

global uniform float sim_clock;

void vertex() {
	// Frequency is an integer number of cycles per 1024-second clock wrap.
	float clock = TAU * (sim_clock / 1024.0);
	float angle = INSTANCE_CUSTOM.x + clock * INSTANCE_CUSTOM.z;
	float beat = clock * 2260.0 + INSTANCE_CUSTOM.w;
	vec3 center = MODEL_MATRIX[3].xyz;
	vec3 p = VERTEX - center;
	float tail = smoothstep(0.015, 0.145, 0.071 - p.x);
	p.z += 0.021 * tail * sin(beat + 38.0 * p.x);
	p.y += 0.012 * sin(angle * 3.0 + INSTANCE_CUSTOM.w);
	vec2 radius = vec2(cos(angle), sin(angle));
	vec2 direction = vec2(-radius.y, radius.x);
	float ring = INSTANCE_CUSTOM.y + 0.055 * sin(2.0 * angle + INSTANCE_CUSTOM.w);
	p.xz = radius * (ring - p.z) + direction * p.x;
	NORMAL.xz = direction * NORMAL.x - radius * NORMAL.z;
	VERTEX = center + p;
}

void fragment() {
	ALBEDO = COLOR.rgb;
	ROUGHNESS = 0.52;
	SPECULAR = 0.28;
}
