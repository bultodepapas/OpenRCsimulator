shader_type spatial;
render_mode cull_disabled;

// V70 Abisal. Project onto the neutral airframe so control surfaces retain
// their own ink when deflected. The five charts share one atlas per channel.
uniform mat4 paint_to_model;
uniform int part = 7;
uniform vec4 cut;
uniform bool fine_detail;
uniform sampler2D albedo_texture : source_color, filter_linear_mipmap_anisotropic, repeat_disable;
uniform sampler2D detail_texture : filter_linear_mipmap, repeat_disable;
varying vec3 chart;
varying vec4 cell;
varying float dorsal;

void vertex() {
	vec3 rest = (paint_to_model * vec4(VERTEX, 1.0)).xyz;
	float span = abs(rest.x);
	float aft = rest.z - (cut.x == 1.0 ? span * cut.z : 0.0);
	vec3 p = vec3(aft, span, rest.y) / 0.206 + vec3(cut.y, 0.0, 1.27);
	dorsal = 0.0;
	chart.z = 0.0;
	if (cut.x == 0.0) {
		cell = vec4(0, 2048, 2176, 1024);
		chart = vec3(p.x * 0.141443 + 0.417256, p.z * 1.388889 - 1.263889, rest.x / 0.206 * 1.388889 + 0.5);
		dorsal = abs(normalize(mat3(paint_to_model) * NORMAL).y);
	} else if (cut.x == 1.0) {
		cell = vec4(0, 0, 2048, 2048);
		chart.xy = vec2(p.x * 0.5 + 0.725, p.y * 0.2 / cut.w);
	} else if (cut.x == 2.0) {
		cell = vec4(2048, 1024, 2048, 1024);
		chart.xy = vec2(p.x * 0.763359 - 2.244275, rest.x / 0.206 * 0.598802);
	} else {
		cell = vec4(2048, 0, 2048, 1024);
		chart.xy = vec2(p.x * 0.631712 - 1.874921, p.z * 0.78125 - 1.0);
	}
}

// The cooker extrudes 16 pixels around each full-size chart.
vec2 atlas(vec2 uv, vec4 bounds) {
	vec2 local = clamp(vec2(uv.x, 1.0 - uv.y), vec2(0.0), vec2(1.0));
	return (bounds.xy + 16.0 + local * (bounds.zw - 32.0)) / vec2(4096.0, 3072.0);
}

void fragment() {
	// The stabilizer spans both halves in one loft. Fold after interpolation.
	vec2 uv = atlas(vec2(chart.x, cut.x == 2.0 ? abs(chart.y) : chart.y), cell);
	vec4 ink = texture(albedo_texture, uv);
	vec4 signals = vec4(0.0);
	if (fine_detail) {
		signals = texture(detail_texture, uv);
	}
	if (cut.x == 0.0) {
		vec2 back = atlas(chart.xz, vec4(2176, 2048, 1920, 1024));
		float weight = smoothstep(0.45, 0.78, dorsal);
		ink = mix(ink, texture(albedo_texture, back), weight);
		if (fine_detail) {
			signals = mix(signals, texture(detail_texture, back), weight);
		}
	}
	vec3 cyan = vec3(0.05951, 0.7991, 0.67954);
	vec3 violet = vec3(0.31399, 0.41254, 1.0);
	ALBEDO = ink.rgb;
	METALLIC = 0.032;
	SPECULAR = 0.45;
	if (fine_detail) {
		CLEARCOAT = 0.18;
		CLEARCOAT_ROUGHNESS = 0.257;
		EMISSION = signals.g * 1.34 * cyan + signals.b * 0.48 * violet;
		ROUGHNESS = clamp(signals.a, 0.176, 0.59);
		// Surface gradient in view space. The film mesh has no chart tangents.
		vec3 dx = dFdx(VERTEX);
		vec3 dy = dFdy(VERTEX);
		vec3 rx = cross(dy, NORMAL);
		vec3 ry = cross(NORMAL, dx);
		float det = dot(dx, rx);
		vec3 grad = dFdx(signals.r) * rx + dFdy(signals.r) * ry;
		NORMAL = normalize(NORMAL - 0.00029 * 0.31 * sign(det) * grad / max(abs(det), 1e-9));
	} else {
		EMISSION = ink.a * 1.34 * mix(cyan, violet, smoothstep(0.02, 0.11, ink.b - ink.g));
		ROUGHNESS = 0.34;
	}
}
