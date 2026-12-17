## XPL-05: standalone exploration bench for one pack (first slice: the GP123 V2 + Walbro WJ-71).
## Run:  godot --path app res://explore/explorer.tscn [-- --pack=res://data/exploration/gp123-wj71.json]
## Orbit with the right mouse button or arrow keys, zoom with the wheel or +/-; click a part to inspect it.
## Explode and assembly play advance on an integer 240 Hz tick clock; no shader reads TIME.
extends Node

const Pack := preload("res://explore/exploration_pack.gd")
const Layout := preload("res://explore/explode_layout.gd")
const DEFAULT_PACK := "res://data/exploration/gp123-wj71.json"
const TICK_HZ := 240
const PLAY_RATE := 0.25  # explode units per second while playing

var pack: Dictionary = {}
var parts: Dictionary = {}  # part id -> Node3D
var meshes: Dictionary = {}  # part id -> Array[MeshInstance3D]
var offsets: Dictionary = {}
var amount := 0.0
var direction := 0  # +1 disassembling, -1 assembling, 0 idle
var tick := 0
var selected := ""

var _seconds := 0.0
var _camera: Camera3D
var _yaw := deg_to_rad(35.0)
var _pitch := deg_to_rad(-20.0)
var _distance := 0.9
var _target := Vector3.ZERO
var _slider: HSlider
var _list: ItemList
var _card: RichTextLabel
var _isolate: CheckBox
var _highlight: StandardMaterial3D
var _drag := false


func _ready() -> void:
	var path := DEFAULT_PACK
	for argument in OS.get_cmdline_user_args():
		if argument.begins_with("--pack="):
			path = argument.trim_prefix("--pack=")
	var loaded := Pack.load_file(path)
	if not loaded.ok:
		push_error("Exploration pack refused: " + ", ".join(loaded.errors))
		return
	pack = loaded.pack
	offsets = Layout.assembly_offsets(pack)
	_build_stage()
	_build_ui()
	_apply()


func _build_stage() -> void:
	var world := WorldEnvironment.new()
	var environment := Environment.new()
	environment.background_mode = Environment.BG_COLOR
	environment.background_color = Color(0.12, 0.13, 0.15)
	environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	environment.ambient_light_color = Color(0.55, 0.57, 0.62)
	environment.ambient_light_energy = 0.6
	world.environment = environment
	add_child(world)
	var sun := DirectionalLight3D.new()
	sun.rotation = Vector3(deg_to_rad(-50.0), deg_to_rad(35.0), 0.0)
	sun.light_energy = 1.6
	add_child(sun)
	_camera = Camera3D.new()
	_camera.fov = 40.0
	_camera.near = 0.005
	add_child(_camera)
	var scene := load(str(pack.asset.path)) as PackedScene
	var model := scene.instantiate() as Node3D
	add_child(model)
	for part: Dictionary in pack.parts:
		var node := model.find_child(str(part.node), true, false) as Node3D
		if node == null:
			push_error("Exploration pack node missing in the model: " + str(part.node))
			continue
		parts[part.id] = node
		var list: Array[MeshInstance3D] = []
		if node is MeshInstance3D:
			list.append(node)
		for child in node.find_children("*", "MeshInstance3D", true, false):
			list.append(child)
		meshes[part.id] = list
		node.visible = not part.get("effect", false)
	_highlight = StandardMaterial3D.new()
	_highlight.albedo_color = Color(1.0, 0.55, 0.1, 0.35)
	_highlight.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_highlight.emission_enabled = true
	_highlight.emission = Color(1.0, 0.45, 0.05)
	_highlight.emission_energy_multiplier = 0.6
	_place_camera()


func _build_ui() -> void:
	var layer := CanvasLayer.new()
	add_child(layer)
	var panel := PanelContainer.new()
	panel.position = Vector2(16, 16)
	panel.custom_minimum_size = Vector2(360, 0)
	layer.add_child(panel)
	var column := VBoxContainer.new()
	panel.add_child(column)
	var title := Label.new()
	title.text = str(pack.get("title", pack.id))
	title.add_theme_font_size_override("font_size", 20)
	column.add_child(title)
	var hint := Label.new()
	hint.text = "Right-drag or arrows: orbit · wheel or +/-: zoom · click a part"
	hint.add_theme_font_size_override("font_size", 12)
	column.add_child(hint)
	_slider = HSlider.new()
	_slider.min_value = 0.0
	_slider.max_value = 1.0
	_slider.step = 0.001
	_slider.value_changed.connect(func(v: float) -> void: direction = 0; amount = v; _apply())
	column.add_child(_label("Explode"))
	column.add_child(_slider)
	var buttons := HBoxContainer.new()
	column.add_child(buttons)
	for spec in [["Disassemble", 1], ["Assemble", -1], ["Stop", 0]]:
		var button := Button.new()
		button.text = spec[0]
		var value: int = spec[1]
		button.pressed.connect(func() -> void: direction = value)
		buttons.add_child(button)
	_isolate = CheckBox.new()
	_isolate.text = "Show only the selected assembly"
	_isolate.toggled.connect(func(_on: bool) -> void: _apply())
	column.add_child(_isolate)
	column.add_child(_label("Parts"))
	_list = ItemList.new()
	_list.custom_minimum_size = Vector2(340, 300)
	for part: Dictionary in pack.parts:
		if part.get("effect", false):
			continue
		var index := _list.add_item("%s · %s" % [part.assembly, part.source_name])
		_list.set_item_metadata(index, part.id)
	_list.item_selected.connect(func(index: int) -> void: _select(str(_list.get_item_metadata(index))))
	column.add_child(_list)
	_card = RichTextLabel.new()
	_card.bbcode_enabled = true
	_card.fit_content = true
	_card.custom_minimum_size = Vector2(340, 120)
	column.add_child(_card)
	_select("")


func _label(text: String) -> Label:
	var label := Label.new()
	label.text = text
	return label


func _process(delta: float) -> void:
	# Integer ticks from frame time; playback is a function of ticks, never of frame time directly.
	_seconds += delta
	var due := int(floor(_seconds * TICK_HZ))
	_seconds -= float(due) / TICK_HZ
	for _i in due:
		step()
	_orbit_keys(delta)


## One 240 Hz tick of assembly or disassembly play.
func step() -> void:
	tick += 1
	if direction == 0:
		return
	amount = clampf(amount + direction * PLAY_RATE / TICK_HZ, 0.0, 1.0)
	if amount <= 0.0 or amount >= 1.0:
		direction = 0
	_slider.set_value_no_signal(amount)
	_apply()


func _apply() -> void:
	var where := Layout.positions(pack, amount, offsets)
	var focus := ""
	if _isolate != null and _isolate.button_pressed and not selected.is_empty():
		focus = _part(selected).assembly
	for id in parts:
		var node: Node3D = parts[id]
		node.global_position = where[id]
		var part := _part(id)
		node.visible = not part.get("effect", false) and (focus.is_empty() or part.assembly == focus)


func _select(id: String) -> void:
	if not selected.is_empty():
		for mesh: MeshInstance3D in meshes.get(selected, []):
			mesh.material_overlay = null
	selected = id
	if id.is_empty():
		_card.text = "[i]Select a part in the list or click it.[/i]\nLimits: " + " ".join(pack.get("limits", []))
		return
	for mesh: MeshInstance3D in meshes.get(id, []):
		mesh.material_overlay = _highlight
	var part := _part(id)
	var mass: Variant = part.get("mass")
	var mass_text := "not sourced" if mass == null else "%s %s (%s)" % [mass.value, mass.unit, str(mass.kind).replace("_", " ")]
	_card.text = "[b]%s[/b]\nAssembly: %s\nMaterial: %s\nProcess: %s\nStandard: %s\nMass: %s" % [
		part.source_name, part.assembly, _or_dash(part.get("material")), _or_dash(part.get("process")),
		_or_dash(part.get("standard")), mass_text]
	_apply()


func _or_dash(value: Variant) -> String:
	return "—" if value == null or str(value).is_empty() else str(value)


func _part(id: String) -> Dictionary:
	for part: Dictionary in pack.parts:
		if part.id == id:
			return part
	return {}


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		var button := event as InputEventMouseButton
		if button.button_index == MOUSE_BUTTON_RIGHT:
			_drag = button.pressed
		elif button.pressed and button.button_index == MOUSE_BUTTON_WHEEL_UP:
			_distance = maxf(0.15, _distance * 0.9)
			_place_camera()
		elif button.pressed and button.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			_distance = minf(4.0, _distance * 1.1)
			_place_camera()
		elif button.pressed and button.button_index == MOUSE_BUTTON_LEFT:
			_select(pick(button.position))
	elif event is InputEventMouseMotion and _drag:
		var motion := event as InputEventMouseMotion
		_yaw -= motion.relative.x * 0.008
		_pitch = clampf(_pitch - motion.relative.y * 0.008, -1.45, 1.45)
		_place_camera()


func _orbit_keys(delta: float) -> void:
	var turn := Input.get_axis("ui_left", "ui_right")
	var tilt := Input.get_axis("ui_down", "ui_up")
	var zoom := float(Input.is_key_pressed(KEY_MINUS)) - float(Input.is_key_pressed(KEY_EQUAL))
	if turn == 0.0 and tilt == 0.0 and zoom == 0.0:
		return
	_yaw -= turn * delta * 1.5
	_pitch = clampf(_pitch + tilt * delta * 1.2, -1.45, 1.45)
	_distance = clampf(_distance * (1.0 + zoom * delta), 0.15, 4.0)
	_place_camera()


func _place_camera() -> void:
	var offset := Vector3(cos(_pitch) * sin(_yaw), -sin(_pitch), cos(_pitch) * cos(_yaw)) * _distance
	_camera.position = _target + offset
	_camera.look_at(_target, Vector3.UP)


## The nearest part under a screen point: ray against each visible part's world bounding box,
## then against its triangles for the boxes that were hit.
func pick(screen: Vector2) -> String:
	var origin := _camera.project_ray_origin(screen)
	var normal := _camera.project_ray_normal(screen)
	var best := ""
	var best_distance := INF
	for id in parts:
		if not (parts[id] as Node3D).visible:
			continue
		for mesh: MeshInstance3D in meshes.get(id, []):
			var box := mesh.global_transform * mesh.get_aabb()
			if box.intersects_ray(origin, normal) == null:
				continue
			var local_origin := mesh.global_transform.affine_inverse() * origin
			var local_normal := (mesh.global_transform.basis.inverse() * normal).normalized()
			var hit := _ray_mesh(mesh.mesh, local_origin, local_normal)
			if hit < INF:
				var distance := (mesh.global_transform * (local_origin + local_normal * hit)).distance_to(origin)
				if distance < best_distance:
					best_distance = distance
					best = id
	return best


static func _ray_mesh(mesh: Mesh, origin: Vector3, normal: Vector3) -> float:
	var nearest := INF
	var faces := mesh.get_faces()
	for i in range(0, faces.size(), 3):
		var hit: Variant = Geometry3D.ray_intersects_triangle(origin, normal, faces[i], faces[i + 1], faces[i + 2])
		if hit != null:
			nearest = minf(nearest, origin.distance_to(hit))
	return nearest
