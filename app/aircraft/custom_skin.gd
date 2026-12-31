# User-supplied paint only. The verified stock scene and its geometry remain authoritative.
extends RefCounted

const SkinQuality := preload("res://render/skin_quality.gd")
const Registry := preload("res://aircraft/model_registry.gd")
const ModelManifest := preload("res://aircraft/model_manifest.gd")
const Catalog := preload("res://app_state/aircraft_catalog.gd")
const KITS := "res://assets/skin-kit/models.json"
# Exact, reviewed asset pair: historical custom paint uses identical UVs/materials.
const MOONRUNNER_LEGACY_ASSET_SHA256 := "3e14a512fac3048e45cdeb46cbad7cc16f20fe41e5b6957b7df516c80a9b17ac"
const MOONRUNNER_DERIVATIVE_ASSET_SHA256 := "54d67d9bbfe4ce4abdc4bafa523c3bf812422d6336ba1d0f151a2970e087b0f0"
# TT-21 retained the distributed paint UVs and material groups. FW-RGB-17
# adds the orientation lighting group to the model metadata. Optimization review row 11 (X12) changes only
# how the details helper computes its result; the exact render-signature gate matches the previous output.
const TIMBER_LEGACY_PAINT_IDENTITY := "1cfbbec926b1589005a35769d957edcd3e67e7edfe690278aefd2b5f627540e6"
const TIMBER_LOD_PAINT_IDENTITY := "375f9373e4755aad93a9907e829ed267e340c16142584991de0fb22aa4e9eedd"
const TIMBER_LIGHTING_PAINT_IDENTITY := "53f22b761f7df22df02c0593226179d84d17c68e95e2c13913b3057d352dfbcc"
const TIMBER_SAMPLING_PAINT_IDENTITY := "1a04e53e9008d342725786220669196714a0e221d5bbe69b2e2ad056a0f31bec"
# The Blender fittings retain the positions, normals, indices and UVs
# of all 34 paint surfaces in the distributed six-view projection.
const TIMBER_CURRENT_PAINT_IDENTITY := "9a41173a7ab486c071d025ea28e5f7a3e9fbf1a7169fbe0a468cbbfe045a48e4"
# US-V20 keeps the same paint slots and atlas projection. The new scallops trim
# the wing and elevator edges within the existing atlas rows.
const STIK_LEGACY_PAINT_IDENTITY := "2ef3a67e9501f9f85c80f795303ac8cd49f3449563dfbc83e351e7e2dfc0d94b"
const STIK_CURRENT_PAINT_IDENTITY := "4ae49ebe087a331daa03f2ecd0e0fe9717dc5a5c15342de9a98bc39423a8d3b6"
# The electric kit shares those airframe UVs.
const ELECTRIC_STIK_TEMPLATE_IDENTITY := "1bbbc6972fb9c65b9308f04bdb57926fccd74403c002284584133c424fd0c30a"
const ELECTRIC_STIK_CURRENT_PAINT_IDENTITY := "646359ab5e371071ca01d7fce040be2bc1aa1ee2157ed67718a92dbc23ba2d36"
const EXTRA_LEGACY_PAINT_IDENTITY := "7140c5cd31758a880f955bb13016a300847aee448e24692d2dd1b0cea00478d6"
# 2026-11-18: the e300-07..13 cowl, gear and fitting details (from 273a7e4c0) add paint surfaces (canopy frame,
# cowl face and lips, which now carry the (y, z) UVs the adapter keeps) and refine others, 14 -> 17. The Extra's
# neutral six-view template projects from the paint-surface bounds, which are byte-identical before and after
# (same-engine Linux and Windows), so the distributed kit still maps exactly. The previous reviewed live identity
# was 2be252a5f0be9b31ef647a497b779537062e30f2f62b0dba4e003df8a5ea7d4c.
# FW-RGB-17 changes stock finish antialiasing only. All 17 custom-paint surfaces retain their UVs.
const EXTRA_CURRENT_PAINT_IDENTITY := "1c22f1d606ad6392e677f0bda2ea27bca1430dc3e8a19c767f17916121d993a9"
# [distributed kit, current model] for repairs that left every paint surface, UV and material alone: the tail wheels
# of 2026-12-30 (their forks no longer spin) and the P-51 and Twin Porter propellers (mirrored blades). The kits
# and the paints made with them keep working.
const RETAINED_PAINT := {
	"mega-stick": ["6f2f1234d456365a66f3eea0b9c4657b22a005aeef9319e8999da0307fca1cf5",
		"94a9188f107ebd074a914ad9bdf827202e3c3e38eb4cb4c92e13fe2c48adcec9"],
	"mega-stick-low-wing": ["509fdeeb4825826906b6ab10e2e6d74fb97dde3e02c9fa7214bed06783d9f5ca",
		"bf796768a1317d3414a34cd3c705a6d74b7f224c945e6176dde1defb91ebaedc"],
	"mega-stick-forward-sweep": ["4316131ca8ad0867180d48815033c121c8a688b555ecb95cf20d55fbca6f8356",
		"e0f745a562536e3d712985f98d66d90be6bae90ad2287eafe8043c2025b5b79c"],
	"mega-stick-aft-sweep": ["c40ee1553195a94e052324dadd049edc2bb540b40f5211fe648838501899bb7a",
		"272349942de479613acfce9c44c8b416d85ef45ba3532f3e532514a0d5500dd3"],
	"mega-stick-glider": ["45559cf8d33d54835ce0fd58fb05b3770adeda88b60081f276bb0a6283ecc7ed",
		"4fcd4d4b0db7f5b5dfe9149aa6e119cf6262dccfd481d153d2e7ba1064a791d4"],
	"mega-stick-biplane": ["e4fdb5f394a6ddf0156685aa600361fe95cfd707c58555182230cd317795b66b",
		"ad72d34801cd49e26c8673130280597fc63124274234998c33b1993f31905969"],
	"guaro3d-twin-porter": ["e81250213b998ff82d6fb03e7d0868cadee4fc70af0fea4d4ea3738dd0909e61",
		"e5de9f48b8f5bc68aa449c2706350738355ce668caeedb455de8f212ccfdf02f"],
	"p51d-mustang-120": ["6d16ecac9f9a259cff685875f4fdf9a286e81865e91d7448204bcd366154ea70",
		"96e2ede26be6a29e5880a3059977577bd84baf958db8a06d243e1f8949be88a3"],
}
const ROOT := "user://skins/"
const ARCHIVE_LIMIT := 32 * 1024 * 1024
const MANIFEST_LIMIT := 64 * 1024
const PNG_LIMIT := 16 * 1024 * 1024
const PIXEL_LIMIT := 4096 * 4096
const ENTRY_LIMIT := 10
const INSTALLED_LIMIT := 32
const DIRECTORY_SCAN_LIMIT := 128
const ID_PREFIX := "custom_"
const HASH_PREFIX_LENGTH := 24
const PNG_SIGNATURE := [137, 80, 78, 71, 13, 10, 26, 10]

static var _kit_models: Dictionary = {}
static var _temp_serial := 0
# Kept separate so the regression test can use a private user:// directory.
static var _root := ROOT


static func supports(aircraft_id: String) -> bool:
	return not kit(aircraft_id).is_empty()


static func family(aircraft_id: String) -> String:
	return Catalog.visual_family(aircraft_id)


static func kit(aircraft_id: String) -> Dictionary:
	if _kit_models.is_empty():
		var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(KITS))
		if parsed is Dictionary and parsed.get("format") == "openrc-skin-kits-v1" and parsed.get("models") is Dictionary:
			_kit_models = parsed.models
	var visual_family := family(aircraft_id)
	if visual_family == "skywalker-x8": visual_family = "moonrunner-x99"
	return _kit_models.get(visual_family, {})


static func kit_path(aircraft_id: String) -> String:
	return str(kit(aircraft_id).get("kit", ""))


static func base_identity(aircraft_id: String) -> String:
	var base := _base(aircraft_id)
	return str(base.get("sha256", "")) if base.get("ok", false) else ""


static func _adapter_for(visual_family: String) -> Script:
	if visual_family == "stik-electric-6s":
		return load("res://aircraft/stik_electric_skin.gd")
	return load("res://aircraft/procedural_skin.gd")


## The ID fits the existing livery preference contract; the stored file name uses a hyphen.
static func is_custom_id(value: String) -> bool:
	if not value.begins_with(ID_PREFIX) or value.length() != ID_PREFIX.length() + HASH_PREFIX_LENGTH:
		return false
	for character in value.substr(ID_PREFIX.length()):
		if not "0123456789abcdef".contains(character): return false
	return ModelManifest.is_livery_id(value)


## Validates an immutable snapshot before atomically publishing it in the user's skin directory.
static func import_file(path: String, aircraft_id: String) -> Dictionary:
	if not supports(aircraft_id): return _failure("Custom paint is not available for this aircraft.")
	if not path.to_lower().ends_with(".orskin"): return _failure("Choose an .orskin file.")
	var base := _base(aircraft_id)
	if not base.ok: return base
	var snapshot := _read_snapshot(path)
	if not snapshot.ok: return snapshot
	var inspected := _inspect(snapshot.bytes, base)
	if not inspected.ok: return inspected
	var digest: String = inspected.sha256
	var id := ID_PREFIX + digest.substr(0, HASH_PREFIX_LENGTH)
	var directory := _root + _storage_families(aircraft_id)[0]
	var error := DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(directory))
	if error != OK: return _failure("Could not create the custom paint directory.")
	var inventory := _inventory(aircraft_id)
	if not inventory.ok: return _failure("The custom paint directories contain conflicting identifiers.")
	var destination := _path_for(aircraft_id, id)
	if destination.is_empty(): return _failure("A different custom paint already uses this identifier.")
	if FileAccess.file_exists(destination):
		if FileAccess.get_sha256(destination) != digest:
			return _failure("A different custom paint already uses this identifier.")
		return {ok = true, errors = PackedStringArray(), id = id, label = inspected.manifest.label}
	if inventory.files.size() >= INSTALLED_LIMIT or inventory.visited >= DIRECTORY_SCAN_LIMIT:
		return _failure("The custom paint directory is full; remove an installed paint before importing another.")
	_temp_serial += 1
	var temporary := directory + "/." + id + "-%d-%d.tmp" % [Time.get_ticks_usec(), _temp_serial]
	var output := FileAccess.open(temporary, FileAccess.WRITE)
	if output == null: return _failure("Could not write custom paint.")
	output.store_buffer(snapshot.bytes)
	output.flush()
	var write_error := output.get_error()
	output.close()
	if write_error != OK:
		DirAccess.remove_absolute(ProjectSettings.globalize_path(temporary))
		return _failure("Could not write the complete custom paint.")
	# Never deliberately replace an existing paint, even in the unlikely event of a hash-prefix collision.
	if FileAccess.file_exists(destination):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(temporary))
		if FileAccess.get_sha256(destination) != digest: return _failure("A different custom paint already uses this identifier.")
	else:
		error = DirAccess.rename_absolute(ProjectSettings.globalize_path(temporary), ProjectSettings.globalize_path(destination))
		if error != OK:
			DirAccess.remove_absolute(ProjectSettings.globalize_path(temporary))
			return _failure("Could not save the custom paint.")
	return {ok = true, errors = PackedStringArray(), id = id, label = inspected.manifest.label}


## Return only installed paints which still validate against the current stock model.
static func choices(aircraft_id: String) -> Array:
	if not supports(aircraft_id): return []
	var inventory := _inventory(aircraft_id)
	if not inventory.ok or inventory.files.is_empty(): return []
	var base := _base(aircraft_id)
	if not base.ok: return []
	var result := []
	for filename: String in inventory.files:
		if result.size() >= INSTALLED_LIMIT: break
		var id := ID_PREFIX + filename.trim_prefix("custom-").trim_suffix(".orskin")
		if not is_custom_id(id): continue
		var inspected := _load_id(aircraft_id, id, base, false)
		if inspected.ok: result.append({id = id, label = str(inspected.manifest.label)})
	return result


## Preserve inventory limits and duplicate-family checks without decoding every
## unrelated archive. Beyond the limit, earlier invalid files can affect rank.
static func available(aircraft_id: String, id: String) -> bool:
	if not is_custom_id(id) or not supports(aircraft_id):
		return false
	var inventory := _inventory(aircraft_id)
	if not inventory.ok:
		return false
	var index: int = inventory.files.find("custom-" + id.trim_prefix(ID_PREFIX) + ".orskin")
	if index < 0:
		return false
	if index >= INSTALLED_LIMIT:
		return choices(aircraft_id).any(func(row: Dictionary) -> bool: return row.id == id)
	var base := _base(aircraft_id)
	return base.ok and _load_id(aircraft_id, id, base, false).ok


static func _storage_families(aircraft_id: String) -> Array[String]:
	var visual_family := family(aircraft_id)
	if visual_family in ["skywalker-x8", "moonrunner-x99"]:
		return ["moonrunner-x99", "skywalker-x8"]
	return [visual_family]


## A missing install directory proves stock inventory is complete without opening archives.
static func may_have_installed(aircraft_id: String) -> bool:
	if supports(aircraft_id):
		for storage_family in _storage_families(aircraft_id):
			if DirAccess.dir_exists_absolute(_root + storage_family):
				return true
	return false


static func _inventory(aircraft_id: String) -> Dictionary:
	var paths := {}
	var visited := 0
	for storage_family: String in _storage_families(aircraft_id):
		var directory := DirAccess.open(_root + storage_family)
		if directory == null: continue
		directory.list_dir_begin()
		var file := directory.get_next()
		while not file.is_empty():
			visited += 1
			if visited > DIRECTORY_SCAN_LIMIT:
				directory.list_dir_end()
				return {ok = false, files = [], visited = visited}
			if not directory.current_is_dir() and file.begins_with("custom-") and file.ends_with(".orskin"):
				var id := ID_PREFIX + file.trim_prefix("custom-").trim_suffix(".orskin")
				if is_custom_id(id):
					var path := _root + storage_family + "/" + file
					if paths.has(file) and not _same_archive(paths[file], path):
						directory.list_dir_end()
						return {ok = false, files = [], visited = visited}
					paths[file] = path
			file = directory.get_next()
		directory.list_dir_end()
	var names: Array = paths.keys()
	names.sort()
	return {ok = true, files = names, visited = visited}


## Called only on a separately constructed and registry-validated stock scene.
static func apply(aircraft_id: String, id: String, stock_sha256: String, root: Node3D) -> Dictionary:
	if not supports(aircraft_id) or not is_custom_id(id): return _failure("Unknown custom paint.")
	var base := _base(aircraft_id)
	if not base.ok: return base
	if stock_sha256 != base.sha256 or str(root.get_meta("skin_base_sha256", root.get_meta("asset_sha256", ""))) != base.sha256:
		return _failure("Custom paint requires the verified default aircraft model.")
	var inspected := _load_id(aircraft_id, id, base, true, SkinQuality.level())
	if not inspected.ok: return inspected
	var records := {}
	for record: Dictionary in inspected.manifest.materials:
		records[record.name] = record
	var seen := {}
	var changes := []
	var copies := {}
	var textures := {}
	for node: Node in root.find_children("*", "MeshInstance3D", true, false):
		var mesh_node := node as MeshInstance3D
		if mesh_node.mesh == null: continue
		for surface in mesh_node.mesh.get_surface_count():
			var material := mesh_node.get_active_material(surface)
			if material == null or not records.has(material.resource_name): continue
			if (not material is StandardMaterial3D and not material is ShaderMaterial) or mesh_node.material_override != null:
				return _failure("A target material is not a supported stock surface.")
			var name := material.resource_name
			seen[name] = true
			var key := material.get_instance_id()
			if not copies.has(key):
				var record: Dictionary = records[name]
				var texture: Texture2D = null
				if record.has("texture"):
					var texture_name := str(record.texture)
					if not textures.has(texture_name):
						textures[texture_name] = ImageTexture.create_from_image(inspected.images[texture_name])
						inspected.images.erase(texture_name)
					texture = textures[texture_name]
					if texture == null: return _failure("Could not create a custom paint texture.")
				var painted: Material
				if material is ShaderMaterial or kit(aircraft_id).get("adapter", "") == "procedural_skin":
					var adapter := _adapter_for(family(aircraft_id))
					if adapter == null: return _failure("The paint adapter is unavailable.")
					painted = adapter.paint(material, record, texture)
				else:
					var standard := material.duplicate() as StandardMaterial3D
					var color: Array = record.base_color
					# glTF/Blender factors are linear; Godot material colors are sRGB.
					standard.albedo_color = Color(float(color[0]), float(color[1]), float(color[2]), float(color[3])).linear_to_srgb()
					if float(color[3]) < 1.0: standard.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
					standard.albedo_texture = texture
					painted = standard
				if painted == null: return _failure("Could not prepare a stock paint material.")
				if texture != null and painted is StandardMaterial3D:
					painted.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
				copies[key] = painted
			changes.append({node = mesh_node, surface = surface, material = copies[key]})
	for name in records:
		if not seen.has(name): return _failure("A target material is missing from the verified stock model: " + str(name))
	# Commit only after all surfaces and textures have been prepared successfully.
	for change: Dictionary in changes:
		change.node.set_surface_override_material(change.surface, change.material)
	return {ok = true, errors = PackedStringArray(), id = id, label = str(inspected.manifest.label), sha256 = inspected.sha256}


static func _path_for(aircraft_id: String, id: String) -> String:
	var filename := "/custom-" + id.substr(ID_PREFIX.length()) + ".orskin"
	var found := ""
	var families := _storage_families(aircraft_id)
	for storage_family: String in families:
		var candidate := _root + storage_family + filename
		if not FileAccess.file_exists(candidate): continue
		if not found.is_empty() and not _same_archive(found, candidate):
			return ""
		found = candidate
	return found if not found.is_empty() else _root + families[0] + filename


static func _same_archive(left: String, right: String) -> bool:
	var a := FileAccess.open(left, FileAccess.READ)
	var b := FileAccess.open(right, FileAccess.READ)
	if a == null or b == null or a.get_length() > ARCHIVE_LIMIT or b.get_length() > ARCHIVE_LIMIT:
		return false
	return FileAccess.get_sha256(left) == FileAccess.get_sha256(right)


static func _base(aircraft_id: String = "moonrunner-x99") -> Dictionary:
	var spec := kit(aircraft_id)
	if spec.is_empty(): return _failure("Custom paint is not available for this aircraft.")
	var visual_family := family(aircraft_id)
	var sha := str(spec.get("stock_sha256", ""))
	var adapter_identity := ""
	# Frozen Workshop trials still construct the legacy family, whose verified stock
	# model remains the original GLB even after the current kit moves to the derivative.
	if visual_family == "skywalker-x8" and sha == MOONRUNNER_DERIVATIVE_ASSET_SHA256:
		sha = MOONRUNNER_LEGACY_ASSET_SHA256
	if sha.is_empty(): return _failure("The stock aircraft asset is unavailable.")
	if visual_family == "hx-700":
		var proofs: Dictionary = Registry._read_package_proofs()
		if not proofs.ok: return proofs
		var errors := PackedStringArray()
		var diagnostics: Array[Dictionary] = []
		Registry._check_resource_record({path = spec.source_path, sha256 = sha, hash_mode = "raw"},
			"$.skin", proofs.files, errors, diagnostics)
		if not errors.is_empty(): return _failure("The stock helicopter model could not be verified.")
	else:
		var described: Dictionary = Registry.describe(visual_family)
		if not described.get("ok", false): return _failure("The stock aircraft model could not be verified.")
		if described.manifest.asset.get("kind") == "procedural" or spec.get("adapter", "") == "procedural_skin":
			var adapter := _adapter_for(visual_family)
			adapter_identity = str(adapter.identity(visual_family)) if adapter != null else ""
			if adapter_identity != sha and not _compatible_paint_template(visual_family, sha, adapter_identity):
				return _failure("The paint template no longer matches the stock model.")
		elif str(described.manifest.asset.get("sha256", "")) != sha \
				and not _compatible_paint_template(visual_family, sha, str(described.manifest.asset.get("sha256", ""))):
			return _failure("The paint template no longer matches the stock model.")
	var names := {}
	for group: Dictionary in spec.get("paints", []):
		for name: String in group.materials: names[name] = true
	# Coverings without a paint image. A Blender export gives each one a plain colour.
	for name: String in spec.get("solids", []): names[name] = true
	# Earlier X8 Blender exports included the complete original material set.
	if visual_family in ["skywalker-x8", "moonrunner-x99"]:
		for name: String in spec.get("material_names", []): names[name] = true
	if names.is_empty(): return _failure("The stock aircraft has no paintable materials.")
	return {ok = true, sha256 = sha, adapter_identity = adapter_identity, names = names, aircraft_id = visual_family}


static func _compatible_timber_template(visual_family: String, template_identity: String, actual_identity: String) -> bool:
	return visual_family == "turbo-lumber-evolution" and actual_identity == TIMBER_CURRENT_PAINT_IDENTITY \
		and template_identity in [TIMBER_LEGACY_PAINT_IDENTITY, TIMBER_LOD_PAINT_IDENTITY, TIMBER_LIGHTING_PAINT_IDENTITY, TIMBER_SAMPLING_PAINT_IDENTITY]


static func _compatible_paint_template(visual_family: String, template_identity: String, actual_identity: String) -> bool:
	if _compatible_timber_template(visual_family, template_identity, actual_identity): return true
	if visual_family == "jensen-das-ugly-stik-60":
		return template_identity == STIK_LEGACY_PAINT_IDENTITY and actual_identity == STIK_CURRENT_PAINT_IDENTITY
	if visual_family == "stik-electric-6s":
		return template_identity == ELECTRIC_STIK_TEMPLATE_IDENTITY and actual_identity == ELECTRIC_STIK_CURRENT_PAINT_IDENTITY
	if visual_family == "gp-extra-300s-60":
		return template_identity == EXTRA_LEGACY_PAINT_IDENTITY and actual_identity == EXTRA_CURRENT_PAINT_IDENTITY
	return RETAINED_PAINT.get(visual_family, []) == [template_identity, actual_identity]


static func _load_id(aircraft_id: String, id: String, base: Dictionary, decode_textures := true, tier := "high") -> Dictionary:
	if not is_custom_id(id): return _failure("Unknown custom paint.")
	var snapshot := _read_snapshot(_path_for(aircraft_id, id))
	if not snapshot.ok: return snapshot
	var inspected := _inspect(snapshot.bytes, base, decode_textures, tier)
	if inspected.ok and not str(inspected.sha256).begins_with(id.substr(ID_PREFIX.length())):
		return _failure("The stored custom paint has changed.")
	return inspected


static func _read_snapshot(path: String) -> Dictionary:
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null: return _failure("Could not open the custom paint file.")
	var size := file.get_length()
	if size <= 0 or size > ARCHIVE_LIMIT:
		file.close()
		return _failure("Custom paint archive must be at most 32 MiB.")
	var bytes := file.get_buffer(size)
	file.close()
	if bytes.size() != size: return _failure("Could not read the complete custom paint file.")
	return {ok = true, bytes = bytes}


static func _inspect(bytes: PackedByteArray, base: Dictionary, decode_textures := true, tier := "high") -> Dictionary:
	var directory := _zip_directory(bytes)
	if not directory.ok: return directory
	var temp := FileAccess.create_temp(FileAccess.WRITE_READ, "openrc-skin", "orskin")
	if temp == null: return _failure("Could not prepare the custom paint archive.")
	temp.store_buffer(bytes)
	temp.flush()
	if temp.get_error() != OK: return _failure("Could not prepare the custom paint archive.")
	var reader := ZIPReader.new()
	if reader.open(temp.get_path_absolute()) != OK: return _failure("Custom paint is not a readable ZIP archive.")
	var files := reader.get_files()
	if files.size() != directory.entries.size():
		reader.close()
		return _failure("ZIP directory does not match its entries.")
	for filename in files:
		if not directory.entries.has(filename):
			reader.close()
			return _failure("ZIP directory contains an unexpected entry.")
	var manifest_bytes := reader.read_file("manifest.json")
	if manifest_bytes.size() != int(directory.entries["manifest.json"].size):
		reader.close()
		return _failure("Could not read the complete paint manifest.")
	var source := manifest_bytes.get_string_from_utf8()
	if source.to_utf8_buffer() != manifest_bytes or not _unique_json_keys(source):
		reader.close()
		return _failure("The paint manifest must be UTF-8 JSON without duplicate fields.")
	var manifest: Variant = JSON.parse_string(source)
	var validated := _validate_manifest(manifest, base, directory.entries)
	if not validated.ok:
		reader.close()
		return validated
	var images := {}
	var pixels := 0
	for filename: String in validated.textures:
		var png := reader.read_file(filename)
		if png.size() != int(directory.entries[filename].size):
			reader.close()
			return _failure("Could not read the complete PNG: " + filename)
		var dimensions := _png_dimensions(png)
		if dimensions == Vector2i.ZERO:
			reader.close()
			return _failure("Invalid PNG or image dimensions exceed 4096 pixels: " + filename)
		pixels += dimensions.x * dimensions.y
		if pixels > PIXEL_LIMIT:
			reader.close()
			return _failure("The combined custom paint textures exceed the pixel limit.")
		if decode_textures:
			var image := Image.new()
			if image.load_png_from_buffer(png) != OK or image.get_width() != dimensions.x or image.get_height() != dimensions.y:
				reader.close()
				return _failure("Could not decode PNG: " + filename)
			if image.generate_mipmaps() != OK:
				reader.close()
				return _failure("Could not prepare PNG mipmaps: " + filename)
			images[filename] = _upload_image(image, tier)
	reader.close()
	var hash := HashingContext.new()
	hash.start(HashingContext.HASH_SHA256)
	hash.update(bytes)
	return {ok = true, errors = PackedStringArray(), manifest = manifest, images = images, sha256 = hash.finish().hex_encode()}


## Use whole authored mip levels. An area limit keeps long, narrow graphics sharp.
## Archive dimensions, validation and identity always describe the full source.
static func _upload_image(image: Image, tier: String) -> Image:
	var budget := 1024 * 1024 if tier == "low" else 2048 * 2048 if tier == "medium" else PIXEL_LIMIT
	var size := image.get_size()
	var level := 0
	while size.x * size.y > budget and level < image.get_mipmap_count():
		level += 1
		size = Vector2i(maxi(1, size.x >> 1), maxi(1, size.y >> 1))
	if level == 0:
		return image
	return Image.create_from_data(size.x, size.y, true, image.get_format(),
		image.get_data().slice(image.get_mipmap_offset(level)))


static func _validate_manifest(value: Variant, base: Dictionary, entries: Dictionary) -> Dictionary:
	if not value is Dictionary or not _exact_fields(value, ["format", "version", "aircraft_id", "base_asset_sha256", "label", "materials"]):
		return _failure("The paint manifest has missing or unsupported fields.")
	if value.format != "openrc-skin" or typeof(value.version) not in [TYPE_INT, TYPE_FLOAT] or value.version != 1:
		return _failure("Unsupported custom paint format or version.")
	var matching_family: bool = value.aircraft_id == base.aircraft_id or (
		value.aircraft_id in ["skywalker-x8", "moonrunner-x99"] and base.aircraft_id in ["skywalker-x8", "moonrunner-x99"])
	var exact_identity: bool = matching_family and value.base_asset_sha256 == base.sha256
	var legacy_moonrunner: bool = (
		base.aircraft_id == "moonrunner-x99"
		and base.sha256 == MOONRUNNER_DERIVATIVE_ASSET_SHA256
		and value.aircraft_id in ["skywalker-x8", "moonrunner-x99"]
		and value.base_asset_sha256 == MOONRUNNER_LEGACY_ASSET_SHA256)
	var reviewed_timber: bool = matching_family and value.base_asset_sha256 is String and _compatible_timber_template(
		base.aircraft_id, value.base_asset_sha256, base.get("adapter_identity", ""))
	if not exact_identity and not legacy_moonrunner and not reviewed_timber:
		return _failure("This paint is for a different aircraft or stock model version.")
	if not value.label is String or value.label.strip_edges().is_empty() or value.label.length() > 48:
		return _failure("Paint label must contain 1 to 48 printable characters.")
	for character in value.label:
		if character.unicode_at(0) < 32 or character.unicode_at(0) == 127:
			return _failure("Paint label must contain 1 to 48 printable characters.")
	if not value.materials is Array or value.materials.is_empty() or value.materials.size() > 9:
		return _failure("Paint must list between one and nine materials.")
	var names := {}
	var textures := {}
	for record: Variant in value.materials:
		if not record is Dictionary or not _exact_fields(record, ["name", "base_color"], ["texture"]):
			return _failure("Each material needs a name, base_color and optional PNG texture.")
		if not record.name is String or not base.names.has(record.name) or names.has(record.name):
			return _failure("Paint contains an unknown or duplicate material.")
		names[record.name] = true
		if not record.base_color is Array or record.base_color.size() != 4:
			return _failure("Each base color must contain four numbers from 0 to 1.")
		for component in record.base_color:
			if typeof(component) not in [TYPE_INT, TYPE_FLOAT] or not is_finite(float(component)) or float(component) < 0.0 or float(component) > 1.0:
				return _failure("Each base color must contain four numbers from 0 to 1.")
		if record.has("texture"):
			if not record.texture is String or not _png_name(record.texture) or not entries.has(record.texture):
				return _failure("A material references a missing or unsafe PNG filename.")
			textures[record.texture] = true
	for filename in entries:
		if filename != "manifest.json" and not textures.has(filename): return _failure("The archive contains an unreferenced file.")
	return {ok = true, textures = textures.keys()}


static func _exact_fields(value: Dictionary, required: Array, optional: Array = []) -> bool:
	for key in required:
		if not value.has(key): return false
	for key in value:
		if not required.has(key) and not optional.has(key): return false
	return true


static func _png_name(name: String) -> bool:
	if name.is_empty() or name.length() > 96 or name.begins_with(".") or not name.ends_with(".png"): return false
	for character in name:
		if not "abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789_.-".contains(character): return false
	return true


static func _png_dimensions(bytes: PackedByteArray) -> Vector2i:
	if bytes.size() < 33: return Vector2i.ZERO
	for i in PNG_SIGNATURE.size():
		if bytes[i] != PNG_SIGNATURE[i]: return Vector2i.ZERO
	if _be32(bytes, 8) != 13 or bytes.slice(12, 16).get_string_from_ascii() != "IHDR": return Vector2i.ZERO
	var width := _be32(bytes, 16)
	var height := _be32(bytes, 20)
	if width < 1 or height < 1 or width > 4096 or height > 4096: return Vector2i.ZERO
	var depth := int(bytes[24])
	var color_type := int(bytes[25])
	var allowed_depths := {0: [1, 2, 4, 8, 16], 2: [8, 16], 3: [1, 2, 4, 8], 4: [8, 16], 6: [8, 16]}
	if not allowed_depths.has(color_type) or not allowed_depths[color_type].has(depth) or bytes[26] != 0 or bytes[27] != 0 or bytes[28] > 1:
		return Vector2i.ZERO
	# libpng can inflate compressed ancillary metadata independently of image dimensions.
	# Reject those metadata chunks, while accepting normal Blender/painting-tool PNGs.
	var offset := 8
	var saw_data := false
	var chunks := 0
	while offset + 12 <= bytes.size():
		chunks += 1
		if chunks > 65536: return Vector2i.ZERO
		var length := _be32(bytes, offset)
		if length < 0 or length > PNG_LIMIT or offset + 12 + length > bytes.size(): return Vector2i.ZERO
		var kind := bytes.slice(offset + 4, offset + 8).get_string_from_ascii()
		if kind in ["iCCP", "zTXt", "iTXt"]: return Vector2i.ZERO
		if offset != 8 and kind == "IHDR": return Vector2i.ZERO
		if kind == "IDAT": saw_data = true
		if kind == "IEND":
			if length != 0 or not saw_data or offset + 12 != bytes.size(): return Vector2i.ZERO
			return Vector2i(width, height)
		offset += 12 + length
	return Vector2i.ZERO


static func _be32(bytes: PackedByteArray, offset: int) -> int:
	return (int(bytes[offset]) << 24) | (int(bytes[offset + 1]) << 16) | (int(bytes[offset + 2]) << 8) | int(bytes[offset + 3])


## JSON.parse_string accepts duplicate object fields. Scan the valid JSON token stream as well.
static func _unique_json_keys(source: String) -> bool:
	var stack := []
	var i := 0
	while i < source.length():
		var c := source.substr(i, 1)
		if c == '"':
			var start := i
			i += 1
			var closed := false
			while i < source.length():
				var current := source.substr(i, 1)
				if current == "\\":
					i += 2
					continue
				if current == '"':
					closed = true
					break
				i += 1
			if not closed: return false
			if not stack.is_empty() and stack.back().kind == "object" and stack.back().expect_key:
				var key: Variant = JSON.parse_string(source.substr(start, i - start + 1))
				if not key is String or stack.back().keys.has(key): return false
				stack.back().keys[key] = true
				stack.back().expect_key = false
		elif c == "{": stack.append({kind = "object", keys = {}, expect_key = true})
		elif c == "[": stack.append({kind = "array"})
		elif c == "}" or c == "]":
			if stack.is_empty(): return false
			stack.pop_back()
		elif c == "," and not stack.is_empty() and stack.back().kind == "object": stack.back().expect_key = true
		i += 1
	return stack.is_empty()


## Inspect central and local ZIP records before ZIPReader can allocate an entry. ZIP64,
## encryption, paths, overlapping entries, and oversized advertised outputs are refused.
static func _zip_directory(bytes: PackedByteArray) -> Dictionary:
	if bytes.size() < 22: return _failure("Custom paint is not a complete ZIP archive.")
	var eocd := -1
	var start := maxi(0, bytes.size() - 65557)
	for offset in range(bytes.size() - 22, start - 1, -1):
		if bytes.decode_u32(offset) == 0x06054b50 and offset + 22 + bytes.decode_u16(offset + 20) == bytes.size():
			eocd = offset
			break
	if eocd < 0: return _failure("Custom paint is not a complete ZIP archive.")
	var count := bytes.decode_u16(eocd + 10)
	var central_size := bytes.decode_u32(eocd + 12)
	var central_offset := bytes.decode_u32(eocd + 16)
	if bytes.decode_u16(eocd + 4) != 0 or bytes.decode_u16(eocd + 6) != 0 or bytes.decode_u16(eocd + 8) != count \
			or count < 1 or count > ENTRY_LIMIT or central_offset + central_size != eocd:
		return _failure("Unsupported or oversized ZIP directory.")
	var position := central_offset
	var entries := {}
	var folded := {}
	var intervals := []
	var total := 0
	for ignored in count:
		if position + 46 > eocd or bytes.decode_u32(position) != 0x02014b50: return _failure("Invalid ZIP directory entry.")
		var flags := bytes.decode_u16(position + 8)
		var method := bytes.decode_u16(position + 10)
		var crc := bytes.decode_u32(position + 16)
		var compressed := bytes.decode_u32(position + 20)
		var size := bytes.decode_u32(position + 24)
		var name_length := bytes.decode_u16(position + 28)
		var extra_length := bytes.decode_u16(position + 30)
		var comment_length := bytes.decode_u16(position + 32)
		var local := bytes.decode_u32(position + 42)
		var next := position + 46 + name_length + extra_length + comment_length
		if next > eocd or name_length == 0 or name_length > 96 or (flags & ~0x080e) != 0 or method not in [0, 8] \
				or bytes.decode_u16(position + 34) != 0 or compressed > ARCHIVE_LIMIT or size > PNG_LIMIT \
				or (method == 0 and compressed != size) or not _safe_zip_extra(bytes, position + 46 + name_length, extra_length):
			return _failure("Unsupported or oversized ZIP entry.")
		var name_bytes := bytes.slice(position + 46, position + 46 + name_length)
		var name := name_bytes.get_string_from_ascii()
		if name.to_ascii_buffer() != name_bytes or (name != "manifest.json" and not _png_name(name)) or folded.has(name.to_lower()):
			return _failure("ZIP filenames must be unique root-level manifest or PNG files.")
		if name == "manifest.json" and size > MANIFEST_LIMIT: return _failure("Paint manifest exceeds 64 KiB.")
		if size == 0: return _failure("ZIP entries must not be empty.")
		folded[name.to_lower()] = true
		total += size
		if total > ARCHIVE_LIMIT: return _failure("The expanded paint archive exceeds 32 MiB.")
		if local + 30 > central_offset or bytes.decode_u32(local) != 0x04034b50: return _failure("Invalid local ZIP entry.")
		var local_name_length := bytes.decode_u16(local + 26)
		var local_extra := bytes.decode_u16(local + 28)
		var data_start := local + 30 + local_name_length + local_extra
		var end := data_start + compressed
		if data_start > central_offset or end > central_offset or bytes.decode_u16(local + 6) != flags or bytes.decode_u16(local + 8) != method \
				or local_name_length != name_length or bytes.slice(local + 30, local + 30 + local_name_length) != name_bytes \
				or not _safe_zip_extra(bytes, local + 30 + local_name_length, local_extra):
			return _failure("ZIP local and directory records do not match.")
		if (flags & 8) == 0:
			if bytes.decode_u32(local + 14) != crc or bytes.decode_u32(local + 18) != compressed or bytes.decode_u32(local + 22) != size:
				return _failure("ZIP local and directory sizes do not match.")
		else:
			if bytes.decode_u32(local + 14) not in [0, crc] or bytes.decode_u32(local + 18) not in [0, compressed] \
					or bytes.decode_u32(local + 22) not in [0, size]:
				return _failure("ZIP local and directory sizes do not match.")
			if end + 12 > central_offset: return _failure("Incomplete ZIP data descriptor.")
			if bytes.decode_u32(end) == 0x08074b50: end += 4
			if end + 12 > central_offset or bytes.decode_u32(end) != crc or bytes.decode_u32(end + 4) != compressed or bytes.decode_u32(end + 8) != size:
				return _failure("ZIP data descriptor does not match its directory.")
			end += 12
		for interval: Vector2i in intervals:
			if local < interval.y and end > interval.x: return _failure("Overlapping ZIP entries are not supported.")
		intervals.append(Vector2i(local, end))
		entries[name] = {size = size}
		position = next
	if position != eocd or not entries.has("manifest.json"): return _failure("ZIP must contain one manifest.json.")
	return {ok = true, entries = entries}


static func _safe_zip_extra(bytes: PackedByteArray, offset: int, length: int) -> bool:
	var end := offset + length
	if offset < 0 or end > bytes.size(): return false
	while offset < end:
		if offset + 4 > end: return false
		var tag := bytes.decode_u16(offset)
		var size := bytes.decode_u16(offset + 2)
		offset += 4
		if tag == 0x0001 or offset + size > end: return false
		offset += size
	return true


static func _failure(message: String) -> Dictionary:
	return {ok = false, errors = PackedStringArray([message])}

