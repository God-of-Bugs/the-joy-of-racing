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
const DNF_PROGRESS_DIST_M := 1.5
const DNF_AI_RECOVERY_GRACE_SEC := 2.5
const CLEARANCE_BASE_FAR_M := 78.0
const CLEARANCE_ROW_SPACING_M := 11.0
const CLEARANCE_MIN_DIST_M := 22.0
const CLEARANCE_TURN_LIMIT_RAD := 0.314 # ~18 deg straight detection
const CLEARANCE_SPEED_MPS := 19.0
const CLEARANCE_MAX_SEC := 9.0
const CLEARANCE_PLAYER_MIN_SPEED_MPS := 1.5

enum RaceState { IDLE, COUNTDOWN, RACING, PAUSED, COMPLETED }
enum ClearanceState { NONE, CLEARING, PARKED }

signal race_state_changed(new_state: int)
signal countdown_tick(seconds_remaining: int, display_text: String)
signal checkpoint_passed(cp_index: int, total_checkpoints: int, lap: int)
signal wrong_checkpoint_crossed(crossed_index: int, expected_index: int)
signal lap_changed(current_lap: int, total_laps: int)
signal off_route_changed(is_off_route: bool)
signal wrong_way_changed(is_wrong_way: bool)
signal racer_finished(racer_id: String, racer_name: String, rank: int, finish_time: float)
signal racer_dnf(racer_id: String, racer_name: String, reason: String)
signal race_completed(results: Dictionary)
signal race_restarted
signal race_notice_requested(message: String)

@export var race_definition: RaceDefinition = null
@export var auto_start_on_gate_idle: bool = true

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
var _post_finish_grace_active: bool = false
var _post_finish_grace_timer: float = 0.0
var _post_finish_elapsed: float = 0.0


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


func switch_race_definition(new_def: RaceDefinition) -> bool:
	if not new_def or is_race_active():
		return false
	race_definition = new_def
	_reset_run_counters()
	_rebuild_gates()
	_rebuild_route_cache()
	_set_state(RaceState.IDLE)
	_refresh_gate_visuals()
	return true


func clear_ai_racers() -> void:
	for i in range(_racers.size() - 1, -1, -1):
		if not bool(_racers[i].get("is_player", false)):
			var rv := _racers[i].get("vehicle") as StreetVehicle
			if rv and is_instance_valid(rv):
				rv.set_finish_clearance_inputs(false)
			_racers.remove_at(i)
	_sync_streamer_anchors(false)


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


func mark_racer_dnf(racer_id: String, reason: String = "Retired") -> bool:
	for r in _racers:
		if String(r["id"]) == racer_id:
			if bool(r["finished"]) or bool(r["dnf"]):
				return false
			r["dnf"] = true
			r["dnf_reason"] = reason
			var ai := r["ai"] as RaceAIController
			var veh := r["vehicle"] as StreetVehicle
			if ai:
				ai.set_active(false)
			if veh:
				veh.race_controls_locked = true
			racer_dnf.emit(String(r["id"]), String(r["name"]), reason)
			return true
	return false


func get_rivals_snapshot() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for r in _racers:
		if bool(r["is_player"]):
			continue
		var veh := r["vehicle"] as Node3D
		if not veh or not is_instance_valid(veh):
			continue
		var col := Color(0.96, 0.28, 0.20, 1.0)
		var ai := r["ai"] as RaceAIController
		if ai and ai.driver_profile:
			col = ai.driver_profile.livery_color
		elif "body_paint_color" in veh and (veh.body_paint_color as Color).r >= 0.0:
			col = veh.body_paint_color as Color
		out.append({
			"id": String(r["id"]),
			"name": String(r["name"]),
			"pos": veh.global_position,
			"yaw": veh.rotation.y,
			"color": col,
			"dnf": bool(r["dnf"]),
			"finished": bool(r["finished"]),
		})
	return out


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
		"dnf": false,
		"dnf_reason": "",
		"no_progress_timer": 0.0,
		"last_progress_pos": veh.global_position if (veh and is_instance_valid(veh) and veh.is_inside_tree()) else Vector3.ZERO,
		"clearance_state": ClearanceState.NONE,
		"clearance_origin": Vector3.ZERO,
		"clearance_fwd": Vector3.FORWARD,
		"clearance_right": Vector3.RIGHT,
		"clearance_target_dist": 0.0,
		"clearance_side_offset": 0.0,
		"clearance_elapsed": 0.0,
	}


func _sync_streamer_anchors(active_only: bool = true) -> void:
	if not _streamer or not _streamer.has_method("set_tracked_anchors"):
		return
	var anchors: Array[Node3D] = []
	if active_only:
		# Intelligent multi-AI anchor policy:
		# 1. Prioritize rivals closest to the player (within 220m) so nearby battles never hit unloaded chunks.
		# 2. If the pack spreads beyond 220m, keep leader & rearmost representative anchors (max 4 total).
		const MAX_AI_ANCHORS := 4
		const NEARBY_RIVAL_DIST_M := 220.0
		var player_pos := _vehicle.global_position if (_vehicle and is_instance_valid(_vehicle)) else Vector3.ZERO
		var scored: Array[Dictionary] = []
		for r in _racers:
			if bool(r["is_player"]) or bool(r["dnf"]):
				continue
			var rv := r["vehicle"] as Node3D
			if not rv or not is_instance_valid(rv):
				continue
			var cp_idx := int(r["next_checkpoint_idx"])
			var prog := float(int(r["current_lap"])) * 100000.0 + float(cp_idx) * 1000.0 - rv.global_position.distance_to(get_target_position_for_cp(cp_idx))
			scored.append({
				"node": rv,
				"dist_p": rv.global_position.distance_to(player_pos),
				"prog": prog,
			})
		if scored.size() <= MAX_AI_ANCHORS:
			for s in scored:
				anchors.append(s["node"] as Node3D)
		else:
			var picked_ids: Dictionary = {}
			var near_sorted := scored.duplicate()
			near_sorted.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return float(a["dist_p"]) < float(b["dist_p"]))
			for s in near_sorted:
				if anchors.size() >= 2 or float(s["dist_p"]) > NEARBY_RIVAL_DIST_M:
					break
				var n := s["node"] as Node3D
				if not picked_ids.has(n.get_instance_id()):
					picked_ids[n.get_instance_id()] = true
					anchors.append(n)
			var prog_sorted := scored.duplicate()
			prog_sorted.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return float(a["prog"]) > float(b["prog"]))
			for rep in [prog_sorted[0], prog_sorted[prog_sorted.size() - 1]]:
				if anchors.size() >= MAX_AI_ANCHORS:
					break
				var n := rep["node"] as Node3D
				if not picked_ids.has(n.get_instance_id()):
					picked_ids[n.get_instance_id()] = true
					anchors.append(n)
			for s in near_sorted:
				if anchors.size() >= MAX_AI_ANCHORS:
					break
				var n := s["node"] as Node3D
				if not picked_ids.has(n.get_instance_id()):
					picked_ids[n.get_instance_id()] = true
					anchors.append(n)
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
			_update_auto_dnf_timers(delta)
		RaceState.COMPLETED:
			if _post_finish_grace_active:
				_update_post_finish_grace(delta)


func _physics_process(delta: float) -> void:
	if not race_definition:
		return
	if is_inside_tree() and get_tree().paused:
		return
	if state == RaceState.RACING or state == RaceState.COMPLETED:
		_update_post_finish_clearances(delta)


func _compute_clearance_runway() -> Dictionary:
	# Derive the post-finish straight runway & direction purely from RaceDefinition.ai_waypoints.
	var fallback_fwd := Vector3(0.0, 0.0, -1.0)
	if race_definition:
		fallback_fwd = -race_definition.get_grid_slot(0).basis.z
		fallback_fwd.y = 0.0
		fallback_fwd = fallback_fwd.normalized() if fallback_fwd.length_squared() > 0.001 else Vector3.FORWARD
	var fallback_origin := race_definition.start_gate_pos if race_definition else Vector3.ZERO
	if not race_definition or race_definition.ai_waypoints.size() < 2 or _gate_wp_indices.is_empty():
		return {
			"origin": fallback_origin,
			"fwd": fallback_fwd,
			"right": Vector3(-fallback_fwd.z, 0.0, fallback_fwd.x).normalized(),
			"max_dist": CLEARANCE_BASE_FAR_M,
		}

	var wps := race_definition.ai_waypoints
	var n := wps.size()
	var start_wp := int(_gate_wp_indices[_gate_wp_indices.size() - 1])
	var p0 := wps[start_wp]["pos"] as Vector3
	var p1 := wps[(start_wp + 1) % n]["pos"] as Vector3
	var fwd := p1 - p0
	fwd.y = 0.0
	fwd = fwd.normalized() if fwd.length_squared() > 0.001 else fallback_fwd

	var straight_len := 0.0
	for k in range(n - 1):
		var pa := wps[(start_wp + k) % n]["pos"] as Vector3
		var pb := wps[(start_wp + k + 1) % n]["pos"] as Vector3
		var seg := pb - pa
		seg.y = 0.0
		var sl := seg.length()
		if sl < 0.01:
			continue
		var sdir := seg / sl
		if acos(clampf(fwd.dot(sdir), -1.0, 1.0)) > CLEARANCE_TURN_LIMIT_RAD:
			break
		straight_len += sl
		if straight_len >= CLEARANCE_BASE_FAR_M + 24.0:
			break

	var usable_max := clampf(straight_len - 20.0, CLEARANCE_MIN_DIST_M, CLEARANCE_BASE_FAR_M)
	var right := Vector3(-fwd.z, 0.0, fwd.x).normalized()
	return {
		"origin": Vector3(p0.x, 0.0, p0.z),
		"fwd": fwd,
		"right": right,
		"max_dist": usable_max,
	}


func _begin_racer_post_finish_clearance(racer: Dictionary, finish_rank: int) -> void:
	var veh := racer["vehicle"] as StreetVehicle
	if not veh or not is_instance_valid(veh):
		racer["clearance_state"] = ClearanceState.PARKED
		return
	var runway := _compute_clearance_runway()
	var fwd: Vector3 = runway["fwd"] as Vector3
	var right: Vector3 = runway["right"] as Vector3
	var origin: Vector3 = runway["origin"] as Vector3
	var max_dist: float = float(runway["max_dist"])

	# Reverse F1 parc-ferme slot ordering along the straight runway:
	# #1 pulls farthest forward so later finishers roll cleanly behind without blocking!
	var slot_idx := maxi(0, finish_rank - 1)
	var row := int(slot_idx / 2)
	var side := -1.0 if (slot_idx % 2 == 0) else 1.0
	var target_dist := maxf(CLEARANCE_MIN_DIST_M, max_dist - float(row) * CLEARANCE_ROW_SPACING_M)
	var half_w := float(race_definition.track_half_width) if race_definition else 4.2
	var side_offset := side * maxf(1.8, half_w - 2.1)

	racer["clearance_state"] = ClearanceState.CLEARING
	racer["clearance_origin"] = origin
	racer["clearance_fwd"] = fwd
	racer["clearance_right"] = right
	racer["clearance_target_dist"] = target_dist
	racer["clearance_side_offset"] = side_offset
	racer["clearance_elapsed"] = 0.0
	veh.race_controls_locked = true
	veh.set_finish_clearance_inputs(true, 0.6, 0.0, false)


func _park_cleared_racer(racer: Dictionary) -> void:
	var veh := racer["vehicle"] as StreetVehicle
	if veh and is_instance_valid(veh):
		veh.set_finish_clearance_inputs(false, 0.0, 0.0, true)
		veh.race_controls_locked = true
		if veh.ai_controlled:
			veh.set_ai_inputs(0.0, 0.0, true)
	racer["clearance_state"] = ClearanceState.PARKED


func _update_post_finish_clearances(delta: float) -> void:
	for r in _racers:
		if int(r.get("clearance_state", ClearanceState.NONE)) != ClearanceState.CLEARING:
			continue
		var veh := r["vehicle"] as StreetVehicle
		if not veh or not is_instance_valid(veh):
			r["clearance_state"] = ClearanceState.PARKED
			continue
		var elapsed := float(r.get("clearance_elapsed", 0.0)) + delta
		r["clearance_elapsed"] = elapsed

		var origin := r["clearance_origin"] as Vector3
		var fwd := r["clearance_fwd"] as Vector3
		var right := r["clearance_right"] as Vector3
		var target_dist := float(r["clearance_target_dist"])
		var side_offset := float(r["clearance_side_offset"])

		var rel := veh.global_position - origin
		rel.y = 0.0
		var along := rel.dot(fwd)
		var remaining := target_dist - along
		var cur_spd := veh.get_forward_speed()

		if elapsed >= CLEARANCE_MAX_SEC or (remaining <= 1.5 and absf(cur_spd) <= 1.0):
			_park_cleared_racer(r)
			continue

		# Aim ahead along the cooldown lane edge so steering transitions smoothly off the racing line.
		var look_along := minf(along + 14.0, target_dist + 4.0)
		var target_pos := origin + fwd * look_along + right * side_offset
		var to_tgt := target_pos - veh.global_position
		to_tgt.y = 0.0
		var desired_yaw := atan2(-to_tgt.x, -to_tgt.z) if to_tgt.length_squared() > 0.04 else atan2(-fwd.x, -fwd.z)
		var yaw_err := angle_difference(veh.rotation.y, desired_yaw)
		var steer_cmd := clampf(yaw_err * 2.2, -1.0, 1.0)

		var target_spd := 0.0
		if remaining > 14.0:
			target_spd = CLEARANCE_SPEED_MPS
		elif remaining > 1.2:
			target_spd = clampf(remaining * 0.95, 2.0, CLEARANCE_SPEED_MPS)

		var throttle := 0.0
		var handbrake := false
		if remaining <= 1.2:
			handbrake = true
		elif cur_spd < target_spd - 0.8:
			throttle = clampf((target_spd - cur_spd) * 0.35, 0.25, 0.85)
		elif cur_spd > target_spd + 2.0:
			throttle = -0.55
		else:
			throttle = 0.12 if target_spd > 2.0 else -0.20

		veh.set_finish_clearance_inputs(true, throttle, steer_cmd, handbrake)


func get_racer_clearance_state(racer_id: String) -> int:
	for r in _racers:
		if String(r["id"]) == racer_id:
			return int(r.get("clearance_state", ClearanceState.NONE))
	return ClearanceState.NONE


func is_any_racer_clearing() -> bool:
	for r in _racers:
		if int(r.get("clearance_state", ClearanceState.NONE)) == ClearanceState.CLEARING:
			return true
	return false


func is_post_finish_grace_active() -> bool:
	return _post_finish_grace_active


func get_post_finish_grace_remaining() -> float:
	return maxf(0.0, _post_finish_grace_timer)


func _update_auto_dnf_timers(delta: float) -> void:
	if not race_definition or race_definition.dnf_timeout_sec <= 0.0:
		return
	var timeout_sec := race_definition.dnf_timeout_sec
	for r in _racers:
		if bool(r["finished"]) or bool(r["dnf"]):
			continue
		var veh := r["vehicle"] as StreetVehicle
		if not veh or not is_instance_valid(veh):
			continue
		var last_pos: Vector3 = r.get("last_progress_pos", veh.global_position) as Vector3
		var moved_sq := veh.global_position.distance_squared_to(last_pos)
		if moved_sq >= DNF_PROGRESS_DIST_M * DNF_PROGRESS_DIST_M:
			r["last_progress_pos"] = veh.global_position
			r["no_progress_timer"] = 0.0
			continue
		var t := float(r.get("no_progress_timer", 0.0)) + delta
		r["no_progress_timer"] = t
		var ai := r["ai"] as RaceAIController
		var recovering := (ai != null and is_instance_valid(ai) and ai._reverse_timer > 0.0)
		var eff_limit := timeout_sec + (DNF_AI_RECOVERY_GRACE_SEC if recovering else 0.0)
		if t >= eff_limit:
			mark_racer_dnf(String(r["id"]), "Timeout (no progress)")


func _update_post_finish_grace(delta: float) -> void:
	_post_finish_elapsed += delta
	_post_finish_grace_timer = maxf(0.0, _post_finish_grace_timer - delta)
	var remaining_active := 0
	for r in _racers:
		if not bool(r["finished"]) and not bool(r["dnf"]):
			remaining_active += 1
	if remaining_active == 0:
		_post_finish_grace_active = false
		_post_finish_grace_timer = 0.0
		return
	if _post_finish_grace_timer <= 0.0:
		for r in _racers:
			if not bool(r["finished"]) and not bool(r["dnf"]):
				mark_racer_dnf(String(r["id"]), "Finish grace expired")
		_post_finish_grace_active = false
		_post_finish_grace_timer = 0.0


func start_race(ignore_cooldown: bool = false) -> bool:
	if state != RaceState.IDLE:
		return false
	if not race_definition or not _vehicle or not _vehicle.is_occupied:
		return false
	var now_ms := Time.get_ticks_msec()
	if not ignore_cooldown and now_ms < _start_cooldown_until_ms:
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
			veh.set_finish_clearance_inputs(false)
			veh.race_controls_locked = false
			if not bool(r["is_player"]):
				_place_vehicle_at_transform(veh, race_definition.get_grid_slot(int(r["grid_slot"])))
	_start_cooldown_until_ms = Time.get_ticks_msec() + int(roundf(race_definition.start_retrigger_cooldown * 1000.0)) if race_definition else 0
	_sync_streamer_anchors(false)
	_set_state(RaceState.IDLE)
	_refresh_gate_visuals()
	if _start_gate and is_instance_valid(_start_gate):
		_start_gate.set_countdown_lights(-1, "")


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
	_post_finish_grace_active = false
	_post_finish_grace_timer = 0.0
	_post_finish_elapsed = 0.0
	_set_wrong_way(false)
	for r in _racers:
		r["current_lap"] = 1
		r["next_checkpoint_idx"] = 0
		r["lap_start_time"] = 0.0
		(r["lap_times"] as Array[float]).clear()
		r["finished"] = false
		r["finish_time"] = 0.0
		r["finish_rank"] = 0
		r["dnf"] = false
		r["dnf_reason"] = ""
		r["no_progress_timer"] = 0.0
		r["clearance_state"] = ClearanceState.NONE
		r["clearance_elapsed"] = 0.0
		var r_veh := r["vehicle"] as Node3D
		r["last_progress_pos"] = r_veh.global_position if (r_veh and is_instance_valid(r_veh) and r_veh.is_inside_tree()) else Vector3.ZERO
		if r_veh is StreetVehicle:
			(r_veh as StreetVehicle).set_finish_clearance_inputs(false)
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
		r["no_progress_timer"] = 0.0
		r["last_progress_pos"] = xf.origin
	_sync_streamer_anchors()
	if _streamer and _streamer.has_method("force_update_streaming") and _vehicle:
		_streamer.force_update_streaming(_vehicle.global_position)


func _place_vehicle_at_transform(veh: StreetVehicle, xf: Transform3D) -> void:
	veh.reset_motion_and_camera_at(xf)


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
		if is_player and auto_start_on_gate_idle:
			start_race()
		return
	var ai_in_grace := (state == RaceState.COMPLETED and _post_finish_grace_active and not is_player)
	if (state != RaceState.RACING and not ai_in_grace) or bool(racer["finished"]) or bool(racer["dnf"]):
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
	var effective_time := race_time + (_post_finish_elapsed if ai_in_grace else 0.0)
	var lap_duration := effective_time - float(racer["lap_start_time"])
	(racer["lap_times"] as Array[float]).append(lap_duration)
	racer["lap_start_time"] = effective_time
	racer["no_progress_timer"] = 0.0
	var r_veh_f := racer["vehicle"] as Node3D
	if r_veh_f and is_instance_valid(r_veh_f):
		racer["last_progress_pos"] = r_veh_f.global_position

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
		racer["finish_time"] = effective_time
		racer["finish_rank"] = _finish_order_counter
		racer_finished.emit(String(racer["id"]), String(racer["name"]), _finish_order_counter, effective_time)

		if is_player:
			lap_times = (racer["lap_times"] as Array[float]).duplicate()
			_complete_race()
		else:
			var ai := racer["ai"] as RaceAIController
			if ai:
				ai.set_active(false)
			_begin_racer_post_finish_clearance(racer, _finish_order_counter)
			race_notice_requested.emit("%s FINISHED #%d!" % [String(racer["name"]).to_upper(), _finish_order_counter])


func _handle_checkpoint_crossed(racer: Dictionary, cp_idx: int) -> void:
	var is_player: bool = bool(racer["is_player"])
	var ai_in_grace := (state == RaceState.COMPLETED and _post_finish_grace_active and not is_player)
	if (state != RaceState.RACING and not ai_in_grace) or bool(racer["finished"]) or bool(racer["dnf"]):
		return

	var expected := int(racer["next_checkpoint_idx"])
	if cp_idx == expected:
		racer["next_checkpoint_idx"] = expected + 1
		racer["no_progress_timer"] = 0.0
		var r_veh := racer["vehicle"] as Node3D
		if r_veh and is_instance_valid(r_veh):
			racer["last_progress_pos"] = r_veh.global_position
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
	var grace_sec := race_definition.post_player_finish_grace_sec if race_definition else 0.0
	var active_ai_left := 0
	for r in _racers:
		var is_p := bool(r["is_player"])
		var veh := r["vehicle"] as StreetVehicle
		var ai := r["ai"] as RaceAIController
		var still_running := (not is_p and not bool(r["finished"]) and not bool(r["dnf"]))
		if grace_sec > 0.0 and still_running:
			active_ai_left += 1
			continue
		if is_p:
			if veh:
				veh.race_controls_locked = true
			continue
		if int(r.get("clearance_state", ClearanceState.NONE)) == ClearanceState.CLEARING:
			continue
		if ai:
			ai.set_active(false)
		if veh:
			veh.race_controls_locked = true
	_post_finish_elapsed = 0.0
	if grace_sec > 0.0 and active_ai_left > 0:
		_post_finish_grace_active = true
		_post_finish_grace_timer = grace_sec
		# If the player crossed the line at racing speed, smoothly roll them clear of the gate
		# while keeping all player inputs locked (H4-INPUT M1 preserved for stationary finishes).
		for r in _racers:
			if bool(r["is_player"]):
				var p_veh := r["vehicle"] as StreetVehicle
				if p_veh and is_instance_valid(p_veh) and absf(p_veh.get_forward_speed()) > CLEARANCE_PLAYER_MIN_SPEED_MPS:
					_begin_racer_post_finish_clearance(r, int(r["finish_rank"]))
				break
	else:
		_post_finish_grace_active = false
		_post_finish_grace_timer = 0.0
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
			"dnf": bool(r["dnf"]),
			"dnf_reason": String(r["dnf_reason"]),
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
		var ad := bool(a["dnf"])
		var bd := bool(b["dnf"])
		if ad != bd:
			return not ad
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
