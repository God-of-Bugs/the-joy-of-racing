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


## Supported virtual/external logical source identifiers.
const SOURCE_TOUCH := "touch"
const SOURCE_REMOTE_COMPANION := "remote_companion"
const DEFAULT_REMOTE_TIMEOUT_MS := 1500

## Integration contract defaults for future Android Touch Control HUD:
## - Uses continuous press/release events (`button_down` / `button_up`), not single taps.
## - Feeds `connect_virtual_source("touch")` and `set_virtual_input("touch", {...})`.
## - UI settings exposed for future Mobile HUD implementation:
##   button_scale (0.6..1.6), opacity (0.2..1.0), steer_sensitivity (0.5..2.0), layout_preset.
const DEFAULT_TOUCH_HUD_PROFILE := {
	"button_scale": 1.0,
	"opacity": 0.72,
	"steer_sensitivity": 1.0,
	"layout_preset": "split_arrows",
}

## Registered logical virtual/external sources keyed by String source_id.
## Holds validated state only; gameplay systems still gate all reads on pause,
## Garage/Map state, vehicle occupancy, RaceState.COMPLETED, and RaceManager control locks.
static var _virtual_sources: Dictionary = {}
static var _active_world_owner_id: int = 0


static func ensure_actions(horn_joy_button: int = JOY_BUTTON_Y) -> void:
	var key_bindings := {
		"move_forward": [KEY_W, KEY_UP],
		"move_back": [KEY_S, KEY_DOWN],
		"move_left": [KEY_A, KEY_LEFT],
		"move_right": [KEY_D, KEY_RIGHT],
		"sprint": [KEY_SHIFT],
		"handbrake": [KEY_SPACE],
		"interact": [KEY_E],
		"crouch": [KEY_CTRL, KEY_C],
		"vehicle_horn": [KEY_H],
		"toggle_map": [KEY_M],
		"cycle_lighting": [KEY_L],
		"cycle_beacon": [KEY_TAB],
	}
	for action in key_bindings:
		if not InputMap.has_action(action):
			InputMap.add_action(action)
		var keys: Array = key_bindings[action]
		for kc in keys:
			_ensure_key_event(action, kc as Key)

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


## Aggregates all connected virtual source axes into Vector4(accel, brake, steer_left, steer_right).
static func _collect_virtual_axes() -> Vector4:
	if _virtual_sources.is_empty():
		return Vector4.ZERO
	var v_accel: float = 0.0
	var v_brake: float = 0.0
	var v_left: float = 0.0
	var v_right: float = 0.0
	for sid in _virtual_sources:
		var src: Dictionary = _virtual_sources[sid]
		if not bool(src.get("connected", false)):
			continue
		var s_val: float = float(src.get("steer", 0.0))
		v_accel = maxf(v_accel, float(src.get("accel", 0.0)))
		v_brake = maxf(v_brake, float(src.get("brake", 0.0)))
		v_left = maxf(v_left, clampf(float(src.get("steer_left", 0.0)) + maxf(s_val, 0.0), 0.0, 1.0))
		v_right = maxf(v_right, clampf(float(src.get("steer_right", 0.0)) + maxf(-s_val, 0.0), 0.0, 1.0))
	return Vector4(v_accel, v_brake, v_left, v_right)


## Logical vehicle throttle in [-1.0, 1.0] (+1.0 forward, -1.0 brake/reverse).
## Combines keyboard (WASD + Arrows), gamepad triggers, and connected virtual sources
## without doubling equivalent held inputs and with predictable opposite-direction cancellation.
static func get_vehicle_throttle() -> float:
	var virt: Vector4 = _collect_virtual_axes()
	var total_fwd: float = clampf(maxf(Input.get_action_strength("move_forward"), virt.x), 0.0, 1.0)
	var total_back: float = clampf(maxf(Input.get_action_strength("move_back"), virt.y), 0.0, 1.0)
	return clampf(total_fwd - total_back, -1.0, 1.0)


## Logical vehicle steering in [-1.0, 1.0] (+1.0 Steer Left, -1.0 Steer Right).
## Matches StreetVehicle's steering sign convention across WASD, Arrow keys, gamepad, and virtual sources.
static func get_vehicle_steer() -> float:
	var virt: Vector4 = _collect_virtual_axes()
	var total_left: float = clampf(maxf(Input.get_action_strength("move_left"), virt.z), 0.0, 1.0)
	var total_right: float = clampf(maxf(Input.get_action_strength("move_right"), virt.w), 0.0, 1.0)
	return clampf(total_left - total_right, -1.0, 1.0)


## Logical normalized on-foot movement vector (x: -1 left .. +1 right, y: -1 forward .. +1 back).
static func get_move_vector() -> Vector2:
	var input_dir: Vector2 = Input.get_vector("move_left", "move_right", "move_forward", "move_back")
	if absf(input_dir.y) < 0.05 and not Input.get_connected_joypads().is_empty():
		var best_stick_y: float = 0.0
		for dev in Input.get_connected_joypads():
			var stick_y: float = Input.get_joy_axis(int(dev), JOY_AXIS_LEFT_Y)
			if absf(stick_y) > absf(best_stick_y):
				best_stick_y = stick_y
		if absf(best_stick_y) > STICK_DEADZONE:
			input_dir.y = clampf(best_stick_y, -1.0, 1.0)
			if input_dir.length() > 1.0:
				input_dir = input_dir.normalized()

	var virt: Vector4 = _collect_virtual_axes()
	if virt == Vector4.ZERO:
		return input_dir

	var pos_x: float = maxf(maxf(input_dir.x, 0.0), virt.w)
	var neg_x: float = maxf(maxf(-input_dir.x, 0.0), virt.z)
	var pos_y: float = maxf(maxf(input_dir.y, 0.0), virt.y)
	var neg_y: float = maxf(maxf(-input_dir.y, 0.0), virt.x)
	var merged := Vector2(pos_x - neg_x, pos_y - neg_y)
	if merged.length() > 1.0:
		merged = merged.normalized()
	return merged


static func is_handbrake_pressed() -> bool:
	return Input.is_action_pressed("handbrake") or _has_virtual_flag("handbrake")


static func is_horn_pressed() -> bool:
	return Input.is_action_pressed("vehicle_horn") or _has_virtual_flag("horn")


static func is_sprint_pressed() -> bool:
	return Input.is_action_pressed("sprint") or _has_virtual_flag("sprint")


static func _has_virtual_flag(flag_key: String) -> bool:
	for sid in _virtual_sources:
		var src: Dictionary = _virtual_sources[sid]
		if bool(src.get("connected", false)) and bool(src.get(flag_key, false)):
			return true
	return false


static func _validate_finite_number(value: Variant) -> String:
	if not (value is int or value is float):
		return "invalid_axis_type"
	var f: float = float(value)
	if is_nan(f) or is_inf(f):
		return "non_finite_axis"
	return ""


static func _sanitize_unit(value: Variant, allow_negative: bool = false) -> float:
	if not _validate_finite_number(value).is_empty():
		return 0.0
	return clampf(float(value), -1.0 if allow_negative else 0.0, 1.0)


static func _zero_source_controls(src: Dictionary) -> void:
	src["accel"] = 0.0
	src["brake"] = 0.0
	src["steer"] = 0.0
	src["steer_left"] = 0.0
	src["steer_right"] = 0.0
	src["handbrake"] = false
	src["horn"] = false
	src["sprint"] = false


static func claim_virtual_lifecycle_owner(owner_id: int) -> void:
	_active_world_owner_id = owner_id


static func clear_virtual_sources_if_owner(owner_id: int) -> bool:
	if owner_id == 0 or _active_world_owner_id != owner_id:
		return false
	_virtual_sources.clear()
	_active_world_owner_id = 0
	return true


static func connect_virtual_source(source_id: String, display_name: String = "", timeout_ms: int = 0) -> bool:
	var sid := source_id.strip_edges()
	if sid.is_empty():
		return false
	var entry: Dictionary = {
		"source_id": sid,
		"display_name": display_name if not display_name.strip_edges().is_empty() else sid,
		"connected": true,
		"timeout_ms": maxi(0, timeout_ms),
		"last_update_ms": int(Time.get_ticks_msec()),
		"last_seq": -1,
		"disconnect_reason": "",
	}
	_zero_source_controls(entry)
	_virtual_sources[sid] = entry
	return true


static func set_virtual_input(source_id: String, payload: Dictionary, now_ms: int = -1) -> bool:
	var sid := source_id.strip_edges()
	if sid.is_empty() or not _virtual_sources.has(sid):
		return false
	var entry: Dictionary = _virtual_sources[sid]
	if not bool(entry.get("connected", false)):
		return false

	# Validate sequence ordering atomically before mutating any control fields.
	var tracked_seq: int = int(entry.get("last_seq", -1))
	var has_seq: bool = payload.has("seq")
	var next_seq: int = tracked_seq
	if has_seq:
		var seq_raw: Variant = payload.get("seq")
		if not (seq_raw is int) or int(seq_raw) < 0:
			return false
		next_seq = int(seq_raw)
		if tracked_seq >= 0 and next_seq <= tracked_seq:
			return false
	elif tracked_seq >= 0:
		return false

	# Validate optional numeric and strict boolean fields atomically.
	if payload.has("accel") and not _validate_finite_number(payload.get("accel")).is_empty():
		return false
	if payload.has("brake") and not _validate_finite_number(payload.get("brake")).is_empty():
		return false
	if payload.has("steer") and not _validate_finite_number(payload.get("steer")).is_empty():
		return false
	if payload.has("steer_left") and not _validate_finite_number(payload.get("steer_left")).is_empty():
		return false
	if payload.has("steer_right") and not _validate_finite_number(payload.get("steer_right")).is_empty():
		return false
	if payload.has("handbrake") and not (payload.get("handbrake") is bool):
		return false
	if payload.has("horn") and not (payload.get("horn") is bool):
		return false
	if payload.has("sprint") and not (payload.get("sprint") is bool):
		return false

	if payload.has("accel"):
		entry["accel"] = clampf(float(payload.get("accel", 0.0)), 0.0, 1.0)
	if payload.has("brake"):
		entry["brake"] = clampf(float(payload.get("brake", 0.0)), 0.0, 1.0)
	if payload.has("steer"):
		entry["steer"] = clampf(float(payload.get("steer", 0.0)), -1.0, 1.0)
	if payload.has("steer_left"):
		entry["steer_left"] = clampf(float(payload.get("steer_left", 0.0)), 0.0, 1.0)
	if payload.has("steer_right"):
		entry["steer_right"] = clampf(float(payload.get("steer_right", 0.0)), 0.0, 1.0)
	if payload.has("handbrake"):
		entry["handbrake"] = bool(payload.get("handbrake", false))
	if payload.has("horn"):
		entry["horn"] = bool(payload.get("horn", false))
	if payload.has("sprint"):
		entry["sprint"] = bool(payload.get("sprint", false))

	if has_seq:
		entry["last_seq"] = next_seq
	entry["last_update_ms"] = now_ms if now_ms >= 0 else int(Time.get_ticks_msec())
	_virtual_sources[sid] = entry
	return true


static func disconnect_virtual_source(source_id: String, reason: String = "disconnected") -> void:
	var sid := source_id.strip_edges()
	if sid.is_empty() or not _virtual_sources.has(sid):
		return
	var entry: Dictionary = _virtual_sources[sid]
	entry["connected"] = false
	entry["disconnect_reason"] = reason
	_zero_source_controls(entry)
	_virtual_sources[sid] = entry


static func release_virtual_source_controls(source_id: String) -> void:
	var sid := source_id.strip_edges()
	if sid.is_empty() or not _virtual_sources.has(sid):
		return
	var entry: Dictionary = _virtual_sources[sid]
	_zero_source_controls(entry)
	_virtual_sources[sid] = entry


static func release_all_virtual_controls() -> void:
	for sid in _virtual_sources:
		var entry: Dictionary = _virtual_sources[sid]
		_zero_source_controls(entry)


static func prune_stale_virtual_sources(now_ms: int = -1) -> int:
	if _virtual_sources.is_empty():
		return 0
	var tick_ms: int = now_ms if now_ms >= 0 else -1
	var timed_out := 0
	for sid in _virtual_sources:
		var entry: Dictionary = _virtual_sources[sid]
		if not bool(entry.get("connected", false)):
			continue
		var timeout_ms: int = int(entry.get("timeout_ms", 0))
		if timeout_ms <= 0:
			continue
		if tick_ms < 0:
			tick_ms = int(Time.get_ticks_msec())
		var age_ms: int = tick_ms - int(entry.get("last_update_ms", tick_ms))
		if age_ms > timeout_ms:
			entry["connected"] = false
			entry["disconnect_reason"] = "heartbeat_timeout"
			_zero_source_controls(entry)
			timed_out += 1
	return timed_out


static func get_virtual_source_status(source_id: String) -> Dictionary:
	var sid := source_id.strip_edges()
	if not _virtual_sources.has(sid):
		return {"source_id": sid, "connected": false, "registered": false}
	var copy: Dictionary = (_virtual_sources[sid] as Dictionary).duplicate(true)
	copy["registered"] = true
	return copy


static func clear_all_virtual_sources() -> void:
	_virtual_sources.clear()
	_active_world_owner_id = 0


## Helper for future Android Touchscreen HUD profile defaults & steering scaling.
static func get_default_touch_hud_profile() -> Dictionary:
	return DEFAULT_TOUCH_HUD_PROFILE.duplicate(true)


static func apply_touch_steering_curve(raw_steer: float, sensitivity: float = 1.0) -> float:
	var clean_raw: float = _sanitize_unit(raw_steer, true)
	var clean_sens: float = 1.0 if (is_nan(sensitivity) or is_inf(sensitivity)) else clampf(sensitivity, 0.5, 2.0)
	return clampf(clean_raw * clean_sens, -1.0, 1.0)


## Validation gate for future Wi-Fi/LAN Smartphone Companion telemetry packets.
## Accepts only well-formed dictionaries, enforces strict bool buttons and optional monotonic `seq`,
## clamps all driving axes to safe ranges, and rejects stale or malformed payloads.
static func validate_remote_packet(packet: Variant, last_seq: int = -1) -> Dictionary:
	if not (packet is Dictionary):
		return {"valid": false, "reason": "non_dictionary_payload", "sanitized": {}}
	var dict := packet as Dictionary

	if dict.has("seq"):
		var seq_raw: Variant = dict.get("seq")
		if not (seq_raw is int) or int(seq_raw) < 0:
			return {"valid": false, "reason": "invalid_sequence", "sanitized": {}}
		if last_seq >= 0 and int(seq_raw) <= last_seq:
			return {"valid": false, "reason": "stale_sequence", "sanitized": {}}
	elif last_seq >= 0:
		return {"valid": false, "reason": "missing_sequence", "sanitized": {}}

	var accel_raw: Variant = dict.get("accel", 0.0)
	var accel_err: String = _validate_finite_number(accel_raw)
	if not accel_err.is_empty():
		return {"valid": false, "reason": accel_err, "sanitized": {}}
	var brake_raw: Variant = dict.get("brake", 0.0)
	var brake_err: String = _validate_finite_number(brake_raw)
	if not brake_err.is_empty():
		return {"valid": false, "reason": brake_err, "sanitized": {}}
	var steer_raw: Variant = dict.get("steer", 0.0)
	var steer_err: String = _validate_finite_number(steer_raw)
	if not steer_err.is_empty():
		return {"valid": false, "reason": steer_err, "sanitized": {}}

	if dict.has("handbrake") and not (dict.get("handbrake") is bool):
		return {"valid": false, "reason": "invalid_button_type", "sanitized": {}}
	if dict.has("horn") and not (dict.get("horn") is bool):
		return {"valid": false, "reason": "invalid_button_type", "sanitized": {}}
	if dict.has("sprint") and not (dict.get("sprint") is bool):
		return {"valid": false, "reason": "invalid_button_type", "sanitized": {}}

	var sanitized := {
		"accel": clampf(float(accel_raw), 0.0, 1.0),
		"brake": clampf(float(brake_raw), 0.0, 1.0),
		"steer": clampf(float(steer_raw), -1.0, 1.0),
		"handbrake": bool(dict.get("handbrake", false)),
		"horn": bool(dict.get("horn", false)),
	}
	if dict.has("sprint"):
		sanitized["sprint"] = bool(dict.get("sprint", false))
	if dict.has("seq"):
		sanitized["seq"] = int(dict.get("seq"))
	return {"valid": true, "reason": "", "sanitized": sanitized}


static func process_remote_packet(source_id: String, packet: Variant, now_ms: int = -1) -> Dictionary:
	var sid := source_id.strip_edges()
	if sid.is_empty() or not _virtual_sources.has(sid):
		return {"valid": false, "reason": "source_disconnected", "sanitized": {}}
	var entry: Dictionary = _virtual_sources[sid]
	if not bool(entry.get("connected", false)):
		return {"valid": false, "reason": "source_disconnected", "sanitized": {}}
	var res: Dictionary = validate_remote_packet(packet, int(entry.get("last_seq", -1)))
	if not bool(res.get("valid", false)):
		return res
	if not set_virtual_input(sid, res["sanitized"] as Dictionary, now_ms):
		return {"valid": false, "reason": "apply_failed", "sanitized": {}}
	return res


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
