// Original flexible jacket. Four prints keep the gate legible from either side.
shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;
uniform vec3 jacket : source_color = vec3(1.0);
uniform vec3 navy : source_color = vec3(0.053, 0.116, 0.172);
uniform int gate = 0;

varying vec3 local;

void vertex() {
	local = VERTEX;
}

// Seven enamel strokes, in clockwise order from the top then the waist.
const int masks[8] = {63, 6, 91, 79, 102, 109, 125, 7};

float print_distance(vec2 p) {
	if (gate == 0) {
		// The practice pair carries a rescue ring.
		return abs(length(p) - 0.69) - 0.154;
	}
	if (gate == 1) {
		float stem = length(vec2(p.x-0.055, max(abs(p.y)-0.82,0.0)));
		vec2 tip = p - vec2(0.055,0.82);
		vec2 slope = vec2(-0.33,-0.26);
		return min(stem, length(tip - slope*clamp(dot(tip,slope)/dot(slope,slope),0.0,1.0))) - 0.132;
	}
	int bits = masks[gate];
	float d = 2.0;
	for (int i = 0; i < 7; i++) {
		if ((bits & (1 << i)) == 0) { continue; }
		vec2 bar = p;
		if (i == 0 || i == 3 || i == 6) {
			bar.y -= i == 0 ? 0.82 : (i == 3 ? -0.82 : 0.0);
		} else {
			bar -= vec2(i < 3 ? 0.41 : -0.41, i == 1 || i == 5 ? 0.41 : -0.41);
			bar = bar.yx;
		}
		d = min(d, length(vec2(max(abs(bar.x) - 0.347, 0.0), bar.y)));
	}
	return d - 0.132;
}

void fragment() {
	float y = local.y;
	vec3 base = jacket;
	float gloss = 0.44;
	if (y > 0.166 && COLOR.r < 0.25) {
		base = navy;
		gloss = 0.72;
	} else {
		float azimuth = atan(local.x, local.z + 0.000001);
		vec2 p = vec2((fract(azimuth * (4.0 / TAU) + 0.5) - 0.5) * 0.227, y - 0.021);
		float edge = max(fwidth(y), 0.0002);
		float width = max(length(fwidth(local)) * 10.0, 0.005);
		float dist = print_distance(p / 0.057);
		float ink = (1.0 - smoothstep(-width, width, dist)) * (1.0 - smoothstep(0.24, 0.65, width));
		float stripe = min(abs(y-0.115)-0.006, abs(y+0.072)-0.008);
		float tape = 1.0 - smoothstep(0.009-edge, 0.009+edge, abs(y-0.092));
		float slashes = abs(abs(p.x) - 0.086 - 0.36*abs(p.y));
		float slash = (1.0 - smoothstep(0.009-edge,0.009+edge,slashes))
			* (1.0-smoothstep(0.045-edge,0.045+edge,abs(p.y)));
		base = mix(base, vec3(0.91,0.95,0.96), tape);
		base = mix(base, navy, max(max(ink,slash),1.0-smoothstep(-edge,edge,stripe)));
		gloss = mix(gloss, 0.23, max(tape,1.0-smoothstep(-0.103,-0.083,y)));
	}
	ALBEDO = base;
	ROUGHNESS = gloss;
	SPECULAR = 0.36;
}
