## XPL-02/04a/05/06: exploration pack format, reference explode layout and the Explore This Model screen.
extends SceneTree

const Pack := preload("res://explore/exploration_pack.gd")
const Layout := preload("res://explore/explode_layout.gd")
const PACK_PATH := "res://data/exploration/gp123-wj71.json"
const AIRFRAME_PATH := "res://data/exploration/mega-stick.json"

var _checks := 0
var _failed := 0


func _check(name: String, ok: bool, detail: String = "") -> void:
	_checks += 1
	if not ok:
		_failed += 1
	print(("ok   " if ok else "FAIL ") + name + ("  " + detail if not detail.is_empty() else ""))


func _initialize() -> void:
	_check_refusals()
	var loaded := Pack.load_file(PACK_PATH)
	_check("GP123 pack loads", loaded.ok, str(loaded.errors))
	if loaded.ok:
		_check_pack(loaded.pack)
		await _check_explorer()
	print("Exploration pack: %d checks, %d failed" % [_checks, _failed])
	quit(1 if _failed > 0 else 0)


func _fixture() -> Dictionary:
	return {
		"format": "openrc-exploration v1", "id": "fixture", "asset": {"path": "res://x.glb", "root_node": "Root"},
		"units": "m", "assemblies": ["body", "lid"],
		"parts": [
			{"id": "box", "node": "box", "source_name": "Box", "assembly": "body", "seat": [0, 0, 0], "explode": [0, 0, 0], "mass": null},
			{"id": "lid", "node": "lid", "source_name": "Lid", "assembly": "lid", "seat": [0, 1, 0], "explode": [0, 2, 0],
			 "mass": {"value": 10, "unit": "g", "kind": "as_modelled", "source": "fixture"}},
		],
	}


func _check_refusals() -> void:
	_check("valid fixture is accepted", Pack.validate(_fixture()).ok)
	var cases := {
		"format": func(p: Dictionary) -> void: p.format = "openrc-exploration v0",
		"parts[1].id: duplicate": func(p: Dictionary) -> void: p.parts[1].id = "box",
		"parts[0].assembly": func(p: Dictionary) -> void: p.parts[0].assembly = "missing",
		"parts[1].explode": func(p: Dictionary) -> void: p.parts[1].explode = [0, NAN, 0],
		"parts[1].mass": func(p: Dictionary) -> void: p.parts[1].mass.unit = "lb",
		"asset": func(p: Dictionary) -> void: p.asset.path = "/tmp/x.glb",
		"assemblies: 'lid' has no parts": func(p: Dictionary) -> void: p.parts.pop_back(),
	}
	for expected: String in cases:
		var pack := _fixture()
		cases[expected].call(pack)
		var result := Pack.validate(pack)
		_check("refuses with a path: " + expected, not result.ok and result.pack.is_empty()
			and Array(result.errors).any(func(e: String) -> bool: return e.begins_with(expected)), str(result.errors))
	_check("refuses a non-object", not Pack.validate([]).ok)


func _check_pack(pack: Dictionary) -> void:
	_check("pack has parts in every listed assembly", pack.parts.size() > 100 and pack.assemblies.size() >= 6,
		"%d parts, %s" % [pack.parts.size(), pack.assemblies])
	var scene := load(str(pack.asset.path)) as PackedScene
	_check("pack model imports", scene != null)
	if scene != null:
		var model := scene.instantiate()
		var missing: Array = pack.parts.filter(func(p: Dictionary) -> bool: return model.find_child(str(p.node), true, false) == null)
		_check("every part node exists in the model", missing.is_empty(), str(missing.slice(0, 5)))
		model.free()
	var rest := Layout.positions(pack, 0.0)
	var full := Layout.positions(pack, 1.0)
	var half := Layout.positions(pack, 0.5)
	var offsets := Layout.assembly_offsets(pack)
	var seats_ok := true
	var full_ok := true
	var half_ok := true
	for part: Dictionary in pack.parts:
		var seat := Vector3(part.seat[0], part.seat[1], part.seat[2])
		var explode := Vector3(part.explode[0], part.explode[1], part.explode[2])
		seats_ok = seats_ok and rest[part.id].is_equal_approx(seat)
		full_ok = full_ok and full[part.id].is_equal_approx(seat + explode)
		half_ok = half_ok and half[part.id].is_equal_approx(seat + offsets[part.assembly])
	_check("explode 0 puts every part on its seat", seats_ok)
	_check("explode 1 applies every measured offset", full_ok)
	_check("explode 0.5 moves whole assemblies only", half_ok)
	_check("layout is a pure function of the explode value", Layout.positions(pack, 0.37) == Layout.positions(pack, 0.37))
	var moving: Array = pack.parts.filter(func(p: Dictionary) -> bool: return Vector3(p.explode[0], p.explode[1], p.explode[2]).length() > 1e-6)
	_check("most parts carry a measured explode offset", moving.size() * 4 > pack.parts.size() * 3,
		"%d of %d" % [moving.size(), pack.parts.size()])
	var propeller: Array = pack.parts.filter(func(p: Dictionary) -> bool: return p.id == "helice")
	_check("the propeller faces forward (-Z)", propeller.size() == 1 and float(propeller[0].seat[2]) < 0.0)


func _check_explorer() -> void:
	var Screen: GDScript = load("res://explore/explorer_screen.gd")
	var explorer: CanvasLayer = Screen.new([{label = "Engine", path = PACK_PATH}, {label = "Airframe", path = AIRFRAME_PATH}], "Test")
	root.add_child(explorer)
	await _loaded(explorer)
	_check("explorer binds every part", explorer.parts.size() == explorer.pack.parts.size())
	_check("opening the explorer stops the 3D behind it", explorer.get_viewport().disable_3d)
	explorer.direction = 1
	for i in 240:
		explorer.step()
	_check("one second of ticks disassembles a quarter", is_equal_approx(explorer.amount, 0.25), str(explorer.amount))
	var first: String = explorer.pack.parts[0].id
	var expected: Vector3 = Layout.positions(explorer.pack, explorer.amount)[first]
	_check("parts follow the layout", (explorer.parts[first] as Node3D).global_position.is_equal_approx(expected))
	explorer.direction = -1
	for i in 2400:
		explorer.step()
	_check("assembly play stops on the seats", explorer.amount == 0.0 and explorer.direction == 0)
	explorer.select_part("helice")
	_check("selecting a part highlights it", explorer.selected == "helice"
		and explorer.meshes["helice"].all(func(m: MeshInstance3D) -> bool: return m.material_overlay != null))
	explorer.select_part("")
	_check("clearing the selection removes the highlight",
		explorer.meshes["helice"].all(func(m: MeshInstance3D) -> bool: return m.material_overlay == null))

	# The whole airframe: systems, covering modes, cutaway, search, picking.
	explorer.open_source(1)
	await _loaded(explorer)
	var pack: Dictionary = explorer.pack
	_check("airframe pack binds every part", explorer.parts.size() == pack.parts.size(), "%d of %d" % [explorer.parts.size(), pack.parts.size()])
	_check("every airframe part has an English label and a listed system", pack.parts.all(func(p: Dictionary) -> bool:
		return not str(p.get("label", "")).is_empty() and pack.systems.has(p.get("system"))))
	var covering := _first(pack, "covering")
	var spar := _first(pack, "structure")
	_check("see-through covering is the default and stays visible", explorer.parts[covering].visible)
	explorer.covering_mode = Screen.Covering.HIDDEN
	explorer._apply()
	_check("hidden covering reveals the structure", not explorer.parts[covering].visible and explorer.parts[spar].visible)
	explorer.covering_mode = Screen.Covering.SOLID
	explorer._apply()
	var solid: Material = (explorer.meshes[covering][0] as MeshInstance3D).material_override
	_check("solid covering is opaque", explorer.parts[covering].visible and solid is BaseMaterial3D
		and (solid as BaseMaterial3D).transparency == BaseMaterial3D.TRANSPARENCY_DISABLED)
	explorer.covering_mode = Screen.Covering.SEE_THROUGH
	explorer.hidden_systems = {"structure": true}
	explorer._apply()
	_check("a system filter hides that system only", not explorer.parts[spar].visible and explorer.parts[covering].visible)
	explorer.hidden_systems = {}
	explorer.cutaway = true
	explorer._apply()
	var left := ""
	for part: Dictionary in pack.parts:
		if float(part.seat[0]) < -0.5:
			left = part.id
			break
	_check("the cutaway hides the left half", not left.is_empty() and not explorer.parts[left].visible)
	explorer.cutaway = false
	explorer._apply()
	explorer._search.text = "propeller"
	explorer._fill_tree()
	var matches := _tree_items(explorer._tree.get_root())
	_check("search narrows the part list", matches > 0 and matches < pack.parts.size(), str(matches))
	explorer.frame_all()
	explorer._yaw = PI # straight ahead of the nose (-Z): the spinner is the nearest surface on the axis
	explorer._pitch = 0.0
	explorer._place_camera()
	var hub: Vector3 = (explorer.parts["v59_helice_tripala_madera"] as Node3D).global_position
	var picked := ""
	for step in 24: # a ring through the three blades, 0.2 m from the hub, seen from straight ahead
		var angle := TAU * step / 24.0
		var hit: String = explorer.pick(explorer._camera.unproject_position(hub + Vector3(cos(angle), sin(angle), 0.0) * 0.2))
		if not hit.is_empty() and explorer.by_id[hit].system == "propeller":
			picked = hit
			break
	explorer.select_part(picked)
	_check("a click on a blade picks the propeller", picked == "v59_helice_tripala_madera", picked)
	var closed := [false]
	explorer.close_requested.connect(func() -> void: closed[0] = true)
	explorer.done_button.pressed.emit()
	_check("Done asks to close", closed[0])
	explorer.queue_free()
	await process_frame
	_check("closing the explorer restores the 3D behind it", not root.get_viewport().disable_3d)


func _loaded(explorer: CanvasLayer) -> void:
	for i in 600:
		if not explorer.parts.is_empty() and explorer._pending_path.is_empty():
			return
		await process_frame


func _first(pack: Dictionary, system: String) -> String:
	for part: Dictionary in pack.parts:
		if part.get("system") == system:
			return part.id
	return ""


func _tree_items(item: TreeItem) -> int:
	var count := 0
	for child in item.get_children():
		count += 1 if child.get_metadata(0) != null else _tree_items(child)
	return count
