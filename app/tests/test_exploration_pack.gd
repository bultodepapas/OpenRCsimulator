## XPL-02/04a/05/06: exploration pack format, reference explode layout and the Explore This Model screen.
extends SceneTree

const Catalog := preload("res://app_state/aircraft_catalog.gd")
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
	_check_installations()
	var loaded := Pack.load_file(PACK_PATH)
	_check("GP123 pack loads", loaded.ok, str(loaded.errors))
	if loaded.ok:
		_check_pack(loaded.pack)
		await _check_explorer()
	print("Exploration pack: %d checks, %d failed" % [_checks, _failed])
	quit(1 if _failed > 0 else 0)


func _check_installations() -> void:
	for family: String in Catalog.variants("mega-stick"):
		var loaded := Pack.load_file("res://data/exploration/%s.json" % family)
		_check(family + " pack validates", loaded.ok, str(loaded.errors))
		if not loaded.ok: continue
		var scene := load(loaded.pack.asset.path) as PackedScene
		var source := scene.instantiate()
		var nodes := {}
		for mesh: MeshInstance3D in source.find_children("*", "MeshInstance3D", true, false):
			nodes[str(mesh.name)] = mesh
		var missing := 0
		var wheels := 0
		var sliding := 0
		var braces := 0
		var sheets := 0
		var bolts := 0
		for part: Dictionary in loaded.pack.parts:
			var id := str(part.id)
			if not nodes.has(part.node): missing += 1
			if part.get("gear_slide", false) and part.system == "gear": sliding += 1
			if id.begins_with("mgs_casquillo_de_rueda_") and part.system == "gear": wheels += 1
			if id.trim_prefix("bip_").begins_with("diagonal_") and part.get("added", false): braces += 1
			if id.trim_prefix("bip_").begins_with("chapa_tubo_d_"): sheets += 1
			if id.begins_with("v12_perno_m6x30_vastago_"): bolts += 1
		_check(family + " binds every part and four corrected bolts", missing == 0 and bolts == 4)
		var fixed := family in ["mega-stick", "mega-stick-glider"]
		_check(family + " main gear fittings", wheels == (4 if fixed else 0) and sliding == (0 if fixed else 126))
		var biplane := family == "mega-stick-biplane"
		_check_wing_motion(family, loaded.pack.mechanisms)
		_check(family + " sheeted leading edges and braced controls", sheets == (8 if biplane else 4)
			and braces == (48 if biplane else (40 if family == "mega-stick-glider" else 28)), str([sheets, braces]))
		if biplane:
			_check("upper harness retained without duplicate retract plugs", nodes.has("bip_conector_rapido_superior_der_macho_desmontable")
				and nodes.has("bip_conector_rapido_superior_izq_macho_desmontable") and not nodes.has("bip_e172_raiz_ala_babor"))
		for side: String in ["n", "p"]:
			var id := "gp123_valvula_laminas_petalo_" + side
			_check(family + " clamped flexing reed " + side, nodes.has(id) and nodes[id].find_blend_shape_by_name(&"ReedLift") == 0
				and nodes.has(id + "_retenedor") and nodes.has(id + "_tornillo_1") and nodes.has(id + "_tornillo_2"))
		source.free()


func _check_wing_motion(family: String, mechanisms: Array) -> void:
	var biplane := family == "mega-stick-biplane"
	for mechanism: Dictionary in mechanisms:
		if mechanism.id not in ["ailerons", "flaps"]: continue
		var surface := "aleron" if mechanism.id == "ailerons" else "flap"
		for side: String in ["der", "izq"]:
			var tracks: Dictionary = mechanism.parts
			var key := surface + "_" + side
			if biplane:
				var upper: Array = tracks.get("bip_" + key, [])
				var lower: Array = tracks[key]
				_check("both wings respond to " + key, upper.size() == lower.size()
					and absf(upper.back()[3]) > 0.17 and is_equal_approx(upper.back()[3], lower.back()[3]))
			if family.ends_with("-sweep"):
				var stem := "bloque_bisagra_" + key
				var outer := "_4_movil" if surface == "aleron" else "_3_movil"
				var inner_track: Array = tracks[stem + "_1_movil"]
				var outer_track: Array = tracks[stem + outer]
				var expected := 0.004967 if side == "izq" and surface == "aleron" else -0.004967
				var aligned := absf(inner_track.back()[1] - expected) < 0.00006
				for i in inner_track.size():
					aligned = aligned and absf(inner_track[i][1] - outer_track[i][1]) < 0.00001
				_check(family + " swept hinge stays aligned on " + key, aligned)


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
		"parts[0].section_only": func(p: Dictionary) -> void: p.parts[0].section_only = "yes",
		"view: yaw_deg": func(p: Dictionary) -> void: p.view = {yaw_deg = -125.0, pitch_deg = 120.0},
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
	explorer._flush()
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
	await _check_engine_operation(explorer)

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
	var solid: Material = (explorer.meshes[covering][0] as MeshInstance3D).get_active_material(0)
	_check("solid covering is opaque", explorer.parts[covering].visible and solid is BaseMaterial3D
		and (solid as BaseMaterial3D).transparency == BaseMaterial3D.TRANSPARENCY_DISABLED, str(solid))
	explorer.covering_mode = Screen.Covering.SEE_THROUGH
	explorer._apply()
	var film: Material = (explorer.meshes[covering][0] as MeshInstance3D).get_active_material(0)
	_check("see-through covering uses the film shader", film is ShaderMaterial, str(film))
	var wood := 0
	for id: String in explorer.parts:
		for mesh: MeshInstance3D in explorer.meshes[id]:
			for surface in mesh.mesh.get_surface_count():
				var active := mesh.get_active_material(surface)
				if active is StandardMaterial3D and (active as StandardMaterial3D).uv1_triplanar:
					wood += 1
	_check("wooden parts carry triplanar wood textures", wood > 100, str(wood))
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
	await _check_airframe_operation(explorer)
	var closed := [false]
	explorer.close_requested.connect(func() -> void: closed[0] = true)
	explorer.done_button.pressed.emit()
	_check("Done asks to close", closed[0])
	explorer.queue_free()
	await process_frame
	_check("closing the explorer restores the 3D behind it", not root.get_viewport().disable_3d)


func _check_reeds(explorer: CanvasLayer, prefix: String) -> void:
	for sample: Vector3 in [Vector3(90, 0, 0.3), Vector3(90, 1, 1), Vector3(270, 1, 0), Vector3.ZERO]:
		explorer.set_mechanism("crank", sample.x)
		explorer.set_mechanism("throttle", sample.y)
		explorer._flush()
		for side: String in ["n", "p"]:
			var id := prefix + "valvula_laminas_petalo_" + side
			var leaf := explorer.meshes[id][0] as MeshInstance3D
			_check("%s lift at %s" % [id, sample], leaf.find_blend_shape_by_name(&"ReedLift") == 0
				and is_equal_approx(leaf.get_blend_shape_value(0), sample.z)
				and not explorer._mechanisms.crank.parts.has(id + "_retenedor"))


## XPL-06/07: the engine file's rigs replayed: throttle and choke turn their shafts by the file's own angles,
## the crank turns pistons and rods, the spark shows only near its measured crank angle, the section swaps meshes.
func _check_engine_operation(explorer: CanvasLayer) -> void:
	var pack: Dictionary = explorer.pack
	var ids: Array = pack.mechanisms.map(func(m: Dictionary) -> String: return m.id)
	_check("the engine pack carries its crank, throttle and choke rigs", ids == ["crank", "throttle", "choke"], str(ids))
	_check_reeds(explorer, "")
	var shaft: Node3D = explorer.parts["carburador_acelerador"]
	var closed := shaft.global_transform.basis
	explorer.set_mechanism("throttle", 1.0)
	explorer._flush()
	var opened := shaft.global_transform.basis
	var turned := rad_to_deg((closed.inverse() * opened).get_rotation_quaternion().get_angle())
	_check("full throttle turns the throttle shaft by the file's 82°", absf(turned - 82.0) < 0.5, str(turned))
	explorer.set_mechanism("choke", 1.0)
	explorer._flush()
	var choke_turn := rad_to_deg((explorer._rest_basis["carburador_estrangulador"].inverse()
		* explorer.parts["carburador_estrangulador"].global_transform.basis).get_rotation_quaternion().get_angle())
	_check("a closed choke turns its shaft by the file's 85°", absf(choke_turn - 85.0) < 0.5, str(choke_turn))
	var piston: Node3D = explorer.parts["piston_d"]
	var rest := piston.global_position
	var travel := 0.0
	var sparks := 0
	explorer.running = true
	for i in 240: # one second at 60 rpm: one turn
		explorer.step()
		explorer._flush()
		travel = maxf(travel, piston.global_position.distance_to(rest))
		sparks += int(explorer.parts["chispa_d"].visible)
	explorer.running = false
	_check("one second at 60 rpm turns the crank once", is_equal_approx(fposmod(explorer.mechanism_values["crank"] + 0.5, 360.0), 0.5),
		str(explorer.mechanism_values["crank"]))
	_check("the piston strokes as the crank turns (stroke about 37 mm)", travel > 0.030 and travel < 0.045, str(travel))
	_check("the spark shows briefly once per turn", sparks > 0 and sparks < 24, str(sparks))
	explorer.section = true
	explorer._apply()
	var body: Node3D = explorer._section_nodes.get("carburador_cuerpo")
	_check("the section view swaps in the cut carburettor body", body != null and body.visible
		and not explorer.parts["carburador_cuerpo"].visible)
	explorer.section = false
	explorer.show_flow = true
	explorer.running = true
	var lit := {}
	for i in 480:
		explorer.step()
		explorer._flush()
		for id: String in explorer._flow_parts:
			if (explorer._flow_overlays[id] as StandardMaterial3D).albedo_color.a > 0.6:
				lit[id] = true
	explorer.running = false
	explorer.show_flow = false
	explorer._flush()
	_check("the fuel glow travels from the inlet fitting to the reed valve", lit.has("carburador_racor")
		and lit.has("wj71_diafragma_de_dosificacion") and lit.has("valvula_laminas_petalo_n"), str(lit.keys()))
	_check("hiding the fuel path clears its overlays", explorer._flow_parts.all(func(id: String) -> bool:
		return explorer.meshes[id].all(func(m: MeshInstance3D) -> bool: return m.material_overlay == null)))
	explorer.set_mechanism("throttle", 0.0)
	explorer.set_mechanism("choke", 0.0)
	explorer._apply()
	_check("closing the section restores the whole body", explorer.parts["carburador_cuerpo"].visible and not body.visible)


## XPL-08: the master's own control rigs: surfaces, servo arms, linkages and the tailwheel move together.
func _check_airframe_operation(explorer: CanvasLayer) -> void:
	var ids: Array = explorer.pack.mechanisms.map(func(m: Dictionary) -> String: return m.id)
	_check("the airframe pack carries the engine, throttle and control rigs",
		ids == ["crank", "throttle", "ailerons", "elevator", "rudder", "flaps"], str(ids))
	_check_reeds(explorer, "gp123_")
	var right: Node3D = explorer.parts["aleron_der"]
	var left: Node3D = explorer.parts["aleron_izq"]
	explorer.set_mechanism("ailerons", 20.0)
	explorer._flush()
	var right_turn: Quaternion = (explorer._rest_basis["aleron_der"].inverse() * right.global_transform.basis).get_rotation_quaternion()
	var left_turn: Quaternion = (explorer._rest_basis["aleron_izq"].inverse() * left.global_transform.basis).get_rotation_quaternion()
	_check("ailerons deflect about 20° in opposite senses", absf(rad_to_deg(right_turn.get_angle()) - 20.0) < 1.0
		and absf(rad_to_deg(left_turn.get_angle()) - 20.0) < 1.0 and right_turn.get_axis().dot(left_turn.get_axis()) < -0.9,
		"%s %s" % [right_turn, left_turn])
	var moved_by_ailerons: Dictionary = explorer._mechanisms["ailerons"].parts
	_check("the aileron servo arms move with the surfaces", moved_by_ailerons.keys().any(
		func(id: String) -> bool: return id.contains("brazo") or id.contains("servo")), str(moved_by_ailerons.size()))
	explorer.set_mechanism("ailerons", 0.0)
	var wheel: Node3D = explorer.parts["rueda_cola"]
	var wheel_rest := wheel.global_transform.basis
	explorer.set_mechanism("rudder", 20.0)
	explorer._flush()
	_check("the tailwheel steers with the rudder", not wheel.global_transform.basis.is_equal_approx(wheel_rest))
	explorer.set_mechanism("rudder", 0.0)
	_check("the throttle moves its servo arm and pushrod", explorer._mechanisms["throttle"].parts.has("v29_servo_gas_brazo")
		and explorer._mechanisms["throttle"].parts.keys().any(func(id: String) -> bool: return id.contains("varilla")))
	var blade: Node3D = explorer.parts["v59_helice_tripala_madera"]
	var blade_rest := blade.global_transform.basis
	explorer.set_mechanism("crank", 90.0)
	explorer._flush()
	var spin := rad_to_deg((blade_rest.inverse() * blade.global_transform.basis).get_rotation_quaternion().get_angle())
	_check("the propeller turns with the crank", absf(spin - 90.0) < 1.0, str(spin))
	explorer.set_mechanism("crank", 0.0)
	explorer._apply()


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
