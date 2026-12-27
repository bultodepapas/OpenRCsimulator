## TPD-10e/14f/15c. Toys in the real flight scene: launch options, the I key, the radio switch, saved state, restart, a pod
## that does not fit. --part=scene runs the flight scene, --part=controls the bindings alone,
## --part=realism a flight that carries the load, --part=soak the long session.
## Run: godot --headless --path app --script res://tests/test_toy_flight.gd
extends SceneTree

const Main := preload("res://main.gd")
const Law := preload("res://accessories/parachute/toy_parachute.gd")
const Actions := preload("res://input/controller_actions.gd")
const Profile := preload("res://input/controller_profile.gd")
const Radio := preload("res://input/rc_input.gd")
const Sound := preload("res://render/toy_parachute_sound.gd")
const Light := preload("res://render/toy_parachute_light.gd")
const PRESS := 2
const QUIET := ["--start=airborne", "--weather=turbulent", "--soundscape=off", "--smoke=off", "--accident-report=off",
	"--crash-effects=off"]

var _checks := 0
var _failures := 0


func _initialize() -> void:
	_run.call_deferred()


func _check(label: String, ok: bool, detail: Variant = "") -> void:
	_checks += 1
	if not ok:
		_failures += 1
		printerr("FAIL ", label, " ", detail)


func _run() -> void:
	var part := ""
	for argument: String in OS.get_cmdline_user_args():
		part = argument.trim_prefix("--part=") if argument.begins_with("--part=") else part
	if part in ["", "controls"]:
		_bindings()
		await _sound_and_lamp()
	if part in ["", "scene"]:
		await _scene()
	if part in ["", "realism"]:
		await _realism()
	if part in ["", "soak"]:
		await _soak()
	print("Toy flight: %d checks, %d failed" % [_checks, _failures])
	quit(1 if _failures else 0)


func _fly(extra: Array) -> Node:
	var flight: Node = Main.new()
	flight.process_mode = Node.PROCESS_MODE_DISABLED # only this test steps the session
	flight.external_controller_selection = true
	flight.set_user_args(PackedStringArray(QUIET + extra))
	root.add_child(flight)
	var deadline := Time.get_ticks_msec() + 100000
	while not flight.startup_complete and flight.startup_error.is_empty() and Time.get_ticks_msec() < deadline:
		await process_frame
	_check("the flight is ready", flight.startup_complete and flight.startup_error.is_empty() and flight.session.is_flyable(),
		flight.startup_error)
	return flight


func _close(flight: Node) -> void:
	if flight.recorder != null:
		flight.recorder.detach()
	flight.free()
	await process_frame


func _key(flight: Node, code: int, echo := false, shift := false) -> void:
	var event := InputEventKey.new()
	event.physical_keycode = code
	event.pressed = true
	event.echo = echo
	event.shift_pressed = shift
	flight._unhandled_input(event)


func _advance(flight: Node, target: int) -> void:
	while flight.session.sim.tick < target and flight.session.sim.fault_reason.is_empty():
		flight.session.sim.step()
	_check("airplane and toys reach tick %d" % target, flight.session.sim.tick == target \
		and flight._toy_drop.drop.fault.is_empty() and flight._toy_drop.drop.current_tick() == target,
		[flight.session.sim.fault_reason, flight._toy_drop.drop.fault])


func _scene() -> void:
	var flight: Node = await _fly(["--toy-parachutes=small,medium", "--toy-batch"])
	_check("the pod is fitted from the options", flight._toy_drop != null and flight.toy_load.count == 2, flight._note)
	if flight._toy_drop == null:
		await _close(flight)
		return
	var toys: RefCounted = flight._toy_drop
	var drop: RefCounted = toys.drop
	_check("flight log stays available", flight.flight_log != null)
	_check("the pod offers its control", flight.controller_capabilities().toy_release)
	_key(flight, KEY_I)
	flight.discard_toy_press()
	_key(flight, KEY_I, true)
	_key(flight, KEY_I, false, true)
	_advance(flight, PRESS - 1)
	_check("a discarded press, an echo and Shift+I do nothing", not drop.busy())
	_key(flight, KEY_I)
	_advance(flight, PRESS)
	var first: int = drop.next_due()
	_check("I opens the door", first == PRESS - 1 + 48, first) # pressed at the state of the last finished tick
	_advance(flight, first + 59)
	toys.present(0.5, 1.0, 1.0, true)
	_check("the counter shows one left", toys._label.text.contains("1/2"), toys._label.text)
	var saved: Dictionary = flight.checkpoint()
	_check("the checkpoint carries the toys", saved.get("format") == Main.TOY_CHECKPOINT_FORMAT and not saved.toys.is_empty())
	_advance(flight, first + 400)
	var after: PackedByteArray = drop.snapshot()
	var airplane: PackedFloat64Array = flight.session.sim.state.duplicate()
	var bad: Dictionary = saved.duplicate(true)
	bad.toys[40] = bad.toys[40] ^ 1
	_check("a damaged checkpoint changes nothing", not flight.restore_checkpoint(bad).ok and drop.snapshot() == after)
	bad = saved.duplicate(true)
	bad.toys.resize(bad.toys.size() - 8)
	bad.payload_sha256 = Main._toy_checkpoint_digest(bad)
	_check("wrong toy bytes are refused before the airplane moves", not flight.restore_checkpoint(bad).ok \
		and drop.snapshot() == after and flight.session.sim.tick == first + 400)
	var restored: Dictionary = flight.restore_checkpoint(bytes_to_var(var_to_bytes(saved)))
	_check("restore", restored.ok and drop.current_tick() == first + 59 and drop.snapshot() == saved.toys, restored)
	flight.session.sim.set_paused(false)
	_advance(flight, first + 400)
	_check("the flight continues bit for bit", drop.snapshot() == after and flight.session.sim.state == airplane)
	_check("both toys are out", drop.remaining() == 0)
	toys.present(1.0, 0.0, 1.0, true)
	for proxy: Dictionary in flight.session._collision_world.proxies:
		if proxy.shape != "box" or minf(proxy.half_x, proxy.half_z) < 1.5 or proxy.half_down < 1.0 or proxy.kind not in ["building", "vehicle"]: continue
		var top := Vector3(proxy.east, proxy.half_down - proxy.down + 0.05, -proxy.north)
		var out := Vector3(proxy.cos_heading, 0, proxy.sin_heading)
		_check("cloth lies flat in the middle of a roof", not toys._over_edge(top, out, 0.55), proxy.id)
		_check("and hangs over its edge", toys._over_edge(top + out * (proxy.half_x - 0.1), out, 0.55) \
			or toys._over_edge(top + Vector3(out.x, 0, -out.z) * (proxy.half_x - 0.1), Vector3(out.x, 0, -out.z), 0.55), proxy.id)
		break
	flight.set_tentative_detach(true)
	root.remove_child(flight)
	flight.set_tentative_detach(false)
	root.add_child(flight)
	_check("leaving for the menu and coming back keeps the toys", flight._toy_drop == toys and drop.snapshot() == after)
	_check("a plain checkpoint gives a full pod", flight.restore_checkpoint(saved.flight).ok)
	flight.session.sim.set_paused(false)
	_advance(flight, first + 60)
	_check("full pod after a plain checkpoint", drop.remaining() == 2)
	_key(flight, KEY_R)
	_advance(flight, 1)
	_check("restart refills the pod", drop.remaining() == 2 and not drop.busy())
	var owner: WeakRef = weakref(toys)
	toys = null
	drop = null
	await _close(flight)
	_check("the flight lets go of the toys", owner.get_ref() == null)

	flight = await _fly(["--aircraft=extra-300-electric", "--toy-parachutes"])
	_check("an airplane without a place flies without the pod and says so", flight._toy_drop == null \
		and not flight._note.is_empty() and not flight.controller_capabilities().toy_release and not flight.controller_action("toy_release"),
		flight._note)
	_check("its checkpoint is the ordinary one", flight.checkpoint().get("format") != Main.TOY_CHECKPOINT_FORMAT)
	await _close(flight)


## TPD-18. The same calm start with and without the load: the trim carries it, the stage backend stays, saved state repeats it.
func _realism() -> void:
	var calm := ["--weather=calm", "--toy-parachutes", "--toy-batch"]
	var plain: Node = await _fly(calm)
	var loaded: Node = await _fly(calm + ["--toy-realism"])
	_check("Realism is on", loaded._toy_drop != null and loaded.toy_load.realism, loaded._note)
	_check("only that flight carries a load", plain.session._start_load.is_empty() and loaded.session._start_load.size() == 4)
	_check("the airplane keeps its physics backend", loaded.session.stage_backend_identity().backend == plain.session.stage_backend_identity().backend,
		loaded.session.stage_backend_identity())
	var height: float = -loaded.session.sim.state[2]
	_advance(loaded, 240)
	_check("no drop or jolt in the first second", absf(-loaded.session.sim.state[2] - height) < 0.5, -loaded.session.sim.state[2] - height)
	var weight: PackedFloat64Array = loaded.session._carried_load.duplicate()
	_check("about 210 g hang on it", weight.size() == 6 and absf(weight[2] / 9.81 - 0.21) < 0.03, weight)
	_key(loaded, KEY_I)
	_advance(loaded, 300)
	var saved: Dictionary = bytes_to_var(var_to_bytes(loaded.checkpoint()))
	_advance(loaded, 600)
	var after := var_to_bytes([loaded.session.sim.state, loaded._toy_drop.drop.snapshot()])
	_check("lighter once they are gone", loaded.session._carried_load[2] < 0.6 * weight[2], loaded.session._carried_load)
	_check("restore", loaded.restore_checkpoint(saved).ok)
	loaded.session.sim.set_paused(false)
	_advance(loaded, 600)
	_check("the loaded flight repeats bit for bit", var_to_bytes([loaded.session.sim.state, loaded._toy_drop.drop.snapshot()]) == after)
	_key(loaded, KEY_R)
	_advance(loaded, 1)
	_check("a restart carries the full load again", loaded.session._carried_load.size() == 6 and loaded._toy_drop.drop.remaining() == 3,
		[loaded.session._carried_load, loaded._toy_drop.drop.remaining(), loaded.session.crash])
	await _close(plain)
	await _close(loaded)


## TPD-20a. Drop, restart, drop again; then leave the flight, change airplane and come back. Nothing may pile up.
func _soak() -> void:
	var held := []
	for id: String in ["jensen-das-ugly-stik-60", "p51d-mustang-120", "jensen-das-ugly-stik-60"]:
		var flight: Node = await _fly(["--aircraft=" + id, "--toy-parachutes", "--toy-batch"])
		var sim: Node = flight.session.sim
		var links: int = sim.stepped.get_connections().size() + sim.before_step.get_connections().size()
		var counts := []
		for lap in 6:
			_key(flight, KEY_I)
			_advance(flight, 480)
			flight._toy_drop.present(0.5, 1.0, 1.0, true)
			_check("%s lap %d drops them all" % [id, lap + 1], flight._toy_drop.drop.remaining() == 0)
			_key(flight, KEY_R)
			_advance(flight, 1)
			await process_frame
			counts.append([flight.get_child_count(true), Performance.get_monitor(Performance.OBJECT_NODE_COUNT)])
		_check("%s: laps leave nothing behind" % id, counts[1] == counts[5], counts)
		_check("%s: laps add no connections" % id, links == sim.stepped.get_connections().size() + sim.before_step.get_connections().size())
		await _close(flight)
		await process_frame
		held.append([Performance.get_monitor(Performance.OBJECT_NODE_COUNT), Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT)])
	_check("closed flights leave no nodes", held[2] == held[0] and held[1] == held[0], held)


func _bindings() -> void:
	_check("press, in flight", Actions.action_definition("toy_release").mode == "press" \
		and Actions.action_definition("toy_release").context == "flight")
	_check("an untouched radio profile does not name the toys", not Profile.defaults("radio", "edgetx_airplane").actions.has("toy_release") \
		and not Actions.clean_radio_bindings().has("toy_release"))
	var pad := Profile.defaults()
	var loaded := Actions.effective_bindings(pad)
	_check("only a fitted pod takes the overlay button", loaded.toy_release.button == JOY_BUTTON_X
		and loaded.overlay_preset.type == "unbound" and Actions.effective_bindings(pad, {}).overlay_preset.button == JOY_BUTTON_X)
	pad.actions["toy_release"] = {"type": "unbound"}
	_check("clear restores overlays", Actions.effective_bindings(pad).overlay_preset.button == JOY_BUTTON_X)
	pad.actions = {"overlay_preset": {"type": "button", "button": JOY_BUTTON_X}}
	_check("an explicit overlay binding keeps its button", Actions.effective_bindings(pad).toy_release.type == "unbound")
	pad.actions = {}
	pad.actions["toy_release"] = {"type": "button", "button": JOY_BUTTON_A}
	var plain := Actions.AIRPLANE_CAPABILITIES.duplicate()
	plain.toy_release = false
	_check("without a pod the button keeps its usual work", Actions.effective_bindings(pad, plain).flaps_cycle.type == "button" \
		and Actions.effective_bindings(pad, plain).toy_release.type == "unbound")
	_check("with a pod the button drops", Actions.effective_bindings(pad).toy_release.type == "button" \
		and Actions.effective_bindings(pad).flaps_cycle.type == "unbound")
	var binding := {"type": "axis", "axis": 5, "off": -1.0, "on": 1.0, "invert": false}
	var profile := Profile.defaults("radio", "radio_custom")
	profile.aux = {"toy_release": binding}
	_check("a switch is a valid channel", Profile.validate(profile).ok, Profile.validate(profile))
	profile.actions["toy_release"] = {"type": "axis", "axis": 5, "sign": 1, "threshold": 0.65}
	_check("one control for one thing", not Profile.validate(profile).ok)
	profile.actions.erase("toy_release")

	var main := Main.new()
	var fake := FakeDrop.new()
	main._toy_drop = fake
	main.session = preload("res://sim/flight_session.gd").new()
	var radio: RefCounted = main.session.radio
	radio.connect_device(7, {id = 7, name = "Test radio"}, profile)
	radio.on_motion(7, 5, 1.0)
	main._poll_toy_switch()
	_check("a switch that starts on drops nothing", fake.drop.count == 0)
	for step: Array in [[-1.0, 0, "off"], [1.0, 1, "on drops one"], [1.0, 1, "held on drops no more"], [-1.0, 1, "off again"],
			[1.0, 2, "the next on drops the next"]]:
		radio.on_motion(7, 5, step[0])
		main._poll_toy_switch()
		_check(step[2], fake.drop.count == step[1], fake.drop.count)
	radio.set_auxiliary_enabled(false)
	main._poll_toy_switch()
	radio.set_auxiliary_enabled(true)
	radio.on_motion(7, 5, 1.0)
	main._poll_toy_switch()
	_check("still on after a menu drops nothing", fake.drop.count == 2, fake.drop.count)
	main._toy_drop = null
	main.session.free()
	main.free()


## TPD-19. One hatch voice, one per canopy, on the aircraft's present bus; no lamp where the renderer has no room for it.
func _sound_and_lamp() -> void:
	var world := Node3D.new()
	root.add_child(world)
	var mix := FakeMix.new()
	world.add_child(mix)
	var sound := Sound.new(world, mix, 4)
	var voices := world.find_children("*", "AudioStreamPlayer3D", true, false)
	_check("five voices, all quiet at first", voices.size() == 5 and voices.all(func(v: Node) -> bool: return not v.playing))
	sound.hatch(Vector3(1, 2, 3))
	sound.rustle(2, Vector3(4, 0, 0))
	_check("the hatch and one canopy play where they are", voices[0].playing and voices[3].playing and voices[0].position == Vector3(1, 2, 3) \
		and voices[3].position == Vector3(4, 0, 0) and voices[3].bus == &"Master")
	_check("a rustle ends by itself", not voices[3].stream.loop and voices[3].stream.get_length() < 12.0, voices[3].stream.get_length())
	for i in 3: # the engine starts a placed sound on its next physics frame
		await physics_frame
	sound.pause(true)
	_check("a menu holds them", voices[0].stream_paused and voices[3].stream_paused)
	for i in 6:
		await physics_frame
	sound.pause(false)
	for i in 6:
		await physics_frame
	_check("closing the menu lets them go on", voices[3].playing and not voices[3].stream_paused)
	sound.pause(true)
	sound.silence()
	sound.pause(false)
	_check("a restart ends them", voices.all(func(v: Node) -> bool: return not v.playing))
	var light := Light.new()
	light.present(world, [{position = Vector3.ZERO}], PackedFloat64Array([1.0]), 1.0, 1.0)
	_check("this renderer gets no lamp", mini(Light.allowed(), 1) == world.find_children("ToyLantern*", "", true, false).size())
	var calm := Light.shine(Vector3.ZERO)
	var blue := Light.shine(Vector3(0.0, 0.1, 1.0))
	_check("the lamp is warm between flashes and takes the beacon's colour in one",
		calm.x > 2.0 * calm.z and calm.z > 0.0 and blue.z > 4.0 * maxf(blue.x, blue.y), [calm, blue])
	light.dispose()
	sound.dispose()
	world.free()


class FakeMix extends Node:
	func output_bus() -> StringName:
		return &"Master"


class FakeDrop extends RefCounted:
	var drop := Counter.new()


class Counter extends RefCounted:
	var count := 0

	func request() -> void:
		count += 1

	func discard_press() -> void:
		pass
