## Per-preview motion. Flight calls seek with an accepted tick, never a render delta.
extends RefCounted

const EXTENSION := "res://native/paint_motion/paint_motion.gdextension"
const NATIVE := &"OpenRCPaintMotion"
var interior: RefCounted
var _period: int
var _preview_ticks := 0.0
var _native: RefCounted
var _mesh: MeshInstance3D
var _surface: int
var _last_tick := -1
var _last_material: ShaderMaterial


static func bind(model: Node3D, period: int, prop: RefCounted = null) -> RefCounted:
	if period <= 0:
		return null
	for mesh: MeshInstance3D in model.find_children("*", "MeshInstance3D", true, false):
		if mesh.mesh == null:
			continue
		for surface in mesh.mesh.get_surface_count():
			var mat := mesh.get_active_material(surface) as ShaderMaterial
			if mat == null or not mat.has_meta("paint_motion"):
				continue
			var motion := new()
			motion.interior = prop
			motion._mesh = mesh
			motion._surface = surface
			motion._period = period
			if not ClassDB.class_exists(NATIVE) and OS.get_thread_caller_id() == OS.get_main_thread_id() and FileAccess.file_exists(EXTENSION):
				GDExtensionManager.load_extension(EXTENSION)
			if ClassDB.class_exists(NATIVE):
				motion._native = ClassDB.instantiate(NATIVE)
			motion.seek(0)
			return motion
	return null


func preview(delta: float) -> void:
	_preview_ticks = fposmod(_preview_ticks + maxf(delta, 0.0) * 240.0, _period)
	seek(int(_preview_ticks))


## Workshop can replace the material with a tinted copy at a stationary tick.
func seek(tick: int) -> bool:
	var material := _mesh.get_active_material(_surface) as ShaderMaterial
	if material == null:
		return false
	if _native != null:
		var changed: bool = _native.seek(material, tick, _period)
		if changed and interior != null:
			interior.update(material, tick, _native)
		return changed
	if material == _last_material and tick == _last_tick:
		return false
	_last_material = material
	_last_tick = tick
	material.set_shader_parameter(&"motion", sample_reference(tick, _period))
	if interior != null:
		interior.update(material, tick, null)
	return true


static func sample_reference(tick: int, period: int) -> Vector4:
	var u := float(posmod(tick, period)) / period
	var x := cos(TAU * u)
	var y := sin(TAU * u)
	var cross := 2.0 * x * y
	return Vector4(x, y, cross, u + 0.055 * cross)
