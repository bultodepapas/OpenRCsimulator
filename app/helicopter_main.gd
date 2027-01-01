# HELI-16/25: playable rotorcraft route, reusing the production world, camera and menus.
extends Node3D
var external_controller_selection: bool = false
const Session = preload("res://sim/helicopter_flight_session.gd")
const NativeFallback = preload("res://app_state/native_fallback.gd")
const Catalog = preload("res://app_state/aircraft_catalog.gd")
const AirplaneBuilder = preload("res://render/airplane.gd")
const SkinQuality = preload("res://render/skin_quality.gd")
const Builder = preload("res://aircraft/hx700_model.gd")
const SurfaceWash = preload("res://render/rotor/surface_wash.gd")
const FieldDetail = preload("res://render/field_detail_preferences.gd")
const RotorVisual = preload("res://render/rotor/heli_rotor_visual.gd")
const NightLights = preload("res://render/rotor/heli_night_lights.gd")
const CrashPresentation = preload("res://render/rotor/heli_crash_presentation.gd")
const RotorIncident = preload("res://economy/rotor_incident.gd")
const AccidentReport = preload("res://ui/accident_report.gd")
const Electronics = preload("res://physics/rotorcraft/electronics.gd")
const MainRotor = preload("res://physics/rotorcraft/main_rotor.gd")
const Math3D = preload("res://physics/math3d.gd")
const World = preload("res://render/world/world.gd")
const FieldLoader = preload("res://data/field_loader.gd")
const Landscapes = preload("res://landscapes/catalog.gd")
const Frames = preload("res://render/frames.gd")
const PilotCamera = preload("res://render/pilot_camera.gd")
const CameraRig = preload("res://render/camera/camera_rig.gd")
const CameraSettings = preload("res://render/camera/camera_settings.gd")
const Magnifier = preload("res://render/camera/magnifier.gd")
const CameraCollision = preload("res://render/camera/camera_collision.gd")
const Terrain = preload("res://physics/ground_terrain.gd")
const LakeSurface = preload("res://physics/lake_surface.gd")
const Recorder = preload("res://sim/rotorcraft_recorder.gd")
const Lighting = preload("res://render/time_of_day_lighting.gd")
const LightingConfig = preload("res://environment/time_of_day_config.gd")
const Preferences = preload("res://app_state/preferences.gd")
const ControllerActions = preload("res://input/controller_actions.gd")
const Prompts = preload("res://ui/controller_prompts.gd")
const HelicopterAudio = preload("res://audio/helicopter_audio.gd")
const SmokeSystem = preload("res://render/smoke/smoke_system.gd")
const LensStack = preload("res://render/lens/lens_stack.gd")
const LensSettings = preload("res://render/lens/lens_settings.gd")
const HeliDonor = preload("res://workshop/creator/clearview/heli_donor.gd")
const RayTracingSession = preload("res://render/ray_tracing/flight_session.gd")
const PeopleWatch = preload("res://render/field_people_watch.gd")
signal pause_requested
## UI-31 (UI-30 PS-7): R uses the shell's restart transaction, like the airplane route.
signal restart_requested
signal overlay_settings_changed(settings: Dictionary)
var livery: String=""
var aircraft_id: String="xcell-60-research"
var field_path: String=FieldLoader.DEFAULT_PATH
var landscape_id: String=Landscapes.DEFAULT_ID
var field: Dictionary={}
var weather_config: Dictionary={}
var lighting_config: Dictionary={}
var night_options: Dictionary=Preferences.NIGHT_DEFAULTS.duplicate(true)
var start_choice: String="ground"
var interactive_start: bool=false
var latency_marker_enabled: bool=false
## CAM-17: the player's camera settings from Home; empty on direct routes (--view keeps its meaning).
var camera_preferences: Dictionary={}
var overlays_enabled: bool=false
var overlay_settings: Dictionary={}
var startup_error: String=""
## Import closeout: {source: admitted ClearView helicopter InspectedSource, name}. When set, that model's
## appearance flies on this route's X-Cell .60 donor physics instead of the HX-700 visual. Empty keeps the route.
var creator_visual: Dictionary={}
## The Workshop trial identity Pause shows ({display_context}); empty outside a Workshop trial.
var workshop_trial: Dictionary={}
var _creator_label: String=""
var _note: String=""
var _note_until := 0.0
var firework_choice := ""
var firework_skin := ""
var _fireworks: RefCounted
var _firework_ceiling := INF
var _toy_switch_on := {}
var _focused := true
var session: Node
var recorder: RefCounted
var _camera: Camera3D
var _rig: RefCounted
var _magnifier: Magnifier # CAM-18
var _camera_obstacles: Dictionary={} # CAM-09: the scenery the cameras keep clear of
## LENS-01 (docs/plans/lens-screen-effects.md): impact blood, lens rain and grime. Null when disabled.
var _lens: LensStack
var _lens_args: Dictionary={}
var _lens_crash_seen := false
var _airplane: Dictionary={}
var _rotors: Node3D
var _night_kit: Node3D
var _crash_presentation: Node3D
var crash_effects_enabled := true
var accident_reports_enabled := true
var accident_archive_path := RotorIncident.DEFAULT_ARCHIVE
var _accident_report: AccidentReport
var _last_accident: Dictionary={}
var _accident_presented := false
var _archive_task := -1
var _archive_job: Dictionary={}
var _archive_saved := true
var _aftermath_paused: bool=false
var _lighting_snapshot: Dictionary={}
var _environment: Environment
var _sun: DirectionalLight3D
## VQ-RT: this flight's optional ray tracing (render/ray_tracing/flight_session.gd, shared by every vehicle family).
var _ray_tracing := RayTracingSession.new()
var _field_node: Node3D
var _grass: Node3D
var _people_watch: RefCounted=PeopleWatch.new()
var _field_world_lighting: bool=false
var _overlays: RefCounted
var _hud_layer: CanvasLayer
var _hud: Label
var _help_profile: Dictionary
var _help_device: String
var _help_locale: String
var _help_generation := -1
var _help_text: String
var _capture: bool=false
var _rotor_state: Dictionary={}
var _rotor_state_previous: Dictionary={}
var _collective_telemetry_valid: bool=false
var _collective_telemetry_stick: float=0.0
var _collective_telemetry_mode: String=""
var _rotor_phase_previous := PackedFloat64Array([0.0, 0.0])
var _rotor_phase_current := PackedFloat64Array([0.0, 0.0])
var _rotor_omega_previous := PackedFloat64Array([0.0, 0.0])
var _rotor_phase_tick := -1
var _rotor_phase_rebase_pending := true
var _rotor_envelope_flags: Dictionary={
 "within_identified_advance_ratio": false,
 "within_small_flap_angle_range": false,
}
var _injected_user_args: Variant=null
var _standalone_ambience := true
var _soundscape_audio: Node

## HX-700 is a visual surrogate for the X-Cell reference. No verified engine
## outlet or show mount has been authored; rotor RPM cannot establish combustion.
## Keep the shared capability boundary explicit without guessing a physical exit.
func smoke_capabilities() -> Dictionary:
 return SmokeSystem.capabilities({}, "HX-700/X-Cell engine and outlet pairing is not established.")

var startup_checkpoint := Callable()
var startup_complete := false
signal startup_finished

func _ready() -> void:
 await _prepare_flight()
 startup_complete=true
 startup_finished.emit()

func _prepare_flight() -> void:
 var args: Dictionary=_user_args()
 var soundscape_enabled := str(args.get("soundscape","on")) != "off"
 var use_soundscape := soundscape_enabled and not args.has("trace") and not args.has("capture")
 _standalone_ambience = soundscape_enabled and not use_soundscape
 var requested_backend: String=str(args.get("physics-backend","native"))
 if requested_backend not in ["native","gdscript_reference"]:
  _refuse("--physics-backend must be native or gdscript_reference"); return
 landscape_id=str(args.get("landscape",landscape_id))
 if not Landscapes.has(landscape_id): _refuse("Unknown landscape: "+landscape_id); return
 if field_path==FieldLoader.DEFAULT_PATH: field_path=Landscapes.entry(landscape_id).field_path
 field_path=str(args.get("field",field_path))
 var loaded: Dictionary=FieldLoader.load_from(field_path)
 if not loaded.ok: _refuse("; ".join(loaded.errors)); return
 field=loaded.field
 var checked: Dictionary=LightingConfig.validate(LightingConfig.defaults() if lighting_config.is_empty() else lighting_config)
 if not checked.ok: _refuse("; ".join(checked.errors)); return
 lighting_config=checked.config
 var night_result: Dictionary=Preferences.validate_night_options(night_options) if interactive_start \
  else Preferences.night_options_from_args(args)
 if not night_result.get("ok",false): _refuse("; ".join(night_result.errors)); return
 night_options=night_result.options.duplicate(true)
 if str(args.get("heli-lights","auto")) not in NightLights.MODES: _refuse("--heli-lights must be auto, all, nav or off"); return
 var snapshot: Dictionary=Lighting.snapshot(lighting_config) if lighting_config.mode!="legacy" else {}
 _lighting_snapshot=snapshot
 var build_field := func() -> void:
  _field_node=_build_landscape_field(snapshot)
  if _field_node!=null: add_child(_field_node)
 var world: Dictionary
 if startup_checkpoint.is_valid():
  world=await World.build_staged(self,field,_build_field_staged.bind(snapshot),{},snapshot,night_options,startup_checkpoint)
  if world.get("cancelled",false): return
 else:
  world=World.build(self,field,build_field,{},snapshot,night_options)
 _environment=world.environment
 _sun=world.get("sun") as DirectionalLight3D
 if not is_instance_valid(_field_node): _refuse("Landscape field could not be built."); return
 var lake_error: String=str(_field_node.get_meta("lake_error",""))
 if not lake_error.is_empty(): _refuse("Lake configuration refused: "+lake_error); return
 if startup_checkpoint.is_valid() and not await startup_checkpoint.call("Preparing aircraft"): return
 livery=str(args.get("livery",livery))
 if not creator_visual.is_empty() and (aircraft_id!=HeliDonor.DONOR_ID or not HeliDonor.is_helicopter(creator_visual.get("source"))):
  _refuse(HeliDonor.UNAVAILABLE); return
 if creator_visual.is_empty():
  SkinQuality.record_installation(self)
  _airplane=AirplaneBuilder.build(aircraft_id,NAN,{},livery)
  if _airplane.is_empty(): _refuse("HX-700 visual import failed"); return
  add_child(_airplane.root)
  # SA-08: a Projected shadow selection also gives the helicopter its planar shadow; parked rotors cast, spinning ones stay out (SA-19).
  var shadow_cue: Script=preload("res://render/vehicle_shadow_cue.gd")
  shadow_cue.attach(self,_airplane.root,_lighting_snapshot,Callable(self,"_ground_height"),shadow_cue.helicopter_rotors(_airplane))
 _camera=PilotCamera.create(self,field.pilot)
 _rig=CameraRig.new(_camera,1.55)
 _rig.flyby.repeatable_obstacles=_camera_clearance # CAM-09 T11: read-only, stable per placement
 _bind_stock_fpv_mount()
 # Rotorcraft orientation needs more screen coverage than the shared 30-pixel airplane minimum (Backspace keeps it).
 _rig.default_pilot_zoom=.35
 _rig.pilot_zoom=_rig.default_pilot_zoom
 if not _rig.set_view(str(args.get("view","pilot"))) and args.get("view","")=="fpv":
  _refuse("The selected helicopter visual has no admitted FPV mount."); return
 _magnifier=Magnifier.new()
 add_child(_magnifier)
 if not camera_preferences.is_empty(): CameraSettings.apply_at_start(_rig,camera_preferences)
 session=Session.new()
 if not session.setup_stage_backend(requested_backend):
  _refuse("physics backend refused: "+session.stage_backend_error); return
 session.external_controller_selection=external_controller_selection
 session.physics_enabled=not args.has("trace") and not args.has("capture")
 var selected: Dictionary=Catalog.entry(aircraft_id)
 if not Catalog.is_rotorcraft(aircraft_id) or not Catalog.can_fly(aircraft_id): _refuse("This helicopter has no qualified playable configuration."); return
 if not session.setup(str(selected.data),aircraft_id) or not session.set_field(field): _refuse(session.start_error+session.surface_error); return
 var published_lake: Variant=_field_node.get_meta("lake_context",{})
 if not published_lake is Dictionary or not session.set_lake_context(published_lake):
  _refuse("Lake configuration refused: published terrain context is invalid."); return
 var obstacles: Dictionary=Landscapes.collision_world(landscape_id,field)
 if not obstacles.ok or not session.set_collision_world(obstacles.world):
  _refuse("Helicopter obstacle inventory refused: "+"; ".join(obstacles.errors)); return
 _camera_obstacles=obstacles.world
 # Existing technical captures/traces keep their explicit hover fixture unless a start is supplied.
 var requested_start: String=str(args.get("start","airborne" if args.has("trace") or args.has("capture") or args.has("alt") or not field.has("rotorcraft_pad") else start_choice))
 if not session.set_start_choice(requested_start): _refuse(session.start_error); return
 if args.has("alt") and session.start_choice=="ground": _refuse("Altitude applies only to the airborne helicopter start."); return
 if not weather_config.is_empty() and not session.setup_weather(weather_config): _refuse(session.weather_error); return
 if args.has("alt"): session.set_start_altitude(float(args.alt))
 add_child(session)
 recorder=Recorder.new(session.sim,session.trace_controls)
 session.resetting.connect(_on_session_resetting)
 session.sim.stepped.connect(_on_sim_stepped)
 if not session.reset(): _refuse(session.start_error); return
 print("physics backend: ",JSON.stringify(session.stage_backend_status()))
 var fallback_warning: String=NativeFallback.warning(session.stage_backend_status(),OS.get_name(),Engine.get_architecture_name(),
  OS.has_feature("template_release"))
 if not fallback_warning.is_empty() and not args.has("trace") and not args.has("capture"): push_warning(fallback_warning)
 if creator_visual.is_empty():
  Builder.align_main_rotor_radius(_airplane,session.aircraft.context.main_model.rotor_radius_m)
  Builder.align_tail_rotor_radius(_airplane,session.aircraft.context.tail_model.tail_rotor_radius_m)
 elif not _build_creator_visual(): return
 if crash_effects_enabled and str(args.get("crash-effects","on"))!="off":
  _crash_presentation=CrashPresentation.new()
  _crash_presentation.name="HelicopterCrashPresentation"
  add_child(_crash_presentation)
  if not _crash_presentation.configure(_airplane,session.aircraft.context):
   _refuse("Helicopter crash presentation could not prepare the source model."); return
  _crash_presentation.set_collision_world(obstacles.world)
  # SA-20: the wreck planes follow the celestial strength the vehicle cue uses (snapshot, or {} for flowing time).
  _crash_presentation.wreck.shadow_strength_provider=func() -> float: return World.Atmosphere.shadow_strength(_lighting_snapshot)
 # The HX-700 rotor adapter and night kit are authored on that mesh; a donor-flown model keeps its own parts.
 if creator_visual.is_empty():
  _rotors=RotorVisual.attach(_airplane,self)
  Magnifier.tag(_rotors) # CAM-18: rotor discs belong in the magnifier too
  _night_kit=NightLights.attach(_airplane)
  _night_kit.set_mode(str(args.get("heli-lights","auto")))
  if _crash_presentation!=null: _crash_presentation.set_night_kit(_night_kit)
 if accident_reports_enabled and str(args.get("accident-report","on"))!="off" and creator_visual.is_empty() \
  and workshop_trial.is_empty() and not args.has("scripted") and not args.has("trace") and not args.has("capture") and not args.has("replay"):
  _prepare_accident_report()
 if not args.has("trace"): _start_ray_tracing(args)
 _build_hud()
 _lens_args=args
 _start_lens()
 if use_soundscape:
  _soundscape_audio=HelicopterAudio.new()
  add_child(_soundscape_audio)
  _soundscape_audio.configure(self)
 if not firework_choice.is_empty() and creator_visual.is_empty():
  var display: RefCounted=load("res://render/toy_fireworks.gd").new()
  if display.setup(aircraft_id,firework_choice,_airplane.root,firework_skin):
   if _soundscape_audio!=null: display.soundscape=_soundscape_audio.soundscape
   display.environment=session.environment
   _fireworks=display
   _firework_ceiling=display.ceiling(session.environment)
 if session.physics_enabled and creator_visual.is_empty() and workshop_trial.is_empty() \
  and landscape_id==Landscapes.DEFAULT_ID and field_path==FieldLoader.DEFAULT_PATH \
  and RenderingServer.get_current_rendering_method()=="forward_plus":
  add_to_group(FieldDetail.GRASS_HOSTS)
  refresh_runway_grass()
 if _rig.view=="fpv" or _fireworks!=null: _present(0.0,1.0)
 print("HELICOPTER READY: ",session.aircraft.qualification)
 if args.has("trace"):
  _write_trace(args)
  return
 if args.has("capture"):
  _capture=true
  session.input_enabled=false
  var ticks: int=int(round(float(args.get("t",1.5))*Engine.physics_ticks_per_second))
  session.sim.inputs=PackedFloat64Array([float(args.get("roll",0)),float(args.get("pitch",0)),float(args.get("yaw",0)),float(args.get("throttle",session.commands.throttle))])
  for i: int in ticks:
   session.sim.step()
   if not session.is_flyable(): break
  if not session.is_flyable():
   printerr("helicopter capture stopped: ",session.pause_reason)
   get_tree().quit(1)
   return
  _present(0.0, 1.0)
  # VQ-RT: let a requested ray-traced scene bind and finish before the frame is saved; the status line follows main.gd.
  await _ray_tracing.settle()
  if _ray_tracing.active() or not _ray_tracing.admission.is_empty(): print("ray_tracing ",JSON.stringify(_ray_tracing.status()))
  await RenderingServer.frame_post_draw
  await RenderingServer.frame_post_draw
  var path: String=str(args.get("out","user://helicopter.png"))
  var error: Error=get_viewport().get_texture().get_image().save_png(path)
  print("HELICOPTER CAPTURE ",path," error=",error)
  get_tree().quit(error)


## Builds the imported model on the donor's rotor size and skids (HeliDonor). Refuses like any startup failure.
func _build_creator_visual() -> bool:
 var skid_depth: float=0.0
 var points: PackedFloat64Array=session.aircraft.skids.points_body_frd_m
 for index: int in range(2,points.size(),3): skid_depth=maxf(skid_depth,points[index])
 var built: Dictionary=HeliDonor.build(creator_visual.get("source"),float(session.aircraft.context.main_model.rotor_radius_m),skid_depth)
 if not built.ok: _refuse(str(built.diagnostics[0].message)); return false
 _airplane=built.value
 add_child(_airplane.root)
 HeliDonor.tag_shadow(_airplane.rotor_parts)
 var shadow_cue: Script=preload("res://render/vehicle_shadow_cue.gd")
 shadow_cue.attach(self,_airplane.root,_lighting_snapshot,Callable(self,"_ground_height"))
 var shown: String=str(creator_visual.get("name",""))
 var shown_scale: float=float(_airplane.creator_scale)
 _creator_label=tr(HeliDonor.LABEL)%shown if shown_scale==1.0 else tr(HeliDonor.LABEL_SCALED)%[shown,String.num(100.0*shown_scale,0)]
 return true


func _build_landscape_field(snapshot: Dictionary) -> Node3D:
 return Landscapes.build(landscape_id,field,snapshot,{},_standalone_ambience)


func _build_field_staged(snapshot: Dictionary) -> Dictionary:
 _field_node=await Landscapes.build_staged(landscape_id,field,snapshot,startup_checkpoint,{},_standalone_ambience)
 if _field_node==null: return {cancelled=true}
 var attach_started:=Time.get_ticks_usec()
 add_child(_field_node)
 return {cancelled=false,field_build_ms=float(_field_node.get_meta("field_build_ms",0.0))+(Time.get_ticks_usec()-attach_started)/1000.0}


func _refuse(reason: String) -> void:
 startup_error=reason
 printerr("Helicopter startup refused: ",reason)
 if session!=null and not session.is_inside_tree():
  session.free()
  session=null
 set_process(false)
 if not interactive_start: get_tree().quit(1)

func _build_hud() -> void:
 _hud_layer=CanvasLayer.new()
 add_child(_hud_layer)
 _hud=Label.new()
 _hud.position=Vector2(20,18)
 _hud.add_theme_font_size_override("font_size",17)
 _hud.add_theme_color_override("font_shadow_color",Color.BLACK)
 _hud.add_theme_constant_override("shadow_offset_x",1)
 _hud.add_theme_constant_override("shadow_offset_y",1)
 _hud_layer.add_child(_hud)

## CAM-09: share of a camera boom (render points) clear of the scenery's collision proxies.
func _camera_clearance(from: Vector3,to: Vector3) -> float:
 return CameraCollision.free_fraction(_camera_obstacles,from,to)

func _exit_tree() -> void:
 _finish_archive()
 _ray_tracing.retire() # VQ-RT-F4: a clean exit also closes the crash latch
 CameraRig.hold_cursor(false) # never leave the menus with a held cursor (CAM-29)

## VQ-RT: the helicopter's optional ray tracing, by the routes and defaults of fixed-wing flight (flight_session.gd).
## The rotor pivots are tagged so spinning blades stay out, as for the planar cue (SA-19).
func _start_ray_tracing(args: Dictionary) -> void:
 _ray_tracing.start({"host":self,"args":args,"interactive":interactive_start,"activity":"helicopter","vehicle":_airplane,
  "camera":_camera,"sun":_sun,"environment":_environment,"world_root":_field_node,
  "rotors":preload("res://render/vehicle_shadow_cue.gd").helicopter_rotors(_airplane),
  "sky_ambient":func() -> Vector3: return World.Atmosphere.sky_ambient_linear(_lighting_snapshot),"label":aircraft_id})

## CAM-17: Settings changed during a Home flight; the rig applies what changed.
func create_zoom_preview() -> RefCounted:
 return CameraSettings.ZoomPreview.new(_rig) if _rig != null and not camera_preferences.is_empty() else null


func apply_camera_preferences(config: Dictionary) -> void:
 if camera_preferences.is_empty() or _rig==null: return
 CameraSettings.apply_changes(_rig,camera_preferences,config)
 camera_preferences=CameraSettings.normalized(config)

func _process(dt: float) -> void:
 CameraRig.release_cursor_if_up()
 if not _capture: _present(minf(dt,.1))
 if _accident_report!=null:
  _accident_report.suspend(not session.holds.is_empty())
  if not _accident_presented and not session.crash.is_empty(): _show_accident()
 if _lens!=null and session!=null:
  if not _lens_crash_seen and not session.crash.is_empty(): _lens_crash()
  _lens.advance(dt,session.sim.time(),_aftermath_paused or not session.holds.is_empty())


func _prepare_accident_report() -> void:
 _accident_report=AccidentReport.new()
 add_child(_accident_report)
 _accident_report.restart_requested.connect(_request_restart)
 _accident_report.options_requested.connect(func() -> void: pause_requested.emit())
 _accident_report.archive_retry_requested.connect(_retry_archive)
 _last_accident=RotorIncident.load_last(accident_archive_path)
 if not _last_accident.is_empty(): _accident_report.show_archived(_last_accident)
 elif FileAccess.file_exists(accident_archive_path): _accident_report.show_archive_unavailable()


## The accepted terminal event is the only input. The wreck can be disabled.
func _show_accident() -> void:
 _accident_presented=true
 _accident_report.clear_report()
 var report:=RotorIncident.assess(aircraft_id,str(session.aircraft.input_identity.sha256),session.crash)
 if report.is_empty(): return
 _last_accident=report
 _accident_report.show_assessment(report,true,true)
 # No file I/O in the impact frame. Join this single write on reset or exit.
 _archive_job={report=report.duplicate(true),path=accident_archive_path,saved=false}
 _archive_task=WorkerThreadPool.add_task(Callable(get_script(),"_store_accident").bind(_archive_job),false,"helicopter accident archive")


static func _store_accident(job: Dictionary) -> void:
 job.saved=RotorIncident.store(job.report,job.path)==OK


func _finish_archive() -> void:
 if _archive_task<0: return
 WorkerThreadPool.wait_for_task_completion(_archive_task)
 _archive_task=-1
 _archive_saved=_archive_job.get("saved",false)
 _archive_job={}


func _retry_archive() -> void:
 _archive_saved=RotorIncident.store(_last_accident,accident_archive_path)==OK
 if _archive_saved: _accident_report.mark_archive_saved()


func accident_menu_active() -> bool:
 return _accident_report!=null and _accident_report.wants_controller_menu() and session.holds.is_empty()


## LENS-01: the helicopter session reports a crash as a reason and a point; the lens asks the installed obstacle
## inventory (read-only) what was hit there. A rotor disc is large, so the search radius is wider than the quad's.
func _start_lens() -> void:
 if _lens!=null:
  remove_child(_lens)
  _lens.queue_free()
  _lens=null
 var resolved: Dictionary=LensSettings.resolve(_lens_args,not _lens_args.has("trace") and not _lens_args.has("capture"))
 if not resolved.enabled or _camera==null or session==null: return
 _lens=LensStack.new()
 _lens.name="LensStack"
 add_child(_lens)
 var pilot: Dictionary=field.pilot
 var ok: bool=_lens.configure({"settings":resolved,"camera":_camera,"session":session,
  "view_provider":func() -> String: return _rig.shown_view() if _rig!=null else "pilot",
  "field":field,"hull":PackedFloat64Array([0.0,0.0,0.0]),
  "station":PackedFloat64Array([float(pilot.north),float(pilot.east),float(pilot.down)]),
  "eye_height":float(pilot.get("eye_height",1.7)),"mass_kg":float(session.sim.mass),"seed":hash(landscape_id)})
 if not ok:
  _lens.queue_free()
  _lens=null
  return
 _lens.person_struck.connect(func(player: bool) -> void:
  _lens.show_message(tr("The aircraft struck the pilot. Keep it in front of you and away from the flight line.") if player
   else tr("The aircraft struck a person. Never fly over or toward people.")))


## Settings changed during a paused flight: rebuild the lens from the new preference (presentation only).
func apply_lens_preferences() -> void:
 if _lens!=null or LensSettings.resolve(_lens_args,true).enabled: _start_lens()


func _lens_crash() -> void:
 _lens_crash_seen=true
 var point: Variant=session.crash.get("point_world_ned")
 if not point is PackedFloat64Array: return
 # The impact's normal speed grades the strike; a sliding contact's CG speed would overstate it.
 var speed: float=float(session.crash.get("normal_speed_mps",0.0))
 var body: Variant=session.crash.get("body",PackedFloat64Array())
 if speed<=0.0 and body is PackedFloat64Array and (body as PackedFloat64Array).size()>=6:
  speed=Vector3(body[3],body[4],body[5]).length()
 # Audit CR-AUD-30: the crash names what the airframe struck (scenery `obstacle_kind`; a ground crash has none). That
 # identity grades the lens strike; a spectator merely standing near a ground crash is not presented as hit.
 var struck: String=str(session.crash.get("obstacle_kind",""))
 _lens.strike_from_crash(point,speed,_camera_obstacles,"heli:%d" % int(session.crash.get("tick",0)),1.2,struck)

func refresh_runway_grass() -> void:
 if not FieldDetail.interactive_grass:
  if is_instance_valid(_grass): _grass.free()
  _grass=null
 elif not is_instance_valid(_grass) and is_instance_valid(_field_node):
  _grass=load("res://render/runway_grass.gd").install_rotor(_field_node,_camera,{})

func _present(dt: float, requested_fraction: float=-1.0) -> void:
 if session==null or session.sim.state.is_empty(): return
 _ensure_rotor_phase_current()
 var fraction: float=_presentation_fraction(requested_fraction)
 var s: PackedFloat64Array=session.sim.interpolated(fraction)
 var pos: Vector3=Frames.ned_to_render(s.slice(0,3))
 var body: Basis=Frames.quat_to_render(s.slice(6,10))
 _airplane.root.transform=Frames.root_transform(body,pos,_airplane.cg_model_m)
 if _fireworks!=null:
  if session.crash.is_empty():
   _fireworks.rack_state=s
   ControllerActions.poll_toy_switches(session.radio,_toy_switch_on,controller_action)
   _fireworks.present(session.sim.time(),_fireworks.ground,_camera_obstacles,session.sim.paused,_firework_ceiling)
  else:
   _fireworks.retire()
 var phase: PackedFloat64Array=_rotor_phase_at_fraction(fraction)
 var rotor_display: Dictionary=_rotor_state_at_fraction(fraction)
 if _rotors!=null: _rotors.update(rotor_display,phase[0],phase[1])
 elif _airplane.has("rotor_parts"): HeliDonor.show_rotors(_airplane.rotor_parts,float(rotor_display.get("omega_rad_s",0.0)),float(rotor_display.get("tail_omega_rad_s",0.0)))
 var wind: PackedFloat64Array=session.wind_at(session.sim.time())
 var wreck_active: bool=not session.crash.is_empty() and _crash_presentation!=null
 var presentation_paused: bool=_aftermath_paused or not session.holds.is_empty()
 if wreck_active:
  if not _crash_presentation.active:
   if _rig.view=="fpv": _rig.set_view("orbit")
   _rig.clear_fpv_mount()
   if _night_kit!=null: _night_kit.update_visual(NightLights.sun_elevation(_lighting_snapshot,World.Atmosphere.state),World.Exposure.last,rotor_display,phase[0],phase[1],false)
   var impact_body: PackedFloat64Array=session.crash.get("body",s)
   var impact_pose: Transform3D=Frames.root_transform(Frames.quat_to_render(impact_body.slice(6,10)),Frames.ned_to_render(impact_body.slice(0,3)),_airplane.cg_model_m)
   _ray_tracing.retire() # VQ-RT-S1: the wreck duplicates the airframe, which must cast into the shadow maps again
   _crash_presentation.start(session.crash,impact_pose,_airplane.cg_model_m,Frames.ned_to_render(wind))
  _crash_presentation.update(dt,presentation_paused)
  _airplane.root.visible=false
  if _rotors!=null: _rotors.visible=false
  if _night_kit!=null: _night_kit.visible=false
  pos=_crash_presentation.focus_position()
 # CAM-24: the chase settles its look-ahead from the state velocity (body FRD → render); a wreck focus has none.
 var velocity: Vector3=Vector3.INF if wreck_active else body*Frames.ned_to_render(s.slice(3,6))
 # CAM-14: the fly-by stands with the sun behind it (raw sun in fixed time, bounded direction in flowing time).
 _rig.light_direction=World.Atmosphere.sun_direction(_lighting_snapshot) if lighting_config.get("mode","legacy")!="legacy" else World.Atmosphere.shadow_direction()
 _rig.update(pos,Frames.root_transform(body,pos,_airplane.cg_model_m),body,dt,presentation_paused if wreck_active else session.sim.paused,_ground_height,velocity,
  _camera_clearance)
 if _magnifier!=null:
  _magnifier.mode=_rig.magnifier
  _magnifier.update(_camera,pos,1.55,_airplane.root,_rig.shown_view()=="pilot" and not wreck_active)
  _ray_tracing.hold_for_magnifier(_magnifier.shown) # VQ-RT-S3: the inset has no composite
 var wind_world := Frames.ned_to_render(wind)
 var wash := Vector4.ZERO
 if SurfaceWash.enabled() and session.crash.is_empty():
  wash=SurfaceWash.helicopter(pos,body,session.aircraft.context.main_model,rotor_display,_wash_height,velocity-wind_world)
 if session.physics_enabled: # captures and traces keep the exact rest poses
  _people_watch.update(_field_node,session.sim.time(),s,not session.crash.is_empty(),presentation_paused,dt)
 World.update(_environment,session.sim.time(),wind_world,pos,_camera,true,wash)
 if is_instance_valid(_grass):
  if session.crash.is_empty() and session.sim.fault_reason.is_empty():
   _grass.present_skids(pos,body,session.aircraft.skids)
  else:
   _grass.sleep()
 if _night_kit!=null and not wreck_active:
  _night_kit.update_visual(NightLights.sun_elevation(_lighting_snapshot,World.Atmosphere.state),World.Exposure.last,rotor_display,phase[0],phase[1],session.power.armed)
 if _hud_layer.visible: _update_hud(s,wreck_active)

func _presentation_fraction(requested_fraction: float=-1.0) -> float:
 if session.sim.paused: return 1.0
 return clampf(requested_fraction if requested_fraction>=0.0 else Engine.get_physics_interpolation_fraction(),0.0,1.0)

func _update_hud(s: PackedFloat64Array,wreck_active: bool) -> void:
 var speed: float=sqrt(s[3]*s[3]+s[4]*s[4]+s[5]*s[5])
 var text: String=tr("RC HELICOPTER · EXPERIMENTAL RESEARCH TRAINER")+"\n"+(tr("X-Cell reference physics · HX-700 visual") if _creator_label.is_empty() else _creator_label)+"\n"
 text+=tr("Altitude %.2f m  Speed %.2f m/s  Rotor %.0f / %.0f rpm")%[-s[2],speed,session.sim.aux[0],session.aircraft.context.drive_model.governor_target_main_rad_s*60.0/(2.0*PI)]+"\n"
 text+=_collective_hud_line()+"\n"
 if session.radio.connected:
  text+=_current_controller_help()+"\n"
 else:
  text+=tr("Arrows: cyclic · A/D: yaw · W/S: collective")+"\n"
  text+=tr("B: arm/disarm · H: hold/start · I: flight mode · G: trainer")+"\n"
 if _night_kit!=null:
  text+="L: "+tr("Night lights: "+_night_kit.active_mode)
  if _night_kit.mode=="auto": text+=" · "+tr("Night lights: auto")
  text+="\n"
 if not session.radio.connected: text+=tr("R: restart · P: pause/resume · C: camera · Esc: menu")+"\n"
 text+=tr("TRAINER") if session.trainer_enabled else tr("DIRECT CYCLIC")
 if session.sim.time()>=_note_until: _note=""
 text+="\n"+(tr(session.pause_reason) if not session.pause_reason.is_empty() else _note)
 if not session.crash.is_empty():
  text+="\n"+str(session.crash.component).replace("_"," ")+" · %.1f m/s · "%float(session.crash.normal_speed_mps)
  text+=tr("P: pause/resume wreck · R: restart") if wreck_active else "R · "+tr("Restart flight")
 elif session.power_phase()=="DISARMED":
  text+="\n"+tr("Center cyclic/yaw and set zero pitch before arming; release hold and wait for governed RPM.")
 # Cold start/coast are expected lifecycle states; their low-RPM model label is
 # retained in telemetry without presenting normal startup as a pilot fault.
 if session.power_phase()=="GOVERNED" and (not _rotor_envelope_flags.within_identified_advance_ratio or not _rotor_envelope_flags.within_small_flap_angle_range):
  text+="\n"+tr("Outside the identified main-rotor envelope.")
 if session.calibration!=null: text+="\n"+str(session.calibration.prompt())
 if recorder.recording: text+="\nRecording %.1f s · T: stop"%recorder.seconds()
 elif not recorder.note.is_empty(): text+="\n"+recorder.note
 _hud.text=text

func _wash_height(x: float,z: float) -> float:
 return SurfaceWash.surface_height(session.environment,x,z,session.sim.time())

func _ground_height(x: float,z: float) -> float:
 var height: float=session.environment.ground(-z,x)[0]
 var lake: Dictionary=session.environment.lake
 if not lake.is_empty() and LakeSurface.shore_distance_validated(lake,-z,x)>=0.0:
  height=maxf(height,-float(lake.water_level_down_m)+float(lake.wave_bounds.max_amplitude_m))
 return height

## HX-700 Carenado's tip is at model -Z 0.387 m, Y 0.155 m. The lens is
## 15 mm forward of the fixed shell, beneath the main rotor. This virtual
## installation belongs to the stock HX-700 visual paired with X-Cell physics.
func _bind_stock_fpv_mount() -> void:
 var root: Node3D=_airplane.get("root")
 if creator_visual.is_empty() and root!=null and root.get_meta("visual_revision","")=="hx-700-static-glb-hel25b":
  _rig.set_fpv_mount(Transform3D(Basis.IDENTITY,Vector3(0.0,0.155,-0.402)),90.0,0.015)
 else: _rig.clear_fpv_mount()


func _on_session_resetting() -> void:
 if _accident_report!=null:
  _finish_archive()
  _accident_presented=false
  _accident_report.clear_report()
  if not _last_accident.is_empty(): _accident_report.show_archived(_last_accident,_archive_saved)
 if _fireworks!=null:
  _fireworks.reset()
  _toy_switch_on.clear()
  _note=""
 _lens_crash_seen=false
 if _lens!=null: _lens.reset()
 if _night_kit!=null: _night_kit.set_mode("auto")
 World.flow_to(0.0)
 if recorder!=null and recorder.recording: recorder.stop()
 _rotor_phase_rebase_pending=true
 _collective_telemetry_valid=false
 _aftermath_paused=false
 if _crash_presentation!=null: _crash_presentation.reset()
 if _rig!=null:
  _bind_stock_fpv_mount()
  _rig.reset() # CAM-26: a restarted flight starts the chase settled, as on the airplane route
 if _airplane.get("root") is Node3D: _airplane.root.visible=true
 if _rotors!=null: _rotors.visible=true

func _on_sim_stepped(tick: int,t: float,body: PackedFloat64Array,_loads: PackedFloat64Array,inputs: PackedFloat64Array,_aux: PackedFloat64Array) -> void:
 if session==null or session.sim.continuous.size() not in [6,14] or body.size()!=13 or inputs.size()!=4:
  _collective_telemetry_valid=false
  return
 var omega: PackedFloat64Array=_rotor_shaft_speeds(session.sim.continuous)
 var rebase: bool=tick==0 or _rotor_phase_rebase_pending or tick!=_rotor_phase_tick+1
 var previous_telemetry: Dictionary=_rotor_state.duplicate()
 if rebase:
  _rotor_phase_previous=session.shaft_phase.duplicate()
  _rotor_phase_current=session.shaft_phase.duplicate()
  _rotor_omega_previous=omega
  _rotor_phase_tick=tick
  _rotor_phase_rebase_pending=false
 else:
  for index: int in 2:
   _rotor_phase_previous[index]=_rotor_phase_current[index]
   _rotor_phase_current[index]=session.shaft_phase[index]
  _rotor_omega_previous=omega
  _rotor_phase_tick=tick
 _cache_presentation_telemetry(body,session.sim.continuous,inputs,t)
 _rotor_state_previous=_rotor_state.duplicate() if rebase else previous_telemetry

func _ensure_rotor_phase_current() -> void:
 if session==null or session.sim.state.size()!=13 or session.sim.continuous.size() not in [6,14] or session.sim.inputs.size()!=4:
  _collective_telemetry_valid=false
  return
 if _rotor_phase_rebase_pending or _rotor_phase_tick!=session.sim.tick:
  _rotor_phase_previous=session.shaft_phase.duplicate()
  _rotor_phase_current=session.shaft_phase.duplicate()
  _rotor_omega_previous=_rotor_shaft_speeds(session.sim.continuous)
  _rotor_phase_tick=session.sim.tick
  _rotor_phase_rebase_pending=false
  _cache_presentation_telemetry(session.sim.state,session.sim.continuous,session.sim.inputs,session.sim.time())
  _rotor_state_previous=_rotor_state.duplicate()

func _rotor_state_at_fraction(fraction: float) -> Dictionary:
 var pose: Dictionary=_rotor_state.duplicate()
 var f: float=clampf(fraction,0.0,1.0)
 for key: String in pose:
  var current: float=float(pose[key])
  pose[key]=float(_rotor_state_previous.get(key,current))+(current-float(_rotor_state_previous.get(key,current)))*f
 return pose

func _rotor_phase_at_fraction(fraction: float) -> PackedFloat64Array:
 var f: float=clampf(fraction,0.0,1.0)
 return PackedFloat64Array([
  _rotor_phase_previous[0]+(_rotor_phase_current[0]-_rotor_phase_previous[0])*f,
  _rotor_phase_previous[1]+(_rotor_phase_current[1]-_rotor_phase_previous[1])*f,
 ])

func _rotor_shaft_speeds(continuous: PackedFloat64Array) -> PackedFloat64Array:
 var context: Dictionary=session.aircraft.context
 return PackedFloat64Array([
  continuous[0]*float(context.main_model.rotation_sense),
  continuous[0]*float(context.tail_model.tail_to_main_speed_ratio)*float(context.tail_model.rotation_sense),
 ])

func _cache_presentation_telemetry(body: PackedFloat64Array,continuous: PackedFloat64Array,inputs: PackedFloat64Array,t: float) -> void:
 var context: Dictionary=session.aircraft.context
 var state: PackedFloat64Array=body.duplicate()
 state.append_array(continuous.slice(0,6))
 var sticks: PackedFloat64Array=PackedFloat64Array([-inputs[1],inputs[0],inputs[2],2.0*inputs[3]-1.0])
 var controls: Dictionary=Electronics.fast_evaluate(context.electronics_model,state,sticks,session.flight_mode,session.trainer_enabled,session._trim)
 var collective: float=float(controls.get("collective_75_rad",NAN)) if controls.get("ok",false) else NAN
 _collective_telemetry_valid=is_finite(collective)
 _collective_telemetry_stick=inputs[3]
 _collective_telemetry_mode=session.flight_mode
 # Keep the existing visual fallback, while the HUD reports unavailable rather
 # than presenting that fallback as an accepted control output.
 if not _collective_telemetry_valid: collective=0.0
 _rotor_state={
  "omega_rad_s":continuous[0]*float(context.main_model.rotation_sense),
  "tail_omega_rad_s":continuous[0]*float(context.tail_model.tail_to_main_speed_ratio)*float(context.tail_model.rotation_sense),
  "a1":continuous[1],"b1":continuous[2],"collective":collective,"induced_mps":continuous[3],
 }
 _rotor_envelope_flags=main_rotor_envelope_flags(body,continuous,context,session.wind_at(t))

## Display the accepted endpoint and its sampled stick/mode, not interpolated
## rotor animation or a new, unsaturated collective-curve request.
func _collective_hud_line() -> String:
 if not _collective_telemetry_valid:
  return tr("Collective unavailable")+" · "+session.flight_mode+" · "+tr(session.power_phase())
 return tr("Collective %.1f deg (stick %.0f%%) · %s · %s")%[float(_rotor_state.collective)*180.0/PI,_collective_telemetry_stick*100.0,_collective_telemetry_mode,tr(session.power_phase())]

static func main_rotor_envelope_flags(body: PackedFloat64Array,continuous: PackedFloat64Array,context: Dictionary,wind_ned: PackedFloat64Array) -> Dictionary:
 var flags: Dictionary={
  "within_identified_advance_ratio":false,
  "within_small_flap_angle_range":false,
 }
 if body.size()!=13 or continuous.size() not in [6,14] or wind_ned.size()!=3 or not context.has("main_model"):
  return flags
 var q: PackedFloat64Array=PackedFloat64Array([body[6],body[7],body[8],body[9]])
 var norm_sq: float=q[0]*q[0]+q[1]*q[1]+q[2]*q[2]+q[3]*q[3]
 if not is_finite(norm_sq) or norm_sq<=1.0e-24:
  return flags
 var attitude: PackedFloat64Array=Math3D.q_normalized(q)
 var body_velocity: PackedFloat64Array=PackedFloat64Array([body[3],body[4],body[5]])
 var velocity_ned: PackedFloat64Array=Math3D.q_rotate(attitude,body_velocity)
 var air_velocity_body: PackedFloat64Array=Math3D.q_rotate(Math3D.q_conj(attitude),Math3D.sub(velocity_ned,wind_ned))
 var p: float=body[10]
 var q_rate: float=body[11]
 var r: float=body[12]
 var rotor: Dictionary=context.main_model
 var hub_air_x: float=air_velocity_body[0]+q_rate*float(rotor.hub_z_m)-r*float(rotor.hub_y_m)
 var hub_air_y: float=air_velocity_body[1]+r*float(rotor.hub_x_m)-p*float(rotor.hub_z_m)
 var omega: float=continuous[0]
 var radius: float=float(rotor.rotor_radius_m)
 if omega>0.0 and radius>0.0:
  var tip_speed: float=omega*radius
  if is_finite(tip_speed) and tip_speed>0.0:
   var mu_x: float=hub_air_x/tip_speed
   var mu_y: float=hub_air_y/tip_speed
   var crossflow: float=Math3D.sqrt_(hub_air_x*hub_air_x+hub_air_y*hub_air_y)
   flags.within_identified_advance_ratio=omega>=MainRotor.low_rpm_transition(rotor,crossflow)[1] and Math3D.sqrt_(mu_x*mu_x+mu_y*mu_y)<0.15
 flags.within_small_flap_angle_range=absf(continuous[1])<PI/18.0 and absf(continuous[2])<PI/18.0
 return flags

func set_overlays_visible(on: bool) -> void:
 if _hud_layer==null or _hud_layer.visible==on: return
 if on and session!=null and not session.sim.state.is_empty():
  _ensure_rotor_phase_current()
  _update_hud(session.sim.interpolated(_presentation_fraction()),not session.crash.is_empty() and _crash_presentation!=null)
 _hud_layer.visible=on

func controller_capabilities() -> Dictionary:
 var caps:=ControllerActions.HELICOPTER_CAPABILITIES.duplicate()
 if _fireworks!=null:
  caps.toy_bomb=firework_choice in ["both","bombs"]
  caps.toy_rocket=firework_choice in ["both","rockets"]
 return caps

func _release_firework(rocket: bool) -> void:
 if not _focused or session.sim.paused or not session.holds.is_empty() or session.calibration!=null \
   or not session.crash.is_empty() or not session.sim.fault_reason.is_empty(): return
 var s: PackedFloat64Array=session.sim.state
 var t: float=session.sim.time()
 var height: float=-s[2]-_fireworks.ground(s[1],-s[0],t)
 _note=_fireworks.release_from_rack(self,rocket,t,height,s,Frames.ned_to_render(session.wind_at(t)))
 _note_until=t+1.6

func _notification(what: int) -> void:
 if what==NOTIFICATION_APPLICATION_FOCUS_OUT: _focused=false
 if what==NOTIFICATION_APPLICATION_FOCUS_IN: _focused=true
 if what==NOTIFICATION_TRANSLATION_CHANGED:
  _help_generation=-1

## Only the help is static. The profile may be edited in place, even with the HUD hidden.
func _current_controller_help() -> String:
 var radio=session.radio
 var locale:=TranslationServer.get_locale()
 if _help_generation!=radio.connection_generation or _help_device!=radio.device_name \
   or _help_locale!=locale or _help_profile!=radio.profile:
  _help_text=controller_controls_text()
  _help_profile=radio.profile.duplicate(true)
  _help_generation=radio.connection_generation
  _help_device=radio.device_name
  _help_locale=locale
 return _help_text

## Show the saved bindings, including raw radio channels, instead of keyboard-only instructions.
func controller_controls_text() -> String:
 return controller_help(session.radio.profile, session.radio.prompt_info,controller_capabilities())

static func controller_help(profile: Dictionary, info: Dictionary, capabilities: Dictionary=ControllerActions.HELICOPTER_CAPABILITIES) -> String:
 var bindings: Dictionary=ControllerActions.effective_bindings(profile,capabilities)
 var family: String=str(profile.get("presentation",{}).get("glyph_family","auto"))
 var lines: PackedStringArray=[]
 for group: Array in [["helicopter_arm","helicopter_hold"],["helicopter_mode","helicopter_trainer"],["camera_cycle","throttle_cut"],["restart_flight","pause"]]:
  var parts: PackedStringArray=[]
  for action: String in group:
   var binding: Dictionary=bindings.get(action,{"type":"unbound"})
   var prompt: String=Prompts.prompt(binding,family,info,profile).text
   parts.append(prompt+": "+TranslationServer.translate(str(ControllerActions.action_definition(action).label)))
  lines.append(" · ".join(parts))
 lines.append_array(Prompts.firework_lines(profile,info,capabilities))
 return "\n".join(lines)

func controller_action(action: String) -> bool:
 if session==null: return false
 if _accident_report!=null and _accident_report.controller_action(action): return true
 if session.follows_switch(action): return true # D6-GP-10: the session reads its position; an edge must not toggle it too
 match action:
  "toy_bomb","toy_rocket":
   if not controller_capabilities().get(action,false): return false
   _release_firework(action=="toy_rocket")
  "lights_cycle": _cycle_night_lights()
  "helicopter_arm": session.toggle_motor_arm()
  "helicopter_hold": session.set_drive_hold(not session.zero_drive_hold)
  "helicopter_mode":
   if not session.sim.paused and session.holds.is_empty() and not session._controller_lost: session.request_flight_mode()
  "helicopter_trainer":
   if not session.sim.paused and session.holds.is_empty() and not session._controller_lost: session.trainer_enabled=not session.trainer_enabled
  "throttle_cut": session.set_controller_cut(true)
  "camera_cycle": _rig.cycle(1)
  "camera_previous": _rig.cycle(-1)
  "camera_pilot": _rig.set_view("pilot")
  "camera_chase": _rig.select_view("chase")
  "camera_orbit": _rig.set_view("orbit")
  "camera_zoom_in": _rig.zoom(1.0)
  "camera_zoom_out": _rig.zoom(-1.0)
  "camera_auto_zoom": _rig.toggle_auto_zoom()
  "view_reset": _rig.reset_view()
  "calibrate": session.start_calibration()
  "accept":
   if session.calibration!=null: session.advance_calibration()
   elif session.sim.paused: session.resume()
  "back","pause":
   if session.calibration!=null: session.cancel_calibration()
   else: pause_requested.emit()
  _: return false
 return true

func _key_action(action: String) -> void:
 if session!=null and session.follows_switch(action):
  _note=tr("This control follows the radio's switch.")
  _note_until=session.sim.time()+1.6
 else: controller_action(action)

func _unhandled_input(event: InputEvent) -> void:
 if event is InputEventMouseButton and event.pressed and event.button_index in [MOUSE_BUTTON_WHEEL_UP,MOUSE_BUTTON_WHEEL_DOWN]:
  # CAM-26: smooth wheels and trackpads send fractional notches, as on the airplane route.
  var notches: float=event.factor if event.factor>0.0 else 1.0
  _rig.zoom(notches if event.button_index==MOUSE_BUTTON_WHEEL_UP else -notches)
  get_viewport().set_input_as_handled()
 elif event is InputEventMouseButton and event.button_index==MOUSE_BUTTON_RIGHT:
  CameraRig.hold_cursor(event.pressed and _rig.shown_view()=="orbit") # CAM-29, as on the airplane route
 elif event is InputEventMouseMotion and event.button_mask&MOUSE_BUTTON_MASK_RIGHT:
  _rig.drag(event.relative)
  get_viewport().set_input_as_handled()
 elif event is InputEventKey and event.pressed and not event.echo:
  match event.physical_keycode:
   KEY_X,KEY_M:
    if _fireworks!=null and not event.is_command_or_control_pressed() and not event.alt_pressed and not event.shift_pressed:
     if controller_action("toy_rocket" if event.physical_keycode==KEY_M else "toy_bomb"):
      get_viewport().set_input_as_handled()
   KEY_R: _request_restart()
   KEY_P:
    if not session.crash.is_empty(): _aftermath_paused=not _aftermath_paused
    elif session.sim.paused: session.resume()
    else: session.sim.set_paused(true); session.pause_reason="paused"
   KEY_ESCAPE:
    session.cancel_calibration() # UI-31: Esc leaves a running wizard and shows Pause
    pause_requested.emit()
   KEY_C: _rig.cycle(-1 if event.shift_pressed else 1)
   KEY_1: _rig.set_view("pilot")
   KEY_2: _rig.select_view("chase") # again: 3D follow (CAM-09)
   KEY_3: _rig.set_view("fpv")
   KEY_4: _rig.set_view("flyby")
   KEY_5: _rig.set_view("orbit")
   KEY_6:
    if _fireworks!=null and event.get_modifiers_mask()==0 and _focused and not session.sim.paused \
     and session.holds.is_empty() and session.calibration==null and session.crash.is_empty() \
     and session.sim.fault_reason.is_empty() and _rig.toggle_firework(_fireworks,session.sim.time):
     get_viewport().set_input_as_handled()
   KEY_EQUAL: _rig.zoom(1)
   KEY_MINUS: _rig.zoom(-1)
   KEY_BACKSPACE: _rig.reset_view()
   KEY_Z: _rig.toggle_auto_zoom()
   KEY_G: _key_action("helicopter_trainer")
   KEY_H: _key_action("helicopter_hold")
   KEY_B: _key_action("helicopter_arm")
   KEY_I: _key_action("helicopter_mode")
   KEY_L: _cycle_night_lights()
   KEY_K: session.start_calibration()
   KEY_ENTER,KEY_KP_ENTER:
    if session.calibration!=null:
     session.advance_calibration()
     if session.calibration==null: pause_requested.emit() # UI-31: the result shows in Pause
   KEY_T:
    if recorder.recording: recorder.stop_in_background()
    elif not recorder.saving(): recorder.start(session.trace_meta(),true)

func _cycle_night_lights() -> void:
 if _night_kit!=null:
  _night_kit.cycle_mode()

func apply_lighting_config(_raw: Variant) -> Dictionary:
 return {ok=false,errors=["End the helicopter flight to select different lighting on Home."]}

func set_night_options(profile: String, campfire: bool, activation: String = "auto") -> bool:
 var checked: Dictionary=Preferences.validate_night_options({"field_lighting":profile,"field_activation":activation,"campfire":campfire})
 if not checked.get("ok",false): return false
 night_options=checked.options.duplicate(true)
 return World.set_night_options(profile,campfire,activation)

func _user_args() -> Dictionary:
 var args: Dictionary={}
 var source: PackedStringArray=OS.get_cmdline_user_args() if _injected_user_args==null else _injected_user_args
 for arg: String in source:
  var pair: PackedStringArray=arg.trim_prefix("--").split("=",true,1)
  args[pair[0]]=pair[1] if pair.size()==2 else "1"
 return args

func set_user_args(args: PackedStringArray) -> void:
 _injected_user_args=args.duplicate()

func _write_trace(args: Dictionary) -> void:
 session.input_enabled=false
 session.sim.process_mode=Node.PROCESS_MODE_DISABLED
 var duration: float=float(args.get("t",10.0))
 if not is_finite(duration) or duration<0.0: get_tree().quit(1); return
 var ticks: int=int(round(duration*Engine.physics_ticks_per_second))
 recorder.start(session.trace_meta())
 if not recorder.recording: get_tree().quit(1); return
 for i: int in ticks:
  session.sim.step()
  if not session.is_flyable() or not recorder.recording:
   printerr("helicopter trace stopped: ",session.pause_reason)
   recorder.recording=false
   get_tree().quit(1)
   return
 if recorder.trace.row_count()!=ticks+1: get_tree().quit(1); return
 var error: Error=recorder.stop(str(args.trace))
 if error==OK: print("helicopter trace backend: ",JSON.stringify(session.stage_backend_status()))
 get_tree().quit(error)

func _request_restart() -> void:
 if restart_requested.has_connections(): restart_requested.emit()
 else: session.reset() # standalone research scenes have no shell
