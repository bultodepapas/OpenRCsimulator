// One quad per swept section in field coordinates. Encode direction in RG,
// transferred soil in B and pressure in A. The viewport blends in premultiplied form.
shader_type canvas_item;
render_mode unshaded, blend_mix;

uniform float elapsed;
uniform bool belt;
uniform float tread_detail;
varying vec2 along;
varying vec2 local;
varying vec4 patch_data;
varying vec4 response;

void vertex() {
	local = VERTEX;
	along = normalize(MODEL_MATRIX[1].xy);
	patch_data = INSTANCE_CUSTOM;
	response = COLOR;
}

void fragment() {
	float age = max(elapsed - patch_data.x, 0.0);
	float lateral = abs(local.x) * 2.0;
	float turn = patch_data.y + (local.y + 0.5) * patch_data.z;
	float slide = response.z;
	float depth = response.x;
	float wet = response.y * (1.0 - smoothstep(0.0, 10.0, age));
	float stain = patch_data.w;
	float blades = step(0.75, response.w);
	float soil = step(0.25, response.w) - blades;
	// A loaded skid can expose roots. Ordinary rolling lets the blades recover.
	float torn = blades * smoothstep(0.53, 1.0, slide) * depth;
	stain = max(stain, 0.54 * torn);
	float lay = mix(1.0, 1.0 - smoothstep(0.0, 6.0, age), blades);
	float fade = 1.0 - smoothstep(20.0, 30.0, age);
	float pitch = turn + (belt ? 0.0 : 0.52 * lateral + step(0.0, local.x) * 0.45);
	float band = smoothstep(-0.32, 0.22, cos(TAU * pitch));
	float block = belt ? 1.0 : smoothstep(0.02, 0.17, abs(lateral - 0.58));
	float detail = tread_detail * (1.0 - slide) * (1.0 - smoothstep(0.28, 0.56, fwidth(pitch)));
	float tread = mix(0.73, 0.41 + 0.59 * band * block, detail);
	float edge = 1.0 - smoothstep(0.68, 1.0, lateral);
	// Strong shear smooths out tread blocks and cuts the centre more deeply.
	// Shape the sides on loose soil only. These gradients feed wheel_finish.
	float trench = soil * depth * slide * (1.0 - smoothstep(0.52, 0.86, lateral));
	float lip = soil * slide * smoothstep(0.68, 0.90, lateral) * (1.0 - smoothstep(0.90, 1.0, lateral));
	float imprint = fade * edge * tread * max(stain, max(wet, depth * lay));
	imprint = clamp(imprint + fade * (0.28 * trench + 0.18 * lip), 0.0, 1.0);
	// Negative phase identifies a splashed stain. Leave surrounding blades upright.
	if (patch_data.y < 0.0) {
		float spot = length(local * vec2(1.0 + 0.48 * local.y, 1.0));
		imprint = fade * (1.0 - smoothstep(0.21, 0.47, spot)) * stain;
		lay = 0.0;
	}
	COLOR = vec4(0.5 + 0.5 * along * lay, stain, imprint);
}
