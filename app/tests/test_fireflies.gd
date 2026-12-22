## SC-FIREFLY-RT: habitat survey, ray-tracing light family and (when the native kernel is loaded) the population
## round trip of scenery/ambient/fireflies.gd. The behaviour itself is tested natively in
## research/native-kernel/ambient_fireflies_test.cpp.
extends SceneTree

const Fireflies := preload("res://scenery/ambient/fireflies.gd")
const Lights := preload("res://render/ray_tracing/light_selection.gd")
const Controller := preload("res://render/ray_tracing/controller.gd")
var _failed := 0
var _checks := 0


func _initialize() -> void:
	call_deferred("_test")


func _check(ok: bool, label: String) -> void:
	_checks += 1
	if not ok:
		printerr("FAIL ", label)
		_failed += 1


func _batch(positions: Array) -> MultiMeshInstance3D:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = QuadMesh.new()
	mm.instance_count = positions.size()
	for i in positions.size():
		mm.set_instance_transform(i, Transform3D(Basis.IDENTITY, positions[i]))
	var batch := MultiMeshInstance3D.new()
	batch.multimesh = mm
	return batch


func _plant(parent: Node, at: Vector3) -> void:
	var node := MeshInstance3D.new()
	node.mesh = BoxMesh.new()
	parent.add_child(node)
	node.global_position = at


func _check_dense_batch() -> void:
	var positions := []
	for i in 6001:
		positions.append(Vector3(i, 0, 30))
	var batch := _batch(positions)
	root.add_child(batch)
	for count: int in [0, 2999, 3000, 3001, 5999, 6000, 6001, -1]:
		batch.multimesh.visible_instance_count = count
		var cells := {}
		Fireflies._collect(batch, Fireflies.Kind.MEADOW, cells)
		var reads := 0
		var x_sum := 0.0
		for cell: Array in cells.values():
			reads += int(cell[1])
			x_sum += float(cell[0].x)
		var visible := positions.size() if count == -1 else count
		var expected := mini(visible, Fireflies.SAMPLES_PER_BATCH)
		_check(reads == expected, "sample cap at %d visible instances, read %d" % [count, reads])
		if DisplayServer.get_name() != "headless" and expected > 0:
			# Sum of floor(i * visible / expected) for the uniform sample.
			var wanted := 0
			for i in expected:
				wanted += floori(float(i * visible) / expected)
			_check(x_sum == float(wanted), "only the evenly spaced visible prefix contributes")
	batch.free()


func _test() -> void:
	_check_dense_batch()
	# A synthetic world: meadow tussocks near and far, a hedge mesh, reeds, and one tussock at the pilot's feet.
	# Positioned meshes, not MultiMesh instances: the headless dummy renderer does not keep instance transforms.
	var world := Node3D.new()
	root.add_child(world)
	var field := Node3D.new()
	field.name = "Field"
	world.add_child(field)
	var meadow := Node3D.new()
	meadow.name = "RunwayMeadow"
	field.add_child(meadow)
	for at: Vector3 in [Vector3(20, 0, 10), Vector3(21, 0, 11), Vector3(2, 0, 1), Vector3(-90, 0, 40),
			Vector3(250, 0, -120), Vector3(600, 0, 0)]:
		_plant(meadow, at)
	meadow.add_child(_batch([Vector3(30, 0, 30)])) # read in the real renderer; all at the origin here
	var hedge := Node3D.new()
	hedge.name = "ImportedHedge_test" # scenery.gd names every hedge "ImportedHedge_<group id>"
	field.add_child(hedge)
	var clump := MeshInstance3D.new()
	clump.mesh = BoxMesh.new()
	hedge.add_child(clump)
	clump.global_position = Vector3(-40, 0, -70)
	var lake := Node3D.new()
	lake.name = "EmergentReeds"
	world.add_child(lake)
	_plant(lake, Vector3(140, 0, 60))

	var sites := Fireflies.survey(field, {}, {}, 48)
	_check(sites.size() % 5 == 0 and sites.size() > 0, "survey returns 5 values per site")
	var kinds := {}
	for i in range(0, sites.size(), 5):
		var flat := Vector2(sites[i], sites[i + 2]).length()
		_check(flat >= Fireflies.PILOT_CLEAR_M, "no site at the pilot's feet (%.1f m)" % flat)
		_check(flat <= Fireflies.BANDS[-1], "no site beyond the visible distance (%.1f m)" % flat)
		_check(sites[i + 3] == Fireflies.RADIUS[int(sites[i + 4])], "patrol radius follows the kind")
		kinds[int(sites[i + 4])] = true
	_check(kinds.has(Fireflies.Kind.MEADOW) and kinds.has(Fireflies.Kind.EDGE) and kinds.has(Fireflies.Kind.REEDS),
		"meadow, hedge and reed habitat all found: %s" % str(kinds.keys()))
	# The extra MultiMesh tussock at (30, 30) only exists with a real renderer.
	var expected_sites := 5 if DisplayServer.get_name() == "headless" else 6
	_check(sites.size() == expected_sites * 5, "two close tussocks merge into one site, got %d sites" % (sites.size() / 5))
	_check(Fireflies.survey(field, {}, {}, 2).size() == 10, "max_sites is respected")
	_check(Fireflies.survey(field, {}, {}, 48) == sites, "survey is deterministic")

	# Sun elevation: a flowing sky's visual sun direction.
	_check(absf(Fireflies.sun_elevation({}, {sun_dir = Vector3(0, -0.5, 0.8660254)}) + 30.0) < 0.01,
		"sun elevation from the visual sun direction")

	# Ray tracing: the lights live under a field lamp owner and keep a 5 mm stop.
	_check(Controller.FIELD_LAMP_OWNERS.has(Fireflies.NODE_NAME), "fireflies node is a field lamp owner")
	_check(Lights.field_stop(Lights.field_family("firefly", "FireflyLight0")) == Lights.FIREFLY_STOP_M,
		"firefly lights stop 5 mm from the lantern")
	_check(Lights.FIREFLY_STOP_M < Lights.BARE_LAMP_STOP_M, "firefly stop is the smallest field stop")

	# Native round trip, when the kernel is loaded in this process.
	if Fireflies.supported():
		var native: RefCounted = ClassDB.instantiate(Fireflies.NATIVE_CLASS)
		_check(native.configure(2063, sites), "native accepts the surveyed sites")
		_check(not native.configure(2063, PackedFloat64Array([0, 0, 0, 0.1, 0])), "native refuses a tiny radius")
		_check(native.configure(2063, sites), "native reconfigures")
		var any := 0
		for tick in range(0, 240 * 120, 12):
			var frame: PackedFloat64Array = native.evaluate(tick, 0.0, Vector3(0, 1.7, 0), -6.0, Vector3.ZERO, 0.0, false)
			_check(frame.size() == 2 + int(frame[0]) * 6, "frame size matches its count")
			any += int(frame[0])
		_check(any > 0, "two minutes of dusk show some flashes")
		var noon: PackedFloat64Array = native.evaluate(0, 0.0, Vector3(0, 1.7, 0), 40.0, Vector3.ZERO, 0.0, false)
		_check(int(noon[0]) == 0, "no fireflies at noon")
	else:
		print("fireflies: native kernel not loaded in this process; native round trip not exercised")
	print("test_fireflies: %d checks, %d failures" % [_checks, _failed])
	quit(1 if _failed else 0)
