## DT-MAC-12. Fixed-camera diagnostic for the installed controller.
## Samples its existing reply on the main thread. No presenter calls or manual producer toggles.
extends SceneTree

const Trial := preload("res://render/frame_generation.gd")
const Reconstruction := preload("res://render/reconstruction.gd")
const DURATION_US := 24_000_000
const REQUIRED_US := 10_000_000
const MAX_SAMPLE_GAP_US := 250_000
const MAX_ROWS := 384


func _initialize() -> void:
	_run.call_deferred()


func _finish(ok: bool, reason: String, details := {}) -> void:
	print("FG_SMOKE ", JSON.stringify({"ok": ok, "reason": reason, "details": details,
		"scope": "installed_controller_continuity_only"}))
	quit(0 if ok else 1)


func _summary(rows: Array[Dictionary]) -> Dictionary:
	var best := 0
	var tail := 0
	var start := -1
	var previous := {}
	var changes := 0
	var last_known_link := 0
	var generated_progress := 0
	var real_progress := 0
	var tail_generated := 0
	var tail_real := 0
	var failures := 0
	for row in rows:
		if not row.healthy:
			failures += 1
		var valid: bool = row.candidate and row.healthy and row.link > 0 and row.observer > 0 and row.source > 0 \
				and row.real >= 0 and row.generated >= 0 and row.reply > 0
		var continuous := false
		var known := int(row.get("controller_link", row.link))
		if known > 0:
			if last_known_link > 0 and known != last_known_link:
				changes += 1
			last_known_link = known
		if not previous.is_empty():
			var elapsed := int(row.us) - int(previous.us)
			if row.link == previous.link and row.link > 0 and row.source == previous.source and row.source > 0 \
					and row.observer == previous.observer and row.observer > 0 \
					and previous.real >= 0 and previous.generated >= 0 and row.generated >= 0 and row.real >= 0 \
					and previous.reply > 0 and row.reply > previous.reply and elapsed > 0 and elapsed <= MAX_SAMPLE_GAP_US:
				if row.real >= previous.real and row.generated >= previous.generated:
					real_progress += int(row.real) - int(previous.real)
					generated_progress += int(row.generated) - int(previous.generated)
					continuous = row.real > previous.real
		if not valid:
			start = -1
		elif not continuous or start < 0:
			start = int(row.us)
		if start < 0 or start == int(row.us):
			tail_generated = 0
			tail_real = 0
		else:
			tail_generated += int(row.generated) - int(previous.generated)
			tail_real += int(row.real) - int(previous.real)
		tail = int(row.us) - start if start >= 0 else 0
		best = maxi(best, tail)
		previous = row
	return {"longest_us": best, "tail_us": tail, "link_changes": changes, "rows": rows.size(),
		"within_source_real_delta": real_progress, "within_source_generated_delta": generated_progress,
		"tail_real_delta": tail_real, "tail_generated_delta": tail_generated,
		"unhealthy_samples": failures, "stable": tail >= REQUIRED_US and failures == 0}


func _self_test() -> void:
	var rows: Array[Dictionary] = []
	for i in 121:
		rows.append({"us": i * 100000, "reply": i + 1, "observer": 1, "source": 1, "link": 1,
			"real": i * 6, "generated": 0, "candidate": true, "healthy": true})
	var pass_control := _summary(rows)
	var ok: bool = pass_control.stable and pass_control.within_source_generated_delta == 0 \
			and pass_control.tail_real_delta == 720 and pass_control.tail_generated_delta == 0
	for key in ["link", "observer", "source", "real", "reply", "us", "healthy", "candidate"]:
		var copy: Array[Dictionary] = rows.duplicate(true)
		if key in ["candidate", "healthy"]:
			copy[60][key] = false
		elif key == "us":
			copy[60][key] += 180000
		else:
			copy[60][key] = 0
		ok = ok and not _summary(copy).stable
	var lost: Array[Dictionary] = rows.duplicate(true)
	lost[60].generated = -1
	lost[60].real = -1
	var missing := _summary(lost)
	ok = ok and not missing.stable and missing.within_source_generated_delta == 0 and missing.within_source_real_delta == 708
	var split: Array[Dictionary] = rows.duplicate(true)
	for i in split.size():
		split[i].generated = mini(i, 10)
		split[i].candidate = i != 10
	var earlier := _summary(split)
	ok = ok and earlier.stable and earlier.within_source_generated_delta == 10 and earlier.tail_generated_delta == 0
	split[120].generated = 15
	var later := _summary(split)
	ok = ok and later.stable and later.tail_generated_delta == 5 and later.tail_real_delta == 654
	rows[120].candidate = false
	ok = ok and not _summary(rows).stable
	_finish(ok, "reducer_self_test", {"native": false, "cases": 13})


func _run() -> void:
	if OS.get_cmdline_user_args().has("--self-test"):
		_self_test()
		return
	if OS.get_name() != "macOS" or DisplayServer.get_name() == "headless" \
			or RenderingServer.get_current_rendering_method() != "forward_plus" \
			or RenderingServer.get_current_rendering_driver_name() != "metal":
		_finish(false, "requires_windowed_macos_forward_plus_metal")
		return
	for flag in ["OPENRC_METALFX_TRIAL", "OPENRC_METALFX_DISPLAY_LINK", "OPENRC_METALFX_FRAME_GENERATION"]:
		if OS.get_environment(flag) != "1":
			_finish(false, "missing_" + flag)
			return
	for flag in ["OPENRC_METALFX_DISPLAY_LINK_PROBE", "OPENRC_METALFX_PRESENT_ADAPTER_PROBE",
			"OPENRC_METALFX_ALPHA_QUALIFICATION", "OPENRC_METALFX_ALPHA_DIAGNOSTICS"]:
		if OS.get_environment(flag) == "1":
			_finish(false, "conflicting_" + flag)
			return
	for method: String in Trial.REQUIRED_API:
		if not RenderingServer.has_method(method):
			_finish(false, "missing_" + method)
			return
	if Engine.max_fps != 60 or OS.get_environment("OPENRC_RECONSTRUCTION") != "metalfx_temporal_quality":
		_finish(false, "requires_60_cap_and_temporal_quality")
		return
	var background := WorldEnvironment.new()
	background.environment = Environment.new()
	background.environment.background_mode = Environment.BG_COLOR
	background.environment.background_color = Color(0.06, 0.09, 0.17)
	background.environment.tonemap_mode = Environment.TONE_MAPPER_LINEAR
	root.add_child(background)
	var camera := Camera3D.new()
	camera.position = Vector3(0, 0, 4)
	root.add_child(camera)
	camera.make_current()
	var box := MeshInstance3D.new()
	box.mesh = BoxMesh.new()
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.albedo_color = Color(0.85, 0.35, 0.08)
	box.material_override = material
	root.add_child(box)
	Reconstruction.apply(root, Reconstruction.startup_config())
	var config: Dictionary = root.get_meta(Trial.RECONSTRUCTION_META, {})
	if config.get("provider") != "metalfx_temporal" or not is_equal_approx(root.scaling_3d_scale, 2.0 / 3.0):
		_finish(false, "temporal_quality_unavailable")
		return
	var controller: Node = Trial.install(root)
	if controller == null:
		_finish(false, "install_failed")
		return
	var rows: Array[Dictionary] = []
	var began := Time.get_ticks_usec()
	var prior_poll := -1
	var old_source := -1
	var next_progress := 1_000_000
	while Time.get_ticks_usec() - began < DURATION_US:
		await process_frame
		box.position.x = 0.65 * sin((Time.get_ticks_usec() - began) / 500000.0)
		await RenderingServer.frame_post_draw
		# Sample when the policy polls or the observed source changes, including empty replies.
		var poll := int(controller.get("_next_poll"))
		var source := int(controller.get("_source_epoch"))
		if prior_poll == poll and old_source == source:
			continue
		prior_poll = poll
		old_source = source
		if rows.size() >= MAX_ROWS:
			controller.call("shutdown")
			_finish(false, "sample_overflow")
			return
		var app: Dictionary = root.get_meta(Trial.STATUS_META, {})
		var status: Dictionary = controller.get("_present_value")
		var decision: Dictionary = status.get("decision", {})
		var reply := int(controller.get("_present_value_sent_at"))
		var now := Time.get_ticks_usec()
		var healthy: bool = not Trial._present_failure_process_latched and not Trial._present_unresolved_process_latched
		var candidate: bool = controller.get("_composition_on") == true and controller.get("_producer_on") == true \
				and controller.get("_present_generation") == status.get("generation", 0) \
				and app.get("attempt_renderer_gated_composition") == true and controller.call("_present_active", now) == true \
				and int(status.get("real_os_presented", -1)) >= 0 and int(status.get("generated_os_presented", -1)) >= 0
		rows.append({"us": now - began, "source": source, "link": int(status.get("generation", 0)),
			"controller_link": int(controller.get("_present_generation")),
			"observer": int(app.get("observer_generation", 0)), "reply": reply,
			"producer": controller.get("_producer_on"), "composition": controller.get("_composition_on"),
			"real_rate": app.get("real_fps"), "state": app.get("state"),
			"candidate": candidate, "healthy": healthy, "reason": str(app.get("reason", "missing")),
			"real": int(status.get("real_os_presented", -1)), "generated": int(status.get("generated_os_presented", -1)),
			"accepted": status.get("accepted_pair_candidates"), "requested": status.get("generated_present_requested"),
			"unresolved": status.get("generated_unresolved"), "last_frame": status.get("last_presented_frame"),
			"considered": decision.get("considered"), "proof_rejected": decision.get("proof_rejected"),
			"cadence_rejected": decision.get("cadence_rejected"), "deadline_rejected": decision.get("deadline_rejected"),
			"decision_epoch": decision.get("epoch"), "warm_count": decision.get("warm_count"),
			"interval": decision.get("real_interval"), "decision_period": decision.get("display_period"),
			"blocked": int(status.get("blocked_source_epoch", 0)), "period": status.get("display_period_seconds"),
			"width": status.get("last_admitted_drawable_width"), "height": status.get("last_admitted_drawable_height")})
		# Retain a coarse last observation in the checked log if drawing stops.
		if now - began >= next_progress:
			print("FG_PROGRESS ", JSON.stringify(rows.back()))
			next_progress = now - began + 1_000_000
	var ended := Time.get_ticks_usec() - began
	controller.call("shutdown")
	for row in rows:
		print("FG_SAMPLE ", JSON.stringify(row))
	var summary := _summary(rows)
	if rows.is_empty() or ended - int(rows.back().us) > MAX_SAMPLE_GAP_US:
		summary["stable"] = false
	summary["native"] = true
	summary["window"] = str(DisplayServer.window_get_size())
	summary["cap"] = Engine.max_fps
	if summary.stable:
		_finish(true, "controller_continuity_observed", summary)
	else:
		_finish(false, "controller_continuity_unproven", summary)
