## VQ-RTL-L1/L2/A4/L6a. Exercise the evidence checks without renderer claims.
extends SceneTree

const Probe := preload("wing_light_probe.gd")
const Horizon := preload("h4b_horizon_probe.gd")
const Session := preload("res://render/ray_tracing/flight_session.gd")
var _failed := 0
var _checked := 0


func _expect(label: String, ok: bool) -> void:
	_checked += 1
	if not ok:
		_failed += 1
		printerr(label)


func _terrain_scans() -> void:
	var scan := Horizon.TerrainScan.new()
	scan.require_terrain = true
	var binding := {"ready": PackedByteArray([0, 1, 1]), "terrain": PackedByteArray([1, 1]),
		"bytes": 322560, "generation": 15, "lit": 2}
	scan.frames.first_7 = {"generation": 15, "instances": 2, "ids": PackedInt32Array([1, 2]).to_byte_array()}
	scan.bindings.first_7 = binding
	var first := {}
	_expect("return teleport sees both sectors", scan.check_scan("first_7", first, 0)
		and first.unmapped == 0 and first.unbacked == 0 and first.generation == 15)
	for change in [{"generation": 14}, {"ready": PackedByteArray([0, 0, 1])}, {"terrain": PackedByteArray([1, 0])}]:
		scan.failure = ""
		scan.bindings.first_7 = binding.merged(change, true)
		_expect("reject first draw " + str(change), not scan.check_scan("first_7", {}, 0))
	scan.failure = ""
	scan.contact = Horizon.TerrainScan.Contact.new()
	scan.bindings.first_7 = binding.merged({"terrain": PackedByteArray([1, 0])}, true)
	var rejected := {}
	_expect("contact comparison retains the bad draw for final failure", scan.check_scan("first_7", rejected, 0)
		and rejected.unmapped == 1 and scan.rejected == PackedStringArray(["first_7"]))
	scan.bindings.first_7 = binding
	scan.frames.first_7.ids = PackedInt32Array([1, 0]).to_byte_array()
	_expect("origin has only the near disc", scan.check_scan("first_7", {}, 1))
	_expect("same gap fails after teleport", not scan.check_scan("first_7", {}, 0))


func _tower_contact() -> void:
	var row := {"surface":0, "material":"field", "terrain":false, "stride":32}
	var hit := {"hits":1, "normals":1}
	var owners := [{"surface":0, "material":"field", "path":"sector", "shader":"res://render/ground.gdshader"}]
	_expect("tower needs its own clipmap even with edges",
		not Horizon.TerrainScan.Contact.check_hit(row, hit, owners, true).is_empty())
	_expect("control does not require a clipmap",
		Horizon.TerrainScan.Contact.check_hit(row, hit, owners, false).is_empty())
	row.terrain = true
	_expect("current tower ground binding", Horizon.TerrainScan.Contact.check_hit(row, hit, owners, true).is_empty())
	row.terrain = false
	owners[0].shader = ""
	_expect("solid footing needs no clipmap", Horizon.TerrainScan.Contact.check_hit(row, hit, owners, true).is_empty())


func _initialize() -> void:
	_terrain_scans()
	_tower_contact()
	var flags := {"lit": 200, "raw": 712, "filtered": 1736, "three": 1736, "rotated": 1736, "fallback": 1736}
	var windows := 0
	for tick in range(0, 3361, 4):
		if Probe.Flight.in_window(tick):
			windows += 1
	_expect("three 17-draw review windows", windows == 51 and not Probe.Flight.in_window(2436))
	_expect("all three centres", Probe.Flight.in_window(1920) and Probe.Flight.in_window(2400) and Probe.Flight.in_window(2880))
	var partial := {
		"enabled": true, "active": true, "engine_scene": true, "engine_shadow_ownership": true,
		"engine_error": "", "blas_failed": 0, "surface_table_available": true, "material_probe_result": "ready",
		"specular_samples": 1, "specular_range": 2.5, "specular_max_roughness": 0.25,
		"specular_hit_color": true, "specular_strength": 1.0, "ambient_range": 5.0, "ambient_strength": 1.0,
		"field_budget": "", "frame_index": 0, "material_probe_generation": 17, "material_probe_attempt": 17,
		"tlas_instances": 42, "material_probe_count": 42, "surface_table_count": 42, "lit_instances": 30,
		"surface_table_reason": "lit_partial", "lit_reflection_only": 1, "traced_instances": 35,
	}
	for arm: String in flags:
		var three := arm in ["three", "rotated"]
		var status := partial.merged({"debug_flags": flags[arm], "samples": 4 if three else 16,
			"ambient_samples": 3 if three else 4, "quad_azimuth": arm in ["rotated", "fallback"]})
		_expect(arm + " backed and packed spans", Probe.Flight.check_terms(arm, status, 16).is_empty())
		_expect(arm + " stale", not Probe.Flight.check_terms(arm, status, 17).is_empty())
		status.surface_table_reason = "lit_ready"
		_expect(arm + " misreported ready", not Probe.Flight.check_terms(arm, status, 16).is_empty())
		status.lit_instances = 42
		_expect(arm + " all backed", Probe.Flight.check_terms(arm, status, 16).is_empty())
		if arm != "raw":
			var expanded := Session.comparison_args({"rt_realism": "lit" if arm == "lit" else "diffuse"}, true)
			_expect(arm + " near field", expanded.rt_debug_flags == flags[arm] and expanded.rt_field == "on" \
				and expanded.rt_specular_range == 2.5)
		for key: String in status:
			var missing := status.duplicate()
			missing.erase(key)
			_expect(arm + " missing " + key, not Probe.Flight.check_terms(arm, missing, 16).is_empty())
	var fallback := partial.merged({"debug_flags": 1736, "samples": 16, "ambient_samples": 4, "quad_azimuth": true})
	for mutation in [{"ambient_samples": 3}, {"quad_azimuth": false}, {"samples": 4}]:
		_expect("fallback " + str(mutation), not Probe.Flight.check_terms("fallback", fallback.merged(mutation, true), 16).is_empty())
	var rotated := partial.merged({"debug_flags": 1736, "samples": 4, "ambient_samples": 3, "quad_azimuth": true})
	for mutation in [{"debug_flags": 1738}, {"debug_flags": 712}, {"debug_flags": 3389128}, {"quad_azimuth": false},
			{"frame_index": 1}, {"ambient_samples": 4}, {"specular_range": 100.0}, {"field_budget": "both"},
			{"material_probe_attempt": 18}, {"surface_table_count": 41}, {"material_probe_result": "upload_failed"},
			{"engine_shadow_ownership": false}, {"lit_reflection_only": 0}, {"lit_instances": 0}]:
		_expect(str(mutation), not Probe.Flight.check_terms("rotated", rotated.merged(mutation, true), 16).is_empty())
	var draw := rotated.merged({"pose": "view and lighting", "tick": 1920, "pending_builds": 0})
	var source: Dictionary = JSON.parse_string(JSON.stringify(draw.merged({"debug_flags": 200, "samples": 16,
		"ambient_samples": 4, "quad_azimuth": false}, true)))
	_expect("same draw across profiles", Probe.Flight.match_draw(source, draw).is_empty())
	for mutation in [{"pose": "other"}, {"tick": 1916}, {"tlas_instances": 43}, {"lit_instances": 31},
			{"lit_reflection_only": 2}, {"pending_builds": 1}]:
		_expect(str(mutation), not Probe.Flight.match_draw(source, draw.merged(mutation, true)).is_empty())
	print("Wing light: ", _checked, " checks, ", _failed, " failed")
	quit(1 if _failed else 0)
