## Authoritative H5 Civilian Traffic Manager (pooled, LHT, race-isolated, streaming-safe).
## Owned by StreetCityWorld. Does NOT register streaming anchors and uses zero per-car raycasts.
class_name TrafficManager
extends Node3D

const TrafficConfig := preload("res://game/traffic/traffic_config.gd")
const TrafficLaneGraph := preload("res://game/traffic/traffic_lane_graph.gd")
const TrafficVehicle := preload("res://game/traffic/traffic_vehicle.gd")
const StreetCityLayout := preload("res://game/world/street_city_layout.gd")

@export var target_active_count: int = TrafficConfig.DEFAULT_ACTIVE_COUNT
@export var max_active_count: int = TrafficConfig.MAX_ACTIVE_COUNT

var lane_graph: TrafficLaneGraph = null
var _pool: Array[TrafficVehicle] = []
var _junction_locks: Dictionary = {} # String junction_key -> { "veh_id": int, "expires": float }
var _streamer: Node = null
var _lighting: Node = null
var _race_manager: Node = null
var _player_ref: Node3D = null
var _vehicle_ref: Node3D = null
var _traffic_enabled: bool = true
var _suspended_for_race: bool = false
var _suspended_for_ui: bool = false
var _sim_time: float = 0.0
var _spawn_timer: float = 0.0
var _is_night_active: bool = false
var _rng := RandomNumberGenerator.new()


func _ready() -> void:
	_rng.seed = 42026 # Deterministic repeatable civilian traffic seeding
	target_active_count = clampi(target_active_count, 0, TrafficConfig.MAX_ACTIVE_COUNT)
	max_active_count = clampi(max_active_count, target_active_count, TrafficConfig.MAX_ACTIVE_COUNT)
	if lane_graph == null:
		lane_graph = TrafficLaneGraph.build_default_nayagarh_graph()
	_preallocate_pool()


func setup(streamer: Node, lighting: Node, race_manager: Node, player_node: Node3D, player_veh: Node3D) -> void:
	_streamer = streamer
	_lighting = lighting
	_race_manager = race_manager
	_player_ref = player_node
	_vehicle_ref = player_veh
	if _race_manager and _race_manager.has_signal("race_state_changed"):
		if not _race_manager.race_state_changed.is_connected(_on_race_state_changed):
			_race_manager.race_state_changed.connect(_on_race_state_changed)
		_on_race_state_changed(int(_race_manager.get("state")))
	if _lighting and _lighting.has_signal("lighting_preset_changed"):
		if not _lighting.lighting_preset_changed.is_connected(_on_lighting_preset_changed):
			_lighting.lighting_preset_changed.connect(_on_lighting_preset_changed)
	if _lighting and "current_night_factor" in _lighting:
		_on_lighting_preset_changed(0, float(_lighting.get("current_night_factor")))


func _on_lighting_preset_changed(_preset: int, night_factor: float) -> void:
	_is_night_active = night_factor > 0.2
	for tv in _pool:
		if is_instance_valid(tv):
			tv.set_night_lights(_is_night_active)


func notify_player_collision(collider: Object, closing_speed_mps: float, contact_normal: Vector3, is_wall: bool) -> void:
	if is_wall or not (collider is TrafficVehicle):
		return
	var tv := collider as TrafficVehicle
	if not is_instance_valid(tv) or not tv.is_active:
		return
	if (_sim_time - tv.last_hit_time) < TrafficConfig.IMPACT_DEBOUNCE_SEC:
		return
	tv.last_hit_time = _sim_time
	# Push traffic away from player contact normal (horizontal only, low restitution)
	var n_xz := Vector3(contact_normal.x, 0.0, contact_normal.z)
	if n_xz.length_squared() < 0.0001:
		n_xz = Vector3.BACK
	else:
		n_xz = n_xz.normalized()
	var impulse_mag := clampf(closing_speed_mps * 0.62, 1.8, TrafficConfig.IMPACT_MAX_IMPULSE_MPS)
	var impulse_xz := -n_xz * impulse_mag
	var yaw_sign := 1.0 if (n_xz.x >= 0.0) else -1.0
	var yaw_imp := yaw_sign * clampf(closing_speed_mps * 0.032, 0.08, 0.65)
	var rec_sec := lerpf(TrafficConfig.IMPACT_RECOVERY_MIN_SEC, TrafficConfig.IMPACT_RECOVERY_MAX_SEC, clampf(closing_speed_mps / 20.0, 0.0, 1.0))
	tv.apply_impact(impulse_xz, yaw_imp, rec_sec)


func update_player_vehicle(player_veh: Node3D) -> void:
	_vehicle_ref = player_veh


func set_ui_suspended(suspended: bool) -> void:
	_suspended_for_ui = suspended


func set_traffic_enabled(enabled: bool) -> void:
	_traffic_enabled = enabled
	if not _traffic_enabled:
		clear_all_active()


func _preallocate_pool() -> void:
	if not _pool.is_empty():
		return
	for i in range(max_active_count):
		var tv := TrafficVehicle.new()
		tv.name = "TrafficVehicle_%02d" % i
		add_child(tv)
		_pool.append(tv)


func _exit_tree() -> void:
	if _race_manager and is_instance_valid(_race_manager) and _race_manager.has_signal("race_state_changed"):
		if _race_manager.race_state_changed.is_connected(_on_race_state_changed):
			_race_manager.race_state_changed.disconnect(_on_race_state_changed)
	if _lighting and is_instance_valid(_lighting) and _lighting.has_signal("lighting_preset_changed"):
		if _lighting.lighting_preset_changed.is_connected(_on_lighting_preset_changed):
			_lighting.lighting_preset_changed.disconnect(_on_lighting_preset_changed)
	_junction_locks.clear()
	_pool.clear()
	_streamer = null
	_lighting = null
	_race_manager = null
	_player_ref = null
	_vehicle_ref = null


func _on_race_state_changed(new_state: int) -> void:
	# RaceManager.RaceState: IDLE=0, COUNTDOWN=1, RACING=2, PAUSED=3, COMPLETED=4
	var is_idle := (new_state == 0)
	_suspended_for_race = not is_idle
	if _suspended_for_race:
		clear_all_active()


func clear_all_active() -> void:
	for tv in _pool:
		if is_instance_valid(tv) and tv.is_active:
			tv.deactivate()
	_junction_locks.clear()
	_spawn_timer = 0.0


func get_active_count() -> int:
	var n := 0
	for tv in _pool:
		if is_instance_valid(tv) and tv.is_active:
			n += 1
	return n


func get_pool_capacity() -> int:
	return _pool.size()


func get_active_vehicles() -> Array[TrafficVehicle]:
	var out: Array[TrafficVehicle] = []
	for tv in _pool:
		if is_instance_valid(tv) and tv.is_active:
			out.append(tv)
	return out


func _get_focus_node() -> Node3D:
	if _vehicle_ref and is_instance_valid(_vehicle_ref) and bool(_vehicle_ref.get("is_occupied")):
		return _vehicle_ref
	if _player_ref and is_instance_valid(_player_ref):
		return _player_ref
	return _vehicle_ref if (_vehicle_ref and is_instance_valid(_vehicle_ref)) else null


func _is_chunk_loaded(world_pos: Vector3) -> bool:
	if _streamer == null or not is_instance_valid(_streamer):
		return true
	var c: Vector2i = StreetCityLayout.world_to_chunk(world_pos)
	# Read-only check against streamer's loaded chunk map (no public has_chunk() exists on base).
	var loaded_var: Variant = _streamer.get("_loaded_chunks")
	if loaded_var is Dictionary:
		return (loaded_var as Dictionary).has(c)
	return true


func _physics_process(delta: float) -> void:
	if not _traffic_enabled or _suspended_for_race or _suspended_for_ui:
		return
	if is_inside_tree() and get_tree().paused:
		return
	if lane_graph == null or lane_graph.edge_ids.is_empty():
		return

	var focus := _get_focus_node()
	if focus == null:
		return
	var focus_pos := focus.global_position
	var cam := get_viewport().get_camera_3d() if get_viewport() else null
	var cam_fwd := (-cam.global_transform.basis.z) if cam else Vector3.ZERO
	cam_fwd.y = 0.0
	if cam_fwd.length_squared() > 0.01:
		cam_fwd = cam_fwd.normalized()

	_sim_time += delta
	_expire_stale_junction_locks()

	var is_night := _is_night_active
	if _lighting and not _lighting.has_signal("lighting_preset_changed") and "current_night_factor" in _lighting:
		is_night = float(_lighting.get("current_night_factor")) > 0.2

	# 1. Gradual deterministic spawning up to target_active_count
	_spawn_timer -= delta
	if _spawn_timer <= 0.0 and get_active_count() < target_active_count:
		_try_spawn_one(focus_pos, cam_fwd, is_night)
		_spawn_timer = TrafficConfig.SPAWN_INTERVAL_SEC

	# 2. Update every active pooled vehicle
	var player_pos_2d := Vector2(focus_pos.x, focus_pos.z)
	for tv in _pool:
		if not is_instance_valid(tv) or not tv.is_active:
			continue
		tv.set_night_lights(is_night)
		_update_vehicle(tv, focus_pos, player_pos_2d, delta)


func _expire_stale_junction_locks() -> void:
	var expired: Array[String] = []
	for jk in _junction_locks:
		if _sim_time >= float(_junction_locks[jk]["expires"]):
			expired.append(String(jk))
	for jk in expired:
		_junction_locks.erase(jk)


func _release_junction_lock(veh: TrafficVehicle) -> void:
	if veh.reserved_junction.is_empty():
		return
	var jk := veh.reserved_junction
	if _junction_locks.has(jk) and int(_junction_locks[jk]["veh_id"]) == veh.get_instance_id():
		_junction_locks.erase(jk)
	veh.reserved_junction = ""
	veh.reserved_until_sec = 0.0


func _request_junction_lock(veh: TrafficVehicle, jk: String) -> bool:
	if jk.is_empty():
		return true
	var vid := veh.get_instance_id()
	if _junction_locks.has(jk):
		var cur: Dictionary = _junction_locks[jk]
		if int(cur["veh_id"]) == vid:
			cur["expires"] = _sim_time + TrafficConfig.JUNCTION_RESERVE_TIMEOUT_SEC
			return true
		return false
	_junction_locks[jk] = {"veh_id": vid, "expires": _sim_time + TrafficConfig.JUNCTION_RESERVE_TIMEOUT_SEC}
	veh.reserved_junction = jk
	veh.reserved_until_sec = _sim_time + TrafficConfig.JUNCTION_RESERVE_TIMEOUT_SEC
	return true


func _get_free_pool_vehicle() -> TrafficVehicle:
	for tv in _pool:
		if is_instance_valid(tv) and not tv.is_active:
			return tv
	return null


func _is_spawn_spot_clear(pos: Vector3, min_gap: float) -> bool:
	var gap_sq := min_gap * min_gap
	for tv in _pool:
		if is_instance_valid(tv) and tv.is_active:
			if tv.global_position.distance_squared_to(pos) < gap_sq:
				return false
	return true


func _try_spawn_one(focus_pos: Vector3, cam_fwd: Vector3, is_night: bool) -> bool:
	var tv := _get_free_pool_vehicle()
	if tv == null or lane_graph == null:
		return false
	var on_highway := focus_pos.z >= TrafficConfig.HIGHWAY_ENTRY_Z and focus_pos.x < TrafficConfig.EXCLUDED_MIN_X
	var max_attempts := 24 if on_highway else 18
	for _attempt in range(max_attempts):
		var target_region := "downtown"
		if on_highway:
			target_region = TrafficConfig.HIGHWAY_REGION_ID if _rng.randf() < TrafficConfig.HIGHWAY_SPAWN_WEIGHT_PROB else "downtown"
		elif lane_graph.edges_by_region.has(TrafficConfig.HIGHWAY_REGION_ID) and focus_pos.z >= 60.0 and _rng.randf() < 0.25:
			target_region = TrafficConfig.HIGHWAY_REGION_ID
		var eid := lane_graph.pick_weighted_edge_for_region(target_region, _rng)
		var e: Dictionary = lane_graph.get_edge(eid)
		if e.is_empty() or float(e["length"]) < 12.0:
			continue
		var dist_m := _rng.randf_range(2.0, float(e["length"]) - 2.0)
		var t := dist_m / float(e["length"])
		var spos := lane_graph.sample_edge_position(eid, t)
		var d_player := spos.distance_to(focus_pos)
		if d_player < TrafficConfig.MIN_SPAWN_DIST_M or d_player > TrafficConfig.MAX_SPAWN_DIST_M:
			continue
		if not _is_chunk_loaded(spos):
			continue
		# Avoid spawning directly in front of camera inside 75m (on highway, allow forward spawns >= 75m!)
		if cam_fwd.length_squared() > 0.1 and d_player < TrafficConfig.CAMERA_AVOID_DIST_M:
			var to_s := (spos - focus_pos)
			to_s.y = 0.0
			if to_s.length_squared() > 1.0 and to_s.normalized().dot(cam_fwd) > TrafficConfig.CAMERA_AVOID_DOT:
				continue
		if on_highway and cam_fwd.length_squared() > 0.1 and _rng.randf() < TrafficConfig.HIGHWAY_FORWARD_BIAS_PROB:
			var fwd_check := spos - focus_pos
			fwd_check.y = 0.0
			if fwd_check.dot(cam_fwd) < -10.0:
				continue
		var min_gap := TrafficConfig.HIGHWAY_MIN_FOLLOW_GAP_M if target_region == TrafficConfig.HIGHWAY_REGION_ID else TrafficConfig.MIN_SPAWN_GAP_M
		if not _is_spawn_spot_clear(spos, min_gap):
			continue
		var dir: Vector2 = e["dir"] as Vector2
		var yaw := atan2(-dir.x, -dir.y)
		var init_spd := float(e["speed_limit"]) * 0.78
		tv.set_night_lights(is_night)
		tv.activate(eid, dist_m, spos, yaw, init_spd, _rng.randi_range(0, TrafficConfig.PAINT_PALETTE.size() - 1))
		return true
	return false


func _update_vehicle(tv: TrafficVehicle, focus_pos: Vector3, player_pos_2d: Vector2, delta: float) -> void:
	var e := lane_graph.get_edge(tv.current_edge_id)
	if e.is_empty():
		_release_junction_lock(tv)
		tv.deactivate()
		return

	var dist_to_player := tv.global_position.distance_to(focus_pos)
	if dist_to_player > TrafficConfig.DESPAWN_DIST_M or not _is_chunk_loaded(tv.global_position):
		_release_junction_lock(tv)
		tv.deactivate()
		return

	var e_len := float(e["length"])
	var dir: Vector2 = e["dir"] as Vector2
	var e_jk := String(e["junction_key"])
	var desired_spd := float(e["speed_limit"])
	if not e_jk.is_empty():
		desired_spd = minf(desired_spd, TrafficConfig.TURN_SPEED_LIMIT_MPS)

	# 1. Spacing check against other traffic & player (zero physics raycasts!)
	var min_ahead_gap := _compute_min_ahead_gap(tv, dir, player_pos_2d)
	var brake_hard := false
	if min_ahead_gap < TrafficConfig.MIN_FOLLOW_GAP_M:
		desired_spd = 0.0
		brake_hard = true
	elif min_ahead_gap < TrafficConfig.MIN_FOLLOW_GAP_M + 14.0:
		var ratio := clampf((min_ahead_gap - TrafficConfig.MIN_FOLLOW_GAP_M) / 14.0, 0.0, 1.0)
		desired_spd = minf(desired_spd, desired_spd * ratio * ratio)

	# 2. Junction reservation before entering an intersection connector edge
	var rem := e_len - tv.edge_dist_m
	if e_jk.is_empty() and rem <= TrafficConfig.JUNCTION_RESERVE_DIST_M:
		var next_choices := lane_graph.get_next_edge_choices(tv.current_edge_id)
		if not next_choices.is_empty():
			var next_e := lane_graph.get_edge(next_choices[0])
			var next_jk := String(next_e.get("junction_key", ""))
			if not next_jk.is_empty():
				if not _request_junction_lock(tv, next_jk):
					if rem <= TrafficConfig.STOP_LINE_OFFSET_M:
						desired_spd = 0.0
						brake_hard = true
					else:
						desired_spd = minf(desired_spd, 4.5)
	elif not e_jk.is_empty():
		_request_junction_lock(tv, e_jk)

	# 3. Smooth acceleration / braking (or post-impact recovery hold)
	var braking := false
	if tv.recovery_timer > 0.0:
		desired_spd = 0.0
		brake_hard = true
		braking = true
	if tv.speed_mps < desired_spd:
		tv.speed_mps = move_toward(tv.speed_mps, desired_spd, TrafficConfig.ACCEL_RATE_MPS2 * delta)
	elif tv.speed_mps > desired_spd:
		var rate := TrafficConfig.HARD_BRAKE_RATE_MPS2 if brake_hard else TrafficConfig.BRAKE_RATE_MPS2
		tv.speed_mps = move_toward(tv.speed_mps, desired_spd, rate * delta)
		braking = (tv.speed_mps - desired_spd) > 0.4 or brake_hard
	tv.set_braking_visual(braking)

	# 4. Advance along lane edge & pick next connected edge at node end (pause lane advance while recovering)
	if tv.recovery_timer <= 0.0:
		tv.edge_dist_m += tv.speed_mps * delta
	while tv.edge_dist_m >= float(e["length"]):
		var overshoot := tv.edge_dist_m - float(e["length"])
		var old_jk := String(e["junction_key"])
		var choices := lane_graph.get_next_edge_choices(tv.current_edge_id)
		if choices.is_empty():
			_release_junction_lock(tv)
			tv.deactivate()
			return
		var chosen_id := choices[_rng.randi_range(0, choices.size() - 1)]
		var chosen_e := lane_graph.get_edge(chosen_id)
		var next_jk := String(chosen_e.get("junction_key", ""))
		if not old_jk.is_empty() and old_jk != next_jk:
			_release_junction_lock(tv)
		var next_pos := lane_graph.sample_edge_position(chosen_id, 0.0)
		if not _is_chunk_loaded(next_pos):
			_release_junction_lock(tv)
			tv.deactivate()
			return
		tv.current_edge_id = chosen_id
		tv.edge_dist_m = overshoot
		e = chosen_e
		dir = e["dir"] as Vector2

	var target_pos := lane_graph.sample_edge_position(tv.current_edge_id, tv.edge_dist_m / maxf(float(e["length"]), 0.01))
	var target_yaw := atan2(-dir.x, -dir.y)
	var use_physics := dist_to_player <= TrafficConfig.NEAR_PLAYER_PHYSICS_RADIUS_M
	tv.apply_kinematic_step(target_pos, target_yaw, delta, use_physics)

	# 5. Stuck recycle safety
	if tv.speed_mps < TrafficConfig.STUCK_SPEED_THRESHOLD_MPS:
		tv.stuck_timer += delta
		if tv.stuck_timer >= TrafficConfig.STUCK_RECYCLE_TIMEOUT_SEC:
			_release_junction_lock(tv)
			tv.deactivate()
	else:
		tv.stuck_timer = maxf(0.0, tv.stuck_timer - delta * 2.0)


func _compute_min_ahead_gap(self_tv: TrafficVehicle, fwd: Vector2, player_pos_2d: Vector2) -> float:
	var best_gap := INF
	var self_p := Vector2(self_tv.global_position.x, self_tv.global_position.z)
	var half_len := TrafficConfig.VEHICLE_LENGTH_M
	var lane_lat := 2.05

	# Check player vehicle
	var to_p := player_pos_2d - self_p
	var p_along := to_p.dot(fwd)
	if p_along > 0.5 and p_along < 26.0:
		var p_lat := absf(to_p.x * (-fwd.y) + to_p.y * fwd.x)
		if p_lat <= lane_lat:
			best_gap = minf(best_gap, p_along - half_len)

	# Check other active civilian vehicles
	for other in _pool:
		if other == self_tv or not is_instance_valid(other) or not other.is_active:
			continue
		var op := Vector2(other.global_position.x, other.global_position.z)
		var to_o := op - self_p
		var along := to_o.dot(fwd)
		if along <= 0.5 or along > 26.0:
			continue
		var lat := absf(to_o.x * (-fwd.y) + to_o.y * fwd.x)
		if lat <= lane_lat:
			best_gap = minf(best_gap, along - half_len)

	return best_gap
