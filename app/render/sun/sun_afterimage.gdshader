// SUN-03 (docs/plans/sun.md). Ours, MIT. Optional loss of acuity under the HUD.
// The screen texture is the finished 3D image in display space.
shader_type canvas_item;
render_mode unshaded;

uniform sampler2D screen_texture : hint_screen_texture, filter_linear_mipmap;
uniform vec4 patches[8];  // centre (screen uv), radius (fraction of screen height), masking
uniform float lit[8];     // 1 while the sun still lights the patch
uniform vec3 tint;
uniform float max_mask;

void fragment() {
	float aspect = SCREEN_PIXEL_SIZE.y / SCREEN_PIXEL_SIZE.x;
	float clear = 1.0;
	float radius = 0.0;
	float light = 0.0;
	float weight = 0.0;
	for (int i = 0; i < 8; i++) {
		vec4 p = patches[i];
		if (p.w <= 0.0) {
			continue;
		}
		vec2 d = (SCREEN_UV - p.xy) * vec2(aspect, 1.0) / max(p.z, 1e-4);
		float r2 = dot(d, d);
		// A soft Gaussian without a flat centre. Fade to zero inside the bounded draw.
		float m = p.w * exp(-0.85 * r2) * (1.0 - smoothstep(9.0, 16.0, r2));
		// Composite within a single opacity budget, even after repeated passes.
		clear *= 1.0 - m / max_mask;
		light += lit[i] * m;
		weight += m;
		radius = max(radius, p.z);
	}
	float lod = log2(max(0.5 * radius / SCREEN_PIXEL_SIZE.y, 1.0));
	vec3 blurred = textureLod(screen_texture, SCREEN_UV, lod).rgb;
	vec3 shade = mix(tint, vec3(1.0), light / max(weight, 1e-6));
	COLOR = vec4(blurred * shade, max_mask * (1.0 - clear));
}
