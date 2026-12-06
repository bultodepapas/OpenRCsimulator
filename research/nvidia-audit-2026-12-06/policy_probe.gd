extends SceneTree
## Audit counterexamples: observations of existing policies, not repaired behavior.

const RendererPreference := preload("res://app_state/renderer_preference.gd")
const HighGraphics := preload("res://render/high_graphics_profile.gd")
const UpdateCheck := preload("res://app_state/update_check.gd")
const Calibration := preload("res://render/auto_calibration.gd")


func _initialize() -> void:
	RendererPreference.override_path = "user://absent-audit-renderer.cfg"
	var facts := {os = "Windows", arm64 = false, headless = false, template = true,
		cli_renderer = false, session_method = "forward_plus", project_standard = "forward_plus",
		build = "audit-fixture", adapter = "NVIDIA GeForce RTX 3090", pixels = 1920 * 1080}
	var state := {mode = "standard", renderer = "", standard_method = "",
		high_blocked_build = "", auto_trial_build = ""}
	var decision := RendererPreference.plan(facts, state)
	var restart := HighGraphics.restart_arguments("standard", false, "")
	var tag := "v9.9.9"
	var ordinary := "openrc-simulator-" + tag + "-windows-x86_64.zip"
	# Illustrative distinct flavor; the current repository defines no NVIDIA asset suffix.
	var nvidia := "openrc-simulator-" + tag + "-windows-nvidia-x86_64.zip"
	var release := {tag_name = tag, draft = false, prerelease = false, assets = [
		{name = ordinary, size = 100, browser_download_url = "https://github.com/bultodepapas/OpenRCsimulator/releases/download/" + tag + "/" + ordinary},
		{name = nvidia, size = 200, browser_download_url = "https://github.com/bultodepapas/OpenRCsimulator/releases/download/" + tag + "/" + nvidia}]}
	var selected := UpdateCheck.newest([release], UpdateCheck.parse_version("v0.1.0"))
	var platform := UpdateCheck.platform_key("Windows", "x86_64")
	var measured := {pixels = 1920 * 1080, render_pixels = 1920 * 1080, msaa_3d = 0, provider = "native"}
	var other := {pixels = 1920 * 1080, render_pixels = 1920 * 1080, msaa_3d = 0, provider = "dlss"}
	var cases := {
		"standard_with_forward_plus_base": {facts = facts, state = state, decision = decision,
			observed = decision.profile == "standard" and not decision.write and not decision.restart},
		"standard_restart_with_forward_plus_base": {arguments = Array(restart),
			observed = restart == PackedStringArray(["--rendering-method", "forward_plus"])},
		"update_flavor_not_represented": {platform = platform, packages = selected.packages,
			observed = selected.packages.size() == 1 and selected.packages[platform].name == ordinary},
		"calibration_provider_collision": {measured = measured, current = other,
			observed = Calibration.workload_matches(measured, other)
				and Calibration._attempt_key("NVIDIA GeForce RTX 3090", "forward_plus", 1920 * 1080, measured)
				== Calibration._attempt_key("NVIDIA GeForce RTX 3090", "forward_plus", 1920 * 1080, other)}
	}
	var observed := 0
	for value: Dictionary in cases.values():
		observed += int(value.observed)
	print("NV_AUDIT_JSON " + JSON.stringify({engine = Engine.get_version_info().string,
		mode = "headless_policy_counterexamples_no_gpu", cases = cases}))
	print("NV_AUDIT_PROBE checks=%d observed=%d" % [cases.size(), observed])
	quit(0 if observed == cases.size() else 1)
