## Centralized Keyboard + Gamepad InputMap setup for THE JOY OF RACING.
## Supports standard Godot-recognized USB and Bluetooth controllers (including Android).
class_name StreetInput
extends RefCounted

const STICK_DEADZONE := 0.18
const TRIGGER_DEADZONE := 0.08

const HORN_BUTTON_OPTIONS: Array[Dictionary] = [
	{"label": "Y / Triangle", "button": JOY_BUTTON_Y},
	{"label": "X / Square", "button": JOY_BUTTON_X},
	{"label": "RB / R1", "button": JOY_BUTTON_RIGHT_SHOULDER},
	{"label": "LB / L1", "button": JOY_BUTTON_LEFT_SHOULDER},
	{"label": "L3 (Left Stick)", "button": JOY_BUTTON_LEFT_STICK},
]


static func ensure_actions(horn_joy_button: int = JOY_BUTTON_Y) -> void:
	var key_bindings := {
		"move_forward": KEY_W,
		"move_back": KEY_S,
		"move_left": KEY_A,
		"move_right": KEY_D,
		"sprint": KEY_SHIFT,
		"handbrake": KEY_SPACE,
		"interact": KEY_E,
		"crouch": KEY_CTRL,
		"vehicle_horn": KEY_H,
		"toggle_map": KEY_M,
		"cycle_lighting": KEY_L,
		"cycle_beacon": KEY_TAB,
	}
	for action in key_bindings:
		if not InputMap.has_action(action):
			InputMap.add_action(action)
		_ensure_key_event(action, key_bindings[action])

	_ensure_key_event("crouch", KEY_C)

	# Gamepad analog axes (Left Stick X for steering, Right/Left Triggers for accel/brake)
	_ensure_joy_axis("move_left", JOY_AXIS_LEFT_X, -1.0, STICK_DEADZONE)
	_ensure_joy_axis("move_right", JOY_AXIS_LEFT_X, 1.0, STICK_DEADZONE)
	_ensure_joy_axis("move_forward", JOY_AXIS_TRIGGER_RIGHT, 1.0, TRIGGER_DEADZONE)
	_ensure_joy_axis("move_back", JOY_AXIS_TRIGGER_LEFT, 1.0, TRIGGER_DEADZONE)

	# Gamepad buttons (A/Cross = Handbrake, B/Circle = Exit/Interact, Back/View = World Map, Start = Pause)
	_ensure_joy_button("handbrake", JOY_BUTTON_A)
	_ensure_joy_button("interact", JOY_BUTTON_B)
	_ensure_joy_button("sprint", JOY_BUTTON_LEFT_STICK)
	_ensure_joy_button("toggle_map", JOY_BUTTON_BACK)
	if InputMap.has_action("ui_cancel"):
		_ensure_joy_button("ui_cancel", JOY_BUTTON_START)

	set_horn_joy_button(horn_joy_button)


static func set_horn_joy_button(joy_btn: int) -> void:
	if not InputMap.has_action("vehicle_horn"):
		InputMap.add_action("vehicle_horn")
	_ensure_key_event("vehicle_horn", KEY_H)
	# Remove any previous joypad button events on vehicle_horn before adding the configured one
	for ev in InputMap.action_get_events("vehicle_horn"):
		if ev is InputEventJoypadButton:
			InputMap.action_erase_event("vehicle_horn", ev)
	_ensure_joy_button("vehicle_horn", joy_btn as JoyButton)


static func get_horn_button_label(joy_btn: int) -> String:
	for opt in HORN_BUTTON_OPTIONS:
		if int(opt["button"]) == joy_btn:
			return String(opt["label"])
	return "Y / Triangle"


static func _ensure_key_event(action: String, keycode: Key) -> void:
	for ev in InputMap.action_get_events(action):
		if ev is InputEventKey and ev.physical_keycode == keycode:
			return
	var kev := InputEventKey.new()
	kev.physical_keycode = keycode
	InputMap.action_add_event(action, kev)


static func _ensure_joy_axis(action: String, axis: JoyAxis, axis_val: float, deadzone: float) -> void:
	InputMap.action_set_deadzone(action, deadzone)
	for ev in InputMap.action_get_events(action):
		if ev is InputEventJoypadMotion and ev.axis == axis and signf(ev.axis_value) == signf(axis_val):
			return
	var jev := InputEventJoypadMotion.new()
	jev.axis = axis
	jev.axis_value = axis_val
	InputMap.action_add_event(action, jev)


static func _ensure_joy_button(action: String, btn: JoyButton) -> void:
	for ev in InputMap.action_get_events(action):
		if ev is InputEventJoypadButton and ev.button_index == btn:
			return
	var bev := InputEventJoypadButton.new()
	bev.button_index = btn
	InputMap.action_add_event(action, bev)
