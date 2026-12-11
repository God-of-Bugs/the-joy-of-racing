## VehicleHUD — Minimal Neo-Indian Noir Speedometer & Status Overlay
## Displays horizontal speed (km/h), drive/reverse state (D/R), handbrake state, and exit readiness.
class_name VehicleHUD
extends CanvasLayer

const COL_DRIVE := Color(0.38, 0.86, 0.98, 1.0)
const COL_DRIVE_BG := Color(0.08, 0.19, 0.25, 0.85)
const COL_DRIVE_BORDER := Color(0.34, 0.78, 0.92, 0.82)

const COL_REVERSE := Color(0.96, 0.72, 0.28, 1.0)
const COL_REVERSE_BG := Color(0.25, 0.17, 0.06, 0.88)
const COL_REVERSE_BORDER := Color(0.95, 0.70, 0.28, 0.85)

const COL_HB_OFF_TEXT := Color(0.45, 0.52, 0.60, 0.55)
const COL_HB_OFF_BG := Color(0.07, 0.09, 0.12, 0.55)
const COL_HB_OFF_BORDER := Color(0.22, 0.28, 0.35, 0.45)

const COL_HB_ON_TEXT := Color(0.98, 0.72, 0.24, 1.0)
const COL_HB_ON_BG := Color(0.28, 0.16, 0.05, 0.92)
const COL_HB_ON_BORDER := Color(0.96, 0.66, 0.22, 0.90)

@onready var speed_value_label: Label = $Container/Margin/VBox/TelemetryRow/SpeedGroup/SpeedValue
@onready var unit_label: Label = $Container/Margin/VBox/TelemetryRow/SpeedGroup/UnitLabel
@onready var gear_badge: PanelContainer = $Container/Margin/VBox/TelemetryRow/StateStack/GearBadge
@onready var gear_label: Label = $Container/Margin/VBox/TelemetryRow/StateStack/GearBadge/GearLabel
@onready var handbrake_badge: PanelContainer = $Container/Margin/VBox/TelemetryRow/StateStack/HandbrakeBadge
@onready var handbrake_label: Label = $Container/Margin/VBox/TelemetryRow/StateStack/HandbrakeBadge/HandbrakeLabel
@onready var exit_hint_label: Label = $Container/Margin/VBox/ExitHintLabel

var _speed_kmh: int = 0
var _direction_code: String = "D"
var _handbrake_active: bool = false
var _gear_style: StyleBoxFlat = null
var _hb_style: StyleBoxFlat = null
var _last_speed_kmh: int = -1
var _last_direction_code: String = ""
var _last_handbrake_active: int = -1
var _last_can_exit: int = -1


func _ready() -> void:
	visible = false
	if gear_badge:
		var s := gear_badge.get_theme_stylebox("panel")
		if s is StyleBoxFlat:
			_gear_style = s.duplicate() as StyleBoxFlat
			gear_badge.add_theme_stylebox_override("panel", _gear_style)
	if handbrake_badge:
		var s := handbrake_badge.get_theme_stylebox("panel")
		if s is StyleBoxFlat:
			_hb_style = s.duplicate() as StyleBoxFlat
			handbrake_badge.add_theme_stylebox_override("panel", _hb_style)
	_apply_visual_state(true)


func set_active(active: bool) -> void:
	visible = active
	if not active:
		_speed_kmh = 0
		_direction_code = "D"
		_handbrake_active = false
		_apply_visual_state(true)


func update_telemetry(horizontal_velocity: Vector3, is_reverse: bool, handbrake_active: bool, can_exit: bool) -> void:
	var speed_mps := horizontal_velocity.length()
	if horizontal_velocity.length_squared() < 0.01:
		speed_mps = 0.0
	_speed_kmh = int(roundf(speed_mps * 3.6))
	_direction_code = "R" if is_reverse else "D"
	_handbrake_active = handbrake_active
	_apply_visual_state(can_exit)


func _apply_visual_state(can_exit: bool) -> void:
	if speed_value_label and _speed_kmh != _last_speed_kmh:
		_last_speed_kmh = _speed_kmh
		speed_value_label.text = str(_speed_kmh)

	if _direction_code != _last_direction_code:
		_last_direction_code = _direction_code
		if gear_label:
			gear_label.text = _direction_code
			gear_label.add_theme_color_override("font_color", COL_REVERSE if _direction_code == "R" else COL_DRIVE)
		if _gear_style:
			_gear_style.bg_color = COL_REVERSE_BG if _direction_code == "R" else COL_DRIVE_BG
			_gear_style.border_color = COL_REVERSE_BORDER if _direction_code == "R" else COL_DRIVE_BORDER

	var hb_int := 1 if _handbrake_active else 0
	if hb_int != _last_handbrake_active:
		_last_handbrake_active = hb_int
		if handbrake_label:
			handbrake_label.text = "HANDBRAKE"
			handbrake_label.add_theme_color_override("font_color", COL_HB_ON_TEXT if _handbrake_active else COL_HB_OFF_TEXT)
		if _hb_style:
			_hb_style.bg_color = COL_HB_ON_BG if _handbrake_active else COL_HB_OFF_BG
			_hb_style.border_color = COL_HB_ON_BORDER if _handbrake_active else COL_HB_OFF_BORDER

	var exit_int := 1 if can_exit else 0
	if exit_int != _last_can_exit:
		_last_can_exit = exit_int
		if exit_hint_label:
			if can_exit:
				exit_hint_label.text = "[E] Exit Vehicle"
				exit_hint_label.add_theme_color_override("font_color", Color(0.76, 0.84, 0.90, 0.88))
			else:
				exit_hint_label.text = "[SPACE] Brake to Exit"
				exit_hint_label.add_theme_color_override("font_color", Color(0.58, 0.66, 0.74, 0.72))


func get_speed_kmh() -> int:
	return _speed_kmh


func get_direction_code() -> String:
	return _direction_code


func is_handbrake_active() -> bool:
	return _handbrake_active
