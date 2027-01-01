// RCV-33. A field-local, non-repeating data map. Never sample another layer's
// world projection (the bridge has its own map). Zero z disables all reads.
uniform sampler2D wheel_marks : hint_default_black, filter_linear, repeat_disable;
uniform vec4 wheel_region = vec4(0.0);

vec4 wheel_impression(vec2 xz) {
	vec2 uv = (xz - wheel_region.xy) * wheel_region.z;
	vec2 border = min(uv, 1.0 - uv);
	float clearance = min(border.x, border.y);
	if (clearance <= 0.0) return vec4(0.0);
	vec4 encoded = textureLod(wheel_marks, uv, 0.0);
	vec2 lay = encoded.rg * 2.0 - encoded.a;
	// A half-alpha neutral vector can round to the adjacent UNORM8 code.
	// A dried stain or a splashed clod must not keep tugging on the tips.
	if (dot(lay, lay) < 0.000064) lay = vec2(0.0);
	return vec4(lay, encoded.ba) * smoothstep(0.0, 0.045, clearance);
}

// Upward highlights on a packed lip and a darker, rougher base in the cut.
// The local derivative of the coverage field describes relief only.
void wheel_finish(vec2 xz, vec2 dx, vec2 dy, mat3 view_rotation, bool display_rgb,
		inout vec3 pigment, inout vec3 view_normal, inout float roughness) {
	vec4 mark = wheel_impression(xz);
	float pixel = max(length(dx), length(dy));
	float coverage = mark.a * (1.0 - smoothstep(0.030, 0.095, pixel));
	if (coverage <= 0.001) return;
	vec3 soil = display_rgb ? vec3(0.33, 0.214, 0.122) : vec3(0.089, 0.038, 0.014);
	pigment = mix(pigment * (1.0 - 0.33 * coverage), soil, 0.88 * min(mark.b, coverage));
	roughness = mix(roughness, 0.57, mark.b);
	vec2 offset = vec2(wheel_region.w, 0.0);
	vec2 lip = vec2(wheel_impression(xz + offset).a - wheel_impression(xz - offset).a,
		wheel_impression(xz + offset.yx).a - wheel_impression(xz - offset.yx).a);
	vec2 lean = (lip * 0.48 + mark.rg * 0.14) * (coverage / mark.a);
	view_normal = normalize(view_normal + view_rotation * vec3(lean.x, 0.0, lean.y));
}

vec3 wheel_blade_color(vec3 blade, float soil, bool display_rgb) {
	return mix(blade, display_rgb ? vec3(0.37, 0.252, 0.133) : vec3(0.113, 0.052, 0.016), soil);
}

// Exposed tips wipe the tyre first. A folded leaf also picks up soil low
// on its stem. Pigment survives after the pressure vector has faded.
float wheel_blade_soil(float deposit, float pressure, float fraction) {
	float exposed = smoothstep(0.04, 0.84, fraction);
	return deposit * mix(0.32 + 0.32 * pressure, 1.0, exposed);
}

// Return the fraction of the movement budget left for wind and rotor wash.
float wheel_lean(mat4 model, float root_y, float height, float fraction,
		inout vec3 pos, inout vec3 normal, out float mud) {
	vec2 xz = (model * vec4(pos.x, root_y, pos.z, 1.0)).xz;
	vec4 mark = wheel_impression(xz);
	float amount = min(1.0, length(mark.rg));
	mud = wheel_blade_soil(mark.b, amount, fraction);
	if (amount > 0.001) {
		vec2 dir = (transpose(mat3(model)) * vec3(mark.r, 0.0, mark.g)).xz;
		vec2 shear = dir * (0.12 * amount / max(length(dir), 0.0001));
		pos.xz += shear * height * fraction;
		float scale_y = 1.0 - 0.78 * amount;
		pos.y = mix(root_y, pos.y, scale_y);
		normal.y = (normal.y - dot(normal.xz, shear)) / scale_y;
		normal = normalize(normal);
	}
	return 1.0 - amount;
}
