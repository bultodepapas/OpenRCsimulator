# UI-39: render-only Home backdrop models for vehicles with dedicated activities.
# Each is built by its activity's own visual builder, so Home shows exactly the delivered model; nothing here reads or
# advances a session, and no physics source is involved beyond the quad's pure data preparation (rotor layout).
# The dictionary mirrors the parts of an AirplaneBuilder model that Home uses: {root, aircraft_id, livery, vehicle}.
extends RefCounted

const LateScripts := preload("res://app_state/late_scripts.gd")
const VehiclePaint := preload("res://render/vehicle_paint.gd")
const Presentation := preload("res://ui/home_presentation.gd")
const InputMemo := preload("res://render/presentation_input_memo.gd")
const Roster := preload("res://app_state/vehicle_roster.gd")
const GroundCatalog := preload("res://vehicles/ground/vehicle_catalog.gd")
const AirshipCatalog := preload("res://vehicles/airship/airship_catalog.gd")
const MultirotorCatalog := preload("res://vehicles/multirotor/multirotor_catalog.gd")
## Each family loads its own model code when Home first shows or predicts one of its vehicles.
static var MultirotorData: GDScript:
	get: return LateScripts.fetch("res://physics/multirotor_data.gd")
static var MultirotorVisual: GDScript:
	get: return LateScripts.fetch("res://vehicles/multirotor/multirotor_visual.gd")
static var BoatVisual: GDScript:
	get: return LateScripts.fetch("res://vehicles/boat/visual.gd")
static var Heron: GDScript:
	get: return LateScripts.fetch("res://aircraft/heron_110_model.gd")
static var AirshipVisual: GDScript:
	get: return LateScripts.fetch("res://vehicles/airship/airship_visual.gd")
static var NeveModel: GDScript:
	get: return LateScripts.fetch("res://vehicles/ground/neve_360_model.gd")
static var SenderoModel: GDScript:
	get: return LateScripts.fetch("res://vehicles/ground/sendero_318_model.gd")
static var Mt8Model: GDScript:
	get: return LateScripts.fetch("res://vehicles/ground/mt8_model.gd")
static var MonsterCar2Model: GDScript:
	get: return LateScripts.fetch("res://vehicles/ground/monster_car_2_model.gd")
const BOAT_CRADLE := "res://assets/vehicles/boat/cradle.glb"


static func handles(id: String) -> bool:
	return Roster.is_activity(id)


## The model's GLB, for a worker preload before the main-thread build ("" when there is none to preload).
static func resource_path(id: String, skin := "") -> String:
	match Roster.family(id):
		Roster.GROUND:
			match id:
				"mt8-bisonte": return Mt8Model.SCENE
				"monster-car-2": return MonsterCar2Model.SCENE
				"sendero-318": return SenderoModel.SCENE
				"neve-360": return NeveModel.SCENE
		Roster.BOAT:
			return BoatVisual.MANTA_PATH if Roster.Manta.is_manta(id) else BoatVisual.MODEL_PATH
		Roster.FLOATPLANE:
			return Heron.ASSET
		Roster.GLIDER:
			return Roster.Glider.MODEL_PATH
		Roster.MULTIROTOR:
			return MultirotorVisual.MODEL_PATH
		Roster.AIRSHIP:
			return str(AirshipCatalog.SKINS[Roster.resolve_skin(id, skin)].model)
	return ""


static func _cradle_path(id: String) -> String:
	return BoatVisual.MANTA_STAND_PATH if Roster.Manta.is_manta(id) else BOAT_CRADLE


## Geometry installed by the activity adapter in addition to its main scene.
static func extra_scene_paths(id: String, paint := "", common_only := false) -> PackedStringArray:
	if id in Roster.BOAT_IDS:
		return PackedStringArray([_cradle_path(id)])
	if id == "monster-car-2":
		if common_only or not VehiclePaint.body_scene(id, paint).is_empty():
			return PackedStringArray([MonsterCar2Model.SUSPENSION_SCENE])
		return PackedStringArray([MonsterCar2Model.TRIM_SCENE, MonsterCar2Model.SUSPENSION_SCENE])
	return PackedStringArray()


## The parked model, or {} when it cannot be built (Home then reports the preview as failed).
static func build(id: String, skin := "") -> Dictionary:
	var root: Node3D = null
	var keep: Variant = null
	var wheel_contacts := PackedVector3Array()
	match Roster.family(id):
		Roster.GROUND:
			var entry: Dictionary = GroundCatalog.entry(id)
			var builder := load(str(entry.get("model_path", ""))) as Script
			var built: Dictionary = builder.call("build", Roster.resolve_skin(id, skin)) if builder != null else {}
			if not bool(built.get("ok", false)):
				push_warning("Home preview: %s" % built.get("error", "no RC car model"))
				return {}
			root = built.root
			if entry.get("tracked", false):
				builder.call("park_tracks", built)
				wheel_contacts = built.track_contacts
			else:
				for corner: String in builder.CORNERS:
					var wheel: MeshInstance3D = built.nodes[corner + "_WheelMesh"]
					var tire := Presentation.relative(root, wheel) * wheel.get_aabb()
					var contact := tire.get_center()
					contact.y = tire.position.y
					wheel_contacts.append(contact)
		Roster.BOAT:
			var cradle := load(_cradle_path(id)) as PackedScene
			if cradle == null:
				return {}
			var boat: Node3D = BoatVisual.new()
			boat.vehicle_id = id
			boat.skin = Roster.resolve_skin(id, skin)
			boat.add_child(cradle.instantiate())
			if not boat.build():
				boat.free()
				return {}
			root = boat
		Roster.GLIDER:
			root = Roster.Glider.build(skin).get("root")
		Roster.FLOATPLANE:
			var installed := InputMemo.aircraft_data("res://data/floatplanes/" + id.replace("-", "_") + ".json")
			if not installed.ok:
				return {}
			root = Heron.build_installed(id, installed.model.propulsion, skin).get("root")
		Roster.MULTIROTOR:
			var loaded: Dictionary = MultirotorData.load_file(MultirotorCatalog.DATA_PATH)
			var prepared: Dictionary = MultirotorData.prepare(loaded.data, str(loaded.sha256)) if loaded.get("ok", false) else {}
			var visual: RefCounted = MultirotorVisual.new()
			# The parked quad never spins. Keep its blades, avoiding four unused profiles and blur mesh/material sets.
			if not prepared.get("ok", false) or not visual.build(prepared.prepared, MultirotorVisual.MODEL_PATH, false, false, skin):
				push_warning("Home preview: the FPV quad model could not be built %s" % visual.error)
				if visual.root != null: visual.root.free()
				return {}
			root = visual.root
			keep = visual
		Roster.AIRSHIP:
			var presentation: Variant = _airship_presentation()
			var visual: RefCounted = AirshipVisual.new()
			if not presentation is Dictionary or not visual.build(presentation, Roster.resolve_skin(id, skin)):
				push_warning("Home preview: the RC blimp model could not be built %s" % visual.error)
				if visual.root != null: visual.root.free()
				return {}
			root = visual.root
			keep = visual
	if root == null:
		return {}
	root.set_meta("aircraft_id", id)
	return {root = root, aircraft_id = id, livery = skin, vehicle = Roster.family(id), visual = keep,
		wheel_contacts = wheel_contacts, paint_motion = keep.paint_motion if keep != null and Roster.family(id) == Roster.AIRSHIP else null}


## The five-metre blimp has no worktop contacts.
static func prepare(model: Dictionary, bounds: AABB) -> Dictionary:
	if model.vehicle == Roster.FLOATPLANE:
		# The water rudders hang below the keels. Settle the parked airplane
		# on the lower hull of its visible geometry, keeping the wings level.
		return Presentation.prepare(model, true)
	var contacts := PackedVector3Array()
	if model.vehicle == Roster.GROUND:
		contacts = model.wheel_contacts
	elif model.vehicle == Roster.BOAT:
		# The GLB supplies the four physical soles for placement and contact shadows.
		for foot: Node3D in model.root.find_children("foot_*", "Node3D", true, false):
			contacts.append(Presentation.relative(model.root, foot).origin)
	elif model.vehicle in [Roster.GLIDER, Roster.MULTIROTOR] and bounds.has_volume():
		# The belly runner and bottom plate straddle the model origin.
		# Use the visible underside for height without reading back the meshes or fitting the LED quads.
		contacts.append(Vector3(0.0, bounds.position.y, 0.0))
	return {bounds = bounds, alignment = Basis.IDENTITY, lift = -bounds.position.y + 0.005,
		contacts = contacts, grounded = true}


static func _airship_presentation() -> Variant:
	var file := FileAccess.open(AirshipCatalog.DATA_PATH, FileAccess.READ)
	var parsed: Variant = JSON.parse_string(file.get_as_text()) if file != null else null
	return parsed.get("presentation") if parsed is Dictionary else null
