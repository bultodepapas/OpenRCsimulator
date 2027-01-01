extends SceneTree

const Transport := preload("res://vehicles/ground/surface_transport.gd")
const STEPS := 960
var failures := 0


func check(value: bool, label: String) -> void:
	if not value:
		failures += 1
		if failures <= 10:
			printerr("FAILED: ", label)


func _step_and_compare(candidate: Transport, native: Object) -> bool:
	# Compare every channel, including material retained by a different station.
	var before := candidate.stocks.duplicate()
	candidate.native = null
	if not candidate.step():
		return false
	if native == null:
		return true
	var expected := candidate.stocks
	candidate.stocks = before
	candidate.native = native
	if not candidate.step():
		return false
	for i in expected.size():
		if not absf(expected[i] - candidate.stocks[i]) < 1.0e-12:
			return false
	return true


func _station_fixture(model := {}, shell := true) -> Transport:
	var observer := Transport.new(model, shell)
	for i in 4:
		observer.set_wheel(i, 0.1, 0, 0, 0, 0, 0, 0, 0, 0)
	return observer


func _receivers(native: Object) -> void:
	var covered := _station_fixture()
	var bare := _station_fixture({}, false)
	for observer: Transport in [covered, bare]:
		observer.stocks[Transport.TREAD] = 0.8
		observer.set_wheel(0, 0.1, 50, 0, 0, 0, 0, 0, 0, 0)
		check(_step_and_compare(observer, native), "receiver parity")
	check(bare.stocks[Transport.PANEL] > 0 and bare.stocks[Transport.PANEL] < covered.stocks[Transport.PANEL]
		and bare.stocks[Transport.THROWN] > covered.stocks[Transport.THROWN], "bare frame intercepts less spray")
	var normal := _station_fixture()
	var zero := _station_fixture()
	zero.configure({"gravity_m_per_s2": 0.0}, true)
	for observer: Transport in [normal, zero]:
		observer.stocks[Transport.TREAD] = 0.8
		observer.set_wheel(0, 0.1, 7, 0, 0, 0, 0, 0, 0, 0)
		check(_step_and_compare(observer, native), "gravity parity")
	check(normal.stocks[0] == 0.8 and zero.stocks[0] < 0.8, "gravity changes the fling threshold")
	var saved := zero.stocks.duplicate()
	zero.configure({"gravity_m_per_s2": -1.0}, true)
	check(not zero.step() and zero.stocks == saved, "invalid gravity rejected without changes")


func _belt(native: Object) -> void:
	var belt := _station_fixture({"track_steer_fraction": 1.0})
	var rear := 2 * Transport.STRIDE
	belt.stocks[rear + Transport.POCKET] = 0.2
	belt.set_wheel(2, 0.1, 0, 3, 1, 1, 0.6, 0.8, 0.2, 0)
	check(_step_and_compare(belt, native), "belt parity")
	var s := belt.stocks
	for k: int in [Transport.TREAD, Transport.FILM, Transport.FINE_DUST]:
		check(s[k] > 0.0 and s[k] == s[rear + k] and s[Transport.STRIDE + k] == 0.0, "shared left belt only")
	check(s[Transport.POCKET] == 0.0 and s[rear + Transport.POCKET] > 0.0, "stationary pocket stays local")
	var balance := 0.2
	for b: int in [0, rear]:
		balance += s[b + Transport.PICKUP] - s[b] - s[b + Transport.POCKET] - s[b + Transport.PANEL] \
			- s[b + Transport.WIPED] - s[b + Transport.THROWN] - s[b + Transport.RINSED]
	check(absf(balance) < 1.0e-12, "sharing tread cannot duplicate solids")


func _short_wash(native: Object) -> void:
	# Same speed, spin and immersion as the Bisonte capture. These limits
	# describe the visual response and still need physical calibration.
	var observer := _station_fixture()
	observer.stocks[Transport.TREAD] = 0.65
	observer.stocks[Transport.POCKET] = 0.48
	observer.stocks[Transport.PANEL] = 0.22
	observer.stocks[Transport.FILM] = 0.52
	observer.set_wheel(0, 0.1, 50, 3, 2, 1, 0, 0, 0.72, 0)
	var start := observer.stocks.duplicate()
	for tick in 60:
		check(_step_and_compare(observer, native), "short rinse parity")
	var tread := observer.stocks[Transport.TREAD] / start[Transport.TREAD]
	var exposed := observer.stocks[Transport.PANEL] / start[Transport.PANEL]
	var sheltered := observer.stocks[Transport.POCKET] / start[Transport.POCKET]
	check(tread > 0.15 and tread < exposed and exposed < sheltered and sheltered < 1.0,
		"quarter-second rinse leaves a gradient of visible residue")
	observer.set_wheel(0, 0.1, 50, 3, 2, 1, 0, 0, 1, 1)
	check(_step_and_compare(observer, native) and observer.stocks[Transport.THROWN] == 0.0
		and observer.stocks[Transport.WIPED] == 0.0 and observer.stocks[Transport.SHED] > 0.0
		and observer.stocks[Transport.RINSED] >= observer.stocks[Transport.SHED],
		"underwater compression routes the shed lump into water only")


func _initialize() -> void:
	var trace: FileAccess
	var path := OS.get_environment("RCV_TRANSPORT_TRACE")
	if not path.is_empty():
		trace = FileAccess.open(path, FileAccess.READ)
		if trace == null or trace.get_length() != STEPS * 4 * Transport.STRIDE * 8:
			printerr("Invalid C++ surface transport trace")
			quit(1)
			return
	var observer := Transport.new()
	var reference := Transport.new()
	reference.native = null
	var before := 0.0
	var after := 0.0
	for tick in STEPS:
		var wading := tick >= 480
		for i in 4:
			observer.set_wheel(i, 0.1, 47.0 if i != 1 else -47.0, 3, 1.7,
				0 if i == 2 else 1, 1 if i != 3 and tick < 240 else 0, 0.88 if i == 3 else 0,
				0.7 if wading else 0, 1 if tick > 225 else 0)
		reference.samples = observer.samples
		check(observer.step() and reference.step(), "accepted input")
		var s := observer.stocks
		for j in s.size():
			if trace != null:
				check(absf(trace.get_double() - s[j]) < 1.0e-12, "standalone C++ agreement")
			check(absf(reference.stocks[j] - s[j]) < 1.0e-12, "reference agreement")
		check(s[0] == s[Transport.STRIDE] and s[2 * Transport.STRIDE] == 0 and s[3 * Transport.STRIDE] == 0, "reverse symmetry and no cross-talk")
		check(s[Transport.REVERSE_PANEL] == 0 and s[Transport.STRIDE + Transport.REVERSE_PANEL] == s[Transport.STRIDE + Transport.PANEL], "directional deposits")
		after = s[0] + s[1] + s[2]
		check(absf(before + s[7] - after - s[4] - s[5] - s[6]) < 1.0e-12, "mass balance")
		before = after
		if tick == 220:
			check(s[0] > 0.4 and s[1] > 0.1 and s[2] > 0.1, "tread, pocket and shell fill")
		if tick == 270:
			check(s[4] > 0 and s[0] < 0.6, "wipe after leaving mud")
		if tick == 320:
			var fourth := 3 * Transport.STRIDE
			check(s[fourth + Transport.FINE_DUST] > 0 and s[fourth + Transport.THROWN] == 0, "dust cannot eject mud")
		if tick == 480:
			check(s[2] > 0.01 and s[6] > 0, "gradual wash")
	check(observer.stocks[1] > observer.stocks[2] and after < 0.2, "sheltered mud washes last")
	var saved := observer.stocks.duplicate()
	observer.samples[30] = NAN
	check(not observer.step() and saved == observer.stocks, "atomic refusal")
	_receivers(observer.native)
	_belt(observer.native)
	_short_wash(observer.native)
	if OS.get_environment("RCV_TRANSPORT_REQUIRE_NATIVE") == "1" or "--require-native" in OS.get_cmdline_user_args():
		check(observer.native_steps == STEPS, "required 960 v2 native calls")
	print("RCV-33 transport failures=", failures, " native steps=", observer.native_steps, " standalone trace=", trace != null)
	quit(0 if failures == 0 else 1)
