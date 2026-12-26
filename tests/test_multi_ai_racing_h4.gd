## Automated H4.1 & H4.2 test suite:
## Multi-AI racing (up to 7 AI + player = 8 cars), AIDriverProfile personalities,
## side-by-side awareness, elevation-safe recovery, DNF sorting, intelligent streaming
## anchor policy, RaceEventRegistry, event switching, HUD/map multi-rival support.
extends RefCounted

const StreetCityWorldScene := preload("res://game/world/street_city.tscn")
const AIDriverProfile := preload("res://game/race/ai_driver_profile.gd")
const RaceEventRegistry := preload("res://game/race/race_event_registry.gd")
const RaceEventDefinition := preload("res://game/race/race_event_definition.gd")
const RaceManagerScript := preload("res://game/race/race_manager.gd")
const RaceDefScript := preload("res://game/race/race_definition.gd")
const RaceAIScript := preload("res://game/race/race_ai_controller.gd")
const PlayerProfileScript := preload("res://game/core/player_profile.gd")
const VehicleCatalogScript := preload("res://game/vehicles/vehicle_catalog.gd")
const StreetInputScript := preload("res://game/core/street_input.gd")

const TEST_PROFILE_PATH := "user://test_h4_multi_ai_profile.cfg"

var _passed: int = 0
var _failed: int = 0
var _errors: Array[String] = []


func run(root: Node) -> Dictionary:
	_passed = 0
	_failed = 0
	_errors.clear()

	_cleanup_temp_profile()
	PlayerProfileScript.reset_to_defaults()
	VehicleCatalogScript.reset_to_default_catalog()
	StreetInputScript.clear_all_virtual_sources()

	_test_ai_driver_profiles()
	_test_event_registry()
	await _test_multi_ai_full_grid_standings_dnf_and_anchors(root)
	await _test_event_transition_vehicle_reset(root)
	await _test_auto_dnf_and_finish_grace_lifecycle(root)
	await _test_post_finish_clearance_lifecycle(root)
	await _test_elevation_safe_ai_recovery_and_whiskers(root)
	await _test_event_switching_and_hud_maps(root)

	StreetInputScript.clear_all_virtual_sources()
	_cleanup_temp_profile()
	PlayerProfileScript.reset_to_defaults()
	VehicleCatalogScript.reset_to_default_catalog()

	return {
		"suite": "MultiAIRacingH4",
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
	if FileAccess.file_exists(TEST_PROFILE_PATH):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(TEST_PROFILE_PATH))


func _mount_city(root: Node, district: String = "downtown"):
	PlayerProfileScript.reset_to_defaults()
	PlayerProfileScript.select_vehicle("vikas_street_sedan")
	PlayerProfileScript.save_to_path(TEST_PROFILE_PATH, true)
	PlayerProfileScript.load_from_path(TEST_PROFILE_PATH, true)
	var world := StreetCityWorldScene.instantiate()
	world.set_initial_district(district)
	root.add_child(world)
	await root.get_tree().process_frame
	await root.get_tree().physics_frame
	return world


func _unmount_city(world: Node, root: Node) -> void:
	if world and is_instance_valid(world):
		if world.get_parent() == root:
			root.remove_child(world)
		world.free()
	await root.get_tree().process_frame


func _test_ai_driver_profiles() -> void:
	var roster: Array[AIDriverProfile] = AIDriverProfile.create_default_roster(7, "agni_track_rs", 1)
	_check(roster.size() == 7, "Default roster creates 7 AI driver profiles.")
	var seen_ids := {}
	var seen_pers := {}
	for p in roster:
		_check(not p.driver_id.is_empty() and not p.display_name.is_empty(), "AI profile has id and name (%s)." % p.driver_id)
		_check(not seen_ids.has(p.driver_id), "AI profile id unique (%s)." % p.driver_id)
		seen_ids[p.driver_id] = true
		seen_pers[p.personality] = true
		_check(p.vehicle_id == "agni_track_rs", "AI profile inherits assigned vehicle_id.")
		_check(p.pace_scale >= 0.75 and p.pace_scale <= 1.08, "AI pace_scale stays in fair range.")
	_check(seen_pers.size() == 4, "Roster includes all 4 distinct personalities (Balanced, Aggressive, Defensive, Technical).")


func _test_event_registry() -> void:
	var reg: RaceEventRegistry = RaceEventRegistry.create_default_registry()
	_check(reg.get_event_count() == 2, "RaceEventRegistry registers Street + International GP events.")
	var st_ev: RaceEventDefinition = reg.get_event("street_downtown")
	var gp_ev: RaceEventDefinition = reg.get_event("gp_international")
	_check(st_ev != null and st_ev.is_valid(), "street_downtown event valid.")
	_check(gp_ev != null and gp_ev.is_valid(), "gp_international event valid.")
	_check(gp_ev.region_id == "circuit_nayagarh", "GP event bound to circuit_nayagarh region.")
	_check(gp_ev.ai_count == 7, "GP event defaults to full 7-AI field (8 total cars).")
	var built_def: RaceDefinition = gp_ev.build_configured_race_definition(5, 6)
	_check(built_def != null and built_def.total_laps == 5 and built_def.default_ai_count == 6, "Event builds overridden RaceDefinition without mutating shared template.")
	_check(gp_ev.race_definition.total_laps == 3, "Original GP template lap count unmutated.")


func _test_multi_ai_full_grid_standings_dnf_and_anchors(root: Node) -> void:
	var world: Node = await _mount_city(root, "downtown")
	_check(world.select_race_event("gp_international", 7, 2, 1, true), "Selects 8-car Nayagarh International GP event.")
	_check(world.get_rival_count() == 0, "Event selection alone must NOT spawn AI rivals (H8-D).")
	_check(world.spawn_active_event_ai_field() == 7, "Explicit race launch spawns 7 independent AI rivals.")
	await root.get_tree().process_frame
	await root.get_tree().physics_frame

	var rm: RaceManager = world.race_manager
	_check(world.get_rival_count() == 7, "World spawns 7 independent AI rivals.")
	_check(rm.get_total_racers() == 8, "RaceManager tracks 8 total racers (Player + 7 AI).")
	_check(world.vehicle.vehicle_definition.vehicle_id == "vikas_street_sedan", "Player vehicle stays PlayerProfile-selected Sedan.")

	# Check grid spacing (zero overlap between any two vehicles!)
	var cars: Array[Node3D] = [world.vehicle]
	for rv: Dictionary in world._rivals:
		cars.append(rv["vehicle"] as Node3D)
	var min_sep := INF
	for i in range(cars.size()):
		for j in range(i + 1, cars.size()):
			min_sep = minf(min_sep, cars[i].global_position.distance_to(cars[j].global_position))
	_check(min_sep >= 4.0, "All 8 grid vehicles spaced cleanly with zero overlap (min_sep=%.2fm)." % min_sep)

	# Enter vehicle, start race, verify intelligent streaming anchor cap (<= 4 anchors for 7 AI!)
	world.vehicle.enter_vehicle(world.player)
	await root.get_tree().physics_frame
	_check(rm.start_race(), "8-car GP race starts cleanly.")
	_check(world.streamer._tracked_anchors.size() <= 4, "Intelligent multi-AI anchor policy caps anchors (got %d <= 4)." % world.streamer._tracked_anchors.size())

	# Simulate independent progress, 1 finished rival, 1 DNF rival -> verify sort order (finished -> racing -> DNF)
	rm._begin_racing()
	rm._racers[1]["finished"] = true
	rm._racers[1]["finish_rank"] = 1
	rm._racers[1]["finish_time"] = 42.5
	rm._racers[2]["current_lap"] = 2
	rm._racers[2]["next_checkpoint_idx"] = 3
	_check(rm.mark_racer_dnf(String(rm._racers[3]["id"]), "Crash"), "mark_racer_dnf retires target AI cleanly.")
	var standings := rm.get_sorted_standings()
	_check(standings.size() == 8, "Standings include all 8 racers.")
	_check(bool(standings[0]["finished"]), "Finished racer ranks first.")
	_check(bool(standings[standings.size() - 1]["dnf"]), "DNF racer ranks last.")
	_check(not bool(standings[1]["dnf"]) and not bool(standings[1]["finished"]), "Active racers sort between finished and DNF.")

	# Check rival snapshot for multi-AI map blips
	var snap := rm.get_rivals_snapshot()
	_check(snap.size() == 7, "get_rivals_snapshot exposes all 7 AI rivals.")

	rm.abort_to_free_roam()
	await _unmount_city(world, root)


func _test_event_transition_vehicle_reset(root: Node) -> void:
	var world: Node = await _mount_city(root, "downtown")
	var veh: StreetVehicle = world.vehicle

	# Case 1: On-foot event transition clears stale velocity, _prev_forward_speed, _yaw_rate, _chase_world_yaw, _orbit_yaw_offset
	veh.velocity = Vector3(18.0, 0.0, -9.0)
	veh._forward_speed = 20.0
	veh._prev_forward_speed = 19.5
	veh._longitudinal_accel = 4.2
	veh._reverse_hold_timer = 0.6
	veh._steer_angle = 0.32
	veh._yaw_rate = 1.4
	veh._chase_world_yaw = 2.1
	veh._orbit_yaw_offset = 0.85
	_check(not veh.is_occupied, "Vehicle starts unoccupied for on-foot transition test.")
	_check(world.select_race_event("gp_international", 3, 2, 1, true), "On-foot select_race_event succeeds.")
	var expected_yaw := (world.race_manager.race_definition.get_grid_slot(0) as Transform3D).basis.get_euler().y
	_check(veh.velocity.is_zero_approx(), "On-foot transition clears vehicle.velocity.")
	_check(is_zero_approx(veh._forward_speed) and is_zero_approx(veh._prev_forward_speed), "On-foot transition clears forward and prev_forward_speed.")
	_check(is_zero_approx(veh._longitudinal_accel) and is_zero_approx(veh._reverse_hold_timer), "On-foot transition clears accel and reverse timer.")
	_check(is_zero_approx(veh._steer_angle) and is_zero_approx(veh._yaw_rate), "On-foot transition clears steer_angle and yaw_rate.")
	_check(is_equal_approx(veh._chase_world_yaw, expected_yaw) and is_zero_approx(veh._orbit_yaw_offset), "On-foot transition snaps chase camera yaw and clears orbit offset.")
	_check(veh.vehicle_definition.vehicle_id == "vikas_street_sedan", "Vehicle identity preserved across transition.")

	# Case 2: Occupied-vehicle event transition clears stale motion & camera state too
	veh.enter_vehicle(world.player)
	await root.get_tree().physics_frame
	veh.velocity = Vector3(-14.0, 0.0, 12.0)
	veh._forward_speed = 16.0
	veh._prev_forward_speed = 15.0
	veh._yaw_rate = -1.1
	veh._chase_world_yaw = -1.9
	veh._orbit_yaw_offset = -0.6
	_check(world.select_race_event("street_downtown", 1, 3, 1, true), "Occupied select_race_event succeeds.")
	var dt_yaw := (world.race_manager.race_definition.get_grid_slot(0) as Transform3D).basis.get_euler().y
	_check(veh.velocity.is_zero_approx() and is_zero_approx(veh._prev_forward_speed) and is_zero_approx(veh._yaw_rate), "Occupied transition clears stale velocity/speed/yaw_rate.")
	_check(is_equal_approx(veh._chase_world_yaw, dt_yaw) and is_zero_approx(veh._orbit_yaw_offset), "Occupied transition snaps chase camera yaw and clears orbit offset.")

	await _unmount_city(world, root)


func _test_auto_dnf_and_finish_grace_lifecycle(root: Node) -> void:
	var world: Node = await _mount_city(root, "downtown")
	_check(world.select_race_event("gp_international", 3, 1, 1, true), "Select GP event (1 lap, 3 AI) for auto-DNF tests.")
	_check(world.spawn_active_event_ai_field() == 3, "Spawn 3 AI for auto-DNF tests.")
	var rm: RaceManager = world.race_manager
	rm.race_definition.dnf_timeout_sec = 4.0
	rm.race_definition.post_player_finish_grace_sec = 5.0

	world.vehicle.enter_vehicle(world.player)
	await root.get_tree().physics_frame
	_check(rm.start_race(), "Race starts for auto-DNF test.")
	rm._begin_racing()

	# 1. Disable AI steering momentarily so we test deterministic timer progression
	for r in rm._racers:
		if not bool(r["is_player"]):
			(r["ai"] as RaceAIController).set_active(false)

	# Racer 1 moves >= 1.5m so its timer resets; Racer 2 stays stationary; Racer 3 simulates active reverse recovery
	var r1_veh := rm._racers[1]["vehicle"] as StreetVehicle
	var r3_ai := rm._racers[3]["ai"] as RaceAIController
	r3_ai._reverse_timer = 10.0

	# Advance 3.0s -> none should DNF yet
	rm._update_auto_dnf_timers(3.0)
	_check(not bool(rm._racers[2]["dnf"]), "Stationary AI not DNF'd before dnf_timeout_sec (3.0s < 4.0s).")

	# Move Racer 1 by 3.0m -> resets Racer 1 timer
	r1_veh.global_position += Vector3(3.0, 0.0, 0.0)
	rm._update_auto_dnf_timers(1.2) # Total 4.2s on stationary; 0.0s on moved; 4.2s < 4.0+2.5 on recovering
	_check(bool(rm._racers[2]["dnf"]), "Stationary AI auto-DNF'd once dnf_timeout_sec expired (4.2s >= 4.0s).")
	_check(not bool(rm._racers[1]["dnf"]), "Moving AI timer reset and stayed active.")
	_check(not bool(rm._racers[3]["dnf"]), "Recovering AI granted reverse-recovery grace (4.2s < 6.5s).")

	# Advance another 2.5s -> recovering AI exceeds timeout + recovery grace (6.7s >= 6.5s)
	rm._update_auto_dnf_timers(2.5)
	_check(bool(rm._racers[3]["dnf"]), "Stuck AI exceeding timeout+recovery grace auto-DNF'd.")

	# Finished racer must NEVER become DNF even if timeout ticks forever
	rm._racers[1]["finished"] = true
	rm._racers[1]["finish_rank"] = 1
	rm._racers[1]["finish_time"] = rm.race_time
	rm._update_auto_dnf_timers(10.0)
	_check(not bool(rm._racers[1]["dnf"]), "Finished racer is never marked DNF.")

	# 2. Restart resets all DNF flags & timers cleanly
	_check(rm.restart_race(), "Restart resets race cleanly.")
	_check(not rm.is_post_finish_grace_active() and is_zero_approx(rm.get_post_finish_grace_remaining()), "Restart clears post-finish grace state.")
	for r in rm._racers:
		_check(not bool(r["dnf"]) and not bool(r["finished"]) and is_zero_approx(float(r["no_progress_timer"])), "Restart clears dnf/finished/no_progress_timer for %s." % String(r["id"]))

	# 3. Post-player finish grace window + pause safety + late AI finish + expiry DNF
	rm._begin_racing()
	rm.race_time = 50.0
	var total_cps := rm._checkpoints.size()
	rm._racers[0]["next_checkpoint_idx"] = total_cps # Player ready to finish
	rm._racers[1]["next_checkpoint_idx"] = total_cps # AI 1 ready to finish during grace
	rm._racers[2]["next_checkpoint_idx"] = 2         # AI 2 still on track (will expire)
	rm._racers[3]["next_checkpoint_idx"] = 1         # AI 3 still on track (will expire)
	for r in rm._racers:
		if not bool(r["is_player"]):
			(r["ai"] as RaceAIController).set_active(false)

	# Player crosses finish line -> COMPLETED, player locked, grace started for 3 remaining AI
	rm._handle_finish_gate_crossed(rm._racers[0])
	_check(rm.state == RaceManager.RaceState.COMPLETED, "Race enters COMPLETED immediately on player finish.")
	_check(world.vehicle.race_controls_locked, "Player vehicle controls locked on COMPLETED.")
	_check(rm.is_post_finish_grace_active(), "Post-player finish grace starts for remaining AI.")
	_check(is_equal_approx(rm.get_post_finish_grace_remaining(), 5.0), "Grace timer initialized to 5.0s.")

	# Pause freezes _process() so grace timer does not drain
	root.get_tree().paused = true
	rm._process(3.0)
	_check(is_equal_approx(rm.get_post_finish_grace_remaining(), 5.0), "Paused SceneTree freezes post-finish grace timer.")
	root.get_tree().paused = false

	# AI 1 finishes 2.0s into grace -> keeps player's 50.0s race_time untouched!
	rm._process(2.0)
	rm._handle_finish_gate_crossed(rm._racers[1])
	_check(bool(rm._racers[1]["finished"]) and not bool(rm._racers[1]["dnf"]), "AI finishing inside grace window recorded as finished.")
	_check(is_equal_approx(float(rm._racers[1]["finish_time"]), 52.0), "Late AI finish_time reflects grace elapsed (52.0s).")
	_check(is_equal_approx(rm.race_time, 50.0), "Player race_time remains frozen at 50.0s.")

	# Expire remaining grace (3.1s) -> AI 2 & AI 3 marked DNF, finished AI 0 & AI 1 untouched
	rm._process(3.1)
	_check(not rm.is_post_finish_grace_active(), "Grace window closes after expiry.")
	_check(bool(rm._racers[0]["finished"]) and not bool(rm._racers[0]["dnf"]), "Player remains finished after grace expiry.")
	_check(bool(rm._racers[1]["finished"]) and not bool(rm._racers[1]["dnf"]), "Grace-finisher AI 1 remains finished after expiry.")
	_check(bool(rm._racers[2]["dnf"]) and bool(rm._racers[3]["dnf"]), "Unfinished AI 2 & AI 3 marked DNF when grace expires.")

	var st := rm.get_sorted_standings()
	_check(bool(st[0]["finished"]) and bool(st[1]["finished"]) and bool(st[2]["dnf"]) and bool(st[3]["dnf"]), "Final standings strictly preserve finished -> active -> DNF order.")

	rm.abort_to_free_roam()
	await _unmount_city(world, root)


func _test_post_finish_clearance_lifecycle(root: Node) -> void:
	var world: Node = await _mount_city(root, "downtown")
	_check(world.select_race_event("gp_international", 3, 1, 1, true), "Select GP event (1 lap, 3 AI) for finish-line clearance test.")
	_check(world.spawn_active_event_ai_field() == 3, "Spawn 3 AI for finish-line clearance test.")
	var rm: RaceManager = world.race_manager
	rm.race_definition.post_player_finish_grace_sec = 20.0
	var total_cps := rm._checkpoints.size()

	var fin_counts := {}
	rm.racer_finished.connect(func(rid: String, _rname: String, _rank: int, _ft: float):
		fin_counts[rid] = int(fin_counts.get(rid, 0)) + 1
	)

	world.vehicle.enter_vehicle(world.player)
	await root.get_tree().physics_frame
	_check(rm.start_race(), "Race starts for clearance test.")
	rm._begin_racing()

	# Disable normal AI steering on AI 1 & 2 so we test pure finish-clearance physics deterministically
	for r in rm._racers:
		if not bool(r["is_player"]):
			(r["ai"] as RaceAIController).set_active(false)

	var ai1: Dictionary = rm._racers[1]
	var ai2: Dictionary = rm._racers[2]
	var ai3: Dictionary = rm._racers[3]
	var v1 := ai1["vehicle"] as StreetVehicle
	var v2 := ai2["vehicle"] as StreetVehicle
	var v3 := ai3["vehicle"] as StreetVehicle

	# Position AI 1 & AI 2 entering Start/Finish side-by-side at racing speed (closely spaced finish!)
	var sf_pos: Vector3 = rm.race_definition.start_gate_pos
	v1.reset_motion_and_camera_at(Transform3D(Basis(Vector3.UP, -PI * 0.5), Vector3(sf_pos.x - 1.5, 0.06, sf_pos.z - 2.0)))
	v1._forward_speed = 20.0
	v2.reset_motion_and_camera_at(Transform3D(Basis(Vector3.UP, -PI * 0.5), Vector3(sf_pos.x - 2.5, 0.06, sf_pos.z + 2.0)))
	v2._forward_speed = 19.5
	ai1["next_checkpoint_idx"] = total_cps
	ai2["next_checkpoint_idx"] = total_cps

	rm.race_time = 82.5
	rm._handle_finish_gate_crossed(ai1)
	var t1_recorded := float(ai1["finish_time"])
	var r1_recorded := int(ai1["finish_rank"])
	_check(bool(ai1["finished"]) and r1_recorded == 1, "AI 1 recorded as #1 finished immediately.")
	_check(rm.get_racer_clearance_state(String(ai1["id"])) == RaceManagerScript.ClearanceState.CLEARING, "AI 1 enters CLEARING state instead of braking inside gate.")

	rm.race_time = 82.8
	rm._handle_finish_gate_crossed(ai2)
	var t2_recorded := float(ai2["finish_time"])
	_check(bool(ai2["finished"]) and int(ai2["finish_rank"]) == 2, "Closely spaced AI 2 recorded as #2 finished.")
	_check(rm.get_racer_clearance_state(String(ai2["id"])) == RaceManagerScript.ClearanceState.CLEARING, "AI 2 enters CLEARING state.")
	_check(float(ai1["clearance_side_offset"]) * float(ai2["clearance_side_offset"]) < 0.0, "Simultaneous #1 and #2 stagger to opposite track edges.")

	# Duplicate finish crossing attempt must be ignored
	rm._handle_finish_gate_crossed(ai1)
	_check(int(fin_counts.get(String(ai1["id"]), 0)) == 1, "Finished AI 1 cannot trigger duplicate finish event.")

	# Pause freezes clearance elapsed timer cleanly
	var e1_before := float(ai1["clearance_elapsed"])
	root.get_tree().paused = true
	rm._physics_process(2.0)
	_check(is_equal_approx(float(ai1["clearance_elapsed"]), e1_before), "Paused SceneTree freezes clearance timer.")
	root.get_tree().paused = false

	# Step live Jolt physics until both AI 1 & AI 2 finish clearing and park
	for _tick in range(420):
		await root.get_tree().physics_frame
		if not rm.is_any_racer_clearing():
			break

	_check(v1.global_position.x > sf_pos.x + 25.0, "AI 1 cleared well past Start/Finish gate (X=%.1f > %.1f)." % [v1.global_position.x, sf_pos.x + 25.0])
	_check(v2.global_position.x > sf_pos.x + 25.0, "AI 2 cleared well past Start/Finish gate (X=%.1f > %.1f)." % [v2.global_position.x, sf_pos.x + 25.0])
	_check(absf(v1.global_position.z - sf_pos.z) >= 3.0 and absf(v2.global_position.z - sf_pos.z) >= 3.0, "Cleared finishers pulled off racing line (dz1=%.1f, dz2=%.1f)." % [absf(v1.global_position.z - sf_pos.z), absf(v2.global_position.z - sf_pos.z)])
	_check(is_equal_approx(float(ai1["finish_time"]), t1_recorded) and is_equal_approx(float(ai2["finish_time"]), t2_recorded), "Finish times remain immutable after clearance.")
	_check(not v1.is_finish_clearance_active() and not v2.is_finish_clearance_active(), "Cleared finishers disable clearance override and park.")
	_check(rm.get_racer_clearance_state(String(ai1["id"])) == RaceManagerScript.ClearanceState.PARKED, "AI 1 transitioned cleanly to PARKED.")

	# Verify trailing AI 3 can drive straight through the REAL Start/Finish gate Area3D unobstructed!
	v3.reset_motion_and_camera_at(Transform3D(Basis(Vector3.UP, -PI * 0.5), Vector3(sf_pos.x - 14.0, 0.06, sf_pos.z)))
	v3.set_ai_inputs(0.85, 0.0, false)
	v3.race_controls_locked = false
	ai3["next_checkpoint_idx"] = total_cps
	for _tick in range(120):
		await root.get_tree().physics_frame
		if bool(ai3["finished"]):
			break
	_check(bool(ai3["finished"]) and int(ai3["finish_rank"]) == 3, "Trailing AI 3 drives unobstructed through Start/Finish gate and finishes #3.")
	_check(int(fin_counts.get(String(ai3["id"]), 0)) == 1, "AI 3 emits exactly one finish event.")

	# Verify abort during active CLEARING state cleans up override & state safely
	_check(rm.get_racer_clearance_state(String(ai3["id"])) == RaceManagerScript.ClearanceState.CLEARING, "AI 3 is actively clearing before abort.")
	rm.abort_to_free_roam()
	_check(not v3.is_finish_clearance_active(), "Abort disables active clearance override.")
	_check(rm.get_racer_clearance_state(String(ai3["id"])) == RaceManagerScript.ClearanceState.NONE, "Abort resets clearance_state to NONE.")

	# Verify restart during active player clearing (moving finish) cancels override cleanly
	# (Route through world._on_restart_race_requested() so the cleared AI field is restored before restart!)
	world._on_restart_race_requested()
	_check(rm.state == RaceManagerScript.RaceState.COUNTDOWN and world.get_rival_count() == 3, "Restart after abort restores AI field and starts countdown.")
	rm._begin_racing()
	var p_racer: Dictionary = rm._racers[0]
	var p_veh := p_racer["vehicle"] as StreetVehicle
	p_veh.reset_motion_and_camera_at(Transform3D(Basis(Vector3.UP, -PI * 0.5), Vector3(sf_pos.x - 2.0, 0.06, sf_pos.z)))
	p_veh._forward_speed = 20.0
	p_racer["current_lap"] = rm.race_definition.total_laps
	p_racer["next_checkpoint_idx"] = total_cps
	rm._handle_finish_gate_crossed(p_racer)
	_check(rm.state == RaceManagerScript.RaceState.COMPLETED and p_veh.race_controls_locked, "Moving player finish enters COMPLETED with player controls locked.")
	_check(p_veh.is_finish_clearance_active(), "Moving player finish initiates clearance roll past Start/Finish gate.")
	_check(rm.restart_race(), "Restart succeeds during active player clearance.")
	_check(not p_veh.is_finish_clearance_active(), "Restart cancels player clearance override cleanly.")

	rm.abort_to_free_roam()
	await _unmount_city(world, root)


func _test_elevation_safe_ai_recovery_and_whiskers(root: Node) -> void:
	var world: Node = await _mount_city(root, "downtown")
	_check(world._rival_ai == null and world._rival_vehicle == null, "Downtown Free Roam boot has zero AI rivals (H8-D).")
	_check(world.spawn_active_event_ai_field() == 1, "Explicit spawn creates 1 Downtown rival AI.")
	var ai_node: RaceAIController = world._rival_ai
	var ai_veh: StreetVehicle = world._rival_vehicle
	_check(ai_node != null and ai_veh != null, "Downtown rival AI exists after race field spawn.")

	# Build elevated synthetic waypoint sequence (Y = 12.5m) -> recovery MUST place Y = 12.62, NOT 0.10!
	var elev_wps: Array[Dictionary] = [
		{"pos": Vector3(0.0, 12.5, 0.0), "speed": 20.0},
		{"pos": Vector3(0.0, 12.5, 30.0), "speed": 20.0},
	]
	ai_node.current_waypoint_idx = 1
	ai_node._recover_onto_waypoint(elev_wps)
	_check(is_equal_approx(ai_veh.global_position.y, 12.62), "AI recovery respects actual track elevation (got Y=%.2f)." % ai_veh.global_position.y)

	# Verify RaceAIController accepts side-whisker properties cleanly
	ai_node.set_sensing_target(world.vehicle)
	_check(ai_node.sensing_target_node == world.vehicle, "Sensing target binds cleanly for distant ray throttling.")

	await _unmount_city(world, root)


func _test_event_switching_and_hud_maps(root: Node) -> void:
	var world: Node = await _mount_city(root, "downtown")
	_check(world.get_active_event_id() == "street_downtown", "Default boot event is street_downtown.")
	_check(world.select_race_event("gp_international", 4, 2, 1, true), "Switch to GP event with 4 AI rivals.")
	_check(world.get_rival_count() == 0, "Selecting GP event does not prematurely spawn rivals.")
	_check(world.spawn_active_event_ai_field() == 4, "Explicit GP launch spawns 4 AI rivals.")
	await root.get_tree().process_frame
	_check(world.get_active_event_id() == "gp_international", "Active event updated to gp_international.")
	_check(world._map_db.race_definition.race_id == "nayagarh_intl_gp_circuit", "WorldMapDatabase updated active race route to GP circuit.")
	_check(world._route_guidance_visuals.get_corner_board_count() > 0, "Procedural corner boards generated for GP circuit.")
	_check(world._route_guidance_visuals.get_road_arrow_count() > 0, "Procedural road arrows generated for GP circuit.")

	# Render multi-rival blips on MinimapHUD & WorldMapOverlay cleanly
	if world.minimap_hud:
		world.minimap_hud.update_state(world.vehicle.global_position, 0.0, false, Vector3.ZERO, 0.0, true, 0, false, world.race_manager.get_rivals_snapshot())
	if world.world_map:
		world.world_map.open_map()
		world.world_map.update_actors(world.vehicle.global_position, 0.0, false, Vector3.ZERO, 0.0, true, 0, false, world.race_manager.get_rivals_snapshot())
		await root.get_tree().process_frame
		world.world_map.close_map()

	# Switch back to Downtown street race cleanly (clears previous GP AI field)
	_check(world.select_race_event("street_downtown", 1, 3, 1, true), "Switch back to Downtown street race.")
	_check(world.get_active_event_id() == "street_downtown" and world.get_rival_count() == 0, "Downtown street race restored cleanly with 0 Free Roam rivals.")
	_check(world.spawn_active_event_ai_field() == 1, "Spawning Downtown street race yields 1 rival.")

	await _unmount_city(world, root)
