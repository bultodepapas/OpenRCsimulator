## SUN-02/03/04 (docs/plans/sun.md; was LU-04): the optics of looking toward the sun.
## The pilot view is an eye: the CIE disability-glare veil over the sky and aureole behind the model, with the ciliary
## corona (pass 0, sun_glare.gdshader), and an optional afterimage under the interface (sun_afterimage.gdshader).
## Chase, orbit and close-up cameras are lenses: a smaller veil and a starburst (pass 0), ghosts (pass 1), no bleaching.
## Reads the actual sky material and exposure each frame, so FW flow, TOD edits and weather cannot leave stale solar
## inputs; never writes the sky except LU-04's one-time disc cloud occlusion. Math and constants:
## render/sun/sun_optics.gd. The glare source is generic: at night source() returns the moon (FW-MOON-08).
extends MeshInstance3D

const Options := preload("res://render/landscape_upgrade/options.gd")
const CameraSettings := preload("res://render/camera/camera_settings.gd")
const GLARE_SHADER := preload("res://render/landscape_upgrade/sun_glare.gdshader")
const AFTERIMAGE_SHADER := preload("res://render/sun/sun_afterimage.gdshader")
const SunOptics := preload("res://render/sun/sun_optics.gd")
const SkyMirror := preload("res://render/sun/sky_mirror.gd")
const ShaderClock := preload("res://render/shader_clock.gd")
const Atmosphere := preload("res://render/atmosphere.gd")
const MoonGlare := preload("res://render/world/moon_glare.gd")
const Skyline := preload("res://render/sun/skyline.gd")

## The sky uniforms SkyMirror.transmission reads.
const CLOUD_UNIFORMS: Array[StringName] = [&"layered_appearance", &"cloud_coverage", &"cloud_offset", &"cloud_scale",
	&"cloud_seed", &"cluster_strength", &"cirrus_strength", &"cirrus_coverage", &"appearance_layer_count",
	&"appearance_layer_parameters", &"appearance_layer_motion", &"appearance_layer_seeds", &"appearance_cloud_density"]
## Camera metadata naming its optics: "eye" (the pilot; the default) or "lens" (camera_rig.gd sets it per view).
const OPTICS_META := &"openrc_optics"
## The afterimage overlay's canvas layer: above the 3D image, below every interface layer (HUD 1, notices 20+).
const AFTERIMAGE_LAYER := -10
## SUN-09: the skyline plans this many samples per frame for its worker thread (a fixed amount of work per batch), and
## is rebuilt when the eye moves farther than this.
const SKYLINE_SAMPLES_PER_FRAME := 600
const SKYLINE_REBUILD_M := 2.0

var environment: Environment
var intensity := 1.0
## SUN-06: the pilot's eyewear {cap, sunglasses} (Options.pilot_eyewear); applies in eye views only.
var eyewear := {cap = false, sunglasses = false}
var _material: ShaderMaterial
## Pass 1, drawn over the veil: the lens's ghosts (sun_glare.gdshader pass_kind 1).
var _secondary: MeshInstance3D
var _secondary_material: ShaderMaterial
var _veil_mesh: QuadMesh
## The eye's bleached patches: their canvas overlay, the state (SunOptics.afterimage_step) and the shader clock it last
## advanced at (−1 = rested).
var _after_layer: CanvasLayer
var _after_rect: ColorRect
var _after_material: ShaderMaterial
var _afterimage: Dictionary = SunOptics.afterimage_rest()
var _after_clock := -1.0
## SkyMirror.transmission is recomputed only when its inputs change (cloud offsets move at Spec cloud_update_s).
var _cloud_key: Array = []
var _cloud_transmission := 1.0
## SUN-09: the field's skyline from the pilot's eye (null until an eye view needs it).
var _skyline: Skyline

static func attach(parent: Node, env: Environment) -> MeshInstance3D:
	var script: GDScript = load("res://render/landscape_upgrade/sun_glare.gd")
	var node: MeshInstance3D = script.new()
	node.name = "SunGlare"
	node.environment = env
	node.intensity = Options.glare_strength()
	node.eyewear = Options.pilot_eyewear()
	parent.add_child(node)
	return node


## The skyline's last batch may still be running on a worker thread when the flight or Home is torn down.
func _exit_tree() -> void:
	if _skyline != null:
		_skyline.join()


func _ready() -> void:
	_material = _pass_material(0)
	_veil_mesh = _quad()
	mesh = _veil_mesh
	material_override = _material
	_configure_overlay(self)
	_secondary = MeshInstance3D.new()
	_secondary.name = "Secondary"
	_secondary_material = _pass_material(1)
	_secondary.mesh = _veil_mesh
	_secondary.material_override = _secondary_material
	_configure_overlay(_secondary)
	add_child(_secondary)
	set_meta("afterimage", 0.0)
	_process(0.0)


func _afterimage_enabled(camera: Camera3D) -> bool:
	return intensity > 0.0 and camera != null and camera.get_meta(CameraSettings.SUN_AFTERIMAGE_META, false) == true


func _ensure_afterimage() -> void:
	if _after_layer != null:
		return
	_after_layer = CanvasLayer.new()
	_after_layer.name = "Afterimage"
	_after_layer.layer = AFTERIMAGE_LAYER
	_after_rect = ColorRect.new()
	_after_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_after_material = ShaderMaterial.new()
	_after_material.shader = AFTERIMAGE_SHADER
	_after_material.set_shader_parameter("tint", SunOptics.AFTER_TINT)
	_after_material.set_shader_parameter("max_mask", SunOptics.AFTER_MAX_ALPHA)
	_after_rect.material = _after_material
	_after_layer.add_child(_after_rect)
	_after_layer.visible = false
	add_child(_after_layer)


## Exercise the screen-texture variant in the disposable loading viewport.
## Sharing the material leaves the pilot's cells, clock and live overlay alone.
func prepare_afterimage(viewport: SubViewport) -> void:
	if not _afterimage_enabled(get_viewport().get_camera_3d()):
		return
	_ensure_afterimage()
	var sample := ColorRect.new()
	sample.size = Vector2(4, 4)
	sample.mouse_filter = Control.MOUSE_FILTER_IGNORE
	sample.material = _after_material
	viewport.add_child(sample)


static func _quad() -> QuadMesh:
	var quad := QuadMesh.new()
	quad.size = Vector2(2, 2)
	return quad


static func _pass_material(kind: int) -> ShaderMaterial:
	var material := ShaderMaterial.new()
	material.shader = GLARE_SHADER
	material.render_priority = 110 + kind
	material.set_shader_parameter("pass_kind", kind)
	material.set_shader_parameter("kappa", SunOptics.KAPPA)
	material.set_shader_parameter("age_factor", SunOptics.age_factor(SunOptics.OBSERVER_AGE))
	material.set_shader_parameter("pigment", SunOptics.OBSERVER_PIGMENT)
	material.set_shader_parameter("veil_cut", SunOptics.glare_spread(SunOptics.VEIL_CUT_DEG))
	material.set_shader_parameter("veil_cut_deg", SunOptics.VEIL_CUT_DEG)
	material.set_shader_parameter("lens_veil", SunOptics.LENS_VEIL)
	material.set_shader_parameter("aureole_core", SunOptics.AUREOLE_BACKGROUND_CORE_DEG)
	return material


static func _configure_overlay(node: MeshInstance3D) -> void:
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	node.ignore_occlusion_culling = true
	node.custom_aabb = AABB(Vector3(-100000, -100000, -100000), Vector3(200000, 200000, 200000))


## The glare source the sky shows now: {dir (render, toward the apparent disc), radius (rad), disc_lin (the disc's mean
## radiance, pre-exposure), illuminance (relative to the calibrated day sun: drives bleaching), e_over_b (its
## illuminance over the sky's luminance around it, sr: drives the veil), kappa (the background's display level over
## disc_lin's: SunOptics.KAPPA for the sun), and for the sun veil_lin (the veil's target colour: the disc's, never
## below the sky around it, SunOptics.veil_colour)}. The sky's sun_lin carries Atmosphere.shadow_compensation
## (Compatibility's shadowed-light correction), divided out here. While the sun's disc is off the source is the moon
## (FW-MOON-08, render/world/moon_glare.gd; zeros without one): its illuminance is ~10⁻⁶ of the sun's, so it veils a
## dark-adapted view but never bleaches. `exposure` (the environment's) sets the moon's kappa.
static func source(sky: ShaderMaterial, shadow_compensation := 1.0, exposure := 1.0) -> Dictionary:
	var disc: Variant = sky.get_shader_parameter("sun_disc")
	if disc != null and float(disc) <= 0.0:
		return MoonGlare.source(sky, exposure)
	var occluded: bool = sky.get_shader_parameter("disc_cloud_occlusion") == true
	var dir: Variant = sky.get_shader_parameter("disc_dir") if occluded else sky.get_shader_parameter("sun_dir")
	var sun_lin: Variant = sky.get_shader_parameter("sun_lin")
	var radius: Variant = sky.get_shader_parameter("sun_radius")
	if not dir is Vector3 or not sun_lin is Vector3 or (dir as Vector3).length_squared() < 1e-12:
		return {dir = Vector3.UP, radius = 0.0, disc_lin = Vector3.ZERO, illuminance = 0.0, e_over_b = 0.0, kappa = SunOptics.KAPPA}
	var d: float = clampf(float(disc) if disc != null else 1.0, 0.0, 1.0)
	var toward := (dir as Vector3).normalized()
	var light := (sun_lin as Vector3) / maxf(shadow_compensation, 1e-6)
	var disc_lin: Vector3 = (sun_lin as Vector3) * SunOptics.DISC_RADIANCE_FACTOR
	# The sky the sky shader draws 1° from the disc: gradient, the L1a halo and the aureole's core.
	var aureole: Variant = sky.get_shader_parameter("sun_aureole_lin")
	var background: Vector3 = SkyMirror.background_radiance(sky, toward)
	var around: Vector3 = background + SunOptics.sky_halo(sun_lin, 1.0) \
		+ (SunOptics.sky_aureole(aureole, sun_lin, 1.0, rad_to_deg(asin(clampf(toward.y, -1.0, 1.0)))) if aureole is Vector3 else Vector3.ZERO)
	return {dir = toward, radius = float(radius) if radius != null else 0.0046251,
		disc_lin = disc_lin, veil_lin = SunOptics.veil_colour(disc_lin, around),
		illuminance = SunOptics.illuminance_scale(light) * d,
		e_over_b = SunOptics.illuminance_over_background(light, SunOptics.luminance(background)) * d,
		kappa = SunOptics.KAPPA}


func _process(_delta: float) -> void:
	var camera := get_viewport().get_camera_3d()
	if camera == null or environment == null or environment.sky == null:
		_hide()
		return
	var sky := environment.sky.sky_material as ShaderMaterial
	if sky == null:
		_hide()
		return
	# LU-04: the visible solar disc and the glare share cloud attenuation and apparent position.
	if not sky.get_shader_parameter("disc_cloud_occlusion"):
		sky.set_shader_parameter("disc_cloud_occlusion", true)
	var exposure := maxf(environment.tonemap_exposure, 1e-6)
	var src := source(sky, Atmosphere.shadow_compensation(), exposure)
	var dir: Vector3 = src.dir
	var radius := float(src.radius)
	var kappa := float(src.kappa)
	var clouds := _clouds(sky, dir, camera.get_camera_transform().origin)
	var optics := str(camera.get_meta(OPTICS_META, "eye"))
	var lens := optics == "lens"
	var perspective := camera.projection == Camera3D.PROJECTION_PERSPECTIVE
	var eye := perspective and not lens
	var prior := _skyline_prior(camera, dir, radius, eye)
	var sun_view := camera.global_transform.basis.orthonormalized().inverse() * dir
	var worn: Dictionary = SunOptics.eyewear_factors(eyewear, sun_view) if eye else {veil = 1.0, dose = 1.0}
	var strength := intensity * float(src.e_over_b) * clouds * float(worn.veil)
	var dose := intensity * float(src.illuminance) * clouds * prior * float(worn.dose)
	_update_afterimage(camera, sun_view, dose, eye)
	var veil := perspective and strength > 0.0 and dir.y > -0.02 and veil_reaches_view(camera, dir)
	visible = veil
	_secondary.visible = veil and lens
	var background := float(src.e_over_b) * clouds
	var coeff := SunOptics.aureole_background_coeff(rad_to_deg(asin(clampf(dir.y, -1.0, 1.0))), Atmosphere.aureole_aerosol_factor())
	set_meta("strength", strength * prior)
	set_meta("background_scale", background)
	set_meta("illuminance", dose)
	set_meta("optics", optics)
	set_meta("aureole_coeff", coeff)
	set_meta("kappa", kappa)
	set_meta("solar_uv", Vector2(-1.0, -1.0))
	if not veil:
		return
	# F5b: the former per-frame values Dictionary, written directly in its key order (each material independently).
	var source_lin: Variant = src.get("veil_lin", src.disc_lin)
	_write_veil(_material, dir, radius, source_lin, strength, background, prior, camera.far, coeff, exposure, lens, kappa)
	if lens:
		_write_veil(_secondary_material, dir, radius, source_lin, strength, background, prior, camera.far, coeff, exposure,
			lens, kappa)
	var size := get_viewport().get_visible_rect().size
	if size.x > 0.0 and size.y > 0.0 and not camera.is_position_behind(camera.global_position + dir * 1000.0):
		set_meta("solar_uv", camera.unproject_position(camera.global_position + dir * 1000.0) / size)


static func _write_veil(material: ShaderMaterial, dir: Vector3, radius: float, source_lin: Variant, strength: float,
		background: float, prior: float, far: float, coeff: float, exposure: float, lens: bool, kappa: float) -> void:
	material.set_shader_parameter(&"source_dir", dir)
	material.set_shader_parameter(&"source_radius", radius)
	material.set_shader_parameter(&"source_lin", source_lin)
	material.set_shader_parameter(&"source_scale", strength)
	material.set_shader_parameter(&"background_scale", background)
	material.set_shader_parameter(&"horizon_prior", prior)
	material.set_shader_parameter(&"far_distance", far)
	material.set_shader_parameter(&"aureole_coeff", coeff)
	material.set_shader_parameter(&"exposure", exposure)
	material.set_shader_parameter(&"optics", 1 if lens else 0)
	material.set_shader_parameter(&"kappa", kappa)


## The disc's visibility where the depth buffer cannot tell (off screen) and for the bleaching dose. In an eye view: the
## field's skyline from that eye (SUN-09), built over the first frames; elsewhere, or until it is built, SunOptics'
## constant 3° skyline. The geometric horizon always applies.
func _skyline_prior(camera: Camera3D, dir: Vector3, radius: float, eye: bool) -> float:
	var el := asin(clampf(dir.y, -1.0, 1.0))
	var constant := SunOptics.horizon_prior(el)
	if not eye:
		return constant
	var position := camera.global_position
	if _skyline == null or _skyline.eye.distance_to(position) > SKYLINE_REBUILD_M:
		var parent := get_parent()
		var field: Node = parent.get_node_or_null("Field") if parent != null else null
		if field == null:
			return constant
		if _skyline != null:
			_skyline.join() # its last batch may still be running on a worker thread
		_skyline = Skyline.new(field, position)
	if not _skyline.step(SKYLINE_SAMPLES_PER_FRAME):
		return constant
	set_meta("skyline_elevation", _skyline.elevation(dir))
	return minf(_skyline.visibility(dir, radius), smoothstep(-radius, radius, el))


## The skyline in use (null before an eye view; tests and captures may finish() it).
func skyline() -> Skyline:
	return _skyline


func _hide() -> void:
	visible = false
	if _after_layer != null:
		_after_layer.visible = false


func _clouds(sky: ShaderMaterial, dir: Vector3, origin: Vector3) -> float:
	var phase := preload("res://render/atmosphere.gd").cloud_phase
	var key := [origin, phase, dir.snapped(Vector3.ONE * 1e-5)]
	for uniform_name: StringName in CLOUD_UNIFORMS:
		key.append(sky.get_shader_parameter(uniform_name))
	if key != _cloud_key:
		_cloud_key = key
		_cloud_transmission = SkyMirror.transmission(sky, dir, origin, phase)
	return _cloud_transmission


## Whether any pixel can lie within SunOptics.VEIL_CUT_DEG of `dir` (else the pass would draw nothing).
static func veil_reaches_view(camera: Camera3D, dir: Vector3) -> bool:
	var size := camera.get_viewport().get_visible_rect().size if camera.is_inside_tree() else Vector2(16.0, 9.0)
	var aspect := size.x / size.y if size.y > 0.0 else 1.0
	var long_side := maxf(aspect, 1.0 / aspect)
	var half_diagonal := atan(tan(deg_to_rad(camera.fov) * 0.5) * sqrt(1.0 + long_side * long_side))
	var basis := camera.global_transform.basis if camera.is_inside_tree() else camera.transform.basis
	var forward := -basis.z.normalized()
	return forward.angle_to(dir) < half_diagonal + deg_to_rad(SunOptics.VEIL_CUT_DEG)


func _update_afterimage(camera: Camera3D, sun_view: Vector3, dose: float, eye: bool) -> void:
	if not _afterimage_enabled(camera):
		if _after_layer != null:
			rest()
			remove_child(_after_layer)
			_after_layer.queue_free()
			_after_layer = null
			_after_material = null
			_after_rect = null
		return
	_ensure_afterimage()
	# Project only the incoming light through the current zoom. Previous exposures
	# stay fixed on the display when the pilot's auto zoom changes.
	var size := get_viewport().get_visible_rect().size
	var aspect := size.x / maxf(size.y, 1.0)
	var half_height := SunOptics.view_tan_half_height(camera.fov, camera.keep_aspect == Camera3D.KEEP_WIDTH, aspect)
	var ray := SunOptics.afterimage_ray(sun_view, half_height)
	_advance_afterimage(ray, dose if eye else 0.0)
	_after_layer.visible = eye and not (_afterimage.patches as Array).is_empty() and _show_afterimage(ray, dose)
	set_meta("afterimage", SunOptics.afterimage_dose(_afterimage))


## Place the bleached patches on the display. Returns whether any shows.
func _show_afterimage(sun_view: Vector3, dose: float) -> bool:
	var size := get_viewport().get_visible_rect().size
	if size.x <= 0.0 or size.y <= 0.0:
		return false
	var alphas := SunOptics.afterimage_alphas(_afterimage)
	var patches: Array = _afterimage.patches
	var tan_half_height := SunOptics.AFTER_TAN_HALF_HEIGHT
	var packed := PackedVector4Array()
	var lit := PackedFloat32Array()
	var any := false
	var bounds := Rect2()
	for i in SunOptics.AFTER_PATCHES:
		var patch: Dictionary = patches[i] if i < patches.size() else {}
		var d: Vector3 = patch.get("dir", Vector3(0.0, 0.0, -1.0))
		var radius := float(patch.get("radius", SunOptics.AFTER_BASE_RADIUS))
		# The strength control scales the masking too (bleaching itself saturates within a glance).
		var alpha := alphas[i] * clampf(intensity, 0.0, 1.0) if d.z < -0.05 else 0.0
		# View space to screen uv (top-left origin, as SCREEN_UV): x right, y up in view space.
		var uv := Vector2(0.5 + d.x / -d.z / tan_half_height * 0.5 * size.y / size.x, 0.5 - d.y / -d.z / tan_half_height * 0.5) \
			if d.z < -0.05 else Vector2(-10.0, -10.0)
		var patch_uv := Vector4(uv.x, uv.y, tan(radius) / tan_half_height * 0.5, alpha)
		packed.append(patch_uv)
		# The shader cuts off at four radii. Even faint overlapping patches count.
		if alpha > 0.0:
			var gap := uv - uv.clamp(Vector2.ZERO, Vector2.ONE)
			gap.x *= size.x / size.y
			var reach := 4.0 * maxf(patch_uv.z, 1e-4)
			if gap.length_squared() <= reach * reach:
				# The shader uses SCREEN_UV, so the blur still reads the whole
				# scene. Draw one union to blend overlapping cells exactly once.
				var extent := Vector2.ONE * (reach * size.y)
				var area := Rect2(uv * size - extent, extent * 2.0)
				bounds = bounds.merge(area) if bounds.has_area() else area
		lit.append(SunOptics.afterimage_lit(d, radius, sun_view, dose))
		any = any or alpha > 0.002
	if not any or not bounds.has_area():
		return false
	var start := bounds.position.floor().max(Vector2.ZERO)
	var end := bounds.end.ceil().min(size)
	_after_rect.position = start
	_after_rect.size = end - start
	_after_material.set_shader_parameter("patches", packed)
	_after_material.set_shader_parameter("lit", lit)
	return true


## The bleached patches follow simulation time (ShaderClock: pauses and replays hold them); a jump starts the eye
## rested. `e`: the sun's illuminance reaching the eye relative to the day sun (× clouds, skyline prior and strength),
## weighted by the eye's field.
func _advance_afterimage(sun_view: Vector3, e: float) -> void:
	var now := ShaderClock.last_clock
	if _after_clock < 0.0:
		_after_clock = now
		return
	var dt := fposmod(now - _after_clock, ShaderClock.WRAP_S)
	_after_clock = now
	if dt <= 0.0:
		return
	if dt > SunOptics.AFTER_MAX_STEP_S:
		_afterimage = SunOptics.afterimage_rest()
		return
	var gaze := acos(clampf(-sun_view.z, -1.0, 1.0))
	var weighted := e * SunOptics.field_weight(gaze)
	# F5b: with no cells, afterimage_step returns {patches = []} unless the image exposes the eye (its own `exposing`
	# test, repeated here), so a rested, unexposed eye keeps an equal state; an exposing step adds a cell and runs.
	if (_afterimage.patches as Array).is_empty() and not (is_finite(weighted) and weighted > 0.0 \
			and sun_view.is_finite() and sun_view.length_squared() > 0.0):
		return
	_afterimage = SunOptics.afterimage_step(_afterimage, dt, weighted, sun_view)


## Starts the eye rested (a restarted flight, a camera cut that should not carry the patch).
func rest() -> void:
	_afterimage = SunOptics.afterimage_rest()
	_after_clock = -1.0
	if _after_layer != null:
		_after_layer.visible = false
	set_meta("afterimage", 0.0)
