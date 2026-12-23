## Reusable AI Racing Driver Controller for THE JOY OF RACING (H4 Multi-AI).
## Supports typed AIDriverProfile personalities, racing-line/lane offsets,
## side-by-side overtaking & defensive awareness, hysteresis anti-oscillation,
## elevation-safe stuck recovery, and distance-throttled whisker sensing.
## Pure physics & skill — zero rubber-banding or artificial teleport catch-up.
class_name RaceAIController
extends Node

const AIDriverProfile := preload("res://game/race/ai_driver_profile.gd")

enum Difficulty { EASY, MEDIUM, HARD }

const DIFFICULTY_PRESETS := {
	Difficulty.EASY: {
		"speed_scale": 0.78,
		"corner_scale": 0.85,
		"steer_gain": 2.1,
		"avoid_gain": 1.0,
	},
	Difficulty.MEDIUM: {
		"speed_scale": 0.96,
		"corner_scale": 1.00,
		"steer_gain": 2.65,
		"avoid_gain": 1.30,
	},
	Difficulty.HARD: {
		"speed_scale": 0.99,
		"corner_scale": 1.03,
		"steer_gain": 2.80,
		"avoid_gain": 1.45,
	},
}

const WAYPOINT_ADVANCE_DIST := 9.5
const DEFAULT_MAX_AVOID_OFFSET := 2.4
const SIDE_WHISKER_LEN := 4.8
const SIDE_WHISKER_ANGLE := 1.28
const STUCK_SPEED_THRESHOLD := 1.15
const STUCK_TRIGGER_SEC := 1.35
const REVERSE_RECOVERY_SEC := 0.85
const HARD_RECOVERY_SEC := 4.8
const OFF_ROUTE_RECOVER_DIST := 34.0
const DISTANT_SENSOR_DIST_M := 115.0
const LANE_HOLD_HYSTERESIS_SEC := 0.55

@export var difficulty: Difficulty = Difficulty.MEDIUM

var vehicle: StreetVehicle = null
var race_definition: RaceDefinition = null
var driver_profile: AIDriverProfile = null
var active: bool = false
var current_waypoint_idx: int = 0
var racer_slot_index: int = 0
var sensing_target_node: Node3D = null

var _avoid_offset: float = 0.0
var _desired_lane_offset: float = 0.0
var _lane_commit_timer: float = 0.0
var _stuck_timer: float = 0.0
var _total_stuck_timer: float = 0.0
var _reverse_timer: float = 0.0
var _reverse_steer_sign: float = 1.0
var _side_blocked_left: bool = false
var _side_blocked_right: bool = false
var _last_obs_cap: float = 99.0
var _tick_counter: int = 0
var _ray_query: PhysicsRayQueryParameters3D = null
var _ray_exclude: Array[RID] = []


func setup(
	target_vehicle: StreetVehicle,
	definition: RaceDefinition,
	diff: Difficulty = Difficulty.MEDIUM,
	profile: AIDriverProfile = null,
	slot_index: int = 0
) -> void:
	vehicle = target_vehicle
	race_definition = definition
	driver_profile = profile
	racer_slot_index = slot_index
	difficulty = (profile.difficulty as Difficulty) if profile != null else diff
	if vehicle:
		vehicle.set_ai_controlled(true)
		_ray_exclude = [vehicle.get_rid()]
	_ray_query = PhysicsRayQueryParameters3D.new()
	_ray_query.collision_mask = 1
	_ray_query.exclude = _ray_exclude
	reset_navigation()


func set_active(enabled: bool) -> void:
	active = enabled
	if not active and vehicle:
		vehicle.set_ai_inputs(0.0, 0.0, true)


func set_sensing_target(node: Node3D) -> void:
	sensing_target_node = node


func is_side_blocked_left() -> bool:
	return _side_blocked_left


func is_side_blocked_right() -> bool:
	return _side_blocked_right


func get_avoid_offset() -> float:
	return _avoid_offset


func reset_navigation() -> void:
	current_waypoint_idx = 0
	_avoid_offset = 0.0
	_desired_lane_offset = 0.0
	_lane_commit_timer = 0.0
	_stuck_timer = 0.0
	_total_stuck_timer = 0.0
	_reverse_timer = 0.0
	_side_blocked_left = false
	_side_blocked_right = false
	_last_obs_cap = 99.0
	_tick_counter = racer_slot_index
	if vehicle:
		vehicle.set_ai_inputs(0.0, 0.0, false)


func _exit_tree() -> void:
	_ray_query = null
	_ray_exclude.clear()
	sensing_target_node = null


func _get_max_lane_offset() -> float:
	if race_definition and "track_half_width" in race_definition:
		return maxf(DEFAULT_MAX_AVOID_OFFSET, float(race_definition.track_half_width) - 1.75)
	return DEFAULT_MAX_AVOID_OFFSET


func _physics_process(delta: float) -> void:
	if not active or not vehicle or not race_definition:
		return
	if is_inside_tree() and get_tree().paused:
		return
	if vehicle.race_controls_locked:
		vehicle.set_ai_inputs(0.0, 0.0, true)
		_stuck_timer = 0.0
		_total_stuck_timer = 0.0
		_reverse_timer = 0.0
		return

	# Brief post-impact recovery: let collision impulse play out without false stuck trigger
	if vehicle.has_method("is_impact_recovering") and bool(vehicle.call("is_impact_recovering")):
		_stuck_timer = 0.0
		_total_stuck_timer = 0.0
		_advance_waypoint_if_needed(race_definition.ai_waypoints)
		vehicle.set_ai_inputs(0.18, 0.0, false)
		return

	var wps := race_definition.ai_waypoints
	if wps.is_empty():
		return

	_tick_counter += 1
	_lane_commit_timer = maxf(0.0, _lane_commit_timer - delta)
	_advance_waypoint_if_needed(wps)
	var forward_speed := vehicle.get_forward_speed()
	var abs_speed := absf(forward_speed)

	# 1. Reverse-and-realign recovery if blocked against curb/wall/car
	if _reverse_timer > 0.0:
		_reverse_timer = maxf(0.0, _reverse_timer - delta)
		vehicle.set_ai_inputs(-0.72, _reverse_steer_sign, false)
		return

	if abs_speed < STUCK_SPEED_THRESHOLD:
		_stuck_timer += delta
		_total_stuck_timer += delta
		if _stuck_timer >= STUCK_TRIGGER_SEC:
			_stuck_timer = 0.0
			_reverse_timer = REVERSE_RECOVERY_SEC
			_reverse_steer_sign = _compute_recovery_steer_sign(wps)
			return
		if _total_stuck_timer >= HARD_RECOVERY_SEC:
			_recover_onto_waypoint(wps)
			return
	else:
		_stuck_timer = 0.0
		_total_stuck_timer = maxf(0.0, _total_stuck_timer - delta * 2.0)

	# Off-route recovery if pushed far off the circuit (elevation-safe)
	var cur_wp_pos := wps[current_waypoint_idx]["pos"] as Vector3
	var prev_idx := (current_waypoint_idx - 1 + wps.size()) % wps.size()
	var prev_wp_pos := wps[prev_idx]["pos"] as Vector3
	var v_xz := Vector2(vehicle.global_position.x, vehicle.global_position.z)
	var closest := Geometry2D.get_closest_point_to_segment(
		v_xz,
		Vector2(prev_wp_pos.x, prev_wp_pos.z),
		Vector2(cur_wp_pos.x, cur_wp_pos.z)
	)
	if v_xz.distance_to(closest) > OFF_ROUTE_RECOVER_DIST:
		_recover_onto_waypoint(wps)
		return

	# 2. Pure-pursuit lookahead target + personality line bias + obstacle avoidance offset
	var max_spd := maxf(vehicle.max_forward_speed, 1.0)
	var lookahead_dist := lerpf(10.5, 20.0, clampf(abs_speed / max_spd, 0.0, 1.0))
	var look_data := _sample_lookahead_point(wps, lookahead_dist)
	var target_pos: Vector3 = look_data["pos"]
	var tangent: Vector3 = look_data["tangent"]

	var should_sense := true
	if sensing_target_node and is_instance_valid(sensing_target_node) and sensing_target_node.is_inside_tree():
		var d_sq := vehicle.global_position.distance_squared_to(sensing_target_node.global_position)
		if d_sq > DISTANT_SENSOR_DIST_M * DISTANT_SENSOR_DIST_M:
			should_sense = (_tick_counter % 3 == 0)

	var obs_cap := _last_obs_cap
	if should_sense:
		var avoid_res := _evaluate_obstacle_avoidance(abs_speed, delta)
		obs_cap = float(avoid_res["speed_cap"])
		_last_obs_cap = obs_cap
	else:
		_avoid_offset = lerpf(_avoid_offset, _desired_lane_offset, clampf(3.0 * delta, 0.0, 1.0))

	var max_lane := _get_max_lane_offset()
	var line_bias := (driver_profile.corner_apex_bias * max_lane * 0.45) if driver_profile else 0.0
	var right_vec := Vector3(-tangent.z, 0.0, tangent.x).normalized()
	target_pos += right_vec * clampf(_avoid_offset + line_bias * (1.0 - minf(1.0, absf(_avoid_offset) / maxf(max_lane, 0.1))), -max_lane, max_lane)

	# 3. Steering toward target_pos
	var to_target := target_pos - vehicle.global_position
	to_target.y = 0.0
	var desired_yaw := atan2(-to_target.x, -to_target.z) if to_target.length_squared() > 0.01 else vehicle.rotation.y
	var yaw_err := angle_difference(vehicle.rotation.y, desired_yaw)

	var preset: Dictionary = DIFFICULTY_PRESETS.get(difficulty, DIFFICULTY_PRESETS[Difficulty.MEDIUM])
	var steer_gain := float(preset["steer_gain"])
	var steer_cmd := clampf(yaw_err * steer_gain, -1.0, 1.0)

	# 4. Speed control with curvature corner braking & obstacle slow-down
	var target_speed := _compute_target_speed(wps, absf(yaw_err), preset, obs_cap)
	var throttle := 0.0
	var handbrake := false

	var speed_err := target_speed - forward_speed
	if speed_err > 1.0:
		throttle = clampf(speed_err * 0.58, 0.52, 1.0)
	elif speed_err > -0.7:
		throttle = clampf(0.45 + speed_err * 0.30, 0.05, 0.85)
	elif speed_err < -3.2:
		throttle = -0.84 * (driver_profile.braking_aggression if driver_profile else 1.0)
		throttle = clampf(throttle, -1.0, -0.3)
		handbrake = absf(yaw_err) > 0.80 and forward_speed > 13.5
	else:
		throttle = -0.30

	vehicle.set_ai_inputs(throttle, steer_cmd, handbrake)


func _advance_waypoint_if_needed(wps: Array[Dictionary]) -> void:
	var n := wps.size()
	for _step in range(3):
		var cur_pos: Vector3 = wps[current_waypoint_idx]["pos"]
		var next_idx := (current_waypoint_idx + 1) % n
		var next_pos: Vector3 = wps[next_idx]["pos"]
		var seg := Vector2(next_pos.x - cur_pos.x, next_pos.z - cur_pos.z)
		var to_veh := Vector2(vehicle.global_position.x - cur_pos.x, vehicle.global_position.z - cur_pos.z)
		var dist := to_veh.length()
		var passed_plane := seg.length_squared() > 0.01 and seg.normalized().dot(to_veh) > 1.5
		if dist < WAYPOINT_ADVANCE_DIST or passed_plane:
			current_waypoint_idx = next_idx
		else:
			break


func _sample_lookahead_point(wps: Array[Dictionary], lookahead: float) -> Dictionary:
	var n := wps.size()
	var idx := current_waypoint_idx
	var cur := vehicle.global_position
	cur.y = 0.0
	var wp_pos: Vector3 = wps[idx]["pos"]
	var remaining := lookahead

	var seg_dir := Vector3(wp_pos.x - cur.x, 0.0, wp_pos.z - cur.z)
	var seg_len := seg_dir.length()
	if seg_len >= remaining and seg_len > 0.01:
		var t_dir := seg_dir / seg_len
		return {"pos": cur + t_dir * remaining, "tangent": t_dir}

	remaining -= seg_len
	cur = Vector3(wp_pos.x, 0.0, wp_pos.z)
	for _i in range(n):
		var nxt_idx := (idx + 1) % n
		var nxt_pos: Vector3 = wps[nxt_idx]["pos"]
		var step := Vector3(nxt_pos.x - cur.x, 0.0, nxt_pos.z - cur.z)
		var step_len := step.length()
		if step_len >= remaining and step_len > 0.01:
			var t_dir := step / step_len
			return {"pos": cur + t_dir * remaining, "tangent": t_dir}
		remaining -= step_len
		cur = Vector3(nxt_pos.x, 0.0, nxt_pos.z)
		idx = nxt_idx

	return {"pos": cur, "tangent": -vehicle.transform.basis.z}


func _compute_target_speed(wps: Array[Dictionary], abs_yaw_err: float, preset: Dictionary, obs_cap: float) -> float:
	var n := wps.size()
	var base_speed := float(wps[current_waypoint_idx].get("speed", 18.0))
	var look_cap := base_speed
	for offset in range(1, 5):
		var wi := (current_waypoint_idx + offset) % n
		look_cap = minf(look_cap, float(wps[wi].get("speed", 18.0)) + float(offset) * 1.8)

	var p_pace := driver_profile.pace_scale if driver_profile else 1.0
	var p_corner := driver_profile.corner_speed_scale if driver_profile else 1.0
	var jit := 1.0
	if driver_profile and driver_profile.consistency_jitter > 0.0:
		# Deterministic gentle corner-to-corner speed variation (zero randomness per frame, zero rubber-banding)
		jit = 1.0 + sin(float(current_waypoint_idx) * 1.7 + float(racer_slot_index) * 2.3) * driver_profile.consistency_jitter

	var corner_scale := float(preset["corner_scale"]) * p_corner
	var speed_scale := float(preset["speed_scale"]) * p_pace * jit
	var desired := minf(base_speed * speed_scale, look_cap * corner_scale)

	if abs_yaw_err > 0.42:
		desired = minf(desired, lerpf(19.0, 10.5, clampf((abs_yaw_err - 0.42) / 0.85, 0.0, 1.0)))

	return minf(desired, obs_cap)


func _evaluate_obstacle_avoidance(abs_speed: float, delta: float) -> Dictionary:
	var result := {"speed_cap": 99.0}
	if not vehicle.is_inside_tree() or not vehicle.get_world_3d() or not _ray_query:
		_side_blocked_left = false
		_side_blocked_right = false
		_avoid_offset = lerpf(_avoid_offset, 0.0, 4.0 * delta)
		return result

	var space := vehicle.get_world_3d().direct_space_state
	var origin := vehicle.global_position + Vector3(0.0, 0.65, 0.0)
	var fwd := -vehicle.transform.basis.z
	fwd.y = 0.0
	if fwd.length_squared() < 0.001:
		return result
	fwd = fwd.normalized()

	var ray_len := lerpf(9.0, 17.5, clampf(abs_speed / 24.0, 0.0, 1.0))
	var hit_center := _cast_whisker(space, origin, fwd, ray_len)
	var hit_left := _cast_whisker(space, origin, fwd.rotated(Vector3.UP, 0.36), ray_len * 0.88)
	var hit_right := _cast_whisker(space, origin, fwd.rotated(Vector3.UP, -0.36), ray_len * 0.88)
	# Side-by-side spatial awareness whiskers prevent merging into an adjacent racer
	var hit_side_l := _cast_whisker(space, origin, fwd.rotated(Vector3.UP, SIDE_WHISKER_ANGLE), SIDE_WHISKER_LEN)
	var hit_side_r := _cast_whisker(space, origin, fwd.rotated(Vector3.UP, -SIDE_WHISKER_ANGLE), SIDE_WHISKER_LEN)
	_side_blocked_left = not hit_side_l.is_empty()
	_side_blocked_right = not hit_side_r.is_empty()

	var max_lane := _get_max_lane_offset()
	var preset: Dictionary = DIFFICULTY_PRESETS.get(difficulty, DIFFICULTY_PRESETS[Difficulty.MEDIUM])
	var gain := float(preset["avoid_gain"]) * (driver_profile.overtake_eagerness if driver_profile else 1.0)
	var new_target := _desired_lane_offset

	if not hit_center.is_empty():
		var dist_c := origin.distance_to(hit_center["position"] as Vector3)
		var col_obj: Object = hit_center.get("collider")
		var is_veh := col_obj is Node and (col_obj as Node).is_in_group("vehicle")
		var d_left := origin.distance_to(hit_left["position"] as Vector3) if not hit_left.is_empty() else ray_len
		var d_right := origin.distance_to(hit_right["position"] as Vector3) if not hit_right.is_empty() else ray_len
		if _lane_commit_timer <= 0.0:
			var prefer_left := d_left >= d_right
			if _side_blocked_left and not _side_blocked_right:
				prefer_left = false
			elif _side_blocked_right and not _side_blocked_left:
				prefer_left = true
			new_target = (-max_lane if prefer_left else max_lane) * minf(1.0, gain)
			_lane_commit_timer = LANE_HOLD_HYSTERESIS_SEC
		if dist_c < 4.8 and not is_veh:
			result["speed_cap"] = 7.0
		elif dist_c < 6.0 and is_veh:
			if _side_blocked_left and _side_blocked_right:
				result["speed_cap"] = maxf(8.5, abs_speed * 0.78)
			elif absf(d_left - d_right) < 1.2:
				result["speed_cap"] = maxf(9.5, abs_speed * 0.85)
	elif not hit_left.is_empty() and hit_right.is_empty() and not _side_blocked_right:
		if _lane_commit_timer <= 0.0:
			new_target = minf(max_lane, 1.65 * gain)
			_lane_commit_timer = LANE_HOLD_HYSTERESIS_SEC * 0.6
	elif not hit_right.is_empty() and hit_left.is_empty() and not _side_blocked_left:
		if _lane_commit_timer <= 0.0:
			new_target = -minf(max_lane, 1.65 * gain)
			_lane_commit_timer = LANE_HOLD_HYSTERESIS_SEC * 0.6
	elif _side_blocked_left and not _side_blocked_right:
		new_target = maxf(0.0, _desired_lane_offset)
	elif _side_blocked_right and not _side_blocked_left:
		new_target = minf(0.0, _desired_lane_offset)
	elif _lane_commit_timer <= 0.0:
		new_target = 0.0

	# Clamp any move strictly away from a blocked side
	if _side_blocked_left and new_target < _avoid_offset:
		new_target = _avoid_offset
	if _side_blocked_right and new_target > _avoid_offset:
		new_target = _avoid_offset

	_desired_lane_offset = clampf(new_target, -max_lane, max_lane)
	_avoid_offset = lerpf(_avoid_offset, _desired_lane_offset, clampf(5.0 * delta, 0.0, 1.0))
	return result


func _cast_whisker(space: PhysicsDirectSpaceState3D, origin: Vector3, dir: Vector3, length: float) -> Dictionary:
	_ray_query.from = origin
	_ray_query.to = origin + dir * length
	return space.intersect_ray(_ray_query)


func _compute_recovery_steer_sign(wps: Array[Dictionary]) -> float:
	var wp_pos: Vector3 = wps[current_waypoint_idx]["pos"]
	var to_wp := wp_pos - vehicle.global_position
	to_wp.y = 0.0
	var desired_yaw := atan2(-to_wp.x, -to_wp.z) if to_wp.length_squared() > 0.01 else vehicle.rotation.y
	var yaw_err := angle_difference(vehicle.rotation.y, desired_yaw)
	return -1.0 if yaw_err >= 0.0 else 1.0


func _recover_onto_waypoint(wps: Array[Dictionary]) -> void:
	var prev_idx := (current_waypoint_idx - 1 + wps.size()) % wps.size()
	var from_pos: Vector3 = wps[prev_idx]["pos"]
	var to_pos: Vector3 = wps[current_waypoint_idx]["pos"]
	var seg := to_pos - from_pos
	seg.y = 0.0
	var yaw := atan2(-seg.x, -seg.z) if seg.length_squared() > 0.01 else vehicle.rotation.y
	# Elevation-safe recovery: derive Y from actual waypoint track surface elevation
	var safe_y := from_pos.y + 0.12
	vehicle.global_transform = Transform3D(Basis(Vector3.UP, yaw), Vector3(from_pos.x, safe_y, from_pos.z))
	vehicle.velocity = Vector3.ZERO
	vehicle._forward_speed = 0.0
	vehicle._steer_angle = 0.0
	_stuck_timer = 0.0
	_total_stuck_timer = 0.0
	_reverse_timer = 0.0
	_avoid_offset = 0.0
	_desired_lane_offset = 0.0
	_lane_commit_timer = 0.0
