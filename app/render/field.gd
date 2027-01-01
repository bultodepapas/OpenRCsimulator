# L5: render only validated openrc-field v1 data. No camera, aircraft or simulation state.
extends RefCounted

const Atmosphere = preload("res://render/atmosphere.gd")
const Frames = preload("res://render/frames.gd")
const FieldLightData = preload("res://render/world/field_lights.gd")
const FieldDetailPreferences := preload("res://render/field_detail_preferences.gd")
const Treeline = preload("res://render/treeline.gd")
const TreelineGround := preload("res://render/treeline_ground.gd")
const FieldTreeDetail = preload("res://render/field_tree_detail.gd")
const FpvFieldTrees = preload("res://render/fpv_field_trees.gd")
const SceneDetail = preload("res://render/scene_detail.gd")
const Ground = preload("res://render/ground.gd")
const WornGroundMaterial = preload("res://render/worn_ground_material.gd")
const NearGrass = preload("res://render/near_grass.gd")
const ImportedNearGrass = preload("res://scenery/imported_near_grass.gd")
const RunwayMeadow = preload("res://scenery/runway_meadow.gd")
const LakeWorld = preload("res://render/lake/lake_world.gd")
const Horizon = preload("res://render/horizon.gd")
const HORIZON_NEAR_RADIUS_M := 800.0
const HORIZON_SECTORS := 16
const PilotStation = preload("res://render/pilot_station.gd")
const FlightlineBarrier = preload("res://render/flightline_barrier.gd")
const FieldProjectedShadows = preload("res://render/field_projected_shadows.gd")
const ContactPatch = preload("res://render/contact_patch.gd")
const ShadowFieldPolicy = preload("res://render/shadow_field_policy.gd")
const FlightCueShadows = preload("res://render/flight_cue_shadows.gd")
const Windsock = preload("res://render/windsock.gd")
const Scenery = preload("res://scenery/scenery.gd") # SC-02a: on by default; explicit scenery-off remains a no-op.
const PeopleGaze = preload("res://scenery/people_gaze.gd")
const LandscapeOptions = preload("res://render/landscape_upgrade/options.gd")
const Valley := preload("res://render/landscape_upgrade/valley.gd")
const DistantRidges = preload("res://render/landscape_upgrade/ridges.gd")
const Countryside = preload("res://render/landscape_upgrade/countryside.gd")
const River = preload("res://render/landscape_upgrade/river.gd")
const RcTrackField = preload("res://render/rc_track_field.gd")
const RaceVenueView = preload("res://render/race_venue/race_venue_view.gd")
const PropertyView = preload("res://render/property/property_view.gd")
const Skyline = preload("res://render/sun/skyline.gd")
const GroundTiles = preload("res://render/ground_tiles.gd")
# Legacy fallback separation only; ordinary fields paint their surfaces in the rough ground pass.
const SURFACE_LIFT: Dictionary = {"rough": 0.0, "mown": 0.015, "runway": 0.03, "rotorpad": 0.015}
const GROUND_SUBDIVISIONS := 63
## A checkpoint draws a frame, so batch deterministic scenery units into bounded CPU chunks.
## One indivisible unit may exceed this budget; large subsystems are isolated by stage.
const SCENERY_BUILD_BUDGET_USEC := 16000
static var _default_light_exclusions_loaded := false
static var _default_light_exclusions_cache: Array[Dictionary] = []


enum _BuildPhase {
	GROUND_SETUP,
	GROUND_SURFACES,
	TREES,
	FLIGHT_CUES,
	SCENERY_RESOLVE,
	SCENERY_ATTACH,
	LAKE_ATTACH,
	RC_TRACK,
	RACE_VENUE,
	CUE_SHADOWS,
	POPULATION,
	NEAR_GRASS,
	DISTANT_RIDGES,
	COUNTRYSIDE,
	CLUB_PROPERTY,
	PROJECTED_SHADOWS,
	FIELD_READY,
	DONE,
}


class _BuildContext:
	extends RefCounted
	var field: Dictionary
	var lighting: Dictionary
	var extra_grass_exclusions: Array
	var result: Node3D
	var phase: int = 0
	var work_usec: int = 0
	var grass: ShaderMaterial
	var materials: Array[ShaderMaterial] = []
	var surface_index: int = 0
	var object_index: int = 0
	var cue_index: int = 0
	var trees_initialized: bool = false
	var front_azimuth: float = 0.0
	var tree_half_angle: float = 0.0
	var flight_cues: Array
	var player_station: Node3D
	var standalone_ambience := true
	var scenery_options: Dictionary
	var scenery_build: Variant
	var scenery_started: bool = false
	var lake: Dictionary
	var scenery_node: Node3D
	var exclusions: Array
	var field_light_exclusions: Array[Dictionary] = []
	var build_ridges: bool = false
	var build_countryside: bool = false
	var rc_track: Dictionary
	var race_venue := {} # DR-42: the installed race ground's record.
	var club_property := {} # SC-26: the installed club land's record.
	var external_circuit := false # Ground vehicles attach their own full-resolution road.
	var camera_local_trees := false
	var use_stock_ground := true
	## SUN-09: meshes whose geometry the eye's skyline reads, captured behind the loading screen.
	var skyline_nodes: Array[MeshInstance3D] = []
	var skyline_transforms: Array[Transform3D] = []
	var home_view := false
	var reads: Scenery.HomeReads
	var meadow: RunwayMeadow.LayoutJob
	var meadow_masks: Array[Dictionary] = []
	var skyline_collected := false
	var skyline_index := 0

	func _init(field_input: Dictionary, lighting_input: Dictionary, extra_input: Array,
			rc_track_input: Dictionary = {}) -> void:
		var started := Time.get_ticks_usec()
		# The ground, scenery gravel and lake bank materials below read the ground global.
		FieldDetailPreferences.ensure_ground_global()
		field = field_input.duplicate(true)
		lighting = lighting_input.duplicate(true)
		extra_grass_exclusions = extra_input.duplicate(true)
		rc_track = rc_track_input.duplicate(true)
		flight_cues = field.get("flight_cues", [])
		result = Node3D.new()
		result.name = "Field"
		work_usec = Time.get_ticks_usec() - started


## Synchronous builder: drain the exact same ordered steps as build_staged without yielding or workers.
## `rc_track`: the airplane flight's RC-TRACK circuit (scenery/rc_track_option.gd), or {} for none.
static func build(field: Dictionary, lighting: Dictionary = {}, extra_grass_exclusions: Array = [],
		rc_track: Dictionary = {}, camera_local_trees := false, use_stock_ground := true, standalone_ambience := true, home_view := false,
		external_circuit := false) -> Node3D:
	var context := _BuildContext.new(field, lighting, extra_grass_exclusions, rc_track)
	context.external_circuit = external_circuit
	context.camera_local_trees = camera_local_trees
	context.use_stock_ground = use_stock_ground
	context.standalone_ambience = standalone_ambience
	context.home_view = home_view
	while context.phase != _BuildPhase.DONE:
		var started_usec: int = Time.get_ticks_usec()
		var stage: String = _next_build_stage(context)
		if stage.is_empty():
			break
		_advance_build(context)
		context.work_usec += Time.get_ticks_usec() - started_usec
	context.result.set_meta("field_build_ms", float(context.work_usec) / 1000.0)
	return context.result


## Staged builder: each callback labels and gates the next chunk. Returning false frees the detached partial field.
static func build_staged(field: Dictionary, lighting: Dictionary = {}, extra_grass_exclusions: Array = [],
		checkpoint: Callable = Callable(), rc_track: Dictionary = {}, use_stock_ground := true,
		camera_local_trees := false, standalone_ambience := true, home_view := false,
		external_circuit := false) -> Node3D:
	var context := _BuildContext.new(field, lighting, extra_grass_exclusions, rc_track)
	context.external_circuit = external_circuit
	context.camera_local_trees = camera_local_trees
	context.use_stock_ground = use_stock_ground
	context.standalone_ambience = standalone_ambience
	context.home_view = home_view
	while context.phase != _BuildPhase.DONE:
		var selection_started_usec: int = Time.get_ticks_usec()
		var stage: String = _next_build_stage(context)
		var selection_usec: int = Time.get_ticks_usec() - selection_started_usec
		if stage.is_empty():
			break
		if checkpoint.is_valid():
			var keep_going: Variant = await checkpoint.call(stage)
			if not (keep_going is bool and keep_going):
				if context.reads != null: await context.reads.cancel()
				if context.meadow != null: await RunwayMeadow.finish_layout(context.meadow, true)
				if context.scenery_build != null:
					Scenery.cancel_build(context.scenery_build)
					context.scenery_build = null
				var partial: Node3D = context.result
				context.result = null
				partial.free()
				return null
		var work_started_usec: int = Time.get_ticks_usec()
		if context.phase == _BuildPhase.SCENERY_ATTACH and not context.scenery_started and home_view \
				and checkpoint.is_valid() and OS.get_processor_count() > 1 and context.field.get("id") == "default":
			context.reads = Scenery.HomeReads.new()
		if (context.reads != null and context.scenery_build != null and context.reads.waiting(context.scenery_build)) \
				or (context.phase == _BuildPhase.NEAR_GRASS and context.meadow != null and context.meadow.pending()):
			context.work_usec += selection_usec + Time.get_ticks_usec() - work_started_usec
			await Engine.get_main_loop().process_frame
			continue # Recheck cancellation before admitting more work.
		if context.meadow != null and context.phase == _BuildPhase.NEAR_GRASS:
			await RunwayMeadow.finish_layout(context.meadow)
		_advance_build(context)
		context.work_usec += selection_usec + Time.get_ticks_usec() - work_started_usec
	context.result.set_meta("field_build_ms", float(context.work_usec) / 1000.0)
	return context.result


## Resolves transitions that have no work so the callback labels the next chunk before it starts.
static func _next_build_stage(context: _BuildContext) -> String:
	while context.phase != _BuildPhase.DONE:
		match context.phase:
			_BuildPhase.GROUND_SETUP:
				if not context.use_stock_ground:
					context.phase = _BuildPhase.TREES
					continue
				return "Field ground"
			_BuildPhase.GROUND_SURFACES:
				while context.surface_index < context.field.surfaces.size():
					var surface: Dictionary = context.field.surfaces[context.surface_index]
					if context.result.get_meta("surfaces_consolidated", false) and surface.type != "rough":
						context.surface_index += 1
						continue
					return "Field ground"
				context.phase = _BuildPhase.TREES
				continue
			_BuildPhase.TREES:
				if not context.trees_initialized or context.object_index < context.field.objects.size():
					return "Field trees"
				context.phase = _BuildPhase.FLIGHT_CUES
				continue
			_BuildPhase.FLIGHT_CUES:
				if context.cue_index < context.flight_cues.size():
					return "Flight cues"
				return "Finishing flight cues"
			_BuildPhase.SCENERY_RESOLVE:
				return "Resolving field scenery"
			_BuildPhase.SCENERY_ATTACH:
				return "Building field scenery"
			_BuildPhase.LAKE_ATTACH:
				return "Building field lake"
			_BuildPhase.RC_TRACK:
				if not context.rc_track.is_empty() and not context.external_circuit:
					return "RC car circuit"
				context.phase = _BuildPhase.RACE_VENUE
				continue
			_BuildPhase.RACE_VENUE:
				if not context.race_venue.is_empty():
					return "Drone race ground"
				context.phase = _BuildPhase.CUE_SHADOWS
				continue
			_BuildPhase.CUE_SHADOWS:
				return "Flight cue shadows"
			_BuildPhase.POPULATION:
				return "Preparing field vegetation"
			_BuildPhase.NEAR_GRASS:
				if not context.use_stock_ground:
					context.phase = _BuildPhase.DISTANT_RIDGES
					continue
				return "Near grass"
			_BuildPhase.DISTANT_RIDGES:
				context.build_ridges = LandscapeOptions.enabled() and context.field.get("id", "") == "default"
				if context.build_ridges:
					return "Distant ridges"
				context.phase = _BuildPhase.COUNTRYSIDE
				continue
			_BuildPhase.COUNTRYSIDE:
				context.build_countryside = _countryside_layout_is_present(context)
				if context.build_countryside:
					return "Countryside"
				context.phase = _BuildPhase.CLUB_PROPERTY
				continue
			_BuildPhase.CLUB_PROPERTY:
				if not context.club_property.is_empty():
					return "Hedges and fences"
				context.phase = _BuildPhase.PROJECTED_SHADOWS
				continue
			_BuildPhase.PROJECTED_SHADOWS:
				return "Projected shadows"
			_BuildPhase.FIELD_READY:
				return "Attaching landscape"
	return ""


## Executes exactly one chunk selected by _next_build_stage; no await or worker runs here.
static func _advance_build(context: _BuildContext) -> void:
	match context.phase:
		_BuildPhase.GROUND_SETUP:
			_build_ground_setup(context)
			context.phase = _BuildPhase.GROUND_SURFACES
		_BuildPhase.GROUND_SURFACES:
			var surface: Dictionary = context.field.surfaces[context.surface_index]
			context.surface_index += 1
			_build_ground_surface(context, surface)
		_BuildPhase.TREES:
			if not context.trees_initialized:
				context.front_azimuth = Treeline.front_azimuth_deg(context.field)
				context.tree_half_angle = FieldDetailPreferences.tree_half_angle(float(SceneDetail.profile().field_tree_half_angle_deg))
				context.trees_initialized = true
			if context.object_index < context.field.objects.size():
				var object_data: Dictionary = context.field.objects[context.object_index]
				context.object_index += 1
				if context.camera_local_trees:
					var forest := FpvFieldTrees.new()
					forest.build(object_data, context.field.pilot, SceneDetail.level())
					context.result.add_child(forest)
					return
				var cards := Treeline.build(object_data, context.field.pilot, context.front_azimuth, context.tree_half_angle)
				FieldDetailPreferences.register_tree(cards)
				context.result.add_child(cards)
				var detail := FieldTreeDetail.build(object_data, context.field.pilot,
					context.front_azimuth, context.tree_half_angle)
				if detail.get_child_count() > 0:
					FieldDetailPreferences.register_tree(detail)
					context.result.add_child(detail)
				else:
					detail.free()
			else:
				context.phase = _BuildPhase.FLIGHT_CUES
		_BuildPhase.FLIGHT_CUES:
			if context.cue_index < context.flight_cues.size():
				var cue: Dictionary = context.flight_cues[context.cue_index]
				context.cue_index += 1
				if cue.type == "pilot_station":
					context.player_station = PilotStation.build(cue)
					context.result.add_child(context.player_station)
				elif cue.type == "flightline_barrier":
					context.result.add_child(FlightlineBarrier.build(cue))
				else:
					context.result.add_child(Windsock.build(cue))
			else:
				# Cache only this field's wind cues; frame updates never scan the scenery tree.
				var wind_cues: Array[Node3D] = []
				for cue: Dictionary in context.flight_cues:
					if cue.type == "windsock":
						wind_cues.append(context.result.get_node(str(cue.id)) as Node3D)
				context.result.set_meta("wind_cues", wind_cues)
				context.phase = _BuildPhase.SCENERY_RESOLVE
		_BuildPhase.SCENERY_RESOLVE:
			context.scenery_options = Scenery.options()
			context.scenery_options.home_view = context.home_view
			context.scenery_options.rc_track = context.rc_track
			context.scenery_options.audio = context.standalone_ambience and context.scenery_options.audio
			# A single detached mask list feeds scenery, the staged meadow and the synchronous fallback.
			context.extra_grass_exclusions.append_array(RcTrackField.grass_exclusions(context.rc_track))
			context.race_venue = Scenery.race_venue(context.field, context.scenery_options)
			context.extra_grass_exclusions.append_array(RaceVenueView.grass_exclusions(context.race_venue))
			context.club_property = Scenery.property(context.field, context.scenery_options)
			context.extra_grass_exclusions.append_array(PropertyView.grass_exclusions(context.club_property))
			if str(context.field.get("id", "")) == "default":
				context.field_light_exclusions = _default_field_light_exclusions()
			var lake_resolution: Dictionary = LakeWorld.resolve(context.field, context.scenery_options)
			if not lake_resolution.ok:
				push_error("lake: " + "; ".join(lake_resolution.errors))
				context.result.set_meta("lake_error", "; ".join(lake_resolution.errors))
			context.lake = lake_resolution.lake
			if not context.lake.is_empty():
				# Unsplit fallback geometry must not cast a solid lid over the excavated bank and bed.
				for surface: Dictionary in context.field.surfaces:
					if surface.type == "rough":
						var turf := context.result.get_node(surface.id) as MeshInstance3D
						if turf.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_OFF:
							continue
						turf.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
						for tile: Node in turf.find_children("*_tile_*", "MeshInstance3D", false, false):
							(tile as MeshInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			context.phase = _BuildPhase.SCENERY_ATTACH
		_BuildPhase.SCENERY_ATTACH:
			var started := Time.get_ticks_usec()
			if not context.scenery_started:
				context.scenery_started = true
				context.scenery_build = Scenery.begin_attach(context.field, context.lighting, context.lake,
					context.extra_grass_exclusions + context.field_light_exclusions,
					context.scenery_options)
				if context.scenery_build == null:
					context.phase = _BuildPhase.LAKE_ATTACH
					return
				if context.reads != null and context.use_stock_ground \
						and context.scenery_options.get("runway_meadow", true):
					context.meadow_masks = ImportedNearGrass.exclusions_for(context.scenery_build.scenery, context.lake)
					context.meadow_masks.append_array(context.extra_grass_exclusions)
					context.meadow_masks.append_array(context.field_light_exclusions)
					# _attach_companion_stations adds these same validated bays to the
					# field later. Include their footprints in the detached job now.
					var meadow_field := context.field.duplicate()
					if context.player_station != null:
						meadow_field.flight_cues = context.flight_cues.duplicate()
						meadow_field.flight_cues.append_array(context.scenery_build.scenery.get("pilot_stations", []))
					context.meadow = RunwayMeadow.prepare_layout(_turf(context, meadow_field),
						str(context.scenery_options.quality), context.meadow_masks)
				if Time.get_ticks_usec() - started >= SCENERY_BUILD_BUDGET_USEC:
					return
			var stage: String = Scenery.next_build_stage(context.scenery_build)
			while not Scenery.build_finished(context.scenery_build):
				Scenery.advance_build(context.scenery_build)
				if context.reads != null and context.reads.waiting_for_fleet(context.scenery_build):
					break
				if Time.get_ticks_usec() - started >= SCENERY_BUILD_BUDGET_USEC \
						or Scenery.next_build_stage(context.scenery_build) != stage:
					break
			if Scenery.build_finished(context.scenery_build):
				var attached_scenery: Node3D = Scenery.take_build(context.scenery_build)
				if WornGroundMaterial.enabled() and str(context.field.get("id", "")) == "default" and not bool(context.scenery_options.get("file_explicit", false)):
					WornGroundMaterial.bind(attached_scenery, context.grass)
				context.result.add_child(attached_scenery)
				var wind_cues: Array = context.result.get_meta("wind_cues", [])
				wind_cues.append_array(attached_scenery.get_meta("flag_cues", []))
				context.result.set_meta("wind_cues", wind_cues)
				context.scenery_build = null
				context.reads = null
				context.phase = _BuildPhase.LAKE_ATTACH
		_BuildPhase.LAKE_ATTACH:
			var lake_node := LakeWorld.attach(context.result, context.field, context.grass, context.lake,
				context.lighting, bool(context.scenery_options.audio))
			if lake_node != null:
				context.materials.append_array(lake_node.get_meta("lighting_materials"))
			context.phase = _BuildPhase.RC_TRACK
		_BuildPhase.RC_TRACK:
			# RC-TRACK: before the grass phases, so its dirt band joins every grass and meadow mask.
			var circuit: Node3D = RcTrackField.build(context.field, context.rc_track, context.lake, context.grass)
			if circuit != null:
				context.result.add_child(circuit)
				context.result.set_meta("rc_track_identity", circuit.get_meta("rc_track_identity"))
				if circuit.has_meta("lighting_material"):
					context.materials.append(circuit.get_meta("lighting_material") as ShaderMaterial)
			context.phase = _BuildPhase.RACE_VENUE
		_BuildPhase.RACE_VENUE:
			var race_ground := RaceVenueView.build(context.field, context.race_venue)
			if race_ground != null:
				context.result.add_child(race_ground)
			context.phase = _BuildPhase.CUE_SHADOWS
		_BuildPhase.CUE_SHADOWS:
			context.scenery_node = context.result.get_node_or_null("Scenery") as Node3D
			_attach_companion_stations(context)
			if not context.flight_cues.is_empty():
				context.result.add_child(FlightCueShadows.build(context.flight_cues, context.lighting.has("solar")))
			context.phase = _BuildPhase.POPULATION
		_BuildPhase.POPULATION:
			# SC-HUM-03: low scenery quality keeps the population static.
			if context.scenery_node != null and str(context.scenery_options.quality) != "low":
				var gaze: RefCounted = PeopleGaze.from_population(
					context.scenery_node.get_node_or_null("Population") as Node3D)
				if gaze != null:
					context.result.set_meta("people_gaze", gaze)
			context.exclusions = context.scenery_node.get_meta("grass_exclusions", []) \
				if context.scenery_node != null else []
			context.exclusions = context.exclusions.duplicate()
			context.exclusions.append_array(context.extra_grass_exclusions)
			context.exclusions.append_array(context.field_light_exclusions)
			context.phase = _BuildPhase.NEAR_GRASS
		_BuildPhase.NEAR_GRASS:
			var near_grass: Node3D
			if context.scenery_node != null and context.field.id == "default":
				var masks := context.meadow_masks
				if context.meadow == null:
					masks = ImportedNearGrass.exclusions_for(context.scenery_node.get_meta("source_definition", {}), context.lake)
					masks.append_array(context.extra_grass_exclusions)
					masks.append_array(context.field_light_exclusions)
				near_grass = ImportedNearGrass.build(_turf(context, context.field),
					str(context.scenery_options.quality), masks)
				# L11a-R3: optional graphics setting (Settings > Graphics > Runway meadow).
				if bool(context.scenery_options.get("runway_meadow", true)):
					context.result.add_child(RunwayMeadow.build(_turf(context, context.field),
						str(context.scenery_options.quality), masks))
			else:
				near_grass = NearGrass.build(context.field, context.grass, context.exclusions)
			context.result.add_child(near_grass)
			if near_grass.has_meta("lighting_material"):
				context.materials.append(near_grass.get_meta("lighting_material") as ShaderMaterial)
			context.phase = _BuildPhase.DISTANT_RIDGES
		_BuildPhase.DISTANT_RIDGES:
			if context.build_ridges:
				var ridges := DistantRidges.build(context.lighting)
				context.result.add_child(ridges)
				var material := ridges.get_meta("lighting_material") as ShaderMaterial
				context.materials.append(material)
				Valley.attach(context.result, material)
			context.phase = _BuildPhase.COUNTRYSIDE
		_BuildPhase.COUNTRYSIDE:
			if context.build_countryside:
				var countryside := Countryside.build(context.lighting)
				context.result.add_child(countryside)
				if countryside.has_meta("lighting_material"):
					context.materials.append(countryside.get_meta("lighting_material") as ShaderMaterial)
				var river := River.build(context.lighting)
				context.result.add_child(river)
				for mat: ShaderMaterial in river.get_meta("lighting_materials", []):
					context.materials.append(mat)
			context.phase = _BuildPhase.CLUB_PROPERTY
		_BuildPhase.CLUB_PROPERTY:
			var fields := context.result.get_node_or_null("Countryside")
			var land := PropertyView.build(context.club_property, str(context.scenery_options.quality), context.lighting,
				fields.get_meta("lighting_material") if fields != null and fields.has_meta("lighting_material") else null)
			if land != null:
				context.result.add_child(land)
				if land.has_meta("lighting_material"):
					context.materials.append(land.get_meta("lighting_material") as ShaderMaterial)
			context.phase = _BuildPhase.PROJECTED_SHADOWS
		_BuildPhase.PROJECTED_SHADOWS:
			_attach_treeline_ground(context)
			FieldProjectedShadows.attach(context.result, context.field, context.lighting, context.materials)
			ShadowFieldPolicy.attach(context.result, context.field)
			ContactPatch.attach_field(context.result)
			context.result.set_meta("lighting_materials", context.materials)
			context.result.set_meta("lighting_snapshot", context.lighting.duplicate(true))
			# Home uses a lens and never requests the pilot eye skyline.
			context.phase = _BuildPhase.DONE if context.home_view else _BuildPhase.FIELD_READY
		_BuildPhase.FIELD_READY:
			# SUN-09: read each mesh the eye's skyline needs now, behind the loading screen, in chunks under the
			# scenery work budget. In flight those renderer read-backs cost 13–20 ms frames on Forward+ (2026-11-26).
			if not context.skyline_collected:
				_collect_skyline_meshes(context.result, Transform3D.IDENTITY, context)
				context.skyline_collected = true
			else:
				var started := Time.get_ticks_usec()
				while context.skyline_index < context.skyline_nodes.size():
					Skyline.capture_source(context.skyline_nodes[context.skyline_index],
						context.skyline_transforms[context.skyline_index])
					context.skyline_index += 1
					if Time.get_ticks_usec() - started >= SCENERY_BUILD_BUDGET_USEC:
						break
			if context.skyline_index >= context.skyline_nodes.size():
				context.phase = _BuildPhase.DONE


## The visible mesh instances under `node`, with their transforms relative to the (detached) field root. SubViewports
## render their own worlds and are skipped, as the skyline skips them.
static func _collect_skyline_meshes(node: Node, parent: Transform3D, context: _BuildContext) -> void:
	if node is Viewport:
		return
	var relative := parent
	if node is Node3D:
		if not (node as Node3D).visible:
			return
		relative = parent * (node as Node3D).transform
		if node is MeshInstance3D and (node as MeshInstance3D).mesh != null:
			context.skyline_nodes.append(node as MeshInstance3D)
			context.skyline_transforms.append(relative)
	for child in node.get_children():
		_collect_skyline_meshes(child, relative, context)


static func _attach_companion_stations(context: _BuildContext) -> void:
	if context.player_station == null or context.scenery_node == null:
		return
	var scenery: Dictionary = context.scenery_node.get_meta("source_definition")
	var bays: Array = scenery.get("pilot_stations", [])
	if bays.is_empty():
		return
	var line := Node3D.new()
	line.name = "CompanionStations"
	context.result.add_child(line, true)
	for cue: Dictionary in bays:
		var station := context.player_station.duplicate() as Node3D
		station.name = str(cue.id).get_file()
		station.position = Frames.ned_to_render([cue.north, cue.east, 0.0])
		line.add_child(station)
		# This detached field copy feeds both grass paths and the existing shadow policy.
		var visual_cue := cue.duplicate()
		visual_cue.id = str(context.result.get_path_to(station))
		context.flight_cues.append(visual_cue)


## SC-26: the field as the small ground plants see it. A club with its own land mows the ground that it flies from.
static func _turf(context: _BuildContext, field: Dictionary) -> Dictionary:
	return field if context.club_property.is_empty() else field.merged({mown = true})


static func _countryside_layout_is_present(context: _BuildContext) -> bool:
	if not LandscapeOptions.enabled() or context.scenery_node == null \
			or context.field.get("id", "") != "default":
		return false
	var definition: Dictionary = context.scenery_node.get_meta("source_definition", {})
	for group: Dictionary in definition.get("groups", []):
		if group.get("id") == "countryside-hamlet":
			return true
	return false


# By this stage the ground copies, circuit and optional farm surfaces all exist.
static func _attach_treeline_ground(context: _BuildContext) -> void:
	if context.grass == null or context.field.objects.is_empty():
		return
	# The field contract permits one treeline. Its root owns the pilot offset.
	var grove: Dictionary = context.field.objects[0]
	if grove.positions.is_empty():
		return
	var trees := context.result.get_node(NodePath(grove.id)) as Node3D
	var targets: Array[ShaderMaterial] = []
	for material in context.materials:
		if material.shader == Atmosphere.GROUND_SHADER or material.shader == Countryside.SHADER:
			targets.append(material)
	var cover := TreelineGround.new()
	cover.setup(trees, grove.positions, targets, context.build_countryside)
	context.result.add_child(cover)


static func _build_ground_setup(context: _BuildContext) -> void:
	# L9c: one ground pass for contained flat rectangles; retain legacy geometry for other valid fields.
	context.grass = Ground.grass_material(context.lighting)
	# The default club's mowing and taxi detail is presentation only. Field surfaces and contact stay authoritative.
	context.grass.set_shader_parameter("club_field_detail", str(context.field.get("id", "")) == "default")
	if str(context.field.get("id", "")) == "default":
		# L9b-R1: the retained procedural tile reads as fine turf, rather than metre-wide blotches.
		context.grass.set_shader_parameter("tile_m", 1.5)
		# Reuse the bundled CC0 grass maps at walking distance; the shader fades them before the flight view.
		var grass_detail := load("res://render/grass_ground_material.gd")
		grass_detail.configure(context.grass)
	context.materials.append(context.grass)
	var station := Frames.ned_to_render([context.field.pilot.north, context.field.pilot.east, 0.0])
	context.grass.set_shader_parameter("pilot_xz", Vector2(station.x, station.z)) # Phase 2: the macro tone is pinned here
	var consolidated: bool = Ground.configure_surfaces(context.grass, context.field.surfaces)
	context.result.set_meta("surfaces_consolidated", consolidated)


static func _build_ground_surface(context: _BuildContext, surface: Dictionary) -> void:
	if context.result.get_meta("surfaces_consolidated", false) and surface.type != "rough":
		return
	var mesh_instance: MeshInstance3D = MeshInstance3D.new()
	mesh_instance.name = surface.id
	mesh_instance.layers |= Ground.MARK_RECEIVER_LAYER
	var plane: PlaneMesh = PlaneMesh.new()
	plane.size = Vector2(surface.length_east_west, surface.width_north_south)
	if surface.type == "rough":
		# G-1: a 40 km plane of two triangles interpolates depth badly once clipped and hid the 3 cm runway in raised
		# views (SC-01: 4 of 12 views at 30 m). 64 × 64 quads (8,192 triangles, one draw) fix it with margin.
		plane.subdivide_width = GROUND_SUBDIVISIONS
		plane.subdivide_depth = GROUND_SUBDIVISIONS
	mesh_instance.mesh = plane
	# L7: replace the default footprint, never stack hills over the old plane. Small/custom rectangles
	# retain L5's flat contract. No collision or simulation heights are introduced by this renderer.
	var far_sectors: Array = []
	var near_tiles: Array = []
	var flat_disc := false
	if surface.type == "rough" and plane.size == Vector2(40000.0, 40000.0):
		# The near disc stays on this node; far sectors become children below (_add_horizon_sectors).
		var pieces: Dictionary = Horizon.split_far(HORIZON_NEAR_RADIUS_M, HORIZON_SECTORS)
		if not pieces.is_empty() and pieces.inner != null:
			mesh_instance.mesh = pieces.inner
			# Check the whole disc before tiling. Godot pads zero-height bounds by 0.00001 m.
			flat_disc = mesh_instance.mesh.get_aabb().size.y < 0.0001
			far_sectors = pieces.sectors
			var cut: Dictionary = GroundTiles.split(pieces.inner) if GroundTiles.needed() else {}
			if not cut.is_empty():
				mesh_instance.mesh = cut.outer
				near_tiles = cut.tiles
		else:
			mesh_instance.mesh = Horizon.mesh()
	mesh_instance.position = Frames.ned_to_render([surface.center_north, surface.center_east,
		-float(SURFACE_LIFT[surface.type])])
	var half := Vector2(surface.length_east_west, surface.width_north_south) / 2.0
	mesh_instance.material_override = context.grass if surface.type == "rough" else Ground.surface_material(
		context.grass, surface.type, Vector2(mesh_instance.position.x, mesh_instance.position.z), half)
	if not context.materials.has(mesh_instance.material_override):
		context.materials.append(mesh_instance.material_override as ShaderMaterial)
	_add_horizon_sectors(mesh_instance, far_sectors)
	# Children copy the cast setting. Keep the hills casting, then make the flat
	# disc and its lamp tiles receive-only to prevent shadow bands at grazing angles.
	if flat_disc:
		mesh_instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_add_ground_children(mesh_instance, near_tiles, "tile", false)
	context.result.add_child(mesh_instance)


## The horizon surrounds the pilot camera, so a single mesh is never culled. Each far azimuth sector is a child with
## the same material and layers, so frustum culling skips the sectors behind the view (Horizon.split_far).
static func _add_horizon_sectors(ground: MeshInstance3D, sectors: Array) -> void:
	var report := not sectors.is_empty() and OS.get_environment("OPENRC_RT_HORIZON") == "on"
	_add_ground_children(ground, sectors, "sector", report)


static func _add_ground_children(ground: MeshInstance3D, meshes: Array, label: String, report: bool) -> void:
	for index: int in meshes.size():
		var sector := MeshInstance3D.new()
		sector.name = "%s_%s_%02d" % [ground.name, label, index]
		sector.mesh = meshes[index]
		if report:
			sector.set_meta("rt_horizon_sector", true)
		sector.material_override = ground.material_override
		sector.layers = ground.layers
		sector.cast_shadow = ground.cast_shadow
		ground.add_child(sector)


static func _default_field_light_exclusions() -> Array[Dictionary]:
	if not _default_light_exclusions_loaded:
		_default_light_exclusions_loaded = true
		var loaded: Dictionary = FieldLightData.load_from()
		if bool(loaded.get("ok", false)):
			_default_light_exclusions_cache = NearGrass.light_exclusions(loaded.lights)
		else:
			push_warning("default field lights could not be validated for grass clearance: %s" % "; ".join(loaded.get("errors", [])))
	return _default_light_exclusions_cache


## Observe once at the presentation cadence; World only publishes these committed poses.
static func advance_wind(field_node: Node3D, time_s: float, wind_ned: Array, sampler: Callable = Callable()) -> void:
	_observe_wind(field_node, time_s, wind_ned, sampler, false, true)


static func reset_wind(field_node: Node3D, time_s: float, wind_ned: Array, sampler: Callable = Callable()) -> void:
	_observe_wind(field_node, time_s, wind_ned, sampler, true, true)


static func _valid_wind(time_s: float, wind: Array) -> bool:
	if not is_finite(time_s) or time_s < 0.0 or wind.size() != 3:
		return false
	for value: Variant in wind:
		if not (value is float or value is int) or not is_finite(float(value)):
			return false
	return true


static func _observe_wind(field_node: Node3D, time_s: float, wind_ned: Array,
		sampler: Callable, reset: bool, committed: bool) -> void:
	if field_node == null:
		return
	if committed:
		field_node.set_meta("wind_committed_owner", true)
	# Invalid session observations must not be bypassed by the spatial sampler.
	if not _valid_wind(time_s, wind_ned):
		return
	if not reset and field_node.get_meta("wind_observed_time", -INF) == time_s:
		return
	field_node.set_meta("wind_observed_time", time_s)
	var samples := {}
	for cue: Node3D in field_node.get_meta("wind_cues", []):
		if not is_instance_valid(cue):
			continue
		var is_flag: bool = cue.get_meta("wind_cue_kind", "") == "flag"
		if is_flag and not cue.needs_wind():
			continue
		var local := _cue_wind(cue, time_s, wind_ned, sampler, samples)
		if local.is_empty():
			continue
		cue.set_meta("field_audio_wind_mps", Vector2(float(local[0]), float(local[1])).length())
		if is_flag:
			if reset: cue.reset_wind(time_s, local)
			else: cue.advance_wind(time_s, local)
		elif reset:
			Windsock.reset(cue, time_s, local)
		else:
			Windsock.advance(cue, time_s, local)


## Cache only within this observation. Cloth motion never moves the sample point.
static func _cue_wind(cue: Node3D, time_s: float, fallback: Array,
		sampler: Callable, samples: Dictionary) -> Array:
	if not sampler.is_valid():
		return fallback
	var dimensions: Dictionary = cue.get_meta("windsock_dimensions", {})
	var offset: Vector3 = cue.get_meta("wind_sample_offset", Vector3(0, float(dimensions.get("height_m", 0)), 0))
	var xf := cue.global_transform if cue.is_inside_tree() else cue.transform
	var position: Vector3 = xf * offset
	if samples.has(position):
		return samples[position]
	var sampled: Variant = sampler.call(PackedFloat64Array([-position.z, position.x, -position.y]), time_s)
	var result: Array = Array(sampled) if sampled is PackedFloat64Array else []
	if not _valid_wind(time_s, result):
		result = []
	samples[position] = result
	return result


## SC-HUM-03/04: advance the people's head state with the simulation tick. `aircraft_ned` is the
## player's aircraft position in NED; `companions_ned` holds one NED position (or null) per companion
## slot, flown by the flight-line pilots. `player_crashed` starts the crash glance (SC-HUM-05).
## Reset restarts every head at rest (tick zero, restarts).
static func advance_people(field_node: Node3D, time_s: float, aircraft_ned: Array, reset: bool = false,
		companions_ned: Array = [], player_crashed: bool = false) -> void:
	if field_node == null or not field_node.has_meta("people_gaze"):
		return
	var gaze: RefCounted = field_node.get_meta("people_gaze")
	var target: Vector3 = Frames.ned_to_render(aircraft_ned)
	var companions: Array = []
	for position: Variant in companions_ned:
		companions.append(Frames.ned_to_render(position) if position is Array else null)
	if reset:
		gaze.reset(time_s, target, companions, player_crashed)
	else:
		gaze.update_to(time_s, target, companions, player_crashed)


## Publish the latest head angles once per rendered frame.
static func update_people(field_node: Node3D) -> void:
	if field_node == null or not field_node.has_meta("people_gaze"):
		return
	(field_node.get_meta("people_gaze") as RefCounted).apply()


## Legacy capture/scripted worlds observe here; live sessions publish only committed observations.
static func update_wind(field_node: Node3D, time_s: float, wind: Vector3) -> void:
	if field_node == null:
		return
	if not field_node.get_meta("wind_committed_owner", false):
		_observe_wind(field_node, time_s, [-wind.z, wind.x, -wind.y], Callable(), false, false)
	for cue: Node3D in field_node.get_meta("wind_cues", []):
		if not is_instance_valid(cue):
			continue
		if cue.get_meta("wind_cue_kind", "") == "flag":
			cue.publish()
		else:
			Windsock.publish(cue)


## Prepare shadow geometry before a checkpoint can commit physical state. Materials are retained by this field.
static func prepare_lighting(field_node: Node3D, lighting: Dictionary) -> Dictionary:
	if not field_node.has_meta("lighting_materials"):
		return {ok = false}
	var changed: bool = field_node.get_meta("lighting_snapshot") != lighting
	var scenery: Dictionary = Scenery.prepare_lighting(field_node, lighting) if changed else {ok = true}
	return {ok = scenery.ok, changed = changed, lighting = lighting.duplicate(true), scenery = scenery}


## No await: publish one snapshot across all cached consumers while retaining scene/resource ownership.
static func commit_lighting(field_node: Node3D, prepared: Dictionary) -> bool:
	if not prepared.changed:
		return false
	if not Scenery.commit_lighting(field_node, prepared.scenery):
		return false
	var lighting: Dictionary = prepared.lighting
	for mat: ShaderMaterial in field_node.get_meta("lighting_materials"):
		Atmosphere.update_ground_material(mat, lighting)
	var cues: MeshInstance3D = field_node.get_node_or_null("FlightCueShadows") as MeshInstance3D
	if cues != null and cues.mesh.get_surface_count() > 0:
		var material: StandardMaterial3D = cues.mesh.surface_get_material(0) as StandardMaterial3D
		material.albedo_color = Color.BLACK if lighting.has("solar") else Color.WHITE
	var policy: Node = field_node.get_meta("shadow_field_policy") if field_node.has_meta("shadow_field_policy") else null
	if is_instance_valid(policy):
		policy.apply_lighting(lighting)
	else:
		FieldProjectedShadows.apply_lighting(field_node, lighting)
	field_node.set_meta("lighting_snapshot", lighting.duplicate(true))
	return true


static func update_lighting(field_node: Node3D, lighting: Dictionary) -> bool:
	var prepared: Dictionary = prepare_lighting(field_node, lighting)
	return commit_lighting(field_node, prepared) if prepared.ok else false
