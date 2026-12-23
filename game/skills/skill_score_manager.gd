## Authoritative H6 Skill Points & Skill Chain Manager (in-memory v1).
## Owned by StreetCityWorld. Does NOT alter PlayerProfile save schema or race standings.
class_name SkillScoreManager
extends Node

const SkillConfig := preload("res://game/skills/skill_config.gd")

signal skill_triggered(skill_id: String, label: String, points: int)
signal chain_updated(pending_points: int, multiplier: float, time_left_ratio: float, latest_label: String)
signal chain_banked(total_banked: int, added_points: int, multiplier: float)
signal chain_broken(lost_points: int, reason: String)

var total_banked_points: int = 0
var best_chain_points: int = 0
var pending_points: float = 0.0
var current_multiplier: float = 1.0
var chain_timer: float = 0.0
var latest_label: String = ""

var _vehicle_ref: Node3D = null
var _traffic_manager: Node = null
var _race_manager: Node = null
var _sim_time: float = 0.0
var _suspended: bool = false
var _clean_timer: float = 0.0
var _speed_emit_accum: float = 0.0
var _drift_emit_accum: float = 0.0
var _draft_emit_accum: float = 0.0
var _last_near_miss_time: float = -10.0
var _near_miss_actor_cd: Dictionary = {} # instance_id -> time
var _overtake_actor_cd: Dictionary = {}  # instance_id -> time
var _prev_rel_along: Dictionary = {}     # instance_id -> previous signed along-dist
var _next_rel_along: Dictionary = {}     # rebuilt each step to drop stale/despawned actors
var _prune_timer: float = 0.0


func setup(player_veh: Node3D, traffic_mgr: Node, race_mgr: Node) -> void:
	_vehicle_ref = player_veh
	_traffic_manager = traffic_mgr
	_race_manager = race_mgr


func update_player_vehicle(player_veh: Node3D) -> void:
	_vehicle_ref = player_veh
	_prev_rel_along.clear()


func set_suspended(suspended: bool) -> void:
	_suspended = suspended


func reset_session() -> void:
	total_banked_points = 0
	best_chain_points = 0
	pending_points = 0.0
	current_multiplier = 1.0
	chain_timer = 0.0
	latest_label = ""
	_clean_timer = 0.0
	_speed_emit_accum = 0.0
	_drift_emit_accum = 0.0
	_draft_emit_accum = 0.0
	_near_miss_actor_cd.clear()
	_overtake_actor_cd.clear()
	_prev_rel_along.clear()
	_next_rel_along.clear()
	_last_near_miss_time = -10.0


func _exit_tree() -> void:
	_vehicle_ref = null
	_traffic_manager = null
	_race_manager = null
	_near_miss_actor_cd.clear()
	_overtake_actor_cd.clear()
	_prev_rel_along.clear()
	_next_rel_along.clear()
	_last_near_miss_time = -10.0


func _get_mode_multiplier() -> float:
	if _race_manager and is_instance_valid(_race_manager):
		var st := int(_race_manager.get("state"))
		if st == 2: # RaceManager.RaceState.RACING
			var rdef: Variant = _race_manager.get("race_definition")
			if rdef != null and String(rdef.get("event_category")) == "circuit":
				return SkillConfig.MODE_MULT_GP_CIRCUIT
			return SkillConfig.MODE_MULT_STREET_RACE
	return SkillConfig.MODE_MULT_FREE_ROAM


func _physics_process(delta: float) -> void:
	if _suspended or (is_inside_tree() and get_tree().paused):
		return
	if _vehicle_ref == null or not is_instance_valid(_vehicle_ref):
		return
	if not bool(_vehicle_ref.get("is_occupied")):
		if pending_points > 0.0:
			chain_timer = maxf(0.0, chain_timer - delta)
			if chain_timer <= 0.0:
				_bank_chain()
		return
	var fwd_spd := float(_vehicle_ref.get("_forward_speed"))
	var vel := Vector3.ZERO
	if _vehicle_ref is CharacterBody3D:
		vel = (_vehicle_ref as CharacterBody3D).velocity
	var fwd_dir := -_vehicle_ref.global_transform.basis.z
	fwd_dir.y = 0.0
	if fwd_dir.length_squared() < 0.0001:
		return
	fwd_dir = fwd_dir.normalized()

	var traffic_list: Array = []
	if _traffic_manager and is_instance_valid(_traffic_manager) and _traffic_manager.has_method("get_active_vehicles"):
		traffic_list = _traffic_manager.call("get_active_vehicles")

	var rival_list: Array = []
	if _race_manager and is_instance_valid(_race_manager):
		var racers_var: Variant = _race_manager.get("_racers")
		if racers_var is Array:
			for entry in (racers_var as Array):
				if entry is Dictionary and not bool(entry.get("is_player", false)):
					var rv := entry.get("vehicle") as Node3D
					if rv and is_instance_valid(rv):
						rival_list.append(rv)

	step_telemetry(_vehicle_ref.global_position, fwd_dir, fwd_spd, vel, traffic_list, rival_list, delta)


## Pure telemetry step (also directly callable from headless unit tests).
func step_telemetry(
	player_pos: Vector3,
	fwd_dir: Vector3,
	forward_speed: float,
	world_vel: Vector3,
	traffic_actors: Array,
	rival_actors: Array,
	delta: float
) -> void:
	_sim_time += delta
	_prune_timer += delta
	if _prune_timer >= 5.0:
		_prune_timer = 0.0
		_prune_cooldowns()

	var mode_mult := _get_mode_multiplier()
	var fwd := Vector2(fwd_dir.x, fwd_dir.z).normalized() if (fwd_dir.x * fwd_dir.x + fwd_dir.z * fwd_dir.z) > 0.0001 else Vector2.UP
	var p2 := Vector2(player_pos.x, player_pos.z)
	var v2 := Vector2(world_vel.x, world_vel.z)
	var h_speed := v2.length()

	# 1. Speed (requires genuine forward movement — blocks reverse/stationary exploits)
	if forward_speed >= SkillConfig.SPEED_MIN_MPS:
		var t := clampf((forward_speed - SkillConfig.SPEED_MIN_MPS) / maxf(SkillConfig.SPEED_FULL_MPS - SkillConfig.SPEED_MIN_MPS, 1.0), 0.25, 1.0)
		var pts := SkillConfig.SPEED_POINTS_PER_SEC * t * mode_mult * delta
		_add_skill_points("speed", "SPEED", pts, false)
		_speed_emit_accum += pts
		if _speed_emit_accum >= 65.0:
			skill_triggered.emit("speed", "SPEED +%d" % int(round(_speed_emit_accum)), int(round(_speed_emit_accum)))
			latest_label = "SPEED"
			_speed_emit_accum = 0.0
	else:
		_speed_emit_accum = 0.0

	# 2. Clean driving (sustained driving without collision)
	if forward_speed >= SkillConfig.CLEAN_MIN_SPEED_MPS:
		_clean_timer += delta
		if _clean_timer >= SkillConfig.CLEAN_INTERVAL_SEC:
			_clean_timer = 0.0
			var cpts := int(round(SkillConfig.CLEAN_POINTS * mode_mult))
			_add_skill_points("clean", "CLEAN DRIVE", float(cpts), true)
	else:
		_clean_timer = maxf(0.0, _clean_timer - delta * 0.5)

	# 3. Drifting (slip angle + genuine forward speed blocks stationary donuts)
	if forward_speed >= SkillConfig.DRIFT_MIN_SPEED_MPS and h_speed >= SkillConfig.DRIFT_MIN_SPEED_MPS:
		var vel_dir := v2 / h_speed
		var slip := acos(clampf(vel_dir.dot(fwd), -1.0, 1.0))
		if slip >= SkillConfig.DRIFT_MIN_SLIP_RAD:
			var d_ratio := clampf(slip / 0.75, 0.35, 1.3)
			var dpts := SkillConfig.DRIFT_POINTS_PER_SEC * d_ratio * mode_mult * delta
			_add_skill_points("drift", "DRIFT", dpts, false)
			_drift_emit_accum += dpts
			if _drift_emit_accum >= 80.0:
				skill_triggered.emit("drift", "DRIFT +%d" % int(round(_drift_emit_accum)), int(round(_drift_emit_accum)))
				latest_label = "DRIFT"
				_drift_emit_accum = 0.0
		else:
			_drift_emit_accum = 0.0
	else:
		_drift_emit_accum = 0.0

	# 4. Near miss, Overtake, and Drafting checks against traffic + rivals
	_next_rel_along.clear()
	var drafting_hit := false
	_evaluate_actor_list(p2, fwd, forward_speed, traffic_actors, false, mode_mult)
	if forward_speed >= SkillConfig.DRAFT_MIN_SPEED_MPS:
		drafting_hit = _check_drafting(p2, fwd, traffic_actors) or _check_drafting(p2, fwd, rival_actors)
	_evaluate_actor_list(p2, fwd, forward_speed, rival_actors, true, mode_mult)
	var old_rel := _prev_rel_along
	_prev_rel_along = _next_rel_along
	_next_rel_along = old_rel

	if drafting_hit:
		var sl_pts := SkillConfig.DRAFT_POINTS_PER_SEC * mode_mult * delta
		_add_skill_points("draft", "SLIPSTREAM", sl_pts, false)
		_draft_emit_accum += sl_pts
		if _draft_emit_accum >= 60.0:
			skill_triggered.emit("draft", "SLIPSTREAM +%d" % int(round(_draft_emit_accum)), int(round(_draft_emit_accum)))
			latest_label = "SLIPSTREAM"
			_draft_emit_accum = 0.0
	else:
		_draft_emit_accum = 0.0

	# 5. Chain decay & auto-banking
	if pending_points > 0.0:
		chain_timer = maxf(0.0, chain_timer - delta)
		if chain_timer <= 0.0:
			_bank_chain()
		else:
			chain_updated.emit(int(round(pending_points)), current_multiplier, clampf(chain_timer / SkillConfig.CHAIN_DECAY_SEC, 0.0, 1.0), latest_label)


func _evaluate_actor_list(p2: Vector2, fwd: Vector2, forward_speed: float, actors: Array, is_rival: bool, mode_mult: float) -> void:
	var right := Vector2(-fwd.y, fwd.x)
	for raw in actors:
		var actor := raw as Node3D
		if actor == null or not is_instance_valid(actor):
			continue
		var aid := actor.get_instance_id()
		var a2 := Vector2(actor.global_position.x, actor.global_position.z)
		var rel := a2 - p2
		var along := rel.dot(fwd)
		var lat := absf(rel.dot(right))
		var has_prev := _prev_rel_along.has(aid)
		var prev_along := float(_prev_rel_along.get(aid, along))
		var not_teleported := absf(along - prev_along) <= SkillConfig.OVERTAKE_MAX_FRAME_JUMP_M

		# Overtake detection: clean longitudinal zero-crossing (ahead -> behind) in same direction
		if has_prev and not_teleported and forward_speed >= SkillConfig.OVERTAKE_MIN_SPEED_MPS and lat <= SkillConfig.OVERTAKE_MAX_LAT_M:
			if prev_along > 0.0 and along <= 0.0:
				var actor_fwd := -actor.global_transform.basis.z
				var af2 := Vector2(actor_fwd.x, actor_fwd.z)
				var same_dir := af2.length_squared() > 0.0001 and af2.normalized().dot(fwd) >= SkillConfig.OVERTAKE_SAME_DIR_DOT
				if same_dir:
					var last_ot := float(_overtake_actor_cd.get(aid, -99.0))
					if (_sim_time - last_ot) >= SkillConfig.OVERTAKE_ACTOR_COOLDOWN_SEC:
						_overtake_actor_cd[aid] = _sim_time
						var base_ot := SkillConfig.OVERTAKE_RIVAL_POINTS if is_rival else SkillConfig.OVERTAKE_TRAFFIC_POINTS
						var label := "OVERTAKE" if is_rival else "PASS"
						_add_skill_points("overtake", label, float(round(base_ot * mode_mult)), true)

		# Near miss detection (civilian traffic corridor: avoids body contact & requires active closing/passing)
		if not is_rival and has_prev and not_teleported and forward_speed >= SkillConfig.NEAR_MISS_MIN_SPEED_MPS:
			var is_passing := (prev_along - along) > 0.02
			var in_corridor := lat >= SkillConfig.NEAR_MISS_MIN_LAT_M and lat <= SkillConfig.NEAR_MISS_MAX_LAT_M and absf(along) <= SkillConfig.NEAR_MISS_ALONG_HALF_M
			if is_passing and in_corridor:
				if (_sim_time - _last_near_miss_time) >= SkillConfig.NEAR_MISS_GLOBAL_COOLDOWN_SEC:
					var last_nm := float(_near_miss_actor_cd.get(aid, -99.0))
					if (_sim_time - last_nm) >= SkillConfig.NEAR_MISS_ACTOR_COOLDOWN_SEC:
						_last_near_miss_time = _sim_time
						_near_miss_actor_cd[aid] = _sim_time
						var nm_pts := int(round(SkillConfig.NEAR_MISS_POINTS * mode_mult))
						_add_skill_points("near_miss", "NEAR MISS", float(nm_pts), true)

		if absf(along) <= 120.0:
			_next_rel_along[aid] = along


func _check_drafting(p2: Vector2, fwd: Vector2, actors: Array) -> bool:
	var right := Vector2(-fwd.y, fwd.x)
	for raw in actors:
		var actor := raw as Node3D
		if actor == null or not is_instance_valid(actor):
			continue
		var a2 := Vector2(actor.global_position.x, actor.global_position.z)
		var rel := a2 - p2
		var along := rel.dot(fwd)
		if along >= SkillConfig.DRAFT_MIN_DIST_M and along <= SkillConfig.DRAFT_MAX_DIST_M:
			if absf(rel.dot(right)) <= SkillConfig.DRAFT_MAX_LAT_M:
				return true
	return false


func notify_collision(_collider: Object, closing_speed_mps: float, _contact_normal: Vector3, _is_wall: bool) -> void:
	_clean_timer = 0.0
	if pending_points <= 0.0:
		return
	if closing_speed_mps >= SkillConfig.CRASH_BREAK_CLOSING_MPS:
		var lost := int(round(pending_points * current_multiplier))
		pending_points = 0.0
		current_multiplier = 1.0
		chain_timer = 0.0
		latest_label = ""
		chain_broken.emit(lost, "CRASH")
	elif closing_speed_mps >= SkillConfig.SCRAPE_REDUCE_CLOSING_MPS:
		pending_points *= (1.0 - SkillConfig.SCRAPE_PENALTY_RATIO)
		_recompute_multiplier()
		chain_timer = minf(chain_timer, SkillConfig.CHAIN_DECAY_SEC * 0.6)
		latest_label = "SCRAPE"
		chain_updated.emit(int(round(pending_points)), current_multiplier, clampf(chain_timer / SkillConfig.CHAIN_DECAY_SEC, 0.0, 1.0), latest_label)


func _add_skill_points(skill_id: String, label: String, amount: float, emit_immediate: bool) -> void:
	if amount <= 0.0:
		return
	pending_points += amount
	chain_timer = SkillConfig.CHAIN_DECAY_SEC
	latest_label = label
	_recompute_multiplier()
	if emit_immediate:
		var pts_i := int(round(amount))
		skill_triggered.emit(skill_id, "%s +%d" % [label, pts_i], pts_i)
	chain_updated.emit(int(round(pending_points)), current_multiplier, 1.0, latest_label)


func _recompute_multiplier() -> void:
	var mult := 1.0
	for i in range(SkillConfig.TIER_POINT_THRESHOLDS.size()):
		if int(round(pending_points)) >= SkillConfig.TIER_POINT_THRESHOLDS[i]:
			mult = SkillConfig.TIER_MULTIPLIERS[i]
	current_multiplier = minf(mult, SkillConfig.MAX_MULTIPLIER)


func _bank_chain() -> void:
	if pending_points <= 0.0:
		return
	var banked_add := int(round(pending_points * current_multiplier))
	var mult_used := current_multiplier
	total_banked_points += banked_add
	if banked_add > best_chain_points:
		best_chain_points = banked_add
	pending_points = 0.0
	current_multiplier = 1.0
	chain_timer = 0.0
	latest_label = ""
	chain_banked.emit(total_banked_points, banked_add, mult_used)


func _prune_cooldowns() -> void:
	for d in [_near_miss_actor_cd, _overtake_actor_cd]:
		var stale: Array = []
		for k in d:
			if (_sim_time - float(d[k])) > SkillConfig.ACTOR_COOLDOWN_PRUNE_SEC:
				stale.append(k)
		for k in stale:
			d.erase(k)
