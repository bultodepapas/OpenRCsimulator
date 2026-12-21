// Project five charts in the neutral pose to anchor ink on deflected controls.
#include "res://assets/vehicle-paints/mega-stick/film.gdshaderinc"
uniform int part = 7;
uniform sampler2D albedo_texture : source_color, filter_linear_mipmap_anisotropic, repeat_disable;
#ifndef SIMPLE_FILM
uniform sampler2D detail_texture : filter_linear_mipmap, repeat_disable;
#endif
varying vec3 chart;
varying vec4 cell;
varying float forward_facing;

void vertex() {
	vec3 rest = film_position(VERTEX);
	float span = abs(rest.x);
	vec3 p = vec3(rest.z, span, rest.y) / 0.206 + vec3(cut.y, 0.0, 1.27);
	forward_facing = 0.0;
	chart.z = 0.0;
	if (cut.x == 0.0) {
		cell = vec4(0, 2048, 2176, 1024);
		chart = vec3(p.x * 0.141443 + 0.417256, p.z * 1.388889 - 1.263889, rest.x / 0.206 * 1.388889 + 0.5);
		vec3 normal = normalize(mat3(paint_to_model) * NORMAL);
		forward_facing = -normal.z;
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

void sample_projected_charts(vec2 projected, float side_limit, out vec4 ink, out vec4 signals) {
	// The stabilizer spans both halves in one loft. Fold after interpolation.
	if (cut.x == 2.0) { projected.y = abs(projected.y); }
	vec2 uv = atlas(projected, cell);
	ink = texture(albedo_texture, uv);
#ifdef SIMPLE_FILM
	signals = vec4(0.0);
#else
	signals = texture(detail_texture, uv);
#endif
	if (cut.x == 0.0) {
		vec2 back = atlas(chart.xz, vec4(2176, 2048, 1920, 1024));
		// Shared corners on the aft box have smoothed lighting normals. Use
		// the actual face for projection, undoing the longitudinal UV scale.
		vec3 local = chart * vec3(1.388889 / 0.141443, 1.0, 1.0);
		vec3 face = cross(dFdx(local), dFdy(local));
		float vertical = abs(face.y) / max(length(face), 1e-12);
		float weight = smoothstep(side_limit, 0.78, vertical);
		ink = mix(ink, texture(albedo_texture, back), weight);
#ifndef SIMPLE_FILM
		signals = mix(signals, texture(detail_texture, back), weight);
#endif
	}
}

#ifndef SIMPLE_FILM
// Surface relief uses derivatives of the final projection.
vec3 film_normal(vec3 position, vec3 normal, float relief, float height) {
	// Surface gradient in view space. The film mesh has no chart tangents.
	vec3 dx = dFdx(position);
	vec3 dy = dFdy(position);
	vec3 rx = cross(dy, normal);
	vec3 ry = cross(normal, dx);
	float det = dot(dx, rx);
	vec3 grad = dFdx(relief) * rx + dFdy(relief) * ry;
	return normalize(normal - height * sign(det) * grad / max(abs(det), 1e-9));
}
#endif
