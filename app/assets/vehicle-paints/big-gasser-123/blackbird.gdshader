shader_type spatial;

// Blackbird, Big Gasser 123. Project onto each part in its unarticulated model frame.
uniform mat4 paint_to_model;
uniform int part = 0; // fuselage, wing, stabilizer, fin, cowl, wheel pants
uniform bool fine_detail = true;
uniform sampler2D decals : source_color, filter_linear_mipmap_anisotropic, repeat_disable;
uniform vec4 charcoal : source_color = vec4(0.131, 0.142, 0.158, 1.0);
uniform vec4 carbon : source_color = vec4(0.072, 0.081, 0.095, 1.0);
uniform vec4 red : source_color = vec4(0.75, 0.165, 0.145, 1.0);

varying vec3 rest;
varying vec3 face;

void vertex() {
	rest = (paint_to_model * vec4(VERTEX, 1.0)).xyz;
	face = normalize(mat3(paint_to_model) * NORMAL);
}

float line(float d, float half_width) {
	float aa = max(0.0001, fwidth(d) * 0.55);
	return (1.0 - smoothstep(half_width - aa, half_width + aa, abs(d))) * min(1.0, 2.0 * half_width / aa);
}

// Clip the padded, aspect-correct cells authored by build_big_gasser_blackbird.py.
void stencil(inout vec3 colour, vec4 cell, vec2 delta, float width) {
	vec2 uv = delta * vec2(1.0, cell.z / cell.w) / width + 0.5;
	vec2 pixel = cell.xy + clamp(uv, vec2(0.0), vec2(1.0)) * cell.zw;
	vec4 ink = texture(decals, pixel / vec2(1024.0, 512.0));
	vec2 inside = step(abs(uv - 0.5), vec2(0.5));
	colour = mix(colour, ink.rgb, ink.a * inside.x * inside.y);
}

float chamfer(vec2 p, vec2 half_size, float cut) {
	vec2 q = abs(p) - half_size;
	return max(max(q.x, q.y), (q.x + q.y + cut) * 0.7071);
}

void fragment() {
	vec3 p = rest;
	float x = abs(p.x);
	float side = p.x < 0.0 ? -1.0 : 1.0;
	vec2 panel_uv = vec2(p.z, p.y);
	vec2 size = vec2(0.176, 0.085);
	float boundary = 1.0;
	float trim = 0.0;
	float dark = 0.0;
	float ribs = 0.0;
	float hatch = 1.0;
	float edge = 1.0;
	float top = face.y < 0.0 ? -1.0 : 1.0;
	vec2 wing = vec2(p.x * top, p.z - 0.165);

	if (part == 0 || part == 4) {
		float centre = mix(0.043, 0.105, smoothstep(0.24, 1.26, p.z));
		panel_uv = vec2(p.z + 0.163, atan(x, p.y - centre) * (0.34 / PI));
		size = vec2(0.224, 0.085);
		// A long chine line kinks up behind the canopy, then follows the taper.
		float chine = 0.032 + 0.051 * clamp((p.z - 0.59) / 0.118, 0.0, 1.0)
				+ 0.024 * clamp(p.z - 0.708, 0.0, 0.65);
		edge = p.y - chine;
		dark = 1.0 - smoothstep(-0.003, 0.001, edge);
		trim = line(edge, 0.004) * line(p.z - 0.555, 0.884);
		// Wrap the cowl seam, with a darker nose lip.
		trim = max(trim, line(p.z + 0.164, 0.0045));
		dark = max(dark, line(p.z + 0.358, 0.034));
		if (fine_detail) {
			float taper = 1.0 - 0.58 * clamp((p.z - 0.75) / 0.47, 0.0, 1.0);
			float dorsal = chamfer(vec2(x / taper, p.z - 0.983), vec2(0.049, 0.233), 0.013);
			trim = max(trim, line(dorsal, 0.0028) * step(0.179, p.y));
			hatch = chamfer(vec2(p.z + 0.058, p.y - 0.09), vec2(0.049, 0.029), 0.011);
			float rail = line(edge + 0.012, 0.0011) * line(p.z - 0.92, 0.34);
			trim = max(trim, max(0.65 * rail, 0.65 * line(hatch, 0.0014)));
		}
	} else if (part == 1) {
		// Swept black leading-edge inserts, corrugated skins and clipped walkway corners.
		float chord = p.z - 0.021 * x;
		edge = chord - 0.051 - 0.047 * abs(fract((x - 0.14) / 0.122) * 2.0 - 1.0);
		dark = 1.0 - smoothstep(-0.001, 0.001, edge);
		panel_uv = vec2(x - 0.14, chord + 0.022);
		size = vec2(0.122, 0.171);
		boundary = chamfer(vec2(x - 0.382, chord + 0.103 * x - 0.269), vec2(0.204, 0.171), 0.052);
		trim = line(boundary, 0.0048);
		float tip = x - 1.257 + 0.11 * (chord - 0.15);
		trim = max(trim, line(tip, 0.0036));
		dark = max(dark, smoothstep(0.001, 0.003, tip));
		if (fine_detail) {
			float visible = 1.0 - smoothstep(0.003, 0.007, fwidth(x));
			float field = line(x - 0.69, 0.085) * line(chord - 0.202, 0.095);
			ribs = sin(TAU * x / 0.013) * visible * field;
			trim = max(trim, 0.65 * line(boundary + 0.013, 0.0012));
			hatch = length(vec2(x - 0.304, chord - 0.188)) - 0.036;
		}
	} else if (part == 2) {
		panel_uv = vec2(x, p.z - 1.52);
		size = vec2(0.124, 0.091);
		edge = x - 0.482 + 0.12 * (p.z - 1.52);
		dark = smoothstep(0.0, 0.003, edge);
		trim = max(line(edge, 0.003), line(p.z - 1.506, 0.0025) * step(0.0, -edge));
	} else if (part == 3) {
		panel_uv -= vec2(1.52, 0.164);
		size = vec2(0.117, 0.094);
		edge = p.y - 0.509;
		dark = smoothstep(0.0, 0.003, edge);
		trim = line(edge, 0.0035);
		// Two short vertical marks beside the rudder joint.
		float joint = p.z - 1.494 + 0.25 * max(0.0, p.y - 0.337);
		trim = max(trim, line(abs(joint) - 0.009, 0.0021) * line(p.y - 0.316, 0.093));
	} else {
		edge = p.y + 0.251 - 0.085 * p.z;
		dark = 1.0 - smoothstep(-0.002, 0.002, edge);
		trim = line(edge, 0.0035);
	}

	vec2 tile = floor(panel_uv / size);
	float panel = fract(dot(tile, vec2(0.412, 0.719))) - 0.5;
	vec3 colour = mix(charcoal.rgb, carbon.rgb, 0.73 * dark) * (1.0 + 0.295 * panel);
	float rough = 0.585 + 0.166 * panel + 0.067 * dark;
	if (fine_detail) {
		vec2 seam = abs(mod(panel_uv + 0.5 * size, size) - 0.5 * size);
		float joint = min(min(seam.x, seam.y), min(abs(hatch), abs(edge)));
		float pixel = max(fwidth(panel_uv.x), fwidth(panel_uv.y));
		vec2 pitch = size / round(size / 0.021);
		vec2 along = mod(panel_uv, pitch) - 0.5 * pitch;
		float rivet = min(length(vec2(seam.x - 0.004, along.y)), length(vec2(seam.y - 0.004, along.x)));
		float head = (1.0 - smoothstep(0.001, 0.002, rivet)) * (1.0 - smoothstep(0.002, 0.005, pixel));
		float groove = line(joint, 0.00094);
		float lip = line(joint - 0.002, 0.00068);
		colour *= 1.0 - 0.54 * groove + 0.23 * lip + 0.32 * head + 0.084 * ribs;
		rough += 0.1 * groove - 0.12 * head + 0.048 * ribs;
	}
	colour = mix(colour, red.rgb, trim);
	rough = mix(rough, 0.49, trim);

	vec4 roundel = vec4(0.0, 240.0, 448.0, 272.0);
	if (part == 0) {
		vec2 flank = vec2(-side * (p.z - 0.924), 0.145 - p.y);
		stencil(colour, vec4(0.0, 0.0, 640.0, 100.0), flank, 0.433);
		stencil(colour, roundel, vec2(p.z - 0.503, 0.092 - p.y), 0.174);
		if (fine_detail) {
			stencil(colour, vec4(448.0, side < 0.0 ? 242.0 : 346.0, 380.0, 104.0), vec2(-side * (p.z - 0.289), 0.098 - p.y), 0.143);
			stencil(colour, vec4(840.0, 104.0, 184.0, 132.0), vec2(-side * (p.z - 0.155), 0.098 - p.y), 0.075);
		}
	} else if (part == 1) {
		stencil(colour, roundel, wing + vec2(1.00, 0.0), 0.383);
		stencil(colour, vec4(0.0, 104.0, 384.0, 132.0), wing - vec2(1.0, 0.0), 0.391);
		if (fine_detail && top > 0.0) {
			stencil(colour, vec4(448.0, 448.0, 380.0, 64.0), vec2(-side * (p.z - 0.271), x - 0.529), 0.121);
		}
	} else if (part == 3) {
		stencil(colour, vec4(832.0, 240.0, 192.0, 256.0), vec2(p.z - 1.587, 0.414 - p.y), 0.115);
		stencil(colour, vec4(640.0, 0.0, 384.0, 100.0), vec2(-side * (p.z - 1.624), 0.293 - p.y), 0.181);
	} else if (part == 4) {
		stencil(colour, vec4(392.0, 104.0, 440.0, 132.0), vec2(-side * (p.z + 0.25), 0.079 - p.y), 0.141);
	}
	ALBEDO = colour;
	ROUGHNESS = rough;
	METALLIC = 0.0;
	SPECULAR = 0.34;
}
