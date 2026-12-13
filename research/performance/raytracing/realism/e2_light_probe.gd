## Compare native predictions with the live GDScript slot policy.
extends SceneTree

const Lights := preload("res://render/ray_tracing/light_selection.gd")


func _initialize() -> void:
	var out := ""
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--out="):
			out = arg.trim_prefix("--out=")
	var audit := Lights.SlotAudit.new()
	if out.is_empty() or not RenderingServer.has_method(audit.PLAN):
		quit(2)
		return
	audit.engine = RenderingServer.callv
	var rng := RandomNumberGenerator.new()
	rng.seed = 240
	var view := Lights.view_volume(Transform3D.IDENTITY, 50.0, 16.0 / 9.0)
	var unchanged := true
	for managed in [true, false]:
		for limit in [0, 1, 4, 7, 8, 16, 32, 64]:
			var previous := []
			for frame in 128:
				var candidates := []
				for i in frame % 49:
					var position := Vector3(rng.randi_range(-4, 4), 1, -rng.randi_range(1, 34))
					if frame % 8 == 0:
						position = Vector3.FORWARD
					candidates.append({"position": position, "id": str(i % 23), "active": rng.randi() % 9 != 0,
							"kind": rng.randi() % Lights.Kind.size(), "energy": float(rng.randi() % 5),
							"range": 20.0 if i % 3 else 0.0})
				var target := Vector3(1, 2, -10)
				var control := Lights.select_ranked(candidates, target, Vector3.ZERO, previous, limit, managed, view, frame % 2 == 0)
				var observed := Lights.select_ranked(candidates, target, Vector3.ZERO, previous, limit, managed, view, frame % 2 == 0, audit)
				unchanged = unchanged and control == observed
				previous = control.ids
	var invalid := 0
	for rows in [[1], [[]], [[1, "id", NAN, 1.0, false]], [[-1, "id", 1.0, 0.0, true]]]:
		var result: PackedInt32Array = RenderingServer.call(audit.PLAN, rows, 8, false)
		if result.is_empty():
			invalid += 1
	var info := audit.describe()
	info.rejected = invalid
	info.unchanged = unchanged
	info.ok = unchanged and invalid == 4 and audit.comparisons == 2048 and audit.selected > 0 and audit.errors == 0
	var file := FileAccess.open(out, FileAccess.WRITE)
	if file == null:
		quit(2)
		return
	file.store_string(JSON.stringify(info,"  ")+"\n")
	file.close()
	print("E2a ", info)
	quit(0 if info.ok else 1)
