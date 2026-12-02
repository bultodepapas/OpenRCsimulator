# AS-VF: compare presentation CPU cost and exact poses on two production rigs.
# Supply the previous linkage script with --reference=<absolute.gd> and --out=<json>.
# Headless component timings do not measure rendered frame rate.
extends SceneTree

const Builder := preload("res://render/airplane.gd")
const Importer := preload("res://aircraft/imported_model.gd")
const Linkage := preload("res://aircraft/extra_300_electric_linkage.gd")
const ITERATIONS := 6000
const ROUNDS := 7


func _initialize() -> void:
	_run.call_deferred()


func _commands() -> Array[Dictionary]:
	var commands: Array[Dictionary] = [{}]
	for degrees: float in [0.000001, -0.000001, 0.000009, -0.000009, 0.000011, -0.000011, 0.0]:
		commands.append({aileron_left = degrees, aileron_right = degrees, elevator = degrees, rudder = degrees})
	# Mixed, independently moving controls, travel limits, clamping and neutral.
	for i in 1024:
		commands.append({aileron_left = 40.0 * sin(i * 0.071),
			aileron_right = 40.0 * cos(i * 0.037), elevator = 45.0 * sin(i * 0.043),
			rudder = 45.0 * cos(i * 0.059)})
	commands.append({})
	return commands


func _run() -> void:
	var reference_path := ""
	var out := ""
	for arg: String in OS.get_cmdline_user_args():
		if arg.begins_with("--reference="): reference_path = arg.trim_prefix("--reference=")
		if arg.begins_with("--out="): out = arg.trim_prefix("--out=")
	if reference_path.is_empty() or out.is_empty():
		push_error("Supply --reference=<previous linkage.gd> and --out=<new.json>")
		quit(1)
		return
	var reference := load(reference_path) as Script
	var before: Dictionary = Builder.build("extra-300-electric")
	var after: Dictionary = Builder.build("extra-300-electric")
	if reference == null or before.is_empty() or after.is_empty():
		push_error("Could not load the reference or production models")
		quit(1)
		return
	before.erase(Linkage.KEY)
	if not reference.bind(before):
		push_error("Reference did not bind the production rig")
		quit(1)
		return
	var binding := {reference = _bind_cost(reference, before), candidate = _bind_cost(Linkage, after)}
	var source_before := var_to_bytes(after.data.linkage)
	var commands := _commands()
	var failures := 0
	var compared := 0
	for command: Dictionary in commands:
		Importer.apply_surfaces(before, command)
		Importer.apply_surfaces(after, command)
		reference.apply(before)
		Linkage.apply(after)
		for role: String in Linkage.ROLES:
			var original: Array = before[Linkage.KEY][role].targets
			var candidate: Array = after[Linkage.KEY][role].targets
			for i in original.size():
				compared += 1
				if original[i].node.transform != candidate[i].node.transform:
					failures += 1
		# Repeated inputs must keep those same exact poses.
		Linkage.apply(after)
	if source_before != var_to_bytes(after.data.linkage): failures += 1
	var results := {}
	for mode: String in ["held", "moving"]:
		var tape: Array = [commands[20]] if mode == "held" else commands
		var baseline: Array[float] = []
		var candidate: Array[float] = []
		# Alternate order to limit warm-up and drift bias; discard the first round.
		for round_index in ROUNDS + 1:
			for index in 2:
				var use_reference := (round_index + index) % 2 == 0
				var model: Dictionary = before if use_reference else after
				var implementation: Script = reference if use_reference else Linkage
				var elapsed := 0
				for i in ITERATIONS:
					Importer.apply_surfaces(model, tape[i % tape.size()])
					var start := Time.get_ticks_usec()
					implementation.apply(model)
					elapsed += Time.get_ticks_usec() - start
				if round_index > 0:
					var samples: Array[float] = baseline if use_reference else candidate
					samples.append(float(elapsed) / ITERATIONS)
		baseline.sort()
		candidate.sort()
		results[mode] = {reference_us = baseline[ROUNDS / 2], candidate_us = candidate[ROUNDS / 2],
			reference_rounds_us = baseline, candidate_rounds_us = candidate}
	var evidence := {schema = "openrc-extra-linkage-comparison-v1", engine = Engine.get_version_info(),
		os = OS.get_name(), cpu = OS.get_processor_name(), scope = "headless linkage apply only; not frame rate",
		reference_sha256 = FileAccess.get_sha256(reference_path),
		candidate_sha256 = FileAccess.get_sha256("res://aircraft/extra_300_electric_linkage.gd"),
		asset_sha256 = FileAccess.get_sha256("res://assets/aircraft/extra-300-electric/extra-300-electric.glb"),
		pose_comparisons = compared, failures = failures, iterations_per_round = ITERATIONS,
		rounds = ROUNDS, binding = binding, timings = results}
	var file := FileAccess.open(out, FileAccess.WRITE)
	if file == null:
		push_error("Could not write evidence: " + out)
		failures += 1
	else:
		file.store_string(JSON.stringify(evidence, "\t") + "\n")
	before.root.free()
	after.root.free()
	print("EXTRA_LINKAGE_COMPARE %d exact poses, %d failures; %s" % [compared, failures, JSON.stringify(results)])
	quit(1 if failures else 0)


func _bind_cost(implementation: Script, model: Dictionary) -> Dictionary:
	var elapsed: Array[int] = []
	var retained: Array[int] = []
	for i in 9:
		model.erase(Linkage.KEY)
		var memory_before := OS.get_static_memory_usage()
		var start := Time.get_ticks_usec()
		var ok: bool = implementation.bind(model)
		var usec := Time.get_ticks_usec() - start
		var bytes_added := OS.get_static_memory_usage() - memory_before
		assert(ok)
		if i > 0:
			elapsed.append(usec)
			retained.append(bytes_added)
	elapsed.sort()
	retained.sort()
	return {median_us = elapsed[4], median_retained_bytes = retained[4],
		memory_scope = "Godot static allocation delta for binding one existing rig", rounds = 8}
