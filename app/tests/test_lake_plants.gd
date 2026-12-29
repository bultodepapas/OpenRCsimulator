## LU-22-R2: aquatic assets stay on the validated shelf and render as bounded batches.
extends SceneTree

const Loader := preload("res://data/lake_loader.gd")
const Plants := preload("res://render/lake/lake_plants.gd")
const Surface := preload("res://physics/lake_surface.gd")

var failures := 0


func _initialize() -> void:
	preload("res://render/shader_clock.gd").register()
	var result := Loader.load_from()
	_check("normalized lake loads", bool(result.ok))
	if not result.ok:
		quit(1)
		return
	var lake: Dictionary = result.lake
	var first := Plants.layout(lake)
	var second := Plants.layout(lake)
	_check("deterministic, bounded colonies", first == second and first.pads.size() == 105
		and first.flowers.size() == 14 and first.reeds.size() == 21)
	for pad in first.pads:
		_check("club-size pad", pad.diameter_m >= 0.20 and pad.diameter_m <= 0.36)
		var sample := Surface.sample_terrain_validated(lake, float(pad.north), float(pad.east))
		_check("pad on 0.3–1.15 m shelf", str(sample.region) == "bed"
			and is_equal_approx(float(sample.bed_depth_m), float(pad.depth_m))
			and float(pad.depth_m) >= 0.30 and float(pad.depth_m) <= 1.15
			and float(pad.shore_m) > 1.15)
	for flower in first.flowers:
		_check("flower stays inside water", Surface.shore_distance_validated(lake,
			float(flower.north), float(flower.east)) > 0.75)
	for reed in first.reeds:
		var sample := Surface.sample_terrain_validated(lake, float(reed.north), float(reed.east))
		_check("emergent reed roots in shallow bed", str(sample.region) == "bed"
			and float(sample.bed_depth_m) <= 0.38 and float(reed.shore_m) > 0.45)
	var node := Plants.build(lake, "high", true)
	var leaves := node.get_node_or_null("NymphaeaLeaves") as MultiMeshInstance3D
	var blossoms := node.get_node_or_null("WaterlilyBlossoms") as MultiMeshInstance3D
	var reeds := node.get_node_or_null("EmergentReeds") as Node3D
	_check("downloaded meshes are instanced in three aquatic layers", leaves != null
		and blossoms != null and reeds != null and reeds.get_child_count() > 0
		and leaves.multimesh.instance_count == first.pads.size()
		and blossoms.multimesh.instance_count == first.flowers.size())
	_check("no new collision geometry", node.find_children("*", "CollisionShape3D", true, false).is_empty())
	_check("original aquatic layers remain bounded", first.pads.size() * 148
		+ first.flowers.size() * 128 + first.reeds.size() * 380 < 26000)
	if OS.get_environment("OPENRC_LAKE_LIFE") != "0":
		_check_margin(node, lake)
	var low := Plants.build(lake, "low", true)
	_check("Low skips the entire margin kit", not low.has_node("BankSedge") and not low.has_node("Shoal0")
		and not low.has_node("DriftLeaves") and not low.has_node("YoungPads"))
	low.free()
	var quiet := Plants.build(lake, "medium", false)
	_check("fish switch omits shoal batches", not quiet.has_node("Shoal0"))
	quiet.free()
	node.free()
	print("Lake plant checks: ", "PASS" if failures == 0 else "FAIL (%d)" % failures)
	quit(1 if failures > 0 else 0)


func _check_margin(node: Node3D, lake: Dictionary) -> void:
	var triangles := 0
	var schools := 0
	for key in ["BankSedge", "Pickerelweed", "YoungPads", "DriftLeaves", "Rosettes", "Shoal0"]:
		_check("detail layer " + key, node.has_node(key))
	for layer in node.get_children():
		if not layer is MultiMeshInstance3D or layer.name in [&"NymphaeaLeaves", &"WaterlilyBlossoms"]:
			continue
		var batch: MultiMesh = layer.multimesh
		_check("single surface and bounded visibility", batch.mesh.get_surface_count() == 1 and layer.visibility_range_end > 0)
		triangles += batch.instance_count * (batch.mesh.get_faces().size() / 3)
		# The dummy renderer does not store MultiMesh transforms or custom data.
		var readback := DisplayServer.get_name() != "headless"
		if str(layer.name).begins_with("Shoal"):
			schools += 1
			var distance := Surface.shore_distance_validated(lake, -layer.position.z, layer.position.x)
			var radius := Plants.Margin.SCHOOL_RADIUS
			_check("school stays in deep enough water", Surface._bed_depth(lake.bed_profile, distance - radius) >= 0.30
				and layer.custom_aabb.size.x >= 2.0 * radius and batch.instance_count == 8)
			if not readback:
				continue
			for i in batch.instance_count:
				var data := batch.get_instance_custom_data(i)
				var depth := -batch.get_instance_transform(i).origin.y
				_check("fish clear wave trough, bed and bounds", depth >= 0.125 and depth <= 0.20
					and data.g + 0.055 + 0.13 < radius and data.b == floorf(data.b))
			continue
		if not readback:
			continue
		for i in batch.instance_count:
			var p := batch.get_instance_transform(i).origin
			var sample := Surface.sample_terrain_validated(lake, -p.z, p.x)
			if layer.name in [&"BankSedge", &"Pickerelweed"]:
				_check("root follows bed or bank", sample.covered and absf(p.y + float(sample.ground_down_m)) < 0.001)
			else:
				_check("leaf stays in water", sample.region == "bed" and sample.signed_shore_distance_m > 0.4)
	_check("bounded near-water detail", schools > 0 and schools <= 8 and triangles < 65000)
	print("Margin triangles ", triangles, " schools ", schools)
	var calm := lake.duplicate(true)
	calm.waves = []
	Plants.sync_waves(node, calm)
	for mat: ShaderMaterial in node.get_meta("floating_materials"):
		_check("calm switch updates each floating material", mat.get_shader_parameter("wave_count") == 0)


func _check(label: String, passed: bool) -> void:
	if not passed:
		failures += 1
		printerr("FAIL: ", label)
