## Main Menu UI — Entry Point for THE JOY OF RACING (Street Racing + Grounded Combat).
extends Control

const StreetSettings := preload("res://game/core/street_settings.gd")
const StreetCityLayout := preload("res://game/world/street_city_layout.gd")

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
@onready var vsync_option: OptionButton = $OverlayCenter/SettingsPanel/Margin/VBox/VsyncRow/VsyncSelect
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
	for d_key in StreetCityLayout.BEACON_ORDER:
		var d_info: Dictionary = StreetCityLayout.DISTRICTS.get(d_key, {})
		var d_name := String(d_info.get("name", d_key))
		var d_role := String(d_info.get("role", ""))
		district_option.add_item("%s (%s)" % [d_name, d_role] if not d_role.is_empty() else d_name)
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

	vsync_option.clear()
	vsync_option.add_item("Off")
	vsync_option.add_item("On")

	volume_slider.value_changed.connect(_on_volume_changed)
	sens_slider.value_changed.connect(_on_sens_changed)
	lighting_option.item_selected.connect(_on_lighting_changed)
	fullscreen_check.toggled.connect(_on_fullscreen_toggled)
	vsync_option.item_selected.connect(_on_vsync_changed)

	_sync_settings_widgets()
	_on_district_selected(0)
	_queue_focus_safe(play_btn)


func _unhandled_input(event: InputEvent) -> void:
	if overlay_center.visible and event.is_action_pressed("ui_cancel"):
		_close_overlays()
		get_viewport().set_input_as_handled()


func _on_district_selected(idx: int) -> void:
	_selected_district = DISTRICT_KEYS[clampi(idx, 0, DISTRICT_KEYS.size() - 1)]
	var d_info: Dictionary = StreetCityLayout.DISTRICTS.get(_selected_district, {})
	var d_name := String(d_info.get("name", _selected_district))
	var d_role := String(d_info.get("role", "Metropolitan District"))
	info_title.text = "%s // %s" % [String(d_info.get("beacon_label", _selected_district.to_upper())), d_role.to_upper()]
	info_body.text = "%s\n%s" % [d_name, String(d_info.get("summary", ""))]


func _sync_settings_widgets() -> void:
	volume_slider.set_value_no_signal(StreetSettings.master_volume_db)
	volume_val.text = "%.0f dB" % StreetSettings.master_volume_db
	sens_slider.set_value_no_signal(StreetSettings.mouse_sens_scale)
	sens_val.text = "%.2fx" % StreetSettings.mouse_sens_scale
	lighting_option.selected = clampi(StreetSettings.lighting_preset, 0, 2)
	fullscreen_check.set_pressed_no_signal(StreetSettings.fullscreen_enabled)
	vsync_option.selected = 1 if StreetSettings.vsync_enabled else 0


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


func _on_vsync_changed(idx: int) -> void:
	StreetSettings.vsync_enabled = (idx == 1)
	StreetSettings.save_settings()


static func _apply_deferred_focus(ctrl: Control) -> void:
	if is_instance_valid(ctrl) and ctrl.is_inside_tree() and ctrl.is_visible_in_tree():
		ctrl.grab_focus()


func _queue_focus_safe(ctrl: Control) -> void:
	_apply_deferred_focus.bind(ctrl).call_deferred()


func _open_settings() -> void:
	_sync_settings_widgets()
	overlay_center.visible = true
	controls_panel.visible = false
	settings_panel.visible = true
	_queue_focus_safe(settings_close_btn)


func _open_controls() -> void:
	overlay_center.visible = true
	settings_panel.visible = false
	controls_panel.visible = true
	_queue_focus_safe(controls_close_btn)


func _close_overlays() -> void:
	overlay_center.visible = false
	settings_panel.visible = false
	controls_panel.visible = false
	_queue_focus_safe(play_btn)
