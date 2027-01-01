## VQ-RT-S1: per-flight owner of the ray-traced aircraft shadow (docs/plans/optional-ray-tracing.md §4). It builds the
## aircraft's caster scene, rebuilds the TLAS before every frame is drawn, hands it to the renderer (seam B, an engine
## built with the ray-tracing lane) or drives the composite on the flight camera (seam A2, the official engine), and
## takes the aircraft out of the shadow maps while the ray-traced shadow is effective. On seam B it also lists the
## night lamps near the aircraft, whose shadows the engine then traces (VQ-RT-N1). Rendering only: it reads
## presentation transforms and light state and never writes to the simulation.
##
## Ownership rule: an aircraft mesh casts into the shadow maps exactly when this controller does not own it.
## `owns_aircraft()` becomes true only after a traced frame has been confirmed, and false again at once on any
## failure, suspension or retirement, with the saved cast settings restored in the same call.
## The engine's traced scene is global: one controller at a time may be bound; a second one is refused.
##
## VQ-RT-S5 (developer argument `--rt_world=on`): static opaque field objects join the traced scene
## (render/ray_tracing/static_casters.gd). They follow the aircraft's rule: owned only while ACTIVE, switched out of
## the shadow maps with their projected field cues hidden, and restored in the same call as the aircraft. The field's
## shadow policy hands them back through `yield_world_casters` / `resume_world_casters` around its own cast changes.
##
## VQ-RT-E4 stage 1 (developer argument `--rt_scene=engine`): on a lane engine with patch 0006 the renderer owns the
## caster scene. The controller then creates no registry or device objects: it marks the casters' instances
## (render/ray_tracing/engine_scene.gd), enables the engine scene for the world's scenario and sends only the sun,
## lamp and ambient parameters each frame. Ownership follows the same rule, confirmed from the engine's status.
## The script registry stays the default and the reference.
##
## VQ-RT-E4 stage 2: when the engine's status also reports MultiMesh keys (patch 0008), admitted static MultiMesh
## batches (static_casters.gd collect_batches) are marked too and follow the static nodes' rules. They are taken out of
## the shadow maps only while the engine reports no dropped item and no skipped batch; if either appears (checked at
## confirmation and at the once-per-second status read) or a batch goes stale, every batch is handed back for the rest
## of the flight and the static meshes stay.
##
## VQ-RT-E4 engine rules: in engine mode the static plan also lists TRACED_ONLY nodes and batches (cast_shadow Off for
## cost; static_casters.gd), marked whenever the scene is live and never owned.
##
## VQ-RT-E4 engine ownership (lane patch 0011, when the engine has `openrc_rt_set_engine_shadow_ownership`): the engine
## leaves an instance out of the sun's shadow maps only in frames in which it traced it fully. The controller then
## writes no cast setting at all. A slow health check recovers lost ownership or sustained scene failure.
## A failed part keeps its own raster shadow. `owns_aircraft()` (which hides the projected Sun cue) follows the engine's
## per-instance answers for the aircraft's largest casters, one query per frame with hysteresis; the projected cues
## of SHARED static sources follow the same rule, one query per frame.
##
## VQ-RT-N2b: the package reports the light capacity for its supported interface, and while
## the engine scene traces specular rays with hit colours the aircraft's lit lamps and LED strips are emission-only
## casters that glow in the reflections (render/ray_tracing/emissive_casters.gd).
extends Node

const Registry := preload("res://render/ray_tracing/scene_registry.gd")
const Composite := preload("res://render/ray_tracing/shadow_composite.gd")
const SelfTest := preload("res://render/ray_tracing/self_test.gd")
const SceneLightPolicy := preload("res://render/lighting/scene_light_policy.gd")
const Lights := preload("res://render/ray_tracing/light_selection.gd")
const StaticCasters := preload("res://render/ray_tracing/static_casters.gd")
const Projected := preload("res://render/projected_shadow.gd")
const ShadowSettings := preload("res://render/shadow_settings.gd")
const EngineScene := preload("res://render/ray_tracing/engine_scene.gd")
const Emissive := preload("res://render/ray_tracing/emissive_casters.gd")
const MotionProxies := preload("res://render/ray_tracing/motion_proxies.gd")
const DEBUG_FLAGS := &"openrc_rt_set_debug_flags"
## Group of the field shadow policy's hook (render/shadow_field_policy.gd RT_WORLD_OWNERS).
const WORLD_OWNER_GROUP := &"ray_tracing_world_owners"
## The field's projected-cue manager (render/field_projected_shadows.gd).
const FIELD_SHADOWS := ^"ProjectedFieldShadows"

## Direct sun over ambient used while the environment's ambient light comes from the sky and has no single colour.
const SKY_AMBIENT_FALLBACK := Vector3(6.0, 5.0, 3.8)
const PRIOR_CAST_META := &"openrc_rt_prior_cast"
## Frames the composite must have traced before the aircraft leaves the shadow maps.
const CONFIRM_FRAMES := 2
## Engine status checks before seam B gives up on taking the aircraft; each check waits for the render thread.
const MAX_CONFIRM_ATTEMPTS := 3
## The engine treats a directional light at or below this shadow opacity as having no native shadow and would apply
## the traced term at full strength, so such a sun is not traced. The engine compares float32 values: the property
## reads 0.001 back as 0.0010000000475, so the test below keeps a small margin above it.
const MIN_SHADOW_OPACITY := 0.001
const SHADOW_OPACITY_MARGIN := 1e-6
## Frames between rescans of the lamp candidates: the night kit, LED spill and field lamps can appear in flight.
## A light entering the tree, or a listed one freed or taken out of it, rescans before the next frame instead.
const LAMP_RESCAN_FRAMES := 120
## Carried lights belong to the fixed-wing kit (aircraft_lights.gd) or the HX-700 kit (heli_night_lights.gd).
const NIGHT_KITS: Array[NodePath] = [^"NightKit", ^"HelicopterNightKit"]
const LampWash := preload("res://render/lighting/lamp_wash.gd")
## VQ-RT-N2 role names set by the lighting code (not edited here): render/world/aircraft_lights.gd _landing_beam
## ("landing_light", "landing_light_right"); render/lighting/lighting_vfx.gd _apply_tip ("nav_spill", "strobe_spill")
## and _create_spill_lights ("strip_spill_<side>"); render/lighting/lamp_wash.gd NAME.
const LANDING_PREFIX := "landing_light"
const NAV_NAME := "nav_spill"
const HELI_LANDING_NAME := "LandingLamp"
const HELI_NAV_NAME := "NavigationSpill"
const STROBE_NAME := "strobe_spill"
const STRIP_PREFIX := "strip_spill_"
## World children that own field lamps (render/world/world.gd): floods, clubhouse fittings and the campfire.
const FIELD_LAMP_OWNERS: Array[String] = ["FieldLights", "AirfieldLighting", "Campfire", "Fireflies", "RunwayLamps"]
## Lamp owners inside the field (`world_root`): the shelters' work lights and the flagpole beacon
## (render/landscape_upgrade/club_fixtures.gd), which hang on the scenery placements they light.
const SCENERY_LAMP_OWNERS: Array[String] = ["Scenery/ClubFixtures"]
## Frames a camera view is kept for the lamps' view score (light_selection.gd view_contribution): the list follows the
## pilot's gaze at this cadence and by the selection's hysteresis, not frame by frame.
const LAMP_VIEW_FRAMES := 8

enum State { IDLE, BINDING, READY, ACTIVE, SUSPENDED, FAILED, RETIRED }

## VQ-RT-F4: emitted once when binding ends, on the main thread: an empty `error` when the controller reached READY,
## otherwise the bind failure (`self_test_failed` when the runtime self-test refused this device).
signal bind_finished(error: String)
## The child can leave the tree before its activity. Preserve the last result before handback.
signal retiring

## E1 optional main-thread instrumentation. One bounded ring, allocated on request.
## Stage totals overlap when a synchronous renderer query occurs within a stage.
class FrameCosts:
	const CAPACITY := 512
	enum { TOTAL, WORLD, LIGHTS, CLOTH, RECONCILE, MARKS, SUBMIT, STATUS, POLL,
		LIGHT_DISCOVERY, LIGHT_SAMPLING, LIGHT_RANKING, HEALTH, STRIDE }
	const NAMES := ["pre_draw", "static_world", "light_selection", "cloth", "reconcile",
		"marks", "submission", "status_wait", "poll", "light_discovery", "light_sampling", "light_ranking", "health"]
	var values := PackedInt64Array()
	var frames := 0
	var health_checks := 0
	var _row := -1

	func _init() -> void:
		values.resize(CAPACITY * STRIDE)

	func begin() -> void:
		_row = (frames % CAPACITY) * STRIDE
		for i in STRIDE:
			values[_row+i] = 0

	func add(stage: int, start_us: int) -> void:
		if _row >= 0:
			values[_row+stage] += Time.get_ticks_usec() - start_us

	func finish(start_us: int) -> void:
		add(TOTAL, start_us)
		_row = -1
		frames += 1

	func report() -> Dictionary:
		var count := mini(frames, CAPACITY)
		var result := {"frames": frames, "health_checks": health_checks, "retained": count, "microseconds": {}}
		if count == 0:
			return result
		for i in STRIDE:
			var samples := PackedInt64Array()
			for row in count:
				samples.append(values[row*STRIDE+i])
			samples.sort()
			result.microseconds[NAMES[i]] = {"p50": samples[(count-1) >> 1],
				"p95": samples[ceili(count*0.95)-1], "max": samples[count-1]}
		return result


var _costs: FrameCosts


func enable_frame_costs() -> void:
	_costs = FrameCosts.new()


## The controller bound to the engine's scene, if any (weak).
static var _claim: WeakRef = null

var state := State.IDLE
## True on an engine built with the ray-tracing lane and started with its scene queries enabled: the renderer's own
## lighting traces the sun (seam B) and no composite is attached. False on the official engine (seam A2).
var integrated := false
## Why the shadow is not effective, as a settings reason code or a short sentence; empty while effective.
var reason := "not_started"
var samples := 16
## VQ-RT-N1: list the lamps near the aircraft for traced shadows on seam B. The developer argument
## `--rt_lights=off` clears it before `configure`.
var trace_lights := true
## VQ-RT-O1: hemisphere samples for the ray-traced ambient term on seam B; zero leaves it off. Developer-only.
var ambient_samples := 0
var ambient_range_m := 1.5
## VQ-RT-R0: rays for the ray-traced specular occlusion on seam B; zero leaves it off. Developer-only.
var specular_samples := 0
var specular_range_m := 2.5
## VQ-RT-S7 D4: the traced term fades out from 0.75 × this roughness up to it. At 0.35 the MT8's bronze rims
## (roughness 0.28, metallic) took a reflection cone too wide for one ray per pixel and showed dark blotches; at 0.25
## glass (0.08), chrome (0.10) and the aircraft's glossy film (0.20) keep it and rougher surfaces keep the engine's
## own reflection.
var specular_max_roughness := 0.25
## Lane patch 0010: the specular term shows the colour of what it hits (the engine default); developer-only off switch.
var specular_hit_color := true
## Optional: returns the cosine-weighted mean sky radiance (linear RGB) that lights an upward surface, for
## environments whose ambient light comes from the sky. Without it the fallback ratio is used.
var sky_ambient: Callable
## Developer override of sun over ambient; zero means derive it from the light state.
var sun_to_ambient_override := Vector3.ZERO
## VQ-RT-S5: trace the static world of `world_root` (the flight's field node) too. Set before `configure`; developer-only.
var world_casters := false
## Whole field (the full mode; static_casters.gd header): with the engine's shadow ownership (lane patch 0011) the
## field's exclusive casters (cue cells that also draw people, pit shelters, the policy's people, decal-cued prop
## batches) are traced while the projected cues are shown too, and a cue is hidden once the engine confirms everything
## it draws traced. False, or without that ownership, the static world is exactly as before. Set before `configure`.
var trace_whole_field := false
var world_root: Node3D
## Home's table and tools share one rigid mesh outside the field hierarchy.
var workbench: MeshInstance3D
var reflect_field := false
var request_lamp_apertures := false
var request_lamp_strips := false
var audit_gates := false
var native_flag := false
var native_light_slots := false


## World claims include script-only flights. Pair the native sequence with each
## engine enable instead of assuming the two counters start at the same number.
class WorldAudit:
	var claim := 0
	var native := 0
	var active := false
	var comparisons := 0
	var errors := 0
	var starts := 0

	func begin(owner: int, current: int) -> void:
		if active or current <= native or (starts > 0 and owner != claim):
			errors += 1
		starts += 1
		claim = owner
		native = current
		active = true

	func observe(owner: int, current: int) -> void:
		if not active:
			return
		comparisons += 1
		if owner != claim or current != native:
			errors += 1

	func end(current: int) -> void:
		if not active or current != 0:
			errors += 1
		active = false

	func report() -> Dictionary:
		return {"claim": claim, "native": native, "active": active, "starts": starts,
			"comparisons": comparisons, "errors": errors}


var _world_audit: WorldAudit
var _lamp_audit: Lights.SlotAudit
## The global renderer override belongs to the successful claimant until retirement.
var requested_debug_flags := -1
## Optional H3 bindings live only while the controller owns the active scene.
var hero_layers: RefCounted
var _prior_debug_flags := -1

var _model: Node3D
var _camera: Camera3D
var _sun: DirectionalLight3D
var _environment: Environment
var _registry: RefCounted
var _effect: CompositorEffect
## Untyped, as `_static_owned`: a freed mesh must not fail a typed loop before is_instance_valid can run.
var _owned: Array = []
## The script BLAS retain their original geometry across a yield. Keep the same sources on the main thread.
var _script_sources: Dictionary = {}
var _script_sources_dirty := false
var _bind_error := ""
var _bound := false
var _commit_failed := false
var _confirmed_from := -1
var _confirm_attempts := 0
var _connected := false
var _frames_submitted := 0
## Set by `yield_ownership` until the matching `resume`: the aircraft must stay in the shadow maps.
var _held := false
## Open `yield_ownership` calls; `_held` is true while it is positive.
var _hold_depth := 0
## Whether this controller's scene is handed to the engine (seam B) or its composite is enabled (seam A2).
var _scene_live := false
## Submission can start with only lamps at night. Keep a positive confirmation across
## sunset only while the same scene continues tracing, never across a yield or restart.
var _scene_confirmed := false
## A flight can start after sunset. Evidence of a matched lamp never hands off the sun shadow.
var _lamps_confirmed := false
var _lamp_check_draw := -1
## The sun light whose direction the last submitted frame carried; null for a lamps-only frame.
var _submitted_light: DirectionalLight3D
## The aircraft's bind-time bounds in its own frame, for the stop distance of the lamps it carries.
var _bounds := AABB()
var _lamp_api := false
var _lights_live := false
var _lamp_candidates: Array[Dictionary] = [] # {light: WeakRef, kind, stop, id, dynamic, sample when first lit}
## VQ-RT-N2 status: candidates per role at the last scan, lit candidates per role in the last selection, carried lights
## of no known role (listed by today's rule: a spot as a landing beam, an omni as a wash).
var _native_neighbors: Dictionary = {}
var _neighbors_initialized := false
var _lamps_ambiguous := 0
var _ambiguous_fixtures := PackedStringArray()
var _lamp_role_candidates := PackedInt32Array()
var _lamp_role_lit := PackedInt32Array()
var _lamps_unclassified := 0
var _lamp_scans := 0
## The SceneTree whose node_added signal requests a rescan; null while lamps are not traced.
var _lamp_watch: SceneTree = null
var _lamp_scan_in := 0
## VQ-RT-N2: the camera view the lamps' view score uses (light_selection.gd view_volume), refreshed every
## LAMP_VIEW_FRAMES frames; empty without a perspective camera.
var _lamp_view := {}
var _lamp_view_in := 0
var _lamps: Array[Dictionary] = [] # the last submitted selection, for describe()
var _lamp_ids: Array = [] # FW-95: ids of the last selection, for the selection's hysteresis
var _lamps_dropped := 0 # FW-95: candidates the last selection dropped, for describe()
## VQ-RT-N2b: the list length the engine traces (status `max_lights`, read at configure), the engine's `lights_matched`
## at the last describe() and the describe() reads that found fewer matched than listed.
var _max_lights := Lights.LEGACY_POSITION_ABI_CAPACITY
var _native_light_sources := false
var _lamp_apertures := false
var _disc_transition := false
var _lamp_strips := false
var _scanned_maximum := false
var _lamps_matched := -1
var _lamps_unmatched_reads := 0
## VQ-RT-N2b: the emissive lamps and strips; null without the engine's emission API or in script mode.
var _emissive: RefCounted = null
var _lamp_frames := 0
## Lane-engine calls actually dispatched; stays zero on the official engine.
var _engine_calls := 0
var _ambient_api := false
var _specular_api := false
## VQ-RT-S5 static world: the prepared plan (main thread, flight load), the admitted nodes ({node: WeakRef, exclusive}),
## the projector sources whose cues hide while owned, the meshes owned now and the manager whose cues are hidden.
var _static_plan := {}
var _static_nodes: Array[Dictionary] = []
## VQ-RT-S9: rigid stand-ins for the windsock's sock and the flags (Full mode only); null otherwise.
var _motion_proxies: RefCounted = null
var _static_sources: Array[WeakRef] = []
var _static_owned: Array = [] # MeshInstance3D; untyped so a freed one is skipped, not an error
var _static_manager: WeakRef = null
## The field shadow policy, whose applied state decides whether exclusive objects may be traced.
var _static_policy: WeakRef = null
## A take is in force (it may own nothing, e.g. a field with only exclusive objects under Automatic).
var _static_active := false
## Raised by an admitted node's visibility_changed or tree_exiting (or the once-per-second check); handled before the
## next frame is drawn by dropping the static world for the rest of the flight.
var _static_dirty := ""
## Why the static world was dropped, for describe(); empty while it takes part.
var _static_dropped := ""
var _static_check_due_ms := 0
var _static_hidden_cues := 0
## Set on the render thread when the static chunks could not be built; the aircraft keeps tracing.
var _static_bind_error := ""
var _static_collect_ms := 0.0
## Nesting depth of `yield_world_casters`; while positive the static world stays in the shadow maps.
var _world_held := 0
## Whether the last take included the exclusive objects (see `_exclusive_wanted`).
var _static_exclusive_taken := false
static var _world_generation := 0
var _generation := 0
var _publication_epoch := 0
## P2 frozen captures vary the ray sequence without advancing the simulation.
## Ordinary sessions retain the deterministic first pattern.
var capture_sample := 0
## The once-per-second check of the admitted nodes' transforms and tree state (a few microseconds on the Club field).
const STATIC_CHECK_MS := 1000

## VQ-RT-E4: "script" (the registry, default) or "engine" (patch 0006's engine-owned scene). Set before `configure`;
## developer-only. "engine" falls back to "script" when the engine cannot provide it; describe() says why.
var caster_scene := "script"
## Player Full needs engine ownership. Developer probes can still compare earlier patch sets.
var player_full := false
## The engine-owned scene's marks and enable state; null in script mode (then no engine-scene call is made).
var _engine_scene: RefCounted = null
var _caster_scene_reason := "not_started"
## VQ-RT-E4 stage 2: the engine-owned scene traces marked MultiMesh batches (its status has the patch 0008 keys).
var _multimesh_api := false
## Admitted batches ({node: WeakRef, exclusive, transform, multimesh: WeakRef, mesh: WeakRef, instance_count,
## visible_count}), the ones owned now (untyped, as `_static_owned`), a staleness flag raised by their signals and why
## they were handed back (for describe(); empty while they take part).
var _static_batches: Array[Dictionary] = []
var _batches_owned: Array = []
var _batch_dirty := ""
var _batches_dropped := ""
## VQ-RT-E4: the engine scene is effective, so the static plan follows the engine rules (TRACED_ONLY, no chunks).
var _engine_rules := false
## Lane patch 0011: the engine owns the traced instances' sun shadows; no cast setting is written.
var _engine_ownership := false
## Ownership mode: the aircraft casters asked about (WeakRef, largest first), the next one, consecutive traced answers
## and the verdict owns_aircraft() reports.
var _aircraft_sample: Array = []
## The flight shell's largest silhouette instances (RID), asked about while the shell draws the airframe.
var _shell_sample: Array[RID] = []
var _sample_generation := -1
var _probing_shell := false
var _aircraft_cursor := 0
var _aircraft_streak := 0
var _aircraft_traced := false
## Ownership mode: per SHARED static source {source: WeakRef, nodes: [WeakRef], cursor, streak, hidden}, the next one.
var _source_states: Array[Dictionary] = []
var _source_cursor := 0
## VQ-RT-S7: frames left in which up to SOURCE_BURST_QUERIES distinct cue sources are asked per frame instead of one. Without
## it a field with ten sources of up to thirty nodes needed hundreds of frames before a cue hid, and the traced shadow
## and the cue showed together meanwhile. Reset whenever the sources' confirmations restart.
var _source_burst_left := 0
## VQ-RT-S9: lamp hardware nodes added to the static set (`_add_fixture_casters`).
var _fixture_casters := 0
const SOURCE_BURST_FRAMES := 240
const SOURCE_BURST_QUERIES := 16
var _traced_queries := 0
## Ownership mode health: per-mesh errors leave the affected instances in the shadow maps.
## Sustained loss of the whole TLAS permits one restart before tracing ends.
var _engine_error_seen := ""
var _engine_error_checks := 0
var _lost_tlas_checks := 0
var _scene_restarts := 0
## Ownership mode: consecutive traced answers before a cue hides; the first untraced answer shows it again.
const TRACED_CONFIRM := 6
## Ownership mode: the aircraft casters with the most triangles that are asked about.
const TRACED_SAMPLE := 3
var _engine_check_due_ms := 0
var _last_health_draw := -1
## Confirmation checks that found BLAS builds still queued; they wait without counting as failed attempts.
var _engine_pending_checks := 0
## Once owned, the engine status is checked at this cadence; a failed build or an emptied TLAS steps back.
const ENGINE_CHECK_MS := 1000
## Confirmation checks (each CONFIRM_FRAMES apart) that may find builds queued before the engine scene is given up.
const MAX_ENGINE_PENDING_CHECKS := 150
## The sphere argument the engine scene ignores; shared so a frame allocates none.
static var _no_spheres := PackedVector4Array()


## Starts binding `airplane` (the builder's Dictionary, already tagged for shadow articulation).
## Returns false with `reason` set when the request cannot proceed; nothing is retained in that case.
## Any vehicle can be bound: one without a builder dictionary passes `{"root": node}`. `rotors` lists pivots whose
## blades a blur rig hides while they spin and that the dictionary does not name (a helicopter's rotors, a
## multirotor's propellers): their blades cast only while shown (Projected.tag_rotor), the blur discs never.
## An aircraft drawn through the flight shell is admitted only into the engine-owned scene with engine shadow
## ownership (lane patches 0006 and 0011); otherwise the request is refused with `flight_shell`.
func configure(airplane: Dictionary, camera: Camera3D, sun: DirectionalLight3D, environment: Environment,
		sample_count: int = 16, rotors: Array = []) -> bool:
	_model = airplane.get("root") as Node3D
	_camera = camera
	_sun = sun
	_environment = environment
	samples = clampi(sample_count, 1, 32)
	if _model == null or _camera == null or _sun == null:
		return _refuse("missing aircraft, camera or sun")
	if claim_conflict(self):
		return _refuse("another aircraft is ray traced")
	if RenderingServer.get_current_rendering_method() != "forward_plus" or RenderingServer.get_rendering_device() == null:
		return _refuse("renderer_unsupported")
	# The staged startup path may reach here before the flight has bound its own cue.
	Projected.tag_articulation(airplane)
	for rotor: Variant in rotors:
		if rotor is Node3D and is_instance_valid(rotor):
			Projected.tag_rotor(rotor as Node3D)
	integrated = _engine(&"openrc_rt_is_available") == true
	_lamp_api = integrated and _engine_has(&"openrc_rt_set_lights")
	_ambient_api = integrated and _engine_has(&"openrc_rt_set_ambient")
	_specular_api = integrated and _engine_has(&"openrc_rt_set_specular")
	var engine_owned := _select_caster_scene()
	if workbench != null and not (engine_owned and _engine_ownership):
		return _refuse("workbench requires integrated shadow ownership")
	var shape := {}
	if not (engine_owned and _engine_ownership) and not EngineScene.shell_batches(_model).is_empty():
		return _refuse("flight_shell")
	if engine_owned:
		# The engine builds its own geometry. Only carried lamps need a conservative aircraft box.
		var casters := EngineScene.aircraft_casters(_model)
		if casters.is_empty():
			return _refuse("aircraft has no casting geometry")
		_bounds = EngineScene.caster_bounds(_model, casters)
	else:
		shape = Projected.collect(_model, -INF, Callable(), false, _remember_source)
		if shape.is_empty():
			return _refuse("aircraft has no casting geometry")
		_bounds = shape.get("bounds", AABB())
	_read_light_limit()
	_prepare_static()
	state = State.BINDING
	reason = "preparing"
	_claim = weakref(self)
	_world_generation += 1
	_generation = _world_generation
	_apply_debug_flags()
	if engine_owned:
		# VQ-RT-E4: no registry, device or TLAS; the render thread only runs the device self-test.
		_engine_scene = EngineScene.new()
		_engine_scene.engine = _engine
		_engine_scene.audit_gates = audit_gates and _engine_has(EngineScene.PLAN_GATES)
		if (audit_gates or native_light_slots) and _engine_has(Lights.SlotAudit.PLAN):
			_lamp_audit = Lights.SlotAudit.new()
			_lamp_audit.engine = _engine
			if not audit_gates and not _lamp_audit.activate():
				_lamp_audit = null
		RenderingServer.call_on_render_thread(_bind_engine)
	else:
		_registry = Registry.new()
		RenderingServer.call_on_render_thread(_bind.bind(_registry, shape, _static_plan, _world_generation))
	RenderingServer.frame_pre_draw.connect(_pre_draw)
	_connected = true
	_watch_lamps()
	return true


## Read the actual package's light interface and capacity once on configure.
func _read_light_limit() -> void:
	# Early lane builds installed each Light3D directly on RenderingServer and left
	# the public base RID empty. Those builds can still submit the positional interface.
	_native_light_sources = _lamp_api and _engine_has(&"openrc_rt_set_light_sources") \
		and is_instance_valid(_sun) and _sun.get_base().is_valid()
	var status := _engine_status() if _lamp_api else {}
	_max_lights = Lights.engine_limit(status, _native_light_sources) if _lamp_api else 0
	_lamp_apertures = request_lamp_apertures and _native_light_sources and bool(status.get("light_apertures", false))
	_disc_transition = _lamp_apertures and bool(status.get("light_disc_transition", false)) and OS.get_environment("OPENRC_RT_DISC_TRANSITION") == "1"
	_lamp_strips = request_lamp_strips and _lamp_apertures and bool(status.get("light_strips", false))


## True when another live, bound controller holds the engine's scene, so `candidate` must not bind.
static func claim_conflict(candidate: Object) -> bool:
	var holder: Object = _claim.get_ref() if _claim != null else null
	return holder != null and holder != candidate and holder.get("state") not in [State.RETIRED, State.FAILED]


## Whether `sun` is traced: it is the light whose native shadow is effective this frame (`caster`, from
## ShadowSettings.casting_sun) and its shadow opacity is one the engine treats as a native shadow.
static func sun_casts(sun: DirectionalLight3D, caster: DirectionalLight3D) -> bool:
	return sun != null and caster == sun and sun.shadow_opacity > MIN_SHADOW_OPACITY + SHADOW_OPACITY_MARGIN


## Whether the engine's status shows the handed-over scene in use. Older patches have no `active` key.
static func status_confirms(status: Dictionary) -> bool:
	return status.get("enabled", false) == true and status.get("active", true) == true


## True while the ray-traced shadow is the aircraft's sun shadow. The projected Sun cue must not draw then.
## Capture support: true while the engine-owned scene still has surfaces queued for its acceleration structures.
## One status call; captures poll it once per frame until the scene is complete, flights never call it.
func engine_builds_pending() -> bool:
	if caster_scene != "engine" or not integrated or state == State.FAILED or state == State.RETIRED:
		return false
	return int(_engine_status().get("pending_builds", 0)) > 0


func owns_aircraft() -> bool:
	if _engine_ownership:
		return state == State.ACTIVE and _aircraft_traced # the engine's per-instance answers (patch 0011)
	return state == State.ACTIVE and not _owned.is_empty()


func traces_workbench() -> bool:
	# Local lights and glossy rays still use the scene after the sun sets.
	return _scene_live and is_instance_valid(workbench) and _is_traced(workbench)


## Hands the aircraft back to the shadow maps without ending the flight's ray tracing, and keeps it there until
## `resume`. Call before anything that reads or copies the aircraft's cast settings (shadow rebind, wreck duplicate)
## or draws the aircraft in a view without the composite (the magnifier inset). Holds nest: each yield needs its own
## resume. Nothing is traced while held, so no frame shows the traced and the shadow-map shadow together.
func yield_ownership() -> void:
	if state == State.RETIRED or state == State.FAILED:
		return
	_hold_depth += 1
	_held = true
	if state == State.ACTIVE:
		_restore_casting()
		_stop_tracing()
		state = State.SUSPENDED
		reason = "yielded"
	elif _scene_live:
		_stop_tracing()
	if _engine_scene != null:
		_engine_scene.unmark_all() # VQ-RT-E4: the yield releases every mark, whatever the state


## Ends one `yield_ownership`. After the last one the aircraft leaves the shadow maps again only after a new
## confirmation. An unmatched call is harmless.
func resume() -> void:
	_hold_depth = maxi(_hold_depth - 1, 0)
	if _hold_depth > 0:
		return
	_held = false
	_confirmed_from = -1
	if state == State.SUSPENDED and reason == "yielded":
		state = State.READY
		reason = "preparing"
	# VQ-RT-E4: the cue was re-bound with the aircraft in the shadow maps; its caster set (meshes may have been
	# replaced) is taken again and marked at the next traced frame.
	if _engine_scene != null and _engine_scene.enabled and _owned.is_empty():
		_engine_scene.unmark_all()
		_engine_scene.set_aircraft(_model)


## Ends ray tracing for this aircraft: restores casting now and frees GPU objects on the render thread.
func retire() -> void:
	if state == State.RETIRED:
		return
	retiring.emit()
	_forget_sources()
	_end_engine_scene()
	_restore_casting()
	_drop_static()
	_free_motion_proxies() # VQ-RT-S9: after every mark is gone
	_stop_tracing()
	if _effect != null:
		_effect.registry = null
	if is_instance_valid(_camera) and _camera.compositor != null and _effect != null:
		var effects := _camera.compositor.compositor_effects
		effects.erase(_effect)
		_camera.compositor.compositor_effects = effects
	if _connected:
		RenderingServer.frame_pre_draw.disconnect(_pre_draw)
		_connected = false
	if _registry != null:
		var registry: RefCounted = _registry
		# The lambda keeps the registry alive until the render thread has released it.
		RenderingServer.call_on_render_thread(func() -> void: registry.release())
	_registry = null
	_effect = null
	_lamp_candidates.clear()
	_unwatch_lamps()
	_release_claim()
	state = State.RETIRED
	reason = "retired"


## Main-thread facts for Settings. Never synchronize with the rendering server to update a label.
func activation() -> Dictionary:
	return {"state": State.keys()[state], "reason": reason, "owns_aircraft": owns_aircraft(), "samples": samples,
		"seam": "integrated" if integrated else "composite",
		"engine_owns_casters": _engine_ownership and _scene_confirmed and _engine_scene != null and _engine_scene.enabled,
		"scene_live": _scene_live, "scene_confirmed": _scene_confirmed, "lamps_confirmed": _lamps_confirmed,
		"caster_scene": {"requested": caster_scene, "effective": "engine" if _engine_scene != null else "script",
			"reason": _caster_scene_reason}}


func describe() -> Dictionary:
	var status := _engine_status() if integrated else {}
	var report := {"frames_submitted": _frames_submitted, "held": _held,
		"engine_scene": _engine_scene.describe(status) if _engine_scene != null else {},
		"engine_ownership": _describe_ownership(),
		"engine_status": status, "lights": _describe_lamps(status),
		"emission": _emissive.describe(status) if _emissive != null else {"api": false},
		"owned_meshes": _owned.size(), "registry": _registry.describe() if _registry != null else {},
		"static": _describe_static(status),
		"motion_proxies": _motion_proxies.describe() if _motion_proxies != null else {},
		"traced_frames": _effect.traced_frames if _effect != null else 0,
		"applied_frames": _effect.applied_frames if _effect != null else 0,
		"sun_to_ambient": [_effect.sun_to_ambient.x, _effect.sun_to_ambient.y, _effect.sun_to_ambient.z] if _effect != null else [],
		"sky_ambient": _rendered_sky_ambient() if sky_ambient.is_valid() else Vector3.ZERO,
		"light": {"energy": _sun.light_energy, "shadow_opacity": _sun.shadow_opacity,
			"color": _sun.light_color.to_html(false), "angular_distance": _sun.light_angular_distance,
			"ambient_source": _environment.ambient_light_source if _environment != null else -1,
			"ambient_color": _environment.ambient_light_color.to_html(false) if _environment != null else "",
			"ambient_energy": _environment.ambient_light_energy if _environment != null else 0.0,
			"ambient_sky_contribution": _environment.ambient_light_sky_contribution if _environment != null else 0.0} if is_instance_valid(_sun) else {},
		"effect_error": _effect.last_error if _effect != null else ""}
	report.merge(activation())
	if _costs != null:
		report["cpu_profile"] = _costs.report()
	if _world_audit != null:
		report["world_audit"] = _world_audit.report()
	return report


func _exit_tree() -> void:
	retire()


func _refuse(why: String) -> bool:
	_forget_sources()
	state = State.FAILED
	reason = why
	return false


func _apply_debug_flags() -> void:
	if requested_debug_flags < 0 or not integrated or not _engine_has(DEBUG_FLAGS):
		return
	if _claim == null or _claim.get_ref() != self or not _current_generation():
		return
	_prior_debug_flags = int(_engine_status().get("debug_flags", 0))
	_engine(DEBUG_FLAGS, [requested_debug_flags])


func _release_claim() -> void:
	if hero_layers != null:
		hero_layers.release()
		hero_layers = null
	if _claim != null and _claim.get_ref() == self:
		if _prior_debug_flags >= 0 and _current_generation():
			_engine(DEBUG_FLAGS, [_prior_debug_flags])
		_prior_debug_flags = -1
		_claim = null


## Calls a method of the ray-tracing lane engine. The official engine has none of them: nothing is called there.
func _engine(method: StringName, arguments: Array = []) -> Variant:
	if not _engine_has(method):
		return null
	_engine_calls += 1
	return RenderingServer.callv(method, arguments)


## Whether the running engine has a lane method.
func _engine_has(method: StringName) -> bool:
	return RenderingServer.has_method(method)


## A partial engine can expose scene queries without caster marks or ownership. Use the
## aircraft profile before building any world data. Shells still require engine ownership.
func _select_caster_scene() -> bool:
	var engine_owned := _resolve_caster_scene()
	if not player_full or (engine_owned and _engine_ownership):
		return engine_owned
	if engine_owned:
		_caster_scene_reason = "engine has no shadow ownership API"
	_engine_rules = false
	_multimesh_api = false
	world_casters = false
	trace_whole_field = false
	ambient_samples = 0
	specular_samples = 0
	requested_debug_flags = -1
	reflect_field = false
	request_lamp_apertures = false
	return false


## VQ-RT-E4: honours `caster_scene == "engine"` only on the integrated seam of an engine whose status offers the
## engine-owned scene; otherwise the script registry is used and `_caster_scene_reason` records why.
func _resolve_caster_scene() -> bool:
	_multimesh_api = false
	_engine_rules = false
	_engine_ownership = false
	if caster_scene != "engine":
		_caster_scene_reason = "requested" if caster_scene == "script" else "unknown request '%s'" % caster_scene
		return false
	if not integrated:
		_caster_scene_reason = "seam not integrated"
		return false
	if not (_engine_has(EngineScene.ENABLE) and _engine_has(EngineScene.MARK)):
		_caster_scene_reason = "engine has no caster-scene API (patch 0006)"
		return false
	var status := _engine_status()
	if status.get("engine_scene_available", false) != true:
		var error := str(status.get("engine_error", ""))
		_caster_scene_reason = "engine scene unavailable" + (": " + error if error != "" else "")
		return false
	_caster_scene_reason = ""
	_multimesh_api = _engine_has_multimesh(status)
	_engine_rules = true
	_engine_ownership = _engine_has_ownership()
	return true


## Lane patch 0011: whether the engine decides per instance which casters leave the sun's shadow maps.
func _engine_has_ownership() -> bool:
	return _engine_has(EngineScene.OWNERSHIP) and _engine_has(EngineScene.IS_TRACED)


## VQ-RT-E4 stage 2: whether the engine traces marked MultiMesh batches; patch 0008 adds these status keys.
func _engine_has_multimesh(status: Dictionary) -> bool:
	return status.has("multimesh_batches") and status.has("multimesh_items_dropped") and status.has("skipped_multimesh")


## Main thread; waits for the render thread.
func _engine_status() -> Dictionary:
	var start := Time.get_ticks_usec() if _costs != null else 0
	var status: Variant = _engine(&"openrc_rt_get_status")
	if _costs != null:
		_costs.add(FrameCosts.STATUS, start)
	if _world_audit != null and _world_audit.active:
		_world_audit.observe(_world_generation, int(status.get("rt_world_generation", -1)) if status is Dictionary else -1)
	return status if status is Dictionary else {}


## Render thread. `registry` is the controller's registry when binding was requested; retire may have run since.
## `static_plan` is the static world prepared on the main thread (empty when not requested); a static world that
## cannot be built leaves the aircraft tracing alone, unless the device itself failed.
func _bind(registry: RefCounted, shape: Dictionary, static_plan: Dictionary = {}, world_generation: int = 0) -> void:
	if registry == null or state == State.RETIRED:
		return
	var rd := RenderingServer.get_rendering_device()
	var test := SelfTest.run(rd)
	if not bool(test.passed):
		_bind_error = "self_test_failed"
		return
	if not registry.setup(rd):
		_bind_error = registry.error
		return
	if not is_instance_valid(_model) or registry.bind_aircraft(_model, shape) < 0:
		_bind_error = registry.error if registry.error != "" else "aircraft was freed while binding"
		return
	if not (static_plan.get("chunks", []) as Array).is_empty() and registry.bind_static(static_plan, world_generation) < 0:
		if registry.error != "":
			_bind_error = registry.error
			return
		_static_bind_error = registry.static_error
	_bound = true


## VQ-RT-E4, render thread: the engine owns the scene, so binding only runs the device self-test (it checks the
## device, not the scene). The marks and the enable follow on the main thread (`_begin_engine_scene`).
func _bind_engine() -> void:
	if state == State.RETIRED:
		return
	var test := SelfTest.run(RenderingServer.get_rendering_device())
	if not bool(test.passed):
		_bind_error = "self_test_failed"
		return
	_bound = true


func _enable_engine_scene() -> void:
	_engine_scene.enable(_model.get_world_3d())
	if audit_gates:
		var status := _engine_status()
		if status.has("rt_world_generation"):
			if _world_audit == null:
				_world_audit = WorldAudit.new()
			_world_audit.begin(_generation, int(status.rt_world_generation))
	if not reflect_field or not _engine_scene.colors or not _engine_has(Emissive.EMISSION):
		return
	# Older lanes mask unsupported diagnostic bits. L2 can run with specular disabled.
	var flags := int(_engine_status().get("debug_flags", 0))
	var lit_reflection := (flags & 128) != 0 and specular_samples > 0 and specular_hit_color
	if lit_reflection or ((flags & 512) != 0 and ambient_samples > 0):
		_engine_scene.set_reflection_field(world_root, _camera if (flags & 8192) != 0 else null)


## VQ-RT-E4, main thread, when binding ends: enables the engine scene for the aircraft's world and takes the
## aircraft's caster set. The marks are applied with the first traced frame. False with `_bind_error` set on failure.
func _begin_engine_scene() -> bool:
	if not is_instance_valid(_model) or not _model.is_inside_tree() or _model.get_world_3d() == null:
		_bind_error = "aircraft is not in a world"
		return false
	_engine_scene.multimesh = _multimesh_api
	_engine_scene.colors = _engine_has(EngineScene.COLOR) # lane patch 0010: a colour per marked caster
	_engine_scene.shell_casters = _engine_ownership # the flight shell's silhouettes need the engine's ownership
	if _engine_ownership:
		_restore_stale_priors() # nothing may stay Off from an earlier owner: the engine now chooses per frame
	_enable_engine_scene()
	if _engine_ownership:
		_engine(EngineScene.OWNERSHIP, [true])
	_engine_scene.set_aircraft(_model)
	_engine_check_due_ms = 0
	_engine_pending_checks = 0
	if _engine_has(Emissive.EMISSION):
		_emissive = Emissive.new()
		_emissive.engine = _engine
		_emissive.excluded = _engine_scene.is_marked
		_engine_scene.emissive = _emissive
	return true


func _disable_engine_scene() -> void:
	_engine_scene.disable()
	if _world_audit != null:
		var status: Variant = _engine(&"openrc_rt_get_status")
		_world_audit.end(int(status.get("rt_world_generation", -1)) if status is Dictionary else -1)


## VQ-RT-E4: stops tracing, removes every mark and disables the engine scene; retire and fail call it before any
## cast setting is restored, so no frame is drawn with both the traced and the shadow-map shadow.
func _end_engine_scene() -> void:
	if _engine_scene == null or not _engine_scene.enabled:
		return
	_stop_tracing()
	if _engine_ownership:
		_engine(EngineScene.OWNERSHIP, [false])
	_disable_engine_scene()


## Main thread, flight load. Collects and merges the static world once (VQ-RT-S5); nothing walks the scene later.
func _prepare_static() -> void:
	_static_plan = {}
	_static_nodes.clear()
	_static_sources.clear()
	_static_batches.clear()
	_source_states.clear()
	_source_burst_left = SOURCE_BURST_FRAMES
	if not world_casters:
		return
	if not is_instance_valid(world_root) or not world_root.is_inside_tree():
		_static_bind_error = "no field to trace"
		return
	# The reach filter and the triangle cap count from the pilot's eye: the flight camera at load.
	var observer := _camera.global_position if is_instance_valid(_camera) and _camera.is_inside_tree() \
		else world_root.global_position
	var started := Time.get_ticks_usec()
	# VQ-RT-E4: MultiMesh batches only for an engine-owned scene that traces them; the engine rules in engine mode.
	_static_plan = StaticCasters.prepare(StaticCasters.collect(world_root, _multimesh_api, _engine_rules,
		_whole_field()), observer, StaticCasters.WORLD_REACH_M, _engine_rules)
	_static_collect_ms = (Time.get_ticks_usec() - started) / 1000.0
	if str(_static_plan.get("error", "")) != "":
		_static_bind_error = str(_static_plan.error)
		return
	var policy: Variant = world_root.get_meta(StaticCasters.POLICY_META) if world_root.has_meta(StaticCasters.POLICY_META) else null
	_static_policy = weakref(policy) if is_instance_valid(policy) else null
	if is_instance_valid(workbench) and workbench.is_visible_in_tree() and workbench.mesh != null:
		_static_plan.nodes.append({"node": workbench, "exclusive": false, "transform": workbench.global_transform})
	for entry: Dictionary in _static_plan.nodes:
		var node := entry.node as MeshInstance3D
		_static_nodes.append({"node": weakref(node), "exclusive": bool(entry.exclusive),
			"traced_only": bool(entry.get("traced_only", false)), "transform": entry.transform,
			"whole_field": bool(entry.get("whole_field", false)), "people_cue": entry.get("cue_source") != null,
			"moving": MotionProxies.moves_with_wind(node)}) # VQ-RT-S9: a windsock's basket turns with the wind
		# visibility_changed also reaches a node when an ancestor is hidden; tree_exiting when it or an ancestor leaves.
		node.visibility_changed.connect(_on_static_visibility_changed)
		node.tree_exiting.connect(_on_static_tree_exiting)
	for source: Node3D in _static_plan.sources:
		_static_sources.append(weakref(source))
		var source_nodes: Array = []
		for entry: Dictionary in _static_plan.nodes:
			if entry.get("source") == source:
				source_nodes.append(weakref(entry.node))
		_source_states.append({"source": weakref(source), "nodes": source_nodes, "cursor": 0, "streak": 0, "hidden": false})
	for entry: Dictionary in (_static_plan.get("multimesh", {}) as Dictionary).get("batches", []):
		var batch := entry.node as MultiMeshInstance3D
		_static_batches.append({"node": weakref(batch), "exclusive": bool(entry.exclusive),
			"traced_only": bool(entry.get("traced_only", false)), "transform": entry.transform,
			"multimesh": entry.multimesh, "mesh": entry.mesh, "instance_count": int(entry.instance_count),
			"visible_count": int(entry.visible_count), "whole_field": bool(entry.get("whole_field", false)),
			"auto_only": bool(entry.get("auto_only", false))})
		batch.visibility_changed.connect(_on_batch_visibility_changed)
		batch.tree_exiting.connect(_on_batch_tree_exiting)
	# Whole field: a cue cell with people is confirmed like a shared source, over its meshes and the people it draws.
	for people_source: Dictionary in _static_plan.get("people_sources", []):
		var drawn: Array = []
		for node: Variant in (people_source.nodes as Array) + (people_source.batches as Array):
			drawn.append(weakref(node))
		_source_states.append({"source": weakref(people_source.source), "nodes": drawn, "cursor": 0, "streak": 0,
			"hidden": false, "people": true})
	_build_motion_proxies()
	_add_fixture_casters(observer)
	if not _static_nodes.is_empty() or not _static_batches.is_empty():
		add_to_group(WORLD_OWNER_GROUP)
		_static_check_due_ms = Time.get_ticks_msec() + STATIC_CHECK_MS


## VQ-RT-S9: the field lamps' solid hardware (light masts, flood heads' housings, the runway fixture rail) lives under
## the lamp owners beside the field (FIELD_LAMP_OWNERS), which the field collector never walks. Engine scene with
## ownership only: a part that casts natively is handed over like a shared prop, one that does not is traced only.
## Lamp faces and glows (quads, sprites, unshaded or blended surfaces) and anything animated stay out.
func _add_fixture_casters(observer: Vector3) -> void:
	_fixture_casters = 0
	if not (_engine_rules and _engine_ownership and world_casters) or not is_instance_valid(_sun):
		return
	var world: Node = _sun.get_parent()
	if world == null:
		return
	var shader_cache := {}
	for owner_name: String in FIELD_LAMP_OWNERS:
		var lamp_owner := world.get_node_or_null(owner_name)
		if lamp_owner == null:
			continue
		for found: Node in lamp_owner.find_children("*", "MeshInstance3D", true, false):
			var node := found as MeshInstance3D
			if node.mesh == null or node.mesh is QuadMesh or not node.is_visible_in_tree() \
					or MotionProxies.moves_with_wind(node) or StaticCasters.animated_reason(node, world) != "":
				continue
			var solid := false
			var refused := false
			for surface in node.mesh.get_surface_count():
				var why := StaticCasters.surface_reason(node, surface, shader_cache)
				if why == "":
					solid = true
				elif why != "blended":
					refused = true
			var box: AABB = node.global_transform * node.mesh.get_aabb()
			if not solid or refused or box.size.y < StaticCasters.FLAT_M \
					or box.get_center().distance_to(observer) > StaticCasters.WORLD_REACH_M + box.size.length() * 0.5:
				continue
			_static_nodes.append({"node": weakref(node), "exclusive": false,
				"traced_only": node.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_OFF,
				"transform": node.global_transform, "whole_field": false, "people_cue": false, "moving": false})
			node.visibility_changed.connect(_on_static_visibility_changed)
			node.tree_exiting.connect(_on_static_tree_exiting)
			_fixture_casters += 1


## Render thread. Rebuilds the TLAS from the main thread's snapshot. On seam B it then hands the frame's scene and
## lamps (`frame`, captured on the main thread) to the engine, or the disabled state when the build failed, so the
## renderer never traces a TLAS that is not valid for the frame. Seam A2 passes an empty `frame`.
func _commit_frame(registry: RefCounted, frame: Dictionary, instances: Variant = null, frame_spheres: Variant = null) -> void:
	if registry == null:
		return
	var built: bool = registry.commit(instances, frame_spheres)
	if int(frame.get("epoch", _publication_epoch)) != _publication_epoch or not _current_generation():
		return
	if not built:
		_commit_failed = true
	if frame.is_empty():
		return
	if built:
		_engine(&"openrc_rt_set_scene", [registry.tlas, frame.direction, frame.tan_radius, frame.samples, frame.spheres, 0])
		if frame.has("lamp_arguments"):
			_engine(frame.lamp_method, frame.lamp_arguments)
		if frame.has("ambient"):
			_engine(&"openrc_rt_set_ambient", [frame.ambient, frame.ambient_range, 1.0])
		if frame.has("specular"):
			_engine(&"openrc_rt_set_specular", [frame.specular, frame.specular_range, frame.specular_max_roughness, 1.0])
	else:
		_engine(&"openrc_rt_set_scene", [RID(), Vector3.UP, 0.0, 1, PackedVector4Array(), 0])
		_engine(&"openrc_rt_set_lights", [PackedVector4Array(), 1])
		if frame.has("ambient"):
			_engine(&"openrc_rt_set_ambient", [0, 1.0, 0.0])
		if frame.has("specular"):
			_engine(&"openrc_rt_set_specular", [0, 1.0, 0.35, 0.0])


## Main thread, after every presentation update of the frame and before the viewport is drawn.
func _pre_draw() -> void:
	if _costs == null:
		_prepare_draw()
		return
	_costs.begin()
	var start := Time.get_ticks_usec()
	_prepare_draw()
	_costs.finish(start)


func _prepare_draw() -> void:
	match state:
		State.BINDING:
			if _bind_error != "":
				_fail(_bind_error)
				bind_finished.emit(_bind_error)
				return # nothing was attached: the frame below needs a bound registry and effect
			elif _bound:
				if not integrated:
					_attach_effect()
				if _static_bind_error != "":
					_drop_static(_static_bind_error) # no chunks were built: the static world stays with the shadow maps
				if _engine_scene != null and not _begin_engine_scene():
					_fail(_bind_error)
					bind_finished.emit(_bind_error)
					return
				state = State.READY
				bind_finished.emit("")
		State.FAILED, State.RETIRED, State.IDLE:
			return
	if state == State.BINDING:
		return
	var started := Time.get_ticks_usec() if _costs != null else 0
	_check_static_world()
	if _costs != null:
		_costs.add(FrameCosts.WORLD, started)
	if _commit_failed or (_effect != null and _effect.last_error != ""):
		_fail(_effect.last_error if _effect != null and _effect.last_error != "" else "scene commit failed")
		return
	if not is_instance_valid(_model) or not is_instance_valid(_camera) or not is_instance_valid(_sun):
		_fail("flight objects were freed")
		return
	if _held:
		# A yield keeps the aircraft in the shadow maps: tracing as well would darken its shadow twice.
		if _scene_live:
			_stop_tracing()
		return
	if _script_sources_dirty and not _validate_sources():
		return
	# Ray tracing refines the native sun shadow; it does not override the player's shadow choice.
	var caster: DirectionalLight3D = ShadowSettings.casting_sun(_sun.get_world_3d()) if _sun.is_inside_tree() else null
	var casting := sun_casts(_sun, caster)
	var shown := _model.is_visible_in_tree()
	if not casting or not shown:
		if state == State.ACTIVE or state == State.READY:
			_restore_casting()
			state = State.SUSPENDED
		if reason != "yielded":
			reason = "native_shadows_inactive" if not casting else "aircraft hidden"
		# VQ-RT-N1: the lamps keep tracing while only the sun is out (at night, or with its shadow faded or off).
		if shown and reason != "yielded" and (_lamps_supported() or _ambient_wanted()):
			_submit_frame(null)
		elif _scene_live:
			_stop_tracing()
		return
	if state == State.SUSPENDED:
		if reason == "yielded":
			return
		state = State.READY
		_confirmed_from = -1
	_submit_frame(caster)
	if state == State.ACTIVE and _engine_scene != null:
		_recheck_engine_scene()
	if state == State.ACTIVE and _engine_ownership:
		if _costs != null:
			started = Time.get_ticks_usec()
		_poll_traced()
		if _costs != null:
			_costs.add(FrameCosts.POLL, started)
	var traced: int = _frames_submitted if integrated else int(_effect.traced_frames)
	if state == State.READY:
		# A2 traces without writing colour until the aircraft leaves the shadow maps.
		if _confirmed_from < 0:
			_confirmed_from = traced
		elif traced - _confirmed_from >= CONFIRM_FRAMES and not _held:
			_confirm(traced, caster)


## Takes the aircraft out of the shadow maps once tracing has been seen running. Seam B also requires the engine to
## report the scene in use, for the sun light that cast this frame; the status query waits for the render thread,
## so it runs once per attempt, and a scene that never confirms ends ray tracing.
func _confirm(traced: int, caster: DirectionalLight3D) -> void:
	var status := _engine_status() if integrated and _submitted_light == caster else {}
	var waiting_for_owner: bool = player_full and _engine_ownership and (status.get("engine_scene") != true
		or status.get("engine_shadow_ownership") != true)
	if integrated and (_submitted_light != caster or not status_confirms(status) or waiting_for_owner):
		if _engine_ownership and not waiting_for_owner and int(status.get("pending_builds", 0)) > 0:
			_wait_for_engine_builds(traced)
			return
		_confirm_attempts += 1
		_confirmed_from = traced
		if _confirm_attempts >= MAX_CONFIRM_ATTEMPTS:
			_fail("engine did not confirm the traced scene")
		return
	if _engine_scene != null and _engine_ownership:
		# Lane patch 0011: the engine keeps every instance it does not trace fully in the shadow maps, so a running
		# scene is enough; an engine error is recorded as a warning.
		_note_engine_error(status)
	elif _engine_scene != null:
		# VQ-RT-E4: the engine's own scene must be complete: enabled, no error or failed build, nothing queued and at
		# least one instance in its TLAS. Queued builds are progress (eight per frame): checked again later.
		var verdict: String = EngineScene.verdict(status)
		if verdict == EngineScene.PENDING:
			_wait_for_engine_builds(traced)
			return
		if verdict.begins_with("failed:"):
			_fail(verdict.trim_prefix("failed: "))
			return
		if verdict != "":
			_confirm_attempts += 1
			_confirmed_from = traced
			if _confirm_attempts >= MAX_CONFIRM_ATTEMPTS:
				_fail(verdict)
			return
		# VQ-RT-E4 stage 2: the batches leave the shadow maps only if the engine traces every item of them.
		_check_batches(status)
	if _take_casting():
		if _effect != null:
			_effect.apply_shadow = true
		_scene_confirmed = true
		_lost_tlas_checks = 0
		_confirm_attempts = 0
		_engine_pending_checks = 0
		_engine_check_due_ms = Time.get_ticks_msec() + ENGINE_CHECK_MS
		state = State.ACTIVE
		reason = ""


func _wait_for_engine_builds(traced: int) -> void:
	_engine_pending_checks += 1
	_confirmed_from = traced
	if _engine_pending_checks > MAX_ENGINE_PENDING_CHECKS:
		_fail("engine BLAS builds did not finish")


func _drawn_frames() -> int:
	return Engine.get_frames_drawn()


## One synchronous read per interval and completed draw. At night the same result checks
## the previous lamp buffer and repairs marks without taking ownership of the sun.
func _recheck_engine_scene() -> void:
	var now := Time.get_ticks_msec()
	if now < _engine_check_due_ms:
		return
	var drawn := _drawn_frames()
	if drawn <= _last_health_draw:
		return
	_last_health_draw = drawn
	_engine_check_due_ms = now + ENGINE_CHECK_MS
	var started := Time.get_ticks_usec() if _costs != null else 0
	_check_scene_health()
	if _costs != null:
		_costs.health_checks += 1
		_costs.add(FrameCosts.HEALTH, started)


func _check_scene_health() -> void:
	var status := _engine_status()
	if _engine_ownership:
		# Lane patch 0011: a health check only; the engine owns each instance's shadow frame by frame.
		if _ownership_health(status):
			if _submitted_light == null and player_full:
				_check_lamp_scene(status)
			_engine_scene.refresh(_static_nodes, _static_batches)
			if _sample_generation != _engine_scene.sample_generation:
				_take_aircraft_sample()
			elif _engine_scene.aircraft_visibility_changed:
				_take_aircraft_sample(true)
		return
	_check_batches(status)
	var verdict: String = EngineScene.verdict(status)
	if verdict == "" or verdict == EngineScene.PENDING:
		# A replaced mesh lost its mark in the engine (crash parts, a broken propeller): mark it again.
		_engine_scene.refresh(_static_nodes, _static_batches)
		return
	if verdict.begins_with("failed:"):
		_fail(verdict.trim_prefix("failed: "))
		return
	_restore_casting()
	_engine_scene.unmark_all()
	_engine_scene.set_aircraft(_model)
	state = State.READY
	reason = "engine scene lost: " + verdict
	_confirmed_from = -1


## Publishes this frame. `caster` is the sun light ShadowSettings selected this frame, or null when only lamps trace;
## a lamps-only frame without lamps turns the scene off. Nodes are read here; the build and hand-over run on the
## render thread.
func _submit_frame(caster: DirectionalLight3D) -> void:
	var lamps: Array[Dictionary] = []
	if _lamps_supported():
		var start := Time.get_ticks_usec() if _costs != null else 0
		lamps = _select_lamps()
		if _costs != null:
			_costs.add(FrameCosts.LIGHTS, start)
	if caster == null and lamps.is_empty() and not _ambient_wanted():
		if _scene_live:
			_stop_tracing()
		return
	if _engine_scene != null:
		_submit_engine_frame(caster, lamps)
		return
	_registry.include_exclusive = _reconcile_static()
	_registry.snapshot()
	# One frame: the TLAS and the spheres the render thread uses come from this snapshot, not a newer one.
	var snapshot: Dictionary = _registry.frame()
	_scene_live = true
	_submitted_light = caster
	if not integrated:
		RenderingServer.call_on_render_thread(_commit_frame.bind(_registry, {}, snapshot.instances, snapshot.spheres))
		_update_light()
		_effect.enabled = true
		return
	var frame := {"spheres": PackedVector4Array(snapshot.spheres), "epoch": _publication_epoch}
	if caster != null:
		# The direction of the very light that casts this frame: the engine applies the traced term to the
		# directional light whose direction matches it.
		frame.direction = caster.global_transform.basis.z
		frame.tan_radius = tan(deg_to_rad(maxf(caster.light_angular_distance, 0.01) * 0.5))
		frame.samples = samples
		_frames_submitted += 1
	else:
		# Matches no directional light, so the sun keeps its shadow-map shadow and only the listed lamps trace.
		frame.direction = Lights.decoy_direction([_sun.global_transform.basis.z] if _sun.is_inside_tree() else [])
		frame.tan_radius = 0.0
		frame.samples = 1
	if not lamps.is_empty() or _lights_live:
		frame.lamp_method = _lamp_method()
		frame.lamp_arguments = _lamp_arguments(lamps, Lights.light_samples(samples))
		_lights_live = not lamps.is_empty()
	if not lamps.is_empty():
		_lamp_frames += 1
	if _ambient_api:
		frame.ambient = ambient_samples
		frame.ambient_range = ambient_range_m
	if _specular_api:
		frame.specular = specular_samples
		frame.specular_range = specular_range_m
		frame.specular_max_roughness = specular_max_roughness
	_lamps = lamps
	RenderingServer.call_on_render_thread(_commit_frame.bind(_registry, frame, snapshot.instances, snapshot.spheres))


## A match confirms selection in the scene, not a particular pixel.
func _check_lamp_scene(status: Dictionary) -> void:
	# Patch 0006 keeps a failed build's diagnostic until the scene is disabled.
	# A later active, populated draw with matched lights proves the TLAS recovered.
	var error := str(status.get("engine_error", ""))
	var tlas_error := error == "TLAS build failed" or error.begins_with("TLAS creation failed (capacity ")
	_lamps_confirmed = _lights_live and status.get("enabled") == true and status.get("active") == true \
		and status.get("engine_scene") == true and status.get("engine_shadow_ownership") == true \
		and (error.is_empty() or tlas_error) and int(status.get("tlas_instances", 0)) > 0 \
		and int(status.get("traced_instances", 0)) > 0 and int(status.get("light_count", 0)) == _lamps.size() \
		and int(status.get("light_samples", 0)) == Lights.light_samples(samples) and int(status.get("lights_matched", 0)) > 0


## VQ-RT-E4, main thread: the engine rebuilds its TLAS from the marked instances before the scenario is drawn, so
## the frame's parameters are sent from here. frame_pre_draw runs on the main thread before the draw is queued, and
## these RenderingServer methods are queued commands, so they apply to this frame as the render-thread commit does in
## script mode. The marks follow the static world's exclusive state of this frame (no-ops when unchanged).
func _submit_engine_frame(caster: DirectionalLight3D, lamps: Array[Dictionary]) -> void:
	if caster == null and _engine_ownership and _current_generation():
		# A sunless scene may have only ambient or glossy rays. Wait for its own
		# draws, including after restart, before inspecting the previous submission.
		if _lamp_check_draw < 0 or not _scene_live or _submitted_light != null:
			_lamp_check_draw = _drawn_frames() + CONFIRM_FRAMES
		elif _drawn_frames() >= _lamp_check_draw:
			_recheck_engine_scene()
			if not _scene_live:
				return # restart or failure withdrew the scene
	else:
		_lamp_check_draw = -1
	if caster != null or lamps.is_empty() or not _lights_live:
		_lamps_confirmed = false
	var started := Time.get_ticks_usec() if _costs != null else 0
	if _motion_proxies != null:
		_motion_proxies.update() # VQ-RT-S9: the cloth's stand-ins follow this frame's shape before the TLAS build
	if _costs != null:
		_costs.add(FrameCosts.CLOTH, started)
		started = Time.get_ticks_usec()
	var exclusive := _reconcile_static()
	if _costs != null:
		_costs.add(FrameCosts.RECONCILE, started)
		started = Time.get_ticks_usec()
	var first_marks: bool = not _engine_scene.live
	_engine_scene.mark_all(_static_nodes, exclusive, _static_batches)
	if first_marks and _engine_ownership:
		_take_aircraft_sample()
	if _costs != null:
		_costs.add(FrameCosts.MARKS, started)
		started = Time.get_ticks_usec()
	_scene_live = true
	_submitted_light = caster
	if caster != null:
		_engine(&"openrc_rt_set_scene", [RID(), caster.global_transform.basis.z,
			tan(deg_to_rad(maxf(caster.light_angular_distance, 0.01) * 0.5)), samples, _no_spheres, capture_sample])
		_frames_submitted += 1
	else:
		# Matches no directional light, so the sun keeps its shadow-map shadow and only the listed lamps trace.
		_engine(&"openrc_rt_set_scene", [RID(),
			Lights.decoy_direction([_sun.global_transform.basis.z] if _sun.is_inside_tree() else []), 0.0, 1, _no_spheres, capture_sample])
	if not lamps.is_empty() or _lights_live:
		_engine(_lamp_method(), _lamp_arguments(lamps, Lights.light_samples(samples)))
		_lights_live = not lamps.is_empty()
	if not lamps.is_empty():
		_lamp_frames += 1
	if _ambient_api:
		_engine(&"openrc_rt_set_ambient", [ambient_samples, ambient_range_m, 1.0])
	if _specular_api:
		_engine(&"openrc_rt_set_specular", _specular_arguments())
	if _emissive != null:
		_emissive.update(_model, _emission_wanted())
	_lamps = lamps
	if _costs != null:
		_costs.add(FrameCosts.SUBMIT, started)


## VQ-RT-N2b: the emission reaches the image only through specular rays that show hit colours (patch 0010).
func _emission_wanted() -> bool:
	return _specular_api and specular_samples > 0 and specular_hit_color and _engine_has(EngineScene.COLOR)


## The arguments of openrc_rt_set_specular: the fifth (hit colour, patch 0010) only when the engine has the colour API.
func _specular_arguments() -> Array:
	var arguments: Array = [specular_samples, specular_range_m, specular_max_roughness, 1.0]
	if _engine_has(EngineScene.COLOR):
		arguments.append(specular_hit_color)
	return arguments


## The ambient and specular terms need the scene alive even when neither the sun nor a lamp traces.
func _ambient_wanted() -> bool:
	return (_ambient_api and ambient_samples > 0) or (_specular_api and specular_samples > 0)


func _current_generation() -> bool:
	return _generation == _world_generation


## Turns tracing off for the current owner. A delayed retire cannot clear the next flight.
func _stop_tracing() -> void:
	_publication_epoch += 1
	_lost_tlas_checks = 0
	_scene_live = false
	_scene_confirmed = false
	_lamps_confirmed = false
	_lamp_check_draw = -1
	_submitted_light = null
	_lamps = []
	_lamp_ids = []
	if integrated:
		if not _current_generation():
			_lights_live = false
			return
		var engine_owned: bool = _engine_scene != null and _engine_scene.enabled
		# VQ-RT-E4: with the engine scene on, the TLAS argument is ignored and only a zero sun direction stops tracing.
		_engine(&"openrc_rt_set_scene", [RID(), Vector3.ZERO if engine_owned else Vector3.UP, 0.0, 1, _no_spheres, capture_sample])
		if engine_owned:
			_engine_scene.unmark_all()
		if _lights_live:
			_lights_live = false
			_engine(&"openrc_rt_set_lights", [PackedVector4Array(), 1])
		if _ambient_api:
			_engine(&"openrc_rt_set_ambient", [0, 1.0, 0.0])
		if _specular_api:
			_engine(&"openrc_rt_set_specular", [0, 1.0, 0.35, 0.0])
		return
	if _effect != null:
		_effect.enabled = false
		_effect.apply_shadow = false


func _lamp_method() -> StringName:
	return &"openrc_rt_set_light_sources" if _native_light_sources else &"openrc_rt_set_lights"


func _lamp_arguments(lamps: Array, rays: int) -> Array:
	if not _native_light_sources:
		return [Lights.pack(lamps), rays]
	var ids := PackedInt64Array()
	var stops := PackedFloat32Array()
	for lamp: Dictionary in lamps:
		ids.append(lamp.base_id)
		stops.append(lamp.stop)
	if not _lamp_apertures:
		return [ids, stops, rays]
	var radii := PackedFloat32Array()
	var counts := PackedInt32Array()
	for lamp: Dictionary in lamps:
		radii.append(lamp.radius_m)
		if _disc_transition and lamp.has("disc_step"):
			counts.append(Lights.DISC_TRANSITION_TOKEN + int(lamp.disc_step))
		else:
			counts.append(lamp.rays)
	if _lamp_strips:
		var axes := PackedVector3Array()
		for lamp: Dictionary in lamps:
			axes.append(lamp.get("strip_half_axis", Vector3.ZERO))
		return [ids, stops, rays, radii, counts, axes]
	return [ids, stops, rays, radii, counts]


func _lamps_supported() -> bool:
	return integrated and trace_lights and _lamp_api


## VQ-RT-N2: rescan the lamp candidates before the next traced frame (a light was created, re-parented or freed).
func request_lamp_rescan() -> void:
	_lamp_scan_in = 0


## Watches the tree for new lights while lamps are traced, so a light created lazily (an aperture light at its first
## strobe pulse) is listed in the frame it first shines. Nothing is connected while lamps are not traced.
func _watch_lamps() -> void:
	if _lamp_watch != null or not _lamps_supported() or not is_instance_valid(_model) or not _model.is_inside_tree():
		return
	_lamp_watch = _model.get_tree()
	_lamp_watch.node_added.connect(_on_node_added)


func _unwatch_lamps() -> void:
	if _lamp_watch != null and is_instance_valid(_lamp_watch) and _lamp_watch.node_added.is_connected(_on_node_added):
		_lamp_watch.node_added.disconnect(_on_node_added)
		if _lamp_watch.node_removed.is_connected(_on_neighbor_removed):
			_lamp_watch.node_removed.disconnect(_on_neighbor_removed)
	_lamp_watch = null
	_neighbors_initialized = false
	_native_neighbors.clear()


func _on_neighbor_removed(node: Node) -> void:
	if node is SpotLight3D or node is OmniLight3D:
		_native_neighbors.erase(node.get_instance_id())


func _on_node_added(node: Node) -> void:
	if node is Light3D:
		_lamp_scan_in = 0
		if _neighbors_initialized and (node is SpotLight3D or node is OmniLight3D):
			_native_neighbors[node.get_instance_id()] = weakref(node)


## Patch 0002 matches by position across every positional light in the draw. Keep neighbors
## beyond the eligible fixture owners so an unselected lamp cannot inherit another lamp's ray.
func _prepare_neighbors() -> void:
	if _neighbors_initialized:
		return
	_lamp_scan_in = 0
	for node: Node in _model.get_tree().root.find_children("*", "Light3D", true, false):
		if node is SpotLight3D or node is OmniLight3D:
			_native_neighbors[node.get_instance_id()] = weakref(node)
	if _lamp_watch != null:
		_lamp_watch.node_removed.connect(_on_neighbor_removed)
	_neighbors_initialized = true


static func _render_transform(node: Node3D) -> Transform3D:
	if node.is_physics_interpolated_and_enabled():
		return node.get_global_transform_interpolated()
	return node.global_transform


static func _ambiguous(position: Vector3, instance: int, neighbors: Dictionary) -> bool:
	for other: int in neighbors:
		if other != instance and position.distance_squared_to(neighbors[other]) <= Lights.MATCH_DISTANCE_SQUARED:
			return true
	return false


## This frame's lamps by the VQ-RT-N2 policy (render/ray_tracing/light_selection.gd). Reads only the short candidate
## list; it is rescanned every LAMP_RESCAN_FRAMES frames and on request. Lights read here were updated by the frame's
## process step, so a strobe lit this frame is listed this frame and a dark one costs no slot.
func _select_lamps() -> Array[Dictionary]:
	if not _model.is_inside_tree():
		return []
	var started := Time.get_ticks_usec() if _costs != null else 0
	if _lamp_watch == null:
		_watch_lamps() # the aircraft entered the tree after configure
	var managed := SceneLightPolicy.level > 0
	var neighbor_positions := {}
	if managed:
		_prepare_neighbors()
	if managed and not _native_light_sources:
		var scenario := _model.get_world_3d()
		for instance: int in _native_neighbors:
			var neighbor := (_native_neighbors[instance] as WeakRef).get_ref() as Light3D
			if is_instance_valid(neighbor) and neighbor.is_visible_in_tree() and neighbor.get_world_3d() == scenario:
				neighbor_positions[instance] = _render_transform(neighbor).origin
	elif not managed and _neighbors_initialized:
		if _lamp_watch != null and _lamp_watch.node_removed.is_connected(_on_neighbor_removed):
			_lamp_watch.node_removed.disconnect(_on_neighbor_removed)
		_neighbors_initialized = false
		_native_neighbors.clear()
		_lamp_scan_in = 0
	_lamps_ambiguous = 0
	_ambiguous_fixtures.clear()
	_lamp_scan_in -= 1
	if _lamp_scan_in <= 0 or _scanned_maximum != (SceneLightPolicy.level == 5):
		_scanned_maximum = SceneLightPolicy.level == 5
		_scan_lamps()
	if _costs != null:
		_costs.add(FrameCosts.LIGHT_DISCOVERY, started)
		started = Time.get_ticks_usec()
	var candidates: Array = []
	_lamp_role_lit.fill(0)
	var to_model := Transform3D.IDENTITY
	var metres_per_unit := 0.0
	for entry: Dictionary in _lamp_candidates:
		var light := (entry.light as WeakRef).get_ref() as Light3D
		if light == null or not light.is_inside_tree():
			_lamp_scan_in = 0 # freed or taken out of the tree: rescan before the next frame
			continue
		if light.is_visible_in_tree() and light.light_energy > 0.0:
			# The rendered origin: read after every presentation update, as the engine matches it within 2 cm.
			var spot := light as SpotLight3D
			var transform := _render_transform(light) if managed else light.global_transform
			var position := transform.origin
			_lamp_role_lit[int(entry.kind)] += 1
			if managed and not _native_light_sources and _ambiguous(position, light.get_instance_id(), neighbor_positions):
				_lamps_ambiguous += 1
				_ambiguous_fixtures.append(str(light.get_meta("scene_light_fixture_id", entry.id)))
				continue
			# Reuse the scoring input until the next scan. select_ranked makes fresh
			# output rows, so later samples cannot change a submitted frame.
			if not entry.has("sample"):
				entry.sample = {"kind": entry.kind, "stop": entry.stop, "active": true, "id": entry.id,
					"fixture_id": null if managed else entry.id, "binding_revision": 0}
			var sample: Dictionary = entry.sample
			if managed:
				# Field nodes are reused. Both the fixture and its generation can
				# change between draws without a tree notification.
				var fixture_id := str(light.get_meta("scene_light_fixture_id", entry.id))
				var revision := int(light.get_meta("scene_light_binding_revision", 0))
				if fixture_id != sample.fixture_id or revision != sample.binding_revision:
					sample.fixture_id = fixture_id
					sample.binding_revision = revision
					sample.id = "%s/%s@%d:%d" % [entry.id, fixture_id, light.get_instance_id(), revision]
				if int(entry.kind) == Lights.Kind.FIELD:
					sample.stop = Lights.field_stop(Lights.field_family(str(light.get_meta("role", "")), str(light.name)))
			if entry.dynamic:
				# The wash moves with the lamps that are lit (a flash pulls it to the strobe): stop from this frame's place.
				if metres_per_unit <= 0.0:
					to_model = (_render_transform(_model) if managed else _model.global_transform).affine_inverse()
					metres_per_unit = _metres_per_unit()
				sample.stop = Lights.carried_stop(to_model * position, Vector3.ZERO, _bounds, metres_per_unit)
			sample.position = position
			sample.base_id = light.get_base().get_id()
			sample.energy = light.light_energy
			sample.color = light.light_color.srgb_to_linear()
			sample.range = spot.spot_range if spot != null else (light as OmniLight3D).omni_range
			if spot != null:
				sample.direction = (-transform.basis.z).normalized()
				sample.cone_deg = spot.spot_angle
			if _lamp_apertures:
				var diameter := float(entry.get("diameter_m", light.get_meta("lamp_diameter_m", 2.0 * light.light_size)))
				sample.radius_m = clampf(0.5 * diameter, 0.0, 10.0) if is_finite(diameter) else 0.0
				if entry.kind == Lights.Kind.STRIP:
					sample.erase("strip_half_axis")
				if _lamp_strips and entry.kind == Lights.Kind.STRIP and _emissive != null and _emission_wanted():
					var axis := _strip_half_axis(light)
					if axis != Vector3.ZERO and _isolated_strip(light, position, axis, sample.stop, _emissive.marked_nodes()):
						sample.strip_half_axis = axis
						sample.radius_m = 0.0
			candidates.append(sample)
	# Scored at the observer (the camera) and at the aircraft.
	var observer: Variant = null
	if is_instance_valid(_camera) and _camera.is_inside_tree():
		observer = _render_transform(_camera).origin if managed else _camera.global_position
	var aircraft := _render_transform(_model).origin if managed else _model.global_position
	_lamp_view_in -= 1
	if _lamp_view_in <= 0:
		_lamp_view_in = LAMP_VIEW_FRAMES
		_lamp_view = _camera_view(managed)
	if _costs != null:
		_costs.add(FrameCosts.LIGHT_SAMPLING, started)
		started = Time.get_ticks_usec()
	var result := Lights.select_ranked(candidates, aircraft, observer, _lamp_ids, _max_lights, managed, _lamp_view, SceneLightPolicy.level == 5, _lamp_audit)
	if _costs != null:
		_costs.add(FrameCosts.LIGHT_RANKING, started)
	_lamp_ids = result.ids
	_lamps_dropped = int(result.dropped) + _lamps_ambiguous
	var chosen: Array[Dictionary] = result.list
	if _lamp_apertures:
		for lamp in chosen:
			lamp.radius_m = candidates[lamp.order].radius_m
			if candidates[lamp.order].has("strip_half_axis"):
				lamp.strip_half_axis = candidates[lamp.order].strip_half_axis
			lamp.rays = Lights.aperture_samples(lamp, observer)
			if _disc_transition:
				var step := Lights.disc_transition(lamp, observer)
				if step:
					lamp.disc_step = step
					lamp.rays = 5
	return chosen


## VQ-RT-N2: the flight camera's view volume for the lamps' view score, or {} when it is not a perspective camera in
## the tree. Read at most every LAMP_VIEW_FRAMES frames.
func _camera_view(managed: bool) -> Dictionary:
	if not is_instance_valid(_camera) or not _camera.is_inside_tree() or _camera.projection != Camera3D.PROJECTION_PERSPECTIVE:
		return {}
	var size := _camera.get_viewport().get_visible_rect().size
	if size.x <= 0.0 or size.y <= 0.0:
		return {}
	var aspect := size.x / size.y
	# Camera3D.fov is the vertical angle unless the camera keeps its width.
	var fov_y := _camera.fov
	if _camera.keep_aspect == Camera3D.KEEP_WIDTH:
		fov_y = rad_to_deg(2.0 * atan(tan(deg_to_rad(_camera.fov) * 0.5) / aspect))
	return Lights.view_volume(_render_transform(_camera) if managed else _camera.global_transform, fov_y, aspect)


func _metres_per_unit() -> float:
	var model_scale := _model.global_transform.basis.get_scale().abs()
	return (model_scale.x + model_scale.y + model_scale.z) / 3.0


## Rebuilds the lamp candidates: every omni and spot light under the aircraft's night kit (internal children included),
## by role (`carried_role`), and the omni and spot lights of the field's lamp owners. Stops are set here from the
## bind-time bounds and the lamp hardware, except the wash's, which moves (see `_select_lamps`).
func _scan_lamps() -> void:
	_lamp_scan_in = LAMP_RESCAN_FRAMES
	_lamp_view_in = 0 # new candidates are scored against the camera's view of this frame
	_lamp_scans += 1
	_lamp_candidates.clear()
	_lamp_role_candidates.resize(Lights.Kind.size())
	_lamp_role_lit.resize(Lights.Kind.size())
	_lamp_role_candidates.fill(0)
	_lamps_unclassified = 0
	for kit_path in NIGHT_KITS:
		var kit := _model.get_node_or_null(kit_path) if is_instance_valid(_model) and _model.is_inside_tree() else null
		if kit == null:
			continue
		var to_model := _model.global_transform.affine_inverse()
		var metres_per_unit := _metres_per_unit()
		for node: Node in kit.find_children("*", "Light3D", true, false):
			var light := node as Light3D
			if not light.is_inside_tree() or not (light is SpotLight3D or light is OmniLight3D):
				continue
			var role := carried_role(light)
			var kind := role if role >= 0 else (Lights.Kind.LANDING if light is SpotLight3D else Lights.Kind.WASH)
			if role < 0:
				_lamps_unclassified += 1
			var stop := 0.0
			if role == Lights.Kind.NAV or role == Lights.Kind.STROBE:
				stop = Lights.aperture_stop(_aperture_offset(light))
			elif role == Lights.Kind.STRIP:
				stop = Lights.strip_stop(_strip_width(light))
			else: # landing beams along their axis, the wash and unknown omni lights to the nearest face
				var local := to_model * light.global_transform
				var forward := (local.basis * Vector3.FORWARD).normalized() if light is SpotLight3D else Vector3.ZERO
				stop = Lights.carried_stop(local.origin, forward, _bounds, metres_per_unit)
			_lamp_role_candidates[kind] += 1
			_lamp_candidates.append({"light": weakref(light), "id": str(light.get_path()), "kind": kind, "stop": stop,
				"dynamic": role == Lights.Kind.WASH})
			if _lamp_apertures and role in [Lights.Kind.LANDING, Lights.Kind.NAV, Lights.Kind.STROBE]:
				var lens := light.get_parent() as MeshInstance3D
				if role == Lights.Kind.LANDING:
					var label := "nose_lamp" if light.name == HELI_LANDING_NAME else String(light.name).replace(LANDING_PREFIX, "landing_lamp")
					lens = kit.get_node_or_null(NodePath(label)) as MeshInstance3D
				if lens != null and lens.mesh != null:
					# Fitted hardware owns the physical diameter. Factory sprites expose only their optical size.
					var material := lens.get_active_material(0) as ShaderMaterial
					var size_m: Variant = material.get_shader_parameter("size_m") if material != null else null
					if lens.has_meta("lamp_diameter_m") or size_m is float:
						_lamp_candidates.back().diameter_m = lens.get_meta("lamp_diameter_m", size_m)
	var world: Node = _sun.get_parent() if is_instance_valid(_sun) else null
	if world == null:
		return
	var lamp_owners: Array[Node] = []
	if is_instance_valid(workbench):
		lamp_owners.append(workbench)
	for owner_name: String in FIELD_LAMP_OWNERS:
		lamp_owners.append(world.get_node_or_null(owner_name))
	if is_instance_valid(world_root) and world_root.is_inside_tree():
		for owner_path: String in SCENERY_LAMP_OWNERS:
			lamp_owners.append(world_root.get_node_or_null(owner_path))
	for lamp_owner: Node in lamp_owners:
		if lamp_owner == null:
			continue
		for node: Node in lamp_owner.find_children("*", "Light3D", true, false):
			if node is SpotLight3D or node is OmniLight3D:
				_lamp_role_candidates[Lights.Kind.FIELD] += 1
				_lamp_candidates.append({"light": weakref(node), "id": str(node.get_path()), "kind": Lights.Kind.FIELD,
					"stop": Lights.field_stop(Lights.field_family(str(node.get_meta("role", "")), str(node.name))),
					"dynamic": false})

	if _neighbors_initialized:
		# Managed fixtures attached to decorative scenery can live outside the field's legacy owners.
		var known := {}
		for entry: Dictionary in _lamp_candidates:
			var source := (entry.light as WeakRef).get_ref() as Light3D
			if is_instance_valid(source):
				known[source.get_instance_id()] = true
		for instance: int in _native_neighbors:
			if known.has(instance):
				continue
			var source := (_native_neighbors[instance] as WeakRef).get_ref() as Light3D
			if not is_instance_valid(source) or (not _scanned_maximum and not source.has_meta("scene_light_fixture_id")) or source.get_world_3d() != _model.get_world_3d():
				continue
			_lamp_role_candidates[Lights.Kind.FIELD] += 1
			_lamp_candidates.append({"light": weakref(source), "id": str(source.get_path()), "kind": Lights.Kind.FIELD,
				"stop": Lights.field_stop(Lights.field_family(str(source.get_meta("role", "")), str(source.name))),
				"dynamic": false})


## VQ-RT-N2: the role of a light carried in the night kit, from the names the lighting code gives it, or -1.
static func carried_role(light: Light3D) -> int:
	var label := str(light.name)
	if light is SpotLight3D and (label.begins_with(LANDING_PREFIX) or label == HELI_LANDING_NAME):
		return Lights.Kind.LANDING
	if label == NAV_NAME or (light is SpotLight3D and label == HELI_NAV_NAME):
		return Lights.Kind.NAV
	if label == STROBE_NAME:
		return Lights.Kind.STROBE
	if label.begins_with(STRIP_PREFIX):
		return Lights.Kind.STRIP
	if light is OmniLight3D and label == LampWash.NAME:
		return Lights.Kind.WASH
	return -1


## Height of an aperture light above its lamp's seat in metres: the light is placed at the seat plus the outward normal
## times the lamp's aperture offset (lighting_vfx.gd _sample_aperture), so the distance measures it at any model scale.
static func _aperture_offset(light: Light3D) -> float:
	var lamp := light.get_parent() as Node3D
	if lamp == null:
		return 0.0
	var offset := light.global_position.distance_to(lamp.global_position)
	return offset if is_finite(offset) else float(lamp.get_meta("lamp_aperture_offset_m", 0.0))


## Only associate a tape when its own emitter is registered and no other
## emissive mesh overlaps the segment's matching tolerance.
static func _isolated_strip(light: Light3D, center: Vector3, axis: Vector3, stop: float, emitters: Array) -> bool:
	var tape := light.get_parent() as MeshInstance3D
	if tape == null:
		return false
	var shell: Variant = tape.get_meta("passive_shell", false)
	var target := (shell as WeakRef).get_ref() as MeshInstance3D if shell is WeakRef else tape
	if target == null or not emitters.has(target):
		return false
	for other: GeometryInstance3D in emitters:
		if other == target or not other.is_inside_tree():
			continue
		var bounds := (_render_transform(other) * other.get_aabb()).grow(stop + 0.002)
		if bounds.has_point(center) or bounds.intersects_segment(center - axis, center + axis) != null:
			return false
	return true


## The spill light is mounted halfway along the accepted centerline. A single
## straight segment cannot represent folds or bends outside the tape footprint.
static func _strip_half_axis(light: Light3D) -> Vector3:
	var strip := light.get_parent() as MeshInstance3D
	if strip == null or not strip.has_meta("lighting_centerline"):
		return Vector3.ZERO
	var path: Variant = strip.get_meta("lighting_centerline")
	if not path is PackedVector3Array or path.size() < 2:
		return Vector3.ZERO
	var line: PackedVector3Array = path
	var basis := _render_transform(strip).basis
	var chord := basis * (line[-1] - line[0])
	var length := chord.length()
	if not is_finite(length) or length < 0.002 or length > 8.0:
		return Vector3.ZERO
	var direction := chord / length
	var previous := 0.0
	for i in range(1, line.size() - 1):
		var point := basis * (line[i] - line[0])
		var along := point.dot(direction)
		if not point.is_finite() or along <= previous or along >= length \
				or (point - direction * along).length() > 0.5 * _strip_width(light):
			return Vector3.ZERO
		previous = along
	return chord * 0.5


## Width of the tape a strip spill light belongs to, as lighting_vfx.gd _spill_mount reads it; 0 when unknown.
static func _strip_width(light: Light3D) -> float:
	var strip := light.get_parent() as MeshInstance3D
	if strip == null:
		return 0.0
	var width: Variant = strip.get_meta("lighting_width_m") if strip.has_meta("lighting_width_m") else null
	if width == null:
		var material := strip.get_active_material(0) as ShaderMaterial
		width = material.get_shader_parameter("width_m") if material != null else null
	return float(width) if width is float or width is int else 0.0


## VQ-RT-N2 status: per role the candidates at the last scan, the lit ones, the chosen and the lit ones dropped.
## VQ-RT-N2b: the limit in use and, from `status` (patch 0016), the lights the engine's last render matched to the list.
## A listed light outside every rendered view is not matched either, and the render may predate the last list, so a
## count below the list is a warning (`unmatched_reads`), not a failure; a steady shortfall means the 2 cm match failed.
func _describe_lamps(status: Dictionary = {}) -> Dictionary:
	if status.has("lights_matched"):
		_lamps_matched = int(status.lights_matched)
		if _lamps_matched < _lamps.size():
			_lamps_unmatched_reads += 1
	var listed := []
	var chosen := PackedInt32Array()
	chosen.resize(Lights.Kind.size())
	for lamp: Dictionary in _lamps:
		chosen[int(lamp.kind)] += 1
		listed.append({"role": Lights.KIND_NAMES[int(lamp.kind)], "stop_m": snappedf(float(lamp.stop), 0.001),
			"distance_m": snappedf(float(lamp.distance), 0.01), "score": snappedf(float(lamp.get("score", 0.0)), 0.001),
			"view_score": snappedf(float(lamp.get("view_score", 0.0)), 0.00001),
			"fixture_id": lamp.get("fixture_id", lamp.get("id", "")), "binding_revision": lamp.get("binding_revision", 0),
			"reserved": bool(lamp.get("reserved", false))})
		if _native_light_sources and status.has("light_buffer_sources"):
			listed.back().in_light_buffer = (status.light_buffer_sources as PackedInt64Array).has(lamp.base_id)
		if lamp.has("radius_m"):
			listed.back().radius_m = lamp.radius_m
			listed.back().rays = lamp.rays
			if lamp.has("disc_step"):
				listed.back().disc_far_weight = lamp.disc_step * 0.125
			if lamp.has("strip_half_axis"):
				listed.back().strip_length_m = 2.0 * lamp.strip_half_axis.length()
	var roles := {}
	for kind in Lights.Kind.size():
		var candidates := _lamp_role_candidates[kind] if kind < _lamp_role_candidates.size() else 0
		var lit := _lamp_role_lit[kind] if kind < _lamp_role_lit.size() else 0
		roles[Lights.KIND_NAMES[kind]] = {"candidates": candidates, "lit": lit, "chosen": chosen[kind],
			"dropped": maxi(lit - chosen[kind], 0)}
	var data := {"enabled": _lamps_supported(), "max": _max_lights, "native_light_sources": _native_light_sources,
		"light_apertures": _lamp_apertures, "light_strips": _lamp_strips, "count": _lamps.size(), "dropped": _lamps_dropped,
		"ambiguous": _lamps_ambiguous, "ambiguous_fixtures": _ambiguous_fixtures.duplicate(), "matched": _lamps_matched, "unmatched_reads": _lamps_unmatched_reads,
		"samples": Lights.light_samples(samples), "frames": _lamp_frames, "candidates": _lamp_candidates.size(),
		"scans": _lamp_scans, "watching": _lamp_watch != null, "unclassified": _lamps_unclassified, "roles": roles,
		"view": not _lamp_view.is_empty(), "view_radius_m": Lights.VIEW_RADIUS_M,
		"list": listed}
	if native_light_slots:
		var available := _engine_has(Lights.SlotAudit.PLAN)
		data.slot_route = "unavailable" if not available else ("audit" if audit_gates else "inactive")
		if _lamp_audit != null and _lamp_audit.use_native:
			data.slot_route = "native"
	if _lamp_audit != null:
		if _lamp_audit.use_native:
			data.native_slots = _lamp_audit.describe()
		else:
			data.slot_audit = _lamp_audit.describe()
	return data


func _attach_effect() -> void:
	_effect = Composite.new()
	_effect.registry = _registry
	_effect.samples = samples
	_effect.enabled = false
	_effect.apply_shadow = false
	if _camera.compositor == null:
		_camera.compositor = Compositor.new()
	var effects := _camera.compositor.compositor_effects
	effects.append(_effect)
	_camera.compositor.compositor_effects = effects


## S3 publishes a per-environment sample for the current interpolated sky.
## Other routes keep their existing estimate.
func _rendered_sky_ambient() -> Vector3:
	if _environment != null and _environment.has_meta(&"rt_column_ambient"):
		return _environment.get_meta(&"rt_column_ambient")
	return sky_ambient.call()


## Direction, disc size and the share of sunlight on a diffuse surface, from the nodes the renderer uses.
func _update_light() -> void:
	_effect.light_direction = _sun.global_transform.basis.z
	_effect.light_tan_radius = tan(deg_to_rad(maxf(_sun.light_angular_distance, 0.01) * 0.5))
	var sun_color := _sun.light_color.srgb_to_linear()
	var direct := Vector3(sun_color.r, sun_color.g, sun_color.b) * _sun.light_energy * clampf(_sun.shadow_opacity, 0.0, 1.0)
	var ratio := SKY_AMBIENT_FALLBACK
	if _environment != null and _environment.ambient_light_source == Environment.AMBIENT_SOURCE_COLOR:
		var ambient_color := _environment.ambient_light_color.srgb_to_linear()
		var ambient := Vector3(ambient_color.r, ambient_color.g, ambient_color.b) * _environment.ambient_light_energy
		ratio = Vector3(direct.x / maxf(ambient.x, 1e-4), direct.y / maxf(ambient.y, 1e-4), direct.z / maxf(ambient.z, 1e-4))
	elif sky_ambient.is_valid():
		var sky := _rendered_sky_ambient()
		var scale := _environment.ambient_light_energy if _environment != null else 1.0
		ratio = Vector3(direct.x / maxf(sky.x * scale, 1e-4), direct.y / maxf(sky.y * scale, 1e-4), direct.z / maxf(sky.z * scale, 1e-4))
	if sun_to_ambient_override != Vector3.ZERO:
		ratio = sun_to_ambient_override
	_effect.sun_to_ambient = ratio


func _remember_source(mesh: MeshInstance3D) -> void:
	_script_sources[mesh] = mesh.mesh.get_rid()
	# MeshInstance3D refreshes its surface properties when set_mesh changes the base.
	# Recheck only after a notification, never by scanning every part on each draw.
	mesh.property_list_changed.connect(_sources_changed)
	mesh.tree_exiting.connect(_source_exited.bind(mesh))


func _sources_changed() -> void:
	_script_sources_dirty = true


func _source_exited(mesh: MeshInstance3D) -> void:
	# The registry bakes each mesh into its original part. A new parent
	# can be a moving hinge inside the same model, even with the same RID.
	_script_sources[mesh] = RID()
	_script_sources_dirty = true


func _forget_sources() -> void:
	for item: Variant in _script_sources:
		if is_instance_valid(item):
			item.property_list_changed.disconnect(_sources_changed)
			item.tree_exiting.disconnect(_source_exited.bind(item))
	_script_sources.clear()
	_script_sources_dirty = false


## The registry's fixed triangles cannot follow a new mesh. Return the native
## shadow before submitting an obsolete snapshot, even after initial takeover.
func _validate_sources() -> bool:
	_script_sources_dirty = false
	for item: Variant in _script_sources:
		if not is_instance_valid(item) or item.mesh == null or item.mesh.get_rid() != _script_sources[item] \
				or (item != _model and not _model.is_ancestor_of(item)):
			_fail("aircraft caster changed after binding")
			return false
	return true


## Only withdraw a mesh whose triangles entered the bound scene. Hubs and drives excluded
## by the rotor rule must keep their shadow maps. A replacement mesh needs a new binding.
## Refused while `yield_ownership` holds the aircraft in the shadow maps.
func _take_casting() -> bool:
	if _held or not is_instance_valid(_model):
		return false
	_owned.clear()
	if _engine_ownership:
		_take_static() # no cast setting is written: the engine chooses per instance and frame
		return true
	var sources: Array
	if _engine_scene != null:
		sources = _engine_scene.legacy_aircraft_sources()
		if sources.is_empty():
			_fail("aircraft marks changed before confirmation")
			return false
	else:
		if not _validate_sources():
			return false
		sources = _script_sources.keys()
	for item: Variant in sources:
		var mesh := item as MeshInstance3D
		if mesh.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_OFF:
			continue
		mesh.set_meta(PRIOR_CAST_META, int(mesh.cast_shadow))
		mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_owned.append(mesh)
	_take_static()
	return true


func _restore_casting() -> void:
	_restore_meshes(_owned)
	_owned.clear()
	_aircraft_streak = 0
	_aircraft_traced = false
	_restore_static()


## Restores each saved cast setting. Entries may have been freed: they are tested before any typed use.
static func _restore_meshes(meshes: Array) -> void:
	for item: Variant in meshes:
		if not is_instance_valid(item):
			continue
		var mesh := item as GeometryInstance3D # aircraft and static meshes, static MultiMesh batches
		if mesh != null and mesh.has_meta(PRIOR_CAST_META):
			mesh.cast_shadow = int(mesh.get_meta(PRIOR_CAST_META)) as GeometryInstance3D.ShadowCastingSetting
			mesh.remove_meta(PRIOR_CAST_META)


## True while the ray-traced scene draws the sun shadow of the admitted static field objects (VQ-RT-S5): they are out
## of the shadow maps and their projected field cues are hidden.
func owns_static() -> bool:
	if _engine_ownership:
		return state == State.ACTIVE and _static_hidden_cues > 0
	return state == State.ACTIVE and (not _static_owned.is_empty() or not _batches_owned.is_empty())


## VQ-RT-S5: called by the field shadow policy (group WORLD_OWNER_GROUP) before it snapshots or restores cast
## settings of field casters: the static world goes back to the shadow maps and its cues show, so the policy records
## the real settings. Nested calls are counted. The aircraft is not affected.
func yield_world_casters() -> void:
	_world_held += 1
	_restore_static()


## Ends one `yield_world_casters`. While the controller is ACTIVE the static world is taken again at once, from the
## settings the policy left, so no frame is drawn between the two calls.
func resume_world_casters() -> void:
	_world_held = maxi(_world_held - 1, 0)
	if _world_held == 0 and state == State.ACTIVE:
		_take_static()


## Whether the whole field is traced beside the projected cues (`trace_whole_field`): only with the engine's shadow
## ownership, which keeps every caster in the shadow maps until it is traced and needs no cast setting switched.
func _whole_field() -> bool:
	return trace_whole_field and world_casters and _engine_ownership


## Chunks traced only while the projected field cues are off: their objects' cues cannot be hidden without hiding
## something that is not traced (static_casters.gd, EXCLUSIVE). Read from what the field policy has actually applied
## (drawn now), not from the requested technique, so a paused tree or a missed hand-over cannot get ahead of it.
func _exclusive_wanted() -> bool:
	var policy: Object = _static_policy.get_ref() if _static_policy != null else null
	return policy != null and policy.has_method(&"projected_cues_shown") and not bool(policy.call(&"projected_cues_shown"))


## Main thread, once per submitted frame: whether this frame traces the exclusive chunks. If that changed without the
## field policy's hand-over, the take in force is renewed so the owned set matches what the frame traces, even when
## the previous take owned nothing.
func _reconcile_static() -> bool:
	var exclusive := _exclusive_wanted()
	if _engine_scene != null:
		_engine_scene.whole_field = _whole_field()
	if _static_active and exclusive != _static_exclusive_taken and _world_held == 0 and not _engine_ownership:
		_restore_static()
		_take_static()
	return exclusive


## The admitted static nodes leave the shadow maps, each remembering its setting (Off included, so the restore is
## exact), and the cues of their projector sources are hidden. Refused while the field policy holds them.
func _take_static() -> void:
	if _world_held > 0 or (_static_nodes.is_empty() and _static_batches.is_empty()) or _static_active:
		return
	_static_active = true
	var exclusive := _exclusive_wanted()
	_static_exclusive_taken = exclusive
	if _engine_ownership:
		return # lane patch 0011: nothing is switched; cues follow the engine's answers (_poll_traced)
	for entry: Dictionary in _static_nodes:
		var mesh := (entry.node as WeakRef).get_ref() as MeshInstance3D
		if mesh == null or not mesh.is_inside_tree() or (bool(entry.exclusive) and not exclusive) \
				or bool(entry.get("traced_only", false)):
			continue
		if mesh.has_meta(PRIOR_CAST_META):
			continue # never overwrite a setting another owner saved
		mesh.set_meta(PRIOR_CAST_META, int(mesh.cast_shadow))
		mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_static_owned.append(mesh)
	# VQ-RT-E4 stage 2: batches by the same rule. None has a projected cue of its own to hide (static_casters.gd).
	for entry: Dictionary in _static_batches:
		var batch := (entry.node as WeakRef).get_ref() as MultiMeshInstance3D
		if batch == null or not batch.is_inside_tree() or (bool(entry.exclusive) and not exclusive) \
				or bool(entry.get("traced_only", false)) or batch.has_meta(PRIOR_CAST_META):
			continue
		batch.set_meta(PRIOR_CAST_META, int(batch.cast_shadow))
		batch.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_batches_owned.append(batch)
	var manager: Node = world_root.get_node_or_null(FIELD_SHADOWS) if is_instance_valid(world_root) else null
	if manager != null and manager.has_method(&"suppress_sources") and not _static_owned.is_empty():
		var sources: Array = []
		for reference: WeakRef in _static_sources:
			if reference.get_ref() != null:
				sources.append(reference.get_ref())
		_static_hidden_cues = int(manager.call(&"suppress_sources", sources))
		_static_manager = weakref(manager)


func _restore_static() -> void:
	_restore_meshes(_static_owned)
	_static_owned.clear()
	_restore_meshes(_batches_owned)
	_batches_owned.clear()
	_static_active = false
	var manager: Object = _static_manager.get_ref() if _static_manager != null else null
	if manager != null:
		manager.call(&"suppress_sources", [])
	_static_manager = null
	_static_hidden_cues = 0
	_reset_cue_confirmation()


func _reset_cue_confirmation() -> void:
	for source_state: Dictionary in _source_states:
		source_state.streak = 0
		source_state.hidden = false
	_source_burst_left = SOURCE_BURST_FRAMES


## Lane patch 0011: an engine_error only means its instances keep their shadow-map shadow; recorded and warned once.
func _note_engine_error(status: Dictionary) -> void:
	var error := str(status.get("engine_error", ""))
	if error.is_empty():
		return
	_engine_error_checks += 1
	if _engine_error_seen.is_empty():
		_engine_error_seen = error
		push_warning("Ray tracing: the engine reported '%s'; the affected casters keep their shadow-map shadow." % error)


## Patch 0006 counts TLAS inputs before the build. On failure that count can remain
## positive even when the renderer traces nothing. An error string can be absent
## or left over from one bad mesh, so use the completed scene's status instead.
func _ownership_health(status: Dictionary) -> bool:
	_note_engine_error(status)
	if status.get("engine_scene", false) != true:
		return _restart_engine_scene("engine scene was disabled")
	if player_full and status.get("engine_shadow_ownership") != true:
		return _restart_engine_scene("engine shadow ownership was disabled")
	var empty := int(status.get("tlas_instances", 0)) <= 0
	var inactive: bool = status.get("enabled") == false and status.get("active") == false \
		and status.get("traced_instances") == 0
	var hidden := int(status.get("skipped_hidden", 0))
	if (empty or inactive) and int(status.get("pending_builds", 0)) == 0 \
			and (hidden == 0 or hidden < int(status.get("instances", 0))) \
			and _engine_scene.live and not _engine_scene.counts().values().all(func(count: int) -> bool: return count == 0):
		_lost_tlas_checks += 1
		if _lost_tlas_checks >= 2:
			return _restart_engine_scene("engine TLAS stayed empty" if empty else "engine TLAS stayed inactive")
	else:
		_lost_tlas_checks = 0
	return true


## Lane patch 0011: disables and re-enables the engine scene once (its marks are applied again with the next traced
## frame, after a new confirmation); a second request ends ray tracing with `why`.
func _restart_engine_scene(why: String) -> bool:
	if _scene_restarts >= 1:
		_fail(why)
		return false
	_scene_restarts += 1
	_restore_casting() # no cast setting in this mode: the cue verdicts reset and the static cues show
	_stop_tracing()
	_engine(EngineScene.OWNERSHIP, [false])
	_disable_engine_scene()
	_enable_engine_scene()
	_engine(EngineScene.OWNERSHIP, [true])
	_engine_scene.set_aircraft(_model)
	state = State.READY
	reason = "engine scene restarted: " + why
	_confirmed_from = -1
	return false


## Retake the largest visible casters after the first marks and when the slow check finds changed parts.
func _take_aircraft_sample(visibility_only := false) -> void:
	var visible: Array = _engine_scene.aircraft_sample(TRACED_SAMPLE)
	# Blurring a small propeller must not bring back the projected cue over a traced airframe.
	if visibility_only and visible == _aircraft_sample.map(func(ref: WeakRef) -> Object: return ref.get_ref()):
		return
	_sample_generation = _engine_scene.sample_generation
	_aircraft_sample.clear()
	_shell_sample.clear()
	_aircraft_cursor = 0
	_aircraft_streak = 0
	_aircraft_traced = false
	for node: MeshInstance3D in visible:
		_aircraft_sample.append(weakref(node))
	_shell_sample = _engine_scene.shell_sample(TRACED_SAMPLE)


## Lane patch 0011, main thread while ACTIVE: at most one aircraft query and one static-source query per frame (each
## waits for the render thread). TRACED_CONFIRM consecutive traced answers hide the cue; one untraced answer shows it.
## With a flight shell the probes are the largest separate meshes and the largest silhouettes; only the form drawn
## now is asked about (the other is hidden and cannot be traced), and with nothing to ask the cue shows.
func _poll_traced() -> void:
	var probes := _aircraft_sample.size() + _shell_sample.size()
	if probes > 0:
		var shell_draws: bool = not _shell_sample.is_empty() and _engine_scene.shell_active()
		if shell_draws != _probing_shell:
			# The other form's traced answers say nothing about this form's coverage.
			_probing_shell = shell_draws
			_aircraft_streak = 0
		var asked := false
		var traced := false
		for _attempt in probes:
			var index := _aircraft_cursor % probes
			_aircraft_cursor = (_aircraft_cursor + 1) % probes
			if index < _aircraft_sample.size():
				var node := (_aircraft_sample[index] as WeakRef).get_ref() as GeometryInstance3D
				if shell_draws and _engine_scene.shell_covers(node):
					continue
				traced = _is_traced(node)
			else:
				var silhouette := _shell_sample[index - _aircraft_sample.size()]
				if not shell_draws or not _engine_scene.shell_marked(silhouette):
					continue
				_traced_queries += 1
				traced = _engine(EngineScene.IS_TRACED, [silhouette]) == true
			asked = true
			break
		_aircraft_streak = _aircraft_streak + 1 if asked and traced else 0
		_aircraft_traced = _aircraft_streak >= maxi(TRACED_CONFIRM, probes)
	if _source_states.is_empty() or not _static_active or _world_held > 0:
		return
	if _exclusive_wanted():
		# No projected field cues are drawn. Discard prior confirmation
		# once so a policy switch without a hand-over also starts fresh.
		if _source_burst_left != SOURCE_BURST_FRAMES:
			_reset_cue_confirmation()
			_apply_cue_suppression()
		return
	var queries := 1
	if _source_burst_left > 0:
		_source_burst_left -= 1
		if _source_states.any(func(entry: Dictionary) -> bool: return not bool(entry.hidden)):
			# Distinct sources only: a streak counts frames in which the engine traced a source, so a source is asked
			# at most once per frame.
			queries = mini(SOURCE_BURST_QUERIES, _source_states.size())
	var changed := false
	for _query in queries:
		changed = _poll_source() or changed
	if changed:
		_apply_cue_suppression()


## Capture support: true once every projected field cue has been handed over (hidden because its casters are traced)
## or the confirmation burst has ended, so a capture shows the steady state, not a traced shadow beside its cue.
func cues_settled() -> bool:
	if not _engine_ownership or _source_states.is_empty() or not _static_active or _world_held > 0 or _source_burst_left == 0 or _exclusive_wanted():
		return true
	return _source_states.all(func(entry: Dictionary) -> bool: return bool(entry.hidden))


## One confirmation question for the next cue source in turn. True when its hidden state changed.
func _poll_source() -> bool:
	var source_state := _source_states[_source_cursor % _source_states.size()]
	_source_cursor = (_source_cursor + 1) % _source_states.size()
	var nodes: Array = source_state.nodes
	if nodes.is_empty():
		return false
	var node := (nodes[int(source_state.cursor) % nodes.size()] as WeakRef).get_ref() as GeometryInstance3D
	source_state.cursor = (int(source_state.cursor) + 1) % nodes.size()
	var was_hidden := bool(source_state.hidden)
	if _is_traced(node):
		source_state.streak = int(source_state.streak) + 1
		source_state.hidden = int(source_state.streak) >= maxi(TRACED_CONFIRM, nodes.size())
	else:
		source_state.streak = 0
		source_state.hidden = false
	return bool(source_state.hidden) != was_hidden


func _is_traced(node: GeometryInstance3D) -> bool:
	if node == null or not node.is_inside_tree():
		return false
	_traced_queries += 1
	return _engine(EngineScene.IS_TRACED, [node.get_instance()]) == true


## Lane patch 0011: hides the projected cues of the sources the engine traces now and shows the others.
func _apply_cue_suppression() -> void:
	var manager: Node = world_root.get_node_or_null(FIELD_SHADOWS) if is_instance_valid(world_root) else null
	if manager == null or not manager.has_method(&"suppress_sources"):
		return
	var sources: Array = []
	for source_state: Dictionary in _source_states:
		var source: Object = (source_state.source as WeakRef).get_ref()
		if bool(source_state.hidden) and source != null:
			sources.append(source)
	_static_hidden_cues = int(manager.call(&"suppress_sources", sources))
	_static_manager = weakref(manager)


## Lane patch 0011, at enable: a cast setting an earlier owner saved and did not restore goes back now, so nothing
## stays Off while the engine decides (aircraft meshes, static nodes, batches).
func _restore_stale_priors() -> void:
	var nodes: Array = []
	if is_instance_valid(_model):
		nodes.append_array(_model.find_children("*", "GeometryInstance3D", true, false))
	for entry: Dictionary in _static_nodes + _static_batches:
		var node: Object = (entry.node as WeakRef).get_ref()
		if node != null:
			nodes.append(node)
	_restore_meshes(nodes)


func _describe_ownership() -> Dictionary:
	if not _engine_ownership:
		return {"enabled": false}
	var sample: Array = []
	for reference: WeakRef in _aircraft_sample:
		var node := reference.get_ref() as Node
		sample.append(str(node.name) if node != null else "<freed>")
	var hidden := 0
	for source_state: Dictionary in _source_states:
		hidden += 1 if bool(source_state.hidden) else 0
	return {"enabled": _engine_scene != null and _engine_scene.enabled,
		"aircraft_traced": _aircraft_traced, "streak": _aircraft_streak, "sample": sample,
		"shell_sample": _shell_sample.size(),
		"queries": _traced_queries, "sources": _source_states.size(), "hidden_sources": hidden,
		"remarks": _engine_scene.remarks if _engine_scene != null else 0, "engine_error": _engine_error_seen,
		"error_checks": _engine_error_checks, "restarts": _scene_restarts}


func _on_static_visibility_changed() -> void:
	if _static_dirty.is_empty():
		_static_dirty = "visibility_changed"


func _on_static_tree_exiting() -> void:
	if _static_dirty.is_empty():
		_static_dirty = "left_tree"


## VQ-RT-S9, flight load (whole field only): rigid proxies for the windsocks whose cue this scene traces and for every
## flag, marked like traced-only static nodes. A windsock's proxies join its cue source, so the soft cue hides only
## once its support, basket and sock proxies are all traced; they are marked only while the projected cues are shown
## (`auto_only`: under the Native technique the sock casts natively). A flag's proxies are always traced (no flag
## casts natively or has a cue).
func _build_motion_proxies() -> void:
	_free_motion_proxies()
	if not _whole_field() or not is_instance_valid(world_root):
		return
	var traced_socks: Array = []
	for state_entry: Dictionary in _source_states:
		var source: Node = (state_entry.source as WeakRef).get_ref()
		if MotionProxies.is_windsock(source):
			traced_socks.append(source)
	_motion_proxies = MotionProxies.new()
	if audit_gates and _engine_has(MotionProxies.PLAN_CLOTH):
		_motion_proxies.audit = _engine
	elif native_flag and _engine_has(MotionProxies.PLAN_CLOTH):
		_motion_proxies.native_flag = _engine
	if _motion_proxies.build(world_root, self, traced_socks) == 0:
		_free_motion_proxies()
		return
	for record: Dictionary in _motion_proxies.windsocks:
		var root: Node = (record.root as WeakRef).get_ref()
		for state_entry: Dictionary in _source_states:
			if (state_entry.source as WeakRef).get_ref() == root:
				for piece: MeshInstance3D in record.pieces:
					(state_entry.nodes as Array).append(weakref(piece))
		for piece: MeshInstance3D in record.pieces:
			_static_nodes.append({"node": weakref(piece), "exclusive": false, "traced_only": true,
				"transform": piece.global_transform, "whole_field": true, "auto_only": true, "moving": true,
				"people_cue": false, "proxy": true})
	for record: Dictionary in _motion_proxies.flags:
		for piece: MeshInstance3D in record.pieces:
			_static_nodes.append({"node": weakref(piece), "exclusive": false, "traced_only": true,
				"transform": piece.global_transform, "whole_field": false, "moving": true, "people_cue": false,
				"proxy": true})


func _free_motion_proxies() -> void:
	if _motion_proxies != null:
		_motion_proxies.free_all()
	_motion_proxies = null


## Main thread, before every frame. The traced chunks are a snapshot of flight load: if an admitted node was hidden,
## left the tree, was freed or moved, or the spheres stopped fitting, the whole static world is dropped for the rest
## of the flight. Signals raise the flag at once; transforms are compared once per second (no per-frame walk).
func _check_static_world() -> void:
	if _static_nodes.is_empty() and _static_batches.is_empty():
		return
	if _static_dirty.is_empty() and _registry != null and bool(_registry.get("static_fit_failed")):
		_static_dirty = "sphere_fit"
	var now := Time.get_ticks_msec()
	if _static_dirty.is_empty() and now >= _static_check_due_ms:
		_static_check_due_ms = now + STATIC_CHECK_MS
		_static_dirty = _static_change()
		if _batch_dirty.is_empty():
			_batch_dirty = _batch_change()
	if not _batch_dirty.is_empty():
		_drop_batches(_batch_dirty) # VQ-RT-E4 stage 2: the batches only; the static meshes stay
	if not _static_dirty.is_empty():
		_drop_static(_static_dirty)


## Whether an admitted node left the tree, was freed, hidden or moved since flight load ("" when none did).
func _static_change() -> String:
	for entry: Dictionary in _static_nodes:
		var node := (entry.node as WeakRef).get_ref() as MeshInstance3D
		if node == null or not node.is_inside_tree():
			return "left_tree"
		if bool(entry.get("moving", false)):
			continue # VQ-RT-S9: the windsock's basket and the motion proxies move by design; the engine follows them
		if not node.is_visible_in_tree():
			return "hidden"
		if not node.global_transform.is_equal_approx(entry.transform):
			return "moved"
	return ""


## VQ-RT-E4 stage 2: whether an admitted batch left the tree, was freed, hidden or moved, or its MultiMesh, mesh or
## item counts changed since flight load ("" when none did).
func _batch_change() -> String:
	for entry: Dictionary in _static_batches:
		var batch := (entry.node as WeakRef).get_ref() as MultiMeshInstance3D
		if batch == null or not batch.is_inside_tree():
			return "left_tree"
		if not batch.is_visible_in_tree():
			return "hidden"
		if not batch.global_transform.is_equal_approx(entry.transform):
			return "moved"
		var multimesh := batch.multimesh
		if multimesh == null or multimesh != (entry.multimesh as WeakRef).get_ref() \
				or multimesh.mesh != (entry.mesh as WeakRef).get_ref():
			return "multimesh_replaced"
		if multimesh.instance_count != int(entry.instance_count) or multimesh.visible_instance_count != int(entry.visible_count):
			return "items_changed"
	return ""


## VQ-RT-E4 stage 2, from the engine status: hands every batch back when the engine dropped items or skipped a batch.
func _check_batches(status: Dictionary) -> void:
	if _static_batches.is_empty():
		return
	var dropped := int(status.get("multimesh_items_dropped", 0))
	var skipped := int(status.get("skipped_multimesh", 0))
	if dropped > 0:
		_drop_batches("engine dropped %d MultiMesh items" % dropped)
	elif skipped > 0:
		_drop_batches("engine skipped %d MultiMesh batches" % skipped)


func _on_batch_visibility_changed() -> void:
	if _batch_dirty.is_empty():
		_batch_dirty = "visibility_changed"


func _on_batch_tree_exiting() -> void:
	if _batch_dirty.is_empty():
		_batch_dirty = "left_tree"


## VQ-RT-E4 stage 2: the batches take no further part in this flight. Their marks go and their casts are restored in
## the same call, before the next frame is drawn; the static meshes keep their state. `why` is reported by describe().
func _drop_batches(why: String = "") -> void:
	if _engine_scene != null:
		_engine_scene.unmark_batches()
	_drop_people_cues()
	_restore_meshes(_batches_owned)
	_batches_owned.clear()
	for entry: Dictionary in _static_batches:
		var batch := (entry.node as WeakRef).get_ref() as MultiMeshInstance3D
		if batch == null:
			continue
		if batch.visibility_changed.is_connected(_on_batch_visibility_changed):
			batch.visibility_changed.disconnect(_on_batch_visibility_changed)
		if batch.tree_exiting.is_connected(_on_batch_tree_exiting):
			batch.tree_exiting.disconnect(_on_batch_tree_exiting)
	_static_batches.clear()
	_batch_dirty = ""
	if not why.is_empty() and _batches_dropped.is_empty():
		_batches_dropped = why
	if _static_nodes.is_empty() and is_in_group(WORLD_OWNER_GROUP):
		remove_from_group(WORLD_OWNER_GROUP)


## Whole field: without the batches the people of a cue cell are no longer traced, so its cue shows again for good
## and its meshes go back to the old exclusive rule (traced only while the cues are off).
func _drop_people_cues() -> void:
	var dropped := false
	for index in range(_source_states.size() - 1, -1, -1):
		if bool(_source_states[index].get("people", false)):
			_source_states.remove_at(index)
			dropped = true
	if not dropped:
		return
	_source_cursor = 0
	for entry: Dictionary in _static_nodes:
		if bool(entry.get("people_cue", false)):
			entry.whole_field = false
	_apply_cue_suppression()
	if _engine_scene != null:
		_engine_scene.invalidate_gates()


## The static world takes no further part in this flight: casts and cues are restored, the signals disconnected and
## the registry stops including its chunks and spheres. `why` is reported by describe(); retire and fail pass none.
func _drop_static(why: String = "") -> void:
	_drop_batches(why)
	if _engine_scene != null:
		_engine_scene.unmark_static()
	_restore_static()
	for entry: Dictionary in _static_nodes:
		var node := (entry.node as WeakRef).get_ref() as MeshInstance3D
		if node == null:
			continue
		if node.visibility_changed.is_connected(_on_static_visibility_changed):
			node.visibility_changed.disconnect(_on_static_visibility_changed)
		if node.tree_exiting.is_connected(_on_static_tree_exiting):
			node.tree_exiting.disconnect(_on_static_tree_exiting)
	_static_nodes.clear()
	_static_sources.clear()
	_source_states.clear()
	if not why.is_empty() and _static_dropped.is_empty():
		_static_dropped = why
	if _registry != null:
		_registry.drop_static(_static_dropped)
	if is_in_group(WORLD_OWNER_GROUP):
		remove_from_group(WORLD_OWNER_GROUP)


func _describe_static(status: Dictionary = {}) -> Dictionary:
	if not world_casters:
		return {"requested": false}
	var plan := _static_plan
	var static_spheres: Array = []
	for sphere: Vector4 in plan.get("spheres_all" if _exclusive_wanted() else "spheres_shared", []):
		static_spheres.append([snappedf(sphere.x, 0.01), snappedf(sphere.y, 0.01), snappedf(sphere.z, 0.01),
			snappedf(sphere.w, 0.01)])
	var exclusive_nodes := 0
	var whole_nodes := 0
	for entry: Dictionary in _static_nodes:
		exclusive_nodes += 1 if bool(entry.exclusive) else 0
		whole_nodes += 1 if bool(entry.exclusive) and bool(entry.get("whole_field", false)) else 0
	var whole_batches := 0
	var people_cues := 0
	var people_cues_hidden := 0
	for entry: Dictionary in _static_batches:
		whole_batches += 1 if bool(entry.get("whole_field", false)) else 0
	for source_state: Dictionary in _source_states:
		if bool(source_state.get("people", false)):
			people_cues += 1
			people_cues_hidden += 1 if bool(source_state.hidden) else 0
	return {"requested": true, "admitted_nodes": _static_nodes.size(), "fixture_nodes": _fixture_casters, "exclusive_nodes": exclusive_nodes,
		"whole_field": {"requested": trace_whole_field, "live": _whole_field(), "nodes": whole_nodes,
			"batches": whole_batches, "people_cues": people_cues, "people_cues_hidden": people_cues_hidden,
			"people_cues_kept": int((plan.get("whole_field", {}) as Dictionary).get("people_cues_kept", 0))},
		"exclusive_live": _exclusive_wanted(), "owned": _static_owned.size(), "owns_static": owns_static(),
		"hidden_cues": _static_hidden_cues, "held": _world_held, "chunks": (plan.get("chunks", []) as Array).size(),
		"triangles": int(plan.get("triangles", 0)), "collect_ms": snappedf(_static_collect_ms, 0.1),
		"refused": StaticCasters.summarize_refused(plan.get("refused", [])), "spheres": static_spheres,
		"dropped": _static_dropped, "error": _static_bind_error, "multimesh": _describe_batches(status)}


## VQ-RT-E4 stage 2: the admitted batches (at flight load and now), their items, owned count, refusals and the
## engine's MultiMesh status.
func _describe_batches(status: Dictionary) -> Dictionary:
	var batches: Dictionary = _static_plan.get("multimesh", {})
	if batches.is_empty():
		var why := "script scene" if _engine_scene == null else "engine has no MultiMesh status (patch 0008)"
		return {"requested": false, "reason": why}
	var listed: Array = []
	for entry: Dictionary in batches.batches:
		if listed.size() < 8:
			listed.append("%s: %d items, %d triangles, %s" % [str(entry.path), int(entry.items), int(entry.triangles),
				"exclusive" if entry.exclusive else "shared"])
	var engine_status := {}
	for key: String in EngineScene.MULTIMESH_STATUS_KEYS:
		if status.has(key):
			engine_status[key] = status[key]
	return {"requested": true, "admitted": (batches.batches as Array).size(), "live": _static_batches.size(),
		"items": int(batches.items), "instances": int(batches.instances), "triangles": int(batches.triangles),
		"owned": _batches_owned.size(), "batches": listed, "refused": StaticCasters.summarize_refused(batches.refused),
		"dropped": _batches_dropped, "engine": engine_status}


func _fail(why: String) -> void:
	_forget_sources()
	_end_engine_scene()
	_restore_casting()
	_drop_static()
	_stop_tracing()
	_unwatch_lamps()
	_release_claim()
	state = State.FAILED
	reason = why
