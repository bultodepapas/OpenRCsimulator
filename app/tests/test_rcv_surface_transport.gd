extends SceneTree

const Transport := preload("res://vehicles/ground/surface_transport.gd")
var failures := 0

func check(value: bool, label: String) -> void:
	if not value:
		failures += 1
		printerr("FAILED: ", label)

func _initialize() -> void:
	var trace: FileAccess
	var path := OS.get_environment("RCV_TRANSPORT_TRACE")
	if not path.is_empty():
		trace = FileAccess.open(path, FileAccess.READ)
		if trace == null or trace.get_length() != 960 * 4 * Transport.STRIDE * 8:
			printerr("Invalid C++ surface transport trace")
			quit(1)
			return
	var observer := Transport.new()
	var reference := Transport.new()
	reference.native = null
	var before := 0.0
	var after := 0.0
	for tick in 960:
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
	print("RCV-33 transport failures=", failures, " native steps=", observer.native_steps, " standalone trace=", trace != null)
	quit(0 if failures == 0 else 1)
