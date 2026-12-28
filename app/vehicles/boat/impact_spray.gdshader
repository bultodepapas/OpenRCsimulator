shader_type spatial;
render_mode blend_mix, cull_disabled, depth_draw_never, diffuse_lambert_wrap, specular_disabled, skip_vertex_transform;

uniform sampler2D froth : repeat_enable, filter_linear_mipmap;
uniform vec2 phase; // Seconds since impact, change in water height (m)
uniform float strength;
uniform int sheets;
uniform bool buoy;
varying flat int kind;
varying float opacity;
varying vec2 pattern_uv;

void vertex() {
	float t = phase.x;
	vec2 corner = UV - 0.5;
	vec3 p = vec3(0.0);
	vec2 billboard = vec2(0.0);
	opacity = sqrt(strength);
	kind = INSTANCE_ID == 0 ? 0 : (INSTANCE_ID <= sheets ? 1 : 2);
	if (kind == 0) {
		// A broken pair of rings and the churn at the root share one quad.
		float radius = 0.055 + 0.075 * strength + (0.29 + 0.24 * strength) * t;
		p = vec3(corner.x, 0.0, corner.y) * (2.4 * radius);
		p.y = phase.y + 0.007;
		pattern_uv = p.xz;
		opacity *= 1.0 - smoothstep(0.15, 1.2, t);
	} else {
		// The slot is the seed, so a replay can seek directly into the fan.
		float id = float(INSTANCE_ID);
		vec3 seed = fract(vec3(0.75487767, 0.56984029, 0.438579) * id);
		float side = kind == 1 ? (id - 0.5) / float(sheets) : seed.x;
		float angle = (side - 0.5) * (buoy ? 3.75 : 2.85);
		vec2 ray = vec2(sin(angle), cos(angle));
		float dt = max(0.0, t - seed.y * (kind == 1 ? 0.018 : 0.062));
		float rise = (0.35 + 2.15 * strength) * (0.46 + 0.54 * seed.z);
		float spread = (0.24 + 1.42 * strength) * (0.40 + 0.60 * seed.y);
		float height = dt * (rise - 4.905 * dt);
		opacity *= smoothstep(0.0, 0.012, height - phase.y) * smoothstep(0.0, 0.003, dt);
		pattern_uv = seed.xy + UV * vec2(0.28, 0.48);
		if (kind == 1) {
			// A ragged curtain opens from the wet line toward the ejected lip.
			float lip = 1.0 - UV.y;
			float radius = 0.023 + spread * dt * (0.18 + 0.82 * lip);
			float width = (0.08 + radius * 5.5) / float(sheets);
			p.xz = ray * radius + vec2(ray.y, -ray.x) * corner.x * width;
			p.y = mix(phase.y, height, 0.75 * lip);
			opacity *= 1.0 - smoothstep(0.05, 0.24, dt);
		} else {
			p.xz = ray * (0.022 + spread * dt);
			p.y = height;
			vec3 velocity = vec3(ray.x * spread, rise - 9.81 * dt, ray.y * spread);
			vec2 projected = (MODELVIEW_MATRIX * vec4(velocity, 0.0)).xy;
			// Velocity stretch fades to a round glint for a head-on trajectory.
			billboard = (corner + projected * dot(projected, corner) * 0.27)
					* (0.0025 + 0.006 * seed.z * seed.z);
		}
	}
	if (opacity < 0.001) {
		p = vec3(0.0);
		billboard = vec2(0.0);
	}
	VERTEX = (MODELVIEW_MATRIX * vec4(p, 1.0)).xyz + vec3(billboard, 0.0);
	NORMAL = MODELVIEW_MATRIX[1].xyz;
}

void fragment() {
	vec2 q = UV * 2.0 - 1.0;
	float mask;
	if (kind == 0) {
		vec3 bubbles = texture(froth, pattern_uv * 2.75).rgb;
		float r = 1.2 * length(q) + 0.045 * (bubbles.g - 0.5);
		float rings = 1.0 - smoothstep(0.0, 0.055, min(abs(r - 1.0), abs(r - 0.72)));
		float churn = (1.0 - smoothstep(0.12, 0.82, r)) * (1.0 - smoothstep(0.02, 0.69, phase.x));
		mask = rings * (0.14 + 0.32 * bubbles.r) + churn * smoothstep(0.28, 0.72, bubbles.b);
		if (!buoy) {
			mask *= smoothstep(-0.04, 0.02, pattern_uv.y);
		}
	} else if (kind == 1) {
		float bubbles = texture(froth, pattern_uv).b;
		mask = (1.0 - smoothstep(0.42, 1.0, abs(q.x))) * smoothstep(0.0, 0.35, UV.y)
				* smoothstep(0.30, 0.82, bubbles) * 0.78;
	} else {
		mask = 1.0 - smoothstep(0.13, 1.0, dot(q, q));
	}
	ALBEDO = vec3(0.74, 0.93, 0.99);
	ROUGHNESS = 1.0;
	BACKLIGHT = vec3(0.4);
	ALPHA = min(1.0, opacity * mask);
}
