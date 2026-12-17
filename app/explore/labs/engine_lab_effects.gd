## XPL-06 / XPL-07: the engine lab's 3D effects under the lab stage (model frame, metres).
## Every effect is a pure function of the crank angle and the operating point, so stepping, scrubbing and
## captures repeat: gas and fuel parcels ride CPU-filled MultiMesh conveyors whose advance is the cumulative
## flow table of their stream; the cylinder gas columns use a shader driven only by uniforms (no TIME).
## Positions come from the pack's measured lab data and part seats; the routing through passages the model does
## not contain (transfer ducts, impulse channel, muffler interior) is illustrative.
extends RefCounted

const Model := preload("res://explore/labs/engine_lab_model.gd")

const FRESH := Color(0.25, 0.72, 1.0)
const AIR := Color(0.82, 0.9, 1.0)
const FUEL := Color(1.0, 0.7, 0.12)
const BURNT := Color(0.42, 0.36, 0.32)
const FLAME := Color(1.0, 0.62, 0.18)
const EXHAUST_HOT := Color(1.0, 0.42, 0.12)
const EXHAUST_COOL := Color(0.6, 0.58, 0.56)
const SPARK := Color(0.75, 0.85, 1.0)
const GLOW_COLORS := {
	"ignition": Color(1.0, 0.9, 0.25), "mechanical": Color(0.9, 0.92, 1.0), "intake": Color(0.3, 0.8, 1.0),
	"exhaust": Color(1.0, 0.5, 0.15), "fuel": Color(1.0, 0.72, 0.15), "combustion": Color(1.0, 0.55, 0.2),
}
const COLUMN_SHADER := """
shader_type spatial;
render_mode unshaded, cull_back, depth_test_disabled, blend_mix;
uniform vec4 fresh_color : source_color = vec4(0.25, 0.72, 1.0, 1.0);
uniform vec4 burnt_color : source_color = vec4(0.42, 0.36, 0.32, 1.0);
uniform vec4 flame_color : source_color = vec4(1.0, 0.62, 0.18, 1.0);
uniform float front = 0.0;
uniform float mixing = 0.0;
uniform float fresh_mean = 0.0;
uniform float flame = 0.0;
uniform float heat = 0.0;
uniform float aspect = 1.0;
uniform float opacity = 0.5;
uniform float pressure = 0.0;
varying vec3 local_position;
void vertex() {
	local_position = VERTEX;
}
void fragment() {
	// u: 0 at the crown, 1 at the head; w: +1 on the wall opposite the exhaust, -1 on the exhaust side.
	float u = clamp(local_position.y + 0.5, 0.0, 1.0);
	float w = clamp(local_position.z, -1.0, 1.0);
	// Loop scavenging: fresh charge climbs the far wall, crosses the head and comes down to the exhaust.
	float a = atan(u - 0.5, w);
	float loop_position = a < -1.5708 ? 1.0 : clamp((a + 1.5708) / 4.7124, 0.0, 1.0);
	float layered = 1.0 - smoothstep(front - 0.1, front + 0.1, loop_position);
	layered *= step(0.001, front);
	float fresh = mix(layered, fresh_mean, mixing);
	vec3 color = mix(burnt_color.rgb, fresh_color.rgb, fresh);
	// The flame front: a sphere from the spark plug at the centre of the head face.
	vec3 p = vec3(local_position.x, (u - 1.0) * aspect, local_position.z);
	float burning = (1.0 - smoothstep(flame - 0.18, flame + 0.18, length(p))) * step(0.001, flame);
	vec3 hot = mix(burnt_color.rgb, flame_color.rgb * 1.6, heat);
	color = mix(color, hot, burning);
	color *= 0.85 + 0.35 * pressure;
	ALBEDO = color;
	ALPHA = opacity * (0.55 + 0.45 * max(fresh, burning * heat));
}
"""

var lab: Object # engine_lab.gd
var model: Model
var root: Node3D
var streams: Array = [] # Dictionary per stream
var columns: Array = [] # per cylinder {node, material, cylinder data}
var sparks: Array = [] # per cylinder {star, light, bead, lead: path}
var sensor_bead: MeshInstance3D
var sensor_path: Dictionary = {}
var crankcase: MeshInstance3D
var crankcase_material: StandardMaterial3D
var glow_copies: Dictionary = {} # part id -> Array[MeshInstance3D]
var glow_materials: Dictionary = {} # role -> StandardMaterial3D
var glow_sources: Dictionary = {} # copy -> source MeshInstance3D
var _particle_materials: Array = []
var transfer_cumulative := PackedFloat32Array()
const LUT := 96 # samples along each stream path
const COLOR_STEPS := 24
var xray := true
var size_scale := 1.0 # parcels shrink for close views (the carburettor)
var _density := 1.0
var show_columns := true


func _init(owner_lab: Object, stage: Node3D) -> void:
	lab = owner_lab
	model = lab.model
	root = Node3D.new()
	root.name = "EngineLabEffects"
	stage.add_child(root)
	_build_streams()
	_build_columns()
	_build_ignition()
	_build_crankcase()


func free_all() -> void:
	if root != null and is_instance_valid(root):
		root.queue_free()
	root = null
	streams = []
	columns = []
	sparks = []
	glow_copies = {}
	glow_sources = {}


## The pack's added part of a kind (lab data `added`), optionally by side and transfer normal sign.
func _added(kind: String, side := "", normal_sign := 0.0) -> Dictionary:
	for entry: Dictionary in model.data.get("added", []):
		if entry.kind != kind:
			continue
		if not side.is_empty() and str(entry.get("side", "")) != side:
			continue
		if normal_sign != 0.0 and signf(float(entry.get("normal", [0, 0, 0])[2])) != normal_sign:
			continue
		return entry
	return {}


func _v(values: Variant) -> Vector3:
	return Vector3(float(values[0]), float(values[1]), float(values[2]))


func _seat(id: String, fallback: Vector3) -> Vector3:
	var part: Dictionary = lab.explorer.by_id.get(id, {})
	return _v(part.seat) if part.has("seat") else fallback


## A point in one cylinder's frame: u along its axis from the crank axis, y up, dz toward the rear (+Z).
func _cyl(cylinder: Dictionary, u: float, y: float, dz: float) -> Vector3:
	return _v(cylinder.axis_origin) + _v(cylinder.axis) * u + Vector3(0.0, y, dz)


func _build_streams() -> void:
	var data: Dictionary = model.data
	var carb: Dictionary = data.get("carburettor", {})
	var axis := _v(carb.get("axis_point", [0.002, 0.0, -0.0113]))
	var ax := axis.x
	var az := axis.z
	var choke_y := float(carb.get("choke_y", -0.0897))
	var throttle_y := float(carb.get("throttle_y", -0.066))
	var venturi_y := float(carb.get("venturi", {}).get("y", -0.08)) if carb.get("venturi") is Dictionary else -0.08
	# Intake: air in through the carburettor, mixture through the reed valve into the crankcase.
	var intake_points := [Vector3(ax, -0.118, az), Vector3(ax, -0.103, az), Vector3(ax, choke_y, az),
		Vector3(ax, venturi_y, az), Vector3(ax, throttle_y, az), Vector3(ax, -0.050, az), Vector3(ax, -0.043, az),
		Vector3(ax, -0.034, az), Vector3(0.0, -0.020, -0.006), Vector3(0.0, -0.006, 0.0)]
	var intake_radius := [0.005, 0.006, 0.006, 0.0045, 0.0055, 0.005, 0.0045, 0.0045, 0.008, 0.010]
	_add_stream("intake", intake_points, intake_radius, 36, "intake", AIR, FRESH, 3, -1, "")
	# Fuel: tank line, pump, screen, inlet needle, metering chamber, then the main jet or the idle circuit.
	var fitting := _seat("carburador_racor", Vector3(-0.0223, -0.063, -0.0173))
	var feed := [fitting + Vector3(-0.03, 0.0, 0.0), fitting, _seat("wj71_diafragma_de_bomba", Vector3(0.004, -0.085, -0.028)),
		_seat("wj71_r6_tamiz_de_entrada", Vector3(-0.0021, -0.0894, 0.0014)),
		_seat("wj71_r6_aguja_de_entrada", Vector3(-0.0016, -0.085, 0.0031)),
		_seat("wj71_diafragma_de_dosificacion", Vector3(0.004, -0.085, 0.0054)),
		_seat("wj71_r7_inserto_del_surtidor_principal", Vector3(0.0109, -0.0811, -0.0146))]
	_add_stream("feed", feed, [0.0012], 22, "feed", FUEL, FUEL, -1, -1, "")
	var nozzle := _v(carb.get("main_nozzle", [0.0118, -0.0811, -0.015]))
	var main := [_seat("wj71_r7_inserto_del_surtidor_principal", Vector3(0.0109, -0.0811, -0.0146)),
		_seat("wj71_r7_punta_de_aguja_h", Vector3(0.0207, -0.079, -0.018)), nozzle,
		Vector3(ax + 0.003, venturi_y + 0.006, az), Vector3(ax, throttle_y, az), Vector3(ax, -0.050, az)]
	_add_stream("main", main, [0.0012, 0.0012, 0.0015, 0.004, 0.006, 0.006], 22, "main", FUEL, FUEL, -1, -1, "")
	var low := _seat("wj71_r7_punta_de_aguja_l", Vector3(0.0207, -0.070, -0.018))
	var idle := [_seat("wj71_diafragma_de_dosificacion", Vector3(0.004, -0.085, 0.0054)), low,
		Vector3(ax + 0.0095, throttle_y + 0.0015, az - 0.002), Vector3(ax + 0.004, throttle_y + 0.006, az),
		Vector3(ax, -0.050, az)]
	_add_stream("idle", idle, [0.0012, 0.0012, 0.0012, 0.004, 0.006], 16, "idle", FUEL, FUEL, -1, -1, "")
	# Crankcase pulses reach the pump through the added impulse line (hose centreline from the pack).
	var pump := _seat("wj71_diafragma_de_bomba", Vector3(0.004, -0.085, -0.028))
	var hose: Dictionary = _added("impulse_hose")
	var impulse: Array = [Vector3(0.002, -0.030, -0.022)]
	for p: Variant in hose.get("path", [[0.012, -0.046, -0.026], [0.012, -0.072, -0.0295]]):
		impulse.append(_v(p))
	impulse.append(pump + Vector3(0.0, 0.0, -0.0015))
	_add_stream("impulse", impulse, [0.0008], 10, "impulse", FRESH, FRESH, -1, -1, "")
	for cylinder: Dictionary in data.get("cylinders", []):
		var side := str(cylinder.side)
		for port: Dictionary in cylinder.ports:
			if port.kind != "transfer":
				continue
			var n := signf(float(port.normal[2]))
			var pu: float = 0.5 * (float(port.top) + float(port.bottom))
			# Up the added transfer passage (the cast channel's centreline), through the window, round the loop.
			var passage: Dictionary = _added("transfer_passage", side, n)
			var path: Array = [_cyl(cylinder, 0.016, 0.0, n * 0.020)]
			var radii: Array = [0.005]
			for p: Variant in passage.get("path", []):
				path.append(_v(p))
				radii.append(0.0019)
			if passage.is_empty():
				path += [_cyl(cylinder, 0.034, 0.0, n * 0.027), _cyl(cylinder, 0.058, 0.0, n * 0.027), _cyl(cylinder, pu, 0.0, n * 0.022)]
				radii += [0.0025, 0.0025, 0.0025]
			var gate := path.size()
			path += [_cyl(cylinder, pu + 0.006, 0.009, n * 0.009), _cyl(cylinder, 0.088, 0.017, n * 0.002),
				_cyl(cylinder, model.head - 0.002, 0.006, 0.0), _cyl(cylinder, 0.096, -0.012, 0.0),
				_cyl(cylinder, 0.082, -0.018, 0.0)]
			radii += [0.0025, 0.0025, 0.0025, 0.0025, 0.0025]
			_add_stream("transfer_%s_%d" % [side, int(n)], path, radii, 18, "transfer", FRESH, FRESH, 3, gate, side)
		var exhaust_port: Dictionary = {}
		for port: Dictionary in cylinder.ports:
			if port.kind == "exhaust":
				exhaust_port = port
		var eu: float = 0.5 * (float(exhaust_port.get("top", 0.078)) + float(exhaust_port.get("bottom", 0.063)))
		var gasket := _v(cylinder.exhaust_gasket)
		var body := _v(cylinder.muffler_body)
		var outlet := _v(cylinder.muffler_outlet)
		var out_dir := _v(cylinder.axis)
		var exhaust: Array = [_cyl(cylinder, model.head - 0.003, 0.002, 0.0), _cyl(cylinder, 0.088, -0.012, 0.0),
			_cyl(cylinder, eu + 0.002, -0.019, 0.0), _cyl(cylinder, eu, -0.028, 0.0), gasket]
		var radii: Array = [0.003, 0.003, 0.003, 0.004, 0.004]
		# Through the added muffler interior: stub, inlet pipe, first chamber, baffle holes, second chamber, outlet pipe.
		var muffler: Array = _added("muffler_outlet", side).get("path", [])
		if muffler.size() >= 8:
			var widths := [0.004, 0.0035, 0.0045, 0.009, 0.003, 0.008, 0.0032, 0.0028]
			for k in range(1, muffler.size()):
				exhaust.append(_v(muffler[k]))
				radii.append(widths[mini(k, widths.size() - 1)])
			exhaust.append(_v(muffler[-1]) + out_dir * 0.03 + Vector3(0.0, -0.008, 0.0))
		else:
			exhaust += [gasket + Vector3(0.0, -0.012, 0.0), body, body.lerp(outlet, 0.6), outlet, outlet + out_dir * 0.035]
			radii += [0.006, 0.010, 0.009, 0.003]
		radii.append(0.008)
		_add_stream("exhaust_" + side, exhaust, radii, 32, "exhaust", EXHAUST_HOT, EXHAUST_COOL, 3, 3, side)


## A conveyor of `count` parcels along `points`. color_from -> color_to blends after point `blend_at` (or along
## the whole path when -1); parcels before point `gate_until` (in-cylinder) show only while their port is open.
func _add_stream(id: String, points: Array, radii: Array, count: int, kind: String, color_from: Color,
		color_to: Color, blend_at: int, gate_until: int, side: String) -> void:
	var path := PackedVector3Array()
	for point: Vector3 in points:
		path.append(point)
	var lengths := PackedFloat32Array([0.0])
	for i in range(1, path.size()):
		lengths.append(lengths[i - 1] + path[i].distance_to(path[i - 1]))
	var total := lengths[lengths.size() - 1]
	var multimesh := MultiMesh.new()
	multimesh.transform_format = MultiMesh.TRANSFORM_3D
	multimesh.use_colors = true
	var sphere := SphereMesh.new()
	sphere.radius = 1.0
	sphere.height = 2.0
	sphere.radial_segments = 8
	sphere.rings = 4
	multimesh.mesh = sphere
	multimesh.instance_count = count
	var instance := MultiMeshInstance3D.new()
	instance.name = "Stream_" + id
	instance.multimesh = multimesh
	instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.vertex_color_use_as_albedo = true
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	material.no_depth_test = xray
	material.render_priority = 2
	instance.material_override = material
	_particle_materials.append(material)
	root.add_child(instance)
	var jitter := PackedVector3Array()
	for i in count:
		# Deterministic scatter inside the stream's tube (golden-angle spiral).
		var a := float(i) * 2.399963
		var r := sqrt(fposmod(float(i) * 0.618034, 1.0))
		jitter.append(Vector3(cos(a) * r, sin(a) * r, fposmod(float(i) * 0.4142, 1.0) * 2.0 - 1.0) * 0.85)
	# Slot order by radical inverse: the first n slots of any n spread evenly along the path (thinning).
	var order := PackedInt32Array()
	var keys: Array = []
	for i in count:
		var inverse := 0.0
		var f := 0.5
		var k := i
		while k > 0:
			inverse += f * float(k & 1)
			k >>= 1
			f *= 0.5
		keys.append([inverse, i])
	keys.sort()
	for key: Array in keys:
		order.append(int(key[1]))
	var gate_s := 0.0
	if gate_until >= 0 and gate_until < lengths.size():
		gate_s = lengths[gate_until] / total
	var blend_s := 0.0
	if blend_at >= 0 and blend_at < lengths.size():
		blend_s = lengths[blend_at] / total
	var radius_list := PackedFloat32Array()
	for i in path.size():
		radius_list.append(float(radii[mini(i, radii.size() - 1)]))
	# Position, radius and colour blend sampled along the path once, so a parcel costs one table lerp.
	var lut_position := PackedVector3Array()
	var lut_radius := PackedFloat32Array()
	var segment := 1
	for k in LUT + 1:
		var target := total * float(k) / LUT
		while segment < lengths.size() - 1 and lengths[segment] < target:
			segment += 1
		var t := clampf((target - lengths[segment - 1]) / maxf(lengths[segment] - lengths[segment - 1], 1e-9), 0.0, 1.0)
		lut_position.append(path[segment - 1].lerp(path[segment], t))
		lut_radius.append(lerpf(radius_list[segment - 1], radius_list[segment], t))
	streams.append({"id": id, "kind": kind, "path": path, "lengths": lengths, "total": total, "count": count,
		"lut_position": lut_position, "lut_radius": lut_radius, "colors": PackedColorArray(), "order": order,
		"multimesh": multimesh, "node": instance, "from": color_from, "to": color_to, "blend": blend_s,
		"gate": gate_s, "side": side, "radii": radius_list, "jitter": jitter, "buffer": PackedFloat32Array(),
		"advance": 1.0, "table": PackedFloat32Array(), "cumulative": PackedFloat32Array(), "peak": 1.0})


func _build_columns() -> void:
	var shader := Shader.new()
	shader.code = COLUMN_SHADER
	for cylinder: Dictionary in model.data.get("cylinders", []):
		var mesh := CylinderMesh.new()
		mesh.top_radius = 1.0
		mesh.bottom_radius = 1.0
		mesh.height = 1.0
		mesh.radial_segments = 28
		mesh.rings = 6
		var material := ShaderMaterial.new()
		material.shader = shader
		material.render_priority = 1
		var node := MeshInstance3D.new()
		node.name = "GasColumn_" + str(cylinder.side)
		node.mesh = mesh
		node.material_override = material
		node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		root.add_child(node)
		columns.append({"node": node, "material": material, "cylinder": cylinder})


func _emissive(color: Color, energy := 3.0) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.albedo_color = color
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	material.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	material.no_depth_test = true
	material.render_priority = 3
	material.emission_enabled = true
	material.emission = color
	material.emission_energy_multiplier = energy
	return material


func _ball(radius: float, material: Material, node_name: String) -> MeshInstance3D:
	var sphere := SphereMesh.new()
	sphere.radius = radius
	sphere.height = radius * 2.0
	sphere.radial_segments = 12
	sphere.rings = 6
	var node := MeshInstance3D.new()
	node.name = node_name
	node.mesh = sphere
	node.material_override = material
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	node.visible = false
	root.add_child(node)
	return node


func _path_dict(points: Array) -> Dictionary:
	var path := PackedVector3Array()
	for p: Variant in points:
		path.append(_v(p))
	var lengths := PackedFloat32Array([0.0])
	for i in range(1, path.size()):
		lengths.append(lengths[i - 1] + path[i].distance_to(path[i - 1]))
	return {"path": path, "lengths": lengths, "total": lengths[lengths.size() - 1]}


func _build_ignition() -> void:
	for cylinder: Dictionary in model.data.get("cylinders", []):
		var star := _ball(0.0015, _emissive(Color.WHITE, 8.0), "Spark_" + str(cylinder.side))
		star.position = _v(cylinder.spark_gap)
		var halo := _ball(1.0, _emissive(Color(0.45, 0.65, 1.0, 0.35), 2.0), "SparkHalo")
		halo.scale = Vector3.ONE * 6.0 # a 9 mm glow about the 1.5 mm core
		halo.visible = true
		root.remove_child(halo)
		star.add_child(halo)
		var light := OmniLight3D.new()
		light.name = "SparkLight_" + str(cylinder.side)
		light.position = _v(cylinder.spark_gap) + _v(cylinder.axis) * -0.004
		light.omni_range = 0.06
		light.light_energy = 0.0
		light.shadow_enabled = false
		light.visible = false
		root.add_child(light)
		var bead := _ball(0.0026, _emissive(Color(1.0, 0.95, 0.4), 4.0), "HtPulse_" + str(cylinder.side))
		sparks.append({"star": star, "light": light, "bead": bead, "lead": _path_dict(cylinder.get("lead", [])),
			"cylinder": cylinder})
	sensor_bead = _ball(0.0022, _emissive(Color(0.5, 1.0, 0.6), 4.0), "SensorPulse")
	sensor_path = _path_dict(model.data.get("sensor_lead", []))


func _build_crankcase() -> void:
	crankcase_material = StandardMaterial3D.new()
	crankcase_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	crankcase_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	crankcase_material.no_depth_test = true
	crankcase_material.render_priority = 0
	crankcase_material.albedo_color = Color(0.3, 0.7, 1.0, 0.0)
	crankcase = _ball(1.0, crankcase_material, "CrankcasePressure")
	crankcase.scale = Vector3(0.032, 0.036, 0.03)
	crankcase.position = Vector3(0.0, 0.0, 0.0)


func set_xray(on: bool) -> void:
	xray = on
	for material: StandardMaterial3D in _particle_materials:
		material.no_depth_test = on


## New operating point: per-stream flow tables, their cumulative integrals and the advance per cycle.
func set_operating(op: Dictionary) -> void:
	var ratio: float = op.delivery_ratio
	var share: float = op.main_share
	var pump := PackedFloat32Array()
	pump.resize(Model.STEPS)
	var p_cc: PackedFloat32Array = op.p_cc
	var mean := 0.0
	for v in p_cc:
		mean += v
	mean /= float(p_cc.size())
	for i in Model.STEPS:
		pump[i] = absf(p_cc[i] - mean) + 0.02
	transfer_cumulative = Model.cumulative(op.transfer_flow)
	for stream: Dictionary in streams:
		var table: PackedFloat32Array
		var advance := 1.0
		match str(stream.kind):
			"intake":
				table = op.reed_flow
				advance = 0.25 + 0.9 * ratio / 0.85
			"transfer":
				table = op.transfer_flow
				advance = 0.2 + 0.9 * ratio / 0.85
			"exhaust":
				table = op.exhaust_flow
				advance = 0.5 + 1.1 * ratio / 0.85
			"main":
				table = op.reed_flow
				advance = 1.2 * share
			"idle":
				table = op.reed_flow
				advance = 0.15 + 0.8 * (1.0 - share)
			"feed":
				table = pump
				advance = 0.35 + 0.5 * float(op.load) + 0.4 * float(op.choke)
			_:
				table = pump
				advance = 0.0
		var count: int = stream.count
		# Quantized so that a whole cycle moves the conveyor by whole parcel spacings: the image at theta and
		# theta + 360 is the same.
		stream.advance = maxf(round(advance * count), 0.0) / float(count)
		stream.table = table
		stream.cumulative = Model.cumulative(table)
		var peak := 1e-6
		for v in table:
			peak = maxf(peak, v)
		stream.peak = peak


## Fills every effect for the crank angle theta (degrees ATDC) and the lab's operating point.
## kinds: the stream kinds to show (intake, transfer, exhaust, feed, main, idle, impulse); crankcase: tint it;
## density: the share of each stream's parcels drawn (fewer when the camera is far).
func update(theta: float, op: Dictionary, shown: bool, kinds: Dictionary, show_crankcase: bool, density := 1.0) -> void:
	_density = clampf(density, 0.05, 1.0)
	if root == null:
		return
	root.visible = shown
	if not shown:
		return
	for stream: Dictionary in streams:
		_update_stream(stream, theta, op, kinds.has(stream.kind))
	for column: Dictionary in columns:
		(column.node as MeshInstance3D).visible = show_columns
	if show_columns:
		_update_columns(theta, op)
	_update_ignition(theta, op)
	var p_cc := Model.sample(op.p_cc, theta)
	var delta := p_cc - Model.AMBIENT
	crankcase.visible = show_crankcase
	crankcase_material.albedo_color = (Color(1.0, 0.35, 0.25) if delta > 0.0 else Color(0.3, 0.6, 1.0))
	crankcase_material.albedo_color.a = clampf(absf(delta) * 0.35, 0.0, 0.12)


func _update_stream(stream: Dictionary, theta: float, op: Dictionary, flows: bool) -> void:
	var node: MultiMeshInstance3D = stream.node
	var kind := str(stream.kind)
	var visible := flows
	if kind == "main":
		visible = visible and float(op.main_share) > 0.02
	elif kind == "idle":
		visible = visible and float(op.main_share) < 0.98
	node.visible = visible
	if not visible:
		return
	var count: int = stream.count
	var drawn := clampi(int(round(count * _density)), mini(4, count), count)
	(stream.multimesh as MultiMesh).visible_instance_count = drawn
	var order: PackedInt32Array = stream.order
	var rate := Model.sample(stream.table, theta) / float(stream.peak)
	var offset: float = float(stream.advance) * Model.cumulative_at(stream.cumulative, fposmod(theta, 360.0))
	var gate_open := 1.0
	var crown := 0.0
	var clamp_crown := false
	var origin := Vector3.ZERO
	var axis := Vector3.ZERO
	if kind == "exhaust" or kind == "transfer":
		gate_open = clampf((model.exhaust_open(theta) if kind == "exhaust" else model.transfer_open(theta)) * 4.0, 0.0, 1.0)
		crown = model.crown_u(theta) + 0.0015
		for c: Dictionary in model.data.cylinders:
			if c.side == stream.side:
				origin = _v(c.axis_origin)
				axis = _v(c.axis)
				clamp_crown = true
	var alpha := 0.85
	var size := (0.0009 + 0.0005 * rate) * size_scale
	var fuel := kind == "main" or kind == "idle" or kind == "feed"
	if kind == "main":
		alpha *= clampf(float(op.main_share) * 1.5, 0.0, 1.0)
	elif kind == "idle":
		alpha *= clampf((1.0 - float(op.main_share)) * 1.5, 0.0, 1.0)
	elif kind == "impulse":
		var impulse := Model.sample(op.p_cc, theta) - Model.AMBIENT
		alpha = clampf(absf(impulse) * 3.0, 0.08, 0.9)
		size = 0.0009 * size_scale
	# Colour along the path for this frame (the flow rate brightens the whole stream).
	var colors: PackedColorArray = stream.colors
	if colors.size() != COLOR_STEPS + 1:
		colors.resize(COLOR_STEPS + 1)
	var color_from: Color = stream.from
	var color_to: Color = stream.to
	var blend: float = stream.blend
	for k in COLOR_STEPS + 1:
		var at := float(k) / COLOR_STEPS
		var c := color_from.lerp(color_to, smoothstep(blend - 0.04, blend + 0.04, at) if blend > 0.0 else at)
		if kind == "impulse":
			c = Color(1.0, 0.35, 0.25) if Model.sample(op.p_cc, theta) > Model.AMBIENT else Color(0.3, 0.6, 1.0)
		colors[k] = c.lightened(0.35 * rate)
	stream.colors = colors
	var buffer: PackedFloat32Array = stream.buffer
	if buffer.size() != count * 16:
		buffer.resize(count * 16)
	var jitter: PackedVector3Array = stream.jitter
	var lut_position: PackedVector3Array = stream.lut_position
	var lut_radius: PackedFloat32Array = stream.lut_radius
	var gate_s: float = stream.gate
	for slot in drawn:
		var i := order[slot]
		var s := fposmod(float(i) / count + offset, 1.0)
		var x := s * LUT
		var j := mini(int(x), LUT - 1)
		var f := x - j
		var position := lut_position[j].lerp(lut_position[j + 1], f) + jitter[i] * lerpf(lut_radius[j], lut_radius[j + 1], f)
		var a := alpha
		if s < gate_s:
			a *= gate_open
			if clamp_crown:
				var u := (position - origin).dot(axis)
				if u < crown:
					position += axis * (crown - u)
		var scale := size
		if fuel:
			scale = size * (0.55 if s < 0.5 else 0.55 * (1.4 - s))
		var color := colors[int(s * COLOR_STEPS)]
		var k := slot * 16
		buffer[k] = scale
		buffer[k + 1] = 0.0
		buffer[k + 2] = 0.0
		buffer[k + 3] = position.x
		buffer[k + 4] = 0.0
		buffer[k + 5] = scale
		buffer[k + 6] = 0.0
		buffer[k + 7] = position.y
		buffer[k + 8] = 0.0
		buffer[k + 9] = 0.0
		buffer[k + 10] = scale
		buffer[k + 11] = position.z
		buffer[k + 12] = color.r
		buffer[k + 13] = color.g
		buffer[k + 14] = color.b
		buffer[k + 15] = a
	stream.buffer = buffer
	(stream.multimesh as MultiMesh).buffer = buffer


func _update_columns(theta: float, op: Dictionary) -> void:
	var fire: float = op.fire
	var ratio: float = op.delivery_ratio
	var purity := clampf(0.3 + 0.75 * ratio, 0.0, 1.0)
	var since_to := fposmod(theta - model.to, 360.0)
	var since_fire := fposmod(theta - fire, 360.0)
	var front := 0.0
	var mixing := 0.0
	var flame := 0.0
	var heat := 0.0
	if since_to <= model.ec - model.to:
		front = purity * Model.cumulative_at(transfer_cumulative, theta) * 1.05
	elif since_fire > 180.0:
		front = purity
		mixing = smoothstep(model.ec, model.ec + 50.0, theta)
	else:
		front = purity
		mixing = 1.0
		var burned := Model.wiebe(theta, fire, Model.BURN)
		flame = pow(burned, 1.0 / 3.0)
		heat = exp(-since_fire / 45.0)
	var pressure := clampf(Model.sample(op.p_cyl, theta) / 40.0, 0.0, 1.0)
	for column: Dictionary in columns:
		var cylinder: Dictionary = column.cylinder
		var origin := _v(cylinder.axis_origin)
		var axis := _v(cylinder.axis)
		var radius := float(cylinder.bore) * 0.5 * 0.96
		var bottom := model.crown_u(theta) + 0.0004
		var top: float = model.head
		var length := maxf(top - bottom, 0.0005)
		var up := Vector3.UP
		var side := axis.cross(up)
		var node: MeshInstance3D = column.node
		node.transform = Transform3D(Basis(side * radius, axis * length, up * radius), origin + axis * (bottom + length * 0.5))
		var material: ShaderMaterial = column.material
		var aspect := length / radius
		material.set_shader_parameter("front", front)
		material.set_shader_parameter("mixing", mixing)
		material.set_shader_parameter("fresh_mean", purity * 0.85)
		material.set_shader_parameter("flame", flame * sqrt(1.0 + aspect * aspect) * 1.15)
		material.set_shader_parameter("heat", heat)
		material.set_shader_parameter("aspect", aspect)
		material.set_shader_parameter("pressure", pressure)


func _along(path: Dictionary, s: float) -> Vector3:
	var points: PackedVector3Array = path.get("path", PackedVector3Array())
	if points.is_empty():
		return Vector3.ZERO
	var lengths: PackedFloat32Array = path.lengths
	var target := clampf(s, 0.0, 1.0) * float(path.total)
	var i := 1
	while i < lengths.size() - 1 and lengths[i] < target:
		i += 1
	var span := maxf(lengths[i] - lengths[i - 1], 1e-9)
	return points[i - 1].lerp(points[i], clampf((target - lengths[i - 1]) / span, 0.0, 1.0))


func _update_ignition(theta: float, op: Dictionary) -> void:
	var fire: float = op.fire
	var since_fire := fposmod(theta - fire, 360.0)
	var to_fire := fposmod(fire - theta, 360.0)
	var firing: bool = lab.spark_active
	var flame_light := since_fire < 70.0
	for spark: Dictionary in sparks:
		var star: MeshInstance3D = spark.star
		star.visible = firing
		star.scale = Vector3.ONE * (1.0 + 0.5 * absf(sin(since_fire * 1.7)))
		var light: OmniLight3D = spark.light
		light.visible = firing or flame_light
		if firing:
			light.light_color = SPARK
			light.light_energy = 2.5
		else:
			light.light_color = FLAME
			light.light_energy = 3.0 * exp(-since_fire / 25.0) * Model.wiebe(theta, fire, Model.BURN)
		# The HT pulse leaves the CDI module just before the spark (drawn over 3 degrees; really microseconds).
		var bead: MeshInstance3D = spark.bead
		bead.visible = to_fire < 3.0 and to_fire > 0.0 or since_fire < 0.5
		if bead.visible:
			var s := 1.0 - to_fire / 3.0 if to_fire < 3.0 else 1.0
			bead.position = _along(spark.lead, s)
	var since_trigger := fposmod(theta - model.trigger, 360.0)
	sensor_bead.visible = since_trigger < 4.0
	if sensor_bead.visible:
		sensor_bead.position = _along(sensor_path, since_trigger / 4.0)


# Part glow: copies of the parts at work drawn additively on top, following their sources.
func glow(ids: Dictionary, theta: float, op: Dictionary) -> void:
	for id: String in glow_copies:
		if not ids.has(id):
			for copy: MeshInstance3D in glow_copies[id]:
				copy.visible = false
	var pulse := 0.55 + 0.45 * sin(deg_to_rad(theta) * 2.0)
	for id: String in ids:
		var role: String = ids[id]
		if not glow_copies.has(id):
			_make_copies(id)
		var offset := _carburettor_offset(id, theta, op)
		for copy: MeshInstance3D in glow_copies[id]:
			var source: MeshInstance3D = glow_sources[copy]
			copy.visible = source.is_visible_in_tree()
			copy.global_transform = Transform3D(source.global_transform.basis, source.global_transform.origin + offset)
			copy.material_override = _glow_material(role)
	for role: String in glow_materials:
		var material: StandardMaterial3D = glow_materials[role]
		material.albedo_color.a = 0.12 + 0.16 * pulse


func _make_copies(id: String) -> void:
	var list: Array = []
	for source: MeshInstance3D in lab.explorer.meshes.get(id, []):
		var copy := MeshInstance3D.new()
		copy.name = "Glow_" + id
		copy.mesh = source.mesh
		copy.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		root.add_child(copy)
		glow_sources[copy] = source
		list.append(copy)
	glow_copies[id] = list


func _glow_material(role: String) -> StandardMaterial3D:
	if not glow_materials.has(role):
		var color: Color = GLOW_COLORS.get(role, Color.WHITE)
		var material := StandardMaterial3D.new()
		material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		material.albedo_color = Color(color, 0.3)
		material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		material.emission_enabled = true
		material.emission = color
		material.emission_energy_multiplier = 1.6
		material.grow = true
		material.grow_amount = 0.00025 # just outside the part: no depth fighting with it
		material.render_priority = 1
		glow_materials[role] = material
	return glow_materials[role]


## Illustrative, exaggerated motion of the carburettor's pump and metering parts (their glow copies only).
func _carburettor_offset(id: String, theta: float, op: Dictionary) -> Vector3:
	var stage_basis := root.global_transform.basis
	match id:
		"wj71_diafragma_de_bomba":
			var p := Model.sample(op.p_cc, theta) - Model.AMBIENT
			return stage_basis * Vector3(0.0, 0.0, -p * 0.006)
		"wj71_diafragma_de_dosificacion", "wj71_boton_del_diafragma":
			var demand := 0.4 + 0.6 * Model.sample(op.reed_flow, theta) / maxf(_peak(op.reed_flow), 1e-6)
			return stage_basis * Vector3(0.0, 0.0, -0.0008 * demand)
		"wj71_r6_aguja_de_entrada":
			var lift := 0.3 + 0.7 * Model.sample(op.reed_flow, theta) / maxf(_peak(op.reed_flow), 1e-6)
			return stage_basis * Vector3(0.0, 0.0, 0.0006 * lift)
	return Vector3.ZERO


static func _peak(table: PackedFloat32Array) -> float:
	var best := 0.0
	for v in table:
		best = maxf(best, v)
	return best
