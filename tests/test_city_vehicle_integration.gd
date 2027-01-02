## Automated integration & regression tests for H2-D.2 (Selected Vehicle World Integration).
extends RefCounted

const PlayerProfileScript := preload("res://game/core/player_profile.gd")
const VehicleCatalogScript := preload("res://game/vehicles/vehicle_catalog.gd")
const VehicleDefScript := preload("res://game/vehicles/vehicle_definition.gd")
const RaceManagerScript := preload("res://game/race/race_manager.gd")
const STREET_CITY_SCENE := preload("res://game/world/street_city.tscn")

const TEST_PROFILE_PATH := "user://test_h2d2_player_profile.cfg"

var _passed: int = 0
var _failed: int = 0
var _errors: Array[String] = []


func run(root: Node) -> Dictionary:
	_passed = 0
	_failed = 0
	_errors.clear()

	_cleanup_temp_file()
	VehicleCatalogScript.reset_to_default_catalog()
	PlayerProfileScript.reset_to_defaults()

	await _test_all_three_vehicles_and_ai_isolation(root)
	await _test_custom_paint_preserved_in_city(root)
	await _test_invalid_and_unowned_fallback_in_city(root)
	await _test_transactional_failure_preserves_vehicle_and_swap_cleans_old(root)
	await _test_race_lifecycle_with_selected_track_rs(root)
	await _test_w29_camera_mode_cycling(root)

	_cleanup_temp_file()
	VehicleCatalogScript.reset_to_default_catalog()
	PlayerProfileScript.reset_to_defaults()

	return {
		"suite": "CityVehicleH2D2",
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


func _cleanup_temp_file() -> void:
	if FileAccess.file_exists(TEST_PROFILE_PATH):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(TEST_PROFILE_PATH))


func _mount_city(root: Node, district: String = "downtown") -> StreetCityWorld:
	var world := STREET_CITY_SCENE.instantiate() as StreetCityWorld
	world.set_initial_district(district)
	root.add_child(world)
	await root.get_tree().process_frame
	return world


func _unmount_city(world: StreetCityWorld, root: Node) -> void:
	if world and is_instance_valid(world):
		if world.get_parent() == root:
			root.remove_child(world)
		world.free()
	await root.get_tree().process_frame


func _save_and_reload_temp_profile(vehicle_id: String, paint: Variant = null) -> void:
	PlayerProfileScript.reset_to_defaults()
	_check(PlayerProfileScript.select_vehicle(vehicle_id), "Should select '%s' in session profile." % vehicle_id)
	if paint is Color:
		_check(PlayerProfileScript.set_vehicle_paint(vehicle_id, paint as Color), "Should set paint for '%s'." % vehicle_id)
	_check(PlayerProfileScript.save_profile(), "Session save_profile() should succeed for '%s'." % vehicle_id)
	_check(PlayerProfileScript.ensure_loaded(), "ensure_loaded() should preserve session profile for '%s'." % vehicle_id)


func _test_all_three_vehicles_and_ai_isolation(root: Node) -> void:
	var expected_names := {
		"vikas_street_sedan": "Vikas Street Sedan",
		"nayagarh_gt_coupe": "Surya GT Coupe",
		"agni_track_rs": "Agni Track RS",
	}

	for vid in expected_names.keys():
		_save_and_reload_temp_profile(vid)
		var expected_def := VehicleCatalogScript.find_definition(vid)
		var world := await _mount_city(root, "downtown")

		_check(world != null, "StreetCityWorld should instantiate for '%s'." % vid)
		_check(world.vehicle != null, "Player vehicle must spawn for '%s'." % vid)
		if world.vehicle:
			_check(world.vehicle.name == "StreetVehicle", "Player vehicle node must be named 'StreetVehicle'.")
			_check(world.get_node_or_null("StreetVehicle") == world.vehicle, "world.get_node('StreetVehicle') must match world.vehicle.")
			_check(world.vehicle.vehicle_definition == expected_def, "Player vehicle_definition must match '%s'." % vid)
			_check(is_equal_approx(world.vehicle.max_forward_speed, expected_def.max_forward_speed), "Player max_forward_speed must match '%s'." % vid)
			_check(is_equal_approx(world.vehicle.accel_rate, expected_def.accel_rate), "Player accel_rate must match '%s'." % vid)
			_check(is_equal_approx(world.vehicle.lateral_grip, expected_def.lateral_grip), "Player lateral_grip must match '%s'." % vid)
			_check(not world.vehicle.ai_controlled, "Player vehicle must have ai_controlled == false for '%s'." % vid)
			_check(not world.vehicle.is_showcase_mode(), "Player vehicle must have showcase_mode == false for '%s'." % vid)
			_check(world.vehicle.is_in_group("vehicle"), "Player vehicle must be in 'vehicle' group.")
			_check(world.vehicle.horn_node != null, "Player vehicle must have StreetHorn initialized.")
			_check(world.vehicle.door_left != null and world.vehicle.door_left.prompt_text == "Enter Vehicle", "Player vehicle door prompt must be enabled.")
			_check(world.vehicle.body_paint_color.is_equal_approx(expected_def.default_paint_color), "Player default paint must match '%s'." % vid)

		# H8-D: Free Roam boot must have ZERO race AI opponents
		_check(world._rivals.is_empty() and world._rival_vehicle == null and world._rival_ai == null, "Free Roam boot must have zero AI rivals.")
		_check(world.get_node_or_null("RivalVehicle") == null, "No RivalVehicle node may exist during Free Roam boot.")

		# Verify no duplicate player vehicles in group
		var group_vehicles := root.get_tree().get_nodes_in_group("vehicle")
		var player_like_count := 0
		for gv in group_vehicles:
			if gv is StreetVehicle and not (gv as StreetVehicle).ai_controlled:
				player_like_count += 1
		_check(player_like_count == 1, "Expected exactly 1 non-AI player vehicle in 'vehicle' group for '%s', got %d." % [vid, player_like_count])

		# Verify RaceManager references (only player registered in Free Roam)
		if world.race_manager:
			_check(world.race_manager._vehicle == world.vehicle, "RaceManager._vehicle must reference player's '%s'." % vid)
			var player_racers := 0
			var ai_racers := 0
			for r in world.race_manager._racers:
				if bool(r.get("is_player", false)):
					player_racers += 1
					_check(r.get("vehicle") == world.vehicle, "RaceManager player racer entry must point to '%s'." % vid)
				else:
					ai_racers += 1
			_check(player_racers == 1 and ai_racers == 0, "RaceManager must register 1 player and 0 AI racers in Free Roam.")

		await _unmount_city(world, root)


func _test_custom_paint_preserved_in_city(root: Node) -> void:
	var custom_col := Color(0.14, 0.86, 0.44, 1.0)
	_save_and_reload_temp_profile("nayagarh_gt_coupe", custom_col)

	var world := await _mount_city(root, "hub")
	_check(world.vehicle != null, "Custom paint city test must spawn player vehicle.")
	if world.vehicle:
		_check(world.vehicle.vehicle_definition != null and world.vehicle.vehicle_definition.vehicle_id == "nayagarh_gt_coupe", "Custom paint vehicle must be GT Coupe.")
		_check(world.vehicle.body_paint_color.is_equal_approx(custom_col), "Player vehicle must restore custom paint color.")
		_check(world.vehicle._paint_mat != null and world.vehicle._paint_mat.albedo_color.is_equal_approx(custom_col), "Player _paint_mat must apply custom paint.")
	# Launch street race to verify AI rival paint stays independent red Sedan
	world.spawn_active_event_ai_field()
	await root.get_tree().process_frame
	if world._rival_vehicle:
		_check(world._rival_vehicle != world.vehicle, "AI rival must be distinct from player vehicle.")
		_check(world._rival_vehicle.ai_controlled, "AI rival must remain ai_controlled == true.")
		_check(world._rival_vehicle.vehicle_definition == null, "AI rival must not receive player's selected VehicleDefinition.")
		_check(world._rival_vehicle._paint_mat != null and world._rival_vehicle._paint_mat.albedo_color.is_equal_approx(Color(0.86, 0.22, 0.14, 1.0)), "AI rival paint must remain red when player uses custom paint.")
		if world.vehicle:
			_check(world.vehicle._paint_mat != world._rival_vehicle._paint_mat, "Player and AI must not share mutable _paint_mat.")
	world.clear_ai_field()
	await _unmount_city(world, root)


func _test_invalid_and_unowned_fallback_in_city(root: Node) -> void:
	PlayerProfileScript.reset_to_defaults()
	PlayerProfileScript.owned_vehicle_ids = ["vikas_street_sedan"]
	PlayerProfileScript.selected_vehicle_id = "agni_track_rs"
	PlayerProfileScript.save_profile()

	var world := await _mount_city(root, "downtown")
	_check(world.vehicle != null, "Fallback city test must spawn usable default Sedan.")
	if world.vehicle:
		_check(world.vehicle.vehicle_definition != null and world.vehicle.vehicle_definition.vehicle_id == "vikas_street_sedan", "Unowned selection must spawn default Sedan in city.")
	await _unmount_city(world, root)

	# Corrupt in-memory selected ID before city mount
	PlayerProfileScript.reset_to_defaults()
	PlayerProfileScript.selected_vehicle_id = "bogus_vehicle_id"
	var world2 := await _mount_city(root, "downtown")
	_check(world2.vehicle != null, "Corrupt selection city test must spawn usable default Sedan.")
	if world2.vehicle:
		_check(world2.vehicle.vehicle_definition != null and world2.vehicle.vehicle_definition.vehicle_id == "vikas_street_sedan", "Corrupt ID must fall back to default Sedan in city.")
	await _unmount_city(world2, root)


func _test_transactional_failure_preserves_vehicle_and_swap_cleans_old(root: Node) -> void:
	_save_and_reload_temp_profile("nayagarh_gt_coupe")
	var world := await _mount_city(root, "downtown")
	var original_car := world.vehicle
	_check(original_car != null, "Initial GT Coupe must spawn.")

	# Attempt invalid replacement with fallback disabled -> must preserve original_car
	var bad_def := VehicleDefScript.new()
	bad_def.vehicle_id = "broken"
	bad_def.display_name = "Broken"
	bad_def.vehicle_scene = null
	var fail_res := world.spawn_player_vehicle(bad_def, null, null, false)
	_check(not fail_res, "Invalid replacement without fallback must return false.")
	_check(world.vehicle == original_car and is_instance_valid(original_car), "Failed replacement must preserve existing usable vehicle.")
	_check(original_car.get_parent() == world, "Preserved vehicle must remain mounted under StreetCityWorld.")
	_check(world.race_manager._vehicle == original_car, "RaceManager._vehicle must still point to preserved vehicle.")

	# Attempt incompatible PackedScene root without fallback -> must preserve original_car
	var wrong_node := Node3D.new()
	var bad_packed := PackedScene.new()
	bad_packed.pack(wrong_node)
	wrong_node.free()
	var wrong_def := VehicleCatalogScript.find_definition("vikas_street_sedan").duplicate() as VehicleDefinition
	wrong_def.vehicle_scene = bad_packed
	var fail_res2 := world.spawn_player_vehicle(wrong_def, null, null, false)
	_check(not fail_res2, "Incompatible scene root replacement must return false.")
	_check(world.vehicle == original_car and is_instance_valid(original_car), "Failed incompatible root replacement must preserve existing vehicle.")

	# Valid transactional replacement -> swaps to Track RS and cleans old car
	var track_def := VehicleCatalogScript.find_definition("agni_track_rs")
	var custom_col := Color(0.95, 0.55, 0.12, 1.0)
	var swap_ok := world.spawn_player_vehicle(track_def, custom_col, null, true)
	_check(swap_ok, "Valid transactional replacement to Track RS should succeed.")
	await root.get_tree().process_frame

	_check(world.vehicle != null and world.vehicle != original_car, "world.vehicle must update to new Track RS.")
	_check(not is_instance_valid(original_car), "Old replaced player vehicle must be freed cleanly.")
	if world.vehicle:
		_check(world.vehicle.name == "StreetVehicle", "Replaced player vehicle must keep 'StreetVehicle' node name.")
		_check(world.vehicle.vehicle_definition == track_def, "Replaced player vehicle must use Track RS definition.")
		_check(world.vehicle.body_paint_color.is_equal_approx(custom_col), "Replaced player vehicle must apply custom paint.")
	_check(world.race_manager._vehicle == world.vehicle, "RaceManager must update _vehicle on replacement.")

	var non_ai_count := 0
	for gv in root.get_tree().get_nodes_in_group("vehicle"):
		if gv is StreetVehicle and not (gv as StreetVehicle).ai_controlled:
			non_ai_count += 1
	_check(non_ai_count == 1, "No duplicate player vehicle may remain after replacement (got %d)." % non_ai_count)

	await _unmount_city(world, root)


func _test_race_lifecycle_with_selected_track_rs(root: Node) -> void:
	_save_and_reload_temp_profile("agni_track_rs")
	var world := await _mount_city(root, "downtown")
	var car := world.vehicle
	var rm := world.race_manager
	_check(car != null and rm != null, "Race regression requires valid vehicle and RaceManager.")
	if car == null or rm == null:
		await _unmount_city(world, root)
		return

	# Enter vehicle as player
	car.enter_vehicle(world.player)
	_check(car.is_occupied, "Player must be able to enter spawned Track RS.")
	_check(car.cam != null and car.cam.current, "Player Track RS camera must become current on enter.")
	_check(car.drive_hud != null and car.drive_hud.visible, "Player Track RS DrivingHUD must become visible on enter.")
	_check(not world.player.visible, "Player character must hide when inside Track RS.")

	# Start race (H8-D: spawns AI field on START RACE)
	world.spawn_active_event_ai_field()
	_check(rm.start_race(), "RaceManager.start_race() must succeed with spawned Track RS.")
	_check(rm.state == RaceManagerScript.RaceState.COUNTDOWN, "Race state must enter COUNTDOWN.")
	_check(car.race_controls_locked, "Player Track RS controls must lock during countdown.")
	_check(world._rival_vehicle != null and world._rival_vehicle.ai_controlled, "AI rival must spawn on race start independently of Track RS.")

	# Begin racing and cross checkpoint 0 with Track RS body
	rm._begin_racing()
	_check(rm.state == RaceManagerScript.RaceState.RACING, "Race state must enter RACING.")
	_check(not car.race_controls_locked, "Player Track RS controls must unlock when racing begins.")
	_check(world._rival_ai != null and world._rival_ai.active, "AI rival controller must activate when racing begins.")

	rm._on_gate_triggered(rm._checkpoints[0], car)
	_check(rm.next_checkpoint_idx == 1, "Crossing CP 1 with spawned Track RS must advance next_checkpoint_idx to 1.")

	# Wrong checkpoint should not advance
	rm._on_gate_triggered(rm._checkpoints[2], car)
	_check(rm.next_checkpoint_idx == 1, "Wrong checkpoint must not advance progression.")

	# Restart race
	_check(rm.restart_race(), "RaceManager.restart_race() must succeed with Track RS.")
	_check(rm.state == RaceManagerScript.RaceState.COUNTDOWN, "Restart must enter COUNTDOWN.")
	_check(rm.next_checkpoint_idx == 0 and rm.current_lap == 1, "Restart must reset lap and checkpoint counters.")

	# Finish race
	rm._begin_racing()
	rm.current_lap = rm.race_definition.total_laps
	rm.next_checkpoint_idx = rm._checkpoints.size()
	rm._racers[0]["current_lap"] = rm.race_definition.total_laps
	rm._racers[0]["next_checkpoint_idx"] = rm._checkpoints.size()
	rm._on_gate_triggered(rm._start_gate, car)
	_check(rm.state == RaceManagerScript.RaceState.COMPLETED, "Finish crossing with Track RS must complete race.")
	_check(world.race_hud != null and world.race_hud.results_overlay.visible, "RaceHUD results overlay must appear on finish.")
	await root.get_tree().process_frame

	# Abort back to free roam and exit Track RS (H8-D: AI rival despawns on return to IDLE)
	if world.race_hud:
		world.race_hud.hide_results()
	rm.abort_to_free_roam()
	await root.get_tree().process_frame
	_check(rm.state == RaceManagerScript.RaceState.IDLE, "Abort to free roam must return RaceManager to IDLE.")
	_check(world._rivals.is_empty() and world._rival_vehicle == null and world.get_node_or_null("RivalVehicle") == null, "Abort to free roam must despawn race AI rivals.")
	car._forward_speed = 0.0
	_check(car.attempt_exit(), "Player must be able to exit spawned Track RS after race.")
	_check(not car.is_occupied and world.player.visible and world.player.control_enabled, "Player must be restored on foot after exiting Track RS.")

	await _unmount_city(world, root)


func _test_w29_camera_mode_cycling(root: Node) -> void:
	_save_and_reload_temp_profile("vikas_street_sedan")
	var world := await _mount_city(root, "downtown")
	var car: StreetVehicle = world.vehicle
	_check(car != null, "W2.9 camera test requires spawned player vehicle.")
	if car == null:
		await _unmount_city(world, root)
		return

	# Default newly spawned vehicle starts in Standard Chase (0).
	_check(car.get_camera_mode() == StreetVehicle.CameraMode.CHASE_STANDARD, "New vehicle defaults to Standard Chase (0).")
	_check(car.get_camera_mode_name() == "Standard Chase", "Default camera mode name is Standard Chase.")

	# J1-A: Golden Dusk default atmosphere, HUD [C] Cam / [L] Dusk hints, and camera_mode_changed wiring.
	_check(world.lighting != null and int(world.lighting.current_preset) == 1, "City boots in Golden Dusk (Preset.SUNSET = 1) by default (J1-A).")
	_check(world.city_hud != null and world.city_hud.lighting_lbl != null and world.city_hud.lighting_lbl.text.contains("[C] Cam"), "HUD hints include [C] Cam (J1-A).")
	_check(world.city_hud != null and world.city_hud.lighting_lbl != null and world.city_hud.lighting_lbl.text.contains("[L] Dusk"), "HUD hints display [L] Dusk by default (J1-A).")
	_check(car.camera_mode_changed.is_connected(world._on_vehicle_camera_mode_changed), "StreetCityWorld connects player vehicle camera_mode_changed (J1-A).")

	# C key ignored while unoccupied.
	var ev_c := InputEventKey.new()
	ev_c.keycode = KEY_C
	ev_c.pressed = true
	ev_c.echo = false
	car._unhandled_input(ev_c)
	_check(car.get_camera_mode() == 0, "C key ignored while vehicle is unoccupied.")

	# On-foot crouch via KEY_C still works (InputMap untouched).
	_check(InputMap.has_action("crouch"), "On-foot crouch action remains registered.")
	if world.player != null and not world.player.is_crouching:
		world.player.set_crouching(true)
		_check(world.player.is_crouching, "On-foot crouch remains functional.")
		world.player.set_crouching(false)

	# Enter vehicle and track emitted signal.
	var emitted: Array = []
	var cb := func(idx: int, nm: String): emitted.append([idx, nm])
	car.camera_mode_changed.connect(cb)
	car.enter_vehicle(world.player)
	await root.get_tree().physics_frame

	# Cycle 0 -> 1 (Close) -> 2 (Wide) -> 0 (Standard)
	car._unhandled_input(ev_c)
	_check(car.get_camera_mode() == StreetVehicle.CameraMode.CHASE_CLOSE, "First C press selects Close Chase (1).")
	_check(world.city_hud != null and world.city_hud.notice_lbl != null and world.city_hud.notice_lbl.text == "CAMERA // Close Chase", "C press shows live CAMERA // Close Chase HUD notice (J1-A).")
	# Confirm smooth transition (spring length does not snap instantaneously).
	var len_after_switch := car.cam_spring.spring_length
	_check(len_after_switch > 3.5 and len_after_switch <= 4.81, "Close Chase transition interpolates smoothly without snapping.")

	# Key echo event must be ignored.
	var ev_c_echo := InputEventKey.new()
	ev_c_echo.keycode = KEY_C
	ev_c_echo.pressed = true
	ev_c_echo.echo = true
	car._unhandled_input(ev_c_echo)
	_check(car.get_camera_mode() == StreetVehicle.CameraMode.CHASE_CLOSE, "Repeated C key echo does not cycle camera mode.")

	# Advance physics frames to confirm convergence toward Close Chase targets.
	for _i in range(45):
		car._update_camera(1.0 / 60.0)
	_check(absf(car.cam_spring.spring_length - 3.5) < 0.25, "Close Chase spring length converges toward 3.5 m.")
	_check(absf(car.cam.fov - 66.0) < 0.8, "Close Chase base FOV converges toward 66 deg.")
	_check(absf(car.cam_pivot.rotation.x - (-0.14)) < 0.03, "Close Chase base pitch converges toward -0.14.")

	# Cycle to Wide Chase (2).
	car._unhandled_input(ev_c)
	_check(car.get_camera_mode() == StreetVehicle.CameraMode.CHASE_WIDE, "Second C press selects Wide Chase (2).")
	for _i in range(60):
		car._update_camera(1.0 / 60.0)
	_check(absf(car.cam_spring.spring_length - 6.6) < 0.35, "Wide Chase spring length converges toward 6.6 m.")
	_check(absf(car.cam.fov - 62.0) < 0.8, "Wide Chase base FOV converges toward 62 deg.")
	_check(absf(car.cam_pivot.rotation.x - (-0.22)) < 0.03, "Wide Chase base pitch converges toward -0.22.")

	# Auto-recenter returns pitch to active preset's base pitch (-0.22 for Wide Chase).
	car._orbit_yaw_offset = 0.85
	car._orbit_pitch = -0.45
	car._mouse_look_idle_time = 2.0
	car._forward_speed = 12.0
	for _i in range(90):
		car._update_camera(1.0 / 60.0)
	_check(absf(car._orbit_yaw_offset) < 0.15, "Auto-recenter clears yaw orbit offset in Wide Chase.")
	_check(absf(car._orbit_pitch - (-0.22)) < 0.05, "Auto-recenter returns pitch to Wide Chase base pitch (-0.22).")
	car._forward_speed = 0.0

	# Selected mode (Wide Chase) persists through reset_motion_and_camera_at and vehicle exit/re-entry.
	car._orbit_yaw_offset = 0.9
	car._orbit_pitch = -0.5
	car.reset_motion_and_camera_at(Transform3D(Basis(Vector3.UP, 0.4), car.global_position))
	_check(car.get_camera_mode() == StreetVehicle.CameraMode.CHASE_WIDE, "reset_motion_and_camera_at preserves selected Wide Chase mode.")
	_check(is_equal_approx(car._orbit_yaw_offset, 0.0) and is_equal_approx(car._orbit_pitch, -0.22), "reset_motion_and_camera_at clears stale orbit to Wide Chase base pitch.")

	car._last_toggle_time = -10.0
	var exited := car.attempt_exit()
	_check(exited and not car.is_occupied, "Player exits vehicle cleanly before re-entry test.")
	car._last_toggle_time = -10.0
	car.enter_vehicle(world.player)
	_check(car.is_occupied and car.get_camera_mode() == StreetVehicle.CameraMode.CHASE_WIDE, "Vehicle exit/re-entry preserves selected Wide Chase mode.")

	# Obstruction check in Wide Chase: place a blocking wall 2.2 m behind car.
	var wall := StaticBody3D.new()
	var wshape := CollisionShape3D.new()
	var wbox := BoxShape3D.new()
	wbox.size = Vector3(6.0, 4.0, 0.4)
	wshape.shape = wbox
	wall.add_child(wshape)
	world.add_child(wall)
	wall.global_position = car.global_position + car.global_transform.basis.z * 2.2 + Vector3(0.0, 1.5, 0.0)
	await root.get_tree().physics_frame
	await root.get_tree().physics_frame
	for _i in range(30):
		car._update_camera_obstruction(1.0 / 60.0)
	_check(car.cam_spring.spring_length <= 2.3 and car.cam_spring.spring_length >= StreetVehicle.MIN_SPRING_LENGTH, "Wide Chase respects wall obstruction raycast down to MIN_SPRING_LENGTH.")
	wall.free()

	# Ignored while paused.
	root.get_tree().paused = true
	car._unhandled_input(ev_c)
	root.get_tree().paused = false
	_check(car.get_camera_mode() == StreetVehicle.CameraMode.CHASE_WIDE, "C key ignored while paused.")

	# Cycle wraps back to Standard Chase (0).
	car._unhandled_input(ev_c)
	_check(car.get_camera_mode() == StreetVehicle.CameraMode.CHASE_STANDARD, "Third C press wraps back to Standard Chase (0).")
	_check(emitted.size() == 3, "camera_mode_changed emitted exactly 3 times for 0->1->2->0.")

	# Ignored for AI and Showcase vehicles.
	var ai_car := StreetVehicle.new()
	ai_car.ai_controlled = true
	_check(ai_car.get_camera_mode() == 0, "AI vehicle starts in Standard Chase.")
	ai_car._unhandled_input(ev_c)
	_check(ai_car.get_camera_mode() == 0, "C key ignored on AI vehicle.")
	ai_car.free()

	car.camera_mode_changed.disconnect(cb)
	await _unmount_city(world, root)
