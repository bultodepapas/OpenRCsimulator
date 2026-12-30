# Stable presentation adapter. Authored manifests select builders and bind scene nodes.
# Physics remains scalar/float64; Godot transforms are used only at this rendering boundary.
extends RefCounted

const Catalog := preload("res://app_state/aircraft_catalog.gd")
const AircraftData := preload("res://physics/aircraft_data.gd")
const SurfaceContract := preload("res://physics/control_surfaces.gd")
const Controls := preload("res://aircraft/ugly_stik_controls.gd")
const UglyStik := preload("res://aircraft/ugly_stik_model.gd")
const HX700 := preload("res://aircraft/hx700_model.gd")
const AircraftCustomization := preload("res://render/aircraft_customization.gd")
const LightingSkins := preload("res://render/lighting/lighting_skins.gd")
const MegaStickCovering := preload("res://aircraft/mega_stick_covering.gd")
const TimberVisualLighting := preload("res://aircraft/timber_visual_lighting.gd")
const TimberVisualDetails := preload("res://aircraft/timber_visual_details.gd")
const SkinQuality := preload("res://render/skin_quality.gd")
const A10Visual := preload("res://aircraft/a10_visual.gd")
const ImpulsoLinkage := preload("res://aircraft/impulso_xl_linkage.gd")
const ImpulsoCrash := preload("res://aircraft/impulso_xl_crash.gd")
const ExtraElectricLinkage := preload("res://aircraft/extra_300_electric_linkage.gd")
const P51Linkage := preload("res://aircraft/p51d_linkage.gd")
const ExtraPremiumSections := preload("res://aircraft/extra_300_electric_crash.gd")
const AircraftDetail := preload("res://render/aircraft_detail.gd")
const AircraftFlightShell := preload("res://render/aircraft_flight_shell.gd")
const CustomSkin := preload("res://aircraft/custom_skin.gd")
const AirshipCatalog := preload("res://vehicles/airship/airship_catalog.gd")
const VehiclePaint := preload("res://render/vehicle_paint.gd")
const InputMemo := preload("res://render/presentation_input_memo.gd") # UI-39-S1
const AIRSHIP_VISUAL_PATH := "res://vehicles/airship/airship_visual.gd"

const STIK_ID := "jensen-das-ugly-stik-60"
const EXTRA_ID := "gp-extra-300s-60"
const AVANTI_ID := "sebart-avanti-s-a200-p100rx" # catalog ID; the jet is an imported V2 scene, built through its visual family
const P51_ID := "p51d-mustang-120"
const TIMBER_ID := "turbo-lumber-evolution"
const CORSAIR_ID := "f4u-corsair-250" # F4U-09: imported V2 scene with a sampled retraction rig
const X8_ID := "moonrunner-x99" # X8-09: imported V2 scene with two elevon roles, no gear
const STIK_GLOW_55AX_ID := "stik-glow-55ax-2t"
const STIK_GLOW_FS64V_ID := "stik-glow-fs64v-4t"
const STIK_GLOW_61FX_ID := "stik-glow-61fx-2t"
const X_CELL_ID := "xcell-60-research"

# Accepted builds populate this small render-only cache. Every new build revalidates dependencies.
static var _accepted_datums: Dictionary = {}

static func _mat(color: Color) -> StandardMaterial3D:
	return UglyStik.material(color)


## Returns an independently built, validated visual for a catalog physical configuration. `livery_id` selects one of
## the visual family's liveries (F4U-16); empty is the default paint.
static func build(id := STIK_ID, propeller_diameter_m := NAN, expected_presentation: Dictionary = {},
		livery_id := "", home_import := Callable()) -> Dictionary:
	# BL-19c: the experimental RC blimp is not a fixed-wing catalog entry. Its presentation-only route is explicit
	# and stays out of the airplane model registry; propeller diameter does not apply.
	if AirshipCatalog.is_stock_id(id):
		return _build_airship(expected_presentation, livery_id)
	var family: String = Catalog.visual_family(id)
	if family.is_empty():
		push_error("render/airplane.gd: unknown aircraft '%s'" % id)
		return {}
	# The static Home composition may display the helicopter, but it has no
	# airplane manifest, propeller, control hinges, or AircraftData v2 record.
	# Keep that visual route explicit and out of the airplane model registry.
	if Catalog.is_rotorcraft(id):
		var stock_paint := not livery_id.is_empty() and VehiclePaint.contains(id, livery_id)
		if id != X_CELL_ID or family != "hx-700" or not expected_presentation.is_empty() \
				or (not livery_id.is_empty() and not stock_paint and not CustomSkin.is_custom_id(livery_id)):
			push_error("render/airplane.gd: unsupported rotorcraft presentation '%s'" % id)
			return {}
		var helicopter: Dictionary = HX700.build(livery_id if stock_paint else "")
		if helicopter.is_empty() or not (helicopter.get("root") is Node3D):
			return {}
		if CustomSkin.is_custom_id(livery_id):
			helicopter.root.set_meta("asset_sha256", HX700.GLB_SHA256)
			var paint := CustomSkin.apply(id, livery_id, HX700.GLB_SHA256, helicopter.root)
			if not paint.get("ok", false):
				helicopter.root.free()
				push_warning("Custom helicopter paint: " + str(paint.get("errors", [])))
				return {}
			helicopter.custom_skin = {id = paint.id, label = paint.label, sha256 = paint.sha256}
		helicopter.aircraft_id = id
		helicopter.visual_family = family
		helicopter.root.set_meta("aircraft_id", id)
		return helicopter
	var registry: Script = load("res://aircraft/model_registry.gd")
	# UI-39-S1: the owners' checks run in full once per unchanged input set in this process.
	var resolved: Dictionary = InputMemo.model(family)
	if not resolved.get("ok", false):
		push_error("Aircraft model contract: " + str(resolved.get("errors", [])))
		return {}
	if not expected_presentation.is_empty():
		if expected_presentation.get("visual_family", "") != family or expected_presentation.get("model_manifest_sha256", "") != resolved.manifest_sha256:
			push_warning("Aircraft presentation changed after the Workshop trial was frozen.")
			return {}
	var manifest: Dictionary = resolved.manifest
	var builder: Script = load(str(manifest.builder.script))
	if builder == null or not builder.has_method("build"):
		push_error("Aircraft model builder has no build method: " + str(manifest.builder.script))
		return {}
	# F4U-16: a livery's GLB is verified before its scene loads. V1 manifests have no liveries.
	var custom_livery := CustomSkin.is_custom_id(livery_id)
	if custom_livery and not CustomSkin.supports(id):
		push_warning("Custom aircraft paint is unavailable for this aircraft.")
		return {}
	# Stock paints from data/vehicle_paints.json repaint the default asset (no livery GLB of their own).
	var paint_skin: String = livery_id if not custom_livery and not livery_id.is_empty() \
			and VehiclePaint.contains(family, livery_id) else ""
	var stock_livery: String = "" if custom_livery or not paint_skin.is_empty() else livery_id
	var livery: Dictionary = InputMemo.livery(str(resolved.manifest_sha256), manifest, stock_livery)
	if not livery.get("ok", false):
		push_error("Aircraft livery: " + str(livery.get("errors", [])))
		return {}
	# V1 builders keep their zero-argument ABI. V2 constructs imported scenes from checked bindings.
	var airplane := {}
	if manifest.version == 2 and home_import.is_valid():
		airplane = home_import.call(manifest, livery.livery)
	if airplane.is_empty():
		airplane = builder.call("build", manifest, stock_livery) if manifest.version == 2 else builder.call("build")
	var verified: Dictionary = registry.validate_derived(manifest, airplane)
	if not verified.get("ok", false):
		if airplane.get("root") is Node:
			airplane.root.free()
		push_error("Aircraft model bindings: " + str(verified.get("errors", [])))
		return {}
	var data_path: String = str(Catalog.entry(id).get("data", ""))
	var model: Dictionary = {}
	if not data_path.is_empty():
		var loaded: Dictionary = InputMemo.aircraft_data(data_path) # the propulsion record of AircraftData.load_file
		if not loaded.get("ok", false):
			airplane.root.free()
			push_error("Aircraft data for presentation: " + str(loaded.get("errors", [])))
			return {}
		model = loaded.model
	var glow: Dictionary = model.get("propulsion", {}).get("glow", {})
	airplane.aircraft_id = id
	airplane.visual_family = family
	if Catalog.variant_base(id) == "mega-stick":
		if not MegaStickCovering.bind(airplane, family, custom_livery):
			airplane.root.free()
			push_error("Mega Stick covering does not match the imported rig of " + family)
			return {}
		# Wings move vertically between variants. Register fuselage stripes to the engine.
		airplane.root.set_meta("paint_origin_m", Vector3(0, manifest.datum.model_y_thrust, 0))
	# Render-only part finishes (data/vehicle_paints.json, e.g. the Ugly Stik landing gear) on the validated model,
	# before lighting, customization and paint kits copy its materials.
	if family != TIMBER_ID and VehiclePaint.has_family(family):
		if not custom_livery:
			airplane.root.set_meta(VehiclePaint.LIVERY_META, stock_livery)
		var paint := VehiclePaint.apply(airplane.root, family, paint_skin)
		if not paint.ok:
			airplane.root.free()
			push_warning("Aircraft paint %s/%s: %s" % [family, paint_skin, paint.get("error", "invalid binding")])
			return {}
	airplane.model_manifest = manifest.duplicate(true)
	airplane.model_manifest_sha256 = resolved.manifest_sha256
	airplane._model_builder = builder
	airplane._finite_glow_visual = not glow.is_empty()
	# F4U-10: a gasoline shaft propeller is drawn at its physical diameter, as a finite glow propeller is, so the
	# visual disc and the prop-strike geometry agree (the P-51's visual and physical propellers are both 26 in).
	var shaft_diameter: float = float(model.get("propulsion", {}).get("diameter", NAN)) if model.get("propulsion", {}).has("shaft") else NAN
	if family in ["stik-electric-6s", "extra-300-electric", "impulso-xl", "guaro3d-twin-porter"] and model.get("propulsion", {}).get("kind") == "electric_prop":
		shaft_diameter = float(model.propulsion.get("diameter", NAN))
		if is_finite(propeller_diameter_m) and propeller_diameter_m > 0.0:
			shaft_diameter = propeller_diameter_m
	airplane._scaled_propeller_visual = not glow.is_empty() or is_finite(shaft_diameter)
	var overlay_family: bool = registry.OVERLAY_FAMILIES.has(family)
	var customization: Dictionary = InputMemo.customization(id, family, str(resolved.manifest_sha256), overlay_family)
	if customization.get("resolver_missing", false):
		airplane.root.free()
		push_warning(str(customization.errors[0]))
		return {}
	if not customization.get("ok", false):
		airplane.root.free()
		push_error("Aircraft customization bindings: " + str(customization.get("errors", [])))
		return {}
	airplane.customization_bindings = customization.bindings
	airplane.customization_slots_sha256 = str(customization.slots_sha256)
	if customization.bindings.has("lighting_layout"):
		airplane.root.set_meta("lighting_layout", customization.bindings.lighting_layout.duplicate(true))
	var lighting_skins := LightingSkins.project_bindings(airplane.root, customization.bindings)
	airplane.root.set_meta("lighting_skin_bindings", lighting_skins.bindings)
	airplane.root.set_meta("lighting_skin_warnings", lighting_skins.warnings)
	var propulsion: Dictionary = model.get("propulsion", {})
	airplane.physical_propulsion_id = str(propulsion.get("id", ""))
	# AircraftData's validated v2 contract defaults an omitted historical kind to glow_prop;
	# newer turbine/electric normalized branches retain their explicit kind.
	airplane.physical_propulsion_kind = str(propulsion.get("kind", "glow_prop")) if not propulsion.is_empty() else ""
	if airplane.get("has_propeller", true):
		bind_propeller_spin(airplane)
	if not glow.is_empty():
		var selected_diameter: float = float(propeller_diameter_m)
		if not is_finite(selected_diameter) or selected_diameter <= 0.0:
			selected_diameter = float(glow.get("propeller", {}).get("diameter_m", NAN))
		if not apply_propeller_diameter(airplane, selected_diameter):
			airplane.root.free()
			push_error("Aircraft visual has no valid propeller diameter binding.")
			return {}
	elif is_finite(shaft_diameter) and not apply_propeller_diameter(airplane, shaft_diameter):
		airplane.root.free()
		push_error("Aircraft visual has no valid propeller diameter binding.")
		return {}
	airplane.root.set_meta("aircraft_id", id)
	airplane.exhausts = airplane.root.get_meta("exhausts", [])
	# F4U-10: an imported scene carries no builder metadata; its compiled geometry may publish exhaust anchors instead.
	if airplane.exhausts.is_empty() and airplane.get("data", {}) is Dictionary:
		for anchor: Dictionary in airplane.get("data", {}).get("exhausts", []):
			airplane.exhausts.append({position = Vector3(anchor.position[0], anchor.position[1], anchor.position[2]),
				direction = Vector3(anchor.direction[0], anchor.direction[1], anchor.direction[2]),
				radius_m = float(anchor.radius_m), kind = str(anchor.kind), pump = bool(anchor.get("pump", false))})
	if family == A10Visual.FAMILY and not A10Visual.bind(airplane, SkinQuality.level()):
		airplane.root.free()
		push_error("A-10 paint, fans or crash sections do not match the imported model.")
		return {}
	if family == "impulso-xl" and (not ImpulsoLinkage.bind(airplane) or not ImpulsoCrash.bind(airplane)):
		airplane.root.free()
		push_error("Impulso XL linkage or crash sections do not match the imported model.")
		return {}
	if family == "extra-300-electric" and (not ExtraElectricLinkage.bind(airplane) or not ExtraPremiumSections.bind(airplane)):
		airplane.root.free()
		push_error("Extra 300 EP linkage or crash sections do not match the imported model.")
		return {}
	if family == TIMBER_ID:
		TimberVisualDetails.apply(airplane.root)
		if not paint_skin.is_empty() or not VehiclePaint.detail_enabled():
			var stock_paint := VehiclePaint.apply(airplane.root, family, paint_skin)
			if not stock_paint.ok:
				airplane.root.free()
				push_warning("Turbo Lumber paint: " + str(stock_paint.error))
				return {}
		_retain_surface_override_materials(airplane.root)
		TimberVisualLighting.apply(airplane.root)
	if custom_livery:
		var skin_spec := CustomSkin.kit(id)
		if manifest.asset.get("kind") == "procedural" or skin_spec.get("adapter", "") == "procedural_skin":
			var adapter := CustomSkin._adapter_for(family)
			if adapter == null:
				airplane.root.free()
				push_warning("Custom paint adapter is unavailable.")
				return {}
			var prepared: Dictionary = adapter.prepare(family, airplane.root)
			if family == TIMBER_ID: _retain_surface_override_materials(airplane.root)
			if not prepared.get("ok", false):
				airplane.root.free()
				push_warning("Custom paint mapping: " + str(prepared.get("errors", [])))
				return {}
		var skin_hash := CustomSkin.base_identity(id)
		airplane.root.set_meta("skin_base_sha256", skin_hash)
		var paint: Dictionary = CustomSkin.apply(id, livery_id, skin_hash, airplane.root)
		if family == TIMBER_ID: _retain_surface_override_materials(airplane.root)
		if not paint.get("ok", false):
			airplane.root.free()
			push_warning("Custom aircraft paint: " + str(paint.get("errors", [])))
			return {}
		airplane.custom_skin = {id = paint.id, label = paint.label, sha256 = paint.sha256}
	if manifest.asset.kind == "imported_glb":
		if airplane.root.is_in_group(MegaStickCovering.GROUP):
			# A speculative model can be freed before it ever enters the tree.
			_retain_surface_override_materials(airplane.root, &"_covering_override_materials")
		AircraftDetail.bind(airplane.root, family)
		if uses_flight_shell(family): _bind_flight_shell(airplane)
	_accepted_datums[id] = Vector2(float(manifest.datum.model_z_le), float(manifest.datum.model_y_thrust))
	return airplane


## Call once while loading a flight, after customization and lights own their
## materials: enclosed and flush parts leave the shadow passes and the airframe is batched
## for small views. Menus, inspection and previews skip this and pay nothing.
static func prepare_flight_view(airplane: Dictionary) -> void:
	var root := airplane.get("root") as Node3D
	if root == null: return
	AircraftDetail.conceal_flush_shadows(root)
	if AircraftFlightShell.of(root) == null: return
	AircraftDetail.conceal_enclosed_shadows(root)
	AircraftFlightShell.prepare(root)


## Stock preview can predict the shell without building a second model.
## Flight checks the actual binding, including custom moving parts.
static func uses_flight_shell(family: String) -> bool:
	return family == "extra-300-electric"


## AS-VF-OPT-02: batch the rigid airframe for small on-screen views. Every node
## the presentation can move stays a carrier; the rotor keeps its own meshes
## because the blur rig shows and hides the blades.
static func _bind_flight_shell(airplane: Dictionary) -> void:
	# Folds, mechanisms and retracts move nodes this list does not name.
	if not airplane.get("folds", {}).is_empty() or not airplane.get("mechanisms", {}).is_empty() \
			or not airplane.get("gear_retraction", {}).is_empty():
		return
	var moving: Array[Node3D] = []
	for hinge: Variant in airplane.get("hinges", {}).values():
		if hinge is Dictionary and hinge.get("node") is Node3D: moving.append(hinge.node)
	for pivot: Variant in airplane.get("gear", {}).values():
		if pivot is Node3D: moving.append(pivot)
	# The linkage script is part of the frozen model identity; read its binding here.
	var linkage: Variant = airplane.get(ExtraElectricLinkage.KEY, {})
	if linkage is Dictionary:
		for track: Variant in linkage.values():
			for target: Dictionary in track.targets:
				if is_instance_valid(target.node): moving.append(target.node)
	var excluded: Array[Node3D] = []
	var propeller := airplane.get("propeller") as Node3D
	if propeller != null: excluded.append(propeller)
	AircraftFlightShell.bind(airplane.root, moving, excluded)


## BL-19c: the blimp's builder dictionary (see AirshipPresentation.instance): root, aircraft_id, visual_family,
## livery_id (skin), model_manifest_sha256, customization_bindings, customization_slots_sha256, and the root metas
## the lighting rig reads. It has no airplane manifest, control hinges, gear or propeller: the airplane pose helpers
## below do not apply. Pose it through root.get_meta("airship_visual") (AirshipVisual.pose); the visual's lifetime
## is the root's. `livery_id` is a blimp skin id (empty = default); custom paint kits are not supported.
static func _build_airship(expected_presentation: Dictionary, livery_id: String) -> Dictionary:
	var skin: String = AirshipCatalog.DEFAULT_SKIN if livery_id.is_empty() else livery_id
	if not AirshipCatalog.contains(skin):
		push_warning("render/airplane.gd: unsupported blimp skin '%s'" % livery_id)
		return {}
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(AirshipCatalog.DATA_PATH))
	if not (parsed is Dictionary) or not (parsed.get("presentation") is Dictionary):
		push_error("render/airplane.gd: blimp data has no presentation bindings")
		return {}
	var visual: RefCounted = load(AIRSHIP_VISUAL_PATH).new()
	if not visual.build(parsed.presentation, skin):
		if visual.root is Node:
			visual.root.free()
		push_error("Blimp visual: " + str(visual.error))
		return {}
	var bound: Dictionary = visual.bind_presentation()
	if not bool(bound.get("ok", false)):
		visual.root.free()
		push_error("Blimp presentation bindings: " + str(bound.get("errors", [])))
		return {}
	var airship: Dictionary = visual.customization
	if not expected_presentation.is_empty() and (expected_presentation.get("visual_family", "") != airship.visual_family 			or expected_presentation.get("model_manifest_sha256", "") != airship.model_manifest_sha256):
		visual.root.free()
		push_warning("Aircraft presentation changed after the Workshop trial was frozen.")
		return {}
	visual.root.set_meta("airship_visual", visual)
	return airship


## MeshInstance3D releases its surface overrides before its rendering instance
## is freed. Keep the same resources on each mesh through that teardown, also
## when a wreck reparents the mesh. Paint stages may replace overrides, so add
## those without dropping prior ones until the mesh itself is released.
static func _retain_surface_override_materials(model: Node3D, key := &"_timber_override_materials") -> void:
	var nodes: Array[Node] = model.find_children("*", "MeshInstance3D", true, false)
	if model is MeshInstance3D: nodes.push_front(model)
	for node: Node in nodes:
		var mesh := node as MeshInstance3D
		if mesh.mesh == null: continue
		var retained: Array = mesh.get_meta(key, [])
		for surface in mesh.mesh.get_surface_count():
			var material := mesh.get_surface_override_material(surface)
			if material != null and not retained.has(material): retained.append(material)
		if not retained.is_empty(): mesh.set_meta(key, retained)


## F4U-16: the selectable liveries of an aircraft's visual family as [{id, label}], default first; empty when the family
## has one paint. A menu listing read from the generated manifest; build() verifies whichever livery is chosen.
static func livery_choices(id: String) -> Array:
	var choices := stock_livery_choices(id)
	if not Catalog.visual_family(id).is_empty():
		choices.append_array(CustomSkin.choices(id))
	return choices


## Launch validates only the requested paint. CustomSkin.apply still validates
## the archive against the actual built model before changing any materials.
static func has_livery(id: String, paint: String) -> bool:
	if CustomSkin.is_custom_id(paint):
		return not Catalog.visual_family(id).is_empty() and CustomSkin.available(id, paint)
	return stock_livery_choices(id).any(func(choice: Dictionary) -> bool: return choice.id == paint)


## Predicting a neighbor must never enumerate the user's skin archives.
static func stock_livery_choices(id: String) -> Array:
	var family: String = Catalog.visual_family(id)
	if family.is_empty(): return []
	var registry: Script = load("res://aircraft/model_registry.gd")
	var parsed: Variant = {} if Catalog.is_rotorcraft(id) else JSON.parse_string(FileAccess.get_file_as_string(("res://data/aircraft_model_overlays/" if registry.OVERLAY_FAMILIES.has(family) else "res://data/aircraft_models/") + family + ".json"))
	var choices := VehiclePaint.choices(id) if Catalog.is_rotorcraft(id) else []
	if parsed is Dictionary and parsed.get("liveries") is Array:
		for record: Variant in parsed.liveries:
			if record is Dictionary and record.get("id") is String and record.get("label") is String:
				var choice := {id = str(record.id), label = str(record.label)}
				# Static, generated thumbnails are tied to the exact delivered asset.
				# A changed/missing preview gracefully falls back to a named card.
				var thumbnail := "res://assets/ui/liveries/%s/%s-%s.png" % [family, record.id, record.get("sha256", "")]
				if ResourceLoader.exists(thumbnail): choice.thumbnail = thumbnail
				choices.append(choice)
	# Fixed-wing stock paints (data/vehicle_paints.json) follow the delivered liveries; the default stays first.
	var stock_paints: Array = [] if Catalog.is_rotorcraft(id) else VehiclePaint.choices(family).slice(1)
	if not stock_paints.is_empty():
		if choices.is_empty():
			var label := VehiclePaint.label(family, "") if Catalog.variant_base(id) == "mega-stick" else Catalog.short_name(id)
			choices.append({id = "", label = label})
		choices.append_array(stock_paints)
	if choices.is_empty() and CustomSkin.supports(id):
		choices.append({id = "", label = Catalog.short_name(id)})
	return choices


## F4U-16: `wanted` if it is one of the aircraft's other liveries, else "" (the default paint), so a stale or default
## choice builds, caches and preloads exactly as the default model.
static func resolve_livery(id: String, wanted: String) -> String:
	# Optimization review row 10 (D04): the default paint resolves to "" for every choice list, so skip enumerating
	# stock and custom skins. Build and launch still validate the model and skin they load.
	if wanted.is_empty():
		return ""
	return resolve_livery_choice(livery_choices(id), wanted)


## Resolve menu snapshots without rereading the manifest. Build still validates fresh assets.
static func resolve_livery_choice(choices: Array, wanted: String) -> String:
	for index in range(1, choices.size()):
		if choices[index].id == wanted: return wanted
	return ""


## Sets `propeller_spin_sign`: the drawn turn about the propeller's own +Z for a positive shaft speed. Every flight view
## multiplies its shaft angle by it. The flight law turns all propellers clockwise seen from behind, that is about the
## nose (-Z of the model), and the data contract refuses the other direction (Propulsion.loads). Builders disagree on
## which way the node's +Z points, so read it from the model: the engine type says nothing about it.
static func bind_propeller_spin(airplane: Dictionary) -> void:
	var axis: Vector3 = airplane.propeller.transform.basis.z
	var parent: Node = airplane.propeller.get_parent()
	while parent != null and parent != airplane.root:
		if parent is Node3D:
			axis = (parent as Node3D).transform.basis * axis
		parent = parent.get_parent()
	airplane.propeller_spin_sign = 1.0 if axis.z < 0.0 else -1.0


## Always scale from the authored diameter, so repeated setup/reload calls never compound scale.
static func apply_propeller_diameter(airplane: Dictionary, diameter_m: float) -> bool:
	if not airplane.get("_scaled_propeller_visual", false) or not is_finite(diameter_m) or diameter_m <= 0.0:
		return false
	var propeller: Node3D = airplane.get("propeller")
	var manifest: Dictionary = airplane.get("model_manifest", {})
	var base_diameter: float = float(manifest.get("bindings", {}).get("rotor", {}).get("authored_diameter_m", NAN))
	if propeller == null or not is_finite(base_diameter) or base_diameter <= 0.0:
		return false
	var ratio: float = diameter_m / base_diameter
	propeller.scale = Vector3(ratio, ratio, propeller.scale.z)
	airplane.propeller_diameter_m = diameter_m
	return true


## Called each rendered frame: accepted model data, with no disk reads on this path.
static func datum(id: String) -> Vector2:
	if _accepted_datums.has(id):
		return _accepted_datums[id]
	var family: String = Catalog.visual_family(id)
	if family.is_empty():
		return Vector2.ZERO
	var registry: Script = load("res://aircraft/model_registry.gd")
	var resolved: Dictionary = registry.describe(family)
	if not resolved.get("ok", false):
		return Vector2.ZERO
	var declared: Dictionary = resolved.manifest.datum
	_accepted_datums[id] = Vector2(float(declared.model_z_le), float(declared.model_y_thrust))
	return _accepted_datums[id]


## Existing conventional commands keep their signs and physical throws.
static func apply_surfaces(airplane: Dictionary, rotations: Dictionary, refresh_linkages: bool = true) -> void:
	var manifest: Dictionary = airplane.model_manifest
	if str(manifest.builder.adapter) != "euler_hinges":
		var builder: Script = airplane._model_builder
		builder.call(str(manifest.surface_method), airplane, surface_degrees(rotations))
		if airplane.has(ExtraElectricLinkage.KEY):
			ExtraElectricLinkage.apply(airplane)
		if airplane.has(ImpulsoLinkage.KEY):
			ImpulsoLinkage.apply(airplane)
		return
	for surface_name: String in rotations:
		var r: Dictionary = rotations[surface_name]
		var binding: Dictionary = manifest.bindings.controls[surface_name]
		for hinge: Dictionary in binding.hinges:
			airplane.hinges[str(hinge.key)].rotation = Vector3(r.x, r.y, 0)
	if refresh_linkages and airplane.has("controls"):
		Controls.update(airplane.controls)
	if refresh_linkages: P51Linkage.apply(airplane)


## Only an unchanged, successful Stik solve may be held. Another presenter,
## a replacement linkage binding or a failed solve invalidates the result.
static func present_controls(airplane: Dictionary, rotations: Dictionary, throttle: float,
		held: bool, last: Array) -> void:
	if not held or not airplane.has("controls"):
		if not last.is_empty():
			last.clear()
		apply_controls(airplane, rotations, throttle)
		return
	var controls: Dictionary = airplane.controls
	var previous: Dictionary = controls.get("errors", {})
	if not last.is_empty() and last[0] == airplane.root and is_same(last[1], controls) \
			and is_same(last[2], previous) and last[3] == rotations and last[4] == throttle \
			and controls.ok and controls.failures.is_empty():
		return
	last.clear()
	apply_controls(airplane, rotations, throttle)
	if controls.get("ok", false) and controls.failures.is_empty() and not is_same(controls.errors, previous):
		last.assign([airplane.root, controls, controls.errors, rotations, throttle])


## One presented control pose. The legacy Stik throttle setter solves every linkage,
## so defer the preceding surface solve until the throttle hinge is also positioned.
## Independent surface/throttle callers retain their immediate-update behavior.
static func apply_controls(airplane: Dictionary, rotations: Dictionary, throttle: float) -> void:
	var controls: Dictionary = airplane.get("controls", {})
	var throttle_solves_linkages: bool = str(airplane.model_manifest.builder.adapter) == "euler_hinges" \
		and not airplane.get("_finite_glow_visual", false) and controls.get("ok", false) \
		and controls.get("mechanisms", {}).has("throttle")
	apply_surfaces(airplane, rotations, not throttle_solves_linkages)
	apply_throttle(airplane, throttle)


## Optional legacy throttle linkage. Finite glow visuals retain their existing shaft behavior.
static func apply_throttle(airplane: Dictionary, throttle: float) -> void:
	if airplane.has("controls") and not airplane.get("_finite_glow_visual", false):
		Controls.set_throttle(airplane.controls, throttle)


## The twin jet has no propeller. Its scale fan faces follow the presented spool state.
static func apply_turbine_fans(airplane: Dictionary, accepted_seconds: float, rpm: float) -> void:
	if airplane.has("a10_fans"):
		A10Visual.apply_fans(airplane, accepted_seconds, rpm)


## Render the session's accepted flap angle through the aircraft's existing visual pose.
static func apply_flaps(airplane: Dictionary, degrees: float) -> void:
	if not is_finite(degrees):
		return
	var builder: Script = airplane.get("_model_builder")
	if builder != null and builder.has_method("set_flaps"):
		builder.call("set_flaps", airplane, degrees)


## F4U-17: the aircraft's fold groups (folding wings), or none.
static func has_folds(airplane: Dictionary) -> bool:
	return not airplane.get("folds", {}).is_empty()


## Present a fold mechanism state per fold group (0 spread and locked, 1 folded); see imported_model.apply_folds.
static func apply_folds(airplane: Dictionary, fractions: Dictionary) -> void:
	var builder: Script = airplane.get("_model_builder")
	if has_folds(airplane) and builder != null and builder.has_method("apply_folds"):
		builder.call("apply_folds", airplane, fractions)


## F4U-21: whether the aircraft has an auxiliary mechanism by key (canopy, tailhook, cowl_flaps).
static func has_mechanism(airplane: Dictionary, key: String) -> bool:
	return airplane.get("mechanisms", {}).has(key)


## Present auxiliary mechanism states by key (0 closed or stowed, 1 open or lowered); see imported_model.apply_mechanisms.
static func apply_mechanisms(airplane: Dictionary, fractions: Dictionary) -> void:
	var builder: Script = airplane.get("_model_builder")
	if not airplane.get("mechanisms", {}).is_empty() and builder != null and builder.has_method("apply_mechanisms"):
		builder.call("apply_mechanisms", airplane, fractions)


## A mechanism state limited so its ground points stay above the ground (render x, z to y); see
## imported_model.ground_limited_fraction. Uses the root's current global placement.
static func ground_limited_fraction(airplane: Dictionary, key: String, fraction: float, ground: Callable) -> float:
	var builder: Script = airplane.get("_model_builder")
	if not has_mechanism(airplane, key) or builder == null or not builder.has_method("ground_limited_fraction"):
		return fraction
	return builder.call("ground_limited_fraction", airplane, key, fraction, (airplane.root as Node3D).global_transform, ground)


## The inverse of Commands.hinge_rotations(): trailing-edge deflections in degrees (up for ailerons/elevator,
## right for the rudder), as Commands.surface_deflections_deg() gives them.
static func surface_degrees(rotations: Dictionary) -> Dictionary:
	return SurfaceContract.from_hinge_rotations(rotations)


## Optional visual gear state from simulation; angles in radians around model axes. Each aircraft has its own wheels
## (Stik: left, right, nose; Extra, P-51 and Lumber: left, right, tail; Vantage Jet: none yet). Positive wheel rotation is
## around +X; positive steering is around +Y.
static func apply_gear(airplane: Dictionary, wheel_angles: Dictionary, steering_rad: float) -> void:
	var gear: Dictionary = airplane.get("gear", {})
	var bindings: Dictionary = airplane.model_manifest.bindings.gear.keys
	for role: String in ["left", "right", "nose", "tail"]:
		var key: String = str(bindings.get(role, ""))
		if not key.is_empty():
			gear[key].rotation.x = float(wheel_angles.get(role, 0.0))
	var steering_key: String = str(bindings.get("steering", ""))
	if not steering_key.is_empty():
		gear[steering_key].rotation.y = steering_rad


## Inspector-only access: restore false before returning to assembled views.
static func set_maintenance(airplane: Dictionary, visible: bool) -> void:
	if airplane.has("controls"): Controls.set_maintenance(airplane.controls, visible)
