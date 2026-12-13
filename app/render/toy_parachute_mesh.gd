extends RefCounted
## Immutable, meter-scale shapes. The seam and its suspension line use the same
## rim point in every pose, so they stay joined under every weighted blend.

const PANELS := 8
const STEPS := 4
const RINGS := 10
enum Pose { PACK, STREAM, OPEN, BUNDLE, DRAPED }

# UV.x counts continuous panel widths. Fade stitches before they alias, and
# average the alternating colors where even the broad panels are subpixel.
const FABRIC := """
shader_type spatial;
render_mode cull_disabled;
uniform vec4 primary : source_color;
uniform vec4 secondary : source_color;
uniform float lantern = 0.0;
void fragment() {
	float footprint = fwidth(UV.x);
	float seam = abs(fract(UV.x + 0.5) - 0.5);
	float panel = mod(floor(UV.x), 2.0);
	panel = mix(panel, 0.5, smoothstep(0.28, 1.0, footprint));
	vec3 cloth = mix(primary.rgb, secondary.rgb, panel);
	float thread = (1.0 - smoothstep(0.008, 0.024, seam)) * (1.0 - smoothstep(0.01, 0.1, footprint));
	float hem = smoothstep(0.939, 0.956, UV.y) - smoothstep(0.98, 1.0, UV.y);
	ALBEDO = mix(cloth * (1.0 - 0.32 * thread), secondary.rgb, hem * 0.78);
	ROUGHNESS = 0.86;
	if (!FRONT_FACING) {
		ALBEDO *= 0.83;
		EMISSION = vec3(1.0, 0.73, 0.39) * (0.1 + cloth) * lantern * (1.0 - smoothstep(0.1, 1.0, UV.y));
	}
}
"""


static func _point(d: float, pose: int, panel: float, t: float) -> Vector3:
	var a := panel * TAU / PANELS
	var spoke := Vector3(cos(a), 0, sin(a))
	var lobe := sin(PI * panel) ** 2
	var radius := sin(0.5 * PI * t)
	var fold := 0.72 + 0.28 * lobe
	match pose:
		Pose.STREAM:
			return spoke * (0.061 * d * radius * fold) + Vector3.UP * (0.03 + d * (1.06 - 0.37 * t))
		Pose.OPEN:
			var crown := 0.31 * cos(0.5 * PI * t) - 0.038 * exp(-65.0 * t * t)
			var rim := 0.5 * radius * (0.938 + 0.062 * lobe)
			return spoke * (d * rim) + Vector3.UP * (0.03 + d * (0.58 + crown + 0.023 * lobe * radius))
		Pose.DRAPED:
			var pleat := d * radius * (0.23 + 0.07 * lobe)
			var lift := d * (0.076 * (1.0 - t) + 0.028 * lobe * radius)
			return Vector3(0.42 * d + spoke.x * pleat, -0.032 + lift, 0.73 * spoke.z * pleat)
		Pose.BUNDLE:
			return Vector3(0.053, -0.032 + 0.03 * (1.0 - t), 0) + spoke * (0.02 * radius * fold)
		_:
			return spoke * (0.018 * radius * fold) + Vector3.UP * (0.03 + 0.028 * (1.0 - t))


static func _shape(d: float, pose: int, lines: bool) -> Array:
	var vertices := PackedVector3Array()
	var normals := PackedVector3Array()
	var indices := PackedInt32Array()
	var uv := PackedVector2Array()
	if lines:
		for i in PANELS:
			var a := i * TAU / PANELS
			var start := Vector3(0.015 * cos(a), 0.018, 0.015 * sin(a))
			var end := _point(d, pose, i, 1.0)
			var slack := 0.0
			if pose == Pose.DRAPED or pose == Pose.BUNDLE:
				slack = 0.024
			var middle := (start + end) * 0.5 + Vector3.DOWN * slack
			vertices.append_array(PackedVector3Array([start, middle, middle, end]))
	else:
		var columns := PANELS * STEPS + 1
		for row in RINGS + 1:
			var t := float(row) / RINGS
			for col in columns:
				var u := float(col) / STEPS
				vertices.append(_point(d, pose, u, t))
				var normal := Vector3.UP
				if row > 0:
					var across := _point(d, pose, u + 0.01, t) - _point(d, pose, u - 0.01, t)
					var along := _point(d, pose, u, t + 0.01) - _point(d, pose, u, t - 0.01)
					normal = across.cross(along).normalized()
				normals.append(normal)
				if pose != Pose.PACK:
					continue
				uv.append(Vector2(u, t))
				if col == 0 or row == 0:
					continue
				var k := row * columns + col
				indices.append_array(PackedInt32Array([k - columns - 1, k - 1, k]))
				if row > 1:
					indices.append_array(PackedInt32Array([k - columns - 1, k, k - columns]))
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = vertices
	if not lines:
		arrays[Mesh.ARRAY_NORMAL] = normals
		if pose == Pose.PACK:
			arrays[Mesh.ARRAY_TEX_UV] = uv
			arrays[Mesh.ARRAY_INDEX] = indices
	return arrays


static func build(diameter: float, lines: bool) -> ArrayMesh:
	var result := ArrayMesh.new()
	result.blend_shape_mode = Mesh.BLEND_SHAPE_MODE_NORMALIZED
	var shapes: Array[Array] = []
	for pose in [Pose.STREAM, Pose.OPEN, Pose.BUNDLE, Pose.DRAPED]:
		result.add_blend_shape(Pose.keys()[pose])
		shapes.append(_shape(diameter, pose, lines))
	var geometry := Mesh.PRIMITIVE_LINES if lines else Mesh.PRIMITIVE_TRIANGLES
	result.add_surface_from_arrays(geometry, _shape(diameter, Pose.PACK, lines), shapes)
	# Some renderers only inspect the packed base pose for culling.
	var span := diameter * 1.2
	result.custom_aabb = AABB(Vector3(-span, -0.04, -span), Vector3(2 * span, span + 0.08, 2 * span))
	return result
