shader_type spatial;
render_mode cull_disabled;
#include "res://assets/vehicle-paints/big-gasser-123/surface.gdshaderinc"

// Big Gasser 123, rest-frame metres. Each articulated mesh retains its own transform.

uniform vec4 cobalt : source_color = vec4(0.055, 0.245, 0.56, 1.0);
uniform vec4 amber : source_color = vec4(0.93, 0.67, 0.10, 1.0);
uniform vec4 white : source_color = vec4(0.905, 0.90, 0.875, 1.0);
uniform vec4 black : source_color = vec4(0.155, 0.16, 0.17, 1.0);
uniform vec4 olive : source_color = vec4(0.22, 0.245, 0.19, 1.0);

float band(float x, float centre, float half_size) {
	float aa = max(0.0001, 0.5 * fwidth(x));
	return 1.0 - smoothstep(half_size - aa, half_size + aa, abs(x - centre));
}

// Local coordinates in metres, origin at decal centre. See build_big_gasser_mustang.py.
vec4 mark(vec4 cell, vec2 delta, float width) {
	vec2 uv = delta * vec2(1.0, cell.z / cell.w) / width + 0.5;
	vec2 inside = step(abs(uv - 0.5), vec2(0.5));
	vec2 pixel = cell.xy + clamp(uv, vec2(0.0), vec2(1.0)) * cell.zw;
	return texture(decals, pixel / vec2(textureSize(decals, 0))) * inside.x * inside.y;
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

// Lap joints, one row of countersunk heads on each side, and sheets that never lie quite flat.
// alloy: this sheet, -0.5 to 0.5. mark: albedo factor. edge: seam and fasteners, for roughness.
void plating(vec2 uv, vec2 size, float hatch, out float alloy, out float mark, out float edge, out float height, out vec2 slope) {
	vec2 at = uv / size;
	vec2 sheet = floor(at);
	alloy = hash1(sheet) - 0.5;
	mark = 1.0;
	edge = 0.0;
	height = 0.0;
	slope = vec2(0.0);
	if (fine_detail) {
		vec2 rim = abs(mod(uv + 0.5 * size, size) - 0.5 * size);
		float pixel = max(0.00015, max(fwidth(uv.x), fwidth(uv.y)));
		float seam = min(min(rim.x, rim.y), abs(hatch));
		float line = (1.0 - smoothstep(0.0003, 0.0006 + pixel, seam)) * min(1.0, 0.0012 / pixel);
		vec2 pitch = size / round(size / 0.0125);
		vec2 along = mod(uv, pitch) - 0.5 * pitch;
		float radius = min(length(vec2(rim.x - 0.0042, along.y)), length(vec2(rim.y - 0.0042, along.x)));
		float resolved = 1.0 - smoothstep(0.0007, 0.002, pixel);
		float ring = (1.0 - smoothstep(0.0002, 0.0005 + 0.5 * pixel, abs(radius - 0.0013))) * resolved;
		mark = 1.0 - 0.45 * line - 0.22 * ring;
		edge = max(line, 0.6 * ring);
		height = -0.00012 * line - 0.00004 * ring;
		// Each sheet sits a little proud on one side and bows between its frames.
		vec2 lean = vec2(alloy, hash1(sheet + 7.0) - 0.5);
		slope = 0.022 * lean + vec2(0.009, 0.013) * sin(at * TAU + 3.0 * alloy);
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
		if (fine_detail) {
			vec2 box = abs(vec2(p.z - 0.057, p.y - 0.077)) - vec2(0.042, 0.024);
			hatch = length(max(box, vec2(0.0))) + min(max(box.x, box.y), 0.0) - 0.009;
			float screw = length(box + vec2(0.002));
			enamel(coat, black.rgb, band(screw, 0.0, 0.0028));
			float cap = length(vec2(p.z - 0.057, p.y - 0.077));
			enamel(coat, black.rgb, band(cap, 0.015, 0.002));
			enamel(coat, lin(vec3(0.42, 0.02, 0.012)), band(cap, 0.0, 0.012));
			enamel(coat, white.rgb, band(p.y, 0.077, 0.0018) * band(p.z, 0.057, 0.007));
		}
	} else if (part == 1) {
		float top = 2.0 * upper_side() - 1.0;
		uv = vec2(span - 0.137, p.z - 0.021 * span + 0.015);
		size = vec2(0.19, 0.121);
		stripes(coat, span, 0.531, 0.084);
		enamel(coat, cobalt.rgb, band(span, 1.31, 0.066));
		enamel(coat, amber.rgb, band(span, 1.242, 0.005));
		// Upper port / lower starboard, with a matching serial on the opposite panel.
		vec2 wing = vec2(top * p.x, p.z - 0.166);
		insignia(coat, mark(star, wing + vec2(0.995, 0.0), 0.483));
		insignia(coat, mark(letters, wing - vec2(0.867, 0.0), 0.169));
		insignia(coat, mark(digits, wing - vec2(1.085, 0.0), 0.2535));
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
				vec2(p.z - 1.622, 0.345 - p.y), 0.158));
		insignia(coat, mark(vec4(0.0, 512.0, 512.0, 128.0), vec2(-side * (p.z - 1.575), 0.226 - p.y), 0.168));
	} else {
		float belt = p.y + 0.25 - 0.07 * p.z;
		enamel(coat, cobalt.rgb, band(belt, -0.04, 0.047));
		enamel(coat, amber.rgb, band(belt, 0.007, 0.003));
	}

	bool outer = outer_face(FRONT_FACING, NORMAL);
	if (part == 2 || part == 3) { NORMAL = plate(NORMAL, VERTEX); }
	float alloy;
	float mark;
	float edge;
	float height;
	vec2 slope;
	plating(uv, size, hatch, alloy, mark, edge, height, slope);
	if (fine_detail) {
		float detail = smoothstep(-0.349, -0.327, p.z);
		float bare = detail * (1.0 - 0.7 * coat.a);
		mark = mix(1.0, mark, bare);
		vec2 dh = vec2(dFdx(height), dFdy(height)) * bare + on_screen(slope, uv) * detail * (1.0 - 0.5 * coat.a);
		NORMAL = bend(NORMAL, VERTEX, dh);
	}
	// Bare sheet on the body. A real P-51's wing was filled and sprayed with aluminium lacquer, so it is duller and
	// carries less of the sky.
	float lacquer = part == 1 ? 1.0 : (part == 2 ? 0.7 : 0.0);
	vec3 metal = lin(mix(vec3(0.91, 0.912, 0.915), vec3(0.50, 0.505, 0.51), lacquer) * (0.90 + 0.20 * alloy));
	ALBEDO = mix(metal, coat.rgb, coat.a) * mark;
	METALLIC = mix(0.80, 0.42, lacquer) * (1.0 - coat.a);
	ROUGHNESS = mix(mix(0.29, 0.4, lacquer) + 0.16 * alloy + 0.25 * edge, 0.34 + 0.3 * matte, coat.a);
	if (!outer) {
		ALBEDO = inside();
		ROUGHNESS = 0.9;
		SPECULAR = 0.2;
		METALLIC = 0.0;
	}
}
