## Automated unit & integration tests for H4-INPUT (Arrow Keys + Cross-Platform Input Foundation).
extends RefCounted

const StreetInputScript := preload("res://game/core/street_input.gd")
const PlayerProfileScript := preload("res://game/core/player_profile.gd")
const VehicleCatalogScript := preload("res://game/vehicles/vehicle_catalog.gd")
const RaceManagerScript := preload("res://game/race/race_manager.gd")
const STREET_CITY_SCENE := preload("res://game/world/street_city.tscn")
const MAIN_SCENE := preload("res://game/core/main.tscn")

const TEST_PROFILE_PATH := "user://test_h4_input_player_profile.cfg"

var _passed: int = 0
var _failed: int = 0
var _errors: Array[String] = []
var _held_keys: Array[Key] = []


func run(root: Node) -> Dictionary:
	_passed = 0
	_failed = 0
	_errors.clear()
	_held_keys.clear()

	_cleanup_temp_profile()
	StreetInputScript.clear_all_virtual_sources()
	StreetInputScript.ensure_actions(JOY_BUTTON_Y)

	_test_inputmap_bindings_and_gamepad_preservation()
	_test_arrow_and_wasd_individual()
	_test_simultaneous_and_partial_release()
	_test_opposite_direction_cancellation()
	_test_virtual_sources_and_disconnect_safety()
	_test_m3_remote_packet_strict_validation_and_sequence()
	_test_low_onfoot_merge_and_zero_timeout_prune()
	await _test_gameplay_vehicle_and_overlay_integration(root)
	await _test_m1_race_completed_lock_restart_and_free_roam(root)
	await _test_m2_virtual_input_lifecycle_and_unrelated_transitions(root)

	_release_all_test_keys()
	StreetInputScript.clear_all_virtual_sources()
	_cleanup_temp_profile()
	VehicleCatalogScript.reset_to_default_catalog()
	PlayerProfileScript.reset_to_defaults()

	return {
		"suite": "StreetInputH4",
		"passed": _passed,
		"failed": _failed,
		"errors": _errors.duplicate(),
	}


func _check(cond: bool, msg: String) -> void:
	if cond:
		_passed += 1
	else:
		_failed += 1
		_errors.append(msg)


func _cleanup_temp_profile() -> void:
	var abs_path := ProjectSettings.globalize_path(TEST_PROFILE_PATH)
	if FileAccess.file_exists(TEST_PROFILE_PATH):
		DirAccess.remove_absolute(abs_path)


func _count_key_binding(action: String, keycode: Key) -> int:
	var count := 0
	for ev in InputMap.action_get_events(action):
		if ev is InputEventKey and (ev as InputEventKey).physical_keycode == keycode:
			count += 1
	return count


func _has_joy_axis_binding(action: String, axis: JoyAxis, axis_sign: float) -> bool:
	for ev in InputMap.action_get_events(action):
		if ev is InputEventJoypadMotion:
			var jev := ev as InputEventJoypadMotion
			if jev.axis == axis and is_equal_approx(jev.axis_value, axis_sign):
				return true
	return false


func _has_joy_button_binding(action: String, btn: JoyButton) -> bool:
	for ev in InputMap.action_get_events(action):
		if ev is InputEventJoypadButton and (ev as InputEventJoypadButton).button_index == btn:
			return true
	return false


func _send_key(keycode: Key, pressed: bool) -> void:
	var kev := InputEventKey.new()
	kev.physical_keycode = keycode
	kev.keycode = keycode
	kev.pressed = pressed
	Input.parse_input_event(kev)
	Input.flush_buffered_events()
	if pressed:
		if not _held_keys.has(keycode):
			_held_keys.append(keycode)
	else:
		_held_keys.erase(keycode)


func _release_all_test_keys() -> void:
	var copy := _held_keys.duplicate()
	for kc in copy:
		_send_key(kc as Key, false)
	_held_keys.clear()


func _test_inputmap_bindings_and_gamepad_preservation() -> void:
	StreetInputScript.ensure_actions(JOY_BUTTON_Y)
	# Calling twice must remain idempotent with zero duplicate key events.
	StreetInputScript.ensure_actions(JOY_BUTTON_Y)

	var expected_movement := {
		"move_forward": [KEY_W, KEY_UP],
		"move_back": [KEY_S, KEY_DOWN],
		"move_left": [KEY_A, KEY_LEFT],
		"move_right": [KEY_D, KEY_RIGHT],
	}
	for action in expected_movement:
		_check(InputMap.has_action(action), "Action %s missing." % action)
		for kc in expected_movement[action]:
			_check(_count_key_binding(action, kc as Key) == 1, "Expected exactly 1 binding for key %d on %s." % [int(kc), action])

	# Existing action preservation
	_check(_count_key_binding("handbrake", KEY_SPACE) == 1, "Handbrake SPACE binding preserved.")
	_check(_count_key_binding("vehicle_horn", KEY_H) == 1, "Horn H binding preserved.")
	_check(_count_key_binding("toggle_map", KEY_M) == 1, "World map M binding preserved.")
	_check(_count_key_binding("interact", KEY_E) == 1, "Interact E binding preserved.")
	_check(_count_key_binding("sprint", KEY_SHIFT) == 1, "Sprint SHIFT binding preserved.")
	_check(_count_key_binding("crouch", KEY_CTRL) == 1, "Crouch CTRL binding preserved.")
	_check(_count_key_binding("crouch", KEY_C) == 1, "Crouch C binding preserved.")
	_check(_count_key_binding("cycle_lighting", KEY_L) == 1, "Cycle lighting L binding preserved.")
	_check(_count_key_binding("cycle_beacon", KEY_TAB) == 1, "Cycle beacon TAB binding preserved.")

	# Gamepad mappings preservation
	_check(_has_joy_axis_binding("move_left", JOY_AXIS_LEFT_X, -1.0), "Left Stick -X preserved for move_left.")
	_check(_has_joy_axis_binding("move_right", JOY_AXIS_LEFT_X, 1.0), "Left Stick +X preserved for move_right.")
	_check(_has_joy_axis_binding("move_forward", JOY_AXIS_TRIGGER_RIGHT, 1.0), "Right Trigger preserved for move_forward.")
	_check(_has_joy_axis_binding("move_back", JOY_AXIS_TRIGGER_LEFT, 1.0), "Left Trigger preserved for move_back.")
	_check(_has_joy_button_binding("handbrake", JOY_BUTTON_A), "Gamepad A preserved for handbrake.")
	_check(_has_joy_button_binding("interact", JOY_BUTTON_B), "Gamepad B preserved for interact.")
	_check(_has_joy_button_binding("sprint", JOY_BUTTON_LEFT_STICK), "Gamepad L3 preserved for sprint.")
	_check(_has_joy_button_binding("toggle_map", JOY_BUTTON_BACK), "Gamepad Back preserved for toggle_map.")
	_check(_has_joy_button_binding("ui_cancel", JOY_BUTTON_START), "Gamepad Start preserved for ui_cancel.")
	_check(_has_joy_button_binding("vehicle_horn", JOY_BUTTON_Y), "Gamepad Y preserved for horn.")

	# Reconfiguring horn button must preserve keyboard H
	StreetInputScript.set_horn_joy_button(JOY_BUTTON_X)
	_check(_count_key_binding("vehicle_horn", KEY_H) == 1, "Changing horn joypad button keeps H key.")
	_check(_has_joy_button_binding("vehicle_horn", JOY_BUTTON_X), "Horn joypad button updates cleanly.")
	StreetInputScript.set_horn_joy_button(JOY_BUTTON_Y)


func _test_arrow_and_wasd_individual() -> void:
	_release_all_test_keys()

	# Up arrow -> forward
	_send_key(KEY_UP, true)
	_check(is_equal_approx(StreetInputScript.get_vehicle_throttle(), 1.0), "Arrow Up gives throttle +1.0.")
	_check(StreetInputScript.get_move_vector().y < -0.95, "Arrow Up gives forward move_vector.y.")
	_send_key(KEY_UP, false)

	# Down arrow -> brake/reverse
	_send_key(KEY_DOWN, true)
	_check(is_equal_approx(StreetInputScript.get_vehicle_throttle(), -1.0), "Arrow Down gives throttle -1.0.")
	_check(StreetInputScript.get_move_vector().y > 0.95, "Arrow Down gives back move_vector.y.")
	_send_key(KEY_DOWN, false)

	# Left arrow -> steer left (+1.0)
	_send_key(KEY_LEFT, true)
	_check(is_equal_approx(StreetInputScript.get_vehicle_steer(), 1.0), "Arrow Left gives steer +1.0 (left).")
	_check(StreetInputScript.get_move_vector().x < -0.95, "Arrow Left gives left move_vector.x.")
	_send_key(KEY_LEFT, false)

	# Right arrow -> steer right (-1.0)
	_send_key(KEY_RIGHT, true)
	_check(is_equal_approx(StreetInputScript.get_vehicle_steer(), -1.0), "Arrow Right gives steer -1.0 (right).")
	_check(StreetInputScript.get_move_vector().x > 0.95, "Arrow Right gives right move_vector.x.")
	_send_key(KEY_RIGHT, false)

	# Legacy WASD compatibility
	_send_key(KEY_W, true)
	_check(is_equal_approx(StreetInputScript.get_vehicle_throttle(), 1.0), "W key still gives throttle +1.0.")
	_send_key(KEY_W, false)

	_send_key(KEY_S, true)
	_check(is_equal_approx(StreetInputScript.get_vehicle_throttle(), -1.0), "S key still gives throttle -1.0.")
	_send_key(KEY_S, false)

	_send_key(KEY_A, true)
	_check(is_equal_approx(StreetInputScript.get_vehicle_steer(), 1.0), "A key still gives steer +1.0.")
	_send_key(KEY_A, false)

	_send_key(KEY_D, true)
	_check(is_equal_approx(StreetInputScript.get_vehicle_steer(), -1.0), "D key still gives steer -1.0.")
	_send_key(KEY_D, false)

	# Diagonal arrow combo normalizes move_vector
	_send_key(KEY_UP, true)
	_send_key(KEY_RIGHT, true)
	var diag := StreetInputScript.get_move_vector()
	_check(is_equal_approx(diag.length(), 1.0), "Diagonal Up+Right move_vector stays unit length.")
	_check(is_equal_approx(StreetInputScript.get_vehicle_throttle(), 1.0), "Up+Right throttle stays +1.0.")
	_check(is_equal_approx(StreetInputScript.get_vehicle_steer(), -1.0), "Up+Right steer stays -1.0.")
	_release_all_test_keys()

	# Held utility actions
	_send_key(KEY_SPACE, true)
	_check(StreetInputScript.is_handbrake_pressed(), "Space triggers handbrake.")
	_send_key(KEY_SPACE, false)
	_send_key(KEY_H, true)
	_check(StreetInputScript.is_horn_pressed(), "H triggers horn.")
	_send_key(KEY_H, false)
	_send_key(KEY_SHIFT, true)
	_check(StreetInputScript.is_sprint_pressed(), "Shift triggers sprint.")
	_send_key(KEY_SHIFT, false)


func _test_simultaneous_and_partial_release() -> void:
	_release_all_test_keys()

	# W + Up held -> no doubling, release W preserves Up, release Up clears
	_send_key(KEY_W, true)
	_send_key(KEY_UP, true)
	_check(is_equal_approx(StreetInputScript.get_vehicle_throttle(), 1.0), "Holding W + Up does not exceed 1.0 throttle.")
	_check(StreetInputScript.get_move_vector().y >= -1.01 and StreetInputScript.get_move_vector().y <= -0.95, "Holding W + Up keeps unit move_vector.")
	_send_key(KEY_W, false)
	_check(is_equal_approx(StreetInputScript.get_vehicle_throttle(), 1.0), "Releasing W while Up held preserves throttle +1.0.")
	_send_key(KEY_W, true)
	_send_key(KEY_UP, false)
	_check(is_equal_approx(StreetInputScript.get_vehicle_throttle(), 1.0), "Releasing Up while W held preserves throttle +1.0.")
	_send_key(KEY_W, false)
	_check(is_equal_approx(StreetInputScript.get_vehicle_throttle(), 0.0), "Releasing both forward keys returns 0.0.")

	# S + Down
	_send_key(KEY_S, true)
	_send_key(KEY_DOWN, true)
	_check(is_equal_approx(StreetInputScript.get_vehicle_throttle(), -1.0), "Holding S + Down caps at -1.0 throttle.")
	_send_key(KEY_S, false)
	_check(is_equal_approx(StreetInputScript.get_vehicle_throttle(), -1.0), "Releasing S while Down held preserves -1.0.")
	_send_key(KEY_DOWN, false)
	_check(is_equal_approx(StreetInputScript.get_vehicle_throttle(), 0.0), "Releasing S + Down returns 0.0.")

	# A + Left
	_send_key(KEY_A, true)
	_send_key(KEY_LEFT, true)
	_check(is_equal_approx(StreetInputScript.get_vehicle_steer(), 1.0), "Holding A + Left caps steer at +1.0.")
	_send_key(KEY_A, false)
	_check(is_equal_approx(StreetInputScript.get_vehicle_steer(), 1.0), "Releasing A while Left held keeps steer +1.0.")
	_send_key(KEY_LEFT, false)
	_check(is_equal_approx(StreetInputScript.get_vehicle_steer(), 0.0), "Releasing Left clears steer.")

	# D + Right
	_send_key(KEY_D, true)
	_send_key(KEY_RIGHT, true)
	_check(is_equal_approx(StreetInputScript.get_vehicle_steer(), -1.0), "Holding D + Right caps steer at -1.0.")
	_send_key(KEY_RIGHT, false)
	_check(is_equal_approx(StreetInputScript.get_vehicle_steer(), -1.0), "Releasing Right while D held keeps steer -1.0.")
	_send_key(KEY_D, false)
	_check(is_equal_approx(StreetInputScript.get_vehicle_steer(), 0.0), "Releasing D clears steer.")


func _test_opposite_direction_cancellation() -> void:
	_release_all_test_keys()

	# Same-set opposites
	_send_key(KEY_W, true)
	_send_key(KEY_S, true)
	_check(is_equal_approx(StreetInputScript.get_vehicle_throttle(), 0.0), "W + S cancels to 0.0 throttle.")
	_release_all_test_keys()

	_send_key(KEY_UP, true)
	_send_key(KEY_DOWN, true)
	_check(is_equal_approx(StreetInputScript.get_vehicle_throttle(), 0.0), "Up + Down cancels to 0.0 throttle.")
	_release_all_test_keys()

	# Mixed WASD + Arrow opposites
	_send_key(KEY_W, true)
	_send_key(KEY_DOWN, true)
	_check(is_equal_approx(StreetInputScript.get_vehicle_throttle(), 0.0), "W + Down cancels cleanly to 0.0.")
	_send_key(KEY_W, false)
	_check(is_equal_approx(StreetInputScript.get_vehicle_throttle(), -1.0), "After W released, Down takes over cleanly.")
	_release_all_test_keys()

	_send_key(KEY_A, true)
	_send_key(KEY_RIGHT, true)
	_check(is_equal_approx(StreetInputScript.get_vehicle_steer(), 0.0), "A + Right cancels cleanly to 0.0 steering.")
	_send_key(KEY_A, false)
	_check(is_equal_approx(StreetInputScript.get_vehicle_steer(), -1.0), "After A released, Right takes over cleanly.")
	_release_all_test_keys()

	_send_key(KEY_LEFT, true)
	_send_key(KEY_RIGHT, true)
	_check(is_equal_approx(StreetInputScript.get_vehicle_steer(), 0.0), "Left + Right cancels cleanly to 0.0 steering.")
	_release_all_test_keys()


func _test_virtual_sources_and_disconnect_safety() -> void:
	StreetInputScript.clear_all_virtual_sources()
	_release_all_test_keys()

	# Unconnected source cannot inject input
	var rejected := StreetInputScript.set_virtual_input(StreetInputScript.SOURCE_REMOTE_COMPANION, {"accel": 1.0})
	_check(not rejected, "Unregistered remote companion cannot inject input.")
	_check(is_equal_approx(StreetInputScript.get_vehicle_throttle(), 0.0), "Throttle remains 0 without connected source.")

	# Touch profile & steering curve helper
	var t_prof := StreetInputScript.get_default_touch_hud_profile()
	_check(t_prof.has("button_scale") and t_prof.has("opacity") and t_prof.has("steer_sensitivity"), "Touch HUD profile defaults exposed.")
	_check(is_equal_approx(StreetInputScript.apply_touch_steering_curve(0.5, 1.5), 0.75), "Touch steering curve scales cleanly.")
	_check(is_equal_approx(StreetInputScript.apply_touch_steering_curve(NAN, 1.5), 0.0), "Touch steering rejects NAN.")

	# Connect touch source (no auto packet timeout)
	_check(StreetInputScript.connect_virtual_source(StreetInputScript.SOURCE_TOUCH, "Android Touch", 0), "Touch virtual source connects.")
	_check(StreetInputScript.set_virtual_input(StreetInputScript.SOURCE_TOUCH, {
		"accel": 1.0,
		"steer_left": 1.0,
		"handbrake": true,
	}), "Touch press input accepted.")
	_check(is_equal_approx(StreetInputScript.get_vehicle_throttle(), 1.0), "Touch accel yields throttle +1.0.")
	_check(is_equal_approx(StreetInputScript.get_vehicle_steer(), 1.0), "Touch steer_left yields steer +1.0.")
	_check(StreetInputScript.is_handbrake_pressed(), "Touch handbrake updates logical handbrake.")

	# Keyboard + Touch held together never doubles throttle
	_send_key(KEY_W, true)
	_check(is_equal_approx(StreetInputScript.get_vehicle_throttle(), 1.0), "Touch + W held together does not exceed 1.0.")
	_send_key(KEY_W, false)

	# Remote companion packet validator
	var bad_non_dict := StreetInputScript.validate_remote_packet("not_a_dict")
	_check(not bool(bad_non_dict["valid"]), "Validator rejects non-Dictionary packet.")
	var bad_nan := StreetInputScript.validate_remote_packet({"accel": NAN, "brake": 0.0, "steer": 0.0})
	_check(not bool(bad_nan["valid"]), "Validator rejects NAN axis.")
	var ok_clamped := StreetInputScript.validate_remote_packet({"accel": 4.2, "brake": -1.0, "steer": -2.5, "horn": true})
	_check(bool(ok_clamped["valid"]), "Validator accepts numeric dictionary and clamps bounds.")
	var san: Dictionary = ok_clamped["sanitized"]
	_check(is_equal_approx(float(san["accel"]), 1.0), "Out-of-range remote accel clamped to 1.0.")
	_check(is_equal_approx(float(san["brake"]), 0.0), "Negative remote brake clamped to 0.0.")
	_check(is_equal_approx(float(san["steer"]), -1.0), "Out-of-range remote steer clamped to -1.0.")

	# Connect remote companion with heartbeat timeout and verify release on timeout + disconnect
	StreetInputScript.release_all_virtual_controls()
	_check(StreetInputScript.connect_virtual_source(StreetInputScript.SOURCE_REMOTE_COMPANION, "Pixel LAN", 1500), "Remote companion connects.")
	_check(StreetInputScript.set_virtual_input(StreetInputScript.SOURCE_REMOTE_COMPANION, san, 1000), "Remote state accepted at t=1000ms.")
	_check(is_equal_approx(StreetInputScript.get_vehicle_throttle(), 1.0), "Remote accel active.")
	_check(is_equal_approx(StreetInputScript.get_vehicle_steer(), -1.0), "Remote steer active.")
	_check(StreetInputScript.is_horn_pressed(), "Remote horn active.")

	var expired := StreetInputScript.prune_stale_virtual_sources(2600)
	_check(expired == 1, "Remote companion times out after 1500ms gap; touch (timeout=0) stays untouched.")
	var r_status := StreetInputScript.get_virtual_source_status(StreetInputScript.SOURCE_REMOTE_COMPANION)
	_check(not bool(r_status["connected"]), "Timed-out remote companion shows disconnected state.")
	_check(String(r_status.get("disconnect_reason", "")) == "heartbeat_timeout", "Timeout disconnect reason recorded.")
	_check(is_equal_approx(StreetInputScript.get_vehicle_throttle(), 0.0), "Timeout safely releases throttle.")
	_check(is_equal_approx(StreetInputScript.get_vehicle_steer(), 0.0), "Timeout safely releases steer.")
	_check(not StreetInputScript.is_horn_pressed(), "Timeout safely releases horn.")

	# Explicit disconnect immediately clears held inputs
	StreetInputScript.connect_virtual_source(StreetInputScript.SOURCE_REMOTE_COMPANION, "Pixel LAN", 1500)
	StreetInputScript.set_virtual_input(StreetInputScript.SOURCE_REMOTE_COMPANION, {"accel": 0.9, "handbrake": true})
	StreetInputScript.disconnect_virtual_source(StreetInputScript.SOURCE_REMOTE_COMPANION, "user_closed")
	_check(is_equal_approx(StreetInputScript.get_vehicle_throttle(), 0.0), "Disconnect releases held accel immediately.")
	_check(not StreetInputScript.is_handbrake_pressed(), "Disconnect releases held handbrake immediately.")

	StreetInputScript.clear_all_virtual_sources()


func _test_gameplay_vehicle_and_overlay_integration(root: Node) -> void:
	PlayerProfileScript.reset_to_defaults()
	PlayerProfileScript.select_vehicle("vikas_street_sedan")
	PlayerProfileScript.save_to_path(TEST_PROFILE_PATH, true)
	PlayerProfileScript.load_from_path(TEST_PROFILE_PATH, true)

	var world := STREET_CITY_SCENE.instantiate()
	world.set_initial_district("downtown")
	root.add_child(world)
	await root.get_tree().process_frame
	await root.get_tree().physics_frame

	var veh = world.vehicle
	var player = world.player
	var rival = world._rival_vehicle
	var race_mgr = world.race_manager
	var wmap = world.world_map
	var pause_menu = world.pause_menu

	_check(veh != null and is_instance_valid(veh), "StreetCityWorld spawned player vehicle.")
	_check(player != null and is_instance_valid(player), "StreetCityWorld spawned player.")

	# On-foot Arrow Up movement test
	_send_key(KEY_UP, true)
	for _i in range(4):
		await root.get_tree().physics_frame
	_check(Vector2(player.velocity.x, player.velocity.z).length() > 0.2, "Arrow Up moves player on foot in StreetCityWorld.")
	_send_key(KEY_UP, false)
	for _i in range(2):
		await root.get_tree().physics_frame

	# Garage overlay test while on foot: opening freezes world & Arrow keys don't move player, closing restores
	_check(world.open_showroom_garage(), "Showroom Garage overlay opens while on foot.")
	_check(world.is_garage_open() and root.get_tree().paused, "Garage overlay sets paused state.")
	var pre_garage_pos: Vector3 = player.global_position
	_send_key(KEY_UP, true)
	for _i in range(3):
		await root.get_tree().physics_frame
	_check(player.global_position.distance_to(pre_garage_pos) < 0.01, "Arrow Up cannot move player while Garage overlay is open.")
	_release_all_test_keys()
	world.close_showroom_garage()
	await root.get_tree().process_frame
	_check(not world.is_garage_open() and not root.get_tree().paused, "Closing Garage restores live city state cleanly.")

	# Enter vehicle and verify Arrow Up accelerates & Arrow Left/Right steer
	veh.enter_vehicle(player)
	await root.get_tree().physics_frame
	_check(veh.is_occupied, "Player enters vehicle cleanly.")

	_send_key(KEY_UP, true)
	_send_key(KEY_LEFT, true)
	for _i in range(12):
		await root.get_tree().physics_frame
	_check(veh._forward_speed > 0.5, "Arrow Up accelerates occupied StreetVehicle in physics loop.")
	var left_steer_angle: float = veh._steer_angle
	_check(absf(left_steer_angle) > 0.05, "Arrow Left steers occupied StreetVehicle.")
	_send_key(KEY_LEFT, false)

	_send_key(KEY_RIGHT, true)
	for _i in range(12):
		await root.get_tree().physics_frame
	var right_steer_angle: float = veh._steer_angle
	_check(left_steer_angle * right_steer_angle < 0.0, "Arrow Right steers opposite to Arrow Left.")
	_release_all_test_keys()

	# Pause via ui_cancel (Esc) & Resume: verifies overlay opens, blocks driving & remote input, and restores cleanly
	var esc_press := InputEventAction.new()
	esc_press.action = "ui_cancel"
	esc_press.pressed = true
	Input.parse_input_event(esc_press)
	Input.flush_buffered_events()
	await root.get_tree().process_frame
	_check(pause_menu != null and pause_menu.is_open and root.get_tree().paused, "ui_cancel opens Pause menu and pauses tree.")

	var esc_release := InputEventAction.new()
	esc_release.action = "ui_cancel"
	esc_release.pressed = false
	Input.parse_input_event(esc_release)
	Input.flush_buffered_events()

	var speed_while_paused: float = veh._forward_speed
	StreetInputScript.connect_virtual_source(StreetInputScript.SOURCE_REMOTE_COMPANION, "Test Phone", 0)
	StreetInputScript.set_virtual_input(StreetInputScript.SOURCE_REMOTE_COMPANION, {"accel": 1.0})
	_send_key(KEY_UP, true)
	for _i in range(4):
		await root.get_tree().physics_frame
	_check(is_equal_approx(veh._forward_speed, speed_while_paused), "Paused state ignores physical & remote throttle.")
	_release_all_test_keys()
	StreetInputScript.clear_all_virtual_sources()

	# Resume pause menu
	var esc_resume := InputEventAction.new()
	esc_resume.action = "ui_cancel"
	esc_resume.pressed = true
	Input.parse_input_event(esc_resume)
	Input.flush_buffered_events()
	await root.get_tree().process_frame
	var esc_resume_rel := InputEventAction.new()
	esc_resume_rel.action = "ui_cancel"
	esc_resume_rel.pressed = false
	Input.parse_input_event(esc_resume_rel)
	Input.flush_buffered_events()
	_check(not pause_menu.is_open and not root.get_tree().paused, "Second ui_cancel resumes gameplay and unpauses tree.")
	var focus_after_pause: Control = world.get_viewport().gui_get_focus_owner()
	_check(focus_after_pause == null or not focus_after_pause.is_visible_in_tree(), "No visible UI button retains focus after closing Pause menu.")

	# World Map M toggle preservation
	_send_key(KEY_M, true)
	await root.get_tree().process_frame
	_check(wmap != null and wmap.is_open and root.get_tree().paused, "M opens World Map overlay.")
	_send_key(KEY_M, false)
	_send_key(KEY_M, true)
	await root.get_tree().process_frame
	_check(not wmap.is_open and not root.get_tree().paused, "Second M closes World Map overlay cleanly.")
	_send_key(KEY_M, false)
	var focus_after_map: Control = world.get_viewport().gui_get_focus_owner()
	_check(focus_after_map == null or not focus_after_map.is_visible_in_tree(), "No visible UI button retains focus after closing World Map.")

	# Countdown lock gate & active RACING Arrow-key control + pause preservation
	if race_mgr != null:
		race_mgr.start_race()
		await root.get_tree().physics_frame
		_check(veh.race_controls_locked, "Race countdown locks player vehicle controls.")
		StreetInputScript.connect_virtual_source(StreetInputScript.SOURCE_REMOTE_COMPANION, "Test Phone", 0)
		StreetInputScript.set_virtual_input(StreetInputScript.SOURCE_REMOTE_COMPANION, {"accel": 1.0})
		_send_key(KEY_UP, true)
		for _i in range(6):
			await root.get_tree().physics_frame
		_check(absf(veh._forward_speed) < 0.05, "Neither Arrow Up nor remote companion can bypass countdown race_controls_locked.")
		_release_all_test_keys()
		StreetInputScript.clear_all_virtual_sources()

		# Enter active RACING state and verify Arrow Up accelerates during race
		race_mgr._begin_racing()
		await root.get_tree().physics_frame
		_check(not veh.race_controls_locked, "Active RACING unlocks player controls.")
		_send_key(KEY_UP, true)
		for _i in range(10):
			await root.get_tree().physics_frame
		_check(veh._forward_speed > 0.5, "Arrow Up accelerates player vehicle during active RACING state.")
		_release_all_test_keys()
		race_mgr.abort_to_free_roam()

	# AI rival remains autonomous
	if rival != null and is_instance_valid(rival):
		_check(rival.ai_controlled, "AI rival remains AI-controlled alongside player Arrow/Input system.")

	# Live handbrake (Space) & horn (H) & sprint (Shift) verification on active vehicle & on-foot player
	_send_key(KEY_SPACE, true)
	await root.get_tree().physics_frame
	_check(veh._hud_handbrake_active, "Space activates handbrake on live StreetVehicle.")
	_send_key(KEY_SPACE, false)

	_send_key(KEY_H, true)
	await root.get_tree().physics_frame
	if veh.horn_node:
		_check(StreetInputScript.is_horn_pressed(), "H holds logical horn active while driving.")
	_send_key(KEY_H, false)

	root.get_tree().paused = false
	if world and is_instance_valid(world):
		if world.get_parent() == root:
			root.remove_child(world)
		world.free()
	await root.get_tree().process_frame


func _test_m3_remote_packet_strict_validation_and_sequence() -> void:
	StreetInputScript.clear_all_virtual_sources()
	_release_all_test_keys()

	# Strict boolean validation
	var bad_hb := StreetInputScript.validate_remote_packet({"handbrake": "false", "accel": 1.0})
	_check(not bool(bad_hb["valid"]) and String(bad_hb["reason"]) == "invalid_button_type", "Validator rejects string 'false' for handbrake.")
	var bad_horn := StreetInputScript.validate_remote_packet({"horn": 1})
	_check(not bool(bad_horn["valid"]) and String(bad_horn["reason"]) == "invalid_button_type", "Validator rejects int 1 for horn.")
	var bad_sprint := StreetInputScript.validate_remote_packet({"sprint": ["yes"]})
	_check(not bool(bad_sprint["valid"]) and String(bad_sprint["reason"]) == "invalid_button_type", "Validator rejects Array for sprint.")

	# Sequence format validation
	var bad_seq_float := StreetInputScript.validate_remote_packet({"seq": 1.5, "accel": 1.0})
	_check(not bool(bad_seq_float["valid"]) and String(bad_seq_float["reason"]) == "invalid_sequence", "Validator rejects float sequence number.")
	var bad_seq_str := StreetInputScript.validate_remote_packet({"seq": "2", "accel": 1.0})
	_check(not bool(bad_seq_str["valid"]) and String(bad_seq_str["reason"]) == "invalid_sequence", "Validator rejects string sequence number.")
	var bad_seq_neg := StreetInputScript.validate_remote_packet({"seq": -3, "accel": 1.0})
	_check(not bool(bad_seq_neg["valid"]) and String(bad_seq_neg["reason"]) == "invalid_sequence", "Validator rejects negative sequence number.")

	# Sequence monotonicity and atomic non-mutation on connected remote companion
	_check(StreetInputScript.connect_virtual_source(StreetInputScript.SOURCE_REMOTE_COMPANION, "Pixel LAN", 1500), "Connect fresh remote companion.")
	var p1 := StreetInputScript.process_remote_packet(StreetInputScript.SOURCE_REMOTE_COMPANION, {"seq": 10, "accel": 1.0, "steer": -0.6, "handbrake": false, "horn": true}, 1000)
	_check(bool(p1["valid"]), "Initial seq=10 packet accepted.")
	_check(is_equal_approx(StreetInputScript.get_vehicle_throttle(), 1.0), "seq=10 sets throttle to 1.0.")

	var p2 := StreetInputScript.process_remote_packet(StreetInputScript.SOURCE_REMOTE_COMPANION, {"seq": 11, "accel": 0.0, "steer": 0.0, "handbrake": false, "horn": false}, 1020)
	_check(bool(p2["valid"]), "seq=11 release packet accepted.")
	_check(is_equal_approx(StreetInputScript.get_vehicle_throttle(), 0.0), "seq=11 zeroes throttle.")
	_check(is_equal_approx(StreetInputScript.get_vehicle_steer(), 0.0), "seq=11 zeroes steer.")

	# Duplicate and out-of-order rejection must not restore old throttle or steer
	var dup_pkt := StreetInputScript.process_remote_packet(StreetInputScript.SOURCE_REMOTE_COMPANION, {"seq": 11, "accel": 1.0, "steer": 1.0}, 1030)
	_check(not bool(dup_pkt["valid"]) and String(dup_pkt["reason"]) == "stale_sequence", "Duplicate seq=11 packet rejected.")
	var old_pkt := StreetInputScript.process_remote_packet(StreetInputScript.SOURCE_REMOTE_COMPANION, {"seq": 9, "accel": 0.9, "steer": -0.8, "handbrake": true}, 1040)
	_check(not bool(old_pkt["valid"]) and String(old_pkt["reason"]) == "stale_sequence", "Out-of-order seq=9 packet rejected.")
	var unseq_pkt := StreetInputScript.process_remote_packet(StreetInputScript.SOURCE_REMOTE_COMPANION, {"accel": 1.0}, 1050)
	_check(not bool(unseq_pkt["valid"]) and String(unseq_pkt["reason"]) == "missing_sequence", "Unsequenced packet rejected while sequence tracking active.")
	_check(is_equal_approx(StreetInputScript.get_vehicle_throttle(), 0.0), "Rejected stale/unsequenced packets keep throttle at 0.0.")
	_check(is_equal_approx(StreetInputScript.get_vehicle_steer(), 0.0), "Rejected stale/unsequenced packets keep steer at 0.0.")
	_check(not StreetInputScript.is_handbrake_pressed(), "Rejected packet leaves handbrake false.")

	# Atomic malformed direct set_virtual_input rejection
	var bad_direct := StreetInputScript.set_virtual_input(StreetInputScript.SOURCE_REMOTE_COMPANION, {"seq": 12, "accel": 0.7, "handbrake": "false"})
	_check(not bad_direct, "Direct set_virtual_input rejects non-bool handbrake.")
	_check(is_equal_approx(StreetInputScript.get_vehicle_throttle(), 0.0), "Rejected direct payload does not partially mutate accel.")

	# Fresh connection resets sequence tracking so seq=1 works again
	StreetInputScript.disconnect_virtual_source(StreetInputScript.SOURCE_REMOTE_COMPANION, "reconnect_test")
	_check(StreetInputScript.connect_virtual_source(StreetInputScript.SOURCE_REMOTE_COMPANION, "Pixel LAN", 1500), "Fresh remote reconnection succeeds.")
	var status_reconn := StreetInputScript.get_virtual_source_status(StreetInputScript.SOURCE_REMOTE_COMPANION)
	_check(int(status_reconn.get("last_seq", 99)) == -1, "Fresh connection resets last_seq to -1.")
	var p_reset := StreetInputScript.process_remote_packet(StreetInputScript.SOURCE_REMOTE_COMPANION, {"seq": 1, "accel": 0.5, "handbrake": false, "horn": false}, 2000)
	_check(bool(p_reset["valid"]), "New connection accepts lower seq=1 after reset.")
	_check(is_equal_approx(StreetInputScript.get_vehicle_throttle(), 0.5), "Reset sequence applies accel=0.5 cleanly.")

	StreetInputScript.clear_all_virtual_sources()


func _test_low_onfoot_merge_and_zero_timeout_prune() -> void:
	StreetInputScript.clear_all_virtual_sources()
	_release_all_test_keys()

	_check(StreetInputScript.connect_virtual_source(StreetInputScript.SOURCE_TOUCH, "Touch Pad", 0), "Touch connects cleanly.")
	_check(StreetInputScript.set_virtual_input(StreetInputScript.SOURCE_TOUCH, {"steer_right": 0.4, "sprint": true}), "Touch partial steer_right=0.4 + sprint accepted.")
	_send_key(KEY_RIGHT, true)
	var mv := StreetInputScript.get_move_vector()
	_check(is_equal_approx(mv.x, 1.0) and is_equal_approx(mv.y, 0.0), "Physical Right (1.0) + touch right (0.4) merges via maxf without overshoot.")
	_check(StreetInputScript.is_sprint_pressed(), "Virtual sprint flag active while touch sprint pressed.")
	_release_all_test_keys()

	# Opposite physical A (-1.0) + touch right (0.4) resolves predictably without clipping
	_send_key(KEY_LEFT, true)
	var mv_opp := StreetInputScript.get_move_vector()
	_check(is_equal_approx(mv_opp.x, -0.6), "Opposite physical Left (1.0) and virtual right (0.4) resolves to -0.6.")
	_release_all_test_keys()

	# Zero-timeout prune never expires touch
	_check(StreetInputScript.prune_stale_virtual_sources(9999999) == 0, "Zero-timeout source never times out.")
	StreetInputScript.clear_all_virtual_sources()


func _test_m1_race_completed_lock_restart_and_free_roam(root: Node) -> void:
	PlayerProfileScript.reset_to_defaults()
	PlayerProfileScript.select_vehicle("vikas_street_sedan")
	PlayerProfileScript.save_to_path(TEST_PROFILE_PATH, true)
	PlayerProfileScript.load_from_path(TEST_PROFILE_PATH, true)

	var world := STREET_CITY_SCENE.instantiate()
	world.set_initial_district("downtown")
	root.add_child(world)
	await root.get_tree().process_frame
	await root.get_tree().physics_frame

	var veh = world.vehicle
	var player = world.player
	var rival = world._rival_vehicle
	var race_mgr = world.race_manager
	var race_hud = world.race_hud

	veh.enter_vehicle(player)
	await root.get_tree().physics_frame
	_check(race_mgr.start_race(), "Start race succeeds for M1 test.")
	race_mgr._begin_racing()
	await root.get_tree().physics_frame

	# Complete race via authoritative checkpoint + finish crossing
	race_mgr.current_lap = race_mgr.race_definition.total_laps
	race_mgr.next_checkpoint_idx = race_mgr._checkpoints.size()
	race_mgr._racers[0]["current_lap"] = race_mgr.race_definition.total_laps
	race_mgr._racers[0]["next_checkpoint_idx"] = race_mgr._checkpoints.size()
	race_mgr._on_gate_triggered(race_mgr._start_gate, veh)

	_check(race_mgr.state == RaceManagerScript.RaceState.COMPLETED, "Race state transitions to COMPLETED.")
	_check(veh.race_controls_locked, "M1: Player vehicle controls lock immediately on RaceState.COMPLETED.")
	_check(race_hud != null and race_hud.results_overlay.visible, "Results overlay becomes visible on COMPLETED.")

	# Attempt Arrow keys and remote companion during COMPLETED Results screen
	StreetInputScript.connect_virtual_source(StreetInputScript.SOURCE_REMOTE_COMPANION, "Pixel LAN", 0)
	StreetInputScript.set_virtual_input(StreetInputScript.SOURCE_REMOTE_COMPANION, {"accel": 1.0, "steer": 1.0})
	_send_key(KEY_UP, true)
	_send_key(KEY_RIGHT, true)
	for _i in range(10):
		await root.get_tree().physics_frame
	_check(absf(veh._forward_speed) < 0.05, "M1: Vehicle cannot accelerate behind Results overlay via Arrow Up or virtual accel.")
	_check(absf(veh._steer_angle) < 0.05, "M1: Vehicle cannot steer behind Results overlay via Arrow Right or virtual steer.")
	_release_all_test_keys()

	# Restart from COMPLETED: must stay locked during COUNTDOWN, unlock on _begin_racing()
	if race_hud:
		race_hud.hide_results()
	_check(race_mgr.restart_race(), "Restart race from COMPLETED succeeds.")
	await root.get_tree().physics_frame
	_check(race_mgr.state == RaceManagerScript.RaceState.COUNTDOWN, "Restart transitions to COUNTDOWN.")
	_check(veh.race_controls_locked, "M1: Restart keeps controls locked during COUNTDOWN.")
	_send_key(KEY_UP, true)
	for _i in range(5):
		await root.get_tree().physics_frame
	_check(absf(veh._forward_speed) < 0.05, "M1: Vehicle stays stationary during post-restart COUNTDOWN.")
	_release_all_test_keys()

	race_mgr._begin_racing()
	await root.get_tree().physics_frame
	_check(not veh.race_controls_locked, "M1: Countdown completion unlocks controls for active racing.")
	_send_key(KEY_UP, true)
	for _i in range(8):
		await root.get_tree().physics_frame
	_check(veh._forward_speed > 0.3, "M1: Vehicle accelerates once racing begins after restart.")
	_release_all_test_keys()

	# Complete again then verify Free Roam restore unlocks controls safely
	race_mgr.current_lap = race_mgr.race_definition.total_laps
	race_mgr.next_checkpoint_idx = race_mgr._checkpoints.size()
	race_mgr._racers[0]["current_lap"] = race_mgr.race_definition.total_laps
	race_mgr._racers[0]["next_checkpoint_idx"] = race_mgr._checkpoints.size()
	race_mgr._on_gate_triggered(race_mgr._start_gate, veh)
	_check(veh.race_controls_locked, "M1: Second completion locks vehicle again.")
	if race_hud:
		race_hud.hide_results()
	race_mgr.abort_to_free_roam()
	await root.get_tree().physics_frame
	_check(race_mgr.state == RaceManagerScript.RaceState.IDLE and not veh.race_controls_locked, "M1: Abort/Free Roam unlocks vehicle controls.")
	_send_key(KEY_UP, true)
	for _i in range(8):
		await root.get_tree().physics_frame
	_check(veh._forward_speed > 0.3, "M1: Vehicle drives normally with Arrow Up after Free Roam restore.")
	_release_all_test_keys()

	if rival != null and is_instance_valid(rival):
		_check(rival.ai_controlled, "M1: AI rival remains AI-controlled.")

	StreetInputScript.clear_all_virtual_sources()
	root.get_tree().paused = false
	if world and is_instance_valid(world):
		if world.get_parent() == root:
			root.remove_child(world)
		world.free()
	await root.get_tree().process_frame


func _test_m2_virtual_input_lifecycle_and_unrelated_transitions(root: Node) -> void:
	PlayerProfileScript.reset_to_defaults()
	PlayerProfileScript.select_vehicle("vikas_street_sedan")
	PlayerProfileScript.save_to_path(TEST_PROFILE_PATH, true)
	PlayerProfileScript.load_from_path(TEST_PROFILE_PATH, true)
	StreetInputScript.clear_all_virtual_sources()

	# Verify GameMain transition MainMenu -> StreetCity does NOT clear source registered before entering city
	var game_main := MAIN_SCENE.instantiate()
	root.add_child(game_main)
	await root.get_tree().process_frame
	_check(StreetInputScript.connect_virtual_source(StreetInputScript.SOURCE_TOUCH, "Android Touch", 0), "Connect touch on MainMenu.")
	game_main.enter_street_city("downtown")
	await root.get_tree().process_frame
	await root.get_tree().physics_frame

	var status_at_entry := StreetInputScript.get_virtual_source_status(StreetInputScript.SOURCE_TOUCH)
	_check(bool(status_at_entry.get("connected", false)), "M2: Unrelated MainMenu->City teardown preserves connected touch source.")

	var world = game_main._active_child
	var veh = world.vehicle
	var player = world.player

	# Vehicle swap via spawn_player_vehicle (unrelated internal swap) preserves registered virtual source
	var gt_def := VehicleCatalogScript.find_definition("nayagarh_gt_coupe")
	_check(world.spawn_player_vehicle(gt_def, null, null, false), "Swap player vehicle cleanly.")
	veh = world.vehicle
	_check(bool(StreetInputScript.get_virtual_source_status(StreetInputScript.SOURCE_TOUCH).get("connected", false)), "M2: Player car replacement does not unregister virtual source.")

	# Enter vehicle, hold virtual inputs, exit vehicle -> held controls release while staying registered
	veh.enter_vehicle(player)
	await root.get_tree().physics_frame
	StreetInputScript.set_virtual_input(StreetInputScript.SOURCE_TOUCH, {"accel": 1.0, "handbrake": true, "horn": true, "sprint": true})
	_check(is_equal_approx(StreetInputScript.get_vehicle_throttle(), 1.0), "Virtual throttle held in car.")
	veh._forward_speed = 0.0
	_check(veh.attempt_exit(), "Exit vehicle succeeds.")
	_check(is_equal_approx(StreetInputScript.get_vehicle_throttle(), 0.0), "M2: Exiting vehicle releases virtual throttle.")
	_check(not StreetInputScript.is_handbrake_pressed() and not StreetInputScript.is_horn_pressed() and not StreetInputScript.is_sprint_pressed(), "M2: Exiting vehicle releases handbrake, horn, and sprint.")
	_check(bool(StreetInputScript.get_virtual_source_status(StreetInputScript.SOURCE_TOUCH).get("connected", false)), "M2: Exiting vehicle preserves virtual source registration.")
	await root.get_tree().physics_frame
	_check(Vector2(player.velocity.x, player.velocity.z).length() < 0.05, "M2: Player does not auto-walk from stale vehicle throttle after exit.")

	# Open Pause releases held virtual controls
	StreetInputScript.set_virtual_input(StreetInputScript.SOURCE_TOUCH, {"accel": 0.9, "steer": -0.7})
	world.pause_menu.open_pause()
	_check(is_equal_approx(StreetInputScript.get_vehicle_throttle(), 0.0) and is_equal_approx(StreetInputScript.get_vehicle_steer(), 0.0), "M2: Opening Pause releases virtual throttle and steer.")
	_check(bool(StreetInputScript.get_virtual_source_status(StreetInputScript.SOURCE_TOUCH).get("connected", false)), "M2: Opening Pause keeps source registered.")
	world.pause_menu.close_pause()

	# Open World Map releases held virtual controls
	StreetInputScript.set_virtual_input(StreetInputScript.SOURCE_TOUCH, {"accel": 0.8, "steer_left": 1.0})
	world.world_map.open_map()
	_check(is_equal_approx(StreetInputScript.get_vehicle_throttle(), 0.0) and is_equal_approx(StreetInputScript.get_vehicle_steer(), 0.0), "M2: Opening World Map releases virtual throttle and steer.")
	world.world_map.close_map()

	# Open Showroom Garage releases held virtual controls
	StreetInputScript.set_virtual_input(StreetInputScript.SOURCE_TOUCH, {"accel": 1.0, "sprint": true})
	_check(world.open_showroom_garage(), "Open Showroom Garage succeeds.")
	_check(is_equal_approx(StreetInputScript.get_vehicle_throttle(), 0.0) and not StreetInputScript.is_sprint_pressed(), "M2: Opening Garage releases held virtual controls.")
	world.close_showroom_garage()
	await root.get_tree().process_frame

	# City exit / GameMain clearing active city clears all virtual source registrations safely
	game_main.show_main_menu()
	await root.get_tree().process_frame
	var status_after_city := StreetInputScript.get_virtual_source_status(StreetInputScript.SOURCE_TOUCH)
	_check(not bool(status_after_city.get("registered", true)) and not bool(status_after_city.get("connected", true)), "M2: Clearing active city child unregisters virtual sources safely.")

	if game_main and is_instance_valid(game_main):
		if game_main.get_parent() == root:
			root.remove_child(game_main)
		game_main.free()
	await root.get_tree().process_frame
