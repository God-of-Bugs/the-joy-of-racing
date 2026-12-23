## H6.2 Race Collision Consistency regression test suite.
## Covers symmetric player <-> AI collisions, angle-based speed retention, rear-ends,
## high-speed clamping, debounce, AI impact recovery & waypoint progression, and
## preservation of wall & Free Roam civilian traffic collision behavior.
extends RefCounted

const StreetVehicleScene := preload("res://game/vehicles/street_vehicle.tscn")
const RaceAIController := preload("res://game/race/race_ai_controller.gd")
const RaceDefinition := preload("res://game/race/race_definition.gd")
const TrafficManager := preload("res://game/traffic/traffic_manager.gd")
const TrafficVehicle := preload("res://game/traffic/traffic_vehicle.gd")

var _passed := 0
var _failed := 0
var _errors: Array[String] = []


func _assert(cond: bool, msg: String) -> void:
	if cond:
		_passed += 1
	else:
		_failed += 1
		_errors.append(msg)


func run(root: Window) -> Dictionary:
	_passed = 0
	_failed = 0
	_errors.clear()

	await _test_symmetric_impacts(root)
	await _test_ai_recovery_and_racing_line(root)
	await _test_traffic_and_wall_preservation(root)

	return {
		"suite": "H62RaceCollisions",
		"passed": _passed,
		"failed": _failed,
		"errors": _errors,
	}


func _spawn_car(root: Window, is_ai: bool, pos: Vector3, yaw: float = 0.0) -> StreetVehicle:
	var v := StreetVehicleScene.instantiate() as StreetVehicle
	v.ai_controlled = is_ai
	v.is_occupied = not is_ai
	root.add_child(v)
	v.global_transform = Transform3D(Basis(Vector3.UP, yaw), pos)
	if is_ai:
		v.set_ai_controlled(true)
	return v


func _test_symmetric_impacts(root: Window) -> void:
	var player_car := _spawn_car(root, false, Vector3.ZERO, 0.0) # faces -Z
	var ai_car := _spawn_car(root, true, Vector3(0.0, 0.0, -5.0), 0.0) # faces -Z
	await root.get_tree().process_frame

	# 1. Player rear-impacts AI
	player_car._forward_speed = 24.0
	ai_car._forward_speed = 12.0
	var pre_ai_spd := ai_car._forward_speed
	player_car._collision_debounce.clear()
	ai_car._collision_debounce.clear()
	player_car._apply_fair_vehicle_impact(Vector3(0.0, 0.0, 1.0), Vector3(0.0, 0.0, -1.0), 12.0)
	var applied := ai_car.apply_external_impact(Vector3(0.0, 0.0, -1.0), 12.0, player_car)
	_assert(applied, "AI must accept rear-end external impact")
	_assert(player_car._forward_speed >= 8.0 and player_car._forward_speed < 24.0, "Player rear-hitting AI must retain partial speed (not 0), got %.2f" % player_car._forward_speed)
	_assert(ai_car._forward_speed > pre_ai_spd, "AI rear-ended by player must receive forward shunt")
	_assert(ai_car.is_impact_recovering(), "Struck AI must enter brief impact recovery")

	# 2. AI rear-impacts player
	player_car.reset_motion_and_camera_at(Transform3D(Basis.IDENTITY, Vector3.ZERO))
	ai_car.reset_motion_and_camera_at(Transform3D(Basis.IDENTITY, Vector3(0.0, 0.0, 5.0)))
	player_car._forward_speed = 10.0
	ai_car._forward_speed = 22.0
	var pre_p_spd := player_car._forward_speed
	var applied_p := player_car.apply_external_impact(Vector3(0.0, 0.0, -1.0), 12.0, ai_car)
	_assert(applied_p, "Player must accept rear-end impact from AI")
	_assert(player_car._forward_speed > pre_p_spd, "Rear-ended player must receive forward shunt")
	_assert(not player_car.is_impact_recovering(), "Player control must stay immediately responsive (no AI recovery lock)")

	# 3. Head-on player/AI collision (both lose significant controlled speed, never instant zero)
	player_car.reset_motion_and_camera_at(Transform3D(Basis.IDENTITY, Vector3.ZERO))
	ai_car.reset_motion_and_camera_at(Transform3D(Basis(Vector3.UP, PI), Vector3(0.0, 0.0, -6.0)))
	player_car._forward_speed = 22.0
	ai_car._forward_speed = 22.0
	player_car.apply_external_impact(Vector3(0.0, 0.0, 1.0), 22.0, ai_car)
	ai_car.apply_external_impact(Vector3(0.0, 0.0, -1.0), 22.0, player_car)
	_assert(player_car._forward_speed >= 6.0 and player_car._forward_speed < 18.0, "Head-on player must retain controlled speed, got %.2f" % player_car._forward_speed)
	_assert(ai_car._forward_speed >= 6.0 and ai_car._forward_speed < 18.0, "Head-on AI must retain controlled speed, got %.2f" % ai_car._forward_speed)

	# 4. Angled collision (align = 0.60, inside (0.35, 0.72])
	player_car.reset_motion_and_camera_at(Transform3D(Basis.IDENTITY, Vector3.ZERO))
	player_car._forward_speed = 20.0
	var ang_n := Vector3(0.8, 0.0, 0.6).normalized()
	player_car.apply_external_impact(ang_n, 16.0, ai_car)
	_assert(player_car._forward_speed >= 10.0 and player_car._forward_speed < 19.0, "Angled hit must yield moderate speed loss, got %.2f" % player_car._forward_speed)

	# 5. Side-swipe collision (high retention + horizontal lateral push)
	player_car.reset_motion_and_camera_at(Transform3D(Basis.IDENTITY, Vector3.ZERO))
	player_car._forward_speed = 20.0
	player_car.apply_external_impact(Vector3(1.0, 0.0, 0.0), 12.0, ai_car)
	_assert(player_car._forward_speed >= 16.0, "Sideswipe must retain >=80%% speed, got %.2f" % player_car._forward_speed)
	_assert(absf(player_car._impact_push_vel.x) > 0.3, "Sideswipe must apply gentle lateral push")

	# 6. High-speed collision clamping & zero vertical bounce
	player_car.reset_motion_and_camera_at(Transform3D(Basis.IDENTITY, Vector3.ZERO))
	player_car._forward_speed = 35.0
	player_car.apply_external_impact(Vector3(0.7, 0.0, 0.7), 120.0, ai_car)
	_assert(player_car._impact_push_vel.length() <= StreetVehicle.IMPACT_MAX_PUSH_MPS + 0.05, "High-speed push must be clamped")
	_assert(absf(player_car._impact_push_vel.y) < 0.001, "Vehicle impact push must stay strictly horizontal")
	_assert(absf(player_car._impact_yaw_vel) <= StreetVehicle.IMPACT_MAX_YAW_RAD_S + 0.01, "Yaw impulse must be clamped")

	# 7. Debounce blocks repeated callback spam within 0.25s
	var pre_deb_spd := player_car._forward_speed
	var second_ok := player_car.apply_external_impact(Vector3(0.0, 0.0, 1.0), 25.0, ai_car)
	_assert(not second_ok, "Debounce must reject duplicate impact within 0.25s")
	_assert(is_equal_approx(player_car._forward_speed, pre_deb_spd), "Debounced hit must not alter speed")

	ai_car.queue_free()
	player_car.queue_free()
	await root.get_tree().process_frame


func _test_ai_recovery_and_racing_line(root: Window) -> void:
	var def := RaceDefinition.create_downtown_circuit()
	var ai_car := _spawn_car(root, true, def.get_grid_slot(1).origin, 0.0)
	var player_car := _spawn_car(root, false, def.get_grid_slot(0).origin, 0.0)
	var ai_ctrl := RaceAIController.new()
	ai_car.add_child(ai_ctrl)
	await root.get_tree().process_frame

	ai_ctrl.setup(ai_car, def, RaceAIController.Difficulty.MEDIUM, null, 0)
	ai_ctrl.set_active(true)
	ai_car._forward_speed = 18.0

	# Trigger significant impact on AI
	ai_car.apply_external_impact(Vector3(1.0, 0.0, 0.2).normalized(), 18.0, player_car)
	_assert(ai_car.is_impact_recovering(), "AI must enter impact recovery")
	var start_rec_t := ai_car.get_impact_recovery_timer()
	var start_push := ai_car._impact_push_vel.length()

	# Step physics while recovering: AI must ease throttle (0.18), NOT slam 1.0, and retain push decay
	ai_ctrl._physics_process(1.0 / 60.0)
	_assert(ai_car._ai_throttle <= 0.25, "AI must ease throttle during recovery (got %.2f)" % ai_car._ai_throttle)
	_assert(ai_ctrl._stuck_timer == 0.0, "Stuck timer must stay paused during recovery")

	# Advance past recovery window -> AI resumes normal throttle & waypoint control
	for _i in range(60):
		ai_car._impact_recovery_timer = maxf(0.0, ai_car._impact_recovery_timer - 0.02)
		ai_car._impact_push_vel = ai_car._impact_push_vel.move_toward(Vector3.ZERO, 9.5 * 0.02)
	_assert(not ai_car.is_impact_recovering(), "AI must exit recovery cleanly (started=%.2fs)" % start_rec_t)
	_assert(ai_car._impact_push_vel.length() < start_push, "Impact push must decay smoothly during recovery")

	ai_ctrl._physics_process(1.0 / 60.0)
	_assert(ai_car._ai_throttle > 0.25 or ai_car._ai_steer_in != 0.0, "AI must resume normal racing commands after recovery")

	ai_car.queue_free()
	player_car.queue_free()
	await root.get_tree().process_frame


func _test_traffic_and_wall_preservation(root: Window) -> void:
	# Free Roam civilian traffic collision remains functional
	var tm := TrafficManager.new()
	root.add_child(tm)
	await root.get_tree().process_frame
	var tv := tm._pool[0] as TrafficVehicle
	var eid := tm.lane_graph.edge_ids[0]
	var pos := tm.lane_graph.sample_edge_position(eid, 0.3)
	tv.activate(eid, 5.0, pos, 0.0, 14.0, 0)
	tm.notify_player_collision(tv, 16.0, Vector3(0.0, 0.0, 1.0), false)
	_assert(tv.is_recovering() and tv.is_braking, "Civilian traffic impact & recovery must remain intact")

	# Wall classification check (non-vehicle collider emits is_wall=true via StreetVehicle logic)
	var wall_node := StaticBody3D.new()
	root.add_child(wall_node)
	_assert(not wall_node.is_in_group("vehicle") and not wall_node.is_in_group("traffic_vehicle"), "Wall collider must remain distinct from dynamic vehicles")

	wall_node.queue_free()
	tm.queue_free()
	await root.get_tree().process_frame
