## Stage 1 Main Menu UI — New Entry Point for THE LAST MOVE (Racing + Grounded Fighting).
extends Control

const StreetSettings := preload("res://game/core/street_settings.gd")

signal enter_city_requested(spawn_district: String)
signal quit_requested

var _selected_district: String = "hub"

@onready var safe_margin: MarginContainer = $SafeMargin
@onready var menu_card: PanelContainer = $SafeMargin/LayoutSplit/LeftPane
@onready var play_btn: Button = $SafeMargin/LayoutSplit/LeftPane/Margin/VBox/Actions/PlayButton
@onready var district_option: OptionButton = $SafeMargin/LayoutSplit/LeftPane/Margin/VBox/DistrictRow/DistrictSelect
@onready var settings_btn: Button = $SafeMargin/LayoutSplit/LeftPane/Margin/VBox/Actions/SettingsButton
@onready var controls_btn: Button = $SafeMargin/LayoutSplit/LeftPane/Margin/VBox/Actions/ControlsButton
@onready var quit_btn: Button = $SafeMargin/LayoutSplit/LeftPane/Margin/VBox/Actions/QuitButton

@onready var info_title: Label = $SafeMargin/LayoutSplit/RightPane/Margin/VBox/InfoTitle
@onready var info_body: Label = $SafeMargin/LayoutSplit/RightPane/Margin/VBox/InfoBody

@onready var settings_panel: PanelContainer = $OverlayCenter/SettingsPanel
@onready var volume_slider: HSlider = $OverlayCenter/SettingsPanel/Margin/VBox/VolRow/VolSlider
@onready var volume_val: Label = $OverlayCenter/SettingsPanel/Margin/VBox/VolRow/VolValue
@onready var sens_slider: HSlider = $OverlayCenter/SettingsPanel/Margin/VBox/SensRow/SensSlider
@onready var sens_val: Label = $OverlayCenter/SettingsPanel/Margin/VBox/SensRow/SensValue
@onready var lighting_option: OptionButton = $OverlayCenter/SettingsPanel/Margin/VBox/LightRow/LightSelect
@onready var fullscreen_check: CheckButton = $OverlayCenter/SettingsPanel/Margin/VBox/FullscreenCheck
@onready var settings_close_btn: Button = $OverlayCenter/SettingsPanel/Margin/VBox/CloseBtn

@onready var controls_panel: PanelContainer = $OverlayCenter/ControlsPanel
@onready var controls_close_btn: Button = $OverlayCenter/ControlsPanel/Margin/VBox/CloseBtn
@onready var overlay_center: CenterContainer = $OverlayCenter

const DISTRICT_KEYS: Array[String] = ["hub", "downtown", "commercial", "industrial", "arena"]


func _ready() -> void:
	StreetSettings.load_and_apply()
	overlay_center.visible = false
	settings_panel.visible = false
	controls_panel.visible = false

	district_option.clear()
	district_option.add_item("Central Hub Plaza (Spawn Overview)")
	district_option.add_item("Downtown (Hero Street Race District)")
	district_option.add_item("Commercial District (Garage Zone)")
	district_option.add_item("Industrial Drift Sector (East Loop)")
	district_option.add_item("Underground Arena Entrance (Civic Park)")
	district_option.selected = 0
	district_option.item_selected.connect(_on_district_selected)

	play_btn.pressed.connect(func(): enter_city_requested.emit(_selected_district))
	settings_btn.pressed.connect(_open_settings)
	controls_btn.pressed.connect(_open_controls)
	quit_btn.pressed.connect(func(): quit_requested.emit())

	settings_close_btn.pressed.connect(_close_overlays)
	controls_close_btn.pressed.connect(_close_overlays)

	lighting_option.clear()
	lighting_option.add_item("Daylight")
	lighting_option.add_item("Golden Sunset")
	lighting_option.add_item("Night Underground")

	volume_slider.value_changed.connect(_on_volume_changed)
	sens_slider.value_changed.connect(_on_sens_changed)
	lighting_option.item_selected.connect(_on_lighting_changed)
	fullscreen_check.toggled.connect(_on_fullscreen_toggled)

	_sync_settings_widgets()
	_on_district_selected(0)
	play_btn.call_deferred("grab_focus")


func _unhandled_input(event: InputEvent) -> void:
	if overlay_center.visible and event.is_action_pressed("ui_cancel"):
		_close_overlays()
		get_viewport().set_input_as_handled()


func _on_district_selected(idx: int) -> void:
	_selected_district = DISTRICT_KEYS[clampi(idx, 0, DISTRICT_KEYS.size() - 1)]
	match _selected_district:
		"hub":
			info_title.text = "CENTRAL HUB // STREET NETWORK"
			info_body.text = "Open civic plaza hosting meetups, car access, and quick navigation across every competitive zone in the city."
		"downtown":
			info_title.text = "DOWNTOWN // HERO STREET RACING"
			info_body.text = "Dense commercial boulevards built for sprint starts, head-to-head challenges, and clean high-speed lines."
		"commercial":
			info_title.text = "COMMERCIAL // GARAGE & TUNING"
			info_body.text = "Future garage, handling upgrades, braking packages, and visual customization hub (Stage 2–4)."
		"industrial":
			info_title.text = "INDUSTRIAL // TECHNICAL DRIFT ZONE"
			info_body.text = "East market & wide turning arteries suited for handbrake weight transfer and multi-turn race lines."
		"arena":
			info_title.text = "UNDERGROUND ARENA // 1v1 COMBAT"
			info_body.text = "Controlled fighting zone entry for grounded melee spacing, stamina management, blocks, and counters (Stage 3)."


func _sync_settings_widgets() -> void:
	volume_slider.set_value_no_signal(StreetSettings.master_volume_db)
	volume_val.text = "%.0f dB" % StreetSettings.master_volume_db
	sens_slider.set_value_no_signal(StreetSettings.mouse_sens_scale)
	sens_val.text = "%.2fx" % StreetSettings.mouse_sens_scale
	lighting_option.selected = clampi(StreetSettings.lighting_preset, 0, 2)
	fullscreen_check.set_pressed_no_signal(StreetSettings.fullscreen_enabled)


func _on_volume_changed(val: float) -> void:
	StreetSettings.master_volume_db = val
	volume_val.text = "%.0f dB" % val
	StreetSettings.save_settings()


func _on_sens_changed(val: float) -> void:
	StreetSettings.mouse_sens_scale = val
	sens_val.text = "%.2fx" % val
	StreetSettings.save_settings()


func _on_lighting_changed(idx: int) -> void:
	StreetSettings.lighting_preset = clampi(idx, 0, 2)
	StreetSettings.save_settings()


func _on_fullscreen_toggled(enabled: bool) -> void:
	StreetSettings.fullscreen_enabled = enabled
	StreetSettings.save_settings()


func _open_settings() -> void:
	_sync_settings_widgets()
	overlay_center.visible = true
	controls_panel.visible = false
	settings_panel.visible = true
	settings_close_btn.call_deferred("grab_focus")


func _open_controls() -> void:
	overlay_center.visible = true
	settings_panel.visible = false
	controls_panel.visible = true
	controls_close_btn.call_deferred("grab_focus")


func _close_overlays() -> void:
	overlay_center.visible = false
	settings_panel.visible = false
	controls_panel.visible = false
	play_btn.call_deferred("grab_focus")
