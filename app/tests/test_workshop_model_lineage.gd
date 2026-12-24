extends SceneTree
## Saved builds stay usable when an overlay manifest is renewed only because its verifier scripts changed, and stay
## refused for any other model change.
const Catalog := preload("res://app_state/aircraft_catalog.gd")
const Lineage := preload("res://workshop/model_lineage.gd")
const Models := preload("res://aircraft/model_overlay_registry.gd")
const Descriptor := preload("res://workshop/descriptor.gd")
const Store := preload("res://workshop/store.gd")
const Trial := preload("res://workshop/trial.gd")
const Compiler := preload("res://workshop/compiler.gd")
const Profile := preload("res://workshop/presentation.gd")
const Rebind := preload("res://workshop/presentation_rebind.gd")
## SHA-256 of the runtime proof each predecessor pinned. Putting it back into the current manifest must give the
## predecessor's exact bytes, so nothing but the verifier proof can have changed.
const PREDECESSOR_PROOFS := {
	"15ac988ef031678012ddf69d27fb3482388a355693ce771adb4f5d0d30ede0d7": "ffbb91e680d947e2a4f8e9702c3c71f25476fd5ea92daf737a31450528aba69b",
	"1fe1f3e6d2e19f2a1e724f60134df7e4d48b3ba90bfe58acf90720396f4022db": "7f7013ce1d6f2d6e1558ed8d1e65002d1442c5056f6b4349b57efe485b8f2b37",
}

var _checks := 0
var _failures := 0


func _initialize() -> void:
	for family: String in Lineage.RENEWALS:
		_test_only_the_proof_changed(family)
		_test_saved_build(family)
	_check("an unknown family has no lineage", not Lineage.same_model("jensen-das-ugly-stik-60", "a".repeat(64), "b".repeat(64)))
	print("Workshop model lineage: %d checks, %d failed" % [_checks, _failures])
	quit(1 if _failures > 0 else 0)


func _test_only_the_proof_changed(family: String) -> void:
	var renewal: Dictionary = Lineage.RENEWALS[family]
	var text := FileAccess.get_file_as_string(Models.DIRECTORY + "/" + family + ".json")
	_check(family + " lineage names the current manifest (delete the entry if the model itself changed)",
		text.sha256_text() == renewal.current, text.sha256_text())
	var proof := ""
	for record: Dictionary in JSON.parse_string(text).authoring_sources:
		if record.role == "overlay_runtime_proof": proof = record.sha256
	_check(family + " pins its runtime proof once", text.count(proof) == 1)
	for predecessor: String in renewal.predecessors:
		_check(family + " predecessor differs only in its runtime proof",
			text.replace(proof, PREDECESSOR_PROOFS.get(predecessor, "")).sha256_text() == predecessor)
		_check(family + " accepts its predecessor", Lineage.same_model(family, predecessor, renewal.current))
		_check(family + " lineage never runs backwards", not Lineage.same_model(family, renewal.current, predecessor))
		_check(family + " lineage ends with the next model", not Lineage.same_model(family, predecessor, "c".repeat(64)))


func _test_saved_build(family: String) -> void:
	var predecessor: String = Lineage.RENEWALS[family].predecessors[0]
	var store_root := "user://workshop_lineage_%s_%d" % [family, Time.get_ticks_usec()]
	var bytes := FileAccess.get_file_as_bytes(Catalog.entry(family).data)
	var bindings: Dictionary = Store._resolve_customization_bindings(family).bindings
	var profile: Dictionary = Profile.defaults(bindings)
	profile.paint = [{"slot": bindings.paint_slots[0].id, "color": "#327DE8FF", "pattern": "solid", "accent": "none"}]
	profile.lighting = Profile.LightingProfile.preset("neon_rgb")
	var saved: Dictionary = Store.save_variant("Lineage", family, bytes, Compiler.defaults(), "", store_root, {}, {}, -1, profile)
	_check(family + " fixture saves", saved.ok, str(saved.errors))
	if not saved.ok: return
	var id: String = saved.variant.id
	# Give the record the pins it would have carried before the renewal.
	var old_bindings := bindings.duplicate(true)
	old_bindings.model_manifest_sha256 = predecessor
	old_bindings.slots_sha256 = Profile.bindings_sha256(old_bindings)
	_write_pins(store_root, id, predecessor, Profile.defaults(old_bindings).binding)
	var before := FileAccess.get_file_as_bytes(_revision(store_root, id))
	var variant: Dictionary = Store.load_variant(id, store_root).variant
	_check(family + " saved build keeps its original pins", variant.workshop_descriptor.presentation.model_manifest_sha256 == predecessor)
	_check(family + " saved model still verifies", Descriptor.verify_presentation(variant.workshop_descriptor).ok)
	_check(family + " saved build still finds its companion",
		Store._resolve_customization_bindings(family, variant.workshop_descriptor).ok)
	var proposal: Dictionary = Rebind.propose(variant.presentation_profile, bindings)
	_check(family + " saved appearance can be reviewed", proposal.ok, str(proposal.errors))
	if proposal.ok:
		_check(family + " review keeps the paint and lighting", proposal.profile.paint == variant.presentation_profile.paint
			and proposal.profile.lighting == variant.presentation_profile.lighting)
		var trial := _freeze(variant, proposal.profile)
		_check(family + " reviewed build flies", trial.ok, str(trial.errors))
		var stock := _freeze(saved.variant, profile)
		_check(family + " reviewed build flies the same aircraft",
			trial.ok and stock.ok and _aircraft_text(trial) == _aircraft_text(stock))
		_check(family + " trial builds the current model", trial.ok
			and trial.identity.presentation.model_manifest_sha256 == Lineage.RENEWALS[family].current)
	var stock_lighting: Dictionary = Rebind.propose_stock_lighting(variant.presentation_profile, bindings)
	_check(family + " saved build can move to stock lighting", stock_lighting.ok, str(stock_lighting.errors))
	_check(family + " saved file is untouched", FileAccess.get_file_as_bytes(_revision(store_root, id)) == before)
	# Any other manifest is a different model.
	_write_pins(store_root, id, "d".repeat(64), Profile.defaults(old_bindings).binding)
	variant = Store.load_variant(id, store_root).variant
	_check(family + " unknown manifest is still refused", not Descriptor.verify_presentation(variant.workshop_descriptor).ok
		and not Store._resolve_customization_bindings(family, variant.workshop_descriptor).ok
		and not _freeze(variant, profile).ok)
	_check(family + " fixture cleans up", Store.delete_variant(id, store_root).ok)


func _freeze(variant: Dictionary, profile: Dictionary) -> Dictionary:
	return Trial.freeze({base_id = variant.base_id, base_bytes = variant.base_bytes, recipe = variant.recipe,
		workshop_descriptor = variant.workshop_descriptor, dependencies = variant.dependencies,
		compiler_version = variant.compiler_version, variant_id = variant.id, variant_revision = variant.revision,
		presentation_profile = profile})


## The complete compiled aircraft without the trial ID, which also covers the saved descriptor's pins.
func _aircraft_text(trial: Dictionary) -> String:
	return (trial.raw_bytes as PackedByteArray).get_string_from_utf8().replace(str(trial.identity.trial_id), "")


func _revision(store_root: String, id: String) -> String:
	return store_root.path_join(id).path_join("revisions/00000001.json")


func _write_pins(store_root: String, id: String, manifest: String, binding: Dictionary) -> void:
	var record: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(_revision(store_root, id)))
	record.workshop_descriptor.presentation.model_manifest_sha256 = manifest
	record.presentation_profile.binding = binding
	var file := FileAccess.open(_revision(store_root, id), FileAccess.WRITE)
	file.store_string(JSON.stringify(record, "\t", true, true) + "\n")
	file.close()


func _check(label: String, passed: bool, detail := "") -> void:
	_checks += 1
	if not passed:
		_failures += 1
		printerr("FAIL ", label, ": ", detail)
