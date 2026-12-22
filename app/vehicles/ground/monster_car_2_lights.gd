## RCV-38: per-vehicle lamp materials and a bounded light rig for the supplied GLB.
## No simulation state, geometry or shared material is modified.
extends Node3D

const Lamps := preload("res://vehicles/ground/ground_lamps.gd")
const SceneLights := preload("res://render/lighting/scene_light_policy.gd")
const GROUPS := {
	"head": ["Faros"],
	"running": ["Faros_Diurna", "Faros_Direccional", "Marcadores_Ambar"],
	"auxiliary": ["LED_Frontal", "LED_Techo", "Focos_Antivuelco_LED", "Antiniebla_Lente"],
	"tail": ["Calaveras"],
	"neon": ["Neon_Lateral", "Neon_Frente_Cola", "Aleron_Gurney"],
	"accent": ["Carroceria_Casco", "Carroceria_Cabina", "Capo_Bulto", "Aleron_Aletas"],
}
const WHITE := Color(0.94, 0.965, 1.0)
const AUX_WHITE := Color(0.82, 0.91, 1.0)
const RED := Color(1.0, 0.012, 0.018)
const NEON := Color(0.12, 1.0, 0.028)
const LIGHT_BUDGET := 5

var _scene_light_revision := -1
var headlights: Array[SpotLight3D] = []
var _lights: Array[SpotLight3D] = []
var _auxiliary: SpotLight3D
var _underglow: SpotLight3D
var _stop_spill: SpotLight3D
var _groups := {}
var _group_energy := {}
var _body: MeshInstance3D
var _prepared := false
var _last_night := -1.0
var _last_heads := false
var _last_aux := false
var _last_neon := false
var _last_brake := false
var _last_visible := false
var _update_count := 0
var _material_writes := 0
var _material_count := 0


func prepare(visual: Dictionary) -> bool:
	if _prepared or not visual.get("root") is Node3D or not visual.get("_mesh_nodes") is Dictionary \
			or not visual.get("nodes") is Dictionary:
		return false
	var vehicle: Node3D = visual.root
	var meshes: Dictionary = visual._mesh_nodes
	# Validate the entire authored set before creating overrides or lights.
	for group: String in GROUPS:
		for mesh_name: String in GROUPS[group]:
			var mesh: Variant = meshes.get(mesh_name)
			if not mesh is MeshInstance3D or mesh.mesh == null or mesh.mesh.get_surface_count() == 0:
				return false
			for surface in mesh.mesh.get_surface_count():
				if not mesh.get_active_material(surface) is StandardMaterial3D:
					return false
	var anchors: Variant = visual.get("headlight_positions")
	if not anchors is Array or anchors.size() != 2:
		return false
	for point: Variant in anchors:
		if not point is Vector3 or not point.is_finite(): return false
	_body = visual.nodes.get("Body") as MeshInstance3D
	if _body == null: return false
	name = "MonsterCar2Lights"
	if get_parent() == null: vehicle.add_child(self)
	if get_parent() != vehicle: return false
	# A stock paint (render/vehicle_paint.gd) may recolour the neon; its tubes and ground wash follow it.
	var neon_color := NEON
	for mesh_name: String in GROUPS.neon:
		var neon_mesh := meshes[mesh_name] as MeshInstance3D
		for surface in neon_mesh.mesh.get_surface_count():
			var painted: Material = neon_mesh.get_active_material(surface)
			if painted.has_meta("vehicle_paint_emission"):
				neon_color = painted.get_meta("vehicle_paint_emission")
	# One material copy per source/group, not one copy per LED or per frame.
	for group: String in GROUPS:
		var materials: Array[StandardMaterial3D] = []
		var copies := {}
		for mesh_name: String in GROUPS[group]:
			var mesh := meshes[mesh_name] as MeshInstance3D
			for surface in mesh.mesh.get_surface_count():
				var source := mesh.get_active_material(surface) as StandardMaterial3D
				# Replacement shells can group opaque trim and glass with the
				# painted panel. Only authored emission belongs on the neon circuit.
				if group == "accent" and not source.emission_enabled:
					continue
				var key := source.get_instance_id()
				if not copies.has(key):
					var material := source.duplicate() as StandardMaterial3D
					material.emission_enabled = true
					material.emission_energy_multiplier = 0.0
					# Lens pigment stays visible with power off. Never darken the shell artwork.
					if group != "accent":
						material.albedo_color = source.albedo_color.darkened(0.76)
					match group:
						"head": material.emission = WHITE
						"tail": material.emission = RED.darkened(0.35)
						"neon": material.emission = neon_color
						"auxiliary":
							material.emission = Color(1.0, 0.50, 0.09) if mesh_name == "Antiniebla_Lente" else AUX_WHITE
						_:
							material.emission = source.emission if source.emission_enabled else source.albedo_color
					copies[key] = material
					materials.append(material)
					_material_count += 1
				mesh.set_surface_override_material(surface, copies[key])
		_groups[group] = materials
		_group_energy[group] = 0.0
	for i in 2:
		var position: Vector3 = anchors[i] + Vector3(0, 0, -0.008)
		headlights.append(Lamps.low_beam(self, "HeadLowBeam" + str(i), position, WHITE, 7.0))
	# Flattened GLB pivots are at the origin; anchors come from the vertex bounds.
	var roof := _center_in_vehicle(meshes.LED_Techo, vehicle)
	_auxiliary = Lamps.spot(self, "AuxiliaryRoofBeam", roof + Vector3(0, 0, -0.012),
		Vector3(0, -0.065, -1), AUX_WHITE, 11.0, 16.0, 22.0, 10.0)
	_auxiliary.spot_attenuation = 0.88
	var neon_center := _center_in_vehicle(meshes.Neon_Lateral, vehicle)
	_underglow = Lamps.spot(self, "NeonGroundWash", neon_center + Vector3(0, -0.008, 0),
		Vector3.DOWN, neon_color, 0.8, 78.0, 6.0, 4.0)
	# Calaveras also includes the cab stop strip. Centre the single spill on
	# the 39.5 mm tail clusters, just clear of the bumper 21 mm behind them.
	var stops: MeshInstance3D = meshes.Calaveras
	var bounds := vehicle.global_transform.affine_inverse() * stops.global_transform * stops.get_aabb()
	var rear := Vector3(bounds.get_center().x, bounds.position.y + 0.01975, bounds.end.z + 0.024)
	_stop_spill = Lamps.spot(self, "StopGroundWash", rear,
		Vector3(0, -0.65, 1), RED, 0.9, 65.0, 8.0, 4.0)
	_lights.assign(headlights)
	_lights.append_array([_auxiliary, _underglow, _stop_spill])
	_prepared = true
	observe({}, 0.0, true, false, true)
	return true


## Telemetry/input observer only. Brake lights work independently of the light switch.
## Unchanged accepted inputs perform no material or RenderingServer setter work.
func observe(controls: Dictionary, night_weight: float, heads: bool, auxiliary: bool, neon: bool) -> void:
	if not _prepared: return
	var night := clampf(night_weight, 0.0, 1.0) if is_finite(night_weight) else 0.0
	var brake := Lamps.braking(controls)
	var shown := _body.is_visible_in_tree()
	_last_night = night
	if _scene_light_revision == SceneLights.revision and heads == _last_heads and auxiliary == _last_aux \
			and neon == _last_neon and brake == _last_brake and shown == _last_visible:
		return
	_scene_light_revision = SceneLights.revision
	_last_heads = heads
	_last_aux = auxiliary
	_last_neon = neon
	_last_brake = brake
	_last_visible = shown
	_update_count += 1
	_set_group("head", 4.0 if heads else 0.0)
	_set_group("running", 1.15 if heads else 0.0)
	_set_group("auxiliary", 3.2 if auxiliary else 0.0)
	_set_group("tail", 3.5 if brake else 0.6 if heads else 0.0)
	_set_group("neon", 2.4 if neon else 0.0)
	_set_group("accent", 0.35 if neon else 0.0)
	for light in headlights: Lamps.power(light, 2.1 if heads and shown else 0.0)
	Lamps.power(_auxiliary, 3.2 if auxiliary and shown and SceneLights.admits_detail(2) else 0.0)
	Lamps.power(_underglow, 0.65 if neon and shown and SceneLights.admits_detail(4) else 0.0)
	Lamps.power(_stop_spill, (0.65 if brake else 0.07 if heads else 0.0) if shown and SceneLights.admits_detail(2) else 0.0)


func _set_group(group: String, energy: float) -> void:
	if _group_energy[group] == energy: return
	_group_energy[group] = energy
	for material: StandardMaterial3D in _groups[group]:
		material.emission_energy_multiplier = energy
		_material_writes += 1


func diagnostic_snapshot() -> Dictionary:
	var active := 0
	var shadowed := 0
	for light in _lights:
		if light.visible and light.light_energy > 0.0: active += 1
		if light.shadow_enabled: shadowed += 1
	return {"prepared": _prepared, "headlights_enabled": _last_heads, "auxiliary_enabled": _last_aux,
		"neon_enabled": _last_neon, "brake_lights": _last_brake, "body_visible": _last_visible,
		"night_weight": _last_night, "light_node_count": _lights.size(), "active_lights": active,
		"shadow_light_count": shadowed, "light_budget": LIGHT_BUDGET, "material_count": _material_count,
		"update_count": _update_count, "material_writes": _material_writes,
		"headlight_energy": headlights[0].light_energy if not headlights.is_empty() else 0.0,
		"auxiliary_energy": _auxiliary.light_energy if _auxiliary != null else 0.0,
		"neon_energy": _underglow.light_energy if _underglow != null else 0.0,
		"stop_energy": _stop_spill.light_energy if _stop_spill != null else 0.0,
		"group_emission": _group_energy.duplicate()}


static func _center_in_vehicle(mesh: MeshInstance3D, vehicle: Node3D) -> Vector3:
	return vehicle.to_local(mesh.to_global(mesh.get_aabb().get_center()))


## Only this activity's Environment; no global renderer or shared world settings change.
static func configure_environment(environment: Environment) -> void:
	if environment == null: return
	environment.glow_enabled = true
	environment.glow_intensity = 0.28
	environment.glow_bloom = 0.0
	environment.glow_hdr_threshold = 0.92
	environment.glow_hdr_scale = 0.3
