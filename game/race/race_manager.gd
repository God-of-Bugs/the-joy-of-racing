## Reusable RaceManager orchestrating race state, countdown, ordered checkpoints,
## lap progression, timing, per-racer standings, off-route checks, and synchronized restarts.
class_name RaceManager
extends Node3D

const RaceDefScript := preload("res://game/race/race_definition.gd")
const RaceGateScript := preload("res://game/race/race_checkpoint.gd")
const WorldMapDatabaseScript := preload("res://game/world/map/world_map_database.gd")
const StreetInput := preload("res://game/core/street_input.gd")

const WRONG_WAY_HEADING_DOT := -0.35
const WRONG_WAY_MIN_FORWARD_SPEED := 3.5
const WRONG_WAY_MIN_BACK_PROGRESS := -2.5
const WRONG_WAY_SUSTAIN_SEC := 0.80
const WRONG_WAY_RECOVERY_SEC := 0.45
const WRONG_WAY_GRACE_SEC := 1.00

enum RaceState { IDLE, COUNTDOWN, RACING, PAUSED, COMPLETED }

signal race_state_changed(new_state: int)
signal countdown_tick(seconds_remaining: int, display_text: String)
signal checkpoint_passed(cp_index: int, total_checkpoints: int, lap: int)
signal wrong_checkpoint_crossed(crossed_index: int, expected_index: int)
signal lap_changed(current_lap: int, total_laps: int)
signal off_route_changed(is_off_route: bool)
signal wrong_way_changed(is_wrong_way: bool)
signal racer_finished(racer_id: String, racer_name: String, rank: int, finish_time: float)
signal race_completed(results: Dictionary)
signal race_restarted
signal race_notice_requested(message: String)

@export var race_definition: RaceDefinition = null

var state: RaceState = RaceState.IDLE
var current_lap: int = 1
var next_checkpoint_idx: int = 0
var race_time: float = 0.0
var lap_start_time: float = 0.0
var lap_times: Array[float] = []
var is_off_route: bool = false
var is_wrong_way: bool = false

var _vehicle: StreetVehicle = null
var _player: StreetPlayer = null
var _streamer: Node = null
var _start_gate: RaceCheckpoint = null
var _checkpoints: Array[RaceCheckpoint] = []
var _racers: Array[Dictionary] = []
var _countdown_timer: float = 0.0
var _last_countdown_int: int = -1
var _finish_triggered: bool = false
var _finish_order_counter: int = 0
var _start_cooldown_until_ms: int = 0
var _wrong_cp_cooldown_until_ms: int = 0
var _pre_pause_state: RaceState = RaceState.IDLE
var _route_points: PackedVector2Array = PackedVector2Array()
var _route_cum_dist: PackedFloat32Array = PackedFloat32Array()
var _route_total_len: float = 0.0
var _gate_wp_indices: PackedInt32Array = PackedInt32Array()
var _wrong_way_timer: float = 0.0
var _wrong_way_recover_timer: float = 0.0
var _wrong_way_grace_timer: float = 0.0


func setup(
	definition: RaceDefinition,
	vehicle: StreetVehicle,
	player: StreetPlayer,
	streamer: Node = null
) -> void:
	race_definition = definition if definition else RaceDefScript.create_downtown_circuit()
	_vehicle = vehicle
	_player = player
	_streamer = streamer
	_racers.clear()
	if _vehicle:
		_racers.append(_make_racer_entry("player", "You", true, _vehicle, null, 0))
	_rebuild_gates()
	_rebuild_route_cache()
	_set_state(RaceState.IDLE)
	_refresh_gate_visuals()


func update_player_vehicle(new_vehicle: StreetVehicle) -> bool:
	if not new_vehicle or not is_instance_valid(new_vehicle):
		return false
	if is_race_active():
		push_warning("[RaceManager] Cannot swap player vehicle while race is active.")
		return false
	_vehicle = new_vehicle
	var updated := false
	for r in _racers:
		if bool(r.get("is_player", false)):
			r["vehicle"] = new_vehicle
			updated = true
			break
	if not updated:
		_racers.insert(0, _make_racer_entry("player", "You", true, new_vehicle, null, 0))
	return true


func register_ai_racer(
	racer_id: String,
	display_name: String,
	ai_vehicle: StreetVehicle,
	ai_controller: RaceAIController,
	grid_slot_idx: int = 1
) -> void:
	if not ai_vehicle:
		return
	for existing in _racers:
		if existing["vehicle"] == ai_vehicle:
			return
	_racers.append(_make_racer_entry(racer_id, display_name, false, ai_vehicle, ai_controller, grid_slot_idx))


func _make_racer_entry(
	racer_id: String,
	display_name: String,
	is_player: bool,
	veh: StreetVehicle,
	ai_ctrl: RaceAIController,
	slot_idx: int
) -> Dictionary:
	return {
		"id": racer_id,
		"name": display_name,
		"is_player": is_player,
		"vehicle": veh,
		"ai": ai_ctrl,
		"grid_slot": slot_idx,
		"current_lap": 1,
		"next_checkpoint_idx": 0,
		"lap_start_time": 0.0,
		"lap_times": [] as Array[float],
		"finished": false,
		"finish_time": 0.0,
		"finish_rank": 0,
	}


func _sync_streamer_anchors(active_only: bool = true) -> void:
	if not _streamer or not _streamer.has_method("set_tracked_anchors"):
		return
	var anchors: Array[Node3D] = []
	if active_only:
		for r in _racers:
			if not bool(r["is_player"]) and is_instance_valid(r["vehicle"]):
				anchors.append(r["vehicle"] as Node3D)
	_streamer.set_tracked_anchors(anchors)


func _rebuild_gates() -> void:
	for child in get_children():
		child.queue_free()
	_checkpoints.clear()
	_start_gate = null

	if not race_definition:
		return

	_start_gate = RaceGateScript.new()
	_start_gate.position = race_definition.start_gate_pos
	_start_gate.rotation.y = race_definition.start_gate_yaw
	_start_gate.configure(-1, true, "Start / Finish", race_definition.start_gate_size)
	_start_gate.gate_triggered.connect(_on_gate_triggered)
	add_child(_start_gate)

	for i in range(race_definition.checkpoints.size()):
		var cp_data: Dictionary = race_definition.checkpoints[i]
		var cp := RaceGateScript.new()
		cp.position = cp_data.get("pos", Vector3.ZERO) as Vector3
		cp.rotation.y = float(cp_data.get("yaw", 0.0))
		var cp_size: Vector3 = cp_data.get("size", Vector3(9.0, 4.5, 4.5)) as Vector3
		var cp_label := String(cp_data.get("label", "Checkpoint %d" % (i + 1)))
		cp.configure(i, false, cp_label, cp_size)
		cp.gate_triggered.connect(_on_gate_triggered)
		add_child(cp)
		_checkpoints.append(cp)


func _process(delta: float) -> void:
	if not race_definition:
		return

	if is_inside_tree() and get_tree().paused:
		return

	match state:
		RaceState.COUNTDOWN:
			_countdown_timer = maxf(0.0, _countdown_timer - delta)
			var ceil_sec := int(ceilf(_countdown_timer))
			if ceil_sec != _last_countdown_int and ceil_sec > 0:
				_last_countdown_int = ceil_sec
				countdown_tick.emit(ceil_sec, str(ceil_sec))
			if _countdown_timer <= 0.0:
				_begin_racing()
		RaceState.RACING:
			race_time += delta
			_update_off_route_check(delta)


func start_race() -> bool:
	if state != RaceState.IDLE:
		return false
	if not race_definition or not _vehicle or not _vehicle.is_occupied:
		return false
	var now_ms := Time.get_ticks_msec()
	if now_ms < _start_cooldown_until_ms:
		return false

	_reset_run_counters()
	if _streamer and _streamer.has_method("prewarm_region_sync") and not race_definition.region_id.is_empty():
		_streamer.prewarm_region_sync(race_definition.region_id)
	_place_all_racers_on_start_grid(true)
	_countdown_timer = float(max(1, race_definition.countdown_seconds))
	_last_countdown_int = int(ceilf(_countdown_timer))
	_set_state(RaceState.COUNTDOWN)
	_refresh_gate_visuals()
	countdown_tick.emit(_last_countdown_int, str(_last_countdown_int))
	return true


func restart_race() -> bool:
	if not race_definition or not _vehicle:
		return false
	if not _vehicle.is_occupied and _player:
		_vehicle.enter_vehicle(_player)

	_reset_run_counters()
	if _streamer and _streamer.has_method("prewarm_region_sync") and not race_definition.region_id.is_empty():
		_streamer.prewarm_region_sync(race_definition.region_id)
	_place_all_racers_on_start_grid(true)
	_countdown_timer = float(max(1, race_definition.countdown_seconds))
	_last_countdown_int = int(ceilf(_countdown_timer))
	_set_state(RaceState.COUNTDOWN)
	_refresh_gate_visuals()
	race_restarted.emit()
	countdown_tick.emit(_last_countdown_int, str(_last_countdown_int))
	return true


func abort_to_free_roam() -> void:
	_reset_run_counters()
	for r in _racers:
		var veh := r["vehicle"] as StreetVehicle
		var ai := r["ai"] as RaceAIController
		if ai:
			ai.set_active(false)
			ai.reset_navigation()
		if veh:
			veh.race_controls_locked = false
			if not bool(r["is_player"]):
				_place_vehicle_at_transform(veh, race_definition.get_grid_slot(int(r["grid_slot"])))
	_start_cooldown_until_ms = Time.get_ticks_msec() + int(roundf(race_definition.start_retrigger_cooldown * 1000.0)) if race_definition else 0
	_sync_streamer_anchors(false)
	_set_state(RaceState.IDLE)
	_refresh_gate_visuals()


func notify_pause_changed(is_paused: bool) -> void:
	if is_paused:
		_wrong_way_timer = 0.0
		_wrong_way_recover_timer = 0.0
		_set_wrong_way(false)
		if state == RaceState.COUNTDOWN or state == RaceState.RACING:
			_pre_pause_state = state
			_set_state(RaceState.PAUSED)
	else:
		if state == RaceState.PAUSED:
			_set_state(_pre_pause_state)


func _begin_racing() -> void:
	race_time = 0.0
	lap_start_time = 0.0
	_wrong_way_timer = 0.0
	_wrong_way_recover_timer = 0.0
	_wrong_way_grace_timer = WRONG_WAY_GRACE_SEC
	_set_wrong_way(false)
	for r in _racers:
		r["lap_start_time"] = 0.0
		var veh := r["vehicle"] as StreetVehicle
		var ai := r["ai"] as RaceAIController
		if veh:
			veh.race_controls_locked = false
		if ai:
			ai.set_active(true)
	_set_state(RaceState.RACING)
	_refresh_gate_visuals()
	countdown_tick.emit(0, "GO!")
	lap_changed.emit(current_lap, race_definition.total_laps)


func _reset_run_counters() -> void:
	current_lap = 1
	next_checkpoint_idx = 0
	race_time = 0.0
	lap_start_time = 0.0
	lap_times.clear()
	_finish_triggered = false
	_finish_order_counter = 0
	_set_off_route(false)
	_wrong_way_timer = 0.0
	_wrong_way_recover_timer = 0.0
	_wrong_way_grace_timer = 0.0
	_set_wrong_way(false)
	for r in _racers:
		r["current_lap"] = 1
		r["next_checkpoint_idx"] = 0
		r["lap_start_time"] = 0.0
		(r["lap_times"] as Array[float]).clear()
		r["finished"] = false
		r["finish_time"] = 0.0
		r["finish_rank"] = 0
		var ai := r["ai"] as RaceAIController
		if ai:
			ai.set_active(false)
			ai.reset_navigation()


func _place_all_racers_on_start_grid(lock_controls: bool) -> void:
	if not race_definition:
		return
	for r in _racers:
		var veh := r["vehicle"] as StreetVehicle
		if not veh:
			continue
		var xf := race_definition.get_grid_slot(int(r["grid_slot"]))
		_place_vehicle_at_transform(veh, xf)
		veh.race_controls_locked = lock_controls
	_sync_streamer_anchors()
	if _streamer and _streamer.has_method("force_update_streaming") and _vehicle:
		_streamer.force_update_streaming(_vehicle.global_position)


func _place_vehicle_at_transform(veh: StreetVehicle, xf: Transform3D) -> void:
	veh.global_transform = xf
	veh.velocity = Vector3.ZERO
	veh._forward_speed = 0.0
	veh._prev_forward_speed = 0.0
	veh._steer_angle = 0.0
	veh._chase_world_yaw = veh.rotation.y
	veh._orbit_yaw_offset = 0.0
	if veh.ai_controlled:
		veh.set_ai_inputs(0.0, 0.0, true)


func _find_racer_for_body(body: Node3D) -> Dictionary:
	for r in _racers:
		if r["vehicle"] == body:
			return r
	return {}


func _on_gate_triggered(gate: RaceCheckpoint, body: Node3D) -> void:
	if not body:
		return
	var racer := _find_racer_for_body(body)
	if racer.is_empty():
		return
	var is_player: bool = bool(racer["is_player"])
	if is_player and not (racer["vehicle"] as StreetVehicle).is_occupied:
		return

	if gate.is_finish_gate:
		_handle_finish_gate_crossed(racer)
	else:
		_handle_checkpoint_crossed(racer, gate.checkpoint_index)


func _handle_finish_gate_crossed(racer: Dictionary) -> void:
	var is_player: bool = bool(racer["is_player"])
	if state == RaceState.IDLE:
		if is_player:
			start_race()
		return
	if state != RaceState.RACING or bool(racer["finished"]):
		return

	var total_cps := _checkpoints.size()
	var r_cp := int(racer["next_checkpoint_idx"])
	if r_cp < total_cps:
		if is_player:
			var now_ms := Time.get_ticks_msec()
			if now_ms >= _wrong_cp_cooldown_until_ms:
				_wrong_cp_cooldown_until_ms = now_ms + 1800
				race_notice_requested.emit("Complete remaining checkpoints (%d / %d) before finish!" % [r_cp, total_cps])
		return

	# Valid lap / finish crossing
	var lap_duration := race_time - float(racer["lap_start_time"])
	(racer["lap_times"] as Array[float]).append(lap_duration)
	racer["lap_start_time"] = race_time

	var r_lap := int(racer["current_lap"])
	if r_lap < race_definition.total_laps:
		r_lap += 1
		racer["current_lap"] = r_lap
		racer["next_checkpoint_idx"] = 0
		if is_player:
			current_lap = r_lap
			next_checkpoint_idx = 0
			lap_start_time = race_time
			lap_times = (racer["lap_times"] as Array[float]).duplicate()
			_wrong_way_grace_timer = WRONG_WAY_GRACE_SEC
			_wrong_way_timer = 0.0
			_set_wrong_way(false)
			_refresh_gate_visuals()
			lap_changed.emit(current_lap, race_definition.total_laps)
			race_notice_requested.emit("LAP %d / %d" % [current_lap, race_definition.total_laps])
	else:
		_finish_order_counter += 1
		racer["finished"] = true
		racer["finish_time"] = race_time
		racer["finish_rank"] = _finish_order_counter
		racer_finished.emit(String(racer["id"]), String(racer["name"]), _finish_order_counter, race_time)

		if is_player:
			lap_times = (racer["lap_times"] as Array[float]).duplicate()
			_complete_race()
		else:
			var ai := racer["ai"] as RaceAIController
			var veh := racer["vehicle"] as StreetVehicle
			if ai:
				ai.set_active(false)
			if veh:
				veh.race_controls_locked = true
			race_notice_requested.emit("%s FINISHED #%d!" % [String(racer["name"]).to_upper(), _finish_order_counter])


func _handle_checkpoint_crossed(racer: Dictionary, cp_idx: int) -> void:
	if state != RaceState.RACING or bool(racer["finished"]):
		return

	var is_player: bool = bool(racer["is_player"])
	var expected := int(racer["next_checkpoint_idx"])
	if cp_idx == expected:
		racer["next_checkpoint_idx"] = expected + 1
		if is_player:
			next_checkpoint_idx = expected + 1
			_set_off_route(false)
			_wrong_way_grace_timer = WRONG_WAY_GRACE_SEC
			_wrong_way_timer = 0.0
			_set_wrong_way(false)
			_refresh_gate_visuals()
			checkpoint_passed.emit(next_checkpoint_idx, _checkpoints.size(), current_lap)
	elif is_player:
		var now_ms := Time.get_ticks_msec()
		if now_ms >= _wrong_cp_cooldown_until_ms:
			_wrong_cp_cooldown_until_ms = now_ms + 1600
			wrong_checkpoint_crossed.emit(cp_idx, expected)
			race_notice_requested.emit("WRONG CHECKPOINT — Head to CP %d" % (expected + 1))


func _complete_race() -> void:
	if _finish_triggered:
		return
	_finish_triggered = true
	StreetInput.release_all_virtual_controls()
	for r in _racers:
		var veh := r["vehicle"] as StreetVehicle
		var ai := r["ai"] as RaceAIController
		if ai:
			ai.set_active(false)
		if veh:
			veh.race_controls_locked = true
	_set_off_route(false)
	_wrong_way_timer = 0.0
	_wrong_way_recover_timer = 0.0
	_wrong_way_grace_timer = 0.0
	_set_wrong_way(false)
	_sync_streamer_anchors(false)
	_set_state(RaceState.COMPLETED)
	_refresh_gate_visuals()

	var best_lap := race_time
	for lt in lap_times:
		if lt < best_lap:
			best_lap = lt

	var standings := get_sorted_standings()
	var player_rank := get_player_rank()

	var results := {
		"race_id": race_definition.race_id,
		"race_name": race_definition.race_name,
		"total_time": race_time,
		"total_laps": race_definition.total_laps,
		"checkpoints_per_lap": _checkpoints.size(),
		"lap_times": lap_times.duplicate(),
		"best_lap": best_lap,
		"player_rank": player_rank,
		"total_racers": _racers.size(),
		"standings": standings,
	}
	race_completed.emit(results)


func get_sorted_standings() -> Array[Dictionary]:
	var entries: Array[Dictionary] = []
	for r in _racers:
		var veh := r["vehicle"] as Node3D
		var cp_idx := int(r["next_checkpoint_idx"])
		var target_pos := get_target_position_for_cp(cp_idx)
		var dist := veh.global_position.distance_to(target_pos) if veh else 0.0
		var score := float(int(r["current_lap"])) * 100000.0 + float(cp_idx) * 1000.0 - dist
		entries.append({
			"id": String(r["id"]),
			"name": String(r["name"]),
			"is_player": bool(r["is_player"]),
			"finished": bool(r["finished"]),
			"finish_rank": int(r["finish_rank"]),
			"finish_time": float(r["finish_time"]),
			"current_lap": int(r["current_lap"]),
			"next_checkpoint_idx": cp_idx,
			"score": score,
		})

	entries.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		var af := bool(a["finished"])
		var bf := bool(b["finished"])
		if af != bf:
			return af
		if af and bf:
			return int(a["finish_rank"]) < int(b["finish_rank"])
		return float(a["score"]) > float(b["score"])
	)
	for i in range(entries.size()):
		entries[i]["rank"] = i + 1
	return entries


func get_player_rank() -> int:
	var standings := get_sorted_standings()
	for s in standings:
		if bool(s["is_player"]):
			return int(s["rank"])
	return 1


func get_total_racers() -> int:
	return max(1, _racers.size())


func get_target_position_for_cp(cp_idx: int) -> Vector3:
	if not race_definition:
		return Vector3.ZERO
	if cp_idx < _checkpoints.size():
		return _checkpoints[cp_idx].global_position
	return race_definition.start_gate_pos


func _rebuild_route_cache() -> void:
	_route_points = PackedVector2Array()
	_route_cum_dist = PackedFloat32Array()
	_route_total_len = 0.0
	_gate_wp_indices = PackedInt32Array()
	if not race_definition:
		return
	_route_points = WorldMapDatabaseScript.extract_route_points(race_definition)
	if _route_points.size() < 2:
		return
	_route_cum_dist = WorldMapDatabaseScript.build_cumulative_distances(_route_points)
	if _route_cum_dist.size() == _route_points.size() + 1:
		_route_total_len = _route_cum_dist[_route_cum_dist.size() - 1]
	for cp: Dictionary in race_definition.checkpoints:
		var cp_p: Vector3 = cp.get("pos", Vector3.ZERO) as Vector3
		_gate_wp_indices.append(WorldMapDatabaseScript.find_nearest_waypoint_index(_route_points, Vector2(cp_p.x, cp_p.z)))
	_gate_wp_indices.append(WorldMapDatabaseScript.find_nearest_waypoint_index(_route_points, Vector2(race_definition.start_gate_pos.x, race_definition.start_gate_pos.z)))


func _sample_player_route_projection() -> Dictionary:
	if not _vehicle or _route_points.size() < 2:
		return {"valid": false, "point": Vector2.ZERO, "tangent": Vector2(0.0, 1.0), "distance": 0.0, "seg_idx": -1, "arc_s": 0.0}
	var n: int = _route_points.size()
	var g_count: int = _gate_wp_indices.size()
	if g_count >= 2:
		var target_gate: int = clampi(next_checkpoint_idx, 0, g_count - 1)
		var prev_gate: int = (target_gate - 1 + g_count) % g_count
		var w_start: int = (int(_gate_wp_indices[prev_gate]) - 2 + n) % n
		var w_end: int = (int(_gate_wp_indices[target_gate]) + 1) % n
		return WorldMapDatabaseScript.sample_projection_on_points(_route_points, _route_cum_dist, _route_total_len, _vehicle.global_position, w_start, w_end)
	return WorldMapDatabaseScript.sample_projection_on_points(_route_points, _route_cum_dist, _route_total_len, _vehicle.global_position)


func _update_off_route_check(delta: float = 0.016) -> void:
	if state != RaceState.RACING or not _vehicle or not is_instance_valid(_vehicle) or not race_definition or not _vehicle.is_occupied:
		_wrong_way_timer = 0.0
		_wrong_way_recover_timer = 0.0
		_set_off_route(false)
		_set_wrong_way(false)
		return

	var dist: float = 0.0
	var proj := _sample_player_route_projection()
	if bool(proj.get("valid", false)):
		dist = float(proj["distance"])
	else:
		var target_pos := get_active_target_position()
		var prev_pos := _get_previous_waypoint_position()
		var v_xz := Vector2(_vehicle.global_position.x, _vehicle.global_position.z)
		var a_xz := Vector2(prev_pos.x, prev_pos.z)
		var b_xz := Vector2(target_pos.x, target_pos.z)
		var closest := Geometry2D.get_closest_point_to_segment(v_xz, a_xz, b_xz)
		dist = v_xz.distance_to(closest)
	_set_off_route(dist > race_definition.off_route_warning_distance)

	if _wrong_way_grace_timer > 0.0:
		_wrong_way_grace_timer = maxf(0.0, _wrong_way_grace_timer - delta)
		_wrong_way_timer = 0.0
		_wrong_way_recover_timer = 0.0
		_set_wrong_way(false)
		return

	if not bool(proj.get("valid", false)):
		_wrong_way_timer = 0.0
		_wrong_way_recover_timer = 0.0
		_set_wrong_way(false)
		return

	var track_fwd: Vector2 = proj["tangent"] as Vector2
	var car_fwd_v3: Vector3 = -_vehicle.global_transform.basis.z
	var car_fwd := Vector2(car_fwd_v3.x, car_fwd_v3.z)
	if car_fwd.length_squared() < 0.0001:
		return
	car_fwd = car_fwd.normalized()

	var heading_dot: float = car_fwd.dot(track_fwd)
	var fwd_speed: float = _vehicle.get_forward_speed()
	var vel_xz := Vector2(_vehicle.velocity.x, _vehicle.velocity.z)
	var progress_vel: float = vel_xz.dot(track_fwd)

	var sustained_wrong_drive: bool = (
		heading_dot < WRONG_WAY_HEADING_DOT
		and fwd_speed > WRONG_WAY_MIN_FORWARD_SPEED
		and progress_vel < WRONG_WAY_MIN_BACK_PROGRESS
	)

	if sustained_wrong_drive:
		_wrong_way_recover_timer = 0.0
		_wrong_way_timer += delta
		if _wrong_way_timer >= WRONG_WAY_SUSTAIN_SEC:
			_set_wrong_way(true)
	else:
		_wrong_way_timer = maxf(0.0, _wrong_way_timer - delta * 2.5)
		if is_wrong_way:
			if heading_dot > 0.0 or progress_vel >= 0.5:
				_set_wrong_way(false)
				_wrong_way_recover_timer = 0.0
			elif absf(fwd_speed) < 1.5 or fwd_speed < -0.5:
				_wrong_way_recover_timer += delta
				if _wrong_way_recover_timer >= WRONG_WAY_RECOVERY_SEC:
					_set_wrong_way(false)
					_wrong_way_recover_timer = 0.0


func _set_off_route(flag: bool) -> void:
	if is_off_route != flag:
		is_off_route = flag
		off_route_changed.emit(flag)


func _set_wrong_way(flag: bool) -> void:
	if is_wrong_way != flag:
		is_wrong_way = flag
		wrong_way_changed.emit(flag)


func _get_previous_waypoint_position() -> Vector3:
	if next_checkpoint_idx <= 0:
		return race_definition.start_gate_pos
	return _checkpoints[clampi(next_checkpoint_idx - 1, 0, _checkpoints.size() - 1)].global_position


func get_active_target_position() -> Vector3:
	if not race_definition:
		return Vector3.ZERO
	if is_race_active() and next_checkpoint_idx < _checkpoints.size():
		return _checkpoints[next_checkpoint_idx].global_position
	return race_definition.start_gate_pos


func get_active_target_label() -> String:
	if not race_definition:
		return "START / FINISH"
	if state == RaceState.IDLE:
		return "START GRID"
	if is_race_active() and next_checkpoint_idx < _checkpoints.size():
		return "CP %d (%s)" % [next_checkpoint_idx + 1, _checkpoints[next_checkpoint_idx].gate_label]
	return "FINISH LINE"


func get_compact_target_label() -> String:
	if not race_definition or state == RaceState.IDLE:
		return "START GRID"
	if is_race_active() and next_checkpoint_idx < _checkpoints.size():
		return "CP %d" % (next_checkpoint_idx + 1)
	return "FINISH LINE"


func is_finish_leg_active() -> bool:
	return is_race_active() and next_checkpoint_idx >= _checkpoints.size()


func get_active_gate_index() -> int:
	if next_checkpoint_idx < _checkpoints.size():
		return next_checkpoint_idx
	return _checkpoints.size()


func is_race_active() -> bool:
	return state == RaceState.COUNTDOWN or state == RaceState.RACING or state == RaceState.PAUSED


func _refresh_gate_visuals() -> void:
	var total_cps := _checkpoints.size()
	var active_race := is_race_active()
	var show_secondary_finish := (
		active_race
		and total_cps > 0
		and next_checkpoint_idx == total_cps - 1
	)
	var show_finish_primary := (
		(state == RaceState.RACING or state == RaceState.PAUSED)
		and next_checkpoint_idx >= total_cps
	)

	if _start_gate:
		if state == RaceState.IDLE:
			_start_gate.set_visual_state(RaceCheckpoint.VisualState.START_READY)
		elif show_finish_primary:
			_start_gate.set_visual_state(RaceCheckpoint.VisualState.FINISH_READY)
		elif show_secondary_finish:
			_start_gate.set_visual_state(RaceCheckpoint.VisualState.UPCOMING_SECONDARY)
		else:
			_start_gate.set_visual_state(RaceCheckpoint.VisualState.INACTIVE)

	var secondary_cp_idx := -1
	if active_race and total_cps > 1:
		if next_checkpoint_idx < total_cps - 1:
			secondary_cp_idx = next_checkpoint_idx + 1
		elif next_checkpoint_idx >= total_cps and race_definition and current_lap < race_definition.total_laps:
			secondary_cp_idx = 0

	for i in range(total_cps):
		if active_race and i == next_checkpoint_idx:
			_checkpoints[i].set_visual_state(RaceCheckpoint.VisualState.NEXT_TARGET)
		elif active_race and i == secondary_cp_idx:
			_checkpoints[i].set_visual_state(RaceCheckpoint.VisualState.UPCOMING_SECONDARY)
		else:
			_checkpoints[i].set_visual_state(RaceCheckpoint.VisualState.INACTIVE)


func _set_state(new_state: RaceState) -> void:
	if state != new_state:
		state = new_state
		race_state_changed.emit(state)
