// RCV-33. Coordinates stay on the shell or rotate with the tread.
// The material belongs to one live car. No mesh or paint asset is modified.
shader_type spatial;
render_mode blend_mix, depth_draw_never;

uniform mat4 vehicle_from_world;
uniform vec3 hubs[4];
uniform vec4 stores[4]; // tread, liner, panel, water film
uniform vec4 reverse_panel;
uniform vec4 fine_dust;
uniform float radius_m = 0.1;
uniform int wheel = -1;
uniform int detail = 1;

varying vec3 local_pos;
varying vec3 vehicle_pos;

void vertex() {
	local_pos = VERTEX;
	vehicle_pos = (vehicle_from_world * MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

float grain(vec3 p) {
	vec3 v = fract(p * vec3(0.1031, 0.1030, 0.0973));
	v += dot(v, v.yzx + 33.33);
	return fract((v.x + v.y) * v.z);
}

float spots(vec3 p) {
	vec3 cell = floor(p);
	vec3 offset = vec3(grain(cell), grain(cell + 5.0), grain(cell + 11.0));
	float d = length(fract(p) - mix(vec3(0.5), offset, 0.58));
	return (1.0 - smoothstep(0.12, 0.49, d)) * grain(cell + 31.0);
}

void fragment() {
	bool tire = wheel >= 0;
	vec3 p = (tire ? local_pos : vehicle_pos) / radius_m;
	float dirt = 0.0;
	float dust = 0.0;
	float wet = 0.0;
	if (tire) {
		dirt = stores[wheel].x;
		dust = fine_dust[wheel];
		wet = stores[wheel].w;
	} else {
		for (int i = 0; i < 4; i++) {
			vec3 q = p - hubs[i] / radius_m;
			float side = smoothstep(-0.05, 0.35, sign(hubs[i].x) * p.x);
			// The two impact regions keep independent histories on reversal.
			vec3 jet = q - vec3(0.0, 0.45, 0.0);
			float liner = 1.0 - smoothstep(0.75, 1.62, length(q));
			vec3 scale = vec3(0.84, 1.25, 0.68);
			vec3 arc = vec3(0.0, 0.0, 1.22);
			float aft = 1.0 - smoothstep(0.48, 2.55, length((jet - arc) * scale));
			float fore = 1.0 - smoothstep(0.48, 2.55, length((jet + arc) * scale));
			float panel = aft * (stores[i].z - reverse_panel[i]) + fore * reverse_panel[i];
			float wash = 1.0 - smoothstep(0.2, 1.65, q.y);
			dust = max(dust, side * wash * max(aft, fore) * fine_dust[i]);
			dirt = max(dirt, side * (liner * stores[i].y + panel));
			wet = max(wet, side * wash * max(max(aft, fore), liner) * stores[i].w);
		}
	}
	// Keep the grain attached to each articulated part as the suspension moves.
	p = local_pos / radius_m;
	float footprint = max(length(dFdx(p)), length(dFdy(p)));
	float flecks = mix(spots(p * 8.0), 0.1, smoothstep(0.018, 0.08, footprint));
	if (detail > 1) {
		float fine = mix(spots(p * 31.0), 0.1, smoothstep(0.004, 0.024, footprint));
		flecks += 0.6 * fine;
		if (detail > 2) {
			float spray = mix(spots(p * vec3(48.0, 27.0, 48.0)), 0.08, smoothstep(0.002, 0.015, footprint));
			flecks += 0.42 * spray;
		}
	}
	float coat = clamp(dirt * (0.55 + 4.0 * flecks), 0.0, 0.98);
	vec3 dry = vec3(0.235, 0.144, 0.068);
	vec3 mud = mix(dry, vec3(0.066, 0.032, 0.012), wet);
	ALBEDO = mix(vec3(0.065, 0.081, 0.094), mud * (0.84 + flecks), smoothstep(0.0, 0.18, coat));
	float powder = dust * (0.26 + 0.18 * flecks) * (1.0 - wet);
	ALBEDO = mix(ALBEDO, vec3(0.31, 0.212, 0.119), powder / max(0.001, powder + coat));
	coat += (1.0 - coat) * powder;
	METALLIC = 0.0;
	ROUGHNESS = mix(0.96, 0.23, wet);
	SPECULAR = 0.35;
	ALPHA = coat + (1.0 - coat) * wet * 0.12;
}
