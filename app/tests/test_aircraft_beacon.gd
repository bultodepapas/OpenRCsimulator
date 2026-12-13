## Red anti-collision beacon (render/world/aircraft_lights.gd BEACON): the soft flash waveform the shaders, the traced
## spill light and the emissive casters share (LampWash.flash_on), the fin-top finder, and a beacon on the fin of every
## catalog aircraft, seated on the skin, red, upright and flashing apart from the white tip strobes.
extends SceneTree

const Builder := preload("res://render/airplane.gd")
const Kit := preload("res://render/world/aircraft_lights.gd")
const LampWash := preload("res://render/lighting/lamp_wash.gd")
const LightingPolicy := preload("res://render/lighting/lighting_policy.gd")
const ShaderClock := preload("res://render/shader_clock.gd")
const Catalog := preload("res://app_state/aircraft_catalog.gd")
const Vfx := preload("res://render/lighting/lighting_vfx.gd")
const Policy := preload("res://render/lighting/lighting_policy.gd")

var _checks := 0
var _failed := 0


func _check(label: String, ok: bool, detail := "") -> void:
	_checks += 1
	if not ok:
		_failed += 1
		print("FAIL %s %s" % [label, detail])


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	ShaderClock.register()
	_waveform()
	_fin_finder()
	_fleet()
	_traced_slot()
	print("test_aircraft_beacon: %d checks, %d failed" % [_checks, _failed])
	quit(1 if _failed > 0 else 0)


func _waveform() -> void:
	var b := Kit.BEACON
	_check("beacon rate inside 14 CFR 25.1401 (40-100 per minute)", 60.0 / b.x >= 40.0 and 60.0 / b.x <= 100.0, str(60.0 / b.x))
	_check("beacon period a multiple of 1/1024 s (seamless clock wrap)", is_equal_approx(fmod(b.x * 1024.0, 1.0), 0.0))
	_check("beacon flash is the soft kind", b.w > 1.5 and Kit.STROBE.w > 0.5 and Kit.STROBE.w < 1.5)
	LightingPolicy.reduced_flashes = false
	_check("dark at the start of a cycle", LampWash.flash_on(b, 0.0) == 0.0)
	_check("full at the end of the swell", is_equal_approx(LampWash.flash_on(b, b.y), 1.0))
	var rising := true
	var previous := -1.0
	for i in 11:
		var v := LampWash.flash_on(b, b.y * float(i) / 10.0)
		rising = rising and v >= previous
		previous = v
	_check("swells smoothly", rising and LampWash.flash_on(b, b.y * 0.5) > 0.3 and LampWash.flash_on(b, b.y * 0.5) < 0.7)
	var falling := true
	previous = 2.0
	for i in 11:
		var v := LampWash.flash_on(b, b.y + b.z * float(i) / 10.0)
		falling = falling and v <= previous
		previous = v
	_check("fades smoothly", falling and LampWash.flash_on(b, b.y + b.z) == 0.0)
	_check("dark between sweeps", LampWash.flash_on(b, b.x - 0.05) == 0.0)
	_check("repeats", is_equal_approx(LampWash.flash_on(b, 7.0 * b.x + 0.1), LampWash.flash_on(b, 0.1)))
	_check("hard strobe unchanged", LampWash.flash_on(Kit.STROBE, 0.03) == 1.0 and LampWash.flash_on(Kit.STROBE, 0.1) == 0.0
		and LampWash.flash_on(Kit.STROBE, 0.18) == 1.0)
	LightingPolicy.reduced_flashes = true
	_check("reduced flashes: steady", LampWash.flash_on(b, b.x - 0.05) == 1.0)
	LightingPolicy.reduced_flashes = false


func _fin_finder() -> void:
	# A box fuselage from z -0.5 (nose) to 0.5, 0.1 high, and a fin from z 0.35 to 0.5 rising to y 0.3.
	var tris := PackedVector3Array([
		Vector3(-0.05, 0.0, -0.5), Vector3(0.05, 0.1, -0.5), Vector3(0.05, 0.1, 0.5), # fuselage top crosses x = 0
		Vector3(-0.05, 0.1, -0.5), Vector3(0.05, 0.1, 0.5), Vector3(-0.05, 0.1, 0.5),
		Vector3(-0.002, 0.1, 0.35), Vector3(-0.002, 0.3, 0.48), Vector3(-0.002, 0.1, 0.5), # fin, left face
		Vector3(-0.002, 0.3, 0.48), Vector3(0.002, 0.3, 0.48), Vector3(0.002, 0.1, 0.5), # its cap across x = 0
	])
	var all := AABB(Vector3(-0.5, 0.0, -0.5), Vector3(1.0, 0.3, 1.0))
	var top := Kit.fin_top(tris, all)
	_check("fin top found at the fin tip", top.is_finite() and absf(top.y - 0.3) < 0.01 and top.z > 0.4 and absf(top.x) < 1e-6, str(top))
	_check("no crossing aft: no fin", not Kit.fin_top(PackedVector3Array([Vector3(-0.1, 0, -0.5), Vector3(0.1, 0, -0.5), Vector3(0.1, 0.1, -0.4)]), all).is_finite())


## The beacon's light is a real (traced) light: at its peak, with the tip strobes dark, it takes the flash slot
## (lighting_vfx.gd strobe_spill, which the ray-tracing controller lists as a strobe) and dims with the waveform.
func _traced_slot() -> void:
	var built: Dictionary = Builder.build(Catalog.DEFAULT_ID)
	if not built.get("root") is Node3D:
		_check("stock aircraft builds", false)
		return
	var model: Node3D = built.root
	root.add_child(model)
	var kit := Kit.attach(model)
	var beacon := kit.get_node_or_null("strobe_dorsal") as MeshInstance3D
	_check("stock aircraft has a fin beacon", beacon != null)
	if beacon == null:
		return
	Policy.apply({"aircraft_lighting_quality": "standard", "aircraft_lighting_reduced_flashes": false})
	var b := Kit.BEACON
	var peak := 7.0 * b.x + b.y # tip strobes: 7 * 1.333 + 0.2 = 9.53 s, mid-way between their pulses
	_check("peak instant has the tip strobes dark", LampWash.flash_on(Kit.STROBE, peak) == 0.0)
	var vfx := Vfx.new()
	vfx.drive_stock(model, kit, peak, 8.0, 5.0, 1.0, 100)
	var spot := beacon.get_node_or_null("strobe_spill") as SpotLight3D
	_check("beacon peak: a real red light at the fin", spot != null and spot.visible and spot.light_energy > 0.0
		and spot.light_color.r > 0.9 and spot.light_color.g < 0.2, str(spot.light_color) if spot != null else "none")
	var full := spot.light_energy if spot != null else 0.0
	vfx.drive_stock(model, kit, peak + b.z * 0.5, 8.0, 5.0, 1.0, 100)
	_check("fading: the traced light dims with the waveform", spot != null and spot.light_energy > 0.0 and spot.light_energy < full,
		"%f of %f" % [spot.light_energy if spot != null else 0.0, full])
	vfx.drive_stock(model, kit, peak + b.z + 0.05, 8.0, 5.0, 1.0, 100)
	_check("dark between sweeps: no light", spot != null and not spot.visible)
	model.queue_free()


func _fleet() -> void:
	var fitted := 0
	for id in Catalog.ids():
		var plane: Dictionary = Builder.build(id)
		if plane.is_empty():
			continue
		root.add_child(plane.root)
		var kit := Kit.attach(plane.root)
		var beacon := kit.get_node_or_null("strobe_dorsal") as MeshInstance3D
		var layout: Dictionary = kit.get_meta("geometry_layout", {})
		var fin: Vector3 = layout.get("fin_top", Vector3(INF, INF, INF))
		if beacon == null:
			_check("%s: a beacon wherever a fin top exists" % id, not fin.is_finite(), str(fin))
			plane.root.queue_free()
			continue
		fitted += 1
		var all: AABB = layout.get("bounds", AABB())
		var material := beacon.get_active_material(0) as ShaderMaterial
		var flash: Variant = material.get_shader_parameter("flash") if material != null else null
		var color: Variant = material.get_shader_parameter("light_color") if material != null else null
		_check("%s beacon flashes softly" % id, flash is Vector4 and (flash as Vector4).w > 1.5, str(flash))
		_check("%s beacon is red" % id, color is Color and (color as Color).r > 0.9 and (color as Color).g < 0.2, str(color))
		_check("%s beacon on the aft upper airframe (fin top, or the aft fuselage top without a centre fin)" % id, beacon.position.z > all.position.z + all.size.z * 0.5
			and beacon.position.y > all.position.y + all.size.y * 0.3 and absf(beacon.position.x) < 0.02, "%s in %s" % [beacon.position, all])
		_check("%s beacon faces up" % id, beacon.basis.y.normalized().dot(Vector3.UP) > 0.7, str(beacon.basis.y))
		var bindings: Dictionary = kit.get_meta("light_bindings", {})
		_check("%s beacon in the strobe group" % id, (bindings.get("strobe", []) as Array).has(beacon))
		plane.root.queue_free()
	_check("most of the fleet carries a fin beacon", fitted >= Catalog.ids().size() - 3, "%d of %d" % [fitted, Catalog.ids().size()])
