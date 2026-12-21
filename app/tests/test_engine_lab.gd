## XPL-06 / XPL-07: the GP123 engine lab (app/explore/labs/engine_lab.gd) on the real engine pack.
## Measured facts agree with the pack's crank mechanism (piston at every sampled angle, TDC, direction, reed and
## spark timing); cycle phases, CDI stages and carburettor circuits change where they should; effects are a pure
## function of the crank angle; controls work; the lab's per-frame cost is measured.
## Run: godot --headless --path . --audio-driver Dummy --script res://tests/test_engine_lab.gd
extends SceneTree

const PACK_PATH := "res://data/exploration/gp123-wj71.json"
const Model := preload("res://explore/labs/engine_lab_model.gd")

var _checks := 0
var _failed := 0


func _check(name: String, ok: bool, detail: String = "") -> void:
	_checks += 1
	if not ok:
		_failed += 1
	print(("ok   " if ok else "FAIL ") + name + ("  " + detail if not detail.is_empty() else ""))


func _initialize() -> void:
	var pack: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(PACK_PATH))
	var labs: Array = pack.get("labs", [])
	_check("the engine pack declares the engine lab", labs.size() == 1 and labs[0].id == "engine"
		and str(labs[0].script) == "res://explore/labs/engine_lab.gd" and labs[0].has("data"))
	var model := Model.new(labs[0].get("data", {}) if not labs.is_empty() else {})
	_check("the lab model reads the measured data", model.ok)
	_check_measured(model, pack)
	_check_added(pack)
	_check_bench(model)
	await _check_in_explorer()
	print("Engine lab: %d checks, %d failed" % [_checks, _failed])
	quit(1 if _failed > 0 else 0)


func _crank(pack: Dictionary) -> Dictionary:
	for mechanism: Dictionary in pack.mechanisms:
		if mechanism.id == "crank":
			return mechanism
	return {}


func _check_measured(model: Model, pack: Dictionary) -> void:
	_check("stroke 37.0 mm and rod 64.5 mm from the file's drivers", absf(model.stroke - 0.037) < 1e-5 and absf(model.rod - 0.0645) < 1e-5,
		"%f %f" % [model.stroke, model.rod])
	_check("the file's crank turns toward negative values (its action runs 0 to -360)", model.direction == -1)
	_check("the bore measures within 1 mm of the manual's 46.5 mm", absf(model.bore - 0.0465) < 0.001, str(model.bore))
	_check("port timings are ordered and symmetric about BDC", model.eo < model.to and model.to < 180.0 and 180.0 < model.tc
		and model.tc < model.ec and absf(model.eo + model.ec - 360.0) < 0.2 and absf(model.to + model.tc - 360.0) < 0.2,
		"EO %.1f TO %.1f TC %.1f EC %.1f" % [model.eo, model.to, model.tc, model.ec])
	_check("exhaust opens 85–105° and transfers 110–130° after TDC (gas two-stroke range)",
		model.eo > 85.0 and model.eo < 105.0 and model.to > 110.0 and model.to < 130.0)
	_check("trapped compression 5–10:1, geometric above trapped", model.trapped_ratio > 5.0 and model.trapped_ratio < 10.0
		and model.geometric_ratio > model.trapped_ratio, "%.2f %.2f" % [model.trapped_ratio, model.geometric_ratio])
	_check("the magnet passes the sensor 25–31° before TDC", model.trigger > 329.0 and model.trigger < 335.0, str(model.trigger))
	_check("the file's spark driver agrees with the magnet within 1°", absf(Model.angle_delta(model.file_spark, model.trigger)) < 1.0,
		"%f %f" % [model.file_spark, model.trigger])
	_check("venturi 12–25 mm", model.venturi > 0.012 and model.venturi < 0.025, str(model.venturi))
	# XPL-06 gate: the piston matches the delivered crank action at every sampled angle.
	var crank := _crank(pack)
	var values: Array = crank.get("values", [])
	var worst := 0.0
	for side: String in ["piston_d", "piston_i"]:
		var track: Array = crank.parts.get(side, [])
		for k in values.size():
			var measured := Vector3(track[k][0], track[k][1], track[k][2]).length()
			worst = maxf(worst, absf(measured - model.travel(model.theta_from_value(float(values[k])))))
	_check("piston travel matches the crank mechanism at all 72 samples within 0.05 mm", worst < 5e-5, "%.6f m" % worst)
	_check("TDC is the file's rest sample, where the piston has not moved", Vector3(crank.parts.piston_d[0][0],
		crank.parts.piston_d[0][1], crank.parts.piston_d[0][2]).length() < 1e-6 and model.theta_from_value(0.0) == 0.0)
	# The clamp stays put. Opening is now a blend weight on the slotted leaf.
	var reed_ok: bool = not crank.parts.has("valvula_laminas_petalo_n") and not crank.parts.has("valvula_laminas_petalo_p")
	for value: float in values:
		var theta := model.theta_from_value(value)
		var outward := model.travel(theta + 1.0) < model.travel(theta)
		if theta != 180.0 and (model.reed_open(theta, 0.0) > 1e-3) != outward:
			reed_ok = false
	_check("the reed opens only on the pistons' outward stroke", reed_ok)
	var visibility: Array = crank.get("visibility", {}).get("chispa_d", [])
	var spark_angles: Array = []
	for k in visibility.size():
		if int(visibility[k]) == 1:
			spark_angles.append(model.theta_from_value(float(values[k])))
	_check("the file's own spark shows 25–35° before TDC", not spark_angles.is_empty()
		and spark_angles.all(func(t: float) -> bool: return t > 325.0 and t < 336.0), str(spark_angles))


## The generated internal parts: labelled as added, fitted without interference, routed for the gas parcels.
func _check_added(pack: Dictionary) -> void:
	var added: Array = pack.parts.filter(func(p: Dictionary) -> bool: return p.get("added", false))
	var hardware := added.filter(func(p: Dictionary) -> bool: return str(p.id).begins_with("valvula_laminas_petalo_"))
	_check("two retainers and four screws", hardware.size() == 6 and
		hardware.filter(func(p: Dictionary) -> bool: return str(p.id).ends_with("_retenedor")).size() == 2)
	_check("added parts say so in their labels", added.all(func(p: Dictionary) -> bool: return str(p.label).ends_with("(added)")))
	var entries: Array = pack.labs[0].data.get("added", [])
	_check("13 gas-path parts with clearance records", entries.size() == 13 and added.size() == 19)
	var hidden: Array = entries.filter(func(e: Dictionary) -> bool: return e.section_only).map(func(e: Dictionary) -> String: return e.kind)
	_check("interior parts are section-only; the external impulse line is not",
		hidden.count("transfer_passage") == 4 and hidden.count("muffler_baffle") == 2 and not hidden.has("impulse_hose"))
	var worst_static := INF
	var worst_moving := INF
	var clean := true
	for entry: Dictionary in entries:
		var c: Dictionary = entry.clearance
		clean = clean and c.overlaps.is_empty() and int(c.moving_overlap_steps) == 0
		worst_static = minf(worst_static, float(c.clear_mm))
		worst_moving = minf(worst_moving, float(c.moving_clear_mm))
	_check("no generated gas-path part intersects any part, nor the crank train over a turn", clean)
	_check("gas-path parts clear static parts by 0.1 mm and the crank train by 1.5 mm", worst_static >= 0.1 and worst_moving >= 1.5,
		"%.2f / %.2f mm" % [worst_static, worst_moving])
	var passage: Dictionary = {}
	for entry: Dictionary in entries:
		if entry.kind == "transfer_passage":
			passage = entry
	var bottom := Vector3(passage.path[0][0], passage.path[0][1], passage.path[0][2])
	var window := Vector3(passage.path[-1][0], passage.path[-1][1], passage.path[-1][2])
	_check("a transfer passage runs from the crankcase mouth to its port window", absf(bottom.x) < 0.035
		and absf(window.x) > 0.062 and absf(window.x) < 0.0712, "%s %s" % [bottom, window])


func _check_bench(model: Model) -> void:
	var idle := model.operate(0.0, 0.0)
	var full := model.operate(1.0, 0.0)
	var choked := model.operate(0.0, 1.0)
	_check("idle runs on the idle circuit near 12.5:1", idle.circuit == "idle" and float(idle.afr) > 11.0 and float(idle.afr) < 14.5,
		"%s %.1f" % [idle.circuit, idle.afr])
	_check("full throttle runs on the main jet near 12.5:1", full.circuit == "main" and float(full.afr) > 11.0 and float(full.afr) < 14.5,
		"%s %.1f" % [full.circuit, full.afr])
	_check("a closed choke makes the mixture very rich", float(choked.afr) < 6.0, str(choked.afr))
	_check("the H needle leans the main circuit when closed", float(model.operate(1.0, 0.0, 0.75, 2.0).afr) > float(full.afr) * 1.5)
	_check("the L needle leans the idle circuit when closed", float(model.operate(0.0, 0.0, 1.5, 1.0).afr) > float(idle.afr) * 1.5)
	_check("idle advance 10°, full advance at the magnet trigger", absf(float(idle.advance) - 10.0) < 0.01
		and absf(float(full.advance) - (360.0 - model.trigger)) < 0.01)
	_check("venturi air is faster at full throttle", float(full.venturi_speed) > 5.0 * float(idle.venturi_speed))
	_check("peak cylinder pressure 30–55 bar at full throttle, lower at idle", float(full.peak_pressure) > 30.0
		and float(full.peak_pressure) < 55.0 and float(idle.peak_pressure) < float(full.peak_pressure), str(full.peak_pressure))
	_check("crankcase above ambient when the transfers open, below it with the reed open",
		Model.sample(full.p_cc, model.to) > 1.1 and Model.sample(full.p_cc, 270.0) < 1.0)
	_check("the cylinder blows down below the crankcase before the transfers open",
		Model.sample(full.p_cyl, model.to) < Model.sample(full.p_cc, model.to))
	var phases := {}
	for theta: float in [5.0, 60.0, 100.0, 150.0, 250.0, 300.0, float(full.fire) + 1.0]:
		phases[theta] = str(model.phase(theta, full).id)
	_check("cycle phases follow the crank angle", phases[5.0] == "combustion" and phases[60.0] == "power"
		and phases[100.0] == "blowdown" and phases[150.0] == "scavenging" and phases[250.0] == "trapping"
		and phases[300.0] == "compression" and phases[float(full.fire) + 1.0] == "ignition", str(phases))
	var stages := [str(model.cdi(model.trigger - 10.0, idle).id), str(model.cdi(model.trigger + 5.0, idle).id),
		str(model.cdi(float(idle.fire) + 1.0, idle).id), str(model.cdi(float(idle.fire) + 30.0, idle).id),
		str(model.cdi(180.0, idle).id)]
	_check("CDI at idle: approach, delay, firing, recharging, ready", stages == ["approach", "delay", "firing", "charging", "ready"],
		str(stages))


func _loaded(explorer: CanvasLayer) -> void:
	for i in 900:
		if not explorer.parts.is_empty() and explorer._pending_path.is_empty():
			return
		await process_frame


func _check_in_explorer() -> void:
	var Screen: GDScript = load("res://explore/explorer_screen.gd")
	var explorer: CanvasLayer = Screen.new([{label = "Engine", path = PACK_PATH}], "Test")
	root.add_child(explorer)
	await _loaded(explorer)
	_check("the explorer attaches the engine lab", explorer.labs.size() == 1)
	if explorer.labs.is_empty():
		return
	var lab: Object = explorer.labs[0]
	var model: Model = lab.model
	await process_frame
	_check("the lab builds its panel", explorer.find_child("EngineLabDiagram", true, false) != null
		and explorer.find_child("EngineLabPlay", true, false) != null and explorer.find_child("EngineLabText", true, false) != null)
	# The lab's piston agrees with the explorer's piston node at arbitrary angles.
	var rest: Vector3 = explorer.parts["piston_d"].global_position
	var worst := 0.0
	for theta: float in [0.0, 37.0, 94.0, 180.0, 233.0, 300.0, 351.0]:
		lab.set_theta(theta)
		explorer._flush()
		worst = maxf(worst, absf(explorer.parts["piston_d"].global_position.distance_to(rest) - model.travel(theta)))
	_check("the explorer's piston matches the lab's crank angle within 0.1 mm", worst < 1e-4, "%.6f" % worst)
	# Running in the explorer turns the crank the file's way: crank angle after TDC grows.
	lab.set_theta(0.0)
	explorer._flush()
	explorer.running = true
	for i in 20:
		explorer.step()
	explorer._flush()
	_check("the explorer's run turns the engine the true way", absf(lab.theta - 20.0 * 1.5) < 0.01, str(lab.theta))
	# One turn at 60 rpm: the spark shows a few times, around the firing angle only.
	var shown := 0
	var away := 0
	for i in 240:
		explorer.step()
		explorer._flush()
		if explorer.parts["chispa_d"].visible:
			shown += 1
			if fposmod(lab.theta - float(lab.op.fire), 360.0) > Model.SPARK_SHOW + 1.0:
				away += 1
	explorer.running = false
	_check("the spark shows briefly at the lab's firing angle", shown > 0 and shown < 24 and away == 0, "%d %d" % [shown, away])
	# Step buttons and slow-motion play.
	lab.set_theta(100.0)
	explorer._flush()
	(explorer.find_child("EngineLabStepForward", true, false) as Button).pressed.emit()
	explorer._flush()
	_check("+5° steps the crank five degrees forward", absf(lab.theta - 105.0) < 0.01, str(lab.theta))
	(explorer.find_child("EngineLabStepBack", true, false) as Button).pressed.emit()
	explorer._flush()
	_check("−5° steps back", absf(lab.theta - 100.0) < 0.01, str(lab.theta))
	(explorer.find_child("EngineLabPlay", true, false) as Button).pressed.emit()
	for i in 240:
		explorer.step()
	explorer._flush()
	_check("Play turns the crank forward in slow motion (6 rpm: 36° a second)", lab.playing and absf(lab.theta - 136.0) < 0.05, str(lab.theta))
	lab.play(false)
	# Determinism: the same angle gives the same effects whatever the path.
	lab.set_theta(200.0)
	explorer._flush()
	var direct := _buffers(lab)
	lab.set_theta(150.0)
	explorer._flush()
	lab.play(true)
	for i in 1000:
		explorer.step()
		if absf(Model.angle_delta(lab.model.theta_from_value(float(explorer.mechanism_values.crank)), 200.0)) < 0.1:
			break
	lab.play(false)
	lab.set_theta(200.0)
	explorer._flush()
	_check("effects are a pure function of the crank angle", _buffers(lab) == direct)
	# Views switch the diagram and the flows shown.
	lab.set_view("carburettor")
	explorer._flush()
	_check("the carburettor view draws the carburettor and shows fuel", lab._diagram.mode == "carburettor"
		and _stream(lab, "feed").node.visible and not _stream(lab, "exhaust_left").node.visible)
	explorer.set_mechanism("throttle", 1.0)
	explorer._flush()
	_check("opening the throttle switches to the main jet", str(lab.op.circuit) == "main" and _stream(lab, "main").node.visible)
	lab.set_view("ignition")
	explorer._flush()
	_check("the ignition view draws the CDI chain", lab._diagram.mode == "ignition")
	lab.set_view("cylinder")
	explorer._flush()
	_check("the cylinder view opens the section cut", explorer.section)
	var duct: Node3D = explorer.parts["derived_transfer_d_rear"]
	var baffle: Node3D = explorer.parts["derived_muffler_baffle_d"]
	_check("in the cylinder view the section shows the transfer passages", duct.visible and explorer.section)
	var stream := _stream(lab, "transfer_left_1")
	var routed := false
	for p: Vector3 in stream.path:
		routed = routed or p.distance_to(Vector3(lab.model.data.added[0].path[1][0], lab.model.data.added[0].path[1][1],
			lab.model.data.added[0].path[1][2])) < 1e-6
	_check("transfer parcels ride the added passage's centreline", routed)
	lab.set_view("exhaust")
	explorer._flush()
	_check("the exhaust view ghosts the muffler interior through the can, without the section",
		not explorer.section and baffle.visible and not duct.visible
		and explorer.meshes["derived_muffler_baffle_d"].all(func(m: MeshInstance3D) -> bool: return m.material_override != null))
	_check("the exhaust view shows only the exhaust flow", _stream(lab, "exhaust_left").node.visible
		and not _stream(lab, "transfer_left_1").node.visible and not _stream(lab, "intake").node.visible)
	lab.set_view("ignition")
	explorer._flush()
	_check("other views hide the interior parts again and drop the ghost", not baffle.visible and not duct.visible
		and explorer.meshes["derived_muffler_baffle_d"].all(func(m: MeshInstance3D) -> bool: return m.material_override == null))
	lab.set_view("cylinder")
	explorer._distance = 0.2
	explorer._place_camera()
	explorer._flush()
	var near: int = (_stream(lab, "exhaust_left").multimesh as MultiMesh).visible_instance_count
	explorer._distance = 1.2
	explorer._place_camera()
	explorer._flush()
	var far: int = (_stream(lab, "exhaust_left").multimesh as MultiMesh).visible_instance_count
	_check("parcels thin out as the camera backs off", near == _stream(lab, "exhaust_left").count and far < near / 2, "%d -> %d" % [near, far])
	explorer._distance = 0.3
	explorer._place_camera()
	explorer.amount = 0.5
	explorer._layout_dirty = true
	explorer._flush()
	_check("effects pause while the engine is exploded", not lab.effects.root.visible)
	explorer.amount = 0.0
	explorer._layout_dirty = true
	explorer._flush()
	# Cost: the lab's tick and flush per frame while the engine runs (4 ticks a frame at 60 frames a second).
	explorer.running = true
	explorer.run_rpm = 300.0
	var spent := 0
	var frames := 240
	for frame in frames:
		for i in 4:
			explorer.step() # the explorer's own step is not counted below; the lab's tick is timed separately
		var start := Time.get_ticks_usec()
		for i in 4:
			lab.tick()
		lab.flush()
		spent += Time.get_ticks_usec() - start
		explorer._flush()
	explorer.running = false
	var per_frame := float(spent) / frames
	print("lab cost: %.0f us per frame (tick x4 + flush), cylinder view, flows on" % per_frame)
	_check("the lab costs under 1.5 ms a frame headless", per_frame < 1500.0, "%.0f us" % per_frame)
	explorer.queue_free()
	await process_frame
	await process_frame


func _stream(lab: Object, id: String) -> Dictionary:
	for stream: Dictionary in lab.effects.streams:
		if stream.id == id:
			return stream
	return {}


func _buffers(lab: Object) -> Array:
	var out: Array = []
	for stream: Dictionary in lab.effects.streams:
		out.append((stream.buffer as PackedFloat32Array).duplicate())
	return out
