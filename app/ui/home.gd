# Home screen (UI-25): focused flight setup, separate vehicle catalog/practice/details pages, pinned Fly and utility bar.
# The selected vehicle and field remain the visual backdrop (ui/home_scene.gd). The catalog owns availability; an
# aircraft can be previewed without being flyable. Containers keep the sidebar usable when text or the viewport grows.
# UI-39: the catalog lists the stock aircraft and then the other RC vehicles (app_state/vehicle_roster.gd: FPV quad,
# RC blimp, RC cars), selected like any aircraft; Fly starts them as their own activities. `aircraft_id` always keeps
# the last aircraft for aircraft-only systems; `activity_id` is the selected non-aircraft vehicle ("" for none).
# Texts are English source
# strings: Labels and Buttons translate themselves when the locale changes (res://i18n/*.po); sentences built at
# runtime use tr() and are rebuilt on NOTIFICATION_TRANSLATION_CHANGED. Proper names are never translated.
extends "res://ui/screen.gd"

const Widgets := preload("res://ui/widgets.gd")
const UiTheme := preload("res://ui/ui_theme.gd")
const UiScale := preload("res://ui/ui_scale.gd")
const KeyCap := preload("res://ui/key_cap.gd")
const KeyLabels := preload("res://ui/key_labels.gd")
const Reference := preload("res://ui/controls_reference.gd")
const Preferences := preload("res://app_state/preferences.gd")
const Conditions := preload("res://render/world/conditions.gd")
const WeatherSettings := preload("res://physics/wind_config.gd")
const TimeOfDay := preload("res://environment/time_of_day_config.gd")
const TimeOfDayControls := preload("res://ui/time_of_day_controls.gd")
const SkyConfig := preload("res://environment/sky_appearance_config.gd")
const BuildInfo := preload("res://app_state/build_info.gd")
const Catalog := preload("res://app_state/aircraft_catalog.gd")
const PlayerNotes := preload("res://ui/player_notes.gd") # UI-40d
const WindPresets := preload("res://ui/wind_presets.gd") # UI-40q
const Landscapes := preload("res://landscapes/catalog.gd")
const LandscapeImport := preload("res://ui/landscape_import.gd")
const GroundCatalog := preload("res://vehicles/ground/vehicle_catalog.gd")
const AirshipCatalog := preload("res://vehicles/airship/airship_catalog.gd")
const LakeWorld := preload("res://render/lake/lake_world.gd")
const Scenery := preload("res://scenery/scenery.gd")
const Roster := preload("res://app_state/vehicle_roster.gd")
const FlightSession := preload("res://sim/flight_session.gd")
const OutOfTrim := preload("res://sim/out_of_trim.gd")
const UpdateNotice := preload("res://ui/update_notice.gd")
const CompanionConfig := preload("res://ai/companions/config.gd")
const FailureConfig := preload("res://failures/config.gd")
const CustomSkin := preload("res://aircraft/custom_skin.gd")
const AirplaneBuilder := preload("res://render/airplane.gd")
const HomePaints := preload("res://app_state/home_paints.gd")
const Parachutes := preload("res://ui/home_parachutes.gd") # TPD-14a
const OptionCard := preload("res://ui/home_option_card.gd")
const Aerotow := preload("res://ui/home_aerotow.gd")
const Fireworks := preload("res://ui/home_fireworks.gd")
const ShowSmoke := preload("res://ui/home_smoke.gd") # SM-27

## The Fly button was pressed (emitted once: further presses are ignored while the flight starts).
signal fly_requested
signal online_requested
signal imported_flight_requested(revision: String)
## Actual launch setup changed; repeated setters do not restart idle preparation.
signal launch_setup_changed
## UI-39: Fly with an RC car selected (ground_vehicle_id).
signal ground_vehicle_requested
## BL-10, UI-39: Fly with the experimental RC blimp selected, with the skin in airship_skin_id.
signal airship_requested
## DR-36a, UI-39: Fly with the experimental FPV quad selected.
signal multirotor_requested
signal glider_requested
signal boat_requested(waves: bool)
signal floatplane_requested(id: String)
## UI-39: the player chose a non-aircraft vehicle (a roster id); the owner remembers it and calls set_activity().
signal activity_requested(id: String)
signal workshop_requested(from: Control)
## TPD-14a: open the Workshop on Flight setup, where each toy has its own size and colours.
signal toy_workshop_requested(from: Control)
signal landing_practice_requested(direction: String)
signal natural_random_requested(from: Control)
signal failures_requested(from: Control)
## D6-TRIM-01: open the out-of-trim (trim practice) settings for the next flight.
signal trim_practice_requested(from: Control)
signal companions_requested(from: Control)
signal quit_requested
## The player asked for the next interface language (a Preferences.LANGUAGES code).
signal language_requested(code: String)
## The player asked for Help (it returns the focus to `from` when it closes).
signal help_requested(from: Control)
## The player asked to open controller setup (the owner restores focus to `from` when it closes).
signal controls_requested(from: Control)
## The player asked to open Settings (the owner restores focus to `from` when it closes).
signal settings_requested(from: Control)
signal gpu_review_requested(from: Control)
signal statistics_requested(from: Control, aircraft_id: String)
var statistics_service: Node
var _statistics_card_revision := -1
var _last_statistics_vehicle := ""
var _last_aircraft_text := ""
var _last_pilot_text := ""
var statistics_button: Button
var aircraft_statistics_button: Button
var _statistics_aircraft_summary: Label
var _statistics_pilot_summary: Label
var _practice_title: Label
var _practice_intro: Label
## The player chose another aircraft (a catalog ID); the owner remembers it and calls set_aircraft().
signal aircraft_requested(id: String)
## Open the direct paint gallery; browsing does not request another 3D model.
signal livery_picker_requested(from: Control)
## MGS-16: open the shape-variant gallery of the selected airframe (Mega Stick).
signal variants_requested(from: Control)
## XPL-03: open "Explore This Model" for the selected aircraft.
signal explore_requested(from: Control)
signal landscape_requested(id: String)
signal start_requested(choice: String)
## The player asked to edit draft flight conditions; closing the dialog returns focus to `from`.
signal weather_requested(from: Control)
## The player chose another FW Home preset; the owner rebuilds the backdrop and remembers it.
signal time_requested(preset: String)
## UI-40q: the player chose another wind preset (WindPresets id); the owner applies and remembers it.
signal wind_preset_requested(id: String)
## UI-16: the player pressed Download on the update notice (a trusted release page URL) or hid it (its tag).
signal update_download_requested(url: String)
signal update_hidden(tag: String)
## DT-UPD-04a: Later on the notice: hidden for this session only (its tag).
signal update_later(tag: String)

const SIDEBAR_WIDTH := 320
const HOME_AUTOWRAP_META := "_home_authored_autowrap_mode"

## The catalog aircraft that Fly starts (set_aircraft() changes it).
var aircraft_id := Catalog.DEFAULT_ID
var boat_waves := false
var boat_energy := {}
var boat_energy_button: Button
var start_choice: String = "runway"
## UI-32 (UI-30 AS-7): each vehicle class keeps the start the pilot chose; the field and aircraft only limit what is
## shown and launched, so browsing a helicopter or a runway-less landscape never rewrites the airplane choice.
var _airplane_start_preference: String = "runway"
var _rotorcraft_start_preference: String = "runway"
var airship_start_preference: String = "runway"
var runway_available: bool = true
var rotorcraft_pad_available: bool = true
var landscape_id: String = Landscapes.DEFAULT_ID
var landscape_button: Button
var _landscape_import_button: Button
var _landscape_import: LandscapeImport
var weather_config: Dictionary = WeatherSettings.defaults()
var failure_config: Dictionary = {"probability_percent": 0, "include_catastrophic": false, "notify": true}
var out_of_trim_config: Dictionary = OutOfTrim.defaults()
var lighting_config: Dictionary = TimeOfDay.defaults()
var sky_config: Dictionary = SkyConfig.defaults()
var time_of_day: String = "day"
var start_button: Button
## BAT-13: the effective mode, "ideal" or "pack". The player's preference starts at the finite pack (owner default,
## 2026-10-19) and applies wherever the aircraft has battery_data; other aircraft fly ideal without losing it.
var battery_mode: String = "ideal"
var _battery_preference: String = "pack"
## Finite packs come from the battery box: a few packs that need real time to recharge.
var battery_box: RefCounted = null
var battery_box_enabled := false
var battery_box_button: Button
## FUEL-07: start fill of a finite-fuel tank; full by default (D4). The preference survives aircraft changes.
const FUEL_FILLS := Preferences.FUEL_FILLS
var fuel_start_fill: float = 1.0
var _fuel_preference: float = 1.0
var fuel_button: Button
var battery_button: Button
## F4U-16: the paint scheme Home shows and flies for the current aircraft; "" is its default paint. Each aircraft
## remembers its own choice; aircraft with one paint show no row.
var livery_id := ""
var livery_button: Button
## MGS-16 / XPL-03: the paint row's other two actions, shown only for aircraft that have variants or exploration packs.
var variants_button: Button
var explore_button: Button
var _livery_row: VBoxContainer
var _preview_paint_slot: VBoxContainer
var _livery_choices: Array = []
var _livery_choices_aircraft := ""
var livery_preview_cache: Dictionary = {} # small UI textures for the current aircraft only
var _livery_preferences: Dictionary = {}

var fly_button: Button
var online_button: Button
## UI-39: the selected non-aircraft vehicle (a Roster activity id), "" while an aircraft is selected.
var activity_id := ""
## The RC car Fly drives (the last car selected) and the blimp skin it flies (its "paint").
var ground_vehicle_id := GroundCatalog.DEFAULT_ID
var airship_skin_id := AirshipCatalog.DEFAULT_SKIN
## Stock paint per car or quad id ([vehicle_skins] preferences); a missing entry is the delivered paint.
var vehicle_skins := {}
var workshop_button: Button
var landing_practice_button: Button
var natural_random_button: Button
var failures_button: Button
var failure_summary_label: Label
var failure_launch_notice: Label
var trim_practice_button: Button
var trim_practice_summary_label: Label
var companions_button: Button
var companion_config: Dictionary = CompanionConfig.defaults()
var weather_button: Button
var time_button: Button
var wind_button: Button # UI-40q: one-step wind presets
## UI-40q: AppRoot kept the player's own wind for the session; the Wind row returns to it after the presets.
var custom_wind_available := false
var language_button: Button
var help_button: Button
var quit_button: Button
var controls_button: Button
## UI-40p: the header chip naming the flight input ("● Keyboard", "● TX16S"); it opens Radio & controls.
var input_chip: Button
var _utility_row: HFlowContainer
var settings_button: Button
var control_label: Label
var controller_prompt_label: Label
var keys_legend: GridContainer
var note_label: Label
var basic_graphics_notice: Label
var gpu_review_button: Button
var stock_selection_notice: Label
var _retained_stock_id := ""
var launch_warning: Label
var review_conditions_button: Button
var _launch_note_key := ""
var _launch_note_reason := ""
var preview_direction := 1
var previous_button: Button
var next_button: Button
var aircraft_count_label: Label
var _next_flight_label: Label
var aircraft_name_label: Label
var aircraft_summary_label: Label
var aircraft_status_label: Label
var aircraft_preview_label: Label
var limits_label: Label
## UI-16: the update card (ui/update_notice.gd), created the first time show_update() is called.
var update_notice: UpdateNotice
var _fly_sent := false
## UI-06d-R1: frames before the column's scroll follows the keyboard focus (see _process).
var _settle_frames := 3
var _pages: Array[VBoxContainer] = []
var _page_buttons: Array[Button] = []
var _scroll: ScrollContainer
var _flight_device_name := ""
var _menu_device_name := ""
var _controller_state_received := false
var _legend_rows: Array = []
var _left_layout: VBoxContainer
var _header: HBoxContainer
var _header_actions: HBoxContainer
var _brand_label: Label
var _beta_badge: PanelContainer
var _version_label: Label
var _version_shown := false
var _rail_scrim: TextureRect
var _top_scrim: TextureRect
var _page_host: VBoxContainer
var _navigation: GridContainer
var _navigation_in_scroll := false
## Optimization review row 10: queued responsive-layout requests. Only the last queued request of a burst applies, at
## the same message-queue position as the former final duplicate pass; the layout is a fixed point after one pass.
var _layout_requests := 0
## Memoized WindPresets.current_id(): a pure function of the weather and the rotorcraft flag.
var _wind_id_config: Variant = null
var _wind_id_rotorcraft := false
var _wind_id := ""
var _primary_actions: VBoxContainer
var _launch_notices: VBoxContainer
var _scroll_focus_mode: Control.FocusMode
var _last_gui_focus: Control
var _notice_scroll_from_action := false
var _field_card: PanelContainer
var _field_rows: VBoxContainer
var _field_heading: Label
## TPD-14a: the toy parachutes under Field & weather. Opening its options folds the field rows into this one button.
var parachutes: Parachutes
## SM-27: the show smoke, under the parachutes and with the same behavior.
var smoke: ShowSmoke
var fireworks: Fireworks
var aerotow: Aerotow
var _extras: Array[OptionCard] = []
var _compact_extras := false
var _field_fold: Button
var _change_aircraft: Button
var _conditions_row: GridContainer
var _nav_buttons: Array[Button] = []
var _catalog_buttons: Array[Button] = []
var _catalog_ids: PackedStringArray = []
var _pressed_catalog_row: Button
## UI-40o: the Hangar. Outside enlarged text the vehicle list leaves the narrow rail for a wide panel beside it,
## with family filters and a name search, so a long catalog stays easy to browse; the rail keeps the summary.
const HANGAR_FILTERS: Array[Array] = [["all", "All"], ["airplane", "Airplanes"], ["helicopter", "Helicopters"],
	["drone", "Drones"], ["airship", "Airships"], ["ground", "Cars & trucks"], ["boat", "Boats"]]
var _catalog_list: GridContainer
var _other_vehicles_heading: Label
var _hangar_panel: PanelContainer
var _hangar_body: VBoxContainer
var _hangar_scroll: ScrollContainer
var _hangar_count_label: Label
var _hangar_empty_label: Label
var reset_view: Button
var hangar_search: LineEdit
var _hangar_filter_buttons: Dictionary[String, Button] = {}
var _hangar_filter := "all"
var _hangar_mode := false
var _catalog_title: Label
var _catalog_intro: Label
var _flight_status_label: Label
var _flight_details: VBoxContainer
var _details_button: Button
var _details_chevron
var _requested_aircraft_id := ""
var _catalog_preview_label: Label
## UI-34b (UI-30 HN-3): off the Flight page, the pinned FLY says which aircraft it launches.
var _fly_caption: Label
## UI-34b (UI-30 SP-1, AS-2): beside the catalog on desktop layouts, what the selected aircraft is and its limits.
var _catalog_detail: ScrollContainer
var _detail_name_label: Label
var _detail_capability_label: Label
var _detail_summary_label: Label
var _detail_note_label: Label
var _detail_technical_heading: Label
var _detail_technical_label: Label


func _init(online_available := false) -> void:
	focus_fallback = _focus_launch_action
	close_requested.connect(_on_back_requested)
	name = "Home"
	kind = Kind.SIDEBAR
	theme = UiTheme.build() # keep this theme local to Home and its CanvasLayers
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE

	_rail_scrim = _gradient_rect("HomeRailScrim", false)
	_top_scrim = _gradient_rect("HomeTopScrim", true)
	add_child(_rail_scrim)
	add_child(_top_scrim)

	_header = HBoxContainer.new()
	_header.name = "HomeHeader"
	_header.anchor_right = 0.0
	_header.offset_top = 16.0
	_header.offset_bottom = 82.0
	_header.add_theme_constant_override("separation", 20)
	_header.mouse_filter = Control.MOUSE_FILTER_PASS
	add_child(_header)
	var identity := HBoxContainer.new()
	identity.name = "Brand"
	identity.add_theme_constant_override("separation", 12)
	identity.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	var wordmark := VBoxContainer.new()
	wordmark.add_theme_constant_override("separation", -6)
	_brand_label = _label("OpenRC", "HeaderLabel", false)
	wordmark.add_child(_brand_label)
	wordmark.add_child(_label("SIMULATOR", "SectionLabel", false))
	identity.add_child(wordmark)
	var badge := PanelContainer.new()
	badge.theme_type_variation = "Badge"
	badge.name = "BetaBadge"
	badge.custom_minimum_size = Vector2(68.0, 30.0)
	badge.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	badge.add_child(_label("BETA", "SectionLabel", false))
	_beta_badge = badge
	identity.add_child(badge)
	var build := BuildInfo.current()
	var version_label := _label(build.label if build.source == "export" else "development build", "SecondaryLabel", build.source != "export")
	version_label.name = "Version"
	version_label.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	version_label.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	version_label.autowrap_mode = TextServer.AUTOWRAP_OFF
	# UI-33 (UI-30 VC-8): an exported build shows its short version beside the badge; a development run keeps its
	# full identity in Help → About instead of a wrapped label in the brand.
	_version_shown = build.source == "export"
	version_label.visible = _version_shown
	_version_label = version_label
	identity.add_child(version_label)
	_header.add_child(identity)
	_header_actions = HBoxContainer.new()
	_header_actions.name = "HeaderActions"
	_header_actions.add_theme_constant_override("separation", 8)
	_header_actions.mouse_filter = Control.MOUSE_FILTER_PASS
	add_child(_header_actions)
	# UI-40p: which input flies the next flight, always visible; it opens Radio & controls.
	input_chip = _button("", "QuietButton")
	input_chip.name = "InputChip"
	input_chip.custom_minimum_size.y = 38
	input_chip.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	input_chip.autowrap_mode = TextServer.AUTOWRAP_OFF
	input_chip.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	input_chip.pressed.connect(func() -> void: controls_requested.emit(input_chip))
	_header_actions.add_child(input_chip)
	language_button = _button("", "QuietButton")
	language_button.name = "Language"
	language_button.custom_minimum_size.x = 200.0
	language_button.custom_minimum_size.y = 38
	language_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	language_button.autowrap_mode = TextServer.AUTOWRAP_OFF
	language_button.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	language_button.pressed.connect(func() -> void: language_requested.emit(next_language(current_language())))
	_header_actions.add_child(language_button)
	settings_button = _button("Settings", "QuietButton")
	settings_button.name = "Settings"
	settings_button.custom_minimum_size.x = 130.0
	settings_button.custom_minimum_size.y = 38
	settings_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	settings_button.autowrap_mode = TextServer.AUTOWRAP_OFF
	settings_button.pressed.connect(func() -> void: settings_requested.emit(settings_button))
	_header_actions.add_child(settings_button)

	_left_layout = VBoxContainer.new()
	_left_layout.name = "HomeRail"
	_left_layout.anchor_bottom = 1.0
	_left_layout.offset_bottom = -24.0
	_left_layout.add_theme_constant_override("separation", 8)
	_left_layout.mouse_filter = Control.MOUSE_FILTER_PASS
	add_child(_left_layout)
	var nav := GridContainer.new()
	nav.name = "HomeNavigation"
	nav.columns = 1
	nav.add_theme_constant_override("h_separation", 4)
	nav.add_theme_constant_override("v_separation", 3)
	_navigation = nav
	_left_layout.add_child(nav)
	var flight_nav := _nav_button("Flight", "Flight", 0)
	nav.add_child(flight_nav)
	# UI-39: the catalog page lists every vehicle; the former RC garage page is gone (node name kept for tools).
	# UI-40o: named after the Hangar it opens.
	var aircraft_nav := _nav_button("Hangar", "Aircraft", 1)
	nav.add_child(aircraft_nav)
	var practice_nav := _nav_button("Practice", "Practice", 2)
	nav.add_child(practice_nav)
	# UI-33 (UI-30 HN-2): the destinations above are pages; Workshop opens its own editor, last and marked.
	workshop_button = _button("Workshop", "HomeNav")
	workshop_button.name = "Workshop"
	workshop_button.custom_minimum_size.y = 38
	workshop_button.alignment = HORIZONTAL_ALIGNMENT_LEFT
	workshop_button.pressed.connect(func() -> void: workshop_requested.emit(workshop_button))
	Widgets.mark_row(workshop_button, "open")
	nav.add_child(workshop_button)
	_nav_buttons.append(workshop_button)
	# UI-40p: the radio is a destination of its own (an RC pilot's most used setup), not a footer utility.
	controls_button = _button("Radio & controls", "HomeNav")
	controls_button.name = "ControllerSettings"
	controls_button.custom_minimum_size.y = 38
	controls_button.alignment = HORIZONTAL_ALIGNMENT_LEFT
	controls_button.tooltip_text = "Set up, calibrate and test your radio or gamepad."
	controls_button.pressed.connect(func() -> void: controls_requested.emit(controls_button))
	Widgets.mark_row(controls_button, "open")
	nav.add_child(controls_button)
	_nav_buttons.append(controls_button)

	_scroll = ScrollContainer.new()
	_scroll.name = "HomeContentScroll"
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
	_scroll.follow_focus = false
	_scroll_focus_mode = _scroll.focus_mode
	_scroll.gui_input.connect(_on_notice_scroll_input)
	_scroll.focus_entered.connect(_on_notice_scroll_focus)
	_scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_left_layout.add_child(_scroll)
	_page_host = VBoxContainer.new()
	_page_host.name = "HomePages"
	_page_host.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_page_host.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_page_host.add_theme_constant_override("separation", 0)
	_page_host.mouse_filter = Control.MOUSE_FILTER_PASS
	_scroll.add_child(_page_host)

	var flight_page := VBoxContainer.new()
	flight_page.name = "FlightPage"
	flight_page.add_theme_constant_override("separation", 6)
	flight_page.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	flight_page.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_page_host.add_child(flight_page)
	_pages.append(flight_page)
	var heading := HBoxContainer.new()
	heading.name = "AircraftHeading"
	heading.add_theme_constant_override("separation", 4)
	_next_flight_label = _label("NEXT FLIGHT", "SectionLabel")
	_next_flight_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	heading.add_child(_next_flight_label)
	heading.resized.connect(_fit_next_flight_label)
	aircraft_count_label = _label("", "SecondaryLabel", false)
	aircraft_count_label.name = "AircraftCount"
	heading.add_child(aircraft_count_label)
	previous_button = Widgets.arrow_button("PreviousAircraft", "left")
	previous_button.pressed.connect(_step_vehicle.bind(-1))
	heading.add_child(previous_button)
	next_button = Widgets.arrow_button("NextAircraft", "right")
	next_button.pressed.connect(_step_vehicle.bind(1))
	heading.add_child(next_button)
	flight_page.add_child(heading)
	var flight_card := PanelContainer.new()
	flight_card.name = "PreparedFlight"
	flight_card.theme_type_variation = "Card"
	flight_page.add_child(flight_card)
	var flight_card_lines := VBoxContainer.new()
	flight_card_lines.add_theme_constant_override("separation", 3)
	flight_card.add_child(flight_card_lines)
	aircraft_name_label = _label("", "CardTitle", false)
	aircraft_name_label.name = "AircraftName"
	aircraft_name_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	flight_card_lines.add_child(aircraft_name_label)
	_flight_status_label = _label("", "SecondaryLabel", false)
	_flight_status_label.name = "AircraftCapability"
	_flight_status_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	flight_card_lines.add_child(_flight_status_label)
	aircraft_preview_label = _label("", "SecondaryLabel")
	aircraft_preview_label.name = "AircraftPreviewState"
	aircraft_preview_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	aircraft_preview_label.visible = false
	flight_card_lines.add_child(aircraft_preview_label)
	_change_aircraft = _button("Change aircraft", "HomeChoice")
	_change_aircraft.name = "ChangeAircraft"
	_change_aircraft.alignment = HORIZONTAL_ALIGNMENT_LEFT
	_change_aircraft.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_change_aircraft.pressed.connect(open_aircraft_catalog)
	Widgets.mark_row(_change_aircraft, "open")
	flight_card_lines.add_child(_change_aircraft)
	boat_energy_button = _button("", "HomeChoice")
	boat_energy_button.name = "BoatEnergy"
	Widgets.mark_row(boat_energy_button, "cycle")
	boat_energy_button.custom_minimum_size.y = 36
	boat_energy_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	boat_energy_button.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	boat_energy_button.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	boat_energy_button.alignment = HORIZONTAL_ALIGNMENT_LEFT
	boat_energy_button.visible = false
	boat_energy_button.pressed.connect(_cycle_boat_energy)
	flight_card_lines.add_child(boat_energy_button)
	start_button = _button("", "HomeChoice")
	start_button.name = "StartChoice"
	Widgets.mark_row(start_button, "cycle")
	start_button.custom_minimum_size.y = 36
	start_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	start_button.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	start_button.alignment = HORIZONTAL_ALIGNMENT_LEFT
	start_button.pressed.connect(_cycle_start_choice)
	flight_card_lines.add_child(start_button)

	_field_card = PanelContainer.new()
	_field_card.name = "FieldSetup"
	_field_card.theme_type_variation = "Card"
	_field_card.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	_field_card.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	add_child(_field_card)
	_field_rows = VBoxContainer.new()
	_field_rows.name = "FieldRows"
	_field_rows.add_theme_constant_override("separation", 4)
	_field_card.add_child(_field_rows)
	_field_heading = _label("Field & weather", "SectionLabel")
	_field_heading.uppercase = true
	_field_rows.add_child(_field_heading)
	_field_fold = _button("Field & weather", "HomeChoice")
	_field_fold.name = "UnfoldField"
	_field_fold.alignment = HORIZONTAL_ALIGNMENT_LEFT
	_field_fold.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_field_fold.hide()
	Widgets.mark_row(_field_fold, "open")
	_field_fold.pressed.connect(func() -> void:
		_close_extras()
		landscape_button.grab_focus())
	_field_rows.add_child(_field_fold)
	_conditions_row = GridContainer.new()
	_conditions_row.name = "FlightConditions"
	_conditions_row.columns = 1
	_conditions_row.add_theme_constant_override("h_separation", 4)
	_conditions_row.add_theme_constant_override("v_separation", 2)
	landscape_button = _button("", "HomeChoice")
	landscape_button.name = "Landscape"
	Widgets.mark_row(landscape_button, "cycle")
	landscape_button.custom_minimum_size.y = 38
	landscape_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	landscape_button.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	landscape_button.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	landscape_button.alignment = HORIZONTAL_ALIGNMENT_LEFT
	landscape_button.pressed.connect(func() -> void:
		var ids: Array[String] = Landscapes.ids()
		landscape_requested.emit(ids[(ids.find(landscape_id) + 1) % ids.size()]))
	_field_rows.add_child(landscape_button)
	_landscape_import_button = _button("Import scenery", "HomeChoice")
	_landscape_import_button.name = "ImportScenery"
	_landscape_import_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_landscape_import_button.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_landscape_import_button.alignment = HORIZONTAL_ALIGNMENT_LEFT
	Widgets.mark_row(_landscape_import_button, "open")
	_landscape_import_button.pressed.connect(_open_landscape_import)
	set_landscape(landscape_id)
	_field_rows.add_child(_conditions_row)
	# UI-40q: the common wind presets in one press, like the landscape and the time; Conditions keeps the fine-tune.
	wind_button = _button("", "HomeChoice")
	wind_button.name = "WindPreset"
	Widgets.mark_row(wind_button, "cycle")
	wind_button.custom_minimum_size.y = 38
	wind_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	wind_button.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART # a long name wraps instead of widening the rail
	wind_button.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	wind_button.alignment = HORIZONTAL_ALIGNMENT_LEFT
	wind_button.pressed.connect(func() -> void:
		wind_preset_requested.emit(WindPresets.next_id(weather_config, Catalog.is_rotorcraft(aircraft_id), 1,
			custom_wind_available)))
	_conditions_row.add_child(wind_button)
	weather_button = _button("", "HomeChoice")
	weather_button.name = "Weather"
	Widgets.mark_row(weather_button, "open")
	weather_button.custom_minimum_size.y = 38
	weather_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	weather_button.autowrap_mode = TextServer.AUTOWRAP_OFF
	weather_button.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	weather_button.alignment = HORIZONTAL_ALIGNMENT_LEFT
	weather_button.pressed.connect(func() -> void: weather_requested.emit(weather_button))
	time_button = _button("", "HomeChoice")
	time_button.name = "TimeOfDay"
	Widgets.mark_row(time_button, "cycle")
	time_button.custom_minimum_size.y = 38
	time_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	time_button.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	time_button.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	time_button.alignment = HORIZONTAL_ALIGNMENT_LEFT
	time_button.pressed.connect(func() -> void: time_requested.emit(Conditions.next_home_choice(time_of_day)))
	_conditions_row.add_child(time_button)
	# UI-40q: the quick choices first, then the two editors; in the compact two-column grid they share a row.
	_conditions_row.add_child(weather_button)
	_conditions_row.add_child(_landscape_import_button)
	parachutes = Parachutes.new()
	parachutes.workshop_requested.connect(func(from: Control) -> void: toy_workshop_requested.emit(from))
	smoke = ShowSmoke.new()
	fireworks = Fireworks.new()
	aerotow = Aerotow.new()
	aerotow.choice_changed.connect(func(_choice: String) -> void: reapply_start_preference())
	_extras = [parachutes, smoke, fireworks, aerotow]
	for card: OptionCard in _extras:
		card.set_anchors_preset(Control.PRESET_TOP_RIGHT)
		card.grow_horizontal = Control.GROW_DIRECTION_BEGIN
		card.opened_changed.connect(_extra_opened.bind(card))
		add_child(card)
		card.resized.connect(_stack_extras)
		card.item_rect_changed.connect(func() -> void:
			if not card.in_place and card.row.has_focus():
				_ensure_scrolled_focus.call_deferred())
	_field_card.resized.connect(_stack_extras)
	control_label = _label("", "SecondaryLabel", false)
	control_label.name = "FlightInputSummary"
	control_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	control_label.visible = false # UI-40p: the header chip names the flight input; this keeps its text and tooltip
	flight_page.add_child(control_label)
	controller_prompt_label = _label("", "SecondaryLabel", false)
	controller_prompt_label.name = "MenuInputSummary"
	controller_prompt_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	controller_prompt_label.visible = false
	note_label = _label("", "SecondaryLabel", false)
	note_label.name = "HomeNotice"
	note_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	note_label.visible = false
	stock_selection_notice = _label("", "SecondaryLabel", false)
	stock_selection_notice.name = "StockSelectionNotice"
	stock_selection_notice.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	stock_selection_notice.visible = false
	var disclosure_row := HBoxContainer.new()
	disclosure_row.name = "FlightDetailsDisclosure"
	disclosure_row.add_theme_constant_override("separation", 4)
	_details_chevron = KeyCap.Arrow.new()
	_details_chevron.name = "FlightDetailsChevron"
	_details_chevron.custom_minimum_size = Vector2(12, 12)
	_details_chevron.direction = "right"
	disclosure_row.add_child(_details_chevron)
	_details_button = _button("More flight details", "QuietButton")
	_details_button.name = "FlightDetailsToggle"
	_details_button.custom_minimum_size.y = 32
	_details_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_details_button.alignment = HORIZONTAL_ALIGNMENT_LEFT
	_details_button.pressed.connect(_toggle_flight_details)
	disclosure_row.add_child(_details_button)
	flight_page.add_child(disclosure_row)
	_flight_details = VBoxContainer.new()
	_flight_details.name = "FlightDetails"
	_flight_details.add_theme_constant_override("separation", 4)
	_flight_details.visible = false
	flight_page.add_child(_flight_details)
	aircraft_summary_label = _label("", "SecondaryLabel")
	aircraft_summary_label.name = "AircraftSummary"
	aircraft_summary_label.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	aircraft_summary_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_flight_details.add_child(aircraft_summary_label)
	aircraft_status_label = _label("", "SecondaryLabel")
	aircraft_status_label.name = "AircraftStatus"
	aircraft_status_label.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	aircraft_status_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_flight_details.add_child(aircraft_status_label)
	limits_label = _label("", "SecondaryLabel")
	limits_label.name = "LaunchLimits"
	limits_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_flight_details.add_child(limits_label)
	companions_button = _button("Flight companions", "QuietButton")
	companions_button.name = "FlightCompanions"
	companions_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	companions_button.alignment = HORIZONTAL_ALIGNMENT_LEFT
	companions_button.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	companions_button.pressed.connect(func() -> void: companions_requested.emit(companions_button))
	_flight_details.add_child(companions_button)
	# BAT-13: the battery mode is a launch detail; the collapsed flight card has no spare height (test_ui_home).
	battery_button = _button("", "HomeChoice")
	battery_button.name = "BatteryChoice"
	Widgets.mark_row(battery_button, "cycle")
	battery_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	battery_button.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	battery_button.alignment = HORIZONTAL_ALIGNMENT_LEFT
	battery_button.visible = false
	battery_button.pressed.connect(_cycle_battery_mode)
	_flight_details.add_child(battery_button)
	battery_box_button = _button("", "HomeChoice")
	battery_box_button.name = "BatteryBoxChoice"
	Widgets.mark_row(battery_box_button, "cycle")
	battery_box_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	battery_box_button.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	battery_box_button.alignment = HORIZONTAL_ALIGNMENT_LEFT
	battery_box_button.visible = false
	battery_box_button.pressed.connect(func() -> void: set_battery_box(battery_box, not battery_box_enabled))
	_flight_details.add_child(battery_box_button)
	var charger_clock := Timer.new()
	charger_clock.name = "ChargerClock"
	charger_clock.wait_time = 5.0
	charger_clock.autostart = true
	charger_clock.timeout.connect(_refresh_battery_box)
	add_child(charger_clock)
	fuel_button = _button("", "HomeChoice")
	fuel_button.name = "FuelChoice"
	Widgets.mark_row(fuel_button, "cycle")
	fuel_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	fuel_button.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	fuel_button.alignment = HORIZONTAL_ALIGNMENT_LEFT
	fuel_button.visible = false
	fuel_button.pressed.connect(_cycle_fuel_fill)
	_flight_details.add_child(fuel_button)
	_flight_details.add_child(controller_prompt_label)
	keys_legend = GridContainer.new()
	keys_legend.name = "FlightControlsLegend"
	keys_legend.columns = 2
	keys_legend.add_theme_constant_override("h_separation", 12)
	keys_legend.add_theme_constant_override("v_separation", 4)
	_flight_details.add_child(keys_legend)

	var aircraft_page := VBoxContainer.new()
	aircraft_page.name = "AircraftPage"
	aircraft_page.add_theme_constant_override("separation", 6)
	aircraft_page.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	aircraft_page.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_page_host.add_child(aircraft_page)
	_pages.append(aircraft_page)
	_catalog_title = _label("VEHICLE CATALOG", "SectionTitle")
	aircraft_page.add_child(_catalog_title)
	var catalog_intro := _label("Choose a vehicle for the next session.", "SecondaryLabel")
	_catalog_intro = catalog_intro
	catalog_intro.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	catalog_intro.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	aircraft_page.add_child(catalog_intro)
	_statistics_aircraft_summary = _label("", "SecondaryLabel")
	_statistics_aircraft_summary.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	aircraft_page.add_child(_statistics_aircraft_summary)
	aircraft_statistics_button = _button("Aircraft statistics", "QuietButton")
	aircraft_statistics_button.name = "AircraftStatistics"
	aircraft_statistics_button.pressed.connect(func() -> void: statistics_requested.emit(aircraft_statistics_button, aircraft_id))
	aircraft_page.add_child(aircraft_statistics_button)
	# F4U-20-R1: keep paint reachable when the catalog scrolls to the selected aircraft.
	# Flight shows the same control beside the model, keeping the setup rail free.
	_preview_paint_slot = VBoxContainer.new()
	_preview_paint_slot.name = "PreviewPaint"
	_preview_paint_slot.set_anchors_and_offsets_preset(Control.PRESET_RIGHT_WIDE)
	_preview_paint_slot.alignment = BoxContainer.ALIGNMENT_END
	_preview_paint_slot.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_preview_paint_slot)
	_livery_row = VBoxContainer.new()
	_livery_row.name = "AircraftPaint"
	# Its wrapped caption can shrink after the first layout of a newly opened Hangar.
	_livery_row.minimum_size_changed.connect(_update_hangar_bottom)
	_left_layout.add_child(_livery_row)
	_left_layout.move_child(_livery_row, _scroll.get_index())
	_livery_row.visible = false
	livery_button = _button("", "")
	livery_button.name = "LiveryChoice"
	Widgets.mark_row(livery_button, "open")
	livery_button.custom_minimum_size.y = 40
	livery_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	livery_button.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	livery_button.alignment = HORIZONTAL_ALIGNMENT_LEFT
	livery_button.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED # built with tr(); livery names are proper names
	livery_button.visible = false
	livery_button.pressed.connect(func() -> void: livery_picker_requested.emit(livery_button))
	# The paint row grows upward from FLY's level: the existing paint button stays the bottom one.
	explore_button = _row_action("ExploreModel")
	explore_button.pressed.connect(func() -> void: explore_requested.emit(explore_button))
	variants_button = _row_action("VariantChoice")
	variants_button.pressed.connect(func() -> void: variants_requested.emit(variants_button))
	_livery_row.add_child(livery_button)
	# UI-34c (UI-30 AS-5): the catalog shows the same preview state as the Flight card.
	_catalog_preview_label = _label("", "SecondaryLabel")
	_catalog_preview_label.name = "CatalogPreviewState"
	_catalog_preview_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_catalog_preview_label.visible = false
	aircraft_page.add_child(_catalog_preview_label)
	var catalog_list := GridContainer.new()
	_catalog_list = catalog_list
	catalog_list.name = "AircraftCatalog"
	catalog_list.columns = 1
	catalog_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	catalog_list.add_theme_constant_override("h_separation", 8)
	catalog_list.add_theme_constant_override("v_separation", 6)
	aircraft_page.add_child(catalog_list)
	for id: String in Roster.ids():
		var activity := Roster.is_activity(id)
		if activity and _catalog_ids.size() == Catalog.player_ids().size():
			var group := _label("OTHER RC VEHICLES", "SectionLabel")
			group.name = "OtherVehiclesHeading"
			_other_vehicles_heading = group
			catalog_list.add_child(group)
		var item := _button("", "HomeAction")
		item.name = ("Vehicle_%s" if activity else "Aircraft_%s") % id.replace("-", "_")
		item.toggle_mode = true
		item.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		item.custom_minimum_size.y = 54
		item.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		item.alignment = HORIZONTAL_ALIGNMENT_LEFT
		item.clip_text = false
		item.text_overrun_behavior = TextServer.OVERRUN_NO_TRIMMING
		item.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
		var selected_style := theme.get_stylebox("pressed", "HomeAction").duplicate() as StyleBoxFlat
		selected_style.bg_color = Color(UiTheme.FOCUS, 0.12)
		selected_style.border_width_left = 3
		selected_style.border_color = UiTheme.FOCUS
		item.add_theme_stylebox_override("pressed", selected_style)
		item.add_theme_stylebox_override("hover_pressed", selected_style)
		item.add_theme_color_override("font_pressed_color", UiTheme.FOCUS)
		item.add_theme_color_override("font_hover_pressed_color", UiTheme.FOCUS)
		item.pressed.connect(_request_vehicle.bind(id))
		catalog_list.add_child(item)
		_catalog_buttons.append(item)
		_catalog_ids.append(id)
	_update_catalog_row_labels()

	var practice_page := VBoxContainer.new()
	practice_page.name = "PracticePage"
	practice_page.add_theme_constant_override("separation", 6)
	practice_page.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	practice_page.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_page_host.add_child(practice_page)
	_pages.append(practice_page)
	_practice_title = _label("Practice", "SectionTitle")
	practice_page.add_child(_practice_title)
	_practice_intro = _label(
		"Review a random setup, or practice with system failures.",
		"SecondaryLabel"
	)
	_practice_intro.name = "PracticeSummary"
	_practice_intro.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	practice_page.add_child(_practice_intro)
	_statistics_pilot_summary = _label("", "SecondaryLabel")
	_statistics_pilot_summary.name = "PilotStatisticsSummary"
	_statistics_pilot_summary.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	practice_page.add_child(_statistics_pilot_summary)
	# Beside its Pilot total card, as Aircraft statistics is on the Aircraft page: a pinned rail row would push
	# the default Flight page into scrolling at 1080p.
	statistics_button = _button("Statistics · Pilot total", "QuietButton")
	statistics_button.name = "Statistics"
	statistics_button.custom_minimum_size.y = 34
	statistics_button.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	statistics_button.pressed.connect(func() -> void: statistics_requested.emit(statistics_button, ""))
	practice_page.add_child(statistics_button)
	landing_practice_button = _button("Landing practice", "HomeChoice")
	landing_practice_button.name = "LandingPractice"
	landing_practice_button.alignment = HORIZONTAL_ALIGNMENT_LEFT
	landing_practice_button.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	landing_practice_button.custom_minimum_size.y = 42
	Widgets.mark_row(landing_practice_button, "open")
	landing_practice_button.pressed.connect(show_landing_briefing)
	practice_page.add_child(landing_practice_button)
	natural_random_button = _button("Natural Random", "HomeChoice")
	natural_random_button.name = "NaturalRandom"
	natural_random_button.alignment = HORIZONTAL_ALIGNMENT_LEFT # UI-33 (UI-30 HN-6): a row that opens a screen
	natural_random_button.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	Widgets.mark_row(natural_random_button, "open")
	natural_random_button.custom_minimum_size.y = 42
	natural_random_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	natural_random_button.pressed.connect(func() -> void: natural_random_requested.emit(natural_random_button))
	practice_page.add_child(natural_random_button)
	failures_button = _button("Failure practice", "HomeChoice")
	failures_button.name = "Failures"
	failures_button.alignment = HORIZONTAL_ALIGNMENT_LEFT
	failures_button.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	Widgets.mark_row(failures_button, "open")
	failures_button.custom_minimum_size.y = 42
	failures_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	failures_button.pressed.connect(func() -> void: failures_requested.emit(failures_button))
	practice_page.add_child(failures_button)
	failure_summary_label = _label("", "SecondaryLabel", false)
	failure_summary_label.name = "FailureSummary"
	failure_summary_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	practice_page.add_child(failure_summary_label)
	trim_practice_button = _button("Trim practice", "HomeChoice")
	trim_practice_button.name = "TrimPractice"
	trim_practice_button.alignment = HORIZONTAL_ALIGNMENT_LEFT
	# Keep long translations within the rail without truncating the action.
	trim_practice_button.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	Widgets.mark_row(trim_practice_button, "open")
	trim_practice_button.custom_minimum_size.y = 42
	trim_practice_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	trim_practice_button.pressed.connect(func() -> void: trim_practice_requested.emit(trim_practice_button))
	practice_page.add_child(trim_practice_button)
	trim_practice_summary_label = _label("", "SecondaryLabel", false)
	trim_practice_summary_label.name = "TrimPracticeSummary"
	trim_practice_summary_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	practice_page.add_child(trim_practice_summary_label)

	var primary_actions := VBoxContainer.new()
	primary_actions.name = "PrimaryActions"
	primary_actions.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	primary_actions.add_theme_constant_override("separation", 0)
	_left_layout.add_child(primary_actions)
	_primary_actions = primary_actions
	_launch_notices = VBoxContainer.new()
	_launch_notices.name = "LaunchNotices"
	_launch_notices.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_launch_notices.add_theme_constant_override("separation", 0)
	primary_actions.add_child(_launch_notices)
	_launch_notices.add_child(note_label)
	basic_graphics_notice = _label("", "SecondaryLabel")
	basic_graphics_notice.name = "BasicGraphicsNotice"
	basic_graphics_notice.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	basic_graphics_notice.hide()
	_launch_notices.add_child(basic_graphics_notice)
	gpu_review_button = _button("GPU changed · Preview new settings", "QuietButton")
	gpu_review_button.name = "GpuReview"
	gpu_review_button.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	gpu_review_button.hide()
	gpu_review_button.pressed.connect(func() -> void: gpu_review_requested.emit(gpu_review_button))
	_launch_notices.add_child(gpu_review_button)
	_launch_notices.add_child(stock_selection_notice)
	launch_warning = _label("", "SecondaryLabel", false)
	launch_warning.name = "LaunchConditionsNotice"
	launch_warning.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	launch_warning.visible = false
	_launch_notices.add_child(launch_warning)
	review_conditions_button = _button("Review Conditions", "QuietButton")
	review_conditions_button.name = "ReviewLaunchConditions"
	review_conditions_button.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	review_conditions_button.custom_minimum_size.y = 38
	review_conditions_button.visible = false
	review_conditions_button.pressed.connect(func() -> void: weather_requested.emit(review_conditions_button))
	primary_actions.add_child(review_conditions_button)
	failure_launch_notice = _label("", "SecondaryLabel", false)
	failure_launch_notice.name = "FailureLaunchNotice"
	failure_launch_notice.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	failure_launch_notice.visible = false
	_launch_notices.add_child(failure_launch_notice)
	fly_button = _button("FLY", "CompactPrimaryButton")
	fly_button.name = "Fly"
	fly_button.custom_minimum_size.y = 56
	fly_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	fly_button.pressed.connect(_on_fly)
	_fly_caption = _label("", "SecondaryLabel", false)
	_fly_caption.name = "FlyCaption"
	_fly_caption.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_fly_caption.visible = false
	primary_actions.add_child(_fly_caption)
	primary_actions.add_child(fly_button)
	# Long translated labels wrap as whole buttons while preserving the text size.
	var utility_row := HFlowContainer.new()
	_utility_row = utility_row
	utility_row.name = "HomeUtilities"
	utility_row.add_theme_constant_override("h_separation", 4)
	utility_row.add_theme_constant_override("v_separation", 4)
	_left_layout.add_child(utility_row)
	if online_available:
		online_button = _button("Multiplayer (Experimental)", "QuietButton")
		online_button.name = "Online"
		online_button.custom_minimum_size = Vector2(86, 34)
		online_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		online_button.pressed.connect(func() -> void: online_requested.emit())
		utility_row.add_child(online_button)
	help_button = _button("Help", "QuietButton")
	help_button.name = "Help"
	help_button.custom_minimum_size.y = 34
	help_button.custom_minimum_size.x = 64
	help_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	help_button.pressed.connect(func() -> void: help_requested.emit(help_button))
	utility_row.add_child(help_button)
	quit_button = _button("Quit", "QuietButton")
	quit_button.name = "Quit"
	quit_button.custom_minimum_size.y = 34
	quit_button.custom_minimum_size.x = 64
	quit_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	quit_button.pressed.connect(func() -> void: quit_requested.emit())
	# UI-40n (UI-30 HN-4): Quit keeps its own end of the row, away from Help.
	var utility_gap := Control.new()
	utility_gap.name = "UtilityGap"
	utility_gap.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	utility_gap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	utility_row.add_child(utility_gap)
	utility_row.add_child(quit_button)
	_refresh_statistics_summary()
	input_chip.clip_text = true
	input_chip.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	for utility_button: Button in [language_button, settings_button, help_button, quit_button]:
		utility_button.clip_text = false
		utility_button.text_overrun_behavior = TextServer.OVERRUN_NO_TRIMMING
		utility_button.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	for header_button in [language_button, settings_button, input_chip]:
		header_button.autowrap_mode = TextServer.AUTOWRAP_OFF

	_build_catalog_detail()
	_select_page(0)
	set_aircraft(aircraft_id)


func _build_catalog_detail() -> void:
	_catalog_detail = ScrollContainer.new()
	_catalog_detail.name = "AircraftDetails"
	_catalog_detail.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_catalog_detail.get_v_scroll_bar().focus_mode = Control.FOCUS_ALL
	_catalog_detail.visible = false
	add_child(_catalog_detail)
	var card := PanelContainer.new()
	card.theme_type_variation = "Card"
	card.mouse_filter = Control.MOUSE_FILTER_PASS
	card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	card.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	_catalog_detail.add_child(card)
	var lines := VBoxContainer.new()
	lines.add_theme_constant_override("separation", 8)
	card.add_child(lines)
	_detail_name_label = _label("", "CardTitle", false)
	_detail_capability_label = _label("", "SectionLabel", false)
	_detail_summary_label = _label("", "SecondaryLabel", false)
	_detail_note_label = _label("", "SecondaryLabel", false)
	# UI-40d: the engineering note is kept for the curious, under its own heading in the details card.
	_detail_technical_heading = _label("Technical details", "SectionLabel", false)
	_detail_technical_heading.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_INHERIT
	_detail_technical_label = _label("", "SecondaryLabel", false)
	for label: Label in [_detail_name_label, _detail_capability_label, _detail_summary_label, _detail_note_label,
			_detail_technical_heading, _detail_technical_label]:
		label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		if label != _detail_technical_heading:
			label.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED # built with tr()
		lines.add_child(label)


func _build_hangar() -> void:
	_hangar_panel = PanelContainer.new()
	_hangar_panel.name = "Hangar"
	_hangar_panel.theme_type_variation = "Card"
	_hangar_panel.visible = false
	add_child(_hangar_panel)
	_hangar_body = VBoxContainer.new()
	_hangar_body.add_theme_constant_override("separation", 8)
	_hangar_panel.add_child(_hangar_body)
	var heading := HBoxContainer.new()
	var title := _label("HANGAR", "SectionTitle")
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	heading.add_child(title)
	_hangar_count_label = _label("", "SecondaryLabel")
	_hangar_count_label.name = "HangarCount"
	_hangar_count_label.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED # built with tr()
	_hangar_count_label.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	heading.add_child(_hangar_count_label)
	_hangar_body.add_child(heading)
	var filters := HFlowContainer.new()
	filters.name = "HangarFilters"
	filters.add_theme_constant_override("h_separation", 6)
	filters.add_theme_constant_override("v_separation", 6)
	_hangar_body.add_child(filters)
	var group := ButtonGroup.new()
	var families := {}
	for id: String in _catalog_ids:
		families[hangar_family(id)] = true
	for filter: Array in HANGAR_FILTERS:
		if filter[0] != "all" and not families.has(filter[0]):
			continue
		var chip := Widgets.button(filter[1], "HomeTab", "HangarFilter_%s" % filter[0])
		chip.toggle_mode = true
		chip.button_group = group
		chip.custom_minimum_size.y = 34
		chip.set_pressed_no_signal(filter[0] == _hangar_filter)
		chip.pressed.connect(set_hangar_filter.bind(str(filter[0])))
		filters.add_child(chip)
		_hangar_filter_buttons[str(filter[0])] = chip
	filters.visible = families.size() > 1
	hangar_search = LineEdit.new()
	hangar_search.name = "HangarSearch"
	hangar_search.placeholder_text = "Search by name"
	hangar_search.clear_button_enabled = true
	hangar_search.text_changed.connect(func(_text: String) -> void: _apply_hangar_filter())
	_hangar_body.add_child(hangar_search)
	_hangar_scroll = ScrollContainer.new()
	_hangar_scroll.name = "HangarList"
	_hangar_scroll.follow_focus = true
	_hangar_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_hangar_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_hangar_body.add_child(_hangar_scroll)
	_hangar_empty_label = _label("No vehicle matches this search.", "SecondaryLabel")
	_hangar_empty_label.name = "HangarEmpty"
	_hangar_empty_label.visible = false
	_hangar_body.add_child(_hangar_empty_label)


## Match each roster id to a Hangar filter chip.
static func hangar_family(id: String) -> String:
	match Roster.family(id):
		Roster.MULTIROTOR: return "drone"
		Roster.AIRSHIP: return "airship"
		Roster.GROUND: return "ground"
		Roster.BOAT: return "boat"
	return "helicopter" if Catalog.is_rotorcraft(id) else "airplane"


## Show one family or all available vehicles.
func set_hangar_filter(filter: String) -> void:
	if not _hangar_filter_buttons.has(filter):
		return
	_hangar_filter = filter
	for key: String in _hangar_filter_buttons:
		_hangar_filter_buttons[key].set_pressed_no_signal(key == filter)
	_apply_hangar_filter()


## The Hangar ends above the corner paint row, which appears and disappears with the selected vehicle's paints.
func _update_hangar_bottom() -> void:
	if not _hangar_mode or _hangar_panel == null or not is_inside_tree():
		return
	var paint_reserve := 0.0
	if _livery_row != null and _livery_row.get_parent() == _preview_paint_slot and _livery_row.visible:
		paint_reserve = _livery_row.get_combined_minimum_size().y + 16.0
	_hangar_panel.offset_bottom = get_viewport_rect().size.y - 24.0 - paint_reserve


## Shape variants share one row. Keep the exact selection for details, paint and flight.
func _catalog_index(id: String) -> int:
	return _catalog_ids.find(Catalog.variant_base(id))


## The selected vehicle's row, or the first row the Hangar filters still show.
func _catalog_focus_target() -> Button:
	var selected := _catalog_buttons[maxi(0, _catalog_index(selected_id()))]
	if selected.visible:
		return selected
	for button: Button in _catalog_buttons:
		if button.visible:
			return button
	return selected


func is_hangar_shown() -> bool:
	return _hangar_mode and _hangar_panel != null and _hangar_panel.visible


## Filters and search apply only while the Hangar is shown; the rail list always lists every vehicle.
func _apply_hangar_filter() -> void:
	if _catalog_list == null:
		return
	var focused := get_viewport().gui_get_focus_owner() if is_inside_tree() else null
	# A typed Array[Button] refuses has() with any other control (a slider in Conditions, for example).
	var focused_row := focused is Button and _catalog_buttons.has(focused)
	var query := hangar_search.text.strip_edges().to_lower() if hangar_search != null else ""
	var shown := 0
	for index in _catalog_ids.size():
		var id: String = _catalog_ids[index]
		var visible := true
		if _hangar_mode and _hangar_filter != "all":
			visible = hangar_family(id) == _hangar_filter
		if visible and _hangar_mode and not query.is_empty():
			var entry: Dictionary = Roster.entry(id)
			visible = tr(Roster.short_name(id)).to_lower().contains(query) or str(entry.get("name", "")).to_lower().contains(query) \
				or tr(str(entry.get("summary", ""))).to_lower().contains(query)
		_catalog_buttons[index].visible = visible
		shown += 1 if visible else 0
	if _other_vehicles_heading != null:
		_other_vehicles_heading.visible = not _hangar_mode
	if _hangar_count_label != null:
		_hangar_count_label.text = tr("%d of %d") % [shown, _catalog_ids.size()] if shown != _catalog_ids.size() \
			else tr("%d vehicles") % _catalog_ids.size()
	if _hangar_empty_label != null:
		_hangar_empty_label.visible = _hangar_mode and shown == 0
	if focused_row and not (focused as Control).visible:
		var target := _catalog_focus_target()
		(target if target.visible else hangar_search as Control).grab_focus()
	_update_livery_row() # the Hangar nav and the corner paint lead to the first visible row


## UI-40o: moves the list into the Hangar beside the rail (Vehicles page, normal text) or back into the rail.
func _place_hangar(viewport_size: Vector2, inset: float, span: float, rail_width: float, top: float, compact: bool,
		large_text: bool) -> void:
	if _catalog_list == null:
		return
	var hangar := not large_text and _pages[1].visible
	if _hangar_panel == null:
		if not hangar:
			return # built on the first Hangar visit, so a Home rebuild never pays for it
		_build_hangar()
	var target: Node = _hangar_scroll if hangar else _pages[1]
	if _catalog_list.get_parent() != target:
		var focused := get_viewport().gui_get_focus_owner()
		var restore := is_instance_valid(focused) and _catalog_list.is_ancestor_of(focused)
		_catalog_list.reparent(target, false)
		if target == _pages[1]:
			_pages[1].move_child(_catalog_list, _catalog_preview_label.get_index() + 1)
		if restore:
			focused.grab_focus()
	_hangar_mode = hangar
	_hangar_panel.visible = hangar
	# The Hangar names the list; the rail keeps the selected vehicle's statistics.
	_catalog_title.visible = not hangar
	_catalog_intro.visible = not hangar
	if hangar:
		var left := inset + span + rail_width + (16.0 if compact else 32.0)
		# Compact windows trade a little scene width for two columns, so most of the list shows without scrolling.
		var width := clampf(viewport_size.x * (0.33 if compact else 0.28), 340.0, 600.0)
		_hangar_panel.offset_left = left
		_hangar_panel.offset_right = left + width
		_hangar_panel.offset_top = top
		_update_hangar_bottom()
		_catalog_list.columns = 2 if width >= 420.0 else 1
	else:
		_catalog_list.columns = 1
	var dense := hangar and compact
	for chip: Button in _hangar_filter_buttons.values():
		if dense:
			_set_responsive_font(chip, 18)
		else:
			chip.remove_theme_font_size_override("font_size")
		chip.custom_minimum_size.y = 30.0 if dense else 34.0
	for item: Button in _catalog_buttons:
		if dense:
			_set_responsive_font(item, 18)
		else:
			item.remove_theme_font_size_override("font_size")
		item.custom_minimum_size.y = 46.0 if dense else 54.0
	_apply_hangar_filter()


func _update_catalog_detail() -> void:
	if _catalog_detail == null:
		return
	var shown_id := _requested_aircraft_id if not _requested_aircraft_id.is_empty() else selected_id()
	var entry: Dictionary = Roster.entry(shown_id)
	_detail_name_label.text = tr(entry.get("name", ""))
	_detail_capability_label.text = tr("Flyable") if entry.get("status") == Catalog.FLYABLE \
		else tr("Experimental") if entry.get("status") == Catalog.EXPERIMENTAL else tr("Preview only")
	_detail_summary_label.text = tr(entry.get("summary", ""))
	_detail_note_label.text = tr(PlayerNotes.player_note(entry))
	_detail_technical_label.text = tr(entry.get("status_note", ""))
	_detail_technical_heading.visible = not _detail_technical_label.text.is_empty() \
		and _detail_technical_label.text != _detail_note_label.text
	_detail_technical_label.visible = _detail_technical_heading.visible


func _update_catalog_detail_visibility() -> void:
	if _catalog_detail == null or _pages.size() < 2:
		return
	var viewport_size := get_viewport_rect().size if is_inside_tree() else Vector2(1920.0, 1080.0)
	var compact := viewport_size.x < 1500.0 or viewport_size.y < 850.0
	_catalog_detail.visible = _pages[1].visible and not compact


func _nav_button(label: String, node_name: String, page_index: int) -> Button:
	var button := _button(label, "HomeNav")
	button.name = "Nav%s" % node_name
	button.toggle_mode = true
	button.custom_minimum_size.y = 38
	button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	button.alignment = HORIZONTAL_ALIGNMENT_LEFT
	button.pressed.connect(_select_page.bind(page_index))
	_page_buttons.append(button)
	_nav_buttons.append(button)
	return button


func _request_vehicle(id: String) -> void:
	if not Roster.has(id):
		return
	id = Catalog.canonical_id(id)
	_requested_aircraft_id = id
	_update_catalog_selection()
	var selected_index := _catalog_index(id)
	if selected_index >= 0 and is_inside_tree() and _catalog_buttons[selected_index].visible:
		_catalog_buttons[selected_index].grab_focus()
	if is_inside_tree() and _pages[1].visible:
		_schedule_selected_aircraft_reveal()
	_emit_vehicle_request(id)


## UI-39: the Flight page arrows step through every vehicle, aircraft first.
func _step_vehicle(delta: int) -> void:
	preview_direction = signi(delta)
	var id := Roster.step(selected_id(), delta)
	if not id.is_empty():
		_emit_vehicle_request(id)


func _emit_vehicle_request(id: String) -> void:
	if Roster.is_activity(id):
		activity_requested.emit(id)
	else:
		aircraft_requested.emit(id)


func focused_arrow() -> int:
	if not is_inside_tree() or not is_instance_valid(next_button) or not next_button.is_visible_in_tree():
		return 0
	var viewport := get_viewport()
	for control: Control in [viewport.gui_get_hovered_control(), viewport.gui_get_focus_owner()]:
		if control == previous_button: return -1
		if control == next_button: return 1
	return 0


func preview_row() -> String:
	if _pages.size() <= 1 or not _pages[1].visible:
		return ""
	var viewport := get_viewport()
	for control: Control in [viewport.gui_get_hovered_control(), viewport.gui_get_focus_owner()]:
		var row := _catalog_buttons.find(control)
		if row >= 0 and _catalog_buttons[row].is_visible_in_tree() and _catalog_ids[row] != selected_id():
			return _catalog_ids[row]
	return ""


## The selected activity or aircraft.
func selected_id() -> String:
	return activity_id if not activity_id.is_empty() else aircraft_id


## True when Fly launches an ordinary airplane flight (not a helicopter or another RC vehicle).
func _airplane_selected() -> bool:
	return activity_id.is_empty() and not Catalog.is_rotorcraft(aircraft_id)


func _selection_can_launch() -> bool:
	return not activity_id.is_empty() or Catalog.can_fly(aircraft_id)


## Use the action for the selected vehicle.
func _fly_text() -> String:
	if Roster.family(activity_id) == Roster.BOAT:
		return "LAUNCH"
	return "DRIVE" if Roster.family(activity_id) == Roster.GROUND else "FLY"


static func _gradient_rect(rect_name: String, vertical: bool) -> TextureRect:
	var gradient := Gradient.new()
	gradient.set_color(0, Color(UiTheme.PANEL, 0.92))
	gradient.set_color(1, Color(UiTheme.PANEL, 0.0))
	gradient.add_point(0.4 if vertical else 0.55, Color(UiTheme.PANEL, 0.92))
	var texture := GradientTexture2D.new()
	texture.gradient = gradient
	texture.width = 1 if vertical else 512
	texture.height = 512 if vertical else 1
	texture.fill_from = Vector2(0.5, 0.0) if vertical else Vector2(0.0, 0.5)
	texture.fill_to = Vector2(0.5, 1.0) if vertical else Vector2(1.0, 0.5)
	var rect := TextureRect.new()
	rect.name = rect_name
	rect.texture = texture
	rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	rect.stretch_mode = TextureRect.STRETCH_SCALE
	rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	rect.anchor_bottom = 1.0 if not vertical else 0.0
	rect.anchor_right = 1.0 if vertical else 0.0
	return rect


func _update_catalog_selection() -> void:
	_update_catalog_detail()
	_update_launch_caption()
	var shown_id := _requested_aircraft_id if not _requested_aircraft_id.is_empty() else selected_id()
	var index := _catalog_index(shown_id)
	var row: Button = _catalog_buttons[index] if index >= 0 else null
	if _pressed_catalog_row != row:
		if _catalog_detail != null:
			_catalog_detail.scroll_vertical = 0
		if _pressed_catalog_row != null:
			_pressed_catalog_row.set_pressed_no_signal(false)
	_pressed_catalog_row = row
	if row != null:
		row.set_pressed_no_signal(true) # pressing the already-selected toggle must leave it selected


## The stock roster is fixed for this Home. Its labels change on translation, independently of selection.
func _update_catalog_row_labels() -> void:
	for index in _catalog_ids.size():
		var id: String = _catalog_ids[index]
		var item := _catalog_buttons[index]
		var entry: Dictionary = Roster.entry(id)
		var capability := tr("Flyable") if entry.status == Catalog.FLYABLE else tr("Experimental") if entry.status == Catalog.EXPERIMENTAL else tr("Preview only")
		item.text = "%s\n%s" % [tr(Roster.short_name(id)), capability]
		item.tooltip_text = "%s\n%s\n%s" % [tr(entry.name), tr(entry.summary), tr(PlayerNotes.player_note(entry))]



## Preview the exact Home fields consumed by ordinary Fly; compatibility stays in _show_start_choice.
func _update_launch_caption() -> void:
	if _fly_caption == null or start_button == null:
		return
	if Roster.family(activity_id) == Roster.BOAT:
		var boat := _aircraft_display_name()
		if boat_energy_button.visible:
			boat += " · " + _boat_energy_label()
		_fly_caption.text = boat + "\n" + start_button.text
		return
	var next := tr("Next drive: %s") if Roster.family(activity_id) == Roster.GROUND else tr("Next flight: %s")
	if Roster.family(activity_id) in [Roster.GLIDER, Roster.FLOATPLANE]:
		_fly_caption.text = (next % _aircraft_display_name()) + "\n" + start_button.text
		return
	_fly_caption.text = "%s\n%s · %s" % [
		next % _aircraft_display_name(),
		tr(Landscapes.entry(landscape_id).name), start_button.text]


## UI-34b (UI-30 AS-9, SP-7): the catalog's one-line name; the full name stays in the tooltip and the details card.
func _aircraft_display_name() -> String:
	return tr(Roster.short_name(selected_id()))


func _update_flight_capability() -> void:
	var entry: Dictionary = Roster.entry(selected_id())
	if entry.status == Catalog.FLYABLE:
		_flight_status_label.text = tr("Flyable")
	elif entry.status == Catalog.EXPERIMENTAL:
		_flight_status_label.text = tr("Experimental")
	else:
		_flight_status_label.text = tr("Preview only")
	_flight_status_label.tooltip_text = tr(PlayerNotes.player_note(entry))


func _toggle_flight_details() -> void:
	_flight_details.visible = not _flight_details.visible
	_update_details_disclosure()


## Home stays on the stack. Back moves toward the launch action without activating it.
func _on_back_requested() -> void:
	if not _active or _fly_sent:
		return
	var focused := get_viewport().gui_get_focus_owner()
	if hangar_search != null and focused == hangar_search and hangar_search.is_editing():
		hangar_search.unedit()
	elif not _pages[0].visible:
		_select_page(0)
		_focus_launch_action()
	elif _open_extra() != null and focused != null and _open_extra().is_ancestor_of(focused):
		_close_extras()
	elif focused != null and (_field_rows.is_ancestor_of(focused) or _extra_of(focused) != null):
		_focus_launch_action()
	elif _flight_details.visible:
		_toggle_flight_details()
		_details_button.grab_focus()


func _update_details_disclosure() -> void:
	_details_button.text = tr("Hide flight details") if _flight_details.visible else tr("More flight details")
	_details_chevron.direction = "down" if _flight_details.visible else "right"
	_details_chevron.queue_redraw()


func _ready() -> void:
	_update_catalog_row_labels() # a detached Home may have been built under another translation domain
	_last_gui_focus = get_viewport().gui_get_focus_owner()
	get_viewport().gui_focus_changed.connect(_on_gui_focus_changed)
	_apply_responsive_layout()
	_select_page(0)
	var page_first_controls: Array[Control] = [previous_button, _catalog_focus_target(), statistics_button]
	for index in _page_buttons.size():
		var tab := _page_buttons[index]
		tab.focus_neighbor_top = tab.get_path_to(_page_buttons[posmod(index - 1, _page_buttons.size())])
		tab.focus_neighbor_bottom = tab.get_path_to(page_first_controls[index])
	for index in _nav_buttons.size():
		var nav_button := _nav_buttons[index]
		nav_button.focus_neighbor_top = nav_button.get_path_to(_nav_buttons[maxi(index - 1, 0)])
		nav_button.focus_neighbor_bottom = nav_button.get_path_to(_nav_buttons[mini(index + 1, _nav_buttons.size() - 1)])
	start_button.focus_neighbor_bottom = start_button.get_path_to(fly_button)
	landscape_button.focus_neighbor_bottom = landscape_button.get_path_to(wind_button)
	wind_button.focus_neighbor_top = wind_button.get_path_to(landscape_button)
	# Practice can scroll at compact heights. Keep its controls in visual order
	# so keyboard and the selected UI controller reveal every action.
	var practice_actions: Array[Button] = [statistics_button, landing_practice_button, natural_random_button, failures_button, trim_practice_button]
	for index in practice_actions.size():
		var action: Button = practice_actions[index]
		if index > 0: action.focus_neighbor_top = action.get_path_to(practice_actions[index - 1])
		if index + 1 < practice_actions.size(): action.focus_neighbor_bottom = action.get_path_to(practice_actions[index + 1])
	fly_button.focus_neighbor_top = fly_button.get_path_to(start_button if not fly_button.disabled else _page_buttons[0])
	_link_entry_focus()
	fly_button.focus_neighbor_right = fly_button.get_path_to(language_button)
	get_viewport().size_changed.connect(_apply_responsive_layout)
	_update_texts()
	# Keyboard focus starts on Fly and remains usable when the selected aircraft is preview-only.
	_focus_initial_action.call_deferred()
	set_process(true)


func _focus_initial_action() -> void:
	# A launch can already have detached this Home before deferred focus runs.
	if is_inside_tree():
		(review_conditions_button if review_conditions_button.visible else fly_button if not fly_button.disabled else next_button).grab_focus()


func enable_inspection(pointer: Callable, reset: Callable) -> void:
	var backdrop := Control.new()
	backdrop.name = "AircraftInspection"
	backdrop.set_anchors_preset(Control.PRESET_FULL_RECT)
	backdrop.gui_input.connect(pointer)
	add_child(backdrop)
	move_child(backdrop, 0)
	reset_view = Widgets.button("Reset view", "", "ResetHomeView")
	reset_view.pressed.connect(reset)
	reset_view.hide()
	reset_view.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	reset_view.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	reset_view.grow_vertical = Control.GROW_DIRECTION_BEGIN
	reset_view.offset_left = -24
	reset_view.offset_right = -24
	reset_view.offset_top = -24
	reset_view.offset_bottom = -24
	add_child(reset_view)
	_stack_extras()


## UI-25-R3. Normalized open space beside the actual rail, list and details after layout.
func showcase_area() -> Rect2:
	var occupied := _hangar_panel.get_rect().end.x if is_hangar_shown() else _left_layout.get_rect().end.x
	if _catalog_detail.visible:
		occupied = maxf(occupied, _catalog_detail.get_rect().end.x)
	var left := maxf((occupied + 20.0) / maxf(size.x, 1.0), 0.36)
	var top := clampf((_header_actions.get_rect().end.y + 20.0) / maxf(size.y, 1.0), 0.15, 0.4)
	var right := 0.95
	var side_card: Control = aerotow if aerotow.in_place and aerotow.visible else _field_card
	if side_card.visible:
		left = (occupied + 20.0) / maxf(size.x, 1.0)
		right = (side_card.position.x - 20.0) / maxf(size.x, 1.0)
	return Rect2(left, top, right - left, 0.85 - top)


func showcase_can_travel() -> bool:
	return not _pages.is_empty() and _pages[0].visible


func browsing_vehicles() -> bool:
	return (_pages.size() > 1 and _pages[1].visible) or focused_arrow() != 0


func _select_page(index: int) -> void:
	if _pages.is_empty():
		return
	var selected := clampi(index, 0, _pages.size() - 1)
	for i in _pages.size():
		_pages[i].visible = i == selected
		_page_buttons[i].set_pressed_no_signal(i == selected)
		if i == selected:
			for label: Label in _pages[i].find_children("*", "Label", true, false):
				if label == aircraft_count_label or _extra_owns_layout(label):
					continue
				label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
				label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_page_host.queue_sort()
	_scroll.queue_sort()
	_scroll.scroll_vertical = 0
	_fly_caption.visible = selected == 1 or selected == 2
	_update_failure_summary()
	_update_launch_admission()
	_apply_responsive_layout()
	_update_catalog_detail_visibility()
	_update_livery_row()
	if selected == 1:
		_schedule_selected_aircraft_reveal()
	# Focus stays on the selected destination's content; it never skips into another section.
	if is_inside_tree():
		var primary_action: Control = review_conditions_button if review_conditions_button.visible else fly_button
		var action_previous: Control = start_button if selected == 0 and not fly_button.disabled else _page_buttons[selected]
		primary_action.focus_neighbor_top = primary_action.get_path_to(action_previous)
		if selected == 0 and not fly_button.disabled:
			start_button.focus_neighbor_bottom = start_button.get_path_to(fly_button)
		var first_controls: Array[Control] = [previous_button, _catalog_focus_target(), statistics_button]
		_page_buttons[selected].focus_neighbor_bottom = _page_buttons[selected].get_path_to(first_controls[selected])
		# Only a paint row inside the list comes first; the corner paint is reached from FLY (UI-40c).
		if selected == 1 and _livery_row.get_parent() == _pages[1] and livery_button.is_visible_in_tree():
			_page_buttons[selected].focus_neighbor_bottom = _page_buttons[selected].get_path_to(livery_button)
		if has_focus():
			_page_buttons[selected].grab_focus()
		_update_notice_focus_links()
		if _launch_notices.get_parent() == _page_host:
			_ensure_scrolled_focus.call_deferred()


## UI-34a (UI-30 AS-1): Pause's Change aircraft lands here, with the aircraft just flown focused.
func open_aircraft_catalog(flown_id := "") -> void:
	if not is_inside_tree():
		return
	# UI-40o: a filter or search left from an earlier visit must not hide the aircraft just flown.
	if hangar_search != null:
		hangar_search.text = ""
	set_hangar_filter("all")
	_select_page(1)
	var selected := _catalog_index(selected_id() if flown_id.is_empty() else flown_id)
	if selected >= 0 and _catalog_buttons[selected].visible:
		_catalog_buttons[selected].grab_focus()
	_schedule_selected_aircraft_reveal()


func _reveal_selected_aircraft() -> void:
	if not is_inside_tree() or not _pages[1].visible: return
	var selected := _catalog_buttons.find(get_viewport().gui_get_focus_owner())
	if selected < 0:
		selected = _catalog_index(selected_id())
	if selected >= 0:
		if _hangar_mode and _hangar_scroll.is_ancestor_of(_catalog_buttons[selected]):
			if _catalog_buttons[selected].is_visible_in_tree():
				_hangar_scroll.ensure_control_visible(_catalog_buttons[selected]) # UI-40o: the list is in the Hangar
			return
		if _launch_notices.get_parent() == _page_host and not _catalog_buttons[selected].has_focus():
			return # Keep new notices at the top unless opening the focused aircraft explicitly.
		_scroll.ensure_control_visible(_catalog_buttons[selected])


func _schedule_selected_aircraft_reveal() -> void:
	if not is_inside_tree() or not _pages[1].visible:
		return
	if not get_tree().process_frame.is_connected(_reveal_selected_aircraft):
		get_tree().process_frame.connect(_reveal_selected_aircraft, CONNECT_ONE_SHOT)


func _queue_responsive_layout() -> void:
	_layout_requests += 1
	_flush_responsive_layout.call_deferred()


func _flush_responsive_layout() -> void:
	_layout_requests -= 1
	if _layout_requests == 0:
		_apply_responsive_layout()


func _apply_responsive_layout() -> void:
	if not is_inside_tree() or is_queued_for_deletion() or _left_layout == null or _header == null:
		return
	_refresh_scrims()
	var viewport_size := get_viewport_rect().size
	var compact := viewport_size.x < 1500.0 or viewport_size.y < 850.0
	var large_text := UiTheme.text_scale >= 1.5
	var compact_action_density := compact and not large_text
	var inset := 24.0 if compact else 48.0
	var span := UiScale.span_margin(viewport_size.x) # UI-35c (UI-30 SP-5): centred span beyond 21:9
	var rail_width := minf(viewport_size.x * 0.48, 500.0) if large_text else \
		clampf(viewport_size.x * 0.24, 280.0, 304.0) if compact else clampf(viewport_size.x * 0.167, 280.0, 340.0)
	# When field settings and extras share the Flight rail, use its full compact
	# width so the translated weather controls need fewer lines.
	var inline_flight := _pages[0].visible and not large_text and viewport_size.x < 1200 and viewport_size.y >= 720
	if inline_flight:
		rail_width = 304.0
	# Practice retains a bounded rail but uses its full normal-width allowance.
	if not compact and not large_text and _pages[2].visible:
		rail_width = 340.0
	var header_top := 14.0 if compact else 20.0
	# Enlarged translations must leave room for the selected page on compact windows.
	var navigation_in_scroll := viewport_size.y < 720.0 or (large_text and (
		compact or _fly_caption.visible or launch_warning.visible or note_label.visible or failure_launch_notice.visible))
	if _livery_row != null:
		# UI-40c: one fixed place for the paint on every page — the bottom-left corner of the scene, beside the rail
		# and level with FLY. Only enlarged text on a short window keeps it inside the Vehicles list.
		var paint_parent: Node = _preview_paint_slot
		if (navigation_in_scroll or large_text) and not _pages[0].visible:
			paint_parent = _pages[1]
		_preview_paint_slot.anchor_left = 0.0
		_preview_paint_slot.anchor_right = 0.0
		_preview_paint_slot.offset_left = inset + span + rail_width + (16.0 if compact else 24.0)
		_preview_paint_slot.offset_right = _preview_paint_slot.offset_left + minf(rail_width,
			viewport_size.x - _preview_paint_slot.offset_left - inset - span)
		_preview_paint_slot.offset_bottom = -24.0
		if _livery_row.get_parent() != paint_parent:
			var restore_paint_focus := livery_button.has_focus()
			_livery_row.reparent(paint_parent, false)
			if paint_parent != _preview_paint_slot:
				paint_parent.move_child(_livery_row, 2)
			if restore_paint_focus:
				livery_button.grab_focus()
	if navigation_in_scroll != _navigation_in_scroll:
		var focused := get_viewport().gui_get_focus_owner()
		var restore_navigation_focus := is_instance_valid(focused) and _navigation.is_ancestor_of(focused)
		if navigation_in_scroll:
			_left_layout.remove_child(_navigation)
			_page_host.add_child(_navigation)
			_page_host.move_child(_navigation, 0)
		else:
			_page_host.remove_child(_navigation)
			_left_layout.add_child(_navigation)
			_left_layout.move_child(_navigation, 0)
		_navigation_in_scroll = navigation_in_scroll
		if restore_navigation_focus:
			focused.grab_focus()
		var first_page_controls: Array[Control] = [previous_button, _catalog_focus_target(), statistics_button]
		for index in _page_buttons.size():
			_page_buttons[index].focus_neighbor_bottom = _page_buttons[index].get_path_to(first_page_controls[index])
	_update_livery_row()
	_place_controls_entry(not compact and not large_text)
	# Long concurrent notices can otherwise force the pinned actions below the viewport. Put the whole
	# notice group at the start of the existing scroll body; the corrective action and Fly stay pinned.
	# An empty visible container still reserves the parent's separation and can overflow Practice.
	_launch_notices.visible = basic_graphics_notice.visible or gpu_review_button.visible or stock_selection_notice.visible or note_label.visible \
		or launch_warning.visible or failure_launch_notice.visible
	var notices_in_scroll := basic_graphics_notice.visible or gpu_review_button.visible or stock_selection_notice.visible or note_label.visible
	var notices_parent: Node = _page_host if notices_in_scroll else _primary_actions
	var restore_notice_focus := _scroll.has_focus() and not notices_in_scroll
	if _launch_notices.get_parent() != notices_parent:
		_launch_notices.reparent(notices_parent)
		if notices_in_scroll:
			_scroll.scroll_vertical = 0
	if _launch_notices.get_index() != 0:
		notices_parent.move_child(_launch_notices, 0)
	_scroll.focus_mode = Control.FOCUS_ALL if notices_in_scroll else _scroll_focus_mode
	_update_notice_focus_links()
	if restore_notice_focus:
		_focus_launch_action()
	# Large text needs room to wrap inside the bounded rail. Save each button's authored wrap mode so a live
	# return to normal text restores its original presentation, including after a language change.
	for button: Button in find_children("*", "Button", true, false):
		if button == language_button or button == settings_button or (update_notice != null and update_notice.is_ancestor_of(button)) \
				or _extra_owns_layout(button):
			continue
		if not button.has_meta(HOME_AUTOWRAP_META):
			button.set_meta(HOME_AUTOWRAP_META, button.autowrap_mode)
		button.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART if large_text else int(button.get_meta(HOME_AUTOWRAP_META))
	if livery_button != null:
		livery_button.autowrap_mode = TextServer.AUTOWRAP_OFF if large_text else int(livery_button.get_meta(HOME_AUTOWRAP_META))
		livery_button.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS if large_text else TextServer.OVERRUN_NO_TRIMMING
	for utility: Button in _utility_buttons():
		_set_utility_margins(utility, not compact and not large_text and viewport_size.y <= 1080.0)
		if compact:
			# Keep translated utility labels inside the compact rail without truncation.
			_set_responsive_font(utility, 20 if large_text else 18)
		elif large_text:
			# Keep the pinned utility row legible at 200% without letting its labels force a wide sidebar.
			_set_responsive_font(utility, UiTheme.SIZE.small)
		else:
			utility.remove_theme_font_size_override("font_size")
		if utility.size.y > utility.get_combined_minimum_size().y + 1.0:
			utility.reset_size()
			_utility_row.queue_sort()
	language_button.custom_minimum_size.x = maxf(200.0, language_button.get_theme_font("font").get_string_size(
		language_button.text, HORIZONTAL_ALIGNMENT_LEFT, -1, language_button.get_theme_font_size("font_size")).x + 32.0)
	settings_button.custom_minimum_size.x = maxf(130.0, settings_button.get_theme_font("font").get_string_size(
		tr(settings_button.text), HORIZONTAL_ALIGNMENT_LEFT, -1, settings_button.get_theme_font_size("font_size")).x + 32.0)
	_beta_badge.visible = not large_text
	_version_label.visible = _version_shown and not large_text
	_set_responsive_font(_brand_label, UiTheme.SIZE.header, true)
	var header_height := maxf(_header.get_combined_minimum_size().y, _header_actions.get_combined_minimum_size().y)
	# A long device name is trimmed here; the tooltip and accessible name keep it complete.
	input_chip.custom_minimum_size.x = clampf(input_chip.get_theme_font("font").get_string_size(
		input_chip.text, HORIZONTAL_ALIGNMENT_LEFT, -1, input_chip.get_theme_font_size("font_size")).x + 32.0, 120.0, 280.0)
	var chip_width := input_chip.custom_minimum_size.x + 8.0 if input_chip.visible else 0.0
	var header_action_width := maxf(420.0, chip_width + language_button.custom_minimum_size.x
		+ settings_button.custom_minimum_size.x + 8.0)
	_header.offset_left = inset + span
	_header.offset_right = inset + span + 620.0
	_header.offset_top = header_top
	_header.offset_bottom = header_top + header_height
	_header_actions.anchor_left = 1.0
	_header_actions.anchor_right = 1.0
	_header_actions.offset_left = -(inset + span + header_action_width)
	_header_actions.offset_right = -(inset + span)
	_header_actions.offset_top = header_top
	_header_actions.offset_bottom = header_top + header_height
	_rail_scrim.offset_left = span
	_rail_scrim.offset_right = inset + span + rail_width + (260.0 if compact else 320.0)
	_top_scrim.offset_bottom = 150.0 if compact else 176.0
	_left_layout.offset_left = inset + span
	_left_layout.offset_right = inset + span + rail_width
	_place_hangar(viewport_size, inset, span, rail_width, maxf(88.0 if compact else 108.0, header_top + header_height + 16.0),
		compact, large_text)
	if _catalog_detail != null:
		var detail_left := inset + span + rail_width + 32.0
		if _hangar_mode:
			detail_left = _hangar_panel.offset_right + 24.0
		# Enlarged detail text needs horizontal room to wrap before it reaches the bottom of the window.
		# Leave at least 12% for the parked model plus the gap and outer margin.
		var detail_width := minf(viewport_size.x * 0.83 - detail_left - 20.0,
			clampf(viewport_size.x * 0.50, 660.0, 1100.0) if large_text else clampf(viewport_size.x * 0.22, 360.0, 460.0))
		_catalog_detail.offset_left = detail_left
		_catalog_detail.offset_right = detail_left + detail_width
		_catalog_detail.offset_top = maxf(88.0 if compact else 108.0, header_top + header_height + 16.0)
		_catalog_detail.offset_bottom = viewport_size.y - 24.0
		_update_catalog_detail_visibility()
	_left_layout.offset_top = maxf(88.0 if compact else 108.0, header_top + header_height + 16.0)
	_left_layout.offset_bottom = -16.0 if inline_flight else -24.0
	_left_layout.add_theme_constant_override("separation", 4 if inline_flight else 8)
	_navigation.columns = 2 if compact else 1
	_conditions_row.columns = 1 if large_text else 2 if compact else 1
	_place_field_setup(viewport_size, inset + span, compact, large_text)
	_pages[0].add_theme_constant_override("separation", 2 if compact_action_density else 6)
	# The selected Practice navigation and action labels already identify this page.
	# Reserve the limited height for the full statistics and setting summaries.
	var practice_compact := not large_text and viewport_size.y <= 1080.0
	_practice_title.visible = not practice_compact
	_practice_intro.visible = not practice_compact
	_pages[2].add_theme_constant_override("separation", 2 if practice_compact else 6)
	# At enlarged text on short windows, a translated flight summary can leave less
	# than one action visible. Keep the summary after the Practice actions, before Fly.
	var caption_parent: Node = _pages[2] if _pages[2].visible and large_text and compact else _primary_actions
	if _fly_caption.get_parent() != caption_parent:
		_fly_caption.reparent(caption_parent, false)
		if caption_parent == _primary_actions:
			_primary_actions.move_child(_fly_caption, fly_button.get_index())
	for action: Button in [start_button, boat_energy_button, landscape_button, _landscape_import_button, wind_button, weather_button,
		time_button, _details_button]:
		_set_compact_action_density(action, compact_action_density)
	for action: Button in [statistics_button, landing_practice_button, natural_random_button, failures_button, trim_practice_button]:
		_set_compact_action_density(action, practice_compact)
		if practice_compact:
			_set_responsive_font(action, 20)
		else:
			action.remove_theme_font_size_override("font_size")
	for button in _nav_buttons:
		if button.get_parent() != _navigation:
			continue # UI-40p: Radio & controls sits in the utility row on compact and enlarged-text layouts
		button.custom_minimum_size.y = 36.0 if compact else 40.0
		button.alignment = HORIZONTAL_ALIGNMENT_LEFT
		_set_responsive_font(button, 20 if compact else UiTheme.SIZE.nav)
	if large_text:
		for label: Label in _page_host.find_children("*", "Label", true, false):
			if _extra_owns_layout(label):
				continue
			label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_set_responsive_font(aircraft_name_label, 20 if compact else 28)
	_set_responsive_font(_change_aircraft, 20 if compact else UiTheme.SIZE.button)
	_set_responsive_font(start_button, 20 if compact else UiTheme.SIZE.button)
	_set_responsive_font(boat_energy_button, 20 if compact else UiTheme.SIZE.button)
	_set_responsive_font(landscape_button, 20 if compact else UiTheme.SIZE.button)
	_set_responsive_font(_landscape_import_button, 16 if compact else 20)
	_update_weather_text() # compact rows use the two-line form and the shorter wind summary
	for condition_button in [wind_button, weather_button, time_button]:
		_set_responsive_font(condition_button, 18 if compact else UiTheme.SIZE.button)
		condition_button.custom_minimum_size.y = 38.0 if compact else 48.0
	_set_responsive_font(_details_button, 18 if compact else UiTheme.SIZE.button)
	for utility in _utility_buttons():
		utility.custom_minimum_size.y = 32.0 if compact else 34.0
		utility.autowrap_mode = TextServer.AUTOWRAP_OFF
	_set_responsive_font(control_label, 20 if compact else UiTheme.SIZE.small)
	# A device identifier must not push the prepared flight below the pinned action at 720p.
	# Keep the complete controller name in its tooltip and in Controls; large text can scroll the body.
	control_label.max_lines_visible = 1 if compact and not large_text else -1
	control_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS if compact and not large_text else TextServer.OVERRUN_NO_TRIMMING
	if is_node_ready():
		aircraft_name_label.text = _aircraft_display_name()
		_left_layout.queue_sort()
		_scroll.queue_sort()
	_place_update_notice()


## Keep one set of selectors, including their current values, focus and signal connections.
## A short or enlarged layout uses the scrolling Flight page. Release notices own the same corner.
func _place_field_setup(viewport_size: Vector2, margin: float, compact: bool, large_text: bool) -> void:
	var split := viewport_size.x >= 1200 and viewport_size.y >= 720 and not large_text \
		and (update_notice == null or not update_notice.visible)
	var focused := get_viewport().gui_get_focus_owner()
	var parent: Control = _field_card if split else _pages[0]
	# Glider lessons and boating each supply their own field.
	var uses_field := Roster.family(activity_id) not in [Roster.GLIDER, Roster.BOAT, Roster.FLOATPLANE]
	_field_rows.visible = uses_field
	_field_card.visible = uses_field and split and _pages[0].visible
	if _field_rows.get_parent() != parent:
		var restore := focused != null and _field_rows.is_ancestor_of(focused)
		_field_rows.reparent(parent, false)
		if not split:
			parent.move_child(_field_rows, 2) # after the aircraft heading and card
		if restore and uses_field:
			focused.grab_focus()
			_ensure_scrolled_focus.call_deferred()
	_field_heading.visible = split
	_field_card.offset_right = -margin
	_field_card.offset_left = -margin - (340.0 if compact else 404.0)
	_field_card.offset_top = _left_layout.offset_top
	_field_card.offset_bottom = _field_card.offset_top
	_change_aircraft.text = "Change aircraft" if activity_id.is_empty() else "Hangar"
	_change_aircraft.visible = split
	if focused == _change_aircraft and not split:
		next_button.grab_focus()
	var entry := start_button if not start_button.disabled else next_button
	start_button.focus_neighbor_right = start_button.get_path_to(landscape_button) if uses_field else NodePath()
	_change_aircraft.focus_neighbor_right = _change_aircraft.get_path_to(landscape_button) if uses_field else NodePath()
	landscape_button.focus_neighbor_left = landscape_button.get_path_to(entry)
	for header_button: Button in [language_button, settings_button]:
		header_button.focus_neighbor_bottom = header_button.get_path_to(landscape_button if _field_card.visible else _page_buttons[0])
	for row: Button in [wind_button, time_button, weather_button, _landscape_import_button]:
		var left_column := not compact or row == wind_button or row == weather_button
		row.focus_neighbor_left = row.get_path_to(entry) if split and left_column else NodePath()
	# Expanded parachutes and the two other rows need about 1024px at full
	# density. At 720p trim the panel padding and gaps as well.
	var compact_rows := compact or (split and viewport_size.y < 1024)
	_compact_extras = viewport_size.y < 810
	for card: OptionCard in _extras:
		_place_extra(card, split, compact_rows, large_text, entry)
	_fit_next_flight_label.call_deferred()
	_set_compact_action_density(_field_fold, compact and not large_text)
	_set_responsive_font(_field_fold, 18 if compact else UiTheme.SIZE.button)
	_fold_field()


## TPD-14a. The cards follow the field: under it beside the airplane, or as rows after it on the Flight page.
func _place_extra(card: OptionCard, split: bool, compact: bool, large_text: bool, entry: Button) -> void:
	var parent: Control = self if split else _pages[0]
	if card.in_place != split or card.get_parent() != parent:
		var focused := get_viewport().gui_get_focus_owner()
		var restore := focused != null and card.is_ancestor_of(focused)
		card.set_in_place(split)
		if card.get_parent() != parent:
			card.reparent(parent, false)
			parent.move_child(card, (_field_card if split else _field_rows).get_index() + 1 + _extras.find(card))
			if split:
				card.set_anchors_preset(Control.PRESET_TOP_RIGHT) # the page's container moved the anchors
		if restore:
			card.row.grab_focus()
			_ensure_scrolled_focus.call_deferred()
	card.visible = card.offered() and (not split or _pages[0].visible)
	if split:
		if _compact_extras and not card.has_theme_stylebox_override("panel"):
			var panel := card.get_theme_stylebox("panel").duplicate() as StyleBoxFlat
			panel.content_margin_top = 3.0
			panel.content_margin_bottom = 3.0
			card.add_theme_stylebox_override("panel", panel)
		elif not _compact_extras and card.has_theme_stylebox_override("panel"):
			card.remove_theme_stylebox_override("panel")
		card.offset_left = _field_card.offset_left
		card.offset_right = _field_card.offset_right
	for button: Button in card.rows():
		_set_compact_action_density(button, compact and not large_text)
		_set_responsive_font(button, 18 if compact else UiTheme.SIZE.button)
		button.custom_minimum_size.y = 34.0 if compact else 42.0
		button.focus_neighbor_left = button.get_path_to(entry) if split and button.get_parent() is VBoxContainer else NodePath()
	for label: Label in card.small_texts():
		_set_responsive_font(label, 16 if compact else UiTheme.SIZE.small)


func _open_extra() -> OptionCard:
	for card: OptionCard in _extras:
		if card.is_open():
			return card
	return null


func _extra_of(control: Control) -> OptionCard:
	for card: OptionCard in _extras:
		if card.is_ancestor_of(control):
			return card
	return null


func _extra_owns_layout(control: Control) -> bool:
	return _extras.any(func(card: OptionCard) -> bool: return card.owns_layout(control))


func _close_extras() -> void:
	for card: OptionCard in _extras:
		card.close_options()


## There is room for the options of one card at a time.
func _extra_opened(opened: OptionCard) -> void:
	if opened.is_open():
		for card: OptionCard in _extras:
			if card != opened:
				card.close_options()
	_fold_field()


func _fold_field() -> void:
	var opened := _open_extra()
	var folded := opened != null and opened.in_place
	var focused := get_viewport().gui_get_focus_owner() if is_inside_tree() else null
	_field_fold.visible = folded
	_field_heading.visible = parachutes.in_place and not folded
	landscape_button.visible = not folded
	_conditions_row.visible = not folded
	if focused == _field_fold and not folded:
		landscape_button.grab_focus()
	if is_inside_tree():
		var right: Control = _field_fold if folded else landscape_button
		if not _field_card.visible:
			right = _page_buttons[0]
			if aerotow.in_place and aerotow.visible:
				right = aerotow.weather if aerotow.is_open() else aerotow.row
				_change_aircraft.focus_neighbor_right = _change_aircraft.get_path_to(right)
		for header_button: Button in [language_button, settings_button]:
			header_button.focus_neighbor_bottom = header_button.get_path_to(right)
	_stack_extras()


func _stack_extras() -> void:
	var gap := 6.0 if _compact_extras else 12.0
	var top := _field_card.offset_top
	if _field_card.visible: top += _field_card.size.y + gap
	for card: OptionCard in _extras:
		if card.in_place and card.visible:
			card.offset_top = top
			card.offset_bottom = top
			top += card.size.y + gap
	# The orbit camera's reset button normally shares the bottom-right corner.
	if reset_view != null:
		var crowded := _field_card.visible and top > size.y - reset_view.get_combined_minimum_size().y - 24
		reset_view.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART if crowded else TextServer.AUTOWRAP_OFF
		reset_view.offset_right = _field_card.offset_left - 12 if crowded else -24
		var available := size.x + reset_view.offset_right - _preview_paint_slot.get_rect().end.x - 12
		reset_view.offset_left = reset_view.offset_right - clampf(available, 0, 260) if crowded else -24
		reset_view.offset_top = reset_view.offset_bottom


## Called after a guarded flight departure, once the new Home owns focus.
func focus_time_of_day() -> void:
	_close_extras()
	if is_inside_tree() and _active and time_button.is_visible_in_tree():
		time_button.grab_focus()
		_ensure_scrolled_focus.call_deferred()


func _place_update_notice() -> void:
	if update_notice == null or not update_notice.visible or not is_inside_tree():
		return
	var occupied: Control = _hangar_panel if is_hangar_shown() else _left_layout
	if _catalog_detail.visible:
		occupied = _catalog_detail
	var right_margin := -_header_actions.offset_right
	var width := size.x - right_margin - occupied.get_rect().end.x - 16.0
	var notice_width := update_notice.fit_into(maxf(0.0, width), right_margin, maxf(112.0, _header_actions.get_rect().end.y + 16.0))
	if _catalog_detail.visible:
		# At enlarged scales the longest translated button can need part of the detail column.
		_catalog_detail.offset_right = minf(_catalog_detail.offset_right, size.x - right_margin - notice_width - 16.0)


## UI-40p: Radio & controls is a destination in the rail on the desktop layout, with the input chip in the header.
## Compact and enlarged-text layouts keep it in the pinned utility row (it never scrolls away or widens the rail)
## and drop the chip, whose information stays in the entry's tooltip.
func _place_controls_entry(in_navigation: bool) -> void:
	var parent: Node = _navigation if in_navigation else _utility_row
	var moved := controls_button.get_parent() != parent
	if moved:
		var had_focus := controls_button.has_focus()
		controls_button.reparent(parent, false)
		if parent == _utility_row:
			_utility_row.move_child(controls_button, 0)
		if had_focus:
			controls_button.grab_focus()
	controls_button.theme_type_variation = "HomeNav" if in_navigation else "QuietButton"
	# The utility row keeps its former short label, so enlarged text still fits the pinned row.
	controls_button.text = "Radio & controls" if in_navigation else "Controls"
	var gap := _utility_row.get_node_or_null("UtilityGap") as Control
	if gap != null:
		gap.visible = in_navigation
	controls_button.size_flags_horizontal = Control.SIZE_FILL if in_navigation else Control.SIZE_EXPAND_FILL
	for glyph in controls_button.get_children():
		if glyph is Widgets.RowGlyph:
			(glyph as Control).visible = in_navigation
	if not in_navigation and moved:
		controls_button.remove_theme_font_size_override("font_size")
	input_chip.visible = in_navigation
	_link_entry_focus()


## Keyboard/gamepad links for the rail destinations and the pinned utility row, wherever Radio & controls sits:
## the rail is walked top to bottom, the utility row wraps left/right, and Down from the primary action enters it.
func _link_entry_focus() -> void:
	# Page tabs keep their own Down links into their pages; only the two rail actions are linked here.
	var rail: Array[Button] = []
	for button in _nav_buttons:
		if button.get_parent() == _navigation:
			rail.append(button)
	for index in rail.size():
		var button := rail[index]
		if button != workshop_button and button != controls_button:
			continue
		button.focus_neighbor_top = button.get_path_to(rail[maxi(index - 1, 0)])
		button.focus_neighbor_bottom = button.get_path_to(rail[mini(index + 1, rail.size() - 1)])
		if button == controls_button:
			controls_button.focus_neighbor_left = NodePath()
			controls_button.focus_neighbor_right = NodePath()
	var primary: Control = review_conditions_button if review_conditions_button.visible else fly_button
	var utilities := _utility_buttons()
	for index in utilities.size():
		var utility := utilities[index]
		utility.focus_neighbor_top = utility.get_path_to(primary)
		utility.focus_neighbor_bottom = NodePath()
		utility.focus_neighbor_left = utility.get_path_to(utilities[posmod(index - 1, utilities.size())])
		utility.focus_neighbor_right = utility.get_path_to(utilities[(index + 1) % utilities.size()])
	fly_button.focus_neighbor_bottom = fly_button.get_path_to(utilities[0])
	review_conditions_button.focus_neighbor_bottom = review_conditions_button.get_path_to(utilities[0])


func _utility_buttons() -> Array[Button]:
	var buttons: Array[Button] = [help_button, quit_button]
	if online_button != null:
		buttons.push_front(online_button)
	if controls_button.get_parent() == _utility_row:
		buttons.push_front(controls_button)
	return buttons


func _update_notice_focus_links() -> void:
	var selected := 0
	for index in _pages.size():
		if _pages[index].visible:
			selected = index
			break
	var action: Control = review_conditions_button if review_conditions_button.visible else fly_button if not fly_button.disabled else _page_buttons[selected]
	var previous: Control = start_button if selected == 0 and (review_conditions_button.visible or not fly_button.disabled) else _page_buttons[selected]
	if previous == action:
		previous = _page_buttons[selected - 1] if selected > 0 else language_button
	if _launch_notices.get_parent() == _page_host:
		var notice_focus: Control = gpu_review_button if gpu_review_button.visible else _scroll
		action.focus_neighbor_top = action.get_path_to(notice_focus)
		notice_focus.focus_neighbor_top = notice_focus.get_path_to(_scroll if gpu_review_button.visible else previous)
		notice_focus.focus_neighbor_bottom = notice_focus.get_path_to(action)
		_scroll.focus_neighbor_top = _scroll.get_path_to(previous)
		_scroll.focus_neighbor_bottom = _scroll.get_path_to(gpu_review_button if gpu_review_button.visible else action)
		_scroll.focus_next = _scroll.get_path_to(action) if _scroll.has_focus() and _notice_scroll_from_action else NodePath()
	else:
		action.focus_neighbor_top = action.get_path_to(previous)
		_scroll.focus_next = NodePath()
		_notice_scroll_from_action = false


func _on_gui_focus_changed(focused: Control) -> void:
	if focused == _scroll and _launch_notices.get_parent() == _page_host:
		# Up from the pinned action enters the notices: Tab returns to that action. When Tab enters
		# from elsewhere, let Godot continue through the scroller's page controls instead of skipping them.
		var action := _scroll.get_node_or_null(_scroll.focus_neighbor_bottom) as Control
		_notice_scroll_from_action = action != null and _last_gui_focus == action
		_scroll.focus_next = _scroll.get_path_to(action) if _notice_scroll_from_action else NodePath()
	_last_gui_focus = focused


func _on_notice_scroll_focus() -> void:
	if _launch_notices.get_parent() == _page_host:
		_scroll.scroll_vertical = 0


func _ensure_scrolled_focus() -> void:
	if not is_inside_tree():
		return
	var focused := get_viewport().gui_get_focus_owner()
	if is_instance_valid(focused) and focused != _scroll and _scroll.is_ancestor_of(focused):
		_scroll.ensure_control_visible(focused)


func _on_notice_scroll_input(event: InputEvent) -> void:
	if _launch_notices.get_parent() != _page_host or not _scroll.has_focus() or not event.is_pressed():
		return
	var bar := _scroll.get_v_scroll_bar()
	var maximum := maxi(0, int(ceil(bar.max_value - bar.page)))
	if event.is_action_pressed("ui_up") or event.is_action_pressed("ui_down"):
		var up := event.is_action_pressed("ui_up")
		if up and _scroll.scroll_vertical <= 0:
			var previous := _scroll.get_node_or_null(_scroll.focus_neighbor_top) as Control
			if can_focus(previous):
				previous.grab_focus()
		elif not up and _scroll.scroll_vertical >= maximum:
			var next := _scroll.get_node_or_null(_scroll.focus_neighbor_bottom) as Control
			if can_focus(next):
				next.grab_focus()
			else:
				_focus_launch_action()
		else:
			_scroll.scroll_vertical += -64 if up else 64
		_scroll.accept_event()
		return
	if not event is InputEventKey:
		return
	var page := maxi(1, int(_scroll.size.y * 0.8))
	match event.keycode:
		KEY_PAGEUP: _scroll.scroll_vertical -= page
		KEY_PAGEDOWN: _scroll.scroll_vertical += page
		KEY_HOME: _scroll.scroll_vertical = 0
		KEY_END: _scroll.scroll_vertical = maximum
		_: return
	_scroll.accept_event()


func _set_responsive_font(control: Control, logical_size: int, decorative := false) -> void:
	var font_size := UiTheme._font_size(logical_size, decorative)
	if not control.has_theme_font_size_override("font_size") or control.get_theme_font_size("font_size") != font_size:
		control.add_theme_font_size_override("font_size", font_size)


## Fit full-size utility labels in the normal 1080p rail without a second footer row.
func _set_utility_margins(button: Button, tight: bool) -> void:
	const MARGIN_META := "home_utility_margins"
	if button.has_meta(MARGIN_META) and bool(button.get_meta(MARGIN_META)) == tight:
		return
	button.set_meta(MARGIN_META, tight)
	for state in ["normal", "hover", "pressed", "disabled"]:
		if not tight:
			button.remove_theme_stylebox_override(state)
			continue
		var style := button.get_theme_stylebox(state).duplicate() as StyleBoxFlat
		if style != null:
			style.content_margin_left = 4.0
			style.content_margin_right = 4.0
			button.add_theme_stylebox_override(state, style)


## A two-word heading that almost fits takes a slightly smaller size instead of a second line, which the short Flight
## page needs for its rows. A longer one keeps wrapping at full size.
func _fit_next_flight_label() -> void:
	_next_flight_label.remove_theme_font_size_override("font_size")
	if UiTheme.text_scale > 1.0:
		return # the pilot asked for large text
	var used := 0.0
	for other: Control in _next_flight_label.get_parent().get_children():
		if other != _next_flight_label:
			used += other.get_combined_minimum_size().x + 4.0
	var room: float = _next_flight_label.get_parent().size.x - used
	var font := _next_flight_label.get_theme_font("font")
	var full := _next_flight_label.get_theme_font_size("font_size")
	var text := tr(_next_flight_label.text).to_upper()
	for font_size in range(full, floori(full * 0.78) - 1, -1):
		if font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x <= room - 1.0:
			if font_size < full:
				_next_flight_label.add_theme_font_size_override("font_size", font_size)
			return


func _set_compact_action_density(button: Button, active: bool) -> void:
	const DENSITY_META := "home_compact_action_density"
	if button.has_meta(DENSITY_META) and bool(button.get_meta(DENSITY_META)) == active:
		return
	button.set_meta(DENSITY_META, active)
	for state in ["normal", "hover", "pressed", "disabled"]:
		if not active:
			button.remove_theme_stylebox_override(state)
			continue
		var compact_style := button.get_theme_stylebox(state).duplicate() as StyleBoxFlat
		if compact_style == null:
			continue
		compact_style.content_margin_top = 4.0
		compact_style.content_margin_bottom = 4.0
		button.add_theme_stylebox_override(state, compact_style)


func _refresh_scrims() -> void:
	var plateau_alpha := 1.0 if UiTheme.opaque_panels else 0.92
	var top_alpha := 1.0 if UiTheme.opaque_panels else 0.9
	for rect: TextureRect in [_rail_scrim, _top_scrim]:
		if rect == null or rect.texture == null:
			continue
		var gradient := (rect.texture as GradientTexture2D).gradient
		var alpha := top_alpha if rect == _top_scrim else plateau_alpha
		# Gradient changes regenerate the texture. Resizing does not change these colors.
		for index in 3:
			var color := Color(UiTheme.PANEL, alpha if index < 2 else 0.0)
			if gradient.get_color(index) != color:
				gradient.set_color(index, color)


## The column opens at the top. Wrapped labels settle over a few frames; following the first focus during those
## frames scrolled the title away with a long aircraft note (P-51, Vantage Jet), so the scroll follows the focus only
## after they have passed. Then this node stops processing.
func _process(_delta: float) -> void:
	_settle_frames -= 1
	if _settle_frames > 0:
		return
	if time_button.has_focus(): # A flight departure can target the clock before layout settles.
		_ensure_scrolled_focus.call_deferred()
	else:
		_scroll.scroll_vertical = 0
	_scroll.follow_focus = true
	set_process(false)


## Shows `id` on the card and enables Fly only for an aircraft that can fly. Unknown IDs fall back to the default
## (a stale preference must never leave Home without a valid airplane).
func _refresh_statistics_summary() -> void:
	if not _active or statistics_service == null or not is_instance_valid(_statistics_aircraft_summary):
		return
	var vehicle_id := selected_id()
	var supported := Catalog.has(vehicle_id) and not Catalog.is_rotorcraft(vehicle_id)
	if not statistics_service.home_summaries_ready.is_connected(_refresh_statistics_summary):
		statistics_service.home_summaries_ready.connect(_refresh_statistics_summary)
	aircraft_statistics_button.disabled = not supported
	if not statistics_service.prepare_home_summaries(vehicle_id if supported else ""):
		var pending := tr("Loading…")
		_statistics_pilot_summary.text = pending if _last_pilot_text.is_empty() else _last_pilot_text + " · " + pending
		if supported:
			_statistics_aircraft_summary.text = _last_aircraft_text + " · " + pending if _last_statistics_vehicle == vehicle_id and not _last_aircraft_text.is_empty() else pending
		else:
			_statistics_aircraft_summary.text = tr("Flight statistics are not available for this activity.")
		return
	if supported:
		var own: Dictionary = statistics_service.summary(vehicle_id, "lifetime")
		_statistics_aircraft_summary.text = tr("Lifetime · %s airborne · %d completed · %d crashes") % [
			_statistics_time(float(own.get("airborne_seconds", 0.0))), int(own.get("completed", 0)), int(own.get("crashes", 0))] \
			if bool(own.get("available", true)) else tr("Statistics unavailable")
	else:
		_statistics_aircraft_summary.text = tr("Flight statistics are not available for this activity.")
	if is_instance_valid(_statistics_pilot_summary):
		var all: Dictionary = statistics_service.summary("", "lifetime")
		_statistics_pilot_summary.text = tr("Pilot total · %s airborne · %d completed · best streak %d") % [
			_statistics_time(float(all.get("airborne_seconds", 0.0))), int(all.get("completed", 0)), int(all.get("best_streak", 0))]
		if not bool(all.get("available", true)):
			_statistics_pilot_summary.text = tr("Statistics unavailable")
	_last_statistics_vehicle = vehicle_id
	_last_aircraft_text = _statistics_aircraft_summary.text
	_last_pilot_text = _statistics_pilot_summary.text
	_statistics_card_revision = statistics_service.revision


## The Statistics screen can delete records while it covers Home.
func set_active(active: bool) -> void:
	var returning := active and not _active
	super(active)
	if returning:
		for card: OptionCard in _extras:
			card.reload() # the Workshop edits the same load
	if returning and statistics_service != null and (statistics_service.revision != _statistics_card_revision
			or selected_id() != _last_statistics_vehicle):
		_refresh_statistics_summary()


func _statistics_time(seconds: float) -> String:
	var minutes: int = maxi(0, int(seconds / 60.0))
	return tr("%d h %02d min") % [minutes / 60, minutes % 60]


func set_aircraft(id: String) -> void:
	id = Catalog.canonical_id(id)
	if not Catalog.is_player_selectable(id):
		return
	if id != aircraft_id or not activity_id.is_empty():
		_clear_launch_note()
	aircraft_id = id if Catalog.has(id) else Catalog.DEFAULT_ID
	activity_id = ""
	_refresh_selection()


## UI-39: selecting an activity preserves the remembered stock aircraft in aircraft_id.
func set_activity(id: String) -> void:
	if not Roster.is_activity(id):
		return
	if id != activity_id:
		_clear_launch_note()
	activity_id = id
	if Roster.family(id) == Roster.GROUND:
		ground_vehicle_id = id
	_refresh_selection()


## Shows the selected vehicle on the card, catalog and launch controls.
func _refresh_selection() -> void:
	if online_button:
		online_button.disabled = not _airplane_selected()
		online_button.tooltip_text = tr("Join the Club field with the stock Ugly Stik") if _airplane_selected() else tr("Select an airplane to join the Club field")
	_refresh_statistics_summary()
	for card: OptionCard in _extras:
		card.show_aircraft(selected_id() if card == fireworks or card == aerotow or _airplane_selected() else "")
	var focused_catalog_index := -1
	for index in _catalog_buttons.size():
		if _catalog_buttons[index].has_focus():
			focused_catalog_index = index
			break
	_livery_choices_aircraft = "" # refresh at vehicle boundaries, retain metadata across paint selections
	_requested_aircraft_id = ""
	reapply_start_preference()
	set_battery_mode(_battery_preference)
	set_fuel_fill(_fuel_preference)
	var flyable := _selection_can_launch()
	var rotorcraft: bool = not _airplane_selected() # airplane-only practice and companions
	var had_focus := fly_button.has_focus()
	if not _fly_sent:
		fly_button.text = _fly_text()
	_fill_legend()
	if not is_node_ready():
		_update_livery()
		var e := Roster.entry(selected_id())
		aircraft_name_label.text = _aircraft_display_name()
		aircraft_name_label.tooltip_text = tr(e.name)
		aircraft_summary_label.text = tr(e.summary)
		aircraft_status_label.text = tr(PlayerNotes.player_note(e))
		aircraft_status_label.tooltip_text = tr(e.status_note)
		_update_flight_capability()
		_update_catalog_selection() # a ready Home refreshes the catalog once, in _update_texts() below
	if focused_catalog_index >= 0 and focused_catalog_index < _catalog_buttons.size():
		_catalog_buttons[focused_catalog_index].grab_focus()
	limits_label.visible = flyable
	fly_button.disabled = _fly_sent or not flyable
	fly_button.focus_mode = Control.FOCUS_ALL if flyable else Control.FOCUS_NONE
	if is_inside_tree():
		var selected_page := 0
		for page_index in _pages.size():
			if _pages[page_index].visible:
				selected_page = page_index
				break
		var fly_previous: Control = start_button if selected_page == 0 and not fly_button.disabled else _page_buttons[selected_page]
		fly_button.focus_neighbor_top = fly_button.get_path_to(fly_previous)
		start_button.focus_neighbor_bottom = start_button.get_path_to(fly_button)
	# UI-34d (UI-30 AS-6): Workshop has its own airplane library, so a helicopter selection does not close it.
	workshop_button.disabled = false
	workshop_button.tooltip_text = ""
	_update_landscape_activities()
	failures_button.disabled = rotorcraft
	failures_button.tooltip_text = tr("Failure practice currently supports airplanes only.") if rotorcraft else ""
	trim_practice_button.disabled = rotorcraft
	trim_practice_button.tooltip_text = tr("Trim practice currently supports airplanes only.") if rotorcraft else ""
	if had_focus and not flyable:
		next_button.grab_focus()
	if is_node_ready():
		_update_texts()
	else:
		_update_failure_summary()
		_update_trim_practice_summary()
		_update_companions_text()
	if is_inside_tree():
		_schedule_selected_aircraft_reveal()


## Kept separate from save/launch errors. Label auto-translation stays live.
func set_preview_state(state: String) -> void:
	for label: Label in [aircraft_preview_label, _catalog_preview_label]:
		label.text = "Loading aircraft preview…" if state == "loading" else "Aircraft preview could not be loaded."
		label.visible = state != "ready"
	if state == "ready":
		parachutes.sync_pod.call_deferred()
		fireworks.sync_preview.call_deferred()


## The pilot's explicit start for the selected vehicle class (remembered for that class).
func set_start_choice(choice: String) -> void:
	if activity_id == AirshipCatalog.STOCK_ID:
		if choice not in ["runway", "airborne"]:
			return
		airship_start_preference = choice
	elif not activity_id.is_empty():
		return
	elif Catalog.is_rotorcraft(aircraft_id):
		_rotorcraft_start_preference = choice
	else:
		_airplane_start_preference = choice
	_show_start_choice(choice)


## Saved starts by vehicle family, applied to the selected vehicle.
func set_start_preferences(airplane: String, rotorcraft: String, airship := "runway") -> void:
	# D6e-R4: the former explicit 50 % choice is the trimmed airborne start.
	_airplane_start_preference = "airborne" if airplane == FlightSession.START_HALF_POWER else airplane
	_rotorcraft_start_preference = rotorcraft
	airship_start_preference = airship
	reapply_start_preference()


## The remembered start of a class, before this field or aircraft limits it.
func start_preference(rotorcraft: bool) -> String:
	return _rotorcraft_start_preference if rotorcraft else _airplane_start_preference


## Shows the remembered start again after the aircraft or the landscape changed what is available.
func reapply_start_preference() -> void:
	_show_start_choice(airship_start_preference if activity_id == AirshipCatalog.STOCK_ID else start_preference(Catalog.is_rotorcraft(aircraft_id)))


func battery_preference() -> String:
	return _battery_preference


func fuel_preference() -> float:
	return _fuel_preference


func _show_start_choice(choice: String) -> void:
	var previous := start_choice
	boat_energy_button.visible = Roster.Manta.is_manta(activity_id)
	if boat_energy_button.visible:
		var label := tr("Fuel") if activity_id == Roster.Manta.NITRO else tr("Battery")
		boat_energy_button.text = label + " · " + _boat_energy_label()
	if activity_id == AirshipCatalog.STOCK_ID:
		var ground_start := is_club_field()
		start_choice = "runway" if ground_start and choice == "runway" else "airborne"
		start_button.disabled = not ground_start
		start_button.text = tr("Start: runway") if start_choice == "runway" else tr("Start: in the air")
		limits_label.text = "On the wheels" if start_choice == "runway" else "Airborne release (6 m)"
		start_button.tooltip_text = tr(limits_label.text) if ground_start else tr("This landscape supports airborne starts only.")
		_update_launch_caption()
		if start_choice != previous:
			launch_setup_changed.emit()
		return
	if Roster.family(activity_id) in [Roster.BOAT, Roster.FLOATPLANE]:
		var calm_only := Roster.family(activity_id) == Roster.FLOATPLANE
		start_button.disabled = calm_only
		start_button.text = tr("Club lake") + " · " + (tr("Waves") if boat_waves and not calm_only else tr("Calm"))
		limits_label.text = Roster.entry(activity_id).status_note
		start_button.tooltip_text = tr(limits_label.text)
		_update_launch_caption()
		return
	if Roster.family(activity_id) == Roster.GLIDER:
		var trainer := Roster.entry(activity_id)
		start_button.disabled = true
		start_button.text = tr(trainer.summary) if aerotow.launch_choice().is_empty() else aerotow.summary()
		start_button.tooltip_text = tr(trainer.status_note)
		limits_label.text = trainer.status_note
		_update_launch_caption()
		return
	if not activity_id.is_empty():
		# UI-39: the activity owns its start and setup; the aircraft's remembered start stays untouched.
		start_button.disabled = true
		start_button.text = tr("Start: set up in the activity")
		start_button.tooltip_text = tr("This vehicle is set up and started from its own activity menu.")
		limits_label.text = "This vehicle is set up and started from its own activity menu."
		_update_launch_caption()
		return
	if Catalog.is_rotorcraft(aircraft_id):
		start_choice = "airborne" if choice == "airborne" or not rotorcraft_pad_available else "runway"
		start_button.disabled = not rotorcraft_pad_available
		start_button.text = tr("Start: hover") if start_choice == "airborne" else tr("Start: helicopter pad")
		start_button.tooltip_text = tr("Choose a stopped rotor on the pad or a trimmed practice hover.")
		if not rotorcraft_pad_available:
			start_button.tooltip_text = tr("This landscape supports airborne starts only.")
		limits_label.text = tr("Experimental helicopter. On the pad: arm, release hold, wait for RPM, then raise collective.")
		_update_launch_caption()
		if start_choice != previous:
			launch_setup_changed.emit()
		return
	var supported: bool = Catalog.runway_supported(aircraft_id) and runway_available
	# X8-07: an airplane without landing gear starts from the field by hand; a remembered ground start shows as this one.
	var hand: bool = Catalog.hand_launch_supported(aircraft_id)
	# D6e-R4: every airplane launches trimmed for level flight at 50 % throttle, in the air or after the runway
	# takeoff, so the former explicit "50% throttle" choice is this airborne start and is shown as such.
	var airborne: bool = choice == "airborne" or choice == FlightSession.START_HALF_POWER
	start_choice = "runway" if supported and not airborne else FlightSession.START_HAND_LAUNCH if hand and not airborne else "airborne"
	start_button.disabled = not supported and not hand
	start_button.text = tr("Start: runway") if start_choice == "runway" else tr("Start: hand launch") \
		if start_choice == FlightSession.START_HAND_LAUNCH else tr("Start: in the air")
	limits_label.text = "Starts on the runway, trimmed for level flight at 50% throttle. Experimental ground handling." if start_choice == "runway" \
		else "Thrown by hand into the wind at full throttle, trimmed for level flight at 50% throttle." \
		if start_choice == FlightSession.START_HAND_LAUNCH else "Starts in level flight at 50% throttle. Trim stays fixed while you fly."
	start_button.tooltip_text = tr(limits_label.text)
	_update_launch_caption()
	if start_choice != previous:
		launch_setup_changed.emit()


func supports_imported_runway() -> bool:
	return _airplane_selected() and Catalog.runway_supported(selected_id())


func imported_runway_aircraft() -> String:
	return selected_id() if supports_imported_runway() else ""


func _open_landscape_import() -> void:
	if _landscape_import == null:
		_landscape_import = LandscapeImport.new()
		_landscape_import.name = "LandscapeImport"
		add_child(_landscape_import)
		_landscape_import.flight_requested.connect(imported_flight_requested.emit)
		_landscape_import.visibility_changed.connect(func() -> void:
			if not _landscape_import.visible and _landscape_import_button.is_visible_in_tree():
				_landscape_import_button.grab_focus())
	_landscape_import.runway_aircraft = imported_runway_aircraft()
	_landscape_import.open_browser()


func set_landscape(id: String) -> void:
	landscape_id = id if Landscapes.has(id) else Landscapes.DEFAULT_ID
	landscape_button.text = tr("Landscape: %s") % tr(Landscapes.entry(landscape_id).name)
	landscape_button.tooltip_text = tr("Choose the landscape for your next flight.")
	_update_launch_caption()
	_update_companions_text()
	if natural_random_button != null:
		_update_landscape_activities()
		_update_launch_admission()


## The stock blimp ground start and Natural Random use Club's field definition.
func is_club_field() -> bool:
	return landscape_id == Landscapes.DEFAULT_ID and runway_available


func _update_landscape_activities() -> void:
	# UI-34d (UI-30 AS-6): Natural Random draws its own airplane, so only the field limits it.
	natural_random_button.disabled = not is_club_field()
	natural_random_button.tooltip_text = tr("Natural Random requires Club field.") if natural_random_button.disabled else ""


## BAT-13: keep the selected mode only where the aircraft supports it; aircraft without pack data stay ideal.
func set_battery_mode(mode: String) -> void:
	var previous := battery_mode
	if mode in Catalog.BATTERY_MODES:
		_battery_preference = mode
	battery_mode = _battery_preference if Catalog.has_battery_mode(aircraft_id, _battery_preference) else "ideal"
	battery_button.visible = not Catalog.battery_data(aircraft_id).is_empty() and _airplane_selected()
	battery_button.text = tr("Battery: finite pack (experimental)") if battery_mode == "pack" else tr("Battery: ideal (never runs flat)")
	battery_button.tooltip_text = tr("Finite pack: charge runs out, voltage sags under load and in the cold, the pack warms and the ESC cuts power at low voltage. Ideal: constant voltage.")
	_refresh_battery_box()
	if battery_mode != previous:
		launch_setup_changed.emit()


func set_battery_box(box: RefCounted, enabled: bool) -> void:
	battery_box = box
	battery_box_enabled = enabled and box != null
	_refresh_battery_box()


## The selected aircraft flies a pack from the box.
func uses_battery_box() -> bool:
	return battery_box_enabled and battery_mode == "pack" and _airplane_selected()


## Why the box cannot supply a pack now; "" when it can or is not used.
func battery_box_blocker() -> String:
	if not uses_battery_box():
		return ""
	var minutes: int = battery_box.minutes_to_next(Time.get_unix_time_from_system())
	return "" if minutes == 0 else tr("All battery packs are charging. The next one is ready in %d min.") % minutes


func _refresh_battery_box() -> void:
	battery_box_button.visible = battery_box != null and battery_mode == "pack" and battery_button.visible
	if not battery_box_button.visible:
		return
	if not battery_box_enabled:
		battery_box_button.text = tr("Battery box: off (a full pack at every start)")
	else:
		var now := Time.get_unix_time_from_system()
		var minutes: int = battery_box.minutes_to_next(now)
		battery_box_button.text = tr("Battery box: %d of %d packs ready") % [battery_box.ready_count(now), battery_box.packs.size()] \
			if minutes == 0 else tr("Battery box: all packs charging, next in %d min") % minutes
	battery_box_button.tooltip_text = tr("Fly with a few packs, as at the field. A restart or crash continues with the charge that is left, and an empty pack recharges in real time.")


func _cycle_battery_mode() -> void:
	set_battery_mode("ideal" if battery_mode == "pack" else "pack")


## FUEL-07: only finite-fuel aircraft burn their tank; every other aircraft flies its fixed build (fill 1).
func set_fuel_fill(fill: float) -> void:
	var previous := fuel_start_fill
	if fill in FUEL_FILLS:
		_fuel_preference = fill
	var finite: bool = Catalog.has_finite_fuel(aircraft_id)
	fuel_start_fill = _fuel_preference if finite else 1.0
	fuel_button.visible = finite and activity_id.is_empty()
	fuel_button.text = tr("Fuel: full tank") if fuel_start_fill == 1.0 \
		else tr("Fuel: %d %% of the tank") % roundi(fuel_start_fill * 100.0)
	fuel_button.tooltip_text = tr("Start fill of the engine's tank. Fuel burns in flight: the airplane gets lighter and its balance moves aft as the tank empties.")
	if fuel_start_fill != previous:
		launch_setup_changed.emit()


## F4U-16: the saved paint scheme per catalog aircraft ([liveries] preferences).
func set_livery_preferences(preferences: Dictionary) -> void:
	_livery_preferences = preferences.duplicate()
	_update_livery()


## Records `livery` for the current vehicle and shows it; an ID the vehicle does not offer shows its default paint.
## UI-39: the RC blimp's skins are its paints (airship_skin_id); they never enter the aircraft [liveries].
func set_livery(livery: String) -> String:
	if not activity_id.is_empty():
		if Roster.family(activity_id) == Roster.AIRSHIP:
			airship_skin_id = Roster.resolve_skin(activity_id, livery)
		else:
			vehicle_skins[activity_id] = Roster.resolve_skin(activity_id, livery)
	else:
		_livery_preferences[aircraft_id] = livery
	_update_livery(true)
	return livery_id


func _update_livery(paint_only := false) -> void:
	if livery_button == null:
		return
	var id := selected_id()
	if _livery_choices_aircraft != id:
		paint_only = false
		_livery_choices = HomePaints.choices_for(id)
		_livery_choices_aircraft = id
		livery_preview_cache = {}
	if not activity_id.is_empty():
		var wanted: String = airship_skin_id if Roster.family(id) == Roster.AIRSHIP else str(vehicle_skins.get(id, ""))
		livery_id = Roster.resolve_skin(id, wanted)
	else:
		livery_id = AirplaneBuilder.resolve_livery_choice(_livery_choices, str(_livery_preferences.get(id, "")))
	# A try-on changes only the caption. The vehicle, actions and focus paths
	# stay fixed while the gallery is open.
	if paint_only and _livery_row != null and _pages.size() >= 2:
		_update_paint_caption(_livery_row.get_parent() == _preview_paint_slot)
		return
	livery_button.visible = _livery_choices.size() > 1 or activity_id.is_empty() and CustomSkin.supports(id)
	if variants_button != null:
		variants_button.visible = activity_id.is_empty() and Catalog.variants(id).size() > 1
		explore_button.visible = activity_id.is_empty() and not Catalog.exploration_sources(id).is_empty()
	_update_livery_row()


func _update_livery_row() -> void:
	if _livery_row == null or _pages.size() < 2:
		return
	# UI-40c: in its fixed corner the paint stays on every page; inside the Vehicles list it follows that page.
	var in_corner := _livery_row.get_parent() == _preview_paint_slot
	var actions := _row_actions()
	_livery_row.visible = (in_corner or _pages[0].visible or _pages[1].visible) and not actions.is_empty()
	var two_lines := in_corner or UiTheme.text_scale < 1.5
	if variants_button != null and variants_button.visible:
		var variant_name := tr(str(Catalog.entry(aircraft_id).get("variant_label", "Standard")))
		variants_button.accessibility_name = "%s · %s" % [tr("Variants"), variant_name]
		variants_button.text = tr("Variants") + ("\n" if two_lines else " · ") + variant_name
		variants_button.tooltip_text = tr("Choose a shape variant (%d)") % Catalog.variants(aircraft_id).size()
	if explore_button != null and explore_button.visible:
		explore_button.accessibility_name = tr("Explore This Model")
		explore_button.text = tr("Explore This Model") + ("\n" + tr("Exploded view · parts · internals") if two_lines else "")
		explore_button.tooltip_text = tr("Take the model apart: exploded view, every part, the structure inside and the engine.")
	_update_paint_caption(in_corner)
	if not is_inside_tree():
		return
	var selected := _catalog_focus_target()
	var beside_model := in_corner and _livery_row.visible
	# The row is entered at its bottom action beside the model (level with FLY) and at its top action in the list.
	var entry: Button = actions.back() if not actions.is_empty() else livery_button
	var first: Button = actions.front() if not actions.is_empty() else livery_button
	fly_button.focus_neighbor_right = fly_button.get_path_to(entry if beside_model else language_button)
	next_button.focus_neighbor_right = next_button.get_path_to(entry) if beside_model else NodePath()
	_page_buttons[1].focus_neighbor_bottom = _page_buttons[1].get_path_to(
		first if not in_corner and _pages[1].visible and _livery_row.visible else selected)
	for index in actions.size():
		var action := actions[index]
		var above: Control = actions[index - 1] if index > 0 else null
		var below: Control = actions[index + 1] if index + 1 < actions.size() else null
		if beside_model:
			action.focus_neighbor_left = action.get_path_to(next_button if fly_button.disabled else fly_button)
			# UI-40o: under the Hangar, Up returns to the list; elsewhere it reaches the header.
			action.focus_neighbor_top = action.get_path_to(above if above != null else (selected if _hangar_mode else settings_button))
			action.focus_neighbor_bottom = action.get_path_to(below) if below != null else NodePath()
		else:
			action.focus_neighbor_left = NodePath()
			action.focus_neighbor_top = action.get_path_to(above if above != null else _page_buttons[1])
			action.focus_neighbor_bottom = action.get_path_to(below if below != null else selected)
	_update_hangar_bottom()


func _update_paint_caption(in_corner: bool) -> void:
	if livery_button.visible:
		var selected_paint := str(_livery_choices[_livery_index()].label)
		var tracked: bool = GroundCatalog.entry(activity_id).get("tracked", false)
		var action := tr("Body and paint") if tracked else tr("Change skin")
		livery_button.accessibility_name = "%s · %s" % [action, selected_paint]
		# The compact catalog scroll can be shorter than two enlarged lines.
		livery_button.text = livery_button.accessibility_name if not in_corner and UiTheme.text_scale >= 1.5 else action + "\n" + selected_paint
		livery_button.tooltip_text = "%s\n%s" % [tr("Choose paint (%d)") % _livery_choices.size(), selected_paint]
		if tracked:
			livery_button.tooltip_text = "%s\n%s" % [livery_button.accessibility_name,
				tr("Body and paint changes are cosmetic. Mass and collisions stay the same.")]


func _livery_index() -> int:
	for index in _livery_choices.size():
		if _livery_choices[index].id == livery_id: return index
	return 0


func has_multiple_liveries() -> bool:
	return _livery_choices.size() > 1


func livery_choices() -> Array:
	return _livery_choices.duplicate(true)


func refresh_liveries() -> void:
	_livery_choices_aircraft = ""
	_update_livery()


func _cycle_fuel_fill() -> void:
	set_fuel_fill(FUEL_FILLS[(FUEL_FILLS.find(fuel_start_fill) + 1) % FUEL_FILLS.size()])


## The Manta carries its own pack or tank selection. The airplane's
## battery mode and fuel preference stay independent of both boats.
func boat_energy_option() -> int:
	return int(boat_energy.get(activity_id, 0))


func _boat_energy_label() -> String:
	var config := Roster.Manta.configuration(activity_id, boat_energy_option())
	if config.nitro:
		return "%d mL" % roundi(config.capacity * config.fill)
	return "4S %d mAh" % roundi(config.capacity * 1000.0)


func _cycle_boat_energy() -> void:
	if not Roster.Manta.is_manta(activity_id):
		return
	var count := Roster.Manta.FILL.size() if activity_id == Roster.Manta.NITRO else Roster.Manta.PACK_AH.size()
	boat_energy[activity_id] = (boat_energy_option() + 1) % count
	reapply_start_preference()
	launch_setup_changed.emit()


func _cycle_start_choice() -> void:
	if Roster.family(activity_id) == Roster.BOAT:
		boat_waves = not boat_waves
		reapply_start_preference()
		launch_setup_changed.emit()
		return
	if activity_id == AirshipCatalog.STOCK_ID and is_club_field():
		start_requested.emit("runway" if start_choice == "airborne" else "airborne")
		return
	if not activity_id.is_empty():
		return
	if Catalog.is_rotorcraft(aircraft_id):
		start_requested.emit("runway" if start_choice == "airborne" else "airborne")
		return
	var choices: Array[String] = []
	if Catalog.runway_supported(aircraft_id) and runway_available:
		choices.append("runway")
	elif Catalog.hand_launch_supported(aircraft_id):
		choices.append(FlightSession.START_HAND_LAUNCH)
	choices.append("airborne")
	start_requested.emit(choices[(choices.find(start_choice) + 1) % choices.size()])


## Keeps only a complete validated config. A corrupt preference can never stop Home from opening.
func set_weather_config(raw: Variant) -> void:
	var previous := weather_config
	var checked := WeatherSettings.validate(raw)
	weather_config = checked.config.duplicate(true) if checked.ok else WeatherSettings.defaults()
	if weather_config != previous:
		_clear_launch_note()
	if is_node_ready():
		_update_weather_text()
		_update_launch_admission()
	if weather_config != previous:
		launch_setup_changed.emit()


## Keeps a complete validated lighting selection for the Home summary and flight handoff.
func set_sky_config(raw: Variant) -> void:
	var checked: Dictionary = SkyConfig.validate(raw)
	sky_config = checked.config if checked.ok else SkyConfig.defaults()
	if is_node_ready():
		_update_weather_text()


func set_lighting_config(raw: Variant) -> void:
	var checked: Dictionary = TimeOfDay.validate(raw)
	lighting_config = checked.config.duplicate(true) if checked.get("ok", false) else TimeOfDay.defaults()
	if is_node_ready():
		_update_weather_text()


## Shows the FW preset that Home and the next flight will use; unknown values fall back to the fixed daytime world.
func set_time_of_day(preset: String) -> void:
	time_of_day = preset if Conditions.HOME_CHOICES.has(preset) else "day"
	if is_node_ready():
		_update_texts()


## A rejected launch leaves the same usable Home, including keyboard focus.
func reject_start(message: String) -> void:
	_fly_sent = false
	_refresh_selection()
	set_note(message)
	_launch_note_key = message
	var action: Control = review_conditions_button if review_conditions_button.visible else fly_button
	if can_focus(action):
		action.grab_focus()


func refuse_conditions() -> void:
	_fly_sent = false
	_clear_launch_note()
	_refresh_selection()
	_focus_launch_action()


## Cancellation is a completed player decision, separate from startup failure.
func cancel_start() -> void:
	reject_start("")
	_launch_note_key = "Flight preparation cancelled."
	_refresh_launch_note()


func fail_start(reason: String) -> void:
	reject_start("")
	_launch_note_key = "Could not start flight: %s"
	_launch_note_reason = reason
	_refresh_launch_note()


func _refresh_launch_note() -> void:
	if _launch_note_key.is_empty():
		return
	note_label.text = tr(_launch_note_key) % tr(_launch_note_reason) if _launch_note_key == "Could not start flight: %s" else tr(_launch_note_key)
	note_label.visible = true


func _clear_launch_note() -> void:
	if not _launch_note_key.is_empty():
		set_note("")


## A dialog may hide its own invoking action by correcting the launch conditions.
func _focus_launch_action() -> void:
	for action: Control in [review_conditions_button, fly_button, next_button, _page_buttons[0]]:
		if can_focus(action):
			action.grab_focus()
			return


func _notification(what: int) -> void:
	if what == NOTIFICATION_TRANSLATION_CHANGED and is_node_ready():
		_statistics_card_revision = -1
		_last_aircraft_text = ""
		_last_pilot_text = ""
		_update_catalog_row_labels()
		_refresh_statistics_summary()
		set_landscape(landscape_id)
		_show_start_choice(start_choice) # re-render the translated label; never re-record the remembered choice
		_update_texts()
		_apply_hangar_filter() # UI-40o: the Hangar counter is built with tr()
	elif what == NOTIFICATION_THEME_CHANGED and is_node_ready():
		_queue_responsive_layout()
	elif what == NOTIFICATION_APPLICATION_FOCUS_IN and is_node_ready():
		_fill_legend() # the player may have switched keyboard layout meanwhile (no engine signal for it, research 25)


## The keyboard legend from the shared table (ui/controls_reference.gd), keys named as the current layout prints them.
func _fill_legend(mapper := Callable()) -> void:
	# Resolve physical labels on every request, including focus regain after a layout change.
	# Keep only strings, never a mapper or detached controls. Translation of action Labels stays live.
	var rows: Array = []
	var vehicle_type := Reference.ROTORCRAFT if Catalog.is_rotorcraft(aircraft_id) else Reference.AIRPLANE
	for entry in Reference.flight_table(vehicle_type):
		var keys := PackedStringArray()
		for key in entry[0]:
			keys.append(KeyCap.ARROW_KEYS[key] if KeyCap.ARROW_KEYS.has(key) else KeyLabels.label(key, mapper))
		rows.append([keys, entry[1]])
	if rows == _legend_rows:
		return
	_legend_rows = rows
	for c in keys_legend.get_children():
		keys_legend.remove_child(c)
		c.queue_free()
	for row in rows:
		var caps := HBoxContainer.new()
		caps.add_theme_constant_override("separation", 4)
		for key: String in row[0]:
			caps.add_child(KeyCap.make(key))
		var pair := HBoxContainer.new()
		pair.add_theme_constant_override("separation", 10)
		pair.add_child(caps)
		pair.add_child(_label(row[1], "SecondaryLabel"))
		keys_legend.add_child(pair)


## A one-line message under the buttons (e.g. a settings file that could not be saved); "" hides it.
func set_note(text: String) -> void:
	_launch_note_key = ""
	_launch_note_reason = ""
	note_label.text = text
	note_label.visible = text != ""
	if is_node_ready():
		_queue_responsive_layout()


func set_basic_graphics_notice(active: bool, review_gpu := false, dynamic_resolution := false) -> void:
	if active:
		basic_graphics_notice.text = "We chose lighter graphics with dynamic resolution. Change the FPS target in Settings > Display." \
			if dynamic_resolution else "We selected lighter graphics settings for your GPU to help keep the simulator responsive. Visual detail starts at its lowest setting. In Settings > Graphics, raise one option at a time and check how smoothly the simulator runs."
	if active != basic_graphics_notice.visible or review_gpu != gpu_review_button.visible:
		basic_graphics_notice.visible = active
		gpu_review_button.visible = review_gpu
		_queue_responsive_layout()


## Keep compatibility selection information visible through unrelated setting changes.
func set_stock_selection_notice(id: String) -> void:
	_retained_stock_id = id
	stock_selection_notice.visible = not id.is_empty()
	stock_selection_notice.text = tr("%s is a technical configuration. Home is using %s. Existing builds and technical launches remain available; your saved selection is retained until you choose an aircraft or Fly.") \
		% [Catalog.short_name(id), Catalog.short_name(aircraft_id)] if not id.is_empty() else ""
	if is_node_ready():
		_queue_responsive_layout()


## Displays the explicitly selected flight and menu devices. Empty names mean keyboard/no controller.
func set_controller_devices(flight_name: String, menu_name: String) -> void:
	_flight_device_name = flight_name.strip_edges()
	_menu_device_name = menu_name.strip_edges()
	_controller_state_received = true
	_update_control()


## Shows the completed flight's failure outcome independently of the in-flight notification preference.
func set_failure_debrief(status: Dictionary) -> void:
	var message := failure_debrief_text(status)
	if message.is_empty():
		return
	if not note_label.text.is_empty():
		message = note_label.text + " · " + message
	set_note(message)


func failure_debrief_text(status: Dictionary) -> String:
	if bool(status.get("active", false)):
		var label := str(status.get("label", ""))
		return tr("Last flight: %s") % tr(label) if not label.is_empty() else tr("Last flight: a failure activated.")
	if bool(status.get("selected", false)):
		return tr("Flight ended before the scheduled failure.")
	if bool(status.get("enabled", false)):
		return tr("No failure was assigned to the last flight.")
	return ""


## The checked next-flight preference is shown beside the Home entry; it never changes the active flight.
func set_failure_config(config: Dictionary) -> void:
	failure_config = config.duplicate(true)
	if is_node_ready():
		_update_failure_summary()


## D6-TRIM-01: the checked next-flight trim practice preference, shown beside its Home entry.
func set_out_of_trim_config(config: Dictionary) -> void:
	var checked: Dictionary = OutOfTrim.validate(config)
	out_of_trim_config = checked.config if checked.ok else OutOfTrim.defaults()
	if is_node_ready():
		_update_trim_practice_summary()


func _update_trim_practice_summary() -> void:
	if trim_practice_summary_label == null:
		return
	if not _airplane_selected():
		trim_practice_summary_label.text = tr("Next flight trim: Airplanes only")
	elif not bool(out_of_trim_config.get("enabled", false)):
		trim_practice_summary_label.text = tr("Next flight trim: Off")
	elif out_of_trim_config.get("mode") == OutOfTrim.MODE_EVERY_FLIGHT:
		trim_practice_summary_label.text = tr("Next flight trim: %d%% out of trim · every flight") % int(out_of_trim_config.intensity_percent)
	else:
		trim_practice_summary_label.text = tr("Next flight trim: %d%% out of trim · first flight only") % int(out_of_trim_config.intensity_percent)


func set_companion_config(raw: Variant) -> Dictionary:
	var checked: Dictionary = CompanionConfig.validate(raw)
	if not checked.get("ok", false):
		return checked
	companion_config = checked.config.duplicate(true)
	if is_node_ready():
		_update_companions_text()
	return checked


func _update_failure_summary() -> void:
	if failure_summary_label == null:
		return
	var probability := clampi(int(failure_config.get("probability_percent", 0)), 0, 100)
	if failure_launch_notice != null:
		var was_visible := failure_launch_notice.visible
		failure_launch_notice.text = tr("Failure practice: %d%%") % probability
		failure_launch_notice.visible = probability > 0 and _airplane_selected() \
			and Catalog.can_fly(aircraft_id) and fly_button.visible
		if was_visible != failure_launch_notice.visible and is_node_ready():
			_queue_responsive_layout()
	if not _airplane_selected():
		failure_summary_label.text = tr("Next flight failures: Airplanes only")
		return
	var customized := not FailureConfig.uses_default_selection(failure_config)
	if probability == 0:
		failure_summary_label.text = tr("Next flight failures: Off")
	elif customized and bool(failure_config.get("include_catastrophic", false)):
		failure_summary_label.text = tr("Next flight failures: %d%% · Custom · Catastrophic enabled") % probability
	elif customized:
		failure_summary_label.text = tr("Next flight failures: %d%% · Custom") % probability
	elif bool(failure_config.get("include_catastrophic", false)):
		failure_summary_label.text = tr("Next flight failures: %d%% · Catastrophic enabled") % probability
	else:
		failure_summary_label.text = tr("Next flight failures: %d%% · Standard") % probability


func _update_companions_text() -> void:
	if companions_button == null:
		return
	var enabled := bool(companion_config.get("enabled", false))
	var count := int(companion_config.get("count", 1))
	var seed := int(companion_config.get("seed", 1))
	var engine_qualified := CompanionConfig.engine_qualified()
	var available := engine_qualified and _airplane_selected() and landscape_id == Landscapes.DEFAULT_ID
	companions_button.text = tr("Flight companions: %s · %d") % [
		tr("On") if enabled else tr("Off"), count,
	]
	companions_button.tooltip_text = tr("Flight companions: %s · %d companions · seed %d") % [
		tr("On") if enabled else tr("Off"), count, seed,
	]
	if not engine_qualified:
		companions_button.text = tr("Flight companions: Unavailable")
		companions_button.tooltip_text = tr("Flight companions are unavailable in this game build.")
	elif not available:
		companions_button.tooltip_text += "\n" + tr("Available for airplanes at Club Field.")
	companions_button.disabled = not available


## UI-16: a small card at the top right over the backdrop (outside the column, so nothing moves) saying that the
## release in `info` (app_state/update_check.gd notice) is published. It never takes the focus from Fly.
func show_update(info: Dictionary) -> void:
	if update_notice == null:
		update_notice = UpdateNotice.new()
		update_notice.download_requested.connect(func(url: String) -> void: update_download_requested.emit(url))
		update_notice.hide_requested.connect(_on_update_hidden)
		update_notice.later_requested.connect(_on_update_later)
		update_notice.hidden.connect(_queue_responsive_layout)
		add_child(update_notice)
	update_notice.show_release(info)
	_apply_responsive_layout()


func hide_update() -> void:
	if update_notice != null:
		var focused := get_viewport().gui_get_focus_owner()
		var restore_focus := focused != null and update_notice.is_ancestor_of(focused)
		update_notice.visible = false
		if restore_focus:
			_focus_launch_action()


## Hide leaves no focused control behind: the keyboard goes back to Fly (or the next arrow for a preview).
func _on_update_hidden(tag: String) -> void:
	update_hidden.emit(tag)
	_focus_launch_action()


func _on_update_later(tag: String) -> void:
	update_later.emit(tag)
	_focus_launch_action()


## The interface language in use, as a Preferences.LANGUAGES code ("en" when the locale is not one of ours).
static func current_language() -> String:
	return Preferences.Languages.supported_locale(TranslationServer.get_locale())


static func next_language(code: String) -> String:
	var codes: Array = Preferences.LANGUAGES.keys()
	return codes[(codes.find(code) + 1) % codes.size()]


func _update_texts() -> void:
	_refresh_launch_note()
	set_stock_selection_notice(_retained_stock_id)
	language_button.text = tr("Language: %s") % Preferences.LANGUAGES[current_language()]
	var aircraft_position := _catalog_index(selected_id()) + 1
	aircraft_count_label.text = "%d / %d" % [aircraft_position, _catalog_ids.size()]
	aircraft_count_label.tooltip_text = tr("Aircraft %d of %d") % [aircraft_position, _catalog_ids.size()]
	var shown := Roster.entry(selected_id())
	aircraft_name_label.text = _aircraft_display_name()
	aircraft_name_label.tooltip_text = tr(shown.name)
	aircraft_summary_label.text = tr(shown.summary)
	aircraft_status_label.text = tr(PlayerNotes.player_note(shown))
	aircraft_status_label.tooltip_text = tr(shown.status_note)
	_update_flight_capability()
	_update_catalog_selection()
	_update_details_disclosure()
	_update_livery()
	previous_button.tooltip_text = tr("Previous aircraft")
	next_button.tooltip_text = tr("Next aircraft")
	_update_weather_text()
	_update_launch_admission()
	_update_failure_summary()
	_update_trim_practice_summary()
	_update_companions_text()
	_update_control()
	if is_node_ready(): _queue_responsive_layout()


func _update_weather_text() -> void:
	if weather_button == null:
		return
	var parts := PackedStringArray()
	var spatial: bool = weather_config.get("format") == WeatherSettings.SPATIAL_FORMAT
	var speed := float(weather_config.speed_mps)
	var gust := float(weather_config.gust_mps)
	var gust_up := float(weather_config.gust_up_mps)
	var turbulence := WeatherSettings.has_turbulence(weather_config)
	if speed > 0.0:
		var wind_text := tr("%s m/s from %03.0f°") % [String.num(speed, 1), float(weather_config.from_deg)]
		parts.append(wind_text)
	if gust > 0.0:
		parts.append(tr("gust %s m/s") % String.num(gust, 1))
	if gust_up != 0.0:
		parts.append(tr("up %s m/s") % String.num(gust_up, 1))
	if turbulence:
		var rms: Array = weather_config.turbulence_rms_mps
		parts.append(tr("Turbulence RMS N/E/Up: %s / %s / %s m/s; tau %s s; seed %s") % [
			String.num(float(rms[0]), 1), String.num(float(rms[1]), 1), String.num(float(rms[2]), 1),
			String.num(float(weather_config.turbulence_tau_s), 1), str(int(weather_config.turbulence_seed)),
		])
	if weather_config.get("format", "") in [WeatherSettings.ATMOSPHERE_FORMAT, WeatherSettings.COLUMN_FORMAT, WeatherSettings.SPATIAL_FORMAT]:
		if WeatherSettings.has_vertical_atmosphere(weather_config):
			var column_air: Dictionary = WeatherSettings.atmosphere(weather_config)
			if column_air.get("ok", false):
				var atmosphere_summary: String = tr("Standard atmosphere")
				parts.append(tr("Standard ISA at field %s m · density %s kg/m³") % [
					String.num(float(weather_config.field_elevation_m), 1),
					String.num(float(column_air.rho_kgm3), 3),
				])
		elif WeatherSettings.has_atmosphere(weather_config):
			var air: Dictionary = WeatherSettings.atmosphere(weather_config)
			if air.get("ok", false):
				var atmosphere_summary: String = tr("Thin air") if float(air.rho_kgm3) < 1.225 else tr("Custom air")
				parts.append(tr("Field %s m · %s °C · QNH %s hPa · RH %s%% · density %s kg/m³ · density altitude %s m") % [
					String.num(float(weather_config.field_elevation_m), 1),
					String.num(float(weather_config.temperature_c), 1),
					String.num(float(weather_config.qnh_hpa), 1),
					String.num(float(weather_config.relative_humidity_pct), 0),
					String.num(float(air.rho_kgm3), 3),
					String.num(float(air.density_altitude_m), 0),
				])
		else:
			parts.append(tr("Reference air · fixed density 1.225 kg/m³"))
	var lighting_summary: String = TimeOfDayControls.summary_text(lighting_config)
	if lighting_config.mode == "legacy":
		lighting_summary = tr(Conditions.HOME_LABELS[time_of_day])
	var sky_label: String = tr(SkyConfig.summary(sky_config))
	var compact := get_viewport_rect().size.x < 1500.0 or get_viewport_rect().size.y < 850.0
	var weather_brief := tr("Calm")
	if compact and maxf(speed, maxf(gust, absf(gust_up))) > 0.0:
		weather_brief = "%s m/s" % String.num(maxf(speed, maxf(gust, absf(gust_up))), 1)
	elif speed > 0.0:
		weather_brief = tr("%s m/s · %03.0f°") % [String.num(speed, 1), float(weather_config.from_deg)]
	elif gust > 0.0:
		weather_brief = tr("Gust %s m/s") % String.num(gust, 1)
	elif gust_up > 0.0:
		weather_brief = tr("Updraft %s m/s") % String.num(gust_up, 1)
	elif gust_up < 0.0:
		weather_brief = tr("Downdraft %s m/s") % String.num(absf(gust_up), 1)
	if spatial:
		var profile: Dictionary = weather_config.spatial_wind.profile
		weather_brief = tr("Spatial wind") + " · %.1f m/s" % float(profile.reference_speed_mps)
		parts.append(tr("Reference: %.1f m/s FROM %03.0f° at %.0f m AGL") % [
			float(profile.reference_speed_mps), float(profile.reference_from_deg), float(profile.reference_height_agl_m),
		])
	weather_button.text = tr("Conditions") if weather_brief == tr("Calm") else "%s\n%s" % [tr("Conditions"), weather_brief]
	var time_brief := tr("Evening") if time_of_day == "evening" else tr(Conditions.HOME_LABELS[time_of_day])
	if compact and time_of_day == "winter_noon": time_brief = tr("Winter noon")
	if compact and time_of_day == "night": time_brief = tr("Full moon")
	if compact and time_of_day == "moonrise": time_brief = tr("Moonrise") # FW-MOON-11
	if compact and time_of_day == "daybreak": time_brief = tr("Sunrise") # LGT-36
	if compact and time_of_day == "night_dark": time_brief = tr("New moon")
	if lighting_config.mode == "astronomical": time_brief = TimeOfDay.format_time(int(lighting_config.local_seconds))
	# UI-40q: one line per quick choice where the rail is wide, like "Landscape: …"; two in the compact two-column grid.
	var row_format := "%s\n%s" if compact else "%s: %s"
	time_button.text = row_format % [tr("Time of day"), time_brief]
	weather_button.clip_text = false
	var weather_help: String = tr("Uniform wind and repeating gusts with optional seeded turbulence. Field atmosphere sets modeled air density.")
	if spatial:
		weather_help = tr("Spatial wind varies with position and height. This flat-field model is experimental.")
	var standard_column_active: bool = WeatherSettings.has_vertical_atmosphere(weather_config)
	if standard_column_active:
		weather_help += "\n" + tr("Standard dry ISA density varies with geometric altitude from −500 to 11,000 m. This is a reference profile, not measured weather.")
	var helicopter_weather_eligible: bool = not turbulence and not standard_column_active and not spatial
	if not activity_id.is_empty():
		weather_help = tr("Wind and air settings apply to airplanes and helicopters only.")
	elif Catalog.is_rotorcraft(aircraft_id):
		if not helicopter_weather_eligible:
			var unsupported: PackedStringArray = []
			if spatial:
				unsupported.append(tr("Spatial wind"))
			if turbulence:
				unsupported.append(tr("Turbulence"))
			if standard_column_active:
				unsupported.append(tr("Standard atmosphere by altitude"))
			weather_help = tr("Helicopter weather does not support %s. Use steady wind and repeating gusts.") % ", ".join(unsupported)
		else:
			weather_help = tr("Helicopter weather uses steady wind and repeating gusts. Turbulence and altitude-varying atmosphere are not integrated yet.")
	weather_button.tooltip_text = "%s\n%s\n%s" % [
		weather_help,
		" · ".join(parts) if not parts.is_empty() else tr("Calm"),
		"%s · %s" % [sky_label, lighting_summary],
	]
	time_button.tooltip_text = "%s · %s" % [tr(Conditions.HOME_LABELS[time_of_day]), lighting_summary]
	var wind_id := _current_wind_id()
	wind_button.text = row_format % [tr("Wind"), tr(WindPresets.row_label(wind_id)) if not wind_id.is_empty() else tr("Custom")]
	wind_button.tooltip_text = "%s\n%s" % [
		tr("Wind and air settings apply to airplanes and helicopters only.") if not activity_id.is_empty()
			else tr("Press for the next wind preset. Conditions has the exact values, turbulence and air."),
		" · ".join(parts) if not parts.is_empty() else tr("Calm"),
	]


func _current_wind_id() -> String:
	var rotorcraft := Catalog.is_rotorcraft(aircraft_id)
	if _wind_id_config == null or rotorcraft != _wind_id_rotorcraft or _wind_id_config != weather_config:
		_wind_id = WindPresets.current_id(weather_config, rotorcraft)
		_wind_id_config = weather_config.duplicate(true)
		_wind_id_rotorcraft = rotorcraft
	return _wind_id


## Show the explicit flight selection. A connected device alone never takes control.
func _update_control() -> void:
	# The legend shows airplane/helicopter keys; other vehicles show their own controls in their activity.
	keys_legend.visible = _flight_device_name.is_empty() and activity_id.is_empty()
	if _flight_device_name.is_empty():
		control_label.text = tr("Flight input: Keyboard")
		control_label.tooltip_text = tr("Flight: keyboard (no controller selected).")
	else:
		control_label.text = tr("Flight input: %s") % _flight_device_name
		control_label.tooltip_text = tr("Flight controller: %s. Review your bindings in Controls.") % _flight_device_name
	if input_chip != null:
		var chip_text := "● " + (tr("Keyboard") if _flight_device_name.is_empty() else _flight_device_name)
		var chip_changed := chip_text != input_chip.text
		input_chip.text = chip_text
		input_chip.tooltip_text = control_label.tooltip_text
		input_chip.accessibility_name = control_label.text
		if _flight_device_name.is_empty():
			input_chip.remove_theme_color_override("font_color")
		else:
			input_chip.add_theme_color_override("font_color", UiTheme.FOCUS) # a selected device reads as ready
		if chip_changed and is_inside_tree():
			_queue_responsive_layout()
	if _menu_device_name.is_empty():
		controller_prompt_label.text = tr("Menu input: Keyboard")
		controller_prompt_label.tooltip_text = tr("Press A / Cross to claim gamepad menu controls.")
	else:
		controller_prompt_label.text = tr("Menu input: %s") % _menu_device_name
		controller_prompt_label.tooltip_text = tr("Menu controller: %s") % _menu_device_name
	controller_prompt_label.visible = _controller_state_received


func show_landing_briefing(error := "") -> void:
	if has_node("LandingBriefing"):
		return
	var briefing := ConfirmationDialog.new()
	briefing.name = "LandingBriefing"
	briefing.title = tr("Landing practice")
	var device := _flight_device_name if not _flight_device_name.is_empty() else tr("Keyboard")
	briefing.dialog_text = tr("Land the Ugly Stik and stop on the Club field runway. Calm air, 12 m/s, 6 m high.") + "\n" + tr("Flight input: %s") % device
	if not error.is_empty():
		briefing.dialog_text += "\n" + error
	briefing.exclusive = true
	briefing.get_ok_button().text = tr("Fly eastbound")
	briefing.add_button(tr("Fly westbound"), true, "west")
	add_child(briefing)
	var launch := func(direction: String) -> void:
		if briefing.is_queued_for_deletion(): return
		briefing.hide()
		remove_child(briefing)
		briefing.queue_free()
		landing_practice_requested.emit(direction)
	briefing.confirmed.connect(launch.bind("east"))
	briefing.custom_action.connect(func(action: StringName) -> void:
		if action == &"west": launch.call("west"))
	briefing.canceled.connect(briefing.queue_free)
	briefing.popup_centered_clamped(Vector2i(540, 180))


func _on_fly() -> void:
	if not _active or _fly_sent:
		return
	if not activity_id.is_empty():
		# UI-39: AppRoot starts the activity in its exclusive slot (and keeps this Home usable if it cannot).
		if not _update_launch_admission():
			return
		match Roster.family(activity_id):
			Roster.GROUND: ground_vehicle_requested.emit()
			Roster.AIRSHIP: airship_requested.emit()
			Roster.MULTIROTOR: multirotor_requested.emit()
			Roster.GLIDER: glider_requested.emit()
			Roster.BOAT: boat_requested.emit(boat_waves)
			Roster.FLOATPLANE: floatplane_requested.emit(activity_id)
		return
	if not Catalog.can_fly(aircraft_id):
		return
	if not _update_launch_admission():
		review_conditions_button.grab_focus()
		return
	_fly_sent = true
	fly_button.disabled = true
	# AppRoot owns the opaque acknowledgement and its post-draw barrier.
	fly_button.text = "Preparing flight…"
	fly_requested.emit()


## Use the session's admission rule on Home's effective configuration; flight startup
## still performs its own authoritative setup and can fail for other reasons.
func _update_launch_admission() -> bool:
	if launch_warning == null or fly_button == null:
		return true
	var error := ""
	if Roster.family(activity_id) in [Roster.BOAT, Roster.FLOATPLANE]:
		if not LakeWorld.club_lake_available(Scenery.options()):
			error = "The speedboat requires the Club lake." if Roster.family(activity_id) == Roster.BOAT else "The floatplane requires the Club lake."
	elif not activity_id.is_empty() and Roster.family(activity_id) != Roster.GLIDER:
		error = Landscapes.vehicle_activity_error(landscape_id)
	if activity_id.is_empty() and Catalog.is_rotorcraft(aircraft_id):
		var session_script: Script = load("res://sim/helicopter_flight_session.gd")
		var admission: Dictionary = session_script.validate_weather_selection(weather_config)
		error = str(admission.error)
	var showing_fly := fly_button.visible
	var warning_was_visible := launch_warning.visible
	var fly_had_focus := fly_button.has_focus()
	launch_warning.text = tr(error) if not error.is_empty() else ""
	launch_warning.visible = showing_fly and not error.is_empty()
	review_conditions_button.visible = launch_warning.visible and activity_id.is_empty()
	fly_button.disabled = _fly_sent or not _selection_can_launch() or not error.is_empty()
	fly_button.focus_mode = Control.FOCUS_NONE if fly_button.disabled else Control.FOCUS_ALL
	if review_conditions_button.visible:
		review_conditions_button.focus_neighbor_top = review_conditions_button.get_path_to(start_button if _pages[0].visible else _page_buttons[1] if _pages[1].visible else _page_buttons[2])
		if fly_had_focus:
			review_conditions_button.grab_focus()
	elif fly_had_focus and launch_warning.visible:
		_focus_launch_action()
	var primary_action: Control = review_conditions_button if review_conditions_button.visible else fly_button
	_link_entry_focus()
	start_button.focus_neighbor_bottom = start_button.get_path_to(primary_action)
	if is_node_ready():
		_update_notice_focus_links()
	if warning_was_visible != launch_warning.visible and is_node_ready():
		_queue_responsive_layout()
	return error.is_empty()


static func _label(text: String, variation: String, translate := true) -> Label:
	return Widgets.label(text, variation, false, translate)


static func _button(text: String, variation: String) -> Button:
	return Widgets.button(text, variation)


## A paint-row action styled like the paint button: two lines, full row width.
func _row_action(node_name: String) -> Button:
	var button := _button("", "")
	button.name = node_name
	Widgets.mark_row(button, "open")
	button.custom_minimum_size.y = 40
	button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	button.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	button.alignment = HORIZONTAL_ALIGNMENT_LEFT
	button.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED # built with tr(); variant names are proper names
	button.visible = false
	_livery_row.add_child(button)
	return button


## The paint row's visible actions, top to bottom.
func _row_actions() -> Array[Button]:
	var out: Array[Button] = []
	for button: Button in [explore_button, variants_button, livery_button]:
		if button != null and button.visible:
			out.append(button)
	return out


static func _gap(height: int) -> Control:
	return Widgets.gap(height)
