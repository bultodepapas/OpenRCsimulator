extends SceneTree
## Default-sidecar selection must preserve the historical wheel registry and
## must not override a caller's explicitly supplied registry.
const Data := preload("res://physics/aircraft_data.gd")
const Wheels := preload("res://physics/wheel_profiles.gd")
const Dependencies := preload("res://workshop/dependencies.gd")
const ID := "extra-300-electric"
const SIDECAR := "res://data/ground/extra_300_electric/wheel_profiles.json"
const LEGACY_SHA := "58a2526829a3e9e529ac16f79a7d135614618c3d70350c2187d804a476e40665"
var checks := 0
var failures := 0

func check(label: String, ok: bool) -> void:
	checks += 1
	if not ok:
		failures += 1
		printerr("FAIL ", label)

func _initialize() -> void:
	var ideal := Data.load_file("res://data/aircraft/extra_300_electric.json")
	var finite := Data.load_file("res://data/aircraft/battery/extra_300_electric_pack.json")
	check("ideal aircraft loads", ideal.ok)
	check("finite aircraft loads", finite.ok)
	check("historic registry bytes are unchanged", FileAccess.get_sha256(Wheels.DEFAULT_PATH) == LEGACY_SHA)
	if not ideal.ok or not finite.ok:
		printerr("ideal errors ", ideal.get("errors", []), " finite errors ", finite.get("errors", []))
		quit(1)
		return
	var model: Dictionary = ideal.model
	var identity: Dictionary = model.wheel_profile
	check("default source selects the Extra sidecar", identity.status == "applied" and identity.input_sha256 == FileAccess.get_sha256(SIDECAR))
	check("finite and ideal configurations share the profile", finite.model.wheel_profile.profile_sha256 == identity.profile_sha256)
	check("all three contacts have rotating-wheel quantities", model.landing_gear.contacts.size() == 3 and model.landing_gear.contacts.all(func(contact: Dictionary) -> bool: return contact.has("wheel_radius") and contact.has("wheel_inertia")))
	var base: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/aircraft/extra_300_electric.json"))
	var dependencies := Dependencies.capture(base)
	check("Workshop pins the actual sidecar bytes", dependencies.ok and dependencies.manifest.files.size() == 1 and dependencies.manifest.files.get(SIDECAR, "") == identity.input_sha256)
	if dependencies.ok:
		check("Workshop dependency verifies", Dependencies.verify(base, dependencies.manifest).ok)
		var stale: Dictionary = dependencies.manifest.duplicate(true)
		stale.files[SIDECAR] = "0".repeat(64)
		check("changed wheel pin is refused", not Dependencies.verify(base, stale).ok)
		var wrong_source: Dictionary = dependencies.manifest.duplicate(true)
		wrong_source.files = {Wheels.DEFAULT_PATH: LEGACY_SHA}
		check("legacy registry cannot impersonate this profile", not Dependencies.validate_manifest(base, wrong_source).ok)
	var renamed := model.duplicate(true)
	renamed.id = "test_renamed_extra"
	var selected := Wheels.apply_selected_profile(renamed, ID, str(identity.profile_sha256))
	check("explicit profile ID selects sidecar for a renamed model", selected.ok and selected.identity.profile_id == ID and selected.identity.input_sha256 == identity.input_sha256)
	check("incorrect selected pin is refused", not Wheels.apply_selected_profile(renamed, ID, "0".repeat(64)).ok)
	var registry: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(SIDECAR))
	var fixture_profile: Dictionary = registry.profiles[ID].duplicate(true)
	fixture_profile.description = "Independent caller-supplied wheel registry"
	var fixture := "user://test_extra_wheel_profile_%d.json" % Time.get_ticks_usec()
	var file := FileAccess.open(fixture, FileAccess.WRITE)
	check("fixture opens", file != null)
	if file != null:
		file.store_string(JSON.stringify({format = Wheels.FORMAT, profiles = {ID: fixture_profile}}))
		file.close()
		var persisted: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(fixture))
		var fixture_sha := JSON.stringify(persisted.profiles[ID], "", true, true).sha256_text()
		var custom := Wheels.apply_to_model(model, fixture)
		check("explicit registry path overrides default sidecar", custom.ok and custom.identity.profile_sha256 == fixture_sha and custom.identity.input_sha256 == FileAccess.get_sha256(fixture))
		var custom_selected := Wheels.apply_selected_profile(renamed, ID, fixture_sha, fixture)
		check("explicit selection uses caller registry", custom_selected.ok and custom_selected.identity.profile_sha256 == fixture_sha)
		if not custom.ok or not custom_selected.ok:
			printerr("custom profile errors ", custom.get("errors", []), " selected ", custom_selected.get("errors", []))
		file = FileAccess.open(fixture, FileAccess.WRITE)
		file.store_string(JSON.stringify({format = Wheels.FORMAT, profiles = {}}))
		file.close()
		var fallback := Wheels.apply_to_model(model, fixture)
		check("missing custom-path profile retains custom legacy fallback", fallback.ok and fallback.identity.status == "legacy_fallback")
		check("missing explicitly selected profile is refused", not Wheels.apply_selected_profile(renamed, ID, fixture_sha, fixture).ok)
		check("fixture removed", DirAccess.remove_absolute(ProjectSettings.globalize_path(fixture)) == OK)
	print("Extra 300 wheel profile routing: %d checks, %d failures" % [checks, failures])
	quit(0 if failures == 0 else 1)
