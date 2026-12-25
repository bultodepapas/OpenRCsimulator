// The sky without clouds, sun disc or moon. sky.gdshader draws it, and a mountain fades into it (ridge_haze.gdshader),
// because the air in front of a high ridge is no brighter than the sky behind it. The shader around this declares
// haze_lin, sun_dir, daylight_relief and haze(direction), the colour of the air just above the horizon.
uniform vec3 zenith_lin = vec3(0.076, 0.138, 0.287);
uniform float gradient_curve = 2.6;
uniform sampler2D column_view : filter_linear, repeat_disable; // scattered sky (weather/daylight_column.gd): Rayleigh, Mie, multiple
uniform float column_scale = 0.0;
uniform float column_weight = 1.0;
uniform vec4 dusk = vec4(0.0); // LGT-34, twilight.gd: toward the sun on the ground plane, height of the shadow's edge (radians), strength

// LGT-34: the sky opposite a sun that has set. Low down the shadow of the Earth, blue-grey. Above it the last sunlight in
// the air, pink. The two colours are the atmosphere model's (research/dynamic-lighting/twilight_arch.py), at about half its
// contrast, because Koomen (1952) measured less.
vec3 opposite_dusk(vec3 v) {
	float opposite = -dot(v.xz, dusk.xy) / max(length(v.xz), 1e-4);
	float edge = dusk.z * max(opposite, 0.0);
	float lit = smoothstep(-0.6, 1.0, (v.y - edge) / (0.5 * edge + 0.025));
	float belt = exp(-max(v.y - edge, 0.0) / (0.09 + 0.7 * dusk.z));
	vec3 tint = mix(vec3(0.72, 0.85, 1.06), 1.0 + vec3(1.15, 0.42, 0.38) * belt, lit);
	// The horizon itself keeps the colour of the haze.
	return mix(vec3(1.0), tint, dusk.w * smoothstep(-0.2, 0.7, opposite) * smoothstep(0.0, 0.04, v.y));
}

vec3 clear_sky(vec3 v) {
	float y = max(v.y, 0.0);
	vec3 col = mix(haze(v), zenith_lin, 1.0 - pow(1.0 - y, gradient_curve));
	if (dusk.w > 0.0) col *= opposite_dusk(v);
	if (column_scale > 0.0 && y > 0.0) {
		float row = (y * 47.0 + 0.5) / 48.0;
		float mu = clamp(dot(v, sun_dir), -1.0, 1.0);
		float phase_r = 0.75 * (1.0 + mu * mu);
		const float g = 0.76;
		float phase_m = (1.0 - g * g) / pow(1.0 + g * g - 2.0 * g * mu, 1.5);
		vec3 source = textureLod(column_view, vec2(1.0 / 6.0, row), 0.0).rgb * phase_r
				+ textureLod(column_view, vec2(0.5, row), 0.0).rgb * phase_m
				+ textureLod(column_view, vec2(5.0 / 6.0, row), 0.0).rgb;
		vec3 radiance = source * (column_scale / (4.0 * PI));
		float path = smoothstep(0.0, 0.12, y);
		if (daylight_relief > 0.0) {
			// Ease out of the exact fog colour without a hard upper edge.
			path = 1.0 - exp(-19.0 * y);
			// Roll the aerosol peak off against local haze energy. Applying
			// this to the sky only leaves the solar image and camera exposure
			// independent. Keep some HDR headroom right around the disc.
			float low = 1.0 - smoothstep(0.14, 0.47, sun_dir.y); // low_sun_weight() in cloud_relief.gdshaderinc
			float core = exp(215.0 * (mu - 1.0));
			float white = max(0.00001, haze_lin.g) * (1.90 + 4.8 * core);
			float peak = max(radiance.r, max(radiance.g, radiance.b));
			radiance /= 1.0 + max(peak / white - 0.38, 0.0);
			float fill = mix(0.60, 0.35, smoothstep(0.02, 0.48, y));
			fill *= 1.0 - 0.80 * smoothstep(0.72, 0.995, mu);
			radiance = mix(radiance, col, fill);
			// Cool skylight above the long, amber path towards a low sun.
			float belt = smoothstep(0.32, 1.0, mu) * exp(-3.2 * max(y - sun_dir.y, 0.0));
			vec3 tint = mix(vec3(0.74, 0.79, 1.05), vec3(1.43, 0.67, 0.31), belt);
			radiance *= mix(vec3(1.0), tint, low * (1.0 - 0.60 * core));
		}
		vec3 daylight = mix(haze(v), radiance, path);
		col = mix(col, daylight, column_weight);
	}
	return col;
}
