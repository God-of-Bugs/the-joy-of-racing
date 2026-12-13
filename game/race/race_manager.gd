## Reusable RaceManager orchestrating race state, countdown, ordered checkpoints,
## lap progression, timing, off-route checks, completion results, and clean restarts.
class_name RaceManager
extends Node3D

const RaceDefScript := preload("res://game/race/race_definition.gd")
const RaceGateScript := preload("res://game/race/race_checkpoint.gd")

enum RaceState { IDLE, COUNTDOWN, RACING, PAUSED, COMPLETED }

signal race_state_changed(new_state: int)
signal countdown_tick(seconds_remaining: int, display_text: String)
signal checkpoint_passed(cp_index: int, total_checkpoints: int, lap: int)
signal wrong_checkpoint_crossed(crossed_index: int, expected_index: int)
signal lap_changed(current_lap: int, total_laps: int)
signal off_route_changed(is_off_route: bool)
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

var _vehicle: StreetVehicle = null
var _player: StreetPlayer = null
var _streamer: Node = null
var _start_gate: RaceCheckpoint = null
var _checkpoints: Array[RaceCheckpoint] = []
var _countdown_timer: float = 0.0
var _last_countdown_int: int = -1
var _finish_triggered: bool = false
var _start_cooldown_until_ms: int = 0
var _wrong_cp_cooldown_until_ms: int = 0
var _pre_pause_state: RaceState = RaceState.IDLE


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
	_rebuild_gates()
	_set_state(RaceState.IDLE)
	_refresh_gate_visuals()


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
			_update_off_route_check()


func start_race() -> bool:
	if state != RaceState.IDLE:
		return false
	if not race_definition or not _vehicle or not _vehicle.is_occupied:
		return false
	var now_ms := Time.get_ticks_msec()
	if now_ms < _start_cooldown_until_ms:
		return false

	_reset_run_counters()
	_place_vehicle_on_start_grid()
	_vehicle.race_controls_locked = true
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
	_place_vehicle_on_start_grid()
	_vehicle.race_controls_locked = true
	_countdown_timer = float(max(1, race_definition.countdown_seconds))
	_last_countdown_int = int(ceilf(_countdown_timer))
	_set_state(RaceState.COUNTDOWN)
	_refresh_gate_visuals()
	race_restarted.emit()
	countdown_tick.emit(_last_countdown_int, str(_last_countdown_int))
	return true


func abort_to_free_roam() -> void:
	if _vehicle:
		_vehicle.race_controls_locked = false
	_reset_run_counters()
	_start_cooldown_until_ms = Time.get_ticks_msec() + int(roundf(race_definition.start_retrigger_cooldown * 1000.0)) if race_definition else 0
	_set_state(RaceState.IDLE)
	_refresh_gate_visuals()


func notify_pause_changed(is_paused: bool) -> void:
	if is_paused:
		if state == RaceState.COUNTDOWN or state == RaceState.RACING:
			_pre_pause_state = state
			_set_state(RaceState.PAUSED)
	else:
		if state == RaceState.PAUSED:
			_set_state(_pre_pause_state)


func _begin_racing() -> void:
	if _vehicle:
		_vehicle.race_controls_locked = false
	race_time = 0.0
	lap_start_time = 0.0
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
	_set_off_route(false)


func _place_vehicle_on_start_grid() -> void:
	if not _vehicle or not race_definition:
		return
	var xf := race_definition.start_transform
	_vehicle.global_transform = xf
	_vehicle.velocity = Vector3.ZERO
	_vehicle._forward_speed = 0.0
	_vehicle._prev_forward_speed = 0.0
	_vehicle._steer_angle = 0.0
	_vehicle._chase_world_yaw = _vehicle.rotation.y
	_vehicle._orbit_yaw_offset = 0.0
	if _streamer and _streamer.has_method("force_update_streaming"):
		_streamer.force_update_streaming(xf.origin)


func _on_gate_triggered(gate: RaceCheckpoint, body: Node3D) -> void:
	if not body or body != _vehicle or not _vehicle.is_occupied:
		return

	if gate.is_finish_gate:
		_handle_finish_gate_crossed()
	else:
		_handle_checkpoint_crossed(gate.checkpoint_index)


func _handle_finish_gate_crossed() -> void:
	if state == RaceState.IDLE:
		start_race()
		return
	if state != RaceState.RACING or _finish_triggered:
		return

	var total_cps := _checkpoints.size()
	if next_checkpoint_idx < total_cps:
		var now_ms := Time.get_ticks_msec()
		if now_ms >= _wrong_cp_cooldown_until_ms:
			_wrong_cp_cooldown_until_ms = now_ms + 1800
			race_notice_requested.emit("Complete remaining checkpoints (%d / %d) before finish!" % [next_checkpoint_idx, total_cps])
		return

	# Valid lap / finish crossing
	var lap_duration := race_time - lap_start_time
	lap_times.append(lap_duration)
	lap_start_time = race_time

	if current_lap < race_definition.total_laps:
		current_lap += 1
		next_checkpoint_idx = 0
		_refresh_gate_visuals()
		lap_changed.emit(current_lap, race_definition.total_laps)
		race_notice_requested.emit("LAP %d / %d" % [current_lap, race_definition.total_laps])
	else:
		_complete_race()


func _handle_checkpoint_crossed(cp_idx: int) -> void:
	if state != RaceState.RACING or _finish_triggered:
		return

	if cp_idx == next_checkpoint_idx:
		next_checkpoint_idx += 1
		_set_off_route(false)
		_refresh_gate_visuals()
		checkpoint_passed.emit(next_checkpoint_idx, _checkpoints.size(), current_lap)
	else:
		var now_ms := Time.get_ticks_msec()
		if now_ms >= _wrong_cp_cooldown_until_ms:
			_wrong_cp_cooldown_until_ms = now_ms + 1600
			wrong_checkpoint_crossed.emit(cp_idx, next_checkpoint_idx)
			race_notice_requested.emit("WRONG CHECKPOINT — Head to CP %d" % (next_checkpoint_idx + 1))


func _complete_race() -> void:
	if _finish_triggered:
		return
	_finish_triggered = true
	if _vehicle:
		_vehicle.race_controls_locked = false
	_set_off_route(false)
	_set_state(RaceState.COMPLETED)
	_refresh_gate_visuals()

	var best_lap := race_time
	for lt in lap_times:
		if lt < best_lap:
			best_lap = lt

	var results := {
		"race_id": race_definition.race_id,
		"race_name": race_definition.race_name,
		"total_time": race_time,
		"total_laps": race_definition.total_laps,
		"checkpoints_per_lap": _checkpoints.size(),
		"lap_times": lap_times.duplicate(),
		"best_lap": best_lap,
	}
	race_completed.emit(results)


func _update_off_route_check() -> void:
	if not _vehicle or not race_definition:
		return
	var target_pos := get_active_target_position()
	var prev_pos := _get_previous_waypoint_position()
	var v_xz := Vector2(_vehicle.global_position.x, _vehicle.global_position.z)
	var a_xz := Vector2(prev_pos.x, prev_pos.z)
	var b_xz := Vector2(target_pos.x, target_pos.z)
	var closest := Geometry2D.get_closest_point_to_segment(v_xz, a_xz, b_xz)
	var dist := v_xz.distance_to(closest)
	_set_off_route(dist > race_definition.off_route_warning_distance)


func _set_off_route(flag: bool) -> void:
	if is_off_route != flag:
		is_off_route = flag
		off_route_changed.emit(flag)


func _get_previous_waypoint_position() -> Vector3:
	if next_checkpoint_idx <= 0:
		return race_definition.start_gate_pos
	return _checkpoints[clampi(next_checkpoint_idx - 1, 0, _checkpoints.size() - 1)].global_position


func get_active_target_position() -> Vector3:
	if not race_definition:
		return Vector3.ZERO
	if state == RaceState.RACING and next_checkpoint_idx < _checkpoints.size():
		return _checkpoints[next_checkpoint_idx].global_position
	return race_definition.start_gate_pos


func get_active_target_label() -> String:
	if not race_definition:
		return "START / FINISH"
	if state == RaceState.IDLE:
		return "START GRID"
	if state == RaceState.RACING and next_checkpoint_idx < _checkpoints.size():
		return "CP %d (%s)" % [next_checkpoint_idx + 1, _checkpoints[next_checkpoint_idx].gate_label]
	return "FINISH LINE"


func is_race_active() -> bool:
	return state == RaceState.COUNTDOWN or state == RaceState.RACING or state == RaceState.PAUSED


func _refresh_gate_visuals() -> void:
	if _start_gate:
		if state == RaceState.IDLE:
			_start_gate.set_visual_state(RaceCheckpoint.VisualState.START_READY)
		elif state == RaceState.RACING and next_checkpoint_idx >= _checkpoints.size():
			_start_gate.set_visual_state(RaceCheckpoint.VisualState.FINISH_READY)
		else:
			_start_gate.set_visual_state(RaceCheckpoint.VisualState.INACTIVE)

	for i in range(_checkpoints.size()):
		if state == RaceState.RACING and i == next_checkpoint_idx:
			_checkpoints[i].set_visual_state(RaceCheckpoint.VisualState.NEXT_TARGET)
		else:
			_checkpoints[i].set_visual_state(RaceCheckpoint.VisualState.INACTIVE)


func _set_state(new_state: RaceState) -> void:
	if state != new_state:
		state = new_state
		race_state_changed.emit(state)
