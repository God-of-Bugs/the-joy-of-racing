## THE JOY OF RACING Pause Menu — Session pause, fast district travel, settings, and Main Menu return.
class_name StreetPauseMenu
extends CanvasLayer

const StreetSettings := preload("res://game/core/street_settings.gd")
const StreetInput := preload("res://game/core/street_input.gd")
const StreetCityLayout := preload("res://game/world/street_city_layout.gd")

signal warp_requested(district_id: String)
signal restart_race_requested
signal pause_toggled(is_paused: bool)
signal return_to_menu_requested
signal quit_requested

var is_open: bool = false
var _prev_mouse_mode: Input.MouseMode = Input.MOUSE_MODE_CAPTURED
var _suspended_layers: Array[CanvasLayer] = []

@onready var main_card: PanelContainer = $Backdrop/SafeMargin/CenterBox/MainCard
@onready var resume_btn: Button = $Backdrop/SafeMargin/CenterBox/MainCard/Margin/VBox/ResumeBtn
@onready var restart_race_btn: Button = $Backdrop/SafeMargin/CenterBox/MainCard/Margin/VBox/RestartRaceBtn
@onready var warp_option: OptionButton = $Backdrop/SafeMargin/CenterBox/MainCard/Margin/VBox/WarpRow/WarpSelect
@onready var warp_btn: Button = $Backdrop/SafeMargin/CenterBox/MainCard/Margin/VBox/WarpRow/WarpGoBtn
@onready var sens_slider: HSlider = $Backdrop/SafeMargin/CenterBox/MainCard/Margin/VBox/SensRow/SensSlider
@onready var sens_val: Label = $Backdrop/SafeMargin/CenterBox/MainCard/Margin/VBox/SensRow/SensVal
@onready var vol_slider: HSlider = $Backdrop/SafeMargin/CenterBox/MainCard/Margin/VBox/VolRow/VolSlider
@onready var vol_val: Label = $Backdrop/SafeMargin/CenterBox/MainCard/Margin/VBox/VolRow/VolVal
@onready var vsync_option: OptionButton = $Backdrop/SafeMargin/CenterBox/MainCard/Margin/VBox/VsyncRow/VsyncSelect
@onready var horn_option: OptionButton = $Backdrop/SafeMargin/CenterBox/MainCard/Margin/VBox/HornRow/HornSelect
@onready var menu_btn: Button = $Backdrop/SafeMargin/CenterBox/MainCard/Margin/VBox/MenuBtn
@onready var quit_btn: Button = $Backdrop/SafeMargin/CenterBox/MainCard/Margin/VBox/QuitBtn

const WARP_KEYS: Array[String] = ["hub", "downtown", "commercial", "industrial", "arena"]


func _ready() -> void:
	layer = 40
	process_mode = Node.PROCESS_MODE_ALWAYS
	visible = false

	warp_option.clear()
	for d_key in WARP_KEYS:
		var d_info: Dictionary = StreetCityLayout.DISTRICTS.get(d_key, {})
		warp_option.add_item(String(d_info.get("name", d_key)))

	resume_btn.pressed.connect(close_pause)
	if restart_race_btn:
		restart_race_btn.pressed.connect(_on_restart_race_pressed)
	warp_btn.pressed.connect(_on_warp_pressed)
	menu_btn.pressed.connect(_on_menu_pressed)
	quit_btn.pressed.connect(func(): quit_requested.emit())
	sens_slider.value_changed.connect(_on_sens_changed)
	vol_slider.value_changed.connect(_on_vol_changed)
	vsync_option.clear()
	vsync_option.add_item("Off")
	vsync_option.add_item("On")
	vsync_option.item_selected.connect(_on_vsync_changed)
	if horn_option:
		horn_option.clear()
		for opt in StreetInput.HORN_BUTTON_OPTIONS:
			horn_option.add_item(String(opt["label"]))
		horn_option.item_selected.connect(_on_horn_changed)
	_apply_platform_ui_guards()


func _apply_platform_ui_guards() -> void:
	var is_web := StreetSettings.is_web_platform()
	if quit_btn:
		quit_btn.visible = not is_web
	if vsync_option and vsync_option.get_parent() is Control:
		(vsync_option.get_parent() as Control).visible = not is_web


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel"):
		if get_parent():
			var wmap := get_parent().get_node_or_null("WorldMapOverlay")
			if wmap and "is_open" in wmap and wmap.is_open:
				return
		if is_open:
			close_pause()
		else:
			open_pause()
		get_viewport().set_input_as_handled()


static func _apply_deferred_focus(ctrl: Control) -> void:
	if is_instance_valid(ctrl) and ctrl.is_inside_tree() and ctrl.is_visible_in_tree():
		ctrl.grab_focus()


func open_pause() -> void:
	if is_open:
		return
	StreetInput.release_all_virtual_controls()
	is_open = true
	_prev_mouse_mode = Input.mouse_mode
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	get_tree().paused = true
	_suspend_hud_layers()
	visible = true
	_sync_controls()
	pause_toggled.emit(true)
	_apply_deferred_focus.bind(resume_btn).call_deferred()


func close_pause() -> void:
	if not is_open:
		return
	is_open = false
	visible = false
	_restore_hud_layers()
	get_tree().paused = false
	if DisplayServer.get_name() != "headless":
		Input.mouse_mode = _prev_mouse_mode
	pause_toggled.emit(false)


func _suspend_hud_layers() -> void:
	_suspended_layers.clear()
	if get_parent():
		for c in get_parent().get_children():
			if c != self and c is CanvasLayer and (c as CanvasLayer).visible:
				(c as CanvasLayer).visible = false
				_suspended_layers.append(c as CanvasLayer)
	var player := get_tree().get_first_node_in_group("player")
	if player:
		var p_hud := player.get_node_or_null("CanvasLayer") as CanvasLayer
		if p_hud and p_hud.visible:
			p_hud.visible = false
			_suspended_layers.append(p_hud)


func _restore_hud_layers() -> void:
	for layer_node in _suspended_layers:
		if layer_node and is_instance_valid(layer_node):
			layer_node.visible = true
	_suspended_layers.clear()


func _sync_controls() -> void:
	sens_slider.set_value_no_signal(StreetSettings.mouse_sens_scale)
	sens_val.text = "%.2fx" % StreetSettings.mouse_sens_scale
	vol_slider.set_value_no_signal(StreetSettings.master_volume_db)
	vol_val.text = "%.0f dB" % StreetSettings.master_volume_db
	vsync_option.selected = 1 if StreetSettings.vsync_enabled else 0
	if horn_option:
		var horn_idx := 0
		for i in range(StreetInput.HORN_BUTTON_OPTIONS.size()):
			if int(StreetInput.HORN_BUTTON_OPTIONS[i]["button"]) == StreetSettings.horn_joy_button:
				horn_idx = i
				break
		horn_option.selected = horn_idx


func _on_sens_changed(val: float) -> void:
	StreetSettings.mouse_sens_scale = val
	sens_val.text = "%.2fx" % val
	StreetSettings.save_settings()


func _on_vol_changed(val: float) -> void:
	StreetSettings.master_volume_db = val
	vol_val.text = "%.0f dB" % val
	StreetSettings.save_settings()


func _on_vsync_changed(idx: int) -> void:
	StreetSettings.vsync_enabled = (idx == 1)
	StreetSettings.save_settings()


func _on_horn_changed(idx: int) -> void:
	var cidx := clampi(idx, 0, StreetInput.HORN_BUTTON_OPTIONS.size() - 1)
	StreetSettings.horn_joy_button = int(StreetInput.HORN_BUTTON_OPTIONS[cidx]["button"])
	StreetInput.set_horn_joy_button(StreetSettings.horn_joy_button)
	StreetSettings.save_settings()


func set_race_active(active: bool) -> void:
	if restart_race_btn:
		restart_race_btn.visible = active
	if resume_btn:
		resume_btn.text = "RESUME RACE [ESC]" if active else "RESUME FREE ROAM [ESC]"


func _on_restart_race_pressed() -> void:
	close_pause()
	restart_race_requested.emit()


func _on_warp_pressed() -> void:
	var idx := clampi(warp_option.selected, 0, WARP_KEYS.size() - 1)
	close_pause()
	warp_requested.emit(WARP_KEYS[idx])


func _on_menu_pressed() -> void:
	is_open = false
	visible = false
	_restore_hud_layers()
	get_tree().paused = false
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	return_to_menu_requested.emit()
