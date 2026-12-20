extends SceneTree
## UI-39-S2: the device decides how many built Home models stay, memory pressure returns Home to the
## base limit, eviction follows recency and the model on show is never released.

const Capacity := preload("res://ui/home_preview_capacity.gd")
const GIB := 1024 * 1024 * 1024
const SEQUENCE := ["guaro3d-twin-porter", "moonrunner-x99", "openrc-fpv5-x1", "mt8-bisonte", "rc-blimp-5m",
	"sebart-avanti-s-a200-p100rx"]

var _checks := 0
var _failures := 0
var _pressure := false


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	_tiers()
	_pressure_rules()
	await _eviction()
	Capacity.override = -1
	Capacity.pressure_probe = Callable()
	print("Home preview capacity: %d checks, %d failed" % [_checks, _failures])
	quit(1 if _failures else 0)


func _gpu(kind: String, vram: int, matched := true) -> Dictionary:
	return {"matched": matched, "class": kind, "vram_gb": vram, "family_only": false}


func _tiers() -> void:
	var memory := func(gib: int) -> Dictionary: return {"physical": gib * GIB, "available": gib * GIB / 2}
	_check("a 64 GB desktop with a 24 GB card keeps every default model", Capacity.tier_limit(memory.call(64), _gpu("discrete", 24)) == Capacity.HIGH)
	_check("16 GB with an 8 GB card is high", Capacity.tier_limit(memory.call(16), _gpu("discrete", 8)) == Capacity.HIGH)
	_check("16 GB with a 6 GB laptop card is medium", Capacity.tier_limit(memory.call(16), _gpu("laptop", 6)) == Capacity.MEDIUM)
	_check("8 GB of system memory keeps the base limit", Capacity.tier_limit(memory.call(8), _gpu("discrete", 8)) == Capacity.BASE)
	_check("an 8 GB unified-memory Mac keeps the base limit", Capacity.tier_limit(memory.call(8), _gpu("integrated", 0)) == Capacity.BASE)
	_check("16 GB of shared memory is medium", Capacity.tier_limit(memory.call(16), _gpu("integrated", 0)) == Capacity.MEDIUM)
	_check("an unknown adapter keeps the base limit", Capacity.tier_limit(memory.call(64), _gpu("discrete", 24, false)) == Capacity.BASE)
	var family := _gpu("discrete", 24)
	family.family_only = true
	_check("a family-only match keeps the base limit", Capacity.tier_limit(memory.call(64), family) == Capacity.BASE)
	_check("a software renderer keeps the base limit", Capacity.tier_limit(memory.call(64), _gpu("software", 0)) == Capacity.BASE)
	_check("missing memory information keeps the base limit", Capacity.tier_limit({}, _gpu("discrete", 24)) == Capacity.BASE)
	_check("headless runs keep the base limit", Capacity.limit() == Capacity.BASE)
	var gpu := _gpu("discrete", 8)
	var ram := {"available": Capacity.RAM_FLOOR + 6 * Capacity.EXTRA_RAM_BYTES}
	_check("system headroom pays for three additional visits",
		Capacity.medium_limit(ram, GIB, gpu, GIB / 2) == Capacity.MEDIUM + 3)
	_check("missing counters cannot increase the limit",
		Capacity.medium_limit({}, GIB, gpu, GIB / 2) == Capacity.MEDIUM and Capacity.medium_limit(ram, 0, gpu, GIB / 2) == Capacity.MEDIUM)
	_check("application usage bounds extra visits",
		Capacity.medium_limit(ram, 3 * GIB, gpu, GIB / 2) == Capacity.MEDIUM and Capacity.medium_limit(ram, GIB, gpu, GIB) == Capacity.MEDIUM)
	_check("pressure takes precedence over extra visits", Capacity.medium_limit(ram, 7 * GIB, gpu, GIB / 2) == Capacity.BASE)
	_check("graphics headroom limits extra visits independently",
		Capacity.medium_limit(memory.call(24), 2 * GIB + 1, gpu, GIB / 2) == Capacity.MEDIUM + 11)
	_check("growth stops at the high tier", Capacity.medium_limit(memory.call(24), GIB, gpu, GIB / 2) == Capacity.HIGH)


func _pressure_rules() -> void:
	_check("plenty of memory is no pressure", not Capacity.under_pressure({"available": 32 * GIB}, 2 * GIB, _gpu("discrete", 24)))
	_check("little free system memory is pressure", Capacity.under_pressure({"available": GIB}, 2 * GIB, _gpu("discrete", 24)))
	_check("free memory falls back to the free reading", Capacity.under_pressure({"free": GIB}, 0, _gpu("discrete", 24)))
	_check("a nearly full graphics card is pressure", Capacity.under_pressure({"available": 32 * GIB}, 7 * GIB, _gpu("discrete", 8)))
	_check("shared graphics memory counts only against system memory",
		not Capacity.under_pressure({"available": 8 * GIB}, 7 * GIB, _gpu("integrated", 0)))


func _eviction() -> void:
	Capacity.override = 5
	Capacity.pressure_probe = func() -> bool: return _pressure
	var home: Node3D = load("res://ui/home_scene.gd").new()
	root.add_child(home)
	await process_frame
	var first: Node3D = home.airplane.root
	var first_ref: WeakRef = weakref(first)
	for id: String in SEQUENCE:
		_check(id + " shows", home.show_aircraft(id))
	await process_frame
	await process_frame
	_check("the device limit is kept", home._preview_models.size() == 5 and home._preview_order.size() == 5)
	_check("the least recently shown model is released", first_ref.get_ref() == null)
	_check("the second model is released next", not home._preview_models.has(SEQUENCE[0]))
	var kept: Node3D = home._preview_models[SEQUENCE[1]].root
	home.show_aircraft(SEQUENCE[1])
	_check("a kept model returns without a rebuild", home.airplane.root == kept and kept.visible)
	_check("the returning model becomes the most recent", home._preview_order.back() == SEQUENCE[1])
	_pressure = true
	home.show_aircraft(SEQUENCE[2])
	await process_frame
	_check("memory pressure returns to the base limit", home._preview_models.size() == Capacity.BASE)
	_check("pressure keeps the model on show", home.airplane.root.visible and home._shown_key == SEQUENCE[2]
		and home._preview_models.has(SEQUENCE[2]))
	_pressure = false
	home.show_aircraft(SEQUENCE[3])
	home.show_aircraft(SEQUENCE[4])
	home.show_aircraft(SEQUENCE[0])
	_check("without pressure the device limit applies again", home._preview_models.size() == 5)
	_pressure = true
	home.notification(Node.NOTIFICATION_APPLICATION_FOCUS_OUT)
	_check("losing focus under pressure trims to the base limit", home._preview_models.size() == Capacity.BASE
		and home._shown_key == SEQUENCE[0] and home._preview_order.back() == SEQUENCE[0])
	_pressure = false
	home.notification(Node.NOTIFICATION_APPLICATION_FOCUS_OUT)
	_check("losing focus without pressure keeps the models", home._preview_models.size() == Capacity.BASE)
	home.free()
	load("res://ui/home_scene.gd").discard_parked_preview()
	await process_frame


func _check(label: String, ok: bool) -> void:
	_checks += 1
	if not ok:
		_failures += 1
		push_error("FAIL: " + label)
