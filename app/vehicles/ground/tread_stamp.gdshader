// One quad per swept section in field coordinates. Encode weighted lay in
// RG, deposited soil in B and coverage in A.
shader_type canvas_item;
render_mode unshaded, blend_mix;
#include "res://render/runway_grass_pattern.gdshaderinc"

uniform float elapsed;
uniform vec4 stages;
uniform bool older;
uniform int split;
uniform int capacity;
varying float retention;
uniform bool belt;
uniform float tread_detail;
varying vec2 along;
varying vec2 local;
varying vec2 field_xz;
varying vec4 patch_data;
varying vec4 response;

void vertex() {
	// The two range draws share one ring. Collapse the other range before
	// rasterization and fade the oldest 64 sections before their reuse.
	bool prefix = INSTANCE_ID < split;
	float age = elapsed - INSTANCE_CUSTOM.x;
	// New stains can keep the ring alive long after a dry pass has vanished.
	bool clean_grass = COLOR.a > 0.75 && COLOR.b <= 0.5 && INSTANCE_CUSTOM.w == 0.0;
	float life = clean_grass ? (COLOR.g > 0.0 ? stages.y : stages.x) : stages.w;
	if (prefix == older || age >= life) {
		VERTEX = vec2(0.0);
	}
	int behind = split - 1 - INSTANCE_ID + (prefix ? 0 : capacity);
	retention = smoothstep(0.0, 64.0, float(capacity - behind));
	local = VERTEX;
	field_xz = (MODEL_MATRIX * vec4(VERTEX, 0.0, 1.0)).xy;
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
	float wet = response.y * (1.0 - smoothstep(0.0, stages.y, age));
	float stain = patch_data.w;
	float blades = step(0.75, response.w);
	float soil = step(0.25, response.w) - blades;
	// A loaded skid can expose roots. Ordinary rolling lets the blades recover.
	float torn = blades * smoothstep(0.53, 1.0, slide) * depth;
	stain = max(stain, 0.54 * torn);
	float lay = mix(1.0, 1.0 - smoothstep(0.0, stages.x, age), blades);
	float fade = 1.0 - smoothstep(stages.z, stages.w, age);
	float pitch = turn + (belt ? 0.0 : 0.52 * lateral + step(0.0, local.x) * 0.45);
	float band = smoothstep(-0.32, 0.22, cos(TAU * pitch));
	float block = belt ? 1.0 : smoothstep(0.02, 0.17, abs(lateral - 0.58));
	float detail = tread_detail * (1.0 - slide) * (1.0 - smoothstep(0.28, 0.56, fwidth(pitch)));
	float tread = mix(0.73, 0.41 + 0.59 * band * block, detail);
	// The transverse shoe pitch can already be subpixel while its central
	// lug and two outer pads still resolve across the width of the belt.
	float filter_width = max(0.035, fwidth(local.x));
	if (belt) {
		float channel = 1.0 - smoothstep(0.11 - filter_width, 0.11 + filter_width, abs(lateral - 0.28));
		tread *= 1.0 - 0.72 * channel * (1.0 - slide) * (1.0 - smoothstep(0.11, 0.25, filter_width));
	}
	float edge = 1.0 - smoothstep(0.68, 1.0, lateral);
	// Strong shear smooths out tread blocks and cuts the centre more deeply.
	// Shape the sides on loose soil only. These gradients feed wheel_finish.
	float trench = soil * depth * slide * (1.0 - smoothstep(0.52, 0.86, lateral));
	float lip = soil * slide * smoothstep(0.68, 0.90, lateral) * (1.0 - smoothstep(0.90, 1.0, lateral));
	// A loaded skid smears to the shoulders of the contact patch. Keep the
	// tread gaps on a rolling tyre and the straight bars on a belt.
	float scrub = blades * slide * depth;
	edge = mix(edge, 1.0 - smoothstep(0.84, 1.0, lateral), scrub);
	if (blades > 0.0 && stain > 0.0 && tread_detail > 0.5 && patch_data.y >= 0.0) {
		// Break up the wipe at the same 4 cm crowns as the standing blades.
		// Only thin the incoming deposit. A dry track cannot generate pigment.
		vec3 clump = runway_clump(field_xz);
		float catchment = smoothstep(0.19, 0.73, clump.y + 0.28 * (clump.x - 0.5));
		stain *= mix(0.38 + 0.16 * slide, 1.0, catchment);
	}
	float footprint = edge * tread;
	float pressure = depth * lay;
	float imprint = footprint * max(stain, max(wet, pressure));
	imprint = clamp(imprint + 0.28 * trench + 0.18 * lip, 0.0, 1.0);
	// The canvas multiplies RGB by alpha. Normalize the two independent
	// signals first so pigment neither flattens the grass nor fades twice
	// as the blades stand back up. Keep the original soil and deck relief.
	float bend = mix(imprint, footprint * pressure, blades);
	float deposit = footprint * stain;
	if (patch_data.y < 0.0) {
		float spot = length(local * vec2(1.0 + 0.48 * local.y, 1.0));
		imprint = (1.0 - smoothstep(0.21, 0.47, spot)) * stain;
		bend = 0.0;
		deposit = imprint;
	}
	float inv_coverage = 1.0 / max(imprint, 0.0001);
	COLOR = vec4(0.5 + 0.5 * along * (bend * inv_coverage), deposit * inv_coverage, imprint * fade * retention);
}
