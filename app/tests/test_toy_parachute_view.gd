# TPD-12/13. Headless checks of the shipped toy models, the choice of shapes and the drawn node states.
# Pixels, shader compilation and GPU cost need a rendered run.
extends SceneTree

const View := preload("res://render/toy_parachute_view.gd")
const Art := preload("res://render/toy_parachute_mesh.gd")
const Exposure := preload("res://render/world/exposure.gd")
const Magnifier := preload("res://render/camera/magnifier.gd")
const Law := preload("res://accessories/parachute/toy_parachute.gd")
const LIMITS := {"Pod": 1500, "Rolls": 600, "Canopy": 900, "Figure": 700, "Far": 80}
const Loadout := preload("res://accessories/parachute/toy_parachute_loadout.gd")
const KEYS := 32

var _checks := 0
var _failed := 0


func _check(label: String, ok: bool) -> void:
	_checks += 1
	if not ok:
		_failed += 1
		printerr("FAIL ", label)


func _initialize() -> void:
	_run.call_deferred()


func _models(art: Art) -> void:
	for name: String in LIMITS:
		var mesh: Mesh = art.meshes.get(name)
		_check("%s is shipped" % name, mesh != null)
		if mesh == null:
			continue
		var arrays := mesh.surface_get_arrays(0)
		var triangles: int = arrays[Mesh.ARRAY_INDEX].size() / 3
		_check("%s: one surface within %d triangles" % [name, LIMITS[name]], mesh.get_surface_count() == 1 and triangles <= LIMITS[name])
		if name in ["Pod", "Rolls"]:
			continue
		# The shader finds a vertex by its texture column, so the import must not round it.
		var exact := true
		for uv: Vector2 in arrays[Mesh.ARRAY_TEX_UV2]:
			exact = exact and uv.x == floorf(uv.x) and uv.x < 512.0 and uv.y in [-1.0, 0.0, 1.0, 2.0]
		_check("%s keeps exact texture columns" % name, exact)
	var box: AABB = art.meshes.Pod.get_aabb()
	_check("pod keeps its mounting envelope", box.position.y >= -0.0352 and box.end.y <= 0.0402
			and absf(box.position.x) <= 0.0542 and absf(box.position.z) <= 0.1077 and box.end.z <= 0.1077)


func _shapes(art: Art) -> void:
	var places: Image = load(Art.FOLDER + "toy_shapes.tres")
	var bytes := places.get_data().size() + (load(Art.FOLDER + "toy_normals.tres") as Image).get_data().size()
	_check("shape textures stay small", bytes < 300_000 and places.get_format() == Image.FORMAT_RGBAH)
	var bounds := art.bounds(1.0)
	var inside := true
	var widest := 0.0
	for row in KEYS:
		for column in 425:
			var at := places.get_pixel(column, row)
			var point := Vector3(at.r, at.g, at.b)
			inside = inside and point.is_finite() and bounds.has_point(point + Vector3.UP * Art.HANDS_Y) \
					and bounds.has_point(point + Vector3.UP * Art.GROUND_Y)
			if row == 11:
				widest = maxf(widest, Vector2(at.r, at.b).length())
	_check("every shape lies inside the culling bounds", inside)
	_check("open canopy is one diameter wide", absf(2.0 * widest - 1.0) < 0.06)
	for pose in ["hanging", "sitting"]:
		var low := 0.0
		for column in art.riser:
			low = minf(low, places.get_pixel(column, int(art.pose_row(pose))).g)
		_check("%s figure touches the contact height" % pose, absf(low + Law.PROBE_M) < 0.004)


func _rows(art: Art) -> void:
	var steady := true
	var last := -1.0
	for tick in Law.PACKED_TICKS + Law.INFLATE_TICKS:
		var rows := art.air_rows(Law._fill(tick), tick * Law.H, 0)
		var place := lerpf(rows.x, rows.y, rows.z)
		steady = steady and place >= last - 0.12 and rows.y - rows.x == 1.0 and rows.y <= 11.0
		last = place
	_check("opening runs forward through the shapes", steady and last > 10.7)
	for state in ["grass", "water", "branch", "edge", "wall"]:
		var valid := true
		for step in 101:
			for fill: float in [0.0, 0.3, 1.0]:
				var rows := art.surface_rows(state, step / 100.0, fill)
				valid = valid and rows.x >= 0.0 and rows.y < KEYS and rows.z >= 0.0 and rows.z <= 1.0
		var rest := art.surface_rows(state, 1.0, 1.0)
		_check("%s shapes stay in the table and settle" % state, valid and rest.z == 1.0)
	_check("a second landing starts from its last shape", art.surface_rows("grass", 0.0, 1.0, "branch").x == art.surface_rows("branch", 1.0, 1.0).y)


func _slot(phase: String, fill := 0.0, collapse := 0.0) -> Dictionary:
	return {phase = phase, fill = fill, collapse = collapse, age = 1.0, position = Vector3(7, 8, -3), flow = Vector3(0.5, 1.5, 0)}


func _blinking() -> void:
	var red := [Color.RED]
	for blink: String in Loadout.SHARED.blink:
		var dark := 0
		var flashes := 0
		var last := 0.0
		for frame in 360: # 12 seconds at 30 frames a second
			var light := View.blink_light(red, blink, frame / 30.0, 0).x
			flashes += int(light > 0.5 and last <= 0.5)
			dark += int(light < 0.05)
			last = light
		_check("%s blinks, at most twice a second" % blink, flashes == {slow = 12, fast = 24, double = 16, pulse = 4}[blink] and dark > 30)
	var colors := Loadout.recipes({count = 1, batch = false})[0].beacon as Array
	var seen := {}
	for second in 6:
		seen[View.blink_light(colors, "slow", second + 0.05, 0)] = true
	_check("the rainbow goes through its colours", colors.size() == 6 and seen.size() == 6 and not seen.has(Vector3.ZERO))
	_check("the same time gives the same light", View.blink_light(colors, "fast", 3.1, 2) == View.blink_light(colors, "fast", 3.1, 2))


func _beacons(view: View, frame: Dictionary, toys: Node, cloth: ShaderMaterial) -> void:
	var dot := toys.get_node("Toy0/Beacon") as MeshInstance3D
	_check("only a toy with a beacon has the node", not toys.has_node("Toy1/Beacon") and dot.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_OFF)
	frame.clock = 0.05
	view.present(frame, 1.0, false)
	_check("a flash lights the dot and the cloth", dot.visible and cloth.get_shader_parameter(&"beacon").x > 0.0 and view.flashes[0].x == 1.0)
	frame.clock = 0.7
	view.present(frame, 1.0, false)
	_check("dark between flashes, without a draw", not dot.visible and cloth.get_shader_parameter(&"beacon") == Vector4.ZERO and view.flashes[0] == Vector3.ZERO)
	view.present(frame, 1.0, true)
	var soft: float = view.flashes[0].x
	_check("reduced flashes fade in and out instead", dot.visible and soft > 0.0 and soft < 1.0)
	frame.clock = 0.05
	view.present(frame, 0.0, false)
	_check("no beacon by day", not dot.visible and view.flashes[0] == Vector3.ZERO)


func _run() -> void:
	var art := Art.new()
	if not art.fault.is_empty():
		printerr("FAIL ", art.fault)
		quit(1)
		return
	_models(art)
	_shapes(art)
	_rows(art)
	_blinking()

	var carrier := Node3D.new()
	var field := Node3D.new()
	var screen := SubViewport.new()
	screen.size = Vector2i(1920, 1080)
	root.add_child(screen)
	screen.add_child(carrier)
	screen.add_child(field)
	field.position = Vector3(2, 15, -8)
	field.rotation.x = 1.0
	var camera := Camera3D.new()
	screen.add_child(camera)
	camera.make_current()
	var view := View.new()
	var specs := []
	var frame := {door = 0.0, slots = []}
	for i in 4:
		specs.append({diameter = [0.55, 0.35, 0.8, 0.55][i], primary = Color.CORAL, secondary = Color.IVORY,
				light = ["lantern", "off", "firefly", "twin"][i], beacon = [[Color.RED], [], [Color.BLUE], []][i], blink = "slow"})
		frame.slots.append(_slot("stowed"))
	var mount := Vector3(0, -0.087752, 0.226)
	view.setup(carrier, field, mount, specs, 1.2)
	view.present(frame, 1.0, false)
	var pod := carrier.get_node("ToyPod") as Node3D
	var toys := field.get_node("ToyDrops")
	var rolls := pod.get_node("Rolls") as MeshInstance3D
	var body := toys.get_node("Toy0") as Node3D
	var canopy := body.get_node("Canopy") as MeshInstance3D
	var figure := body.get_node("Figure") as MeshInstance3D
	var far := body.get_node("Far") as MeshInstance3D
	var cloth := canopy.material_override as ShaderMaterial
	_check("pod: two draws, magnified, no shadow", pod.get_child_count() == 2 and pod.position == mount
			and pod.scale.is_equal_approx(Vector3.ONE * 1.2) and rolls.layers & Magnifier.LAYER != 0
			and rolls.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_OFF)
	_check("everything starts in the pod", not body.visible and rolls.material_override.get_shader_parameter(&"loaded") == Vector4.ONE)
	_check("one material and one mesh for every size", figure.material_override == cloth and far.material_override == cloth
			and canopy.mesh == toys.get_node("Toy1/Canopy").mesh)
	_check("released toys stay out of the magnifier and take no light", canopy.layers == 1 and figure.layers == 1
			and field.find_children("*", "Light3D", true, false).is_empty())
	_check("near toys cast shadows, the far version does not", canopy.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_ON
			and figure.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_ON and far.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_OFF)
	var nodes := field.find_children("*", "", true, false).size()

	frame.door = 1.0
	frame.slots[0] = _slot("packed")
	camera.position = Vector3(7, 8, 1)
	view.present(frame, 1.0, false)
	_check("one toy leaves", body.visible and rolls.material_override.get_shader_parameter(&"loaded") == Vector4(0, 1, 1, 1)
			and pod.get_node("Shell").material_override.get_shader_parameter(&"door") == 1.0)
	_check("detached pose", body.global_position.is_equal_approx(Vector3(7, 8, -3)))
	frame.slots[0] = _slot("open", 1.0)
	frame.clock = 0.7
	view.present(frame, 1.0, false, 0, 0.6)
	_check("two draws near", canopy.visible and figure.visible and not far.visible)
	_check("leans with the airflow", body.global_basis.y.x > 0.0 and body.global_basis.y.y > 0.5)
	_check("lantern lights its cloth", cloth.get_shader_parameter(&"lantern").x > 0.0)
	var flying_glow: float = cloth.get_shader_parameter(&"lantern").x
	var day: Vector3 = cloth.get_shader_parameter(&"lamp_light")
	view.present(frame, 1.0, true, 0, 6000.0)
	var night: Vector3 = cloth.get_shader_parameter(&"lamp_light")
	_check("a lens keeps its brightness on screen", absf(night.x * 6000.0 / (day.x * Exposure.DAY) - 1.0) < 0.001)
	view.present(frame, 1.0, true, 1)
	_check("low detail: no enlarged lens, the glow stays", cloth.get_shader_parameter(&"lamp_min_px") == 0.0
			and cloth.get_shader_parameter(&"lantern").x > 0.0 and cloth.get_shader_parameter(&"hem_lights").x > 0.0)
	view.present(frame, 0.0, true)
	_check("unlit by day", cloth.get_shader_parameter(&"lamp_light") == Vector3.ZERO
			and cloth.get_shader_parameter(&"lantern") == Vector3.ZERO and cloth.get_shader_parameter(&"hem_lights") == Vector3.ZERO)
	_beacons(view, frame, toys, cloth)
	camera.position.z = 300.0
	view.present(frame, 0.0, true)
	_check("one draw far away", far.visible and not canopy.visible and not figure.visible)
	camera.fov = 2.0
	view.present(frame, 0.0, true)
	_check("a zoomed view gets the full toy back", canopy.visible and not far.visible)
	camera.fov = 75.0
	camera.position.z = 1.0

	# Landings. New keys may be missing.
	frame.slots[0] = _slot("landed", 1.0, 1.0)
	view.present(frame, 1.0, false)
	_check("cloth lies downwind", body.global_basis.x.is_equal_approx(Vector3.RIGHT))
	_check("a weaker glow on the ground", cloth.get_shader_parameter(&"lantern").x > 0.0
			and cloth.get_shader_parameter(&"lantern").x < flying_glow)
	var slope := Vector3(-0.4, 1, 0).normalized()
	frame.slots[0].normal = slope
	view.present(frame, 1.0, false)
	_check("sits square on a slope", body.global_basis.y.is_equal_approx(slope))
	# A toy at rest keeps its pose without work, but not its light, its distance or a new place.
	frame.slots[0].still = true
	view.present(frame, 1.0, false)
	var resting := body.transform
	view.present(frame, 0.0, false)
	_check("a resting toy keeps its pose and still goes dark by day", body.transform == resting \
			and cloth.get_shader_parameter(&"lantern") == Vector3.ZERO)
	view.present(frame, 1.0, false)
	_check("and lights up as before at night", cloth.get_shader_parameter(&"lantern").x > 0.0 \
			and cloth.get_shader_parameter(&"lantern").x < flying_glow)
	camera.position.z = 300.0
	view.present(frame, 1.0, false)
	_check("a resting toy still changes to the far version", far.visible and not canopy.visible)
	camera.position.z = 1.0
	frame.slots[0].still = false
	frame.slots[0].position += Vector3.RIGHT
	view.present(frame, 1.0, false)
	_check("a toy that moves again is drawn there", body.position == frame.slots[0].position and canopy.visible)
	frame.slots[0] = _slot("sliding", 1.0, 1.0)
	frame.slots[0].normal = Vector3.BACK
	view.present(frame, 1.0, false)
	_check("cloth falls against the wall", body.global_basis.x.is_equal_approx(Vector3.FORWARD))
	frame.slots[0] = _slot("hanging", 1.0, 1.0)
	frame.slots[0].settle_s = 3.0
	view.present(frame, 1.0, false)
	var first := figure.transform
	frame.slots[0].settle_s = 3.4
	view.present(frame, 1.0, false)
	_check("only the figure swings in a tree", figure.transform != first and canopy.transform == Transform3D.IDENTITY)
	frame.slots[0].settle_s = 3.0
	view.present(frame, 1.0, false)
	_check("the same time gives the same pose", figure.transform == first)
	frame.slots[0] = _slot("floating", 1.0, 1.0)
	frame.slots[0].settle_s = 5.0
	view.present(frame, 1.0, false)
	_check("floats on its back", cloth.get_shader_parameter(&"figure_rows").y == art.pose_row("floating"))
	frame.slots[0] = _slot("lost", 1.0)
	view.present(frame, 1.0, false)
	_check("lost toy is hidden", not body.visible)
	_check("nothing is created after setup", field.find_children("*", "", true, false).size() == nodes)

	view.setup(carrier, field, mount, [])
	_check("empty load removes every node", carrier.get_child_count() == 0 and field.get_child_count() == 0)
	view.setup_preview(carrier, mount, specs.slice(0, 2))
	_check("preview fits the pod alone", field.get_child_count() == 0
			and carrier.get_node("ToyPod/Rolls").material_override.get_shader_parameter(&"loaded") == Vector4(1, 1, 0, 0))
	view.preview_opening(2.0)
	_check("preview opens the hatch", carrier.get_node("ToyPod/Shell").material_override.get_shader_parameter(&"door") == 1.0)
	view.setup_preview(carrier, mount, specs, 1.4, Vector2(0.0, 0.028))
	var shell := carrier.get_node("ToyPod/Shell") as MeshInstance3D
	_check("filler closes the gap over a tapering belly", shell.material_override.get_shader_parameter(&"filler").is_equal_approx(Vector2(0, 0.02))
			and shell.custom_aabb.end.y >= 0.06)
	view.setup_sample(field, specs[2])
	view.present_sample(View.SAMPLE_END, 0.0, 0.6)
	_check("canopy sample", carrier.get_child_count() == 0 and field.get_node("ToyCanopyPreview/Toy0").visible)
	view.dispose()
	_check("dispose leaves nothing", field.get_child_count() == 0)
	screen.free()
	print("Toy parachute view: %d checks, %d failed" % [_checks, _failed])
	quit(1 if _failed else 0)
