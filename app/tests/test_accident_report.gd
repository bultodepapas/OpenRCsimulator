# CR-32: report math labels, persistent terminal state, nonterminal input/focus, responsive bounds and details.
# Run: godot --headless --path . --script res://tests/test_accident_report.gd
extends SceneTree

const AccidentReport := preload("res://ui/accident_report.gd")
const Incident := preload("res://economy/incident.gd")
const UiDriver := preload("res://tests/ui_driver.gd")


class KeyProbe extends Node:
	var key_count := 0

	func _unhandled_input(event: InputEvent) -> void:
		if event is InputEventKey and event.pressed:
			key_count += 1


var _failures := 0
var _checks := 0
var _ui: RefCounted


func _initialize() -> void:
	root.size = Vector2i(1280, 720)
	root.content_scale_size = Vector2i(1280, 720)
	TranslationServer.set_locale("en")
	_ui = UiDriver.new(self)
	_run()


func _run() -> void:
	_layout_bounds()
	await _report_behavior()
	await _comparison_behavior()
	await _timber_parts_behavior()
	await _preview_scope_behavior()
	await _contact_readings()
	await _cost_plan_behavior()
	await _reveal_behavior()
	await _closed_before_focus()
	print("accident report: %d checks, %d failed" % [_checks, _failures])
	quit(1 if _failures > 0 else 0)


## Leaving for Home in the frame that opens the card must not focus a button outside the tree (an engine error, which the
## checked runner reports).
func _closed_before_focus() -> void:
	var view := AccidentReport.new()
	root.add_child(view)
	await _ui.settle()
	view.show_assessment({currency = "USD", complete = true, total_minor = 6000, known_subtotal_minor = 6000, low_minor = 6000,
		high_minor = 6000, outcome = "repair", incident_id = "closed-fixture", lines = [], assumptions = [], unresolved = []}, true)
	root.remove_child(view)
	await _ui.settle()
	_check("a card closed in the frame it opens takes no focus", root.gui_get_focus_owner() == null)
	view.free()


## CR-22e: a live terminal card waits a short beat, then counts its headline up to the exact text.
func _reveal_behavior() -> void:
	var view := AccidentReport.new()
	root.add_child(view)
	await _ui.settle()
	view.set_process(false) # Drive the presentation clock explicitly.
	var source := {currency = "USD", complete = true, total_minor = 6000, known_subtotal_minor = 6000,
		low_minor = 6000, high_minor = 6000, outcome = "repair", incident_id = "reveal-fixture",
		identity = {aircraft_id = "jensen-das-ugly-stik-60", incident_id = "reveal-fixture"},
		lines = [{id = "propeller", action = "replacement", quantity = 1, amount_minor = 6000}], assumptions = [], unresolved = []}
	var final_text: String = view._headline_state(source).amount
	var amount_label := view.find_child("ReportAmount", true, false) as Label
	view.show_assessment(source, true, true)
	_check("live terminal card is held for a short beat", not view._content_visible and not view._report_panel.visible)
	view._process(AccidentReport.REVEAL_DELAY_S * 0.5)
	_check("held card stays hidden before its beat", not view._content_visible)
	var newer := source.duplicate(true)
	newer.total_minor = 7000
	newer.known_subtotal_minor = 7000
	newer.high_minor = 7000
	view.show_assessment(newer, true, true)
	view._process(AccidentReport.REVEAL_DELAY_S)
	final_text = view._headline_state(newer).amount
	_check("held card opens with the newest value and starts its count-up", view._report_panel.visible
		and amount_label.text != final_text, amount_label.text)
	view._process(AccidentReport.COUNT_UP_S * 0.5)
	var middle := amount_label.text
	view._process(AccidentReport.COUNT_UP_S)
	_check("count-up passes through an intermediate amount and lands on the exact headline",
		middle != final_text and amount_label.text == final_text and view._count_up_elapsed < 0.0, "%s -> %s" % [middle, amount_label.text])
	view.show_assessment(newer, true, true)
	_check("an update to the visible card is immediate, without a second beat", view._reveal_pending.is_empty()
		and amount_label.text == final_text)
	view.clear_report()
	view.show_assessment(source, true, true)
	view.suspend(true)
	view._process(AccidentReport.REVEAL_DELAY_S * 2.0)
	_check("a paused flight holds the beat", not view._content_visible and not view._reveal_pending.is_empty())
	view.suspend(false)
	view.clear_report()
	view._process(AccidentReport.REVEAL_DELAY_S * 2.0)
	_check("restart cancels a held card", not view._content_visible and view._reveal_pending.is_empty())
	view.show_assessment(source, true)
	_check("tests and replays without animation show the exact card at once", view._report_panel.visible
		and amount_label.text == view._headline_state(source).amount)
	view.queue_free()
	await _ui.settle()


func _cost_plan_behavior() -> void:
	root.size = Vector2i(1920, 1080)
	root.content_scale_size = Vector2i(1920, 1080)
	var view := AccidentReport.new()
	root.add_child(view)
	await _ui.settle()
	var source := {currency = "USD", complete = true, total_minor = 6000, known_subtotal_minor = 6000,
		low_minor = 6000, high_minor = 7000, outcome = "repair", valuation_kind = "preview_game_parts_estimate",
		incident_id = "cost-ui-fixture", identity = {aircraft_id = "turbo-lumber-evolution", incident_id = "cost-ui-fixture"},
		costing_available = true, costing_mode = "diy", costing_error = "", purchase_package_id = "",
		purchase_options = [{id = "pnp-kit", label = "lumber_pnp_game_reference", total_minor = 6000}],
		selected_cost_plan = {financial_scope = "selected_estimate_not_realized_purchase"},
		lines = [{id = "plan-purchase-hiddenhash", action = "selected_purchase", quantity = 1, amount_minor = 6000,
			allocated_ids = ["wing_main:0"], overlap_ids = ["tail_servos:0"], surplus_ids = ["extra@motor_main/0"],
			provenance = "Authored game package. Merchant listing was backorder; game availability only."},
			{id = "unpriced-work", action = "repair_labor", amount_minor = null, labor_minutes = null}],
		assumptions = [], unresolved = []}
	var modes: Array[String] = []
	var packages: Array[String] = []
	view.costing_mode_requested.connect(func(mode: String) -> void: modes.append(mode))
	view.purchase_package_requested.connect(func(id: String) -> void: packages.append(id))
	view.show_assessment(source, true)
	await _ui.settle()
	_check("normal report offers trusted costing controls", view._cost_actions.visible and view._purchase_selector.visible)
	# UI-40b: the cost options fold with the breakdown (the Lumber report opens it by default).
	view._set_expanded(false)
	_check("collapsing the breakdown folds the cost options", not view._cost_actions.visible
		and not view._visible_action_controls().has(view._diy_button))
	view._set_expanded(true)
	_check("expanding the breakdown shows the cost options again", view._cost_actions.visible)
	_check("automatic cash scope includes services without implying parts only", view._caption_label.text.begins_with("Local game estimate.") and view._caption_label.text.contains("DIY time"))
	var details := _details_text(view)
	_check("Lumber selected package retains surplus, overlap and source caveat", details.contains("Included surplus units: 1") and details.contains("Additional duplicate supplied units: 1") and details.contains("Merchant listing was backorder"), details)
	_check("selected package describes parts instead of internal transaction ID", details.contains("Replacement package") and not details.contains("plan-purchase-hiddenhash"), details)
	_check("unknown labor duration remains unknown", details.contains("Active work: unknown") and not details.contains("Active work: 0 min"), details)
	_check("selected price bounds remain visible", details.contains("Selected-plan price range") and details.contains("US$70.00") and details.contains("not confidence probabilities"), details)
	view._shop_button.grab_focus()
	_check("controller requests shop labor from normal report", view.controller_action("accept") and modes == ["paid"])
	var changed := source.duplicate(true)
	changed.costing_mode = "paid"
	view.show_assessment(changed, true)
	_check("same-incident mode refresh retains expanded view and costing focus", view._expanded and root.gui_get_focus_owner() == view._shop_button)
	await _ui.tap(KEY_SPACE)
	await _ui.tap(KEY_SPACE)
	_check("repeated active-mode presses keep the selected shop mode visible", view._shop_button.button_pressed and not view._diy_button.button_pressed)
	for control: Control in [view._diy_button, view._shop_button, view._purchase_selector]:
		control.grab_focus()
		view.suspend(true)
		_check("cost control releases focus behind menus", root.gui_get_focus_owner() != control and control.focus_mode == Control.FOCUS_NONE)
		view.suspend(false)
	view._purchase_selector.grab_focus()
	_check("controller chooses a trusted package", view.controller_action("accept") and packages == ["pnp-kit"])
	changed.purchase_options = []
	changed.purchase_package_id = "pnp-kit"
	changed.costing_error = "Previous choice no longer applies."
	view.show_assessment(changed, true)
	view._purchase_selector.grab_focus()
	_check("stale package offers visible recovery to recommended", view._purchase_selector.visible and view.controller_action("accept") and packages.back() == "")
	view.show_archived(changed)
	_check("archived cost plans have no active transaction controls", not view._cost_actions.visible)
	_check("archived cost plans reset previously expanded details", not view._details_scroll.visible and not view._details_button.button_pressed)
	var historical := changed.duplicate(true)
	historical.archive_legacy_unverified = true
	view.show_archived(historical)
	_check("historical reports disclose unverifiable saved amounts", view._status_label.text == "HISTORICAL REPORT · UNVERIFIED" and view._caption_label.text.contains("for reference"))
	TranslationServer.set_locale("es")
	await _ui.settle()
	_check("historical verification warning is localized", view._status_label.text == "INFORME HISTÓRICO · SIN VERIFICAR" and view._caption_label.text.contains("como referencia"))
	TranslationServer.set_locale("en")
	var fresh := AccidentReport.new()
	root.add_child(fresh)
	fresh.show_archived(source)
	await _ui.settle()
	fresh.controller_action("reopen")
	await _ui.settle()
	_check_live_panel_bounds(fresh, "fresh reopened cost archive at 1080p")
	_check("collapsed archived report has no blank full-height panel", fresh._report_panel.size.y < 600.0, str(fresh._report_panel.size))
	fresh.queue_free()
	await _ui.settle()
	var unsupported := {currency = "USD", complete = false, total_minor = null, known_subtotal_minor = 0,
		low_minor = null, high_minor = null, outcome = "unavailable", costing_mode = "diy", costing_available = false,
		costing_error = "No compatible plan.", lines = [], assumptions = [], unresolved = [], identity = {aircraft_id = "xcell-60-research"}}
	view.show_assessment(unsupported, true)
	view.controller_action("details")
	details = _details_text(view)
	_check("unsupported route does not imply a selected plan", not view._cost_actions.visible and not details.contains("Selected cost plan") and details.contains("Cost plan unavailable"), details)
	unsupported.identity.aircraft_id = "jensen-das-ugly-stik-60"
	unsupported.game_assessment = {current_outcomes = {engine_main = {action = "scope_clear"}}}
	view.show_assessment(unsupported, true)
	view.controller_action("details")
	details = _details_text(view)
	_check("unresolved purchase plan retains independently assessed no-charge scope", details.contains("Assessed game scope") and details.contains("No additional game charge within the assessed scope: Engine main") and details.contains("does not certify physical health or salvage") and not details.contains("Selected cost plan"), details)
	TranslationServer.set_locale("es")
	await _ui.settle()
	_check("incomplete assessed scope is localized without implying a selected plan", _details_text(view).contains("Alcance evaluado del juego") and not _details_text(view).contains("Plan de costes seleccionado"))
	TranslationServer.set_locale("en")
	view.show_archive_unavailable()
	_check("bad saved report shows a passive visible notice", view._surface.visible and view._restore_button.visible and view._restore_button.disabled and view._restore_button.text == "Saved accident report unavailable" and not view._report_panel.visible)
	_check("bad saved report notice does not take flight controls", not view.wants_controller_menu() and not view.controller_action("accept") and view._surface.mouse_filter == Control.MOUSE_FILTER_IGNORE)
	TranslationServer.set_locale("es")
	await _ui.settle()
	_check("passive saved-report notice follows language changes", view._restore_button.text == "Informe de accidente guardado no disponible")
	TranslationServer.set_locale("en")
	view.show_assessment(source, true)
	_check("a new accepted report restores normal report actions", not view._restore_button.disabled and view._cost_actions.visible)
	view.queue_free()
	await _ui.settle()


func _preview_scope_behavior() -> void:
	root.size = Vector2i(1920, 1080)
	root.content_scale_size = Vector2i(1920, 1080)
	var view := AccidentReport.new()
	root.add_child(view)
	await _ui.settle()
	var source := {currency = "USD", complete = true, total_minor = 5999, known_subtotal_minor = 5999,
		low_minor = 5999, high_minor = 5999, outcome = "repair", valuation_kind = "preview_game_parts_estimate",
		identity = {aircraft_id = "turbo-lumber-evolution"}, lines = [{id = "wing_main", action = "replacement", quantity = 1, amount_minor = 5999}],
		assumptions = [], unresolved = []}
	view.show_assessment(source, true)
	await _ui.settle()
	_check("1080p preview keeps observed local scope in headline", view._caption_label.text.contains("Observed local parts only") and view._status_label.text == "LOCAL GAME REPAIR ESTIMATE")
	_check("preview bare wing excludes grouped servos", _details_text(view).contains("servos excluded"))
	_check_live_panel_bounds(view, "1080p local preview")
	var frozen := JSON.stringify(view._report)
	view.mark_evidence_unavailable()
	_check("refused evidence warns without mutating accepted report", view._status_label.text == "COST EVIDENCE INCOMPLETE" and JSON.stringify(view._report) == frozen)
	TranslationServer.set_locale("es")
	await _ui.settle()
	_check("Spanish rejected-evidence warning is readable", view._status_label.text == "EVIDENCIA DE COSTES INCOMPLETA")
	_check("Spanish preview valuation avoids an untranslated identifier", view._humanize_identifier("preview_game_parts_estimate") == "Estimación preliminar de piezas del juego")
	view.clear_report()
	view.show_assessment(source, true)
	_check("new flight clears session-only evidence warning", view._status_label.text == "ESTIMACIÓN LOCAL DEL JUEGO")
	TranslationServer.set_locale("en")
	view.queue_free()
	await _ui.settle()


func _contact_readings() -> void:
	var view := AccidentReport.new()
	root.add_child(view)
	await _ui.settle()
	var source := {currency = "USD", known_subtotal_minor = 539, total_minor = null, complete = false,
		outcome = "inspection", lines = [], confirmed_facts = {propeller_strike = {measure = {rpm = 6045.1}}},
		evidence = [{event_id = "tail", source = "hull", event_type = "impact", measure = {speed_mps = 12.4}},
			{event_id = "other", source = "hull", event_type = "impact", measure = {speed_mps = 52.0}}],
		contact_summary = {
			wing_left = {source = "hull", recommendation = "repair", peaks = {depth_m = 0.009, normal_speed_mps = 1.2, slide_speed_mps = 8.0}},
			wing_right = {source = "hull", recommendation = "clear", peaks = {depth_m = 0.001}},
			gear_nose = {source = "gear", recommendation = "inspect", peaks = {compression_m = 0.014}},
			airframe_tail = {source = "hull", event_id = "tail", recommendation = "replace", peaks = {}},
			engine_mount = {source = "propeller", recommendation = "inspect", peaks = {depth_m = 0.055}}}}
	view.show_assessment(source, true)
	view.controller_action("details")
	await _ui.settle()
	var details := _details_text(view)
	_check("the breakdown links each contact reading to its own component", details.contains("Left wing · Peak closing speed 1.2 m/s · Peak sliding speed 8.0 m/s · Peak contact depth 9.0 mm")
		and details.contains("Nose gear · Peak compression 14.0 mm") and details.contains("Tail · Point speed at detection 12.4 m/s")
		and not details.contains("52.0 m/s") and not details.contains("Right wing"), details)
	_check("a prop strike is shown once without inventing a direct mount hit or changing the estimate",
		details.count("Propeller strike · 6045 rpm") == 1 and not details.contains("55.0 mm") and view._report == source, details)
	TranslationServer.set_locale("es")
	await _ui.settle()
	details = _details_text(view)
	_check("Spanish contact readings follow the open report", details.contains("Datos del impacto")
		and details.contains("Ala izquierda") and details.contains("Compresión máxima 14.0 mm"), details)
	TranslationServer.set_locale("en")
	source.evidence = []
	source.confirmed_facts = {propeller_strike = {measure = "unknown"}}
	source.contact_summary = {airframe_tail = source.contact_summary.airframe_tail,
		gear_main = {source = "gear", recommendation = "inspect", peaks = {compression_m = -1.0}}}
	view.show_archived(source)
	view.controller_action("reopen")
	view.controller_action("details")
	_check("missing or invalid readings in an archive stay unknown", view._expanded and not _details_text(view).contains("Contact readings"))
	view.queue_free()
	await _ui.settle()


func _comparison_behavior() -> void:
	var report := AccidentReport.new()
	root.add_child(report)
	await _ui.settle()
	var surface := report.find_child("AccidentReportSurface", true, false) as Control
	surface.set_anchors_and_offsets_preset(Control.PRESET_TOP_LEFT)
	surface.size = Vector2(1280.0, 720.0)
	var assessment := {currency = "USD", known_subtotal_minor = 539, total_minor = null,
		complete = false, outcome = "repair", lines = [{id = "propeller", action = "replace", quantity = 1, amount_minor = 539}],
		replacement_comparison = {status = "optimal", total_cost_cents = 539, optimality_proven = true, assessment_complete = false}}
	report.show_assessment(assessment, true)
	report.controller_action("details")
	await _ui.settle()
	var details := _details_text(report)
	_check("replacement comparison stays separate from accident subtotal", details.contains("Replacement parts comparison")
		and details.contains("Lowest priced combination for these parts") and details.contains("not added to the accident total")
		and report.find_child("ReportAmount", true, false).text == "US$5.39", details)
	_check("parts optimum does not resolve other inspection costs", details.contains("Other damage or inspection costs remain unresolved.")
		and details.contains("physical fit require confirmation"), details)
	_check_live_panel_bounds(report, "parts comparison details")
	assessment.replacement_comparison["format"] = "openrc-replacement-comparison v1"
	report.show_assessment(assessment, true)
	report.controller_action("details")
	details = _details_text(report)
	_check("legacy comparison is labeled historical without a cheapest-option claim", details.contains("Historical estimate")
		and details.contains("Provisional parts estimate") and not details.contains("Lowest priced combination"))
	assessment.replacement_comparison.erase("format")
	for status: String in ["unknown_cost", "search_limit", "infeasible", "cost_out_of_range"]:
		assessment.replacement_comparison.status = status
		assessment.replacement_comparison.optimality_proven = false
		assessment.replacement_comparison.total_cost_cents = null
		report.show_assessment(assessment, true)
		report.controller_action("details")
		details = _details_text(report)
		_check("unproven comparison never claims a cheapest zero-dollar option: " + status,
			details.contains("Provisional parts estimate") and details.contains("Not priced")
			and not details.contains("Lowest priced combination") and not details.contains("US$0.00"), details)
	assessment.replacement_comparison = "malformed"
	report.show_assessment(assessment, true)
	report.controller_action("details")
	_check("malformed optional comparison is not rendered", not _details_text(report).contains("Replacement parts comparison"))
	TranslationServer.set_locale("es")
	assessment.replacement_comparison = {status = "optimal", total_cost_cents = 539, optimality_proven = true, assessment_complete = false}
	report.show_assessment(assessment, true)
	report.controller_action("details")
	details = _details_text(report)
	_check("replacement comparison is localized", details.contains("Comparación de repuestos")
		and details.contains("Combinación de menor precio") and details.contains("no se suma al total del accidente"), details)
	TranslationServer.set_locale("en")
	report.queue_free()
	await _ui.settle()


func _timber_parts_behavior() -> void:
	var view := AccidentReport.new()
	root.add_child(view)
	await _ui.settle()
	var surface := view.find_child("AccidentReportSurface", true, false) as Control
	surface.set_anchors_and_offsets_preset(Control.PRESET_TOP_LEFT)
	surface.size = Vector2(1280.0, 720.0)
	var source := {
		identity = {aircraft_id = "turbo-lumber-evolution", incident_id = "tt22-ui-fixture"},
		currency = "USD", complete = false, outcome = "inspection", known_subtotal_minor = 11595,
		low_minor = 11595, high_minor = null, total_minor = null, price_date = "2026-10-20",
		lines = [
			{id = "motor_main", action = "inspection", quantity = 1, amount_minor = null,
				product_sku = "SPM-1012", product_name = "Motor reference", price_basis = "price_proxy",
				offer_amount_minor = 7499, package_description = "One motor", source_url = "https://example.com/motor"},
			{id = "wing_main", action = "replacement", quantity = 1, amount_minor = 11595},
		], unresolved = ["motor_main: condition is pending inspection"], assumptions = [],
	}
	var original := JSON.stringify(source)
	view.show_assessment(source, true)
	_check("Lumber terminal report opens with parts visible", view._expanded)
	await _ui.settle()
	var details := _details_text(view)
	_check("Lumber puts affected parts before price references", details.find("Affected parts") == 0
		and details.find("Wing, flaps, ailerons and servos") < details.find("Price references"), details)
	_check("Lumber keeps cents on headline amounts above one hundred dollars",
		view.find_child("ReportAmount", true, false).text == "At least US$115.95")
	_check("Lumber displays frozen SKU and package reference price", details.contains("SPM-1012")
		and details.contains("One motor") and details.contains("US$74.99") and details.contains("Price proxy"), details)
	_check("Lumber distinguishes pending inspection from a zero-dollar charge", details.contains("Pending")
		and not details.contains("US$0.00") and details.contains("excluded from the subtotal"), details)
	var rows := view.find_children("PartLine*", "HBoxContainer", true, false)
	_check("Lumber sorts only the displayed rows to put known charges first", rows.size() == 2
		and (rows[0].get_child(0).get_child(0) as Label).text == "Wing, flaps, ailerons and servos"
		and JSON.stringify(source) == original and JSON.stringify(view._report) == original)
	_check_live_panel_bounds(view, "Lumber parts report")
	TranslationServer.set_locale("es")
	await _ui.settle()
	details = _details_text(view)
	_check("Lumber parts table and pending state translate to Spanish", details.contains("Piezas afectadas")
		and details.contains("Pendiente") and details.contains("Ala, flaps, alerones y servos"), details)
	TranslationServer.set_locale("en")
	var historical := source.duplicate(true)
	historical.lines = [{id = "propeller_main", action = "replacement", quantity = 1, amount_minor = 1698,
		offer_id = null, notes = "Historical composite: three-blade propeller and spinner."}]
	historical.known_subtotal_minor = 1698
	historical.low_minor = 1698
	view.show_archived(historical)
	view._reopen_report()
	view.controller_action("details")
	_check("historical composite keeps its spinner label and frozen charge", _details_text(view).contains("Propeller and spinner")
		and _details_text(view).contains("US$16.98") and not _details_text(view).contains("Three-blade propeller"))
	var pending := source.duplicate(true)
	pending.ok = true
	pending.lines = [source.lines[0].duplicate(true)]
	pending.known_subtotal_minor = 0
	pending.low_minor = 0
	var pending_before := JSON.stringify(pending)
	view.show_assessment(pending, true)
	await _ui.settle()
	_check("valid Lumber inspection names the next step instead of unavailable cost",
		view.find_child("ReportAmount", true, false).text == "Inspection pending"
		and _details_text(view).contains("No confirmed charges yet.") and not _details_text(view).contains("US$0.00"))
	_check("pending inspection presentation preserves all report amounts", JSON.stringify(pending) == pending_before
		and JSON.stringify(view._report) == pending_before)
	TranslationServer.set_locale("es")
	await _ui.settle()
	_check("pending Lumber headline and no-charge explanation translate", view.find_child("ReportAmount", true, false).text == "Inspección pendiente"
		and _details_text(view).contains("Aún no hay costes confirmados."))
	_check_live_panel_bounds(view, "Lumber pending inspection in Spanish")
	TranslationServer.set_locale("en")
	pending.ok = false
	view.show_assessment(pending, true)
	_check("failed valuation cannot masquerade as a valid pending inspection",
		view.find_child("ReportAmount", true, false).text == "Cost unavailable")
	view.queue_free()
	await _ui.settle()


func _check(label: String, ok: bool, detail: String = "") -> void:
	_checks += 1
	if not ok:
		_failures += 1
		printerr("FAIL %s %s" % [label, detail])


func _layout_bounds() -> void:
	for size: Vector2 in [Vector2(1280.0, 720.0), Vector2(1920.0, 1080.0), Vector2(3840.0, 2160.0)]:
		var metrics: Dictionary = AccidentReport.layout_metrics(size, 1.0)
		var gutter := float(metrics.gutter)
		var panel_width := float(metrics.panel_width)
		var max_height := float(metrics.max_panel_height)
		var bounded_panel := Rect2(Vector2((size.x - panel_width) * 0.5, gutter), Vector2(panel_width, max_height))
		_check("panel stays inside %dx%d viewport" % [int(size.x), int(size.y)],
			bounded_panel.position.x >= 0.0 and bounded_panel.position.y >= 0.0
			and bounded_panel.end.x <= size.x and bounded_panel.end.y <= size.y, str(bounded_panel))
		_check("comfortable gutter at %dx%d" % [int(size.x), int(size.y)], gutter >= 20.0 and panel_width <= size.x - 2.0 * gutter)
		var minimum_scale: Dictionary = AccidentReport.layout_metrics(size, 0.8)
		_check("headline remains readable at the smallest supported text scale for %dx%d" % [int(size.x), int(size.y)],
			int(minimum_scale.headline_size) >= 32)
	var default_720: Dictionary = AccidentReport.layout_metrics(Vector2(1280.0, 720.0), 1.0)
	_check("720p headline uses the requested 48–64 px design range", int(default_720.headline_size) >= 48 and int(default_720.headline_size) <= 64,
		str(default_720.headline_size))


func _report_behavior() -> void:
	var probe := KeyProbe.new()
	probe.name = "UnderlyingFlightInputProbe"
	root.add_child(probe)
	var external_focus := Button.new()
	external_focus.name = "ExternalFocus"
	external_focus.focus_mode = Control.FOCUS_ALL
	root.add_child(external_focus)
	await _ui.settle()
	external_focus.grab_focus()
	await _ui.settle()

	var report := AccidentReport.new()
	root.add_child(report)
	await _ui.settle()
	var report_surface := report.find_child("AccidentReportSurface", true, false) as Control
	report_surface.set_anchors_and_offsets_preset(Control.PRESET_TOP_LEFT)
	report_surface.size = Vector2(1280.0, 720.0)
	report._layout()
	_check("no report panel appears before an assessment", not report_surface.visible
		and not report.find_child("AccidentReportCard", true, false).visible)
	var settled_report: Dictionary = {
		"currency": "USD",
		"known_subtotal_minor": 125050,
		"total_minor": 125050,
		"complete": true,
		"outcome": "repair",
		"lines": [],
	}
	report.show_settled(settled_report)
	await _ui.settle()
	var settled_card := report.find_child("AccidentReportCard", true, false) as Control
	var settled_title := ((report.find_child("ReportColumn", true, false) as VBoxContainer).get_child(0).get_child(0) as Label)
	var settled_amount := report.find_child("ReportAmount", true, false) as Label
	var settled_surface := report.find_child("AccidentReportSurface", true, false) as Control
	_check("settled incident shows a prominent damage report without a terminal state", settled_card.visible
		and not report.find_child("AccidentToast", true, false).visible
		and settled_title.text == "DAMAGE REPORT" and settled_amount.text == "US$1,251"
		and settled_amount.get_theme_font_size("font_size") >= 48 and not report._terminal)
	_check("settled report is read-only and leaves flight input available", not report.find_child("InspectWreck", true, false).visible
		and not report.find_child("RestartFlight", true, false).visible
		and report.find_child("HideArchivedReport", true, false).text == "Hide damage report"
		and settled_surface.mouse_filter == Control.MOUSE_FILTER_IGNORE
		and not report.controller_action("inspect") and not report.controller_action("restart"))
	_check("flight keyboard input reaches the aircraft while settled report is visible", await _key_reaches_probe(probe, KEY_G))
	report.dismiss_settled()
	_check("automatic dismissal leaves a passive reopen control and retains the report", not settled_card.visible
		and report.find_child("ReopenAccidentReport", true, false).visible
		and not report.wants_controller_menu())
	_check("manual reopen is not collapsed by a later automatic dismissal", report.controller_action("reopen")
		and settled_card.visible)
	report.dismiss_settled()
	_check("manual reopen retains its read-only report", settled_card.visible
		and not report.find_child("RestartFlight", true, false).visible)
	_check("settled report details can be hidden and reopened", report.controller_action("details")
		and report.controller_action("cancel") and not settled_card.visible
		and report.find_child("ReopenAccidentReport", true, false).visible)
	probe.key_count = 0
	external_focus.grab_focus()
	await _ui.settle()

	var partial: Dictionary = {
		"currency": "USD",
		"known_subtotal_minor": 98765,
		"low_minor": null,
		"high_minor": null,
		"total_minor": 1234567,
		"complete": false,
		"valuation_kind": "catalog_snapshot",
		"outcome": "repair",
		"lines": [
			{
				"id": "propeller", "quantity": 1, "action": "replace", "amount_minor": 125050,
				"price_basis": "price_proxy", "observed_on": "2026-10-15",
				"source_url": "https://www.apcprop.com/product/11x7/?v=84de8e2b14bb",
				"notes": "Candidate price only; physical fit is not established.",
				"availability": "Backorder; no delivery date confirmed",
			},
			{"id": "thermal_review", "quantity": 1, "action": "inspect", "amount_minor": NAN},
		],
		"salvage_minor": null,
		"replacement_minor": null,
		"unresolved": ["post-impact inspection"],
		"price_date": "2026-10-15",
	}
	var original_line_count: int = partial.lines.size()
	report.show_assessment(partial, false)
	await _ui.settle()
	_check("nonterminal report is a small toast", report.find_child("AccidentToast", true, false).visible
		and not report.find_child("AccidentReportCard", true, false).visible)
	_check("nonterminal notification does not move focus", _ui.focus_name() == "ExternalFocus", _ui.focus_name())
	_check("toast does not claim the controller menu", not report.wants_controller_menu())
	_check("nonterminal notification leaves flight keyboard input available", probe.key_count == 0)
	await _ui.tap(KEY_G)
	_check("nonterminal notification passes unhandled keys through", probe.key_count > 0, str(probe.key_count))
	_check("incomplete subtotal is explicitly labeled", report.find_child("ReportAmount", true, false).text == "US$988"
		and report.find_child("DamageBreakdown", true, false).text == "Show damage breakdown"
		and (report.find_child("ReportColumn", true, false).get_child(1) as Label).text == "KNOWN SUBTOTAL · INCOMPLETE")
	_check("incomplete total_minor is never presented as a total", not report.find_child("ReportAmount", true, false).text.contains("12,345"))
	_check("non-finite amounts do not leak into the collapsed headline", not report.find_child("ReportAmount", true, false).text.to_lower().contains("nan"))
	_check("the report reads its snapshot without mutating the source", partial.lines.size() == original_line_count
		and partial.total_minor == 1234567 and is_nan(float(partial.lines[1].amount_minor)))
	var range_report: Dictionary = partial.duplicate(true)
	range_report.known_subtotal_minor = null
	range_report.low_minor = 25025
	range_report.high_minor = 37499
	report.show_assessment(range_report, false)
	_check("incomplete bounds are shown as an explicit range", report.find_child("ReportAmount", true, false).text == "US$250 – US$375"
		and (report.find_child("ReportColumn", true, false).get_child(1) as Label).text == "INCOMPLETE ESTIMATE RANGE")
	var replacement_ceiling := range_report.duplicate(true)
	replacement_ceiling.known_subtotal_minor = null
	replacement_ceiling.low_minor = null
	replacement_ceiling.high_minor = null
	replacement_ceiling.replacement_quote_low_minor = 120000
	replacement_ceiling.replacement_quote_high_minor = 133134
	replacement_ceiling.replacement_quote_scope = "complete_build_replacement_quote_comparison"
	report.show_assessment(replacement_ceiling, true)
	report.controller_action("details")
	_check("replacement quote ceiling is never presented as a repair estimate", report.find_child("ReportAmount", true, false).text == "Cost unavailable"
		and not report.find_child("ReportAmount", true, false).text.contains("Up to")
		and _details_text(report).contains("Complete-build replacement quote comparison")
		and _details_text(report).contains("US$1,200.00") and _details_text(report).contains("US$1,331.34"), _details_text(report))
	var unknown: Dictionary = range_report.duplicate(true)
	unknown.low_minor = null
	unknown.high_minor = null
	unknown.total_minor = null
	report.show_assessment(unknown, false)
	external_focus.grab_focus()
	_check("missing values are reported as unknown instead of zero", report.find_child("ReportAmount", true, false).text == "Cost unavailable"
		and not report.find_child("ReportAmount", true, false).text.contains("$0"))
	var zero_without_actions: Dictionary = unknown.duplicate(true)
	zero_without_actions.known_subtotal_minor = 0
	zero_without_actions.low_minor = 0
	zero_without_actions.high_minor = 0
	zero_without_actions.lines = []
	report.show_assessment(zero_without_actions, false)
	_check("an unsupported zero subtotal and zero range are reported as unknown", report.find_child("ReportAmount", true, false).text == "Cost unavailable"
		and (report.find_child("ReportColumn", true, false).get_child(1) as Label).text == "AMOUNT UNKNOWN")
	report._process(6.0)
	_check("expired nonterminal toast leaves a persistent view-only reopen control", report.find_child("ReopenAccidentReport", true, false).visible
		and not report.find_child("AccidentToast", true, false).visible
		and report.find_child("AccidentReportSurface", true, false).mouse_filter == Control.MOUSE_FILTER_IGNORE
		and _ui.focus_name() == "ExternalFocus"
		and not report.wants_controller_menu())
	_check("nonterminal report can be reopened without inspect or restart", report.controller_action("reopen")
		and report.find_child("AccidentReportCard", true, false).visible
		and not report.find_child("InspectWreck", true, false).visible
		and not report.find_child("RestartFlight", true, false).visible
		and report.wants_controller_menu())
	_check("expanded view marks non-finite line amounts as unpriced", report.controller_action("details")
		and _details_text(report).contains("Not priced") and not _details_text(report).to_lower().contains("nan"), _details_text(report))
	_check("view-only damage report can return to its reopen control", report.controller_action("cancel")
		and report.find_child("ReopenAccidentReport", true, false).visible
		and not report.wants_controller_menu())

	var restart_events: Array[String] = []
	var inspect_events: Array[String] = []
	report.restart_requested.connect(func() -> void: restart_events.append("restart"))
	report.inspect_requested.connect(func() -> void: inspect_events.append("inspect"))
	var options_events: Array[String] = []
	report.options_requested.connect(func() -> void: options_events.append("options"))
	var complete: Dictionary = {
		"identity": {"aircraft_id": "trainer-v2", "incident_id": "evt-007"},
		"currency": "USD",
		"known_subtotal_minor": 125050,
		"total_minor": 125050,
		"low_minor": null,
		"high_minor": null,
		"complete": true,
		"valuation_kind": "catalog_snapshot",
		"outcome": "repair",
		"lines": [
			{
				"id": "propeller", "quantity": 1, "action": "replace", "amount_minor": 125050,
				"price_basis": "price_proxy", "observed_on": "2026-10-15",
				"source_url": "https://www.apcprop.com/product/11x7/?v=84de8e2b14bb",
				"notes": "Candidate price only; physical fit is not established.",
				"availability": "Backorder; no delivery date confirmed",
			},
			{"id": "covered_airframe_and_installation_hardware", "quantity": 1, "action": "inspect", "amount_minor": null},
			{"id": "unknown_test_component", "quantity": 1, "action": "inspect", "amount_minor": null},
			{"id": "spare_motor", "quantity": 2, "action": "replacement", "amount_minor": 0},
			{"id": "servo", "quantity": 1, "action": "salvage_credit", "amount_minor": -500},
		],
		"salvage_minor": null,
		"replacement_minor": null,
		"unresolved": ["covered_airframe_and_installation_hardware: inspection required"],
		"price_date": "2026-10-15",
	}
	report.show_assessment(complete, true)
	await _ui.settle()
	_check_live_panel_bounds(report, "collapsed terminal card")
	_check("terminal report takes keyboard focus on Restart and owns controller menu", _ui.focus_name() == "RestartFlight"
		and report.wants_controller_menu()
		and ((report.find_child("ReportColumn", true, false) as VBoxContainer).get_child(0).get_child(0) as Label).text == "ACCIDENT REPORT"
		and report.find_child("RestartFlight", true, false).visible, _ui.focus_name())
	_check("complete total uses rounded whole dollars as the headline", report.find_child("ReportAmount", true, false).text == "US$1,251")
	var low_repair: Dictionary = complete.duplicate(true)
	low_repair.total_minor = 539
	low_repair.known_subtotal_minor = 539
	low_repair.lines = [{"id": "propeller", "quantity": 1, "action": "replace", "amount_minor": 539}]
	report.show_assessment(low_repair, true)
	_check("small repair headline preserves cents", report.find_child("ReportAmount", true, false).text == "US$5.39")
	var missing_complete_total: Dictionary = low_repair.duplicate(true)
	missing_complete_total.total_minor = null
	report.show_assessment(missing_complete_total, true)
	_check("missing complete total falls back to a clearly partial subtotal", report.find_child("ReportAmount", true, false).text == "US$5.39"
		and (report.find_child("ReportColumn", true, false).get_child(1) as Label).text == "KNOWN SUBTOTAL · INCOMPLETE")
	var invalid_total: Dictionary = missing_complete_total.duplicate(true)
	invalid_total.known_subtotal_minor = null
	invalid_total.lines = []
	invalid_total.total_minor = NAN
	report.show_assessment(invalid_total, true)
	_check("non-finite total is shown as unavailable instead of NaN", report.find_child("ReportAmount", true, false).text == "Amount unavailable"
		and not report.find_child("ReportAmount", true, false).text.to_lower().contains("nan"))
	report.show_assessment(complete, true)
	await _ui.settle()
	var breakdown_button := report.find_child("DamageBreakdown", true, false) as Button
	# UI-40b: the card opens on Restart; Inspect and the breakdown follow.
	_check("controller navigation reaches the details action", report.controller_action("next") and _ui.focus_name() == "InspectWreck"
		and report.controller_action("next") and _ui.focus_name() == "DamageBreakdown")
	_check("controller accept expands the breakdown", report.controller_action("accept")
		and report.find_child("DamageDetailsScroll", true, false).visible)
	await _ui.settle()
	_check_live_panel_bounds(report, "expanded terminal card")
	_check("expanded breakdown retains cents, price date, estimate caveat, identity, quantity, and actions", _details_text(report).contains("US$1,250.50")
		and _details_text(report).contains("2026-10-15") and _details_text(report).contains("Market prices")
		and _details_text(report).contains("Aircraft: Trainer v2") and _details_text(report).contains("Incident: evt-007")
		and _details_text(report).contains("Replacement") and _details_text(report).contains("Salvage credit")
		and _details_text(report).contains("× 2")
		and _details_text(report).contains("Airframe and installation hardware · inspection required")
		and _details_text(report).contains("Unknown test component")
		and _details_text(report).contains("Price basis: Price proxy")
		and _details_text(report).contains("Observed: 2026-10-15")
		and _details_text(report).contains("Source: https://www.apcprop.com/product/11x7/?v=84de8e2b14bb")
		and _details_text(report).contains("Candidate price only; physical fit is not established."), _details_text(report))
	_check("catalog snapshot date is distinguished from each observed offer date", _details_text(report).contains("Catalog snapshot: 2026-10-15")
		and not _details_text(report).contains("Price date:"))
	_check("historical availability is visible without claiming live stock", _details_text(report).contains("Availability when observed: Backorder; no delivery date confirmed"))
	var spanish_report: Dictionary = complete.duplicate(true)
	spanish_report.complete = false
	spanish_report.total_minor = null
	spanish_report.low_minor = null
	spanish_report.high_minor = null
	spanish_report.lines.append({"id": "engine_and_muffler", "quantity": 1, "action": "inspection", "amount_minor": null})
	spanish_report.unresolved = [
		"Propeller strike: inspect the powertrain, shaft and mount before return to service.",
		"engine_and_muffler: condition is pending inspection",
	]
	TranslationServer.set_locale("es")
	report.show_assessment(spanish_report, true)
	report.controller_action("details")
	await _ui.settle()
	var spanish_details := _details_text(report)
	_check("price snapshot and dated availability labels are localized", spanish_details.contains("Fecha del catálogo: 2026-10-15")
		and spanish_details.contains("Disponibilidad en la fecha consultada: Backorder; no delivery date confirmed"))
	_check("unresolved notes use whole-sentence translations before ID humanization",
		spanish_details.contains("Golpe de hélice: inspeccionar la propulsión")
		and spanish_details.contains("Motor y silenciador · estado pendiente de inspección")
		and spanish_details.contains("Motor y silenciador · Inspección × 1")
		and not spanish_details.contains("engine_and_muffler"), spanish_details)
	report.show_settled(spanish_report)
	var spanish_title := ((report.find_child("ReportColumn", true, false) as VBoxContainer).get_child(0).get_child(0) as Label)
	_check("settled damage report and hide action are translated into Spanish", spanish_title.text == "INFORME DE DAÑOS"
		and report.find_child("HideArchivedReport", true, false).text == "Ocultar informe de daños")
	report.dismiss_settled()
	_check("Spanish damage report keeps a translated reopen control", report.find_child("ReopenAccidentReport", true, false).text == "Ver informe de daños")
	TranslationServer.set_locale("en")
	report.show_assessment(complete, true)
	report.controller_action("details")
	await _ui.settle()
	_check("expanded details switch to the collapse action", report.find_child("DamageDetailsScroll", true, false).visible
		and breakdown_button.text == "Hide damage breakdown")
	var restart_button := report.find_child("RestartFlight", true, false) as Button
	restart_button.pressed.emit()
	_check("Restart button signal emits and keeps the report open for caller handling", restart_events.size() == 1
		and report.find_child("AccidentReportCard", true, false).visible, "count=%d focus=%s" % [restart_events.size(), _ui.focus_name()])
	_check("controller restart emits the same signal", report.controller_action("restart") and restart_events.size() == 2)
	var restart_row := restart_button.get_parent()
	_check("Restart is the primary action with its R key beside it", restart_button.theme_type_variation == "PrimaryButton"
		and restart_row.find_child("KeyHint", false, false) != null and restart_row.get_index() == 0)
	var options_button := report.find_child("MoreOptions", true, false) as Button
	options_button.pressed.emit()
	_check("More options asks for Pause once and keeps the report", options_events.size() == 1
		and report.find_child("AccidentReportCard", true, false).visible)
	var inspect_button := report.find_child("InspectWreck", true, false) as Button
	inspect_button.pressed.emit()
	_check("Inspect emits its signal and minimizes to a visible reopen control", inspect_events.size() == 1
		and report.find_child("ReopenAccidentReport", true, false).visible
		and not report.find_child("AccidentReportCard", true, false).visible,
		"count=%d reopen=%s focus=%s" % [inspect_events.size(), str(report.find_child("ReopenAccidentReport", true, false).visible), _ui.focus_name()])
	_check("minimized report yields the controller menu", not report.wants_controller_menu())
	var reopen_button := report.find_child("ReopenAccidentReport", true, false) as Button
	_check("inspect-minimized camera controls pass through", await _key_reaches_probe(probe, KEY_G))
	_check("controller accept reopens the terminal report", report.controller_action("accept"))
	_check("reopen restores the persistent report", report.find_child("AccidentReportCard", true, false).visible
		and not reopen_button.visible and report.wants_controller_menu())
	_check("controller navigation aliases move through the report actions", _ui.focus_name() == "RestartFlight"
		and report.controller_action("navigate_down") and _ui.focus_name() == "InspectWreck"
		and report.controller_action("navigate_right") and _ui.focus_name() == "DamageBreakdown"
		and report.controller_action("navigate_right") and _ui.focus_name() == "MoreOptions"
		and report.controller_action("navigate_up") and _ui.focus_name() == "DamageBreakdown"
		and report.controller_action("navigate_left") and _ui.focus_name() == "InspectWreck")
	_check("controller back collapses to the reopen control and yields the menu", report.controller_action("back")
		and reopen_button.visible and not report.wants_controller_menu())
	_check("controller accept restores a collapsed report", report.controller_action("accept")
		and report.find_child("AccidentReportCard", true, false).visible and report.wants_controller_menu())
	_check("controller pause is left to the parent", not report.controller_action("pause")
		and report.find_child("AccidentReportCard", true, false).visible)
	_check("Escape reaches the parent pause handler", await _key_reaches_probe(probe, KEY_ESCAPE))
	_check("R reaches the parent explicit-restart handler", await _key_reaches_probe(probe, KEY_R))
	report.suspend(true)
	_check("suspend hides the report and removes focus", not report.find_child("AccidentReportSurface", true, false).visible and inspect_button.focus_mode == Control.FOCUS_NONE
		and restart_button.focus_mode == Control.FOCUS_NONE)
	report.suspend(false)
	_check("resume restores the report and controller focus eligibility", report.find_child("AccidentReportSurface", true, false).visible
		and inspect_button.focus_mode == Control.FOCUS_ALL and restart_button.focus_mode == Control.FOCUS_ALL)
	external_focus.grab_focus()
	await _ui.settle()
	report.show_archived(complete)
	await _ui.settle()
	_check("archived report starts as one nonmodal reopen control without taking focus", report.find_child("ReopenAccidentReport", true, false).visible
		and not report.find_child("AccidentReportCard", true, false).visible and report.find_child("AccidentReportSurface", true, false).mouse_filter == Control.MOUSE_FILTER_IGNORE
		and _ui.focus_name() == "ExternalFocus" and not report.wants_controller_menu())
	_check("archived report does not offer inspect or restart", not inspect_button.visible and not restart_button.visible)
	_check("controller reopens archived report as read-only", report.controller_action("reopen")
		and report.find_child("AccidentReportCard", true, false).visible
		and not inspect_button.visible and not restart_button.visible
		and report.find_child("HideArchivedReport", true, false).visible and report.wants_controller_menu())
	_check("archived report cannot restart or inspect", not report.controller_action("restart") and not report.controller_action("inspect")
		and restart_events.size() == 2 and inspect_events.size() == 1)
	_check("controller details and cancel work for the archived report", report.controller_action("details")
		and report.find_child("DamageDetailsScroll", true, false).visible and report.controller_action("cancel")
		and report.find_child("ReopenAccidentReport", true, false).visible)
	# UI-40b: an archived (read-only) report hides Restart; the next live report must show it again with its key row.
	report.show_assessment(complete, true)
	await _ui.settle()
	_check("a live report after an archived one restores Restart and More options",
		(report.find_child("RestartFlight", true, false) as Control).is_visible_in_tree()
		and (report.find_child("MoreOptions", true, false) as Control).is_visible_in_tree())
	await _repair_details_display(report)
	report.clear_report()
	_check("clear_report removes the report intentionally", not report.find_child("AccidentReportSurface", true, false).visible
		and not report.find_child("ReopenAccidentReport", true, false).visible)
	root.remove_child(report)
	report.free()
	root.remove_child(external_focus)
	external_focus.free()
	root.remove_child(probe)
	probe.free()
	await _ui.settle()


func _repair_details_display(report: Node) -> void:
	var repair_report := _repair_report_fixture()
	var original_report := JSON.stringify(repair_report, "", true, true)
	report.show_assessment(repair_report, true)
	await _ui.settle()
	var headline_before := (report.find_child("ReportAmount", true, false) as Label).text
	_check("real planner and incident report retains its current repair line", _details_text(report).is_empty()
		and _repair_line(repair_report).get("action") == "repair")
	_check("real incident choice stays read-only before the breakdown is opened",
		JSON.stringify(repair_report, "", true, true) == original_report)
	_check("repair details open from the existing scrollable breakdown", report.controller_action("details")
		and report.find_child("DamageDetailsScroll", true, false).visible)
	await _ui.settle()
	var details := _details_text(report)
	var subtotal_index := details.find("Selected repair subtotal")
	var fee_index := details.find("Inspection fee")
	var disclaimer_index := details.find("Already included in the repair line above; not added again.")
	var basis_index := details.find("Costing basis: Consumption allocation")
	var labor_index := details.find("Labor: Paid")
	var package_cash_index := details.find("Cash for 1 packages")
	var consumed_index := details.find("Consumed material allocation")
	var evidence_index := details.find("Inspection evidence:")
	_check("subtotal and fee lead the visible breakdown before basis, materials and evidence",
		subtotal_index >= 0 and subtotal_index < fee_index and fee_index < disclaimer_index
		and disclaimer_index < basis_index and basis_index < labor_index and labor_index < package_cash_index
		and package_cash_index < consumed_index and consumed_index < evidence_index, details)
	_check("cash purchase and consumed allocation are both shown without adding them",
		details.contains("US$22.99") and details.contains("US$0.14") and details.contains("not added again"), details)
	_check("selected repair subtotal, labor and inspection fee stay separate",
		details.contains("US$22.64") and details.contains("US$22.50") and details.contains("US$5.00"), details)
	_check("square-inch material quantities are readable instead of raw milli-units",
		details.contains("10.5 in²") and details.contains("1833 in²")
		and not details.contains("10500") and not details.contains("1833000"), details)
	_check("selected recipe source provenance remains visible", details.contains("Vortex Hobbies")
		and details.contains("https://vortexhobbies.com/hangar-ultracote-deep-red-hanu871-p-25026.html"), details)
	_check("expanding the detail leaves the headline and source report unchanged",
		(report.find_child("ReportAmount", true, false) as Label).text == headline_before
		and JSON.stringify(repair_report, "", true, true) == original_report)
	_check_live_panel_bounds(report, "selected repair details")


func _repair_report_fixture() -> Dictionary:
	var incident := Incident.new()
	incident.begin("jensen-das-ugly-stik-60", "")
	incident._last_tick = 20
	incident._queue_assessment(20)
	var context: Dictionary = incident.inspection_context()
	var component_id := "airframe_wing"
	var receipt := {
		"format": "openrc-accident-inspection v1",
		"inspection_id": "ui-selected-repair",
		"incident_id": context.identity.incident_id,
		"aircraft_id": context.identity.aircraft_id,
		"source_sha256": context.identity.source_sha256,
		"catalog_hash": context.catalog_hash,
		"expected_revision": context.revision,
		"full_inspection": true,
		"total_loss": false,
		"basis": "scenario_assumption",
		"evidence": "UI scenario fixture; not physical validation.",
		"components": {},
	}
	for component: Dictionary in incident.dossier.components:
		receipt.components[component.id] = {
			"disposition": "reuse",
			"quantity": component.quantity,
			"damage_flags": [],
			"evidence": "Explicit scenario component conclusion.",
		}
	receipt.components[component_id].inspection_minor = 500
	var repair_inspection := {
		"format": "openrc-repair-inspection v1",
		"basis": "scenario_assumption",
		"components": {
			component_id: {
				"status": "inspected",
				"damage_class": "covering_only",
				"quantity": 1,
				"replacement_comparable": false,
				"measurements": {"covering_area_milli_sq_in": 10500},
				"labor_minutes": 30,
				"evidence": "Inspected a measured film patch; structure intact. Synthetic UI fixture.",
			},
		},
	}
	var applied: Dictionary = incident.apply_repair_choice(receipt, repair_inspection, component_id,
		"covering-film-patch", "paid", "consumption")
	_check("UI fixture records an explicit paid consumption choice", applied.get("ok", false), str(applied))
	return incident.report.duplicate(true)


func _repair_line(report_value: Dictionary) -> Dictionary:
	var lines: Variant = report_value.get("lines", [])
	if not lines is Array:
		return {}
	for line: Variant in lines:
		if line is Dictionary and line.get("id") == "airframe_wing":
			return line
	return {}


func _key_reaches_probe(probe: KeyProbe, key: Key) -> bool:
	var previous := probe.key_count
	await _ui.tap(key)
	return probe.key_count > previous


func _details_text(report: Node) -> String:
	var details := report.find_child("DamageDetails", true, false)
	var parts: PackedStringArray = []
	for node: Node in _collect_nodes(details):
		if node is Label:
			parts.append((node as Label).text)
		elif node is RichTextLabel:
			parts.append((node as RichTextLabel).get_parsed_text())
	return " ".join(parts)


func _check_live_panel_bounds(report: Node, label: String) -> void:
	var panel := report.find_child("AccidentReportCard", true, false) as Control
	var rect := panel.get_global_rect()
	var surface := report.find_child("AccidentReportSurface", true, false) as Control
	var surface_rect := surface.get_global_rect()
	_check("%s actual bounds fit the live viewport" % label,
		rect.position.x >= surface_rect.position.x and rect.position.y >= surface_rect.position.y
		and rect.end.x <= surface_rect.end.x and rect.end.y <= surface_rect.end.y,
		"panel=%s surface=%s" % [str(rect), str(surface_rect)])
	var action_bounds_fit := true
	var action_report := PackedStringArray()
	for action_name: String in ["RestartFlight", "InspectWreck", "DamageBreakdown", "MoreOptions", "HideArchivedReport"]:
		var action := report.find_child(action_name, true, false) as Control
		if action == null or not action.visible:
			continue
		var action_rect := action.get_global_rect()
		var action_fits := action_rect.position.x >= rect.position.x and action_rect.position.y >= rect.position.y \
			and action_rect.end.x <= rect.end.x and action_rect.end.y <= rect.end.y
		action_bounds_fit = action_bounds_fit and action_fits
		if not action_fits:
			action_report.append("%s=%s" % [action_name, str(action_rect)])
	_check("%s visible actions stay inside the card" % label, action_bounds_fit, ", ".join(action_report))
	var details := report.find_child("DamageDetailsScroll", true, false) as Control
	if details != null and details.visible:
		var details_rect := details.get_global_rect()
		_check("%s expanded details stay inside the card" % label,
			details_rect.position.x >= rect.position.x and details_rect.position.y >= rect.position.y
			and details_rect.end.x <= rect.end.x and details_rect.end.y <= rect.end.y,
			"details=%s card=%s" % [str(details_rect), str(rect)])


func _collect_nodes(parent: Node) -> Array[Node]:
	var result: Array[Node] = []
	if parent == null:
		return result
	for child: Node in parent.get_children():
		result.append(child)
		result.append_array(_collect_nodes(child))
	return result
