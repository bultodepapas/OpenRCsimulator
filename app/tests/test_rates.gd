# D6e: dual rates and expo as stick shaping (input layer, never aerodynamic data). Checks the expo curve, the
# profile loaded from the aircraft data, and the session: "full" (the default of every FlightSession, so scripted
# maneuvers and goldens are untouched) flies the maximum throws; "normal" shapes the keyboard sticks by the manual's
# travel fractions and expo, adds the trims in maximum-throw units afterwards, and aircraft without controls.rates
# (the Twin Porter's file with the key removed) are unaffected under either name. The Stik flies the Durafly Ugly Stik V2
# low/high ratios (D6e-S); the Lumber its own manual's low/high throws as hinge angles (FWU-32); the Extra 300 EP and the
# Twin Porter, which have no manual, derived fractions (FWU-32, 2026-12-17).
# Run: godot --headless --path . --script res://tests/test_rates.gd
extends SceneTree

const Commands := preload("res://input/commands.gd")
const Profile := preload("res://input/controller_profile.gd")
const AD := preload("res://physics/aircraft_data.gd")
const FlightSession := preload("res://sim/flight_session.gd")
const Catalog := preload("res://app_state/aircraft_catalog.gd")
const FlightLog := preload("res://sim/flight_log.gd")
const Reader := preload("res://tools/flight_log_cli.gd")
const WheelProfiles := preload("res://physics/wheel_profiles.gd")

## Every catalog airplane declares controls.rates since FWU-32 (2026-12-17); the control is this airplane's own file with
## the key removed (_without_rates).
const NO_RATES_ID := "guaro3d-twin-porter"

var _failures := 0
var _count := 0


func _check(label: String, ok: bool, detail := "") -> void:
	_count += 1
	print(("ok   " if ok else "FAIL ") + label + ("" if detail.is_empty() else "  " + detail))
	if not ok:
		_failures += 1


func _initialize() -> void:
	# Expo: ends kept, centre softened, odd and monotonic.
	_check("expo keeps the ends", Commands.expo(1.0, 0.4) == 1.0 and Commands.expo(-1.0, 0.4) == -1.0 and Commands.expo(0.0, 0.4) == 0.0)
	_check("expo 0.4 takes a half stick to %.3f ((1 − 0.4)·0.5 + 0.4·0.125 = 0.35)" % Commands.expo(0.5, 0.4), absf(Commands.expo(0.5, 0.4) - 0.35) < 1e-12)
	_check("expo is odd", Commands.expo(-0.3, 0.6) == -Commands.expo(0.3, 0.6))
	var monotonic := true
	var last := -1.0
	for i in range(1, 201):
		var y := Commands.expo(-1.0 + i / 100.0, 0.9)
		monotonic = monotonic and y > last
		last = y
	_check("expo 0.9 is strictly increasing", monotonic)
	_check("no expo is the identity", Commands.expo(0.37, 0.0) == 0.37)
	var profile := { aileron = 0.5, elevator = 0.5, rudder = 0.8, aileron_expo = 0.2, elevator_expo = 0.4, rudder_expo = 0.6 }
	var shaped := Commands.shape_sticks({ roll = 1.0, pitch = -1.0, yaw = 0.5, throttle = 0.7 }, profile)
	_check("full sticks reach the travel fractions; throttle untouched", shaped.roll == 0.5 and shaped.pitch == -0.5 and absf(shaped.yaw - Commands.expo(0.5, 0.6) * 0.8) < 1e-12 and shaped.throttle == 0.7)
	var travel_only := Commands.shape_sticks({ roll = 0.5, pitch = 0.5, yaw = 0.5, throttle = 0.0 }, profile, false)
	_check("without expo only the travel applies", travel_only.roll == 0.25 and travel_only.pitch == 0.25 and travel_only.yaw == 0.4)

	# Data: the generated aircraft declare the manuals' normal rates; the Stik borrows an Ugly Stik manual's ratios.
	var avanti: Dictionary = AD.load_file(Catalog.entry("sebart-avanti-s-a200-p100rx").data)
	_check("Vantage Jet data loads with controls.rates.normal", avanti.ok and avanti.model.controls.has("rates"), str(avanti.get("errors", [])))
	if avanti.ok and avanti.model.controls.has("rates"):
		var n: Dictionary = avanti.model.controls.rates.normal
		_check("Vantage Jet normal mode: elevator 50 % travel, 40 % expo (manual p. 4)", n.elevator == 0.5 and n.elevator_expo == 0.4, str(n))
	for id in ["gp-extra-300s-60", "p51d-mustang-120"]:
		var data: Dictionary = AD.load_file(Catalog.entry(id).data)
		_check("%s declares controls.rates.normal with travel below 1" % id, data.ok and data.model.controls.has("rates")
			and data.model.controls.rates.normal.elevator < 1.0, str(data.get("errors", [])))
	var stik: Dictionary = AD.load_file(Catalog.entry(Catalog.DEFAULT_ID).data)
	_check("Stik declares controls.rates.normal", stik.ok and stik.model.controls.has("rates"), str(stik.get("errors", [])))
	if stik.ok and stik.model.controls.has("rates"):
		var s: Dictionary = stik.model.controls.rates.normal
		# Durafly Ugly Stik V2 manual p.8: low/high elevator 10/20 mm, aileron 10/18 mm, rudder 12/18 mm.
		_check("Stik normal rates are the Durafly low/high ratios (elevator 0.50, aileron 0.556, rudder 0.667)",
			s.elevator == 0.5 and absf(s.aileron - 10.0 / 18.0) < 1e-4 and absf(s.rudder - 12.0 / 18.0) < 1e-4, str(s))
		var thr: Dictionary = stik.model.controls.throw_rad
		_check("Stik full keyboard pull on normal rates is %.1f° of elevator (half the 20° maximum)" % rad_to_deg(thr.elevator * s.elevator),
			absf(rad_to_deg(thr.elevator * s.elevator) - 10.0) < 1e-9)
	# The glow variants fly the same airframe and inherit the profile through their generator (NITRO-05 re-recorded).
	for id in ["stik-glow-55ax-2t", "stik-glow-fs64v-4t", "stik-glow-61fx-2t"]:
		var glow: Dictionary = AD.load_file(Catalog.entry(id).data)
		_check("%s inherits the Stik's rates" % id, glow.ok and glow.model.controls.has("rates")
			and stik.ok and glow.model.controls.rates.normal == stik.model.controls.rates.normal)
	# FWU-32: EFL105250B manual p.14 low/high 25/33, 15/20, 20/30 mm, each as 2 asin(d/2r) at its measured hinge radius
	# (25.946/34.475°, 13.396/17.893°, 12.214/18.364°); no expo is stated, so 0.
	var timber: Dictionary = AD.load_file(Catalog.entry("turbo-lumber-evolution").data)
	var tr: Dictionary = timber.model.controls.get("rates", {}).get("normal", {}) if timber.ok else {}
	_check("Lumber normal rates are its manual's low/high hinge-angle ratios (0.753, 0.749, 0.665) with no expo",
		not tr.is_empty() and absf(tr.aileron - 25.946 / 34.475) < 1e-4 and absf(tr.elevator - 13.396 / 17.893) < 1e-4
		and absf(tr.rudder - 12.214 / 18.364) < 1e-4 and tr.aileron_expo == 0.0 and tr.elevator_expo == 0.0 and tr.rudder_expo == 0.0, str(tr))
	# FWU-32 (docs/research/fixed-wing-unification/FWU-31-34-extra-ep-lineage.md): no manual, so each airplane's Normal
	# travel carries a manual low rate's linear response (roll helix, static alpha, sideslip) through its own oracle.
	var extra: Dictionary = AD.load_file(Catalog.entry("extra-300-electric").data)
	var er: Dictionary = extra.model.controls.get("rates", {}).get("normal", {}) if extra.ok else {}
	_check("Extra 300 EP normal rates carry the Extra 300S manual low rate (0.207, 0.278, 0.419) with no expo",
		not er.is_empty() and absf(er.aileron - 0.20653) < 1e-3 and absf(er.elevator - 0.2783) < 1e-3
		and absf(er.rudder - 0.4190) < 1e-3 and er.aileron_expo == 0.0 and er.elevator_expo == 0.0 and er.rudder_expo == 0.0, str(er))
	var porter: Dictionary = AD.load_file(Catalog.entry(NO_RATES_ID).data)
	var pr: Dictionary = porter.model.controls.get("rates", {}).get("normal", {}) if porter.ok else {}
	_check("Twin Porter normal rates carry the Lumber's manual low rate (1.000, 0.400, 0.469) with no expo",
		not pr.is_empty() and absf(pr.aileron - 1.0) < 1e-3 and absf(pr.elevator - 0.4002) < 1e-3
		and absf(pr.rudder - 0.4686) < 1e-3 and pr.aileron_expo == 0.0 and pr.elevator_expo == 0.0 and pr.rudder_expo == 0.0, str(pr))
	var bare_data := _without_rates()
	_check("the control copy loads without rates", bare_data.ok and not bare_data.model.controls.has("rates"), str(bare_data.get("errors", [])))
	# Loader rejects an incomplete profile.
	var raw: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(Catalog.entry("sebart-avanti-s-a200-p100rx").data))
	raw.controls.rates.normal.erase("rudder_expo")
	_check("an incomplete rates profile is an error", not AD.validate_and_derive(raw).ok)
	raw = JSON.parse_string(FileAccess.get_file_as_string(Catalog.entry("sebart-avanti-s-a200-p100rx").data))
	raw.controls.rates.normal.elevator.value = 1.5
	_check("a travel fraction above 1 is an error", not AD.validate_and_derive(raw).ok)

	# Session: default "full" leaves the former behaviour; "normal" shapes the keyboard sticks; trims add afterwards.
	var session := FlightSession.new()
	session.setup(Catalog.entry("sebart-avanti-s-a200-p100rx").data, "sebart-avanti-s-a200-p100rx")
	root.add_child(session)
	session.input_enabled = false
	_check("a new session flies the full profile", session.rate_profile == "full" and not session.rates_active())
	session.commands = { roll = 0.0, pitch = 1.0, yaw = 0.0, throttle = session.start.throttle }
	var full: Dictionary = session.flown_commands()
	_check("full: a full pull is the trim plus one (clamped)", full.pitch == clampf(1.0 + session.trims.pitch, -1.0, 1.0), str(full))
	session.rate_profile = "normal"
	_check("normal: active on the keyboard with the Vantage Jet's profile", session.rates_active())
	var normal: Dictionary = session.flown_commands()
	_check("normal: a full pull is half the throw plus the trim", absf(normal.pitch - clampf(0.5 + session.trims.pitch, -1.0, 1.0)) < 1e-12, str(normal))
	session.commands = { roll = 0.0, pitch = 0.5, yaw = 0.0, throttle = session.start.throttle }
	var half: Dictionary = session.flown_commands()
	_check("normal: half stick goes through 40 %% expo then 50 %% travel = %.4f plus the trim" % (Commands.expo(0.5, 0.4) * 0.5),
		absf(half.pitch - clampf(Commands.expo(0.5, 0.4) * 0.5 + session.trims.pitch, -1.0, 1.0)) < 1e-12)
	session.commands = { roll = 0.0, pitch = 0.0, yaw = 0.0, throttle = session.start.throttle }
	_check("normal: hands off is the trim alone (the start stays trimmed)", session.flown_commands().pitch == clampf(session.trims.pitch, -1.0, 1.0))
	var stik_session := FlightSession.new()
	stik_session.setup()
	root.add_child(stik_session)
	stik_session.input_enabled = false
	stik_session.rate_profile = "normal"
	stik_session.commands = { roll = 1.0, pitch = 1.0, yaw = 1.0, throttle = stik_session.start.throttle }
	var stik_flown: Dictionary = stik_session.flown_commands()
	_check("Stik under 'normal': a full pull is half the throw plus the trim", stik_session.rates_active()
		and absf(stik_flown.pitch - clampf(0.5 + stik_session.trims.pitch, -1.0, 1.0)) < 1e-12, str(stik_flown))
	var bare_session := FlightSession.new()
	bare_session.setup(Catalog.entry(NO_RATES_ID).data, "", bare_data) # an in-memory copy has no file identity
	root.add_child(bare_session)
	bare_session.input_enabled = false
	bare_session.rate_profile = "normal"
	if not bare_session.is_flyable():
		_check("Twin Porter without rates under 'normal': no profile, so the maximum throws", false, "Twin Porter data does not load")
	else:
		bare_session.commands = { roll = 1.0, pitch = 1.0, yaw = 1.0, throttle = bare_session.start.throttle }
		_check("Twin Porter without rates under 'normal': no profile, so the maximum throws", not bare_session.rates_active()
			and bare_session.flown_commands().pitch == clampf(1.0 + bare_session.trims.pitch, -1.0, 1.0))
	_lumber_normal()
	for id in ["extra-300-electric", NO_RATES_ID, "turbo-lumber-evolution", "f4u-corsair-250"]:
		for supply: String in Catalog.BATTERY_MODES:
			if Catalog.has_battery_mode(id, supply):
				_installed_rates(id, supply)
	_sport(session, stik_session, bare_session)
	_check("no rates to select on the Twin Porter without rates", not bare_session.select_rate_profile("sport"))
	_check("unknown profile refused", not stik_session.select_rate_profile("other"))
	_check("Stik can fly Full via the same selector", stik_session.select_rate_profile("full")
		and stik_session.select_rate_profile("normal") and stik_session.toggle_rate_profile()
		and stik_session.toggle_rate_profile() and stik_session.effective_rate_profile() == "full")
	stik_session.external_driver_enabled = true
	_check("external commands own shaping", not stik_session.select_rate_profile("sport"))
	stik_session.external_driver_enabled = false
	_rate_switch(session, bare_session)
	_rate_switch(session, bare_session, "sport")
	_rate_switch(session, bare_session, "sport", "joystick")
	print("%d checks, %d failed" % [_count, _failures])
	quit(1 if _failures > 0 else 0)


## The Twin Porter's own data with controls.rates removed, validated and wheel-profiled as AircraftData.load_file does.
func _without_rates() -> Dictionary:
	var raw: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(Catalog.entry(NO_RATES_ID).data))
	raw.controls.erase("rates")
	var data: Dictionary = AD.validate_and_derive(raw)
	if data.ok:
		var applied: Dictionary = WheelProfiles.apply_to_model(data.model)
		data.ok = applied.ok
		data.model = applied.get("model", {})
	return data


## FWU-32: under "normal" the Lumber's full keyboard deflection gives its manual's low-rate travel; "full" (scripted
## inputs, the default) keeps the maximum throws.
func _lumber_normal() -> void:
	var lumber := FlightSession.new()
	lumber.setup(Catalog.entry("turbo-lumber-evolution").data, "turbo-lumber-evolution")
	root.add_child(lumber)
	lumber.input_enabled = false
	if not lumber.is_flyable():
		_check("Lumber session is flyable", false)
		lumber.free()
		return
	var r: Dictionary = lumber.aircraft.model.controls.rates.normal
	lumber.commands = { roll = 1.0, pitch = 1.0, yaw = 1.0, throttle = lumber.start.throttle }
	var full: Dictionary = lumber.flown_commands()
	_check("Lumber under 'full': a full stick is the maximum throw plus the trim", not lumber.rates_active()
		and full.roll == clampf(1.0 + lumber.trims.roll, -1.0, 1.0) and full.pitch == clampf(1.0 + lumber.trims.pitch, -1.0, 1.0), str(full))
	lumber.rate_profile = "normal"
	var low: Dictionary = lumber.flown_commands()
	_check("Lumber under 'normal': full stick is the low-rate travel per axis plus the trim", lumber.rates_active()
		and absf(low.roll - clampf(r.aileron + lumber.trims.roll, -1.0, 1.0)) < 1e-12
		and absf(low.pitch - clampf(r.elevator + lumber.trims.pitch, -1.0, 1.0)) < 1e-12
		and absf(low.yaw - clampf(r.rudder + lumber.trims.yaw, -1.0, 1.0)) < 1e-12, str(low))
	lumber.commands = { roll = 0.5, pitch = -0.5, yaw = 0.0, throttle = lumber.start.throttle }
	_check("Lumber under 'normal': half stick is linear (no expo) at the low-rate scale", absf(float(lumber.flown_commands().roll)
		- clampf(0.5 * r.aileron + lumber.trims.roll, -1.0, 1.0)) < 1e-12)
	lumber.free()


## FWU-32. Pass a calibrated, off-centre joystick through the flight input
## boundary, then follow the actual servo at both rate settings.
func _installed_rates(id: String, supply: String) -> void:
	var label := id + " " + supply
	var flight := FlightSession.new()
	flight.input_enabled = true
	flight.setup(Catalog.data_for(id, supply), id)
	if not flight.is_flyable():
		_check(label + " trims", false)
		flight.free()
		return
	var profile := Profile.defaults("joystick", "radio_custom")
	profile.roll.min = -0.9
	profile.roll.center = 0.1
	profile.roll.max = 0.7
	var axes := PackedFloat64Array([0.1, 0, -1, 0, 0, 0, 0, 0, 0, 0])
	flight.read_axis = func(_device: int, axis: int) -> float: return axes[axis]
	flight.read_button = func(_device: int, _button: int) -> bool: return false
	flight.radio.connect_device(7, {name = "Synthetic joystick", known = false}, profile)
	flight.radio.on_motion(7, 2, -1.0)
	flight._physics_process(flight.sim.dt())
	_check(label + " arms at low throttle", flight.radio.armed, flight.radio.profile_error)
	axes[2] = 2.0 * flight.start.throttle - 1.0
	var rates: Dictionary = flight.aircraft.model.controls.rates.normal
	for sign_value: float in [-1., 1.]:
		axes[0] = -0.4 if sign_value < 0.0 else 0.4
		axes[1] = 0.25 * sign_value
		axes[3] = 0.75 * sign_value
		var sticks := [0.5 * sign_value, -0.25 * sign_value, 0.75 * sign_value]
		for axis in 4:
			flight.radio.on_motion(7, axis, axes[axis])
		for setting: String in ["normal", "full"]:
			_check(label + " select " + setting, flight.select_rate_profile(setting))
			var before: int = flight.sim.tick
			var previous := flight.surfaces()
			for tick in 24:
				flight._physics_process(flight.sim.dt())
				flight.sim.step()
			_check(label + " accepted ticks", flight.sim.tick == before + 24 and flight.sim.fault_reason.is_empty())
			for axis in 3:
				var control: String = ["aileron", "elevator", "rudder"][axis]
				var command: String = ["roll", "pitch", "yaw"][axis]
				var stick: float = sticks[axis]
				var travel := stick
				if setting == "normal":
					var expo: float = rates[control + "_expo"]
					travel = rates[control] * ((1. - expo)*stick + expo*stick*stick*stick)
				var target := clampf(flight.trims[command] + travel, -1., 1.)
				_check(label + " " + setting + " " + control, absf(flight.sim.inputs[axis] - target) < 1.e-12,
					str([flight.sim.inputs[axis], target, flight.commands[command], flight.rate_profile]))
				# Equal normal and full travels leave the servo at its target, so there is nothing left to close.
				var gap := absf(flight.surfaces()[command] - target)
				_check(label + " tracks " + command, gap < absf(previous[command] - target) or gap < 1.e-9, str(gap))
			if id == "f4u-corsair-250":
				var a := flight.surface_angles_deg()
				var up: float = maxf(a.aileron_right, a.aileron_left)
				var down: float = -minf(a.aileron_right, a.aileron_left)
				var t := flight.throws_deg()
				_check(label + " differential at the servo", up > down and down > 0.
					and absf(down*t.aileron - up*t.aileron_down) < 1.e-9)
	flight.free()


func _sport(avanti: Node, stik: Node, bare: Node) -> void:
	for flight in [avanti, stik]:
		flight.commands = {roll = 1.0, pitch = 0.6, yaw = -0.4, throttle = 0.5}
		flight.rate_profile = "normal"
		var low: Dictionary = flight.flown_commands()
		flight.rate_profile = "sport"
		var high: Dictionary = flight.flown_commands()
		_check("sport: full roll, same normal pitch/yaw and throttle", high.roll == clampf(1.0 + flight.trims.roll, -1.0, 1.0)
			and high.pitch == low.pitch and high.yaw == low.yaw and high.throttle == low.throttle)
		flight.commands.roll = 0.4
		var expected := Commands.expo(0.4, flight.aircraft.model.controls.rates.normal.aileron_expo)
		_check("sport keeps keyboard roll expo and adds trim afterwards", absf(float(flight.flown_commands().roll) - clampf(expected + flight.trims.roll, -1.0, 1.0)) < 1e-12)
		_check("sport labels its effective profile", flight.effective_rate_profile() == "sport" and flight.rate_profile_label() == "Rates: sport")
		flight.radio.connected = true
		flight.radio.profile = {kind = "gamepad"}
		var mid_roll: float = 0.5 * (1.0 + flight.aircraft.model.controls.rates.normal.aileron)
		_check("medium gamepad travel without a second expo", absf(float(flight.flown_commands().roll) - clampf(0.4 * mid_roll + flight.trims.roll, -1.0, 1.0)) < 1e-12)
		flight.radio.profile = {kind = "radio"}
		_check("sport never changes transmitter rates", not flight.rates_active() and flight.effective_rate_profile() == "full"
			and absf(float(flight.flown_commands().pitch) - clampf(0.6 + flight.trims.pitch, -1.0, 1.0)) < 1e-12
			and not flight.toggle_rate_profile())
		flight.radio.connected = false
		_check("sport switches to full", flight.toggle_rate_profile() and flight.rate_profile == "full")
		_check("full wraps to normal", flight.toggle_rate_profile() and flight.rate_profile == "normal")
	bare.rate_profile = "sport"
	_check("no profile means full travel and no dual-rate switch", bare.effective_rate_profile() == "full" and not bare.toggle_rate_profile())


## D6e-R2: the in-flight rate switch. It toggles only where a profile exists, reports the effective state, and a
## flight log that crosses a switch records it as an event and still replays exactly (inputs are post-rates).
func _rate_switch(avanti: Node, bare: Node, high_profile := "full", device_kind := "keyboard") -> void:
	var seen: Array = []
	avanti.rate_profile_changed.connect(func(active: bool) -> void: seen.append(active))
	avanti.rate_profile = "full"
	_check("switch: full → normal", avanti.toggle_rate_profile() and avanti.rate_profile == "normal" and avanti.rates_active())
	_check("switch: normal → sport", avanti.toggle_rate_profile() and avanti.rate_profile == "sport")
	_check("switch: sport → full", avanti.toggle_rate_profile() and avanti.rate_profile == "full" and not avanti.rates_active())
	_check("switch reports the effective state each time", seen == [true, true, false], str(seen))
	var bare_profile: String = bare.rate_profile
	_check("switch is refused without controls.rates and leaves the profile", not bare.toggle_rate_profile()
		and bare.rate_profile == bare_profile)

	var flight := FlightSession.new()
	flight.input_enabled = false
	flight.setup()
	if not flight.is_flyable():
		_check("switch log: Stik is flyable", false)
		flight.free()
		return
	var directory := ProjectSettings.globalize_path("res://../tmp/rate-switch-%d" % Time.get_ticks_usec())
	DirAccess.make_dir_recursive_absolute(directory)
	var path := directory.path_join("switch.orfl")
	flight.rate_profile = high_profile
	if device_kind == "joystick":
		var profile := preload("res://input/controller_profile.gd").defaults("joystick", "radio_custom")
		flight.radio.connect_device(7, {"name": "Recorded joystick", "known": false}, profile)
	var logger := FlightLog.new(flight)
	_check("switch log starts", logger.start(path) == OK)
	var first_tick: int = flight.sim.tick
	flight.commands = { roll = 0.3, pitch = 0.6, yaw = 0.0, throttle = flight.start.throttle }
	var pitch_before := 0.0
	var pitch_after := 0.0
	var roll_before := 0.0
	var roll_after := 0.0
	for tick in 120:
		if tick == 40:
			_check("normal accepted mid-flight", flight.select_rate_profile("normal") and flight.rates_active())
		if tick == 80:
			if high_profile == "sport":
				_check("sport switch restores the high position", flight.toggle_rate_profile() and flight.rate_profile == "sport")
			else:
				flight.sim.set_paused(true)
				_check("select Full in Pause", flight.select_rate_profile("full") and flight.select_rate_profile("full"))
				flight.sim.set_paused(false)
		flight.sim.inputs = flight._inputs() # the session's own sampling of the shaped sticks
		if tick == 39:
			pitch_before = flight.sim.inputs[1]
			roll_before = flight.sim.inputs[0]
		if tick == 40:
			pitch_after = flight.sim.inputs[1]
			roll_after = flight.sim.inputs[0]
		flight.sim.step()
	_check("the same stick flies %.4f before and %.4f after the switch" % [pitch_before, pitch_after],
		(pitch_after == pitch_before and roll_after < roll_before) if high_profile == "sport" else pitch_after < pitch_before - 0.1)
	_check("switch log stops", logger.stop() == OK)
	print("Rate recording (%s / %s): %s" % [device_kind, high_profile, path])
	var read: Dictionary = Reader.inspect(path)
	_check("switch log is complete", read.ok and read.get("complete", false))
	if not read.ok:
		flight.free()
		return
	_check("header records the starting rates", read.header.get("rates", "") == high_profile)
	var events: Array = read.events.filter(func(event: Dictionary) -> bool: return event.kind == "rates")
	_check("the switch is logged with its actual profile at its tick", events.size() == 2 and events[0].detail == "normal"
		and int(events[0].tick) == first_tick + 40, str(events))
	_check("one return event at the original tick", events.size() == 2 and events[1].detail == high_profile
		and int(events[1].tick) == first_tick + 80, str(events))
	var replay: Dictionary = Reader.prepare_replay(read.header)
	_check("switch log replay prepares", replay.ok)
	if replay.ok:
		var stream := FileAccess.open(path, FileAccess.READ)
		stream.seek(8)
		FlightLog.read_packet(stream)
		var observer := FlightLog.new(replay.flight)
		var first := true
		var mismatches := 0
		var rows := 0
		while stream.get_position() < stream.get_length():
			var block: Dictionary = FlightLog.read_packet(stream).value
			if block.kind == "footer": break
			for row: Dictionary in block.rows:
				if first:
					first = false
					continue
				for key in row.intervention: replay.flight.sim.set(key, row.intervention[key].duplicate())
				replay.flight.sim.inputs = row.inputs.duplicate()
				replay.flight.sim.step()
				rows += 1
				if not Reader.disagreement(row, observer._sample({})).is_empty(): mismatches += 1
		stream.close()
		_check("replay across the switch is exact (%d ticks, %d mismatches)" % [rows, mismatches], rows == 120 and mismatches == 0)
		replay.flight.free()
	flight.free()
