# DR-19d (docs/plans/drone-racing.md §18): the FPV quad's crash presentation. Damage is presented once per prop and
# damage step (a grinding prop reports every tick), touches are paced, a broken prop's blades leave the model and come
# back after a pad restart, a damaged prop wobbles, impacts jolt the camera briefly, and the kit allocates nothing
# before the first event or the activity's warm-up (only its enabled parts). Presentation only; the dummy audio driver makes the sound layer inert but exercised.
extends SceneTree

const Fx := preload("res://vehicles/multirotor/quad_crash_fx.gd")
const Visual := preload("res://vehicles/multirotor/multirotor_visual.gd")
const Cam := preload("res://vehicles/multirotor/multirotor_camera.gd")
const Activity := preload("res://vehicles/multirotor/multirotor_scene.gd")
const FC := preload("res://physics/multirotor/flight_controller.gd")
const Plant := preload("res://physics/multirotor/controlled_plant.gd")
const RB := preload("res://physics/rigid_body.gd")
const Session := preload("res://sim/multirotor/session.gd")

var _count := 0
var _failures := 0


class VisualStandIn extends RefCounted:
	var root := Node3D.new()


## Records the severity the crash presentation hands the audio kit (no sound is built).
class CaptureAudio extends Node3D:
	var reports: Array[Dictionary] = []
	var origin := Vector3.INF
	func impact(at: Vector3, severity: Dictionary, _turbine: bool) -> void:
		origin = at
		reports.append(severity.duplicate(true))


func _check(label: String, ok: bool, detail := "") -> void:
	_count += 1
	if not ok:
		_failures += 1
	print("%s %s %s" % ["ok  " if ok else "FAIL", label, detail])


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	_pacing()
	_surfaces()
	_mix()
	await _activity()
	await _camera()
	_crash_severity()
	print("crash presentation: %d checks, %d failed" % [_count, _failures])
	quit(1 if _failures > 0 else 0)


func _surfaces() -> void:
	var fx := Fx.new()
	fx.enable_audio = false
	root.add_child(fx)
	for rotor in 2:
		fx.prop_damage({rotor = rotor, cause = "obstacle", health = 0.5 if rotor == 0 else 0.0,
			point_ned = PackedFloat64Array([1.0, rotor * 0.2, -4.0])}, Vector3.RIGHT * 10.0)
	var chipped: CPUParticles3D = fx._hub_emitters[0]
	var broken: CPUParticles3D = fx._hub_emitters[1]
	_check("quad allocates only cold effects and keeps its propeller particle seed",
		fx.effects.light == null and fx.effects.vent == null and fx.effects.flame == null
		and fx.effects.fragments.multimesh.instance_count == 24 and chipped.seed == 6306)
	_check("two gate strikes eject different amounts of plastic at the respective airborne hubs",
		chipped.emitting and broken.emitting and chipped.amount < broken.amount
		and chipped.global_position.is_equal_approx(Vector3(0.0, 4.0, -1.0))
		and broken.global_position.is_equal_approx(Vector3(0.2, 4.0, -1.0))
		and not fx.effects.touch_dust.emitting and fx.effects.stats().marks == 0)
	fx.crash("Obstacle strike", Vector3.UP * 4.0, Vector3.RIGHT * 15.0)
	_check("terminal obstacle debris stays off the turf", fx.effects.stats().splinters > 0
		and not fx.effects.dust.emitting and fx.effects.stats().marks == 0)
	fx.reset()
	fx.prop_damage({rotor = 1, cause = "obstacle", health = 0.0,
		point_ned = PackedFloat64Array([1.0, 0.2, -0.3])}, Vector3.RIGHT)
	_check("new flight can use the same chip emitter", broken.visible and broken.emitting)
	fx.crash(Plant.WATER_CRASH_REASON, Vector3.ZERO, Vector3.DOWN * 20.0)
	_check("water immediately after a strike leaves no frozen chips, dirt or new marks",
		not chipped.visible and not broken.visible and fx.effects.stats().splinters == 0
		and not fx.effects.dust.emitting and fx.effects.stats().marks == 0)
	fx.free()


func _pacing() -> void:
	_check("damage bands: intact, damaged, badly damaged, broken", Fx.band_of(1.0) == 0 and Fx.band_of(0.85) == 1
		and Fx.band_of(0.5) == 2 and Fx.band_of(0.0) == 3)
	var fx: Node3D = Fx.new()
	fx.enable_audio = false
	root.add_child(fx)
	_check("nothing is allocated before the first event", fx.effects == null and fx.audio == null)
	for health: float in [0.8, 0.64, 0.51, 0.41]:
		fx.prop_damage({rotor = 1, health = health, point_ned = PackedFloat64Array([0.0, 0.0, -0.1])}, Vector3.ZERO)
	_check("a grinding prop is presented once per damage step (2 of 4 reports here)", int(fx._bands.get(1, 0)) == 2
		and fx.effects != null)
	fx.impact({surface = "ground", normal_speed_mps = 8.0, point_ned = PackedFloat64Array([0.0, 0.0, 0.0])}, Vector3.ZERO)
	var cooled: bool = fx._touch_cooldown > 0.0
	fx.update(Fx.TOUCH_INTERVAL_S + 0.01, false)
	_check("touches are paced and the pause freezes the pacing clock", cooled and fx._touch_cooldown == 0.0)
	# DR-19f: a graze or skid is a paced scrape (one grain per SCRAPE_INTERVAL_S), its strength sqrt(v / 15).
	var scrape := {type = "scrape", surface = "ground", slip_speed_mps = 15.0, point_ned = PackedFloat64Array([0.0, 0.0, 0.0])}
	fx.scrape(scrape, Vector3.ZERO)
	var paced: bool = fx._scrape_cooldown == Fx.SCRAPE_INTERVAL_S
	fx.update(0.05, false)
	fx.scrape(scrape, Vector3.ZERO)
	_check("scrapes are paced (a sliding contact reports every tick)", paced and is_equal_approx(fx._scrape_cooldown, Fx.SCRAPE_INTERVAL_S - 0.05))
	_check("scrape strength: sqrt(v / 15), floored at 0.1 and saturated at 1", is_equal_approx(Fx.scrape_strength(15.0), 1.0)
		and is_equal_approx(Fx.scrape_strength(3.75), 0.5) and Fx.scrape_strength(0.0) == 0.1 and Fx.scrape_strength(60.0) == 1.0)
	fx.reset()
	_check("a pad restart forgets the presented damage", fx._bands.is_empty() and not fx._crashed and fx._scrape_cooldown == 0.0)
	fx.free()
	# Audit: on rolling terrain an earlier scuff mark stays where it was drawn when a later touch lands higher.
	var hill: Node3D = Fx.new()
	hill.enable_audio = false
	hill.ground_height = func(x: float, _z: float) -> float: return 0.1 * x
	root.add_child(hill)
	hill.impact({surface = "ground", normal_speed_mps = 6.0, point_ned = PackedFloat64Array([0.0, 0.0, 0.0])}, Vector3.ZERO)
	var first: MeshInstance3D = hill.effects.marks[0]
	var drawn_y: float = first.global_position.y
	hill.update(Fx.TOUCH_INTERVAL_S + 0.01, false)
	# NED east 10 m is render +x 10 m: ground 1 m higher there.
	hill.impact({surface = "ground", normal_speed_mps = 6.0, point_ned = PackedFloat64Array([0.0, 10.0, -1.0])}, Vector3.ZERO)
	_check("an earlier scuff mark stays put when a later touch lands on higher ground", first.visible
		and is_equal_approx(first.global_position.y, drawn_y) and absf(hill.effects.position.y - 1.0) < 1.0e-6,
		"%.4f -> %.4f (frame %.3f)" % [drawn_y, first.global_position.y, hill.effects.position.y])
	# Review of these fixes: an emitter still running from an earlier event keeps its place when a later event lands
	# on other ground; the emitter that event places sits over its own ground.
	hill.prop_damage({rotor = 2, health = 0.4, point_ned = PackedFloat64Array([0.0, 20.0, -2.05])}, Vector3.ZERO)
	var chips: CPUParticles3D = hill.effects.blade_chips
	var chips_at: Vector3 = chips.global_position
	hill.update(Fx.TOUCH_INTERVAL_S + 0.01, false)
	hill.impact({surface = "ground", normal_speed_mps = 6.0, point_ned = PackedFloat64Array([0.0, 5.0, -0.5])}, Vector3.ZERO)
	var dust: CPUParticles3D = hill.effects.touch_dust
	_check("a running emitter stays put when a later event lands lower; the new one sits over its ground",
		absf(chips_at.y - 2.05) < 1.0e-6 and chips.global_position.is_equal_approx(chips_at)
		and absf(dust.global_position.y - 0.53) < 1.0e-6, "chips %s -> %s, dust %s" % [chips_at, chips.global_position, dust.global_position])
	hill.crash("Ground impact", Vector3(5.0, 0.5, 0.0), Vector3.DOWN * 20.0)
	_check("a quad impact keeps its small chip budget and local ground height",
		hill.effects.stats().splinters == 24 and hill.effects.dust.scale_amount_max <= 0.121
		and is_equal_approx(hill.effects.dust.global_position.y, 0.54))
	hill.free()


## DR-19e (§19.3): the touch curve rises with impact speed and saturates at FULL_TOUCH_SPEED_MPS, and the kit's
## voices take the quad motor loop's distance law (the crash-to-motor balance does not change with the view).
func _mix() -> void:
	var s3 := Fx.touch_strength(3.0)
	var s6 := Fx.touch_strength(6.0)
	_check("the touch curve: (v / 12)^0.6, floored at 0.05 and saturated at 1", absf(s3 - pow(0.25, 0.6)) < 1.0e-12
		and s6 > s3 and Fx.touch_strength(12.0) == 1.0 and Fx.touch_strength(30.0) == 1.0 and Fx.touch_strength(0.0) == 0.05)
	var fx: Node3D = Fx.new()
	fx.enable_effects = false
	root.add_child(fx)
	fx.impact({surface = "ground", normal_speed_mps = 4.0, point_ned = PackedFloat64Array([0.0, 0.0, 0.0])}, Vector3.ZERO)
	var voices := 0
	var matched := 0
	for voice in fx.audio.get_children():
		if voice is AudioStreamPlayer3D:
			voices += 1
			if voice.unit_size == Fx.VOICE_UNIT_SIZE_M and voice.max_distance == Fx.VOICE_MAX_DISTANCE_M:
				matched += 1
	_check("every crash voice uses the motor loop's distance law (2 m unit size)", voices > 0 and matched == voices, "%d/%d" % [matched, voices])
	fx.free()


func _activity() -> void:
	var activity: Node3D = Activity.new()
	activity.enable_world = false
	activity.enable_audio = false
	activity.departure_managed = true
	activity.race_track = ""
	root.add_child(activity)
	await process_frame
	var visual: RefCounted = activity.visual
	var health := PackedFloat64Array([1.0, 0.0, 0.6, 1.0])
	visual.set_rotor_health(health)
	var pivot: Node3D = visual.rotors[1].pivot
	var blades: Node3D = pivot.find_child("*blades*", true, false)
	var bell: Node3D = pivot.find_child("*bell*", true, false)
	_check("a broken prop's blades leave the model and its motor bell stays", visual.rotor_broken(1) and pivot.visible
		and blades != null and not blades.visible and bell != null and bell.visible and not visual.rotor_broken(0))
	var body := PackedFloat64Array([0.0, 0.0, -1.0, 0.0, 0.0, 0.0, 1.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0])
	visual.pose(body, PackedFloat64Array([900.0, 900.0, 900.0, 900.0]), 0.004)
	var stubs := pivot.find_child("BladeStubs", true, false) as MeshInstance3D
	_check("the broken rotor keeps only short painted roots while spinning", stubs != null and stubs.visible
		and bell.visible and not blades.visible and stubs.get_aabb().get_longest_axis_size() < 0.06)
	var chip: Dictionary = visual.rotors[2].get("chip", {})
	_check("a badly chipped prop keeps two long blades and one cut tip", not chip.is_empty()
		and chip.blade.mesh == chip.clipped and chip.clipped.get_aabb() != chip.stock.get_aabb())
	var damaged: Basis = (visual.rotors[2].pivot as Node3D).transform.basis
	var intact: Basis = (visual.rotors[0].pivot as Node3D).transform.basis
	var tilt_damaged := absf(damaged.z.normalized().dot((visual.rotors[2].base as Basis).z.normalized()) - 1.0)
	var tilt_intact := absf(intact.z.normalized().dot((visual.rotors[0].base as Basis).z.normalized()) - 1.0)
	_check("a damaged prop's disc wobbles; an intact one does not", tilt_damaged > tilt_intact and tilt_intact < 1.0e-9,
		str(tilt_damaged) + " vs " + str(tilt_intact))
	visual.set_rotor_health(PackedFloat64Array([1.0, 1.0, 1.0, 1.0]))
	_check("restored health brings the blades back", not visual.rotor_broken(1) and pivot.visible and blades.visible
		and stubs != null and not stubs.visible and not chip.is_empty() and chip.blade.mesh == chip.stock)
	var fixture := Visual.new()
	if fixture.build(activity.session.data, "res://assets/multirotors/missing-preview.glb"):
		root.add_child(fixture.root)
		var shaft: Node3D = fixture.rotors[1].pivot
		fixture.set_rotor_health(health)
		var remnant := shaft.find_child("BladeStubs", false, false) as MeshInstance3D
		_check("procedural rotors leave roots on the broken shaft", fixture.fixture and shaft.visible
			and remnant != null and remnant.visible and not shaft.get_node("Blade0").visible)
		fixture.set_rotor_health(PackedFloat64Array())
		_check("procedural roots hide on repair", remnant != null and not remnant.visible and shaft.get_node("Blade0").visible)
		fixture.set_rotor_health(health)
		_check("a second break reuses the same three procedural roots", remnant != null and remnant.visible
			and shaft.get_child_count() == 6)
		fixture.root.free()
	else:
		_check("procedural rotor visual builds", false, fixture.error)
	_check("the activity owns a crash presentation that follows the world and sound switches", activity.crash_fx != null
		and not activity.crash_fx.enable_effects and not activity.crash_fx.enable_audio
		and activity.crash_fx.effects == null and activity.crash_fx.audio == null)
	activity._on_impact({type = "prop_damage", rotor = 0, health = 0.85, first = true, point_ned = PackedFloat64Array([0.0, 0.0, 0.0])})
	activity._on_impact({type = "prop_damage", rotor = 0, health = 0.72, first = false, point_ned = PackedFloat64Array([0.0, 0.0, 0.0])})
	_check("only the first damage of a prop is announced", "Prop damaged" in activity.hud.message.text and "85" in activity.hud.message.text,
		activity.hud.message.text)
	# Audit: an unresolved crossing of the next gate is announced once; a new attempt starts from its own count.
	activity.hud.flash("")
	activity._notice_unresolved({attempt = 2, unresolved = 3, phase = "RACING"})
	var quiet_start: bool = activity.hud.message.text.is_empty()
	activity._notice_unresolved({attempt = 2, unresolved = 4, phase = "RACING"})
	var told: bool = "Gate not counted" in activity.hud.message.text
	activity.hud.flash("")
	activity._notice_unresolved({attempt = 2, unresolved = 4, phase = "RACING"})
	_check("an unresolved gate crossing is announced once, not at a new attempt's start", quiet_start and told
		and activity.hud.message.text.is_empty())
	var checkpoint: Dictionary = activity.session.checkpoint()
	var worn: PackedFloat64Array = checkpoint.kernel.continuous.duplicate()
	worn[Plant.C_HEALTH] = 0.0
	worn[Plant.C_HEALTH + 1] = 0.0
	checkpoint.kernel.continuous = worn
	_check("damaged prop checkpoint restores", activity.session.restore_checkpoint(checkpoint))
	activity._open_menu("Paused")
	_check("two broken props show a single parts allowance in the actual pause menu",
		activity.hud.menu_reason.text.count("USD 4.00") == 1 and activity.repair_report.known_subtotal_minor == 400)
	_check("a pad reset clears the estimate", activity.restart_on_pad() and activity.repair_report.is_empty()
		and "USD" not in activity.hud.menu_reason.text)
	activity.free()


func _camera() -> void:
	var cam: RefCounted = Cam.new()
	var holder := Node3D.new()
	root.add_child(holder)
	cam.build(holder, 500.0)
	var pose := PackedFloat64Array([0.0, 0.0, -2.0, 0.0, 0.0, 0.0, 1.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0])
	cam.update(pose, PackedFloat64Array([0.05, 0.0, -0.02]), 0.016, Callable())
	var still: Basis = cam.camera.global_transform.basis
	cam.shake(1.0)
	cam.update(pose, PackedFloat64Array([0.05, 0.0, -0.02]), 0.016, Callable())
	var shaken: Basis = cam.camera.global_transform.basis
	_check("an impact jolts the camera", not shaken.is_equal_approx(still))
	for i in 60:
		cam.update(pose, PackedFloat64Array([0.05, 0.0, -0.02]), 0.016, Callable())
	_check("the jolt fades within a second", cam._shake == 0.0 and cam.camera.global_transform.basis.is_equal_approx(still))
	# Audit: the pilot's eye on the field does not shake with the quad's impacts.
	cam.view = Cam.VIEWS.find("pilot")
	cam.update(pose, PackedFloat64Array([0.05, 0.0, -0.02]), 0.016, Callable())
	var pilot_still: Basis = cam.camera.global_transform.basis
	cam.shake(1.0)
	cam.update(pose, PackedFloat64Array([0.05, 0.0, -0.02]), 0.016, Callable())
	_check("the pilot view does not shake", cam._shake == 0.0 and cam.camera.global_transform.basis.is_equal_approx(pilot_still))
	holder.free()
	await _rattle()


## Audit: the damaged-prop rattle stops with the motors (pause, crash menu, stopped rotors).
func _rattle() -> void:
	var activity: Node3D = Activity.new()
	activity.enable_world = false
	activity.enable_audio = true
	activity.departure_managed = true
	activity.race_track = ""
	root.add_child(activity)
	await process_frame
	_check("with sound on, the crash voices are built while loading (no first-touch hitch)", activity.crash_fx.audio != null
		and activity.crash_fx.effects == null)
	var rattle: AudioStreamPlayer3D = activity.get_node_or_null("MotorRattle")
	if rattle == null:
		_check("the activity builds a rattle player with sound on", false)
		activity.free()
		return
	var hover: float = activity._hover_speed
	var flying := {rotor_speed_rad_s = PackedFloat64Array([hover, hover, hover, hover]),
		rotor_health = PackedFloat64Array([0.0, 1.0, 1.0, 1.0])}
	activity.session.resume()
	activity._update_audio(flying, 0.5)
	var playing: bool = not rattle.stream_paused
	activity.session.pause()
	activity._update_audio(flying, 0.5)
	_check("a broken prop rattles in flight and the rattle stops with the motors on pause", playing and rattle.stream_paused)
	activity.free()


## Audit CR-AUD-29: the hard-impact transition settles the inward velocity before the session signals the crash, so
## the presentation must grade the crash by the previous accepted tick. A real session is dropped near the flat ground
## at a prescribed speed; the production activity handler and crash kit receive the real crash signal.
func _crash_severity() -> void:
	var powers := {}
	for down_mps: float in [16.0, 19.0, 28.0]:
		var session: Node = Session.new()
		root.add_child(session)
		var ready: bool = session.prepare({}, {crash_model = "graded", start = "air", altitude_m = 1.0,
			north_offset_m = 0.0, east_offset_m = 0.0, heading_deg = 0.0})
		var activity: Node3D = Activity.new()
		var visual := VisualStandIn.new()
		visual.root.position = Vector3(10, 20, 30)
		var fx: Node3D = Fx.new()
		var audio := CaptureAudio.new()
		activity.session = session
		activity.visual = visual
		activity.crash_fx = fx
		fx.enable_audio = false
		fx.enable_effects = false
		fx.audio = audio
		session.crashed.connect(Callable(activity, "_on_crashed"))
		var settled := -1.0
		var admitted := false
		if ready:
			var pilot := FC.neutral_input(0)
			var frame: Dictionary = session.frame()
			var body: PackedFloat64Array = frame.body.duplicate()
			body[RB.VEL] = 0.0
			body[RB.VEL + 1] = 0.0
			body[RB.VEL + 2] = down_mps
			for i in 3:
				body[RB.RATE + i] = 0.0
			frame.body = body
			var continuous: PackedFloat64Array = frame.continuous.duplicate()
			for rotor in 4:
				continuous[Plant.C_SPEED + rotor] = 0.0
			frame.continuous = continuous
			var prepared: Dictionary = session.sim.prepare_reset_frame(frame, pilot) if session.plant.state_validator(frame, {}) else {}
			admitted = bool(prepared.get("ok", false)) and session.sim.commit_prepared_reset_frame(prepared) and session.resume()
			for _step in 60:
				if not admitted or not session.tick_once(pilot) or not session.crash.is_empty():
					break
			var state: PackedFloat64Array = session.sim.state
			_check("effects originate at the accepted body, independently of interpolation",
				audio.origin.is_equal_approx(Vector3(state[1], -state[2], -state[0])))
			settled = Vector3(state[RB.VEL], state[RB.VEL + 1], state[RB.VEL + 2]).length()
		var repair: Dictionary = activity.repair_report
		_check("an accepted impact yields a partial report independently of effects",
			not repair.is_empty() and repair.terminal and repair.total_minor == null)
		var reports: Array[Dictionary] = audio.reports
		var power: float = float(reports[0].get("severity", -1.0)) if reports.size() == 1 else -1.0
		powers[down_mps] = power
		_check("a %.0f m/s drop into flat ground is one hard-impact report with the drive cut" % down_mps, ready and admitted
			and str(session.crash.get("reason", "")) == "Hard impact" and reports.size() == 1
			and session.sim.modes[FC.MODE_MOTOR] == FC.MOTOR_CRASHED, "%s" % [reports])
		_check("the settled state is gentle, so only the previous accepted tick can carry the impact", settled >= 0.0
			and settled < 0.5 and Vector3(session.sim.previous[RB.VEL], session.sim.previous[RB.VEL + 1],
			session.sim.previous[RB.VEL + 2]).length() > 0.9 * down_mps, "settled %.4f m/s" % settled)
		_check("%.0f m/s crash severity is the pre-impact speed / %.0f, not the settled speed" % [down_mps, Fx.FULL_CRASH_SPEED_MPS],
			power > 0.0 and absf(power - clampf(down_mps / Fx.FULL_CRASH_SPEED_MPS, 0.0, 1.0)) < 0.02, "power %.4f" % power)
		if admitted and not session.crash.is_empty():
			for step in 4: session.tick_once(FC.neutral_input(0))
			_check("the delayed crash menu retains the impact tick", session.sim.tick > session.crash.tick
				and activity.repair_report.get("tick", -1) == session.crash.tick)
		activity.crash_fx = null
		activity.visual = null
		activity.session = null
		fx.audio = null
		(visual.root as Node).free()
		session.free()
		activity.free()
		fx.free()
		audio.free()
	_check("a faster impact reads clearly stronger than a slower one (16 vs 28 m/s)",
		float(powers.get(28.0, -1.0)) > float(powers.get(16.0, 2.0)) + 0.15, str(powers))
	_check("a 28 m/s impact is at least as strong as 19 m/s and saturates at the top of the ladder",
		float(powers.get(28.0, -1.0)) >= float(powers.get(19.0, 2.0)) and float(powers.get(28.0, -1.0)) <= 1.0 and float(powers.get(28.0, -1.0)) > 0.9,
		str(powers))
