## LGT-43: soft contact under vehicles, people and parked aircraft. The shader draws what `hidden()` computes, so the law
## is checked there against known limits and against a sum over small pieces.
extends SceneTree

const Airplane := preload("res://render/airplane.gd")
const Atmosphere := preload("res://render/atmosphere.gd")
const ContactPatch := preload("res://render/contact_patch.gd")
const Shadow := preload("res://render/shadow.gd")
const SkyConfig := preload("res://environment/sky_appearance_config.gd")

var _checks := 0
var _failures := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var before: bool = Atmosphere.SkyLight.enabled
	Atmosphere.SkyLight.enabled = false
	var model := Node3D.new()
	_check("nothing is built with natural light off", ContactPatch.follow(root, model) == null)
	model.free()
	Atmosphere.SkyLight.enabled = true
	_law()
	_plates()
	await _stik()
	_strength()
	_field_kinds()
	Atmosphere.SkyLight.enabled = before
	print("Contact patch: %d checks, %d failures" % [_checks, _failures])
	quit(1 if _failures else 0)


func _law() -> void:
	var wide: Array[Dictionary] = [{centre = Vector3(0, 1, 0), half = Vector2(500, 500), solid = 1.0}]
	_check("a roof over everything hides the whole sky", absf(ContactPatch.hidden(wide, Vector2.ZERO) - 1.0) < 0.01)
	_check("at its edge, half of it", absf(ContactPatch.hidden(wide, Vector2(500, 0)) - 0.5) < 0.01)
	_check("at its corner, a quarter", absf(ContactPatch.hidden(wide, Vector2(500, 500)) - 0.25) < 0.01)
	var small: Array[Dictionary] = [{centre = Vector3(0, 10, 0), half = Vector2(0.5, 0.5), solid = 1.0}]
	_check("a small plate far above follows area / (pi h^2)", absf(ContactPatch.hidden(small, Vector2.ZERO) * PI * 100.0 - 1.0) < 0.02)
	var wing: Array[Dictionary] = [{centre = Vector3(0.1, 0.3, -0.2), half = Vector2(0.75, 0.15), solid = 1.0}]
	for at: Vector2 in [Vector2.ZERO, Vector2(0.6, 0.1), Vector2(-1.0, 0.4)]:
		_check("a wing matches a sum over its pieces at %s" % at, absf(ContactPatch.hidden(wing, at) - _sum(wing[0], at)) < 0.004)
	var last := 1.0
	for h: float in [0.02, 0.1, 0.3, 0.8, 2.0, 5.0]:
		wing[0].centre = Vector3(0, h, 0)
		var now := ContactPatch.hidden(wing, Vector2.ZERO)
		_check("it fades as the wing rises to %.2f m" % h, now < last or h == 0.02, "%.3f" % now)
		last = now
	_check("nothing is left at 5 m", last < 0.01)


static func _sum(plate: Dictionary, at: Vector2) -> float:
	const N := 80
	var half: Vector2 = plate.half
	var centre: Vector3 = plate.centre
	var piece := half.x * half.y * 4.0 / (N * N)
	var sum := 0.0
	for i in N:
		for j in N:
			var p := Vector2(centre.x, centre.z) + Vector2((i + 0.5) / N * 2.0 - 1.0, (j + 0.5) / N * 2.0 - 1.0) * half - at
			sum += piece * centre.y * centre.y / (PI * pow(p.length_squared() + centre.y * centre.y, 2.0))
	return sum


func _plates() -> void:
	var wing := BoxMesh.new()
	wing.size = Vector3(2.0, 0.05, 0.4)
	var body := BoxMesh.new()
	body.size = Vector3(0.2, 0.2, 1.6)
	var strut := BoxMesh.new()
	strut.size = Vector3(0.01, 0.4, 0.01)
	var parts: Array[Dictionary] = [{mesh = wing, to_model = Transform3D(Basis(), Vector3(0, 0.5, 0))},
		{mesh = body, to_model = Transform3D(Basis(), Vector3(0, 0.3, 0.3))},
		{mesh = strut, to_model = Transform3D(Basis(), Vector3(0.6, 0.3, 0.0))}]
	var plates := ContactPatch.plates_from(parts)
	_check("a cross is not filled in as a box", plates.size() >= 2 and ContactPatch.hidden(plates, Vector2(0.9, 1.0)) < 0.1)
	var area := 0.0
	for plate: Dictionary in plates:
		area += (plate.half as Vector2).x * (plate.half as Vector2).y * 4.0 * float(plate.solid)
	_check("the plates keep the plan area", absf(area / (0.8 + 0.32 - 0.08) - 1.0) < 0.15, "%.3f" % area)
	_check("a strut does not split the wing above it", plates.any(_is_half_wing), str(plates))
	_check("an empty model gives none", ContactPatch.plates_from([] as Array[Dictionary]).is_empty())


static func _is_half_wing(plate: Dictionary) -> bool:
	var size := (plate.half as Vector2) * 2.0
	var centre: Vector3 = plate.centre
	return absf(size.x - 0.9) < 0.1 and absf(size.y - 0.4) < 0.1 and centre.x > 0.0 and absf(centre.y - 0.475) < 0.03


func _stik() -> void:
	var airplane: Dictionary = Airplane.build("jensen-das-ugly-stik-60")
	var model: Node3D = airplane.root
	root.add_child(model)
	await process_frame
	var started := Time.get_ticks_usec()
	var patch := ContactPatch.follow(root, model)
	var cost := (Time.get_ticks_usec() - started) / 1000.0
	for plate: Dictionary in patch.plates:
		print("  plate ", plate)
	_check("the Stik becomes a few plates", patch.plates.size() in range(4, ContactPatch.PLATES + 1), "%d in %.0f ms" % [patch.plates.size(), cost])
	var low := INF # of the model itself
	for entry: Dictionary in ContactPatch.Projected.mesh_entries(model):
		low = minf(low, ((entry.to_model as Transform3D) * (entry.instance as MeshInstance3D).mesh.get_aabb()).position.y)
	var wing := 0.0
	for plate: Dictionary in patch.plates:
		if (plate.centre as Vector3).y > 0.0:
			wing += (plate.half as Vector2).x * (plate.half as Vector2).y * 4.0 * float(plate.solid)
	_check("the wing outside the fuselage is there", wing > 0.33 and wing < 0.48, "%.2f of about 0.42 m2" % wing)
	var wheels: int = patch.plates.filter(func(plate: Dictionary) -> bool: return (plate.centre as Vector3).y - low < 0.06).size()
	_check("all three wheels touch the ground", wheels == 3, str(wheels))
	model.position.y = -low
	patch._process(0.0)
	var material := patch.material_override as ShaderMaterial
	_check("on the ground it is drawn", patch.visible and int(material.get_shader_parameter("count")) == patch.plates.size())
	_check("the ground beside a wheel is dark too", _beside(patch, model) > 0.25, "%.2f" % _beside(patch, model))
	var near := float(material.get_shader_parameter("strength"))
	var visibility := Atmosphere.visibility_m
	Atmosphere.visibility_m = visibility * 0.5
	patch._process(0.0)
	_check("a stationary contact follows a change of haze without a change of strength",
		is_equal_approx(float(material.get_shader_parameter("beta")), Atmosphere.visual_beta())
		and material.get_shader_parameter("strength") == near)
	Atmosphere.visibility_m = visibility
	model.position.y = 1.5
	patch._process(0.0)
	_check("in a low pass it is fainter", not patch.visible or float(material.get_shader_parameter("strength")) < near)
	model.position.y = 30.0
	patch._process(0.0)
	_check("in flight it is gone", not patch.visible)
	model.transform = Transform3D(Basis(Vector3.BACK, PI * 0.5), Vector3(3, 0.7, -2))
	patch._process(0.0)
	var areas: PackedVector4Array = material.get_shader_parameter("plate")
	_check("on a wing tip every number stays finite", patch.visible and patch.global_transform.is_finite()
		and Array(areas).all(func(v: Vector4) -> bool: return v.is_finite()))
	model.transform = Transform3D(Basis(Vector3.UP, 0.7), Vector3(3, 1.2, -2))
	patch.ground = func(x: float, _z: float) -> float: return 1.0 + 0.1 * x - 0.3
	patch._process(0.0)
	_check("it lies on the slope", patch.global_transform.basis.y.dot(Vector3(-0.1, 1, 0).normalized()) > 0.9999)
	# Flight also registers the live rotor parts. The contact approximation must count the propeller only once.
	ContactPatch.Projected.tag_articulation(airplane)
	var intact := ContactPatch.plates_of(model)
	var stubs := airplane.propeller.get_node("propeller_stubs") as MeshInstance3D
	stubs.set_meta(ContactPatch.Projected.EXCLUDED_META, true)
	_check("the static contact plates match an intact propeller without the hidden stubs",
		intact == ContactPatch.plates_of(model))
	model.free()
	patch._process(0.0)
	_check("without a vehicle it is gone", not patch.visible)
	patch.free()
	var host := Node3D.new()
	root.add_child(host)
	var shadow := Shadow.create(host)
	for turn in 2: # the second one stands for another aircraft or a new covering
		var other := MeshInstance3D.new()
		other.mesh = BoxMesh.new()
		host.add_child(other)
		Shadow.bind_model(shadow, other)
		_check("each view has one patch, under its present model", host.find_children("ContactPatch*", "", true, false).size() == 1
			and host.get_node(^"ContactPatch").vehicle == other)
	host.free()


## The hidden share of the sky 4 cm outside the left main wheel, with the model on level ground.
static func _beside(patch: MeshInstance3D, model: Node3D) -> float:
	var over: Array[Dictionary] = []
	var wheel := Vector3.ZERO
	for plate: Dictionary in patch.plates:
		var centre: Vector3 = plate.centre + Vector3(0.0, model.position.y, 0.0)
		over.append({centre = centre, half = plate.half, solid = plate.solid})
		if centre.y < 0.06 and centre.x < wheel.x:
			wheel = centre
	return ContactPatch.hidden(over, Vector2(wheel.x - 0.04, wheel.z))


func _strength() -> void:
	Atmosphere.state = {}
	ContactPatch._share_frame = -1000
	var day := ContactPatch.sky_share()
	Atmosphere.configure_appearance(SkyConfig.for_preset("overcast"))
	ContactPatch._share_frame = -1000
	var overcast := ContactPatch.sky_share()
	Atmosphere.configure_appearance(SkyConfig.for_preset("classic"))
	_check("faint beside a sun shadow, strong under clouds", day > 0.1 and day < 0.3 and overcast > 0.75, "%.2f, %.2f" % [day, overcast])


## Whoever stands, sits or works gets the patch of a person, and only a car that of a car.
func _field_kinds() -> void:
	var width := {}
	for pose: String in ContactPatch.Population.HUMAN_POSES + (["sedan"] as Array[String]):
		var field := Node3D.new()
		var population := Node3D.new()
		var batch := Node3D.new()
		field.add_child(Node3D.new())
		field.get_child(0).name = "Scenery"
		field.get_child(0).add_child(population)
		population.name = "Population"
		population.add_child(batch)
		batch.set_meta("source_asset", pose)
		batch.set_meta("placements", [{transform = Transform3D.IDENTITY, size = Vector3(1.8, 1.5, 4.4)}])
		width[pose] = ContactPatch.attach_field(field).mesh.get_aabb().size.z
		field.free()
	for pose: String in ContactPatch.Population.HUMAN_POSES:
		_check("the patch of a person who is %s is small" % pose, width[pose] < 0.4 * width.sedan, str(width))


func _check(what: String, ok: bool, detail := "") -> void:
	_checks += 1
	if not ok:
		_failures += 1
	print(("ok " if ok else "FAIL ") + what + ("" if detail.is_empty() else " " + detail))
