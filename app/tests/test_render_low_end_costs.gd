# 2026-12-10 GPU audit (UHD 630 in-session A/B): idle smoke pools are not drawn, and Low scene detail drops the two
# measured costs whose visual role is minor there: the smoke depth fade (soft particles) and the classic cirrus deck.
# Run: godot --headless --path . --script res://tests/test_render_low_end_costs.gd
extends SceneTree

const SceneDetail := preload("res://render/scene_detail.gd")
const Smoke := preload("res://render/smoke/exhaust.gd")
const Atmosphere := preload("res://render/atmosphere.gd")

var _checks := 0
var _failed := 0


func _check(label: String, ok: bool, detail := "") -> void:
	_checks += 1
	if ok:
		print("ok   ", label)
	else:
		_failed += 1
		printerr("FAIL %s %s" % [label, detail])


func _initialize() -> void:
	_profiles()
	_idle_pools_hidden()
	_fade_follows_detail()
	_cirrus_follows_detail()
	SceneDetail.set_preference("")
	print("Render low-end costs: %d checks, %d failed" % [_checks, _failed])
	quit(1 if _failed else 0)


func _profiles() -> void:
	for level: String in SceneDetail.LEVELS:
		var low := level == "low"
		_check(level + " soft particles " + ("off" if low else "on"), SceneDetail.soft_particles(level) == not low)
		_check(level + " cirrus " + ("off" if low else "on"), SceneDetail.sky_cirrus(level) == not low)


func _anchor() -> Dictionary:
	return {position = Vector3(0, 0, -0.3), direction = Vector3(0, 0, -1), radius_m = 0.004, kind = "glow_prop", pump = true}


func _idle_pools_hidden() -> void:
	var smoke: Node3D = Smoke.new()
	get_root().add_child(smoke)
	_check("configure", smoke.configure(_anchor()))
	_check("new pools start hidden", not smoke.exhaust.visible and not smoke.pump.visible)
	var pose := Transform3D.IDENTITY
	smoke.advance(0.0, pose, "glow_prop", 7000, 2000, 12000, 0.5, Vector3.ZERO, 0.0)
	_check("priming reset leaves the pools hidden", not smoke.exhaust.visible and not smoke.pump.visible)
	var t := 0.0
	for step in 6:
		t += 1.0 / 30.0
		smoke.advance(t, pose, "glow_prop", 7000, 2000, 12000, 0.5, Vector3.ZERO, 0.0)
	_check("a running engine shows its exhaust", smoke.exhaust.visible and smoke.exhaust.emitting)
	_check("an unused pump pool stays hidden", not smoke.pump.visible)
	var stopped_at := t
	var hidden_at := -1.0
	var shown_while_residual := true
	while t < stopped_at + Smoke.EXHAUST_LIFE + 0.5:
		t += 0.05
		smoke.advance(t, pose, "glow_prop", 7000, 2000, 12000, 0.5, Vector3.ZERO, 0.0, false)
		if t - stopped_at <= Smoke.EXHAUST_LIFE and not smoke.exhaust.visible:
			shown_while_residual = false
		if hidden_at < 0.0 and not smoke.exhaust.visible:
			hidden_at = t - stopped_at
	_check("residual puffs stay drawn for their whole lifetime", shown_while_residual)
	_check("the pool hides once its last puff has expired", hidden_at > Smoke.EXHAUST_LIFE
		and hidden_at <= Smoke.EXHAUST_LIFE + Smoke.MAX_INTERVAL + 0.06, "hidden after %.2f s" % hidden_at)
	smoke.reset()
	_check("reset hides both pools", not smoke.exhaust.visible and not smoke.pump.visible)
	smoke.free()


func _fade(level: String) -> bool:
	SceneDetail.set_preference(level)
	var smoke: Node3D = Smoke.new()
	smoke.configure(_anchor())
	var material := (smoke.exhaust.draw_pass_1 as QuadMesh).material as StandardMaterial3D
	var enabled := material.proximity_fade_enabled
	smoke.free()
	return enabled


func _fade_follows_detail() -> void:
	_check("Low builds hard-edged smoke (no depth read)", not _fade("low"))
	_check("High keeps the smoke depth fade", _fade("high"))


func _cirrus(level: String) -> float:
	SceneDetail.set_preference(level)
	var material := Atmosphere.sky_material()
	return float(material.get_shader_parameter("cirrus_strength"))


func _cirrus_follows_detail() -> void:
	_check("Low omits the classic cirrus deck", _cirrus("low") == 0.0, str(_cirrus("low")))
	var high := _cirrus("high")
	_check("High keeps the classic cirrus deck", high > 0.0, str(high))
