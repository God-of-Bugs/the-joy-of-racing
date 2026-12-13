## Reusable AI Racing Driver Controller for THE JOY OF RACING.
## Uses closed-loop waypoint navigation with curvature lookahead, corner braking,
## forward raycast obstacle avoidance / safe overtaking, and stuck recovery.
class_name RaceAIController
extends Node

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
		"speed_scale": 0.98,
		"corner_scale": 1.02,
		"steer_gain": 2.75,
		"avoid_gain": 1.4,
	},
}

const WAYPOINT_ADVANCE_DIST := 9.5
const MAX_AVOID_OFFSET := 2.2
const STUCK_SPEED_THRESHOLD := 1.15
const STUCK_TRIGGER_SEC := 1.35
const REVERSE_RECOVERY_SEC := 0.85
const HARD_RECOVERY_SEC := 4.8
const OFF_ROUTE_RECOVER_DIST := 34.0

@export var difficulty: Difficulty = Difficulty.MEDIUM

var vehicle: StreetVehicle = null
var race_definition: RaceDefinition = null
var active: bool = false
var current_waypoint_idx: int = 0

var _avoid_offset: float = 0.0
var _stuck_timer: float = 0.0
var _total_stuck_timer: float = 0.0
var _reverse_timer: float = 0.0
var _reverse_steer_sign: float = 1.0
var _ray_query: PhysicsRayQueryParameters3D = null
var _ray_exclude: Array[RID] = []


func setup(target_vehicle: StreetVehicle, definition: RaceDefinition, diff: Difficulty = Difficulty.MEDIUM) -> void:
	vehicle = target_vehicle
	race_definition = definition
	difficulty = diff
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


func reset_navigation() -> void:
	current_waypoint_idx = 0
	_avoid_offset = 0.0
	_stuck_timer = 0.0
	_total_stuck_timer = 0.0
	_reverse_timer = 0.0
	if vehicle:
		vehicle.set_ai_inputs(0.0, 0.0, false)


func _exit_tree() -> void:
	_ray_query = null
	_ray_exclude.clear()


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

	var wps := race_definition.ai_waypoints
	if wps.is_empty():
		return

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

	# Off-route recovery if pushed far off the circuit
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

	# 2. Pure-pursuit lookahead target + obstacle avoidance offset
	var lookahead_dist := lerpf(10.0, 17.5, clampf(abs_speed / maxf(vehicle.max_forward_speed, 1.0), 0.0, 1.0))
	var look_data := _sample_lookahead_point(wps, lookahead_dist)
	var target_pos: Vector3 = look_data["pos"]
	var tangent: Vector3 = look_data["tangent"]

	var avoid_res := _evaluate_obstacle_avoidance(abs_speed, delta)
	var right_vec := Vector3(-tangent.z, 0.0, tangent.x).normalized()
	target_pos += right_vec * _avoid_offset

	# 3. Steering toward target_pos
	var to_target := target_pos - vehicle.global_position
	to_target.y = 0.0
	var desired_yaw := atan2(-to_target.x, -to_target.z) if to_target.length_squared() > 0.01 else vehicle.rotation.y
	var yaw_err := angle_difference(vehicle.rotation.y, desired_yaw)

	var preset: Dictionary = DIFFICULTY_PRESETS.get(difficulty, DIFFICULTY_PRESETS[Difficulty.MEDIUM])
	var steer_gain := float(preset["steer_gain"])
	var steer_cmd := clampf(yaw_err * steer_gain, -1.0, 1.0)

	# 4. Speed control with curvature corner braking & obstacle slow-down
	var target_speed := _compute_target_speed(wps, absf(yaw_err), preset, float(avoid_res["speed_cap"]))
	var throttle := 0.0
	var handbrake := false

	var speed_err := target_speed - forward_speed
	if speed_err > 1.0:
		throttle = clampf(speed_err * 0.55, 0.50, 1.0)
	elif speed_err > -0.7:
		throttle = clampf(0.45 + speed_err * 0.30, 0.05, 0.85)
	elif speed_err < -3.2:
		throttle = -0.82
		handbrake = absf(yaw_err) > 0.78 and forward_speed > 13.0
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
	for offset in range(1, 4):
		var wi := (current_waypoint_idx + offset) % n
		look_cap = minf(look_cap, float(wps[wi].get("speed", 18.0)) + float(offset) * 1.6)

	var corner_scale := float(preset["corner_scale"])
	var speed_scale := float(preset["speed_scale"])
	var desired := minf(base_speed * speed_scale, look_cap * corner_scale)

	# Slow further only for genuinely sharp heading mismatches (avoid unnecessary braking on sweepers)
	if abs_yaw_err > 0.42:
		desired = minf(desired, lerpf(18.5, 10.5, clampf((abs_yaw_err - 0.42) / 0.85, 0.0, 1.0)))

	return minf(desired, obs_cap)


func _evaluate_obstacle_avoidance(abs_speed: float, delta: float) -> Dictionary:
	var result := {"speed_cap": 99.0}
	if not vehicle.is_inside_tree() or not vehicle.get_world_3d() or not _ray_query:
		_avoid_offset = lerpf(_avoid_offset, 0.0, 4.0 * delta)
		return result

	var space := vehicle.get_world_3d().direct_space_state
	var origin := vehicle.global_position + Vector3(0.0, 0.65, 0.0)
	var fwd := -vehicle.transform.basis.z
	fwd.y = 0.0
	if fwd.length_squared() < 0.001:
		return result
	fwd = fwd.normalized()

	var ray_len := lerpf(8.5, 15.0, clampf(abs_speed / 20.0, 0.0, 1.0))
	var hit_center := _cast_whisker(space, origin, fwd, ray_len)
	var hit_left := _cast_whisker(space, origin, fwd.rotated(Vector3.UP, 0.36), ray_len * 0.88)
	var hit_right := _cast_whisker(space, origin, fwd.rotated(Vector3.UP, -0.36), ray_len * 0.88)

	var desired_offset := 0.0
	var preset: Dictionary = DIFFICULTY_PRESETS.get(difficulty, DIFFICULTY_PRESETS[Difficulty.MEDIUM])
	var gain := float(preset["avoid_gain"])

	if not hit_center.is_empty():
		var dist_c := origin.distance_to(hit_center["position"] as Vector3)
		var col_obj: Object = hit_center.get("collider")
		var is_veh := col_obj is Node and (col_obj as Node).is_in_group("vehicle")
		var d_left := origin.distance_to(hit_left["position"] as Vector3) if not hit_left.is_empty() else ray_len
		var d_right := origin.distance_to(hit_right["position"] as Vector3) if not hit_right.is_empty() else ray_len
		# Pick wider side for overtaking / steering around obstacle
		desired_offset = (-MAX_AVOID_OFFSET if d_left >= d_right else MAX_AVOID_OFFSET) * gain
		if dist_c < 4.8 and not is_veh:
			result["speed_cap"] = 7.0
		elif dist_c < 5.5 and is_veh and absf(d_left - d_right) < 1.2:
			result["speed_cap"] = maxf(9.0, abs_speed * 0.82)
	elif not hit_left.is_empty() and hit_right.is_empty():
		desired_offset = 1.45 * gain
	elif not hit_right.is_empty() and hit_left.is_empty():
		desired_offset = -1.45 * gain

	desired_offset = clampf(desired_offset, -MAX_AVOID_OFFSET, MAX_AVOID_OFFSET)
	_avoid_offset = lerpf(_avoid_offset, desired_offset, clampf(5.5 * delta, 0.0, 1.0))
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
	vehicle.global_transform = Transform3D(Basis(Vector3.UP, yaw), Vector3(from_pos.x, 0.10, from_pos.z))
	vehicle.velocity = Vector3.ZERO
	vehicle._forward_speed = 0.0
	vehicle._steer_angle = 0.0
	_stuck_timer = 0.0
	_total_stuck_timer = 0.0
	_reverse_timer = 0.0
	_avoid_offset = 0.0
