## Phase 4. Presentation footprints never integrate a wake or change contacts.
extends SceneTree

const Wash := preload("res://render/rotor/surface_wash.gd")
const Detail := preload("res://render/field_detail_preferences.gd")
const Data := preload("res://physics/multirotor_data.gd")
const Catalog := preload("res://vehicles/multirotor/multirotor_catalog.gd")
const LakeLoader := preload("res://data/lake_loader.gd")
const SimEnvironment := preload("res://sim/environment.gd")

var checks := 0
var failures := 0


func check(label: String, valid: bool) -> void:
	checks += 1
	if not valid:
		failures += 1
		printerr("FAIL ", label)


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var previous := Detail.ground_detail()
	for tier in ["simple", "full", "ultra", "full"]:
		Detail.apply(self, {ground_detail = tier})
		check("wash follows live ground tier " + tier, Wash.enabled() == (tier == "ultra"))
	Detail.apply(self, {ground_detail = previous})
	var flat := func(_x: float, _z: float) -> float: return 0.0
	var pos := Vector3(23, 0.3, -12)
	var main := {hub_x_m = 0.1, hub_y_m = 0.04, hub_z_m = -0.2, rotor_radius_m = 0.75}
	var spin := {induced_mps = 5.0, omega_rad_s = -160.0, a1 = 0.0, b1 = 0.0}
	var hover := Wash.helicopter(pos, Basis.IDENTITY, main, spin, flat, Vector3.ZERO)
	check("body hub offset and disc spread", Vector2(hover.x, hover.y).is_equal_approx(Vector2(23.04, -12.1))
		and is_equal_approx(hover.z, 0.89) and hover.w > 0.95 and hover.w <= 1.0)
	var forward := Wash.helicopter(pos, Basis.IDENTITY, main, spin, flat, Vector3.FORWARD * 8)
	check("forward flight moves the footprint aft", forward.y > hover.y and forward.w < hover.w)
	spin.b1 = 0.3
	var tilted := Wash.helicopter(pos, Basis.IDENTITY, main, spin, flat, Vector3.ZERO)
	check("right cyclic displaces wash to the left", tilted.x < hover.x)
	spin.b1 = 0.0
	check("a far rotor leaves no wash", Wash.helicopter(pos + Vector3.UP * 5, Basis.IDENTITY,
		main, spin, flat, Vector3.ZERO) == Vector4.ZERO)
	spin.induced_mps = -5.0
	check("upward wash misses grass", Wash.helicopter(pos, Basis.IDENTITY, main, spin, flat, Vector3.ZERO) == Vector4.ZERO)
	check("negative pitch inverted sends the wash down", Wash.helicopter(pos, Basis(Vector3.FORWARD, PI),
		main, spin, flat, Vector3.ZERO).w > 0.9)
	spin.induced_mps = 0.0
	check("unloaded disc is silent", Wash.helicopter(pos, Basis.IDENTITY, main, spin, Callable(), Vector3.ZERO) == Vector4.ZERO)
	spin.induced_mps = 5.0
	spin.omega_rad_s = 0.0
	check("stopped shaft skips height query", Wash.helicopter(pos, Basis.IDENTITY, main, spin, Callable(), Vector3.ZERO) == Vector4.ZERO)
	_test_quad()
	print("Rotor wash: %d checks, %d failed" % [checks, failures])
	quit(1 if failures else 0)


func _test_quad() -> void:
	var loaded := Data.load_file(Catalog.DATA_PATH)
	var prepared := Data.prepare(loaded.data, loaded.sha256)
	var basin := LakeLoader.load_from(LakeLoader.DEFAULT_PATH)
	check("ION R5 and Club lake load", prepared.ok and basin.ok)
	if not prepared.ok or not basin.ok:
		return
	var env := SimEnvironment.new()
	env.lake = basin.lake
	var point := Vector3(125, -0.2, -110)
	var height := func(x: float, z: float) -> float: return Wash.surface_height(env, x, z, 37.0)
	var water: float = height.call(point.x, point.z)
	check("wash hits the wave above the bed", water > env.ground(110, 125)[0] + 1.0
		and absf(water + float(env.lake.water_level_down_m)) <= float(env.lake.wave_bounds.max_amplitude_m))
	check("dry land uses terrain", height.call(0, 0) == env.ground(0, 0)[0])
	var hubs: Array = prepared.prepared.rotors
	var pose := Transform3D(Basis.IDENTITY, point)
	var telemetry := {rotor_speed_rad_s = PackedFloat64Array([900, 900, 900, 900])}
	var hover := Wash.quad(pose, hubs, telemetry, 900, height, Vector3.ZERO)
	check("quad reaches lake at 25 cm", hover.w > 0.1 and hover.z > 0.1 and hover.z < 0.3)
	telemetry.rotor_health = PackedFloat64Array([0, 1, 1, 1])
	var damaged := Wash.quad(pose, hubs, telemetry, 900, height, Vector3.ZERO)
	check("a damaged rotor weakens and shifts the jet", damaged.w < hover.w and damaged.w > 0.0
		and Vector2(damaged.x, damaged.y).distance_to(Vector2(hover.x, hover.y)) > 0.01)
	telemetry.rotor_health.fill(0.0)
	check("broken props produce no wake", Wash.quad(pose, hubs, telemetry, 900, Callable(), Vector3.ZERO) == Vector4.ZERO)
