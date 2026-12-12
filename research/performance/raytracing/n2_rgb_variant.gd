extends SceneTree
## VQ-RT-N2 fixture: writes a data-only aircraft variant bundle whose only change is a lighting preset, so a capture run
## can fly an aircraft with the RGB LED rig: `--aircraft-variant=<bundle>`. Headless; no physical change.
## Args (after `--`): --out=<absolute .json path, or a folder> [--base=<catalog id>] [--preset=neon_rgb]
## With a folder the bundle is `<folder>/rgb_variant.json` and a `probe.json` receipt is written beside it.

const Bundle := preload("res://workshop/bundle.gd")
const Store := preload("res://workshop/store.gd")
const Compiler := preload("res://workshop/compiler.gd")
const Catalog := preload("res://app_state/aircraft_catalog.gd")
const Profile := preload("res://workshop/presentation.gd")
const LightingProfile := preload("res://render/lighting/lighting_profile.gd")
const ModelRegistry := preload("res://aircraft/model_registry.gd")


func _initialize() -> void:
	var args := {}
	for arg: String in OS.get_cmdline_user_args():
		var parts := arg.trim_prefix("--").split("=", true, 1)
		args[parts[0]] = parts[1] if parts.size() > 1 else "true"
	var target := str(args.get("out", ""))
	var as_probe := not target.is_empty() and not target.ends_with(".json")
	var out := target.path_join("rgb_variant.json") if as_probe else target
	var base_id := str(args.get("base", Catalog.DEFAULT_ID))
	var lighting: Dictionary = LightingProfile.preset(str(args.get("preset", "neon_rgb")))
	if out.is_empty() or lighting.is_empty():
		_fail("needs --out=<absolute path> and a known --preset")
		return
	var describer: Script = load("res://aircraft/customization_overlay.gd" if ModelRegistry.OVERLAY_FAMILIES.has(base_id)
			else "res://render/aircraft_customization.gd")
	var described: Dictionary = describer.describe(base_id)
	if not bool(described.get("ok", false)):
		_fail("no customization companion for %s" % base_id)
		return
	var profile: Dictionary = Profile.defaults(described.bindings)
	profile["lighting"] = lighting
	var root := "user://n2_rgb_variant_%d" % Time.get_ticks_usec()
	var base_bytes := FileAccess.get_file_as_bytes(Catalog.entry(base_id).data)
	var saved: Dictionary = Store.save_variant("RGB rig fixture", base_id, base_bytes, Compiler.defaults(), "", root, {}, {},
			-1, profile)
	var exported: Dictionary = Bundle.export_variant(saved.variant) if saved.get("ok", false) else {}
	_remove_tree(root)
	if not exported.get("ok", false):
		_fail("save or export refused: %s %s" % [saved.get("errors", []), exported.get("errors", [])])
		return
	var file := FileAccess.open(out, FileAccess.WRITE)
	if file == null:
		_fail("cannot write %s" % out)
		return
	file.store_buffer(exported.bytes)
	file.close()
	var decoded: Dictionary = Bundle.decode(FileAccess.get_file_as_bytes(out))
	if not decoded.get("ok", false):
		_fail("written bundle does not decode: %s" % [decoded.get("errors", [])])
		return
	if as_probe:
		var receipt := FileAccess.open(target.path_join("probe.json"), FileAccess.WRITE)
		receipt.store_string(JSON.stringify({"ok": true, "base": base_id, "preset": lighting.preset_id, "bytes": exported.bytes.size()}))
		receipt.close()
	print("N2 RGB variant: %s on %s, %d bytes, %s" % [lighting.preset_id, base_id, exported.bytes.size(), out])
	quit(0)


func _fail(message: String) -> void:
	printerr("N2 RGB variant: " + message)
	quit(1)


func _remove_tree(path: String) -> void:
	var dir := DirAccess.open(path)
	if dir == null:
		return
	for sub in dir.get_directories():
		_remove_tree(path.path_join(sub))
	for name in dir.get_files():
		dir.remove(name)
	DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
