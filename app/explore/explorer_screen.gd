## XPL-03 / XPL-09: "Explore This Model", the in-app exploration screen (docs/plans/aircraft-exploration-mode.md).
## Shows one or more `openrc-exploration v1` packs (the whole airframe, the engine) in an isolated 3D world:
## exploded view, part list and search, system filters, covering modes, cutaway, part cards and picking, and the
## source file's own mechanisms (XPL-06/07): the engine running, throttle and choke, measured motion replayed, plus
## the file's section cut. Explode and mechanism play advance on an integer 240 Hz tick clock; transforms are
## applied once per frame. No shader reads TIME. Nothing here touches simulation state.
##
## Labs (XPL-06 onward): a pack may list `labs` [{id, label, script}]. Each script is instantiated with new() and
## receives, in order: attach(explorer, panel: VBoxContainer, stage: Node3D) once the model is bound; tick() on every
## 240 Hz tick after the explorer's own step; flush() once per frame after transforms and view are applied; detach()
## before the model is freed. A lab builds its UI in `panel` and its 3D effects under `stage` (the explorer's isolated
## world, model frame). It may read pack, parts, meshes, by_id, mechanism_values, running, run_rpm, amount, section,
## selected and tick, and call set_mechanism(), select_part(), focus_part(), motion() and set_lab_status(). Labs animate
## from `tick` only (TICK_HZ per second), never from frame time or a shader's TIME.
extends CanvasLayer

const Wheel := preload("res://input/wheel.gd")
const Screen = preload("res://ui/screen.gd")
const Widgets = preload("res://ui/widgets.gd")
const Pack = preload("res://explore/exploration_pack.gd")
const Layout = preload("res://explore/explode_layout.gd")
const Materials = preload("res://explore/explorer_materials.gd")
const EngineModel = preload("res://explore/labs/engine_lab_model.gd")

signal close_requested

const TICK_HZ := 240
const PLAY_RATE := 0.25 # explode units per second while playing
const PANEL_WIDTH := 520.0
const ASSEMBLY_NAMES := {
	"core": "Fuselage", "wing_left": "Left wing", "wing_right": "Right wing",
	"horizontal_tail": "Stabilizer and elevator", "vertical_tail": "Fin and rudder", "gear": "Landing gear",
	"engine": "Engine", "propeller": "Propeller", "crankcase": "Crankcase", "rotating": "Crank and pistons",
	"cylinders": "Cylinders", "intake": "Intake", "carburettor": "Carburettor", "ignition": "Ignition",
	"exhaust": "Exhaust", "mount": "Mount",
}
const SYSTEM_NAMES := {
	"structure": "Structure", "covering": "Covering", "controls": "Controls", "radio": "Radio",
	"fuel": "Fuel", "engine": "Engine", "propeller": "Propeller", "gear": "Gear",
}
const SYSTEM_COLORS := {
	"structure": Color(0.86, 0.66, 0.42), "covering": Color(0.78, 0.12, 0.14), "controls": Color(0.35, 0.75, 1.0),
	"radio": Color(0.55, 0.9, 0.45), "fuel": Color(1.0, 0.82, 0.25), "engine": Color(0.75, 0.76, 0.8),
	"propeller": Color(0.25, 0.25, 0.28), "gear": Color(0.95, 0.5, 0.2),
}
enum Covering { SOLID, SEE_THROUGH, HIDDEN }
const RUN_RPM := [30.0, 60.0, 120.0, 300.0, 600.0] # crank speeds offered while running (shown slowed down)

var sources: Array = [] # [{label, path}]
var aircraft_name := ""
var pack: Dictionary = {}
var parts: Dictionary = {} # part id -> Node3D
var meshes: Dictionary = {} # part id -> Array[MeshInstance3D]
var by_id: Dictionary = {} # part id -> part dictionary
var offsets: Dictionary = {}
var amount := 0.0
var direction := 0 # +1 disassembling, -1 assembling, 0 idle
var tick := 0
var selected := ""
var covering_mode := Covering.SEE_THROUGH
var cutaway := false
var color_by_system := false
var isolate := false
var ghost := false # the other parts turn translucent around the selection
var hidden_systems: Dictionary = {}
var load_error := ""
var section := false # the source file's section cut (alternate cut meshes)
var running := false # the cyclic mechanism (the engine) turns
var run_rpm := 60.0
var mechanism_values: Dictionary = {} # mechanism id -> value (crank: degrees)
var show_flow := false # the pack's illustrative fuel path glows, part by part
var limits_open := false # the part card shows all of the pack's limits, not only the first
var flow_head := 0.0 # position of the glow along the path, in parts

var _screen: Control
var _viewport: SubViewport
var _view: SubViewportContainer
var _stage: Node3D
var _model: Node3D
var _camera: Camera3D
var _yaw := deg_to_rad(-35.0)
var _pitch := deg_to_rad(-18.0)
var _distance := 3.0
var _target := Vector3.ZERO
var _seconds := 0.0
var _pending_path := ""
var _source_index := 0
var _drag_button := MOUSE_BUTTON_NONE
var _drag_distance := 0.0
var _faces: Dictionary = {} # Mesh -> PackedVector3Array
var _solid_covering: Dictionary = {} # Material -> opaque copy
var _system_materials: Dictionary = {}
var _highlight: StandardMaterial3D
var _previous_3d_disabled := false
var _seat: Dictionary = {} # part id -> Vector3 (rest pivot)
var _group: Dictionary = {} # part id -> Vector3 (its assembly's mean offset)
var _spread: Dictionary = {} # part id -> Vector3 (its own offset less the assembly's)
var _ramp_a := 0.0 # assembly and part explode levels for the current amount (explode_layout.gd)
var _ramp_b := 0.0
var _tracks: Dictionary = {} # mechanism id -> {part id: Array of [Vector3, Quaternion]}
var _phase: Dictionary = {} # mechanism id -> [low, high, t, nearest] for its current value
var _dirty_parts: Dictionary = {} # part ids whose mechanisms changed since the last frame
var _to_local: Dictionary = {} # part id -> its parent's inverse global transform (set once; parents never move)
var _layout_dirty := true
var _view_dirty := true
var _motion_dirty := true
var _effects_dirty := false # an effect part (spark, flame) moved: only effect visibility needs updating
# The transform pass's inputs in part order, filled once at load (the hot loop reads arrays, not dictionaries).
var _index: Dictionary = {} # part id -> index into the arrays below
var _nodes: Array[Node3D] = []
var _seats := PackedVector3Array()
var _groups := PackedVector3Array()
var _spreads := PackedVector3Array()
var _bases: Array[Basis] = []
var _locals: Array[Transform3D] = []
var _cuts: Array = [] # Node3D or null
var _movers: Array = [] # Array of mechanism dictionaries (empty when none moves the part)
var _effect_flags := PackedByteArray()
var _effect_ids: Array[String] = []
var _rest_basis: Dictionary = {} # part id -> global Basis at load
var _section_nodes: Dictionary = {} # part id -> Node3D (cut mesh)
var _moved_by: Dictionary = {} # part id -> Array of mechanism dictionaries that move it
var _mechanisms: Dictionary = {} # mechanism id -> mechanism dictionary
var _reeds: Array[MeshInstance3D] = []
var _operation_box: VBoxContainer
var _operation_label: Label
var _readout: Label
var _mechanism_sliders: Dictionary = {} # mechanism id -> HSlider
var _run_check: CheckButton
var _section_check: CheckButton
var _ghost: StandardMaterial3D
var _view_checks: Dictionary = {} # property -> CheckButton
var labs: Array = [] # lab instances for the current pack
var _materials := Materials.new()
var _labs_box: VBoxContainer
var _lab_status := ""
var _flow_parts: Array = [] # part ids in path order
var _flow_overlays: Dictionary = {} # part id -> StandardMaterial3D
var _flow_check: CheckButton
var _hover_label: Label
var _hover_point := Vector2.ZERO
var _hover_pending := false
var _hover_wait := 0.0
var hovered := ""

var _title: Label
var _status: Label
var _source_buttons: Array[Button] = []
var _slider: HSlider
var _covering: OptionButton
var _systems_box: GridContainer
var _systems_label: Label
var _system_checks: Dictionary = {}
var _search: LineEdit
var _tree: Tree
var _card: RichTextLabel
var _card_panel: PanelContainer
var done_button: Button


func _init(pack_sources: Array = [], name_text := "", shared_theme: Theme = null) -> void:
	name = "Explorer"
	layer = 12
	sources = pack_sources
	aircraft_name = name_text
	_screen = Screen.mount(self, "ExplorerScreen", shared_theme)
	_screen.escape_before_gui = true
	_screen.close_requested.connect(func() -> void: close_requested.emit())
	var backdrop := ColorRect.new()
	backdrop.color = Color(0.07, 0.08, 0.1)
	backdrop.set_anchors_preset(Control.PRESET_FULL_RECT)
	_screen.add_child(backdrop)
	_build_view()
	_build_panel()
	_hover_label = Widgets.label("", "SecondaryLabel", false, false)
	_hover_label.name = "HoverLabel"
	_hover_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hover_label.add_theme_color_override("font_color", Color(1.0, 0.86, 0.6))
	_hover_label.add_theme_color_override("font_outline_color", Color(0.0, 0.0, 0.0, 0.85))
	_hover_label.add_theme_constant_override("outline_size", 6)
	_hover_label.visible = false
	_screen.add_child(_hover_label)
	_highlight = StandardMaterial3D.new()
	_highlight.albedo_color = Color(1.0, 0.55, 0.1, 0.35)
	_highlight.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_highlight.emission_enabled = true
	_highlight.emission = Color(1.0, 0.45, 0.05)
	_highlight.emission_energy_multiplier = 0.6
	_highlight.no_depth_test = true
	_ghost = StandardMaterial3D.new()
	_ghost.albedo_color = Color(0.7, 0.75, 0.82, 0.035)
	_ghost.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_ghost.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_ghost.cull_mode = BaseMaterial3D.CULL_BACK


func _ready() -> void:
	# The explorer covers the whole window; the scene behind it need not render while it is open.
	var host := get_viewport()
	_previous_3d_disabled = host.disable_3d
	host.disable_3d = true
	if not sources.is_empty():
		open_source(0)


func _exit_tree() -> void:
	var host := get_viewport()
	if host != null:
		host.disable_3d = _previous_3d_disabled


func _build_view() -> void:
	_view = SubViewportContainer.new()
	_view.name = "ExplorerView"
	_view.stretch = true
	_view.set_anchors_preset(Control.PRESET_FULL_RECT)
	_view.focus_mode = Control.FOCUS_ALL
	_view.mouse_filter = Control.MOUSE_FILTER_STOP
	_view.gui_input.connect(_on_view_input)
	_screen.add_child(_view)
	_viewport = SubViewport.new()
	_viewport.own_world_3d = true
	_viewport.msaa_3d = Viewport.MSAA_4X
	_viewport.handle_input_locally = false
	_view.add_child(_viewport)
	_stage = Node3D.new()
	_viewport.add_child(_stage)
	var world := WorldEnvironment.new()
	# A studio backdrop: a static grey-blue gradient (built-in procedural sky, no time input) that dark parts such
	# as tyres, servo cases and carbon read against, and that lights the model's shadowed sides.
	var backdrop := ProceduralSkyMaterial.new()
	backdrop.sky_top_color = Color(0.46, 0.49, 0.56)
	backdrop.sky_horizon_color = Color(0.3, 0.32, 0.37)
	backdrop.ground_horizon_color = Color(0.3, 0.32, 0.37)
	backdrop.ground_bottom_color = Color(0.2, 0.21, 0.24)
	backdrop.sun_angle_max = 0.0
	backdrop.use_debanding = true
	var sky := Sky.new()
	sky.sky_material = backdrop
	sky.radiance_size = Sky.RADIANCE_SIZE_64
	var environment := Environment.new()
	environment.background_mode = Environment.BG_SKY
	environment.sky = sky
	environment.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	environment.ambient_light_energy = 0.9
	environment.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	environment.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	world.environment = environment
	_stage.add_child(world)
	var key := DirectionalLight3D.new()
	key.rotation = Vector3(deg_to_rad(-48.0), deg_to_rad(-35.0), 0.0)
	key.light_energy = 1.5
	_stage.add_child(key)
	var fill := DirectionalLight3D.new()
	fill.rotation = Vector3(deg_to_rad(-20.0), deg_to_rad(150.0), 0.0)
	fill.light_energy = 0.45
	_stage.add_child(fill)
	var rim := DirectionalLight3D.new() # from behind and above: edges silhouettes against the backdrop
	rim.rotation = Vector3(deg_to_rad(-30.0), deg_to_rad(200.0), 0.0)
	rim.light_energy = 0.7
	_stage.add_child(rim)
	_camera = Camera3D.new()
	_camera.fov = 38.0
	_camera.near = 0.01
	_camera.far = 200.0
	_stage.add_child(_camera)


func _build_panel() -> void:
	var panel := PanelContainer.new()
	panel.name = "ExplorerPanel"
	panel.theme_type_variation = "Card"
	panel.anchor_left = 1.0
	panel.anchor_right = 1.0
	panel.anchor_top = 0.0
	panel.anchor_bottom = 1.0
	panel.offset_left = -PANEL_WIDTH - 20.0
	panel.offset_right = -20.0
	panel.offset_top = 20.0
	panel.offset_bottom = -20.0
	panel.grow_horizontal = Control.GROW_DIRECTION_BEGIN # wider content grows into the view, never off screen
	_screen.add_child(panel)
	var shell := VBoxContainer.new()
	shell.add_theme_constant_override("separation", 10)
	panel.add_child(shell)
	_title = Widgets.label("Explore This Model", "TitleLabel", true)
	shell.add_child(_title)
	shell.add_child(Widgets.label(aircraft_name, "SectionLabel", true, false))
	if sources.size() > 1:
		var tabs := HBoxContainer.new()
		tabs.add_theme_constant_override("separation", 8)
		shell.add_child(tabs)
		for index in sources.size():
			var tab := Widgets.button(str(sources[index].label), "", "ExplorerSource%d" % index)
			tab.toggle_mode = true
			tab.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			tab.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			tab.pressed.connect(open_source.bind(index))
			tabs.add_child(tab)
			_source_buttons.append(tab)
	_status = Widgets.label("", "SecondaryLabel", true)
	_status.name = "ExplorerStatus"
	shell.add_child(_status)
	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	shell.add_child(scroll)
	var body := VBoxContainer.new()
	body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	body.add_theme_constant_override("separation", 8)
	scroll.add_child(body)

	body.add_child(Widgets.label("Exploded view", "SectionLabel"))
	_slider = HSlider.new()
	_slider.name = "ExplodeSlider"
	_slider.min_value = 0.0
	_slider.max_value = 1.0
	_slider.step = 0.001
	_slider.accessibility_name = "Explode"
	_slider.value_changed.connect(func(value: float) -> void:
		direction = 0
		amount = value
		_layout_dirty = true)
	body.add_child(_slider)
	var play := HBoxContainer.new()
	play.add_theme_constant_override("separation", 8)
	body.add_child(play)
	for spec: Array in [["Disassemble", 1, "Disassemble"], ["Assemble", -1, "Assemble"], ["Stop", 0, "StopPlay"]]:
		var button := Widgets.button(spec[0], "", spec[2])
		button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var value: int = spec[1]
		button.pressed.connect(func() -> void: direction = value)
		play.add_child(button)

	_labs_box = VBoxContainer.new()
	_labs_box.name = "Labs"
	_labs_box.add_theme_constant_override("separation", 8)
	body.add_child(_labs_box)
	_operation_label = Widgets.label("Operation", "SectionLabel")
	body.add_child(_operation_label)
	_operation_box = VBoxContainer.new()
	_operation_box.name = "Operation"
	body.add_child(_operation_box)

	body.add_child(Widgets.label("View", "SectionLabel"))
	var covering_row := HBoxContainer.new()
	body.add_child(covering_row)
	var covering_label := Widgets.label("Covering", "")
	covering_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	covering_row.add_child(covering_label)
	_covering = OptionButton.new()
	_covering.name = "CoveringMode"
	_covering.add_item("Solid", Covering.SOLID)
	_covering.add_item("See-through", Covering.SEE_THROUGH)
	_covering.add_item("Hidden", Covering.HIDDEN)
	_covering.select(Covering.SEE_THROUGH)
	_covering.item_selected.connect(func(index: int) -> void:
		covering_mode = _covering.get_item_id(index) as Covering
		_view_dirty = true)
	covering_row.add_child(_covering)
	Widgets.fit_option_popup(_covering)
	for spec: Array in [["Cutaway: hide the left half", "Cutaway", "cutaway"],
			["Colour by system", "ColorBySystem", "color_by_system"], ["Show only the selected assembly", "Isolate", "isolate"],
			["Ghost the other parts", "Ghost", "ghost"]]:
		var check := CheckButton.new()
		check.text = spec[0]
		check.name = spec[1]
		var property: String = spec[2]
		check.toggled.connect(func(on: bool) -> void:
			set(property, on)
			_view_dirty = true)
		body.add_child(check)
		_view_checks[property] = check

	_systems_label = Widgets.label("Systems", "SectionLabel")
	body.add_child(_systems_label)
	_systems_box = GridContainer.new()
	_systems_box.columns = 2
	body.add_child(_systems_box)

	body.add_child(Widgets.label("Parts", "SectionLabel"))
	_search = LineEdit.new()
	_search.name = "PartSearch"
	_search.placeholder_text = "Search parts"
	_search.clear_button_enabled = true
	_search.text_changed.connect(func(_text: String) -> void: _fill_tree())
	body.add_child(_search)
	_tree = Tree.new()
	_tree.name = "PartTree"
	_tree.hide_root = true
	_tree.custom_minimum_size = Vector2(0, 260)
	_tree.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_tree.item_selected.connect(func() -> void:
		var item := _tree.get_selected()
		if item != null and item.get_metadata(0) != null:
			select_part(str(item.get_metadata(0)), false))
	_tree.item_activated.connect(func() -> void:
		var item := _tree.get_selected()
		if item != null and item.get_metadata(0) != null:
			focus_part(str(item.get_metadata(0))))
	body.add_child(_tree)
	_tree.custom_minimum_size = Vector2(0, 360)
	# The selected part's card floats over the view, bottom-left, so the list keeps its room.
	_card_panel = PanelContainer.new()
	_card_panel.name = "PartCardPanel"
	_card_panel.theme_type_variation = "Card"
	_card_panel.anchor_top = 1.0
	_card_panel.anchor_bottom = 1.0
	_card_panel.offset_left = 20.0
	_card_panel.offset_right = 20.0 + PANEL_WIDTH
	_card_panel.offset_bottom = -20.0
	_card_panel.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_card_panel.mouse_filter = Control.MOUSE_FILTER_PASS
	_screen.add_child(_card_panel)
	_card = RichTextLabel.new()
	_card.name = "PartCard"
	_card.bbcode_enabled = true
	_card.fit_content = true
	_card.selection_enabled = true
	_card.scroll_active = false
	_card.meta_clicked.connect(func(meta: Variant) -> void:
		if str(meta) == "limits":
			limits_open = not limits_open
			select_part(selected, false))
	_card_panel.add_child(_card)

	shell.add_child(Widgets.label("Drag: orbit · Right-drag: pan · Wheel: zoom · Click: select · Double-click: focus · F: frame all",
		"SecondaryLabel", true))
	var footer := HBoxContainer.new()
	footer.add_theme_constant_override("separation", 8)
	shell.add_child(footer)
	var frame := Widgets.button("Frame all", "", "FrameAll")
	frame.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	frame.pressed.connect(frame_all)
	footer.add_child(frame)
	done_button = Widgets.button("Done", "PrimaryButton", "Done")
	done_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	done_button.pressed.connect(func() -> void: close_requested.emit())
	footer.add_child(done_button)


## Loads source `index` in the background; the panel stays usable meanwhile.
func open_source(index: int) -> void:
	if index < 0 or index >= sources.size():
		return
	for i in _source_buttons.size():
		_source_buttons[i].set_pressed_no_signal(i == index)
	_source_index = index
	var loaded := Pack.load_file(str(sources[index].path))
	if not loaded.ok:
		load_error = "; ".join(loaded.errors)
		_status.text = tr("This model could not be opened.") + " " + load_error
		push_error("Exploration pack refused: " + load_error)
		return
	load_error = ""
	_clear_model()
	pack = loaded.pack
	offsets = Layout.assembly_offsets(pack)
	by_id = {}
	for part: Dictionary in pack.parts:
		by_id[part.id] = part
	amount = 0.0
	direction = 0
	_slider.set_value_no_signal(0.0)
	_pending_path = str(pack.asset.path)
	_status.text = tr("Loading the model…")
	if ResourceLoader.load_threaded_request(_pending_path, "PackedScene") != OK:
		_finish_loading(load(_pending_path) as PackedScene)


func _clear_model() -> void:
	for lab: Object in labs:
		if lab.has_method("detach"):
			lab.detach()
	labs = []
	_lab_status = ""
	if _labs_box != null:
		for child in _labs_box.get_children():
			child.queue_free()
	if _model != null:
		_model.queue_free()
	_model = null
	parts = {}
	meshes = {}
	_faces = {}
	selected = ""
	_pending_path = ""
	_rest_basis = {}
	_section_nodes = {}
	_moved_by = {}
	_mechanisms = {}
	_reeds.clear()
	_tracks = {}
	_phase = {}
	_dirty_parts = {}
	_seat = {}
	_group = {}
	_spread = {}
	_to_local = {}
	by_id = {}
	_pack_arrays() # empty: no pass touches the freed model's nodes
	_flow_parts = []
	_flow_overlays = {}
	show_flow = false
	flow_head = 0.0
	mechanism_values = {}
	running = false
	section = false


func _finish_loading(scene: PackedScene) -> void:
	_pending_path = ""
	if scene == null:
		load_error = "missing model " + str(pack.asset.path)
		_status.text = tr("This model could not be opened.")
		return
	_model = scene.instantiate() as Node3D
	_stage.add_child(_model)
	_materials.apply(_model)
	# Every node by name in one walk (the first in tree order wins, as find_child would): a per-part find_child
	# searched the whole tree for each of the airframe's 1,457 parts.
	var named := {}
	for child: Node in _model.find_children("*", "Node3D", true, false):
		if not named.has(child.name):
			named[child.name] = child
	var missing := 0
	for part: Dictionary in pack.parts:
		var node := named.get(StringName(str(part.node))) as Node3D
		if node == null:
			missing += 1
			continue
		parts[part.id] = node
		var list: Array[MeshInstance3D] = []
		if node is MeshInstance3D:
			list.append(node)
		for child in node.find_children("*", "MeshInstance3D", true, false):
			list.append(child)
		meshes[part.id] = list
		for mesh in list:
			if mesh.get_blend_shape_count() == 1 and mesh.find_blend_shape_by_name(&"ReedLift") == 0:
				_reeds.append(mesh)
		_rest_basis[part.id] = node.global_transform.basis
		var parent := node.get_parent() as Node3D
		_to_local[part.id] = parent.global_transform.affine_inverse() if parent != null else Transform3D.IDENTITY
		# The reference layout's terms, once: seat + group * a + (explode - group) * b (explode_layout.gd).
		var group: Vector3 = offsets.get(part.assembly, Vector3.ZERO)
		_seat[part.id] = Vector3(part.seat[0], part.seat[1], part.seat[2])
		_group[part.id] = group
		_spread[part.id] = Vector3(part.explode[0], part.explode[1], part.explode[2]) - group
		if part.has("section_node"):
			var cut := named.get(StringName(str(part.section_node))) as Node3D
			if cut != null:
				_section_nodes[part.id] = cut
				cut.visible = false
	for mechanism: Dictionary in pack.get("mechanisms", []):
		_mechanisms[mechanism.id] = mechanism
		var parsed := {}
		for id: String in mechanism.get("parts", {}):
			var samples: Array = []
			for sample: Array in mechanism.parts[id]:
				samples.append([Vector3(sample[0], sample[1], sample[2]), Quaternion(sample[3], sample[4], sample[5], sample[6])])
			parsed[id] = samples
		_tracks[mechanism.id] = parsed
		mechanism_values[mechanism.id] = clampf(0.0, float(mechanism["values"][0]), float(mechanism["values"][-1]))
		_update_phase(mechanism)
		for id: String in mechanism.get("parts", {}).keys() + mechanism.get("visibility", {}).keys():
			if not _moved_by.has(id):
				_moved_by[id] = []
			_moved_by[id].append(mechanism)
	for flow: Dictionary in pack.get("flows", []):
		for id: String in flow.parts:
			if parts.has(id):
				_flow_parts.append(id)
				var glow := StandardMaterial3D.new()
				glow.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
				glow.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
				glow.albedo_color = Color(1.0, 0.62, 0.12, 0.0)
				glow.no_depth_test = true
				_flow_overlays[id] = glow
		break # one flow (fuel) for now
	_pack_arrays()
	if missing > 0:
		push_error("Exploration pack: %d part nodes missing in %s" % [missing, pack.asset.path])
	_status.text = tr("%d parts · %s") % [parts.size(), str(pack.get("title", ""))]
	_fill_systems()
	_fill_operation()
	_fill_tree()
	_apply()
	_attach_labs()
	# The pack's opening view (an engine bench is seen from ahead), else the rear quarter.
	var view: Dictionary = pack.get("view", {})
	_yaw = deg_to_rad(float(view.get("yaw_deg", -35.0)))
	_pitch = deg_to_rad(float(view.get("pitch_deg", -18.0)))
	frame_all()
	select_part("")


## The transform pass's inputs as arrays in part order (after the part, section and mechanism tables are built).
func _pack_arrays() -> void:
	_index.clear()
	_nodes.clear()
	_bases.clear()
	_locals.clear()
	_cuts.clear()
	_movers.clear()
	_effect_ids.clear()
	_seats.resize(0)
	_groups.resize(0)
	_spreads.resize(0)
	_effect_flags.resize(0)
	for id: String in parts:
		_index[id] = _nodes.size()
		_nodes.append(parts[id])
		_seats.append(_seat[id])
		_groups.append(_group[id])
		_spreads.append(_spread[id])
		_bases.append(_rest_basis[id])
		_locals.append(_to_local[id])
		_cuts.append(_section_nodes.get(id))
		_movers.append(_moved_by.get(id, []))
		var effect := bool(by_id[id].get("effect", false))
		_effect_flags.append(1 if effect else 0)
		if effect:
			_effect_ids.append(id)


func _fill_systems() -> void:
	for child in _systems_box.get_children():
		child.queue_free()
	_system_checks = {}
	var systems: Array = pack.get("systems", [])
	_systems_label.visible = not systems.is_empty()
	_systems_box.visible = not systems.is_empty()
	_covering.get_parent().visible = systems.has("covering")
	for system: String in systems:
		var check := CheckBox.new()
		check.name = "System_" + system
		check.text = tr(SYSTEM_NAMES.get(system, system.capitalize())) + " (%d)" % _count_system(system)
		check.button_pressed = not hidden_systems.has(system)
		check.add_theme_color_override("font_color", SYSTEM_COLORS.get(system, Color.WHITE).lerp(Color.WHITE, 0.35))
		check.toggled.connect(func(on: bool) -> void:
			if on:
				hidden_systems.erase(system)
			else:
				hidden_systems[system] = true
			_view_dirty = true)
		_systems_box.add_child(check)
		_system_checks[system] = check


func _count_system(system: String) -> int:
	var count := 0
	for part: Dictionary in pack.parts:
		count += int(part.get("system", "") == system)
	return count


## Instantiates the pack's labs (see the header). A lab that fails to load is reported and skipped.
func _attach_labs() -> void:
	for spec: Dictionary in pack.get("labs", []):
		var script := load(str(spec.script)) as Script
		if script == null:
			push_error("Exploration lab missing: " + str(spec.script))
			continue
		var lab: Object = script.new()
		var section := VBoxContainer.new()
		section.name = "Lab_" + str(spec.id)
		_labs_box.add_child(section)
		section.add_child(Widgets.label(tr(str(spec.label)), "SectionLabel"))
		var stage := Node3D.new()
		stage.name = "LabStage_" + str(spec.id)
		_model.add_child(stage)
		if lab.has_method("attach"):
			lab.attach(self, section, stage)
		labs.append(lab)


## Camera from a yaw and pitch in degrees about the current target (labs' view presets).
func view_from(yaw_deg: float, pitch_deg: float) -> void:
	_yaw = deg_to_rad(yaw_deg)
	_pitch = clampf(deg_to_rad(pitch_deg), -1.5, 1.5)
	_place_camera()


## Runs or stops the cyclic mechanism (the engine), keeping its control in step.
func set_running(on: bool) -> void:
	running = on
	_motion_dirty = true
	_view_dirty = true


## Shows or hides the source's section cut, keeping its control in step.
func set_section(on: bool) -> void:
	section = on
	_view_dirty = true
	_motion_dirty = true


## A lab's one-line status, shown with the operation readout.
func set_lab_status(text: String) -> void:
	_lab_status = text


## The source's mechanisms as controls: a cyclic one runs (with a speed), a range one is a slider.
func _fill_operation() -> void:
	for child in _operation_box.get_children():
		child.queue_free()
	_mechanism_sliders = {}
	_run_check = null
	_section_check = null
	_flow_check = null
	var list: Array = pack.get("mechanisms", [])
	var has_section := not _section_nodes.is_empty()
	_operation_label.visible = not list.is_empty() or has_section or not _flow_parts.is_empty()
	_operation_box.visible = _operation_label.visible
	for mechanism: Dictionary in list:
		var id := str(mechanism.id)
		if mechanism.kind == "cyclic":
			var run := CheckButton.new()
			run.name = "Run_" + id
			run.text = tr(str(mechanism.label))
			run.toggled.connect(func(on: bool) -> void:
				running = on
				_motion_dirty = true
				_view_dirty = true)
			_operation_box.add_child(run)
			_run_check = run
			var speed_row := HBoxContainer.new()
			_operation_box.add_child(speed_row)
			var speed_label := Widgets.label("", "")
			speed_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			speed_row.add_child(speed_label)
			var speed := OptionButton.new()
			speed.name = "Speed_" + id
			for rpm: float in RUN_RPM:
				speed.add_item(tr("%d rpm") % int(rpm))
			speed.select(RUN_RPM.find(run_rpm))
			speed.item_selected.connect(func(index: int) -> void: run_rpm = RUN_RPM[index])
			speed_label.text = tr("Speed (slowed down)")
			speed_row.add_child(speed)
			Widgets.fit_option_popup(speed)
		else:
			var row := HBoxContainer.new()
			_operation_box.add_child(row)
			var name_label := Widgets.label(tr(str(mechanism.label)), "")
			name_label.custom_minimum_size.x = 150
			row.add_child(name_label)
			var slider := HSlider.new()
			slider.name = "Mechanism_" + id
			slider.min_value = float(mechanism["values"][0])
			slider.max_value = float(mechanism["values"][-1])
			slider.step = (slider.max_value - slider.min_value) / 200.0
			slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			slider.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			slider.accessibility_name = tr(str(mechanism.label))
			slider.value_changed.connect(func(value: float) -> void: set_mechanism(id, value))
			row.add_child(slider)
			_mechanism_sliders[id] = slider
	if not _flow_parts.is_empty():
		var flow := CheckButton.new()
		flow.name = "FuelPath"
		flow.text = tr("Show the fuel path")
		flow.tooltip_text = tr(str(pack.flows[0].get("source", "")))
		flow.toggled.connect(func(on: bool) -> void:
			show_flow = on
			_view_dirty = true)
		_operation_box.add_child(flow)
		_flow_check = flow
	if has_section:
		var cut := CheckButton.new()
		cut.name = "SectionCut"
		cut.text = tr(str(pack.get("section", {}).get("label", "Section cut")))
		cut.tooltip_text = tr(str(pack.get("section", {}).get("source", "")))
		cut.toggled.connect(func(on: bool) -> void:
			section = on
			_view_dirty = true
			_motion_dirty = true)
		_operation_box.add_child(cut)
		_section_check = cut
	_readout = Widgets.label("", "SecondaryLabel", true)
	_readout.name = "OperationReadout"
	_operation_box.add_child(_readout)


## Sets a mechanism's control value (clamped to its sampled range; a cyclic one wraps at 360°).
func set_mechanism(id: String, value: float) -> void:
	var mechanism: Dictionary = _mechanisms.get(id, {})
	if mechanism.is_empty():
		return
	if mechanism.kind == "cyclic":
		value = fposmod(value, 360.0)
	else:
		value = clampf(value, float(mechanism["values"][0]), float(mechanism["values"][-1]))
	mechanism_values[id] = value
	_update_phase(mechanism)
	_motion_dirty = true
	for part_id: String in mechanism.get("parts", {}):
		_dirty_parts[part_id] = true
	for part_id: String in mechanism.get("visibility", {}):
		_dirty_parts[part_id] = true
	var slider: HSlider = _mechanism_sliders.get(id)
	if slider != null and is_instance_valid(slider) and not is_equal_approx(slider.value, value):
		slider.set_value_no_signal(value)


## Where a mechanism's current value falls between its samples: [low, high, t, nearest].
func _update_phase(mechanism: Dictionary) -> void:
	var values: Array = mechanism["values"]
	var value := float(mechanism_values.get(mechanism.id, values[0]))
	var count := values.size()
	var position := 0.0
	if mechanism.kind == "cyclic":
		var span := float(values[1]) - float(values[0])
		position = fposmod(value - float(values[0]), span * count) / span
	else:
		position = float(count - 1)
		for k in range(count - 1):
			if value <= float(values[k + 1]):
				position = k + clampf((value - float(values[k])) / maxf(float(values[k + 1]) - float(values[k]), 1e-9), 0.0, 1.0)
				break
	var low := int(floor(position)) % count
	var high := (low + 1) % count if mechanism.kind == "cyclic" else mini(low + 1, count - 1)
	_phase[mechanism.id] = [low, high, position - floor(position), int(round(position)) % count]


## A mechanism's sampled motion for one part at the current value: [delta: Vector3, rotation: Quaternion, shown].
func motion(mechanism: Dictionary, id: String) -> Array:
	var phase: Array = _phase[mechanism.id]
	var shown := true
	var visibility: Array = mechanism.get("visibility", {}).get(id, [])
	if not visibility.is_empty():
		shown = int(visibility[phase[3]]) == 1
	var track: Array = _tracks.get(mechanism.id, {}).get(id, [])
	if track.is_empty():
		return [Vector3.ZERO, Quaternion.IDENTITY, shown]
	var a: Array = track[phase[0]]
	var b: Array = track[phase[1]]
	var t: float = phase[2]
	return [(a[0] as Vector3).lerp(b[0], t), (a[1] as Quaternion).slerp(b[1], t), shown]


func _fill_tree() -> void:
	if _tree == null:
		return
	_tree.clear()
	var root := _tree.create_item()
	var query := _search.text.strip_edges().to_lower()
	var groups := {}
	for assembly: String in pack.get("assemblies", []):
		var group := _tree.create_item(root)
		group.set_text(0, tr(ASSEMBLY_NAMES.get(assembly, assembly.capitalize())))
		group.set_selectable(0, false)
		group.collapsed = query.is_empty()
		groups[assembly] = group
	for part: Dictionary in pack.parts:
		if part.get("effect", false):
			continue
		var text := part_label(part)
		if not query.is_empty() and not text.to_lower().contains(query) and not str(part.source_name).to_lower().contains(query):
			continue
		var item := _tree.create_item(groups.get(part.assembly, root))
		item.set_text(0, text)
		item.set_tooltip_text(0, str(part.source_name))
		item.set_metadata(0, part.id)
		if part.id == selected:
			item.select(0)
	for assembly in groups:
		var group: TreeItem = groups[assembly]
		if group.get_child_count() == 0:
			group.free()
		else:
			group.set_text(0, group.get_text(0) + " (%d)" % group.get_child_count())


static func part_label(part: Dictionary) -> String:
	var text := str(part.get("label", ""))
	return text if not text.is_empty() else str(part.source_name).replace("_", " ")


func _process(delta: float) -> void:
	if not _pending_path.is_empty():
		var state := ResourceLoader.load_threaded_get_status(_pending_path)
		if state == ResourceLoader.THREAD_LOAD_LOADED:
			_finish_loading(ResourceLoader.load_threaded_get(_pending_path) as PackedScene)
		elif state != ResourceLoader.THREAD_LOAD_IN_PROGRESS:
			_finish_loading(null)
	# Integer ticks from frame time; playback is a function of ticks, never of frame time directly.
	_seconds += delta
	var due := int(floor(_seconds * TICK_HZ))
	_seconds -= float(due) / TICK_HZ
	for _i in mini(due, TICK_HZ):
		step()
	_flush()
	_hover_wait -= delta
	if _hover_pending and _hover_wait <= 0.0:
		_update_hover()
	if _view.has_focus():
		_orbit_keys(delta)


## One 240 Hz tick of assembly or disassembly play.
func step() -> void:
	tick += 1
	if show_flow and not _flow_parts.is_empty():
		# Illustrative pace: brisk with the engine running and more with throttle, a slow drift at rest.
		var rate := 1.0
		if running:
			rate = 2.0 + 8.0 * float(mechanism_values.get("throttle", 0.0))
		flow_head = fposmod(flow_head + rate / TICK_HZ, float(_flow_parts.size()) + 3.0)
	if running:
		for id: String in _mechanisms:
			if _mechanisms[id].kind == "cyclic":
				# A cyclic rig turns the way its source does (the GP123 crank action runs 0 to -360 degrees).
				var turn := float(_mechanisms[id].get("direction", 1))
				set_mechanism(id, float(mechanism_values[id]) + turn * 360.0 * run_rpm / 60.0 / TICK_HZ)
	for lab: Object in labs:
		if lab.has_method("tick"):
			lab.tick()
	if direction == 0:
		return
	amount = clampf(amount + direction * PLAY_RATE / TICK_HZ, 0.0, 1.0)
	if amount <= 0.0 or amount >= 1.0:
		direction = 0
	_slider.set_value_no_signal(amount)
	_layout_dirty = true


## Applies what changed since the last frame, once.
func _flush() -> void:
	if parts.is_empty():
		return
	if _layout_dirty:
		_apply_transforms(parts.keys(), true)
	elif _motion_dirty:
		_apply_transforms(_dirty_parts.keys())
	if _view_dirty:
		_apply_view()
	elif _effects_dirty:
		_apply_effects()
	_update_flow()
	for lab: Object in labs:
		if lab.has_method("flush"):
			lab.flush()
	_update_readout()


## The fuel path glow: a bright head moving along the parts in order over a faint trail of the whole path.
func _update_flow() -> void:
	for index in _flow_parts.size():
		var id: String = _flow_parts[index]
		var glow: StandardMaterial3D = _flow_overlays[id]
		var strength := 0.0
		if show_flow:
			strength = 0.18 + 0.62 * clampf(1.0 - absf(float(index) - flow_head) / 2.0, 0.0, 1.0)
		glow.albedo_color.a = strength
		var targets: Array = meshes.get(id, [])
		if section and _section_nodes.has(id):
			targets = _section_nodes[id].find_children("*", "MeshInstance3D", true, false)
		for mesh: MeshInstance3D in targets:
			if id == selected:
				continue
			mesh.material_overlay = glow if show_flow else null


## Places and shows every part for the current explode value, mechanisms and view options, now.
func _apply() -> void:
	if parts.is_empty():
		return
	_layout_dirty = true
	_apply_transforms(parts.keys(), true)
	_apply_view()


## Explode layout plus each part's mechanism motion about its seat. `every`: ids is parts.keys(), in the arrays' order.
func _apply_transforms(ids: Array, every := false) -> void:
	if _layout_dirty:
		var levels: Dictionary = pack.get("explode", {}).get("levels", {"assemblies": [0.0, 0.5], "parts": [0.5, 1.0]})
		_ramp_a = Layout._ramp(amount, levels.assemblies)
		_ramp_b = Layout._ramp(amount, levels.parts)
		_layout_dirty = false
	_motion_dirty = false
	_dirty_parts = {}
	# A reed flexes while its foot, clamp and screws stay on their seats.
	if not _reeds.is_empty() and mechanism_values.has("crank") and mechanism_values.has("throttle"):
		var weight := EngineModel.reed_weight(mechanism_values.crank, mechanism_values.throttle)
		for reed in _reeds:
			reed.set_blend_shape_value(0, weight)
	var a := _ramp_a
	var b := _ramp_b
	for n in ids.size():
		var k: int = n if every else int(_index.get(ids[n], -1))
		if k < 0:
			continue
		var position: Vector3 = _seats[k] + _groups[k] * a + _spreads[k] * b
		var basis: Basis = _bases[k]
		var movers: Array = _movers[k]
		if not movers.is_empty():
			var id: String = ids[n]
			for mechanism: Dictionary in movers:
				var move := motion(mechanism, id)
				position += move[0]
				basis = Basis(move[1]) * basis
		var transform: Transform3D = _locals[k] * Transform3D(basis, position)
		_nodes[k].transform = transform
		var cut: Node3D = _cuts[k]
		if cut != null:
			cut.transform = transform
		if _effect_flags[k] == 1:
			_effects_dirty = true


## Visibility and material overrides for the view options.
func _apply_view() -> void:
	_view_dirty = false
	_effects_dirty = false
	var focus := _focus_assembly()
	for id: String in parts:
		var node: Node3D = parts[id]
		var part: Dictionary = by_id[id]
		var system := str(part.get("system", ""))
		var shown := _part_shown(id, part, focus)
		var cut: Node3D = _section_nodes.get(id)
		node.visible = shown and not (section and cut != null)
		if cut != null:
			cut.visible = shown and section
		var ghosted := ghost and not selected.is_empty() and id != selected
		for mesh: MeshInstance3D in meshes.get(id, []):
			mesh.material_override = _ghost if ghosted else _override_for(mesh, system)
			_film_surfaces(mesh, covering_mode) # film on any part (aileron panels, fuselage sides) follows the mode
		if cut != null:
			for mesh: MeshInstance3D in cut.find_children("*", "MeshInstance3D", true, false) + ([cut] if cut is MeshInstance3D else []):
				mesh.material_override = _ghost if ghosted else null
	# Controls follow state set from code (tests, the debug bridge) without re-emitting.
	if _run_check != null and is_instance_valid(_run_check):
		_run_check.set_pressed_no_signal(running)
	if _section_check != null and is_instance_valid(_section_check):
		_section_check.set_pressed_no_signal(section)
	if _flow_check != null and is_instance_valid(_flow_check):
		_flow_check.set_pressed_no_signal(show_flow)
	for property: String in _view_checks:
		(_view_checks[property] as CheckButton).set_pressed_no_signal(bool(get(property)))
	if _covering.selected != _covering.get_item_index(covering_mode):
		_covering.select(_covering.get_item_index(covering_mode))


## Only the effect parts' visibility (a spark or flame moved with its mechanism; nothing else changed).
func _apply_effects() -> void:
	_effects_dirty = false
	var focus := _focus_assembly()
	for id: String in _effect_ids:
		var shown := _part_shown(id, by_id[id], focus)
		var cut: Node3D = _section_nodes.get(id)
		(parts[id] as Node3D).visible = shown and not (section and cut != null)
		if cut != null:
			cut.visible = shown and section


func _focus_assembly() -> String:
	return str(by_id[selected].assembly) if isolate and not selected.is_empty() else ""


## Whether a part shows under the current view options (systems, covering, cutaway, section, isolation, effects).
func _part_shown(id: String, part: Dictionary, focus: String) -> bool:
	var system := str(part.get("system", ""))
	var seat: Array = part.seat
	var shown: bool = not hidden_systems.has(system) \
		and not (system == "covering" and covering_mode == Covering.HIDDEN) \
		and not (cutaway and float(seat[0]) < -0.02) \
		and not (section and part.get("hidden_in_section", false)) \
		and not (part.get("section_only", false) and not section) \
		and (focus.is_empty() or part.assembly == focus)
	if part.get("effect", false):
		shown = shown and running and _effect_shown(id)
	return shown


## Covering films: each film surface shows its library film, the film's opaque version (Solid) or nothing (Hidden).
func _film_surfaces(mesh: MeshInstance3D, mode: Covering) -> void:
	if mesh.mesh == null:
		return
	for surface in mesh.mesh.get_surface_count():
		var film := _film_of(mesh, surface)
		if film == null:
			continue
		var shown := film
		if mode == Covering.SOLID and _materials.solid_for(film) != null:
			shown = _materials.solid_for(film)
		elif mode == Covering.HIDDEN:
			shown = _materials.invisible()
		mesh.set_surface_override_material(surface, shown)


func _film_of(mesh: MeshInstance3D, surface: int) -> Material:
	var source := mesh.mesh.surface_get_material(surface)
	return _materials.material(source.resource_name, source) if source != null and source.resource_name.begins_with("XPL_covering") else null


func _effect_shown(id: String) -> bool:
	for mechanism: Dictionary in _moved_by.get(id, []):
		if not motion(mechanism, id)[2]:
			return false
	return not _moved_by.get(id, []).is_empty()


func _update_readout() -> void:
	if _readout == null or not is_instance_valid(_readout):
		return
	var lines := PackedStringArray()
	for id: String in _mechanisms:
		var mechanism: Dictionary = _mechanisms[id]
		var value := float(mechanism_values[id])
		if mechanism.kind == "cyclic" and not _lab_status.is_empty():
			continue # the lab reports the crank in its own terms (degrees after top dead centre)
		if mechanism.kind == "cyclic":
			var spark := false
			for part_id: String in mechanism.get("visibility", {}):
				spark = spark or motion(mechanism, part_id)[2]
			lines.append(tr("Crank %d°") % int(value) + (" · " + tr("spark") if spark and running else ""))
		elif mechanism.get("unit", "") == "deg":
			lines.append("%s %+d°" % [tr(str(mechanism.label)), int(round(value))])
		else:
			lines.append("%s %d %%" % [tr(str(mechanism.label)), int(round(100.0 * (value - float(mechanism["values"][0]))
				/ maxf(float(mechanism["values"][-1]) - float(mechanism["values"][0]), 1e-9)))])
	if show_flow:
		lines.append(tr("fuel path (illustrative)"))
	if not _lab_status.is_empty():
		lines.append(_lab_status)
	_readout.text = " · ".join(lines)


func _override_for(mesh: MeshInstance3D, system: String) -> Material:
	if color_by_system and SYSTEM_COLORS.has(system):
		if not _system_materials.has(system):
			var material := StandardMaterial3D.new()
			material.albedo_color = SYSTEM_COLORS[system]
			material.roughness = 0.6
			if system == "covering":
				material.albedo_color.a = 0.3
				material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			_system_materials[system] = material
		return _system_materials[system]
	if system == "covering" and covering_mode == Covering.SOLID and mesh.mesh != null and mesh.mesh.get_surface_count() > 0:
		if _materials.solid_for(mesh.get_surface_override_material(0)) != null \
				or _materials.solid_for(_film_of(mesh, 0)) != null:
			return null # library films switch per surface (_film_surfaces)
		var base := mesh.mesh.surface_get_material(0)
		if base is BaseMaterial3D:
			if not _solid_covering.has(base):
				var solid := (base as BaseMaterial3D).duplicate() as BaseMaterial3D
				solid.transparency = BaseMaterial3D.TRANSPARENCY_DISABLED
				solid.albedo_color.a = 1.0
				_solid_covering[base] = solid
			return _solid_covering[base]
	return null


## Selects a part (or nothing for ""): highlight, card and, from the 3D view, the list.
func select_part(id: String, sync_list := true) -> void:
	if not selected.is_empty():
		for mesh: MeshInstance3D in meshes.get(selected, []):
			mesh.material_overlay = null
	selected = id if by_id.has(id) else ""
	if selected.is_empty():
		# The pack's limits fold to their first statement; the link opens the rest (they covered the model).
		var limits: Array = pack.get("limits", [])
		var shown := " ".join(limits) if limits_open else (str(limits[0]) if not limits.is_empty() else "")
		var link := ""
		if limits.size() > 1:
			link = " [url=limits]%s[/url]" % (tr("Less") if limits_open else tr("More about this model…"))
		_card.text = "[i]%s[/i]\n[font_size=14][color=#9aa3ad]%s[/color]%s[/font_size]" % [
			tr("Select a part in the list or click it in the view."), shown, link]
		if isolate or ghost:
			_apply()
		return
	for mesh: MeshInstance3D in meshes.get(selected, []):
		mesh.material_overlay = _highlight
	var part: Dictionary = by_id[selected]
	var mass: Variant = part.get("mass")
	var mass_text := tr("not sourced") if mass == null else "%s %s (%s)" % [mass.value, mass.unit, str(mass.kind).replace("_", " ")]
	var system := str(part.get("system", ""))
	var lines := PackedStringArray(["[b]%s[/b]" % part_label(part),
		"%s: %s" % [tr("Assembly"), tr(ASSEMBLY_NAMES.get(part.assembly, str(part.assembly).capitalize()))]])
	if not system.is_empty():
		lines.append("%s: %s" % [tr("System"), tr(SYSTEM_NAMES.get(system, system))])
	for field: Array in [["material", "Material"], ["process", "Process"], ["standard", "Standard"]]:
		if part.get(field[0]) is String and not str(part.get(field[0])).is_empty():
			lines.append("%s: %s" % [tr(field[1]), part.get(field[0])])
	if mass != null:
		lines.append("%s: %s" % [tr("Mass"), mass_text])
	var movers := PackedStringArray()
	for mechanism: Dictionary in _moved_by.get(selected, []):
		movers.append(tr(str(mechanism.label)))
	if not movers.is_empty():
		lines.append("%s: %s" % [tr("Moves with"), ", ".join(movers)])
	if part.get("added", false):
		lines.append("[font_size=15][color=#d9b25c]%s[/color][/font_size]" % tr("Added for explanation: generated to show a part the source design does not model; its shape is fitted, not measured."))
	lines.append("[font_size=15][color=#9aa3ad]%s: %s[/color][/font_size]" % [tr("Source part"), str(part.source_name)])
	var notes: Dictionary = pack.get("notes", {})
	var note := str(notes.get("assemblies", {}).get(part.assembly, notes.get("systems", {}).get(system, "")))
	if not note.is_empty():
		lines.append("[font_size=16][i]%s[/i] %s[/font_size]" % [tr("How it works:"), tr(note)])
	_card.text = "\n".join(lines)
	if sync_list:
		var item := _find_item(_tree.get_root(), selected)
		if item != null:
			item.get_parent().collapsed = false
			item.select(0)
			_tree.scroll_to_item(item)
	if isolate or ghost:
		_apply()


func _find_item(item: TreeItem, id: String) -> TreeItem:
	if item == null:
		return null
	if item.get_metadata(0) == id:
		return item
	for child in item.get_children():
		var found := _find_item(child, id)
		if found != null:
			return found
	return null


func _or_dash(value: Variant) -> String:
	return "—" if value == null or str(value).is_empty() else str(value)


## Frames every visible part.
func frame_all() -> void:
	var box := _bounds(parts.keys())
	if box.size == Vector3.ZERO:
		return
	_frame(box)


## Frames one part (double-click or Enter in the list).
func focus_part(id: String) -> void:
	select_part(id)
	var box := _bounds([id], true)
	if box.size != Vector3.ZERO:
		_frame(box, 2.2)


func _bounds(ids: Array, include_hidden := false) -> AABB:
	var box := AABB()
	var first := true
	for id in ids:
		var node: Node3D = parts.get(id)
		if node == null or not (include_hidden or node.visible):
			continue
		for mesh: MeshInstance3D in meshes.get(id, []):
			var piece := mesh.global_transform * mesh.get_aabb()
			box = piece if first else box.merge(piece)
			first = false
	return box


func _frame(box: AABB, margin := 1.1) -> void:
	_target = box.get_center()
	# Fit the box's eight corners, as the camera sees them from the current angle, into the free area left of the
	# side panel: a corner at depth t beyond the target needs distance >= its lateral offset / tan(half field) - t.
	var forward := -Vector3(cos(_pitch) * sin(_yaw), -sin(_pitch), cos(_pitch) * cos(_yaw))
	var right := forward.cross(Vector3.UP).normalized()
	var up := right.cross(forward)
	var tan_v := tan(deg_to_rad(_camera.fov * 0.5))
	var height := maxf(_screen.size.y, 1.0)
	var free := _screen.size.x - _covered_width()
	var tan_h := tan_v * maxf(free, 1.0) / height
	var needed := 0.08
	for i in 8:
		var corner := box.get_endpoint(i) - _target
		var depth := corner.dot(forward)
		needed = maxf(needed, absf(corner.dot(right)) * margin / tan_h - depth)
		needed = maxf(needed, absf(corner.dot(up)) * margin / tan_v - depth)
	_distance = clampf(needed, 0.08, 60.0)
	_place_camera()


## Screen width hidden by the side panel (none on a narrow screen, where the panel would leave too little).
func _covered_width() -> float:
	return PANEL_WIDTH + 40.0 if _screen.size.x > (PANEL_WIDTH + 40.0) * 2.0 else 0.0


func _on_view_input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		var button := event as InputEventMouseButton
		if button.button_index in [MOUSE_BUTTON_LEFT, MOUSE_BUTTON_RIGHT, MOUSE_BUTTON_MIDDLE]:
			if button.pressed:
				_view.grab_focus()
				_drag_button = button.button_index
				_drag_distance = 0.0
				if button.double_click and button.button_index == MOUSE_BUTTON_LEFT:
					var hit := pick(button.position)
					if not hit.is_empty():
						focus_part(hit)
					_drag_button = MOUSE_BUTTON_NONE
			else:
				if _drag_button == MOUSE_BUTTON_LEFT and button.button_index == MOUSE_BUTTON_LEFT and _drag_distance < 4.0:
					select_part(pick(button.position))
				_drag_button = MOUSE_BUTTON_NONE
		elif button.pressed and button.button_index == MOUSE_BUTTON_WHEEL_UP:
			_zoom(pow(0.9, Wheel.notches(button)))
		elif button.pressed and button.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			_zoom(pow(0.9, -Wheel.notches(button)))
		_view.accept_event()
	elif event is InputEventMouseMotion and _drag_button == MOUSE_BUTTON_NONE:
		_hover_point = (event as InputEventMouseMotion).position
		_hover_pending = true
	elif event is InputEventMouseMotion and _drag_button != MOUSE_BUTTON_NONE:
		var motion := event as InputEventMouseMotion
		_drag_distance += motion.relative.length()
		if _drag_button == MOUSE_BUTTON_LEFT:
			_yaw -= motion.relative.x * 0.008
			_pitch = clampf(_pitch - motion.relative.y * 0.008, -1.5, 1.5)
		else:
			var scale := _distance * 0.0018
			var basis := _camera.global_transform.basis
			_target += (-basis.x * motion.relative.x + basis.y * motion.relative.y) * scale
		_place_camera()
		_view.accept_event()
	elif event is InputEventKey and event.pressed and not event.echo and (event as InputEventKey).keycode == KEY_F:
		frame_all()
		_view.accept_event()


## The part under the pointer, named beside it; picked at most ten times a second.
func _update_hover() -> void:
	_hover_pending = false
	_hover_wait = 0.1
	hovered = pick(_hover_point)
	_hover_label.visible = not hovered.is_empty()
	if hovered.is_empty():
		_view.mouse_default_cursor_shape = Control.CURSOR_ARROW
		return
	_hover_label.text = part_label(by_id[hovered])
	_hover_label.position = _view.position + _hover_point + Vector2(18.0, 10.0)
	_view.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND


func _zoom(factor: float) -> void:
	_distance = clampf(_distance * factor, 0.08, 60.0)
	_place_camera()


func _orbit_keys(delta: float) -> void:
	var turn := Input.get_axis("ui_left", "ui_right")
	var tilt := Input.get_axis("ui_down", "ui_up")
	var zoom := float(Input.is_key_pressed(KEY_MINUS)) - float(Input.is_key_pressed(KEY_EQUAL))
	if turn == 0.0 and tilt == 0.0 and zoom == 0.0:
		return
	_yaw -= turn * delta * 1.5
	_pitch = clampf(_pitch + tilt * delta * 1.2, -1.5, 1.5)
	_distance = clampf(_distance * (1.0 + zoom * delta), 0.08, 60.0)
	_place_camera()


func _place_camera() -> void:
	var offset := Vector3(cos(_pitch) * sin(_yaw), -sin(_pitch), cos(_pitch) * cos(_yaw)) * _distance
	_camera.position = _target + offset
	_camera.look_at(_target, Vector3.UP)
	# Centre the target in the area left of the side panel: shift the camera right by half the panel's width,
	# expressed in world units at the target's distance (the vertical field of view is kept).
	_camera.h_offset = _covered_width() * _distance * tan(deg_to_rad(_camera.fov * 0.5)) / maxf(_screen.size.y, 1.0)


## The nearest visible part under a point of the view. Part boxes hit by the ray are sorted by entry distance;
## triangles are tested in that order and the search stops once the next box starts beyond the nearest hit.
## See-through covering and ghosted parts are skipped so a click reaches what is behind them.
func pick(screen_point: Vector2) -> String:
	if _camera == null:
		return ""
	var point := screen_point / float(maxi(_view.stretch_shrink, 1))
	var origin := _camera.project_ray_origin(point)
	var normal := _camera.project_ray_normal(point)
	var candidates: Array = []
	for id: String in parts:
		if not (parts[id] as Node3D).visible and not (_section_nodes.has(id) and (_section_nodes[id] as Node3D).visible):
			continue
		if covering_mode == Covering.SEE_THROUGH and str(by_id[id].get("system", "")) == "covering":
			continue
		if ghost and not selected.is_empty() and id != selected:
			continue
		var shown: Array = meshes.get(id, [])
		if section and _section_nodes.has(id):
			shown = _section_nodes[id].find_children("*", "MeshInstance3D", true, false)
			if _section_nodes[id] is MeshInstance3D:
				shown = [_section_nodes[id]]
		for mesh: MeshInstance3D in shown:
			if mesh.mesh == null:
				continue
			var box := mesh.global_transform * mesh.get_aabb()
			var entry: Variant = box.intersects_ray(origin, normal)
			if entry == null and not box.has_point(origin):
				continue
			var distance := 0.0 if entry == null else origin.distance_to(entry)
			candidates.append([distance, id, mesh])
	candidates.sort_custom(func(x: Array, y: Array) -> bool: return x[0] < y[0])
	var best := ""
	var best_distance := INF
	for candidate: Array in candidates:
		if candidate[0] > best_distance:
			break
		var mesh: MeshInstance3D = candidate[2]
		var inverse := mesh.global_transform.affine_inverse()
		var local_origin := inverse * origin
		var local_normal := (inverse.basis * normal).normalized()
		var hit := _ray_mesh(mesh.mesh, local_origin, local_normal)
		if hit < INF:
			var distance := (mesh.global_transform * (local_origin + local_normal * hit)).distance_to(origin)
			if distance < best_distance:
				best_distance = distance
				best = candidate[1]
	return best


func _ray_mesh(mesh: Mesh, origin: Vector3, normal: Vector3) -> float:
	if not _faces.has(mesh):
		_faces[mesh] = mesh.get_faces()
	var faces: PackedVector3Array = _faces[mesh]
	var nearest := INF
	for i in range(0, faces.size(), 3):
		var hit: Variant = Geometry3D.ray_intersects_triangle(origin, normal, faces[i], faces[i + 1], faces[i + 2])
		if hit != null:
			nearest = minf(nearest, origin.distance_to(hit))
	return nearest
