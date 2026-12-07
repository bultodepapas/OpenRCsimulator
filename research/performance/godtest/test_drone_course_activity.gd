# Real drone activity lifecycle and race with manual 240 Hz activity ticks.
# Headless only: world/audio rendering and AppRoot/Home reconstruction are not tested.
# Run through the checked runner with an isolated user profile. Set OPENRC_PROBE_CASE to oval or tower.
extends SceneTree

const Scene := preload("res://vehicles/multirotor/multirotor_scene.gd")
const Pilot := preload("drone_course_pilot.gd")
const DT := 1.0 / 240.0


class KeyboardRegistry extends RefCounted:
	signal selection_changed(role: String, id: int)
	func selected_device_id(_role: String) -> int:
		return -1


func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	var scenario := OS.get_environment("OPENRC_PROBE_CASE")
	if scenario not in ["oval", "tower"]:
		print("SCENE_PROBE FAIL set OPENRC_PROBE_CASE to oval or tower")
		quit(1)
		return
	var course_id := "openrc-tower-sprint-1" if scenario == "tower" else "openrc-practice-oval-1"
	var opts := {aircraft = "openrc-fpv5-x1", start = "runway", landscape = "club_field", weather = "calm", phase_timeout_s = 100.0,
		course = {format = "openrc-godtest-course-v1", kind = "drone_race", course_id = course_id, mode = "lap", laps = 1, target_speed_mps = 7.0, contact_policy = "reject"}}
	var a: Node = Scene.new()
	a.enable_world = false
	a.enable_audio = false
	a.departure_managed = true
	a.controller_registry = KeyboardRegistry.new()
	a.results_directory = "user://godtest_drone_course_activity_results"
	root.add_child(a)
	if not a.startup_error.is_empty() or a.session == null:
		print("SCENE_PROBE FAIL startup ", a.startup_error)
		quit(1)
		return
	a.set_physics_process(false)
	var s: Node = a.session
	if not s.paused or s.sim.tick != 0 or not a.hud.menu_visible:
		print("SCENE_PROBE FAIL initial ready")
		quit(1)
		return
	var selected: Dictionary = Pilot.prepare_activity(a, opts)
	var p := Pilot.new()
	var configured: Dictionary = p.configure(a.session, a.field, {}, opts)
	var bound: Dictionary = p.bind_activity(a)
	if not selected.get("ok", false) or not configured.get("ok", false) or not bound.get("ok", false) \
			or not a.session.paused or a.session.sim.tick != 0 or not a.hud.menu_visible:
		print("SCENE_PROBE FAIL prepare ", selected, " ", configured, " ", bound)
		quit(1)
		return
	var original: Callable = a.input.read_keys
	var home := {count = 0}
	a.home_requested.connect(func() -> void: home.count += 1)
	a.input.read_keys = p.read_raw
	a.handle_action("resume")
	if s.paused or a.hud.menu_visible:
		print("SCENE_PROBE FAIL resume")
		quit(1)
		return
	for _i in 4:
		a._physics_process(DT)
	var begin: Dictionary = p.begin_phase("drone_course")
	if not begin.get("ok", false):
		print("SCENE_PROBE FAIL begin ", begin)
		quit(1)
		return
	for _i in 30000:
		a._physics_process(DT)
		if p.failed or p.done or s.paused: break
	var snapshot: Dictionary = p.observe()
	var ok: bool = snapshot.done and not snapshot.failed and snapshot.accepted_laps.size() == 1 \
		and snapshot.accepted_gates.size() == s.course.gates.size() and snapshot.contact_count == 0
	p.unbind_activity()
	a.input.read_keys = original
	a._open_menu("Returning Home")
	ok = ok and s.paused and a.hud.menu_visible and a.input.read_keys == original \
		and not s.race_event.is_connected(p._on_race_event) and not s.impact.is_connected(p._on_impact) \
		and not s.tick_advanced.is_connected(p._on_tick_advanced)
	a.handle_action("home")
	ok = ok and home.count == 1 and s.paused
	print("SCENE_PROBE ", "PASS" if ok else "FAIL", " course=", course_id, " tick=", s.sim.tick,
		" gates=", snapshot.accepted_gates.size(), " laps=", snapshot.accepted_laps.size(), " reason=", snapshot.reason)
	a.queue_free()
	quit(0 if ok else 1)
