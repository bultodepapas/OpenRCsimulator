shader_type spatial;

// Big Gasser 123, rest-frame metres. Each articulated mesh retains its own transform.
uniform mat4 paint_to_model;
uniform int part = 0; // fuselage, wing, stabilizer, fin, cowl, wheel pants
uniform bool fine_detail = true;
uniform sampler2D decals : source_color, filter_linear_mipmap_anisotropic, repeat_disable;

uniform vec4 cobalt : source_color = vec4(0.055, 0.245, 0.56, 1.0);
uniform vec4 amber : source_color = vec4(1.0, 0.74, 0.14, 1.0);
uniform vec4 white : source_color = vec4(0.98, 0.97, 0.93, 1.0);
uniform vec4 black : source_color = vec4(0.11, 0.12, 0.14, 1.0);
uniform vec4 olive : source_color = vec4(0.22, 0.245, 0.19, 1.0);

varying vec3 rest;
varying vec3 face;

void vertex() {
	rest = (paint_to_model * vec4(VERTEX, 1.0)).xyz;
	face = normalize(mat3(paint_to_model) * NORMAL);
}

float band(float x, float centre, float half_size) {
	float aa = max(0.0001, 0.5 * fwidth(x));
	return 1.0 - smoothstep(half_size - aa, half_size + aa, abs(x - centre));
}

// Local coordinates in metres, origin at decal centre. See build_big_gasser_mustang.py.
vec4 mark(vec4 cell, vec2 delta, float width) {
	vec2 uv = delta * vec2(1.0, cell.z / cell.w) / width + 0.5;
	vec2 inside = step(abs(uv - 0.5), vec2(0.5));
	vec2 pixel = cell.xy + clamp(uv, vec2(0.0), vec2(1.0)) * cell.zw;
	return texture(decals, pixel / vec2(1024.0, 512.0)) * inside.x * inside.y;
}

void enamel(inout vec4 coat, vec3 colour, float amount) {
	coat.rgb = mix(coat.rgb, colour, amount);
	coat.a = max(coat.a, amount);
}

void insignia(inout vec4 coat, vec4 art) {
	enamel(coat, art.rgb, art.a);
}

void stripes(inout vec4 coat, float along, float centre, float pitch) {
	float u = (along - centre) / pitch;
	enamel(coat, white.rgb, band(u, 0.0, 2.5));
	enamel(coat, black.rgb, band(abs(u), 1.0, 0.5));
}

// Staggered lap joints, two rows of countersunk heads and a slight depression
// between fasteners. Filter out subpixel relief as the aircraft recedes.
void plating(vec2 uv, vec2 size, float hatch, out float alloy, out float shade, out float height) {
	vec2 panel = floor(uv / size);
	alloy = fract(dot(panel, vec2(0.38197, 0.718))) - 0.5;
	shade = 1.0;
	height = 0.0;
	if (fine_detail) {
		vec2 edge = abs(mod(uv + 0.5 * size, size) - 0.5 * size);
		float pixel = max(0.00015, max(fwidth(uv.x), fwidth(uv.y)));
		float seam = min(min(edge.x, edge.y), abs(hatch));
		float line = (1.0 - smoothstep(0.00045, 0.00085 + pixel, seam))
				* min(1.0, 0.002 / pixel);
		vec2 pitch = size / round(size / 0.017);
		vec2 along = mod(uv, pitch) - 0.5 * pitch;
		float radius = min(length(vec2(edge.x - 0.0048, along.y)), length(vec2(edge.y - 0.0048, along.x)));
		float resolved = 1.0 - smoothstep(0.002, 0.007, pixel);
		float head = (1.0 - smoothstep(0.0012, 0.00185 + 0.35 * pixel, radius)) * resolved;
		float core = (1.0 - smoothstep(0.0004, 0.0013, radius)) * resolved;
		float lip = 1.0 - smoothstep(0.0, 0.009, seam);
		shade = 1.0 - 0.43 * line - 0.52 * head + 0.32 * core - 0.052 * lip;
		height = -0.00019 * line - 0.00022 * head + 0.00012 * core - 0.00015 * lip;
	}
}

void fragment() {
	vec3 p = rest;
	float span = abs(p.x);
	float side = p.x < 0.0 ? -1.0 : 1.0;
	vec4 coat = vec4(0.0);
	vec2 uv = vec2(p.z, p.y);
	vec2 size = vec2(0.16, 0.106);
	float hatch = 1.0;
	float matte = 0.0;
	vec4 star = vec4(0.0, 0.0, 512.0, 256.0);
	vec4 letters = vec4(512.0, 0.0, 256.0, 256.0);
	vec4 digits = vec4(640.0, 256.0, 384.0, 176.0);

	if (part == 0 || part == 4) {
		// Wrap the top and bottom rows over the spine and belly.
		float axis = mix(0.042, 0.108, smoothstep(0.25, 1.38, p.z));
		uv = vec2(p.z + 0.168, atan(span, p.y - axis) * (0.36 / PI));
		size = vec2(0.183, 0.09);
		// Shift only the crown panels, keeping both side rows continuous.
		uv.x += 0.037 * (1.0 - step(size.y, uv.y));
		// Blue nose, gold piping and anti-glare paint ahead of the canopy.
		float nose = p.z + 0.19 * (p.y - 0.04);
		enamel(coat, cobalt.rgb, band(nose, -0.315, 0.206));
		enamel(coat, amber.rgb, band(nose, -0.106, 0.005));
		matte = band(span, 0.0, 0.094 + 0.07 * p.z) * step(0.128, p.y) * band(p.z, -0.012, 0.256);
		enamel(coat, olive.rgb, matte);
		stripes(coat, p.z, 1.092, 0.061);
		vec2 flank = vec2(-side * p.z, -p.y);
		insignia(coat, mark(vec4(0.0, 256.0, 640.0, 256.0), flank + vec2(-side * 0.232, 0.062), 0.208));
		insignia(coat, mark(letters, flank + vec2(side * 0.487, 0.088), 0.183));
		insignia(coat, mark(star, flank + vec2(side * 0.756, 0.098), 0.354));
		insignia(coat, mark(digits, flank + vec2(side * 1.341, 0.094), 0.166));
		if (fine_detail) {
			vec2 box = abs(vec2(p.z - 0.057, p.y - 0.077)) - vec2(0.042, 0.024);
			hatch = length(max(box, vec2(0.0))) + min(max(box.x, box.y), 0.0) - 0.009;
			float screw = length(box + vec2(0.002));
			enamel(coat, black.rgb, band(screw, 0.0, 0.0028));
			float cap = length(vec2(p.z - 0.057, p.y - 0.077));
			enamel(coat, black.rgb, band(cap, 0.015, 0.002));
			enamel(coat, vec3(0.58, 0.032, 0.016), band(cap, 0.0, 0.012));
			enamel(coat, white.rgb, band(p.y, 0.077, 0.0018) * band(p.z, 0.057, 0.007));
		}
	} else if (part == 1) {
		float top = face.y >= 0.0 ? 1.0 : -1.0;
		uv = vec2(span - 0.137, p.z - 0.021 * span + 0.015);
		size = vec2(0.19, 0.121);
		stripes(coat, span, 0.531, 0.084);
		enamel(coat, cobalt.rgb, band(span, 1.31, 0.066));
		enamel(coat, amber.rgb, band(span, 1.242, 0.005));
		// Upper port / lower starboard, with a matching serial on the opposite panel.
		vec2 wing = vec2(top * p.x, p.z - 0.166);
		insignia(coat, mark(star, wing + vec2(0.995, 0.0), 0.483));
		insignia(coat, mark(letters, wing - vec2(0.867, 0.0), 0.169));
		insignia(coat, mark(digits, wing - vec2(1.087, 0.0), 0.259));
		if (fine_detail) {
			hatch = length(vec2(span - 0.244, p.z - 0.162)) - 0.042;
			insignia(coat, mark(vec4(640.0, 432.0, 384.0, 80.0),
					vec2(-side * (p.z - 0.356), span - 0.218), 0.127) * step(0.0, p.y));
		}
	} else if (part == 2) {
		uv = vec2(span, p.z - 1.52);
		size = vec2(0.128, 0.087);
		enamel(coat, black.rgb, band(span, 0.321, 0.035));
		enamel(coat, cobalt.rgb, band(span, 0.55, 0.064));
		enamel(coat, amber.rgb, band(span, 0.482, 0.004));
	} else if (part == 3) {
		uv -= vec2(1.52, 0.164);
		size = vec2(0.117, 0.094);
		enamel(coat, cobalt.rgb, band(p.y, 0.55, 0.094));
		enamel(coat, amber.rgb, band(p.y, 0.451, 0.005));
		insignia(coat, mark(vec4(768.0, 0.0, 256.0, 256.0),
				vec2(p.z - 1.622, 0.325 - p.y), 0.158));
	} else {
		float belt = p.y + 0.25 - 0.07 * p.z;
		enamel(coat, cobalt.rgb, band(belt, -0.04, 0.047));
		enamel(coat, amber.rgb, band(belt, 0.007, 0.003));
	}

	float alloy;
	float shade;
	float height;
	plating(uv, size, hatch, alloy, shade, height);
	if (fine_detail) {
		float detail = smoothstep(-0.349, -0.327, p.z) * (1.0 - 0.75 * coat.a);
		height *= detail;
		shade = mix(1.0, shade, detail);
		// View-space surface gradient gives the stamped relief without relying on GLB tangents.
		vec3 dx = dFdx(VERTEX);
		vec3 dy = dFdy(VERTEX);
		vec3 a = cross(dy, NORMAL);
		vec3 b = cross(NORMAL, dx);
		float det = dot(dx, a);
		NORMAL = normalize(NORMAL - (a * dFdx(height) + b * dFdy(height)) * sign(det) / max(abs(det), 1e-10));
	}
	// Soft horizon tint keeps polished panels legible when sky reflections are disabled.
	float horizon = (mat3(INV_VIEW_MATRIX) * reflect(-VIEW, NORMAL)).y;
	// A slight bow in the sheet breaks up the reflection across broad, flat facets.
	if (fine_detail) {
		vec2 bow = sin((uv / size) * TAU);
		horizon += 0.038 * bow.x + 0.055 * bow.y + 0.032 * alloy;
	}
	vec3 metal = mix(vec3(0.87, 0.864, 0.838), vec3(0.905, 0.944, 1.0), smoothstep(-0.08, 0.15, horizon));
	metal *= 1.0 - 0.32 * exp(-85.0 * (horizon + 0.14) * (horizon + 0.14));
	metal *= 1.0 + 0.19 * alloy + 0.17 * exp(-128.0 * horizon * horizon);
	float up = smoothstep(0.2, 0.85, (mat3(INV_VIEW_MATRIX) * NORMAL).y);
	metal *= mix(1.0, 0.79, up);
	ALBEDO = mix(metal, coat.rgb, coat.a) * shade;
	METALLIC = mix(mix(0.32, 0.605, up) + 0.055 * alloy, 0.025, coat.a);
	ROUGHNESS = mix(0.205 + 0.13 * alloy, 0.315 + 0.29 * matte, coat.a);
}
