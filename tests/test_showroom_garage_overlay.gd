extends RefCounted
## Regression tests for Phase H2-D.3: Open-World Showroom & Garage Overlay.

const STREET_CITY_SCENE := preload("res://game/world/street_city.tscn")
const GAME_MAIN_SCENE := preload("res://game/core/main.tscn")
const SHOWROOM_ENTRANCE_SCRIPT := preload("res://game/world/showroom_entrance.gd")
const GARAGE_SCREEN_SCRIPT := preload("res://game/ui/garage_screen.gd")

const TEST_PROFILE_PATH := "user://test_h2d3_player_profile.cfg"

var _passed := 0
var _failed := 0
var _errors: Array[String] = []


func _check(cond: bool, msg: String) -> void:
	if cond:
		_passed += 1
	else:
		_failed += 1
		_errors.append(msg)


func _cleanup_temp_profile() -> void:
	if FileAccess.file_exists(TEST_PROFILE_PATH):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(TEST_PROFILE_PATH))


func _reset_temp_profile(selected_id: String = "vikas_street_sedan", paint: Color = Color(0.10, 0.38, 0.88)) -> void:
	_cleanup_temp_profile()
	VehicleCatalog.reset_to_default_catalog()
	PlayerProfile.reset_to_defaults()
	PlayerProfile.select_vehicle(selected_id)
	PlayerProfile.set_vehicle_paint(selected_id, paint)
	PlayerProfile.save_to_path(TEST_PROFILE_PATH)
	PlayerProfile.load_from_path(TEST_PROFILE_PATH)


func _mount_city(root: Window, district_id: String = "hub") -> Node:
	var world: Node = STREET_CITY_SCENE.instantiate()
	world.set_initial_district(district_id)
	root.add_child(world)
	await root.get_tree().process_frame
	await root.get_tree().physics_frame
	await root.get_tree().process_frame
	return world


func _unmount_city(root: Window, world: Node) -> void:
	if world != null and is_instance_valid(world):
		world.free()
	root.get_tree().paused = false
	await root.get_tree().process_frame
	await root.get_tree().process_frame


func _count_player_vehicles(world: Node) -> Array[Node]:
	var result: Array[Node] = []
	for child in world.get_children():
		if child is StreetVehicle and not bool(child.get("ai_controlled")):
			result.append(child)
	return result


func _find_overlay_garages(root: Window) -> Array[Node]:
	var found: Array[Node] = []
	_collect_by_script(root, GARAGE_SCREEN_SCRIPT, found)
	return found


func _collect_by_script(node: Node, target_script: Script, out: Array[Node]) -> void:
	if node == null or not is_instance_valid(node):
		return
	if node.get_script() == target_script:
		out.append(node)
	for child in node.get_children():
		_collect_by_script(child, target_script, out)


func run(root: Window) -> Dictionary:
	_passed = 0
	_failed = 0
	_errors.clear()

	await _test_showroom_entrance_detection_and_prompt(root)
	await _test_opening_guards(root)
	await _test_overlay_suspension_and_cancel_preserves_state(root)
	await _test_confirm_replaces_vehicle_and_updates_race_manager(root)
	await _test_failed_replacement_rollback_preserves_existing_vehicle(root)
	await _test_repeated_open_close_cycles_no_duplicates_or_leaks(root)
	await _test_world_teardown_while_garage_open_unpauses(root)
	await _test_game_main_app_state_sync_preserves_world(root)

	VehicleCatalog.reset_to_default_catalog()
	PlayerProfile.reset_to_defaults()
	_cleanup_temp_profile()
	root.get_tree().paused = false

	return {
		"suite": "ShowroomGarageH2D3",
		"passed": _passed,
		"failed": _failed,
		"errors": _errors,
	}


func _test_showroom_entrance_detection_and_prompt(root: Window) -> void:
	_reset_temp_profile("vikas_street_sedan")
	var world := await _mount_city(root, "hub")

	var entrance = world.get_showroom_entrance()
	_check(entrance != null and is_instance_valid(entrance), "Showroom entrance should exist under StreetCityWorld")
	if entrance != null:
		_check(
			entrance.global_position.distance_to(Vector3(12.5, 0.14, -85.0)) < 0.05,
			"Showroom entrance should be positioned at (12.5, 0.14, -85.0)"
		)
		var interactable = entrance.get_interactable()
		_check(interactable != null, "Showroom entrance should expose a StreetInteractable")
		if interactable != null:
			_check(interactable.collision_layer == 2, "Showroom interactable must use collision_layer 2")
			_check(interactable.prompt_text == "Open Garage", "Showroom interactable prompt should be 'Open Garage'")

			var player := world.get_node_or_null("StreetPlayer")
			_check(player != null, "StreetPlayer should exist in StreetCityWorld")
			if player != null:
				if world.streamer and world.streamer.has_method("force_update_streaming"):
					world.streamer.force_update_streaming(entrance.global_position)
				player.global_position = Vector3(12.5, 1.05, -83.8)
				player.velocity = Vector3.ZERO
				if player.model:
					player.model.rotation.y = 0.0
				await root.get_tree().physics_frame
				await root.get_tree().physics_frame
				await root.get_tree().process_frame
				player._update_interactable()
				_check(player.current_interactable == interactable, "On-foot StreetPlayer near entrance should detect Open Garage interactable")
				_check(player.prompt_label != null and player.prompt_label.text == "[E] Open Garage", "StreetPlayer prompt should show '[E] Open Garage'")
				interactable.interact(player)
				await root.get_tree().process_frame
				_check(world.is_garage_open(), "Triggering showroom interactable on foot should open Garage overlay")
				world.close_showroom_garage()
				await root.get_tree().process_frame

	await _unmount_city(root, world)


func _test_opening_guards(root: Window) -> void:
	_reset_temp_profile("vikas_street_sedan")
	var world := await _mount_city(root, "hub")

	var player := world.get_node_or_null("StreetPlayer")
	var car = world.vehicle
	var race_mgr = world.get_node_or_null("RaceManager")
	var pause_menu = world.get_node_or_null("UI/StreetPauseMenu")
	var world_map = world.get_node_or_null("UI/WorldMapOverlay")

	# Guard 1: Reject while driving.
	if player != null and car != null:
		car.enter_vehicle(player)
		await root.get_tree().process_frame
		_check(bool(car.is_occupied), "Precondition: vehicle should be occupied")
		_check(not world.open_showroom_garage(), "open_showroom_garage() must reject while player is driving")
		_check(not world.is_garage_open(), "Garage must remain closed when rejected while driving")
		car.attempt_exit()
		await root.get_tree().process_frame

	# Guard 2: Reject during active race (RACING / COUNTDOWN), even if checked on foot.
	if race_mgr != null and player != null and car != null:
		car.enter_vehicle(player)
		await root.get_tree().process_frame
		_check(race_mgr.start_race(), "Precondition: RaceManager.start_race() should succeed while inside vehicle")
		car.attempt_exit()
		await root.get_tree().process_frame
		_check(race_mgr.is_race_active(), "Precondition: RaceManager should be active")
		_check(not world.open_showroom_garage(), "open_showroom_garage() must reject during active race")
		race_mgr.abort_to_free_roam()
		await root.get_tree().process_frame

	# Guard 3: Reject while Pause Menu is open.
	if pause_menu != null:
		pause_menu.open_pause()
		await root.get_tree().process_frame
		_check(not world.open_showroom_garage(), "open_showroom_garage() must reject while Pause Menu is open")
		pause_menu.close_pause()
		await root.get_tree().process_frame

	# Guard 4: Reject while WorldMapOverlay is open.
	if world_map != null:
		world_map.open_map()
		await root.get_tree().process_frame
		_check(not world.open_showroom_garage(), "open_showroom_garage() must reject while WorldMapOverlay is open")
		world_map.close_map()
		await root.get_tree().process_frame

	# Guard 5: COMPLETED race hides results and aborts to IDLE before opening.
	if race_mgr != null and player != null and car != null:
		car.enter_vehicle(player)
		await root.get_tree().process_frame
		race_mgr._start_cooldown_until_ms = 0
		_check(race_mgr.start_race(), "Precondition: RaceManager should start before setting COMPLETED")
		car.attempt_exit()
		await root.get_tree().process_frame
		race_mgr.state = race_mgr.RaceState.COMPLETED
		var race_hud = world.get_node_or_null("UI/RaceHUD")
		if race_hud != null and race_hud.has_method("show_results"):
			race_hud.show_results({"total_time": 12.5, "best_lap": 6.2, "player_rank": 1, "total_racers": 2})
			await root.get_tree().process_frame
		_check(world.open_showroom_garage(), "open_showroom_garage() should allow opening from COMPLETED race state")
		_check(race_mgr.state == race_mgr.RaceState.IDLE, "Opening Garage from COMPLETED race should return RaceManager to IDLE")
		_check(world.is_garage_open(), "Garage should be open after COMPLETED race transition")

		# Guard 6: Reject when Garage is already open.
		_check(not world.open_showroom_garage(), "open_showroom_garage() must reject when already open")

		world.close_showroom_garage()
		await root.get_tree().process_frame

		# Guard 7: Immediate reopen within cooldown must be blocked.
		_check(not world.open_showroom_garage(), "open_showroom_garage() must block immediate reopen inside 400ms cooldown")

	await _unmount_city(root, world)


func _test_overlay_suspension_and_cancel_preserves_state(root: Window) -> void:
	_reset_temp_profile("vikas_street_sedan", Color(0.10, 0.38, 0.88))
	var world := await _mount_city(root, "hub")

	var player := world.get_node_or_null("StreetPlayer")
	var car_before = world.vehicle
	var car_pos_before: Vector3 = car_before.global_position
	var ai_before = world.get_node_or_null("RivalVehicle")
	var race_mgr = world.get_node_or_null("RaceManager")
	var shared_hud = world.get_node_or_null("UI/SharedCityHUD")
	var minimap_hud = world.get_node_or_null("UI/MinimapHUD")
	var pause_menu = world.get_node_or_null("UI/StreetPauseMenu")
	var world_map = world.get_node_or_null("UI/WorldMapOverlay")

	# Set an active GPS waypoint to verify preservation across open/cancel.
	_check(world.set_waypoint("Downtown Ave", Vector3(-5.8, 0.02, 16.0)), "Should set active GPS waypoint")
	_check(bool(world._wp_active), "Precondition: GPS waypoint active")

	_check(world.open_showroom_garage(), "Should open showroom garage overlay")
	await root.get_tree().process_frame

	_check(world.is_garage_open(), "is_garage_open() should be true")
	_check(root.get_tree().paused, "SceneTree should be paused while Garage overlay is open")
	_check(world._garage_overlay_layer != null and world._garage_overlay_layer.layer == 50, "Garage overlay CanvasLayer should be at layer 50")
	_check(world._garage_overlay_layer.process_mode == Node.PROCESS_MODE_ALWAYS, "Garage overlay CanvasLayer must use PROCESS_MODE_ALWAYS")
	_check(world._garage_screen != null and world._garage_screen.back_btn.text == "RETURN TO CITY [ESC]", "City Garage overlay back button text should read RETURN TO CITY [ESC]")
	if shared_hud != null:
		_check(not shared_hud.visible, "SharedCityHUD should be hidden while Garage overlay is open")
	if minimap_hud != null:
		_check(not minimap_hud.visible, "MinimapHUD should be hidden while Garage overlay is open")
	if pause_menu != null:
		_check(pause_menu.process_mode == Node.PROCESS_MODE_DISABLED, "StreetPauseMenu processing must be disabled while Garage overlay is open")
	if world_map != null:
		_check(world_map.process_mode == Node.PROCESS_MODE_DISABLED, "WorldMapOverlay processing must be disabled while Garage overlay is open")
	if player != null:
		_check(not bool(player.control_enabled), "StreetPlayer control must be disabled while Garage overlay is open")

	# Preview another vehicle without confirming, then trigger Esc (ui_cancel) via Viewport input pipeline.
	if world._garage_screen != null:
		_check(world._garage_screen.select_preview_by_id("agni_track_rs"), "Garage should allow previewing agni_track_rs before cancel")
		var cancel_ev := InputEventAction.new()
		cancel_ev.action = "ui_cancel"
		cancel_ev.pressed = true
		root.push_input(cancel_ev)

	await root.get_tree().process_frame
	await root.get_tree().process_frame

	_check(not world.is_garage_open(), "Esc/ui_cancel inside Garage should close the overlay")
	_check(not root.get_tree().paused, "SceneTree should be unpaused after closing Garage")
	_check(pause_menu == null or not bool(pause_menu.is_open), "Esc inside Garage must not open StreetPauseMenu")
	_check(pause_menu == null or pause_menu.process_mode == Node.PROCESS_MODE_ALWAYS, "StreetPauseMenu process_mode should be restored to ALWAYS")
	_check(world_map == null or world_map.process_mode == Node.PROCESS_MODE_ALWAYS, "WorldMapOverlay process_mode should be restored to ALWAYS")
	_check(shared_hud == null or shared_hud.visible, "SharedCityHUD should be visible after closing Garage")
	_check(minimap_hud == null or minimap_hud.visible, "MinimapHUD should be visible after closing Garage")
	_check(player == null or bool(player.control_enabled), "StreetPlayer control should be restored after closing Garage")

	# Cancel must preserve exact car instance, world position, AI, RaceManager ref, and GPS.
	_check(world.vehicle == car_before, "Cancelling Garage must keep exact same player vehicle instance")
	_check(is_instance_valid(car_before) and car_before.global_position.distance_to(car_pos_before) < 0.05, "Cancelling Garage must not move the player vehicle")
	_check(world.get_node_or_null("RivalVehicle") == ai_before, "Cancelling Garage must keep AI rival untouched")
	_check(race_mgr != null and race_mgr._vehicle == car_before, "RaceManager player reference must stay bound to existing vehicle after cancel")
	_check(bool(world._wp_active) and world._wp_name == "Downtown Ave", "Cancelling Garage must preserve active GPS waypoint")
	_check(_count_player_vehicles(world).size() == 1, "Exactly one player vehicle must exist after cancel")

	await _unmount_city(root, world)


func _test_confirm_replaces_vehicle_and_updates_race_manager(root: Window) -> void:
	_reset_temp_profile("vikas_street_sedan", Color(0.10, 0.38, 0.88))
	var world := await _mount_city(root, "hub")

	var old_car = world.vehicle
	var ai_car = world.get_node_or_null("RivalVehicle")
	var race_mgr = world.get_node_or_null("RaceManager")
	var streamer_node = world.streamer
	var chunk_count_before: int = streamer_node.get_child_count() if streamer_node != null else 0

	_check(world.open_showroom_garage(), "Should open Garage for confirmation test")
	await root.get_tree().process_frame

	var garage = world._garage_screen
	_check(garage != null, "GarageScreen should be mounted inside overlay")
	if garage != null:
		_check(garage.select_preview_by_id("nayagarh_gt_coupe"), "Garage should select nayagarh_gt_coupe")
		_check(garage.confirm_selection(), "Garage should confirm nayagarh_gt_coupe")
		garage.back_btn.pressed.emit()

	await root.get_tree().process_frame
	await root.get_tree().process_frame

	_check(not world.is_garage_open(), "Returning to city after confirmation should close Garage overlay")
	_check(not root.get_tree().paused, "SceneTree should unpause after confirming selection")

	var new_car = world.vehicle
	_check(new_car != null and is_instance_valid(new_car), "Replacement vehicle must be valid")
	_check(new_car != old_car, "Confirmed vehicle change must replace the previous player vehicle")
	_check(not is_instance_valid(old_car), "Old player vehicle should be queued-free and destroyed")
	_check(
		new_car != null and new_car.global_position.distance_to(Vector3(6.6, 0.02, -85.0)) < 0.1,
		"Replacement vehicle must be delivered to Surya Motors delivery bay (6.6, 0.02, -85.0)"
	)
	_check(new_car != null and new_car.name == &"StreetVehicle", "Replacement node must retain StreetVehicle name")
	_check(new_car != null and new_car.get("vehicle_definition") != null and new_car.vehicle_definition.vehicle_id == "nayagarh_gt_coupe", "Replacement vehicle must carry nayagarh_gt_coupe definition")
	_check(ai_car != null and is_instance_valid(ai_car) and world.get_node_or_null("RivalVehicle") == ai_car, "AI rival instance must remain alive and independent")
	_check(ai_car != null and ai_car.scene_file_path == "res://game/vehicles/street_vehicle.tscn" and bool(ai_car.ai_controlled), "AI rival must remain independent original street_vehicle.tscn")
	_check(race_mgr != null and race_mgr._vehicle == new_car, "RaceManager._vehicle must update to replacement player vehicle")
	_check(race_mgr != null and race_mgr._racers.size() >= 2 and race_mgr._racers[0].get("vehicle") == new_car, "RaceManager player racer entry must point to replacement player vehicle")
	_check(_count_player_vehicles(world).size() == 1, "Only one player vehicle should exist after replacement")
	if streamer_node != null:
		_check(streamer_node.get_child_count() == chunk_count_before, "City chunks must stay preserved across Garage overlay cycle")

	await _unmount_city(root, world)


func _test_failed_replacement_rollback_preserves_existing_vehicle(root: Window) -> void:
	_reset_temp_profile("vikas_street_sedan", Color(0.10, 0.38, 0.88))
	var world := await _mount_city(root, "hub")

	var existing_car = world.vehicle
	var race_mgr = world.get_node_or_null("RaceManager")

	_check(world.open_showroom_garage(), "Should open Garage for failure rollback test")
	await root.get_tree().process_frame

	var broken_def := VehicleCatalog.find_definition("agni_track_rs")
	var saved_scene: PackedScene = broken_def.vehicle_scene if broken_def != null else null
	var garage = world._garage_screen
	if garage != null:
		_check(garage.select_preview_by_id("agni_track_rs"), "Garage should select agni_track_rs before fault injection")
		_check(garage.confirm_selection(), "Garage confirm updates PlayerProfile to agni_track_rs")
		# Force catalog entry's vehicle_scene to null right before returning to city so delivery spawn fails.
		if broken_def != null:
			broken_def.vehicle_scene = null
		garage.back_btn.pressed.emit()

	await root.get_tree().process_frame
	await root.get_tree().process_frame

	if broken_def != null:
		broken_def.vehicle_scene = saved_scene

	_check(not world.is_garage_open(), "Garage should close even when world replacement fails")
	_check(not root.get_tree().paused, "SceneTree should unpause even when world replacement fails")
	_check(is_instance_valid(existing_car) and world.vehicle == existing_car, "Failed replacement must preserve the existing usable player vehicle")
	_check(race_mgr != null and race_mgr._vehicle == existing_car, "RaceManager must still reference the preserved vehicle after failed replacement")
	_check(_count_player_vehicles(world).size() == 1, "Failed replacement must not leave duplicate vehicles")

	VehicleCatalog.reset_to_default_catalog()
	await _unmount_city(root, world)


func _test_repeated_open_close_cycles_no_duplicates_or_leaks(root: Window) -> void:
	_reset_temp_profile("vikas_street_sedan")
	var world := await _mount_city(root, "hub")

	var sequence := ["nayagarh_gt_coupe", "agni_track_rs", "vikas_street_sedan"]
	for vid in sequence:
		world._garage_reopen_cooldown_until_ms = 0
		_check(world.open_showroom_garage(), "Should reopen Garage for %s" % vid)
		await root.get_tree().process_frame
		_check(world._garage_screen != null and world._garage_screen.select_preview_by_id(vid), "Should preview %s" % vid)
		_check(world._garage_screen != null and world._garage_screen.confirm_selection(), "Should confirm %s" % vid)
		if world._garage_screen != null:
			world._garage_screen.back_btn.pressed.emit()
		await root.get_tree().process_frame
		await root.get_tree().process_frame
		_check(world.vehicle != null and world.vehicle.vehicle_definition.vehicle_id == vid, "Cycle should leave player in %s" % vid)
		_check(_count_player_vehicles(world).size() == 1, "No duplicate player vehicles during cycle %s" % vid)
		_check(_find_overlay_garages(root).size() == 0, "No leaked GarageScreen nodes after closing cycle %s" % vid)

	# Also run 2 cancel cycles in a row.
	for i in 2:
		world._garage_reopen_cooldown_until_ms = 0
		_check(world.open_showroom_garage(), "Should open Garage for cancel cycle %d" % i)
		await root.get_tree().process_frame
		world.close_showroom_garage()
		await root.get_tree().process_frame
		_check(_find_overlay_garages(root).size() == 0, "No leaked GarageScreen after cancel cycle %d" % i)

	await _unmount_city(root, world)


func _test_world_teardown_while_garage_open_unpauses(root: Window) -> void:
	_reset_temp_profile("vikas_street_sedan")
	var world := await _mount_city(root, "hub")

	_check(world.open_showroom_garage(), "Should open Garage before teardown test")
	await root.get_tree().process_frame
	_check(root.get_tree().paused, "Tree should be paused before world teardown")

	world.free()
	await root.get_tree().process_frame
	_check(not root.get_tree().paused, "World teardown while Garage overlay is open must unpause SceneTree")
	_check(_find_overlay_garages(root).size() == 0, "World teardown must clean up overlay GarageScreen")


func _test_game_main_app_state_sync_preserves_world(root: Window) -> void:
	_reset_temp_profile("vikas_street_sedan")
	var main_node: Node = GAME_MAIN_SCENE.instantiate()
	root.add_child(main_node)
	await root.get_tree().process_frame

	main_node.enter_street_city("hub")
	await root.get_tree().process_frame
	await root.get_tree().physics_frame
	await root.get_tree().process_frame

	var world_instance: Node = main_node._active_child
	_check(world_instance != null and is_instance_valid(world_instance), "GameMain should instantiate StreetCityWorld")
	_check(main_node.current_state == main_node.AppState.STREET_CITY, "GameMain state should be STREET_CITY")

	if world_instance != null:
		_check(world_instance.open_showroom_garage(), "Opening Garage from GameMain-hosted city should succeed")
		await root.get_tree().process_frame
		_check(main_node.current_state == main_node.AppState.GARAGE, "GameMain AppState should reflect GARAGE while overlay is open")
		_check(main_node._active_child == world_instance, "GameMain must keep StreetCityWorld alive while Garage overlay is open")

		world_instance.close_showroom_garage()
		await root.get_tree().process_frame
		_check(main_node.current_state == main_node.AppState.STREET_CITY, "GameMain AppState should restore STREET_CITY after Garage closes")
		_check(main_node._active_child == world_instance, "GameMain must keep exact same StreetCityWorld instance after Garage closes")

	main_node.free()
	root.get_tree().paused = false
	await root.get_tree().process_frame
	await root.get_tree().process_frame
