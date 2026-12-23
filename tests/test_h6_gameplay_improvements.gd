## H6 Driving Experience & Skill System regression test suite.
## Covers fair collision physics, Skill Points & Skill Chain (anti-farming),
## day/night headlight & rear-light behavior, and region-weighted NH-48 highway density.
extends RefCounted

const StreetCityWorldScene := preload("res://game/world/street_city.tscn")
const StreetVehicleScript := preload("res://game/vehicles/street_vehicle.gd")
const TrafficConfig := preload("res://game/traffic/traffic_config.gd")
const TrafficLaneGraph := preload("res://game/traffic/traffic_lane_graph.gd")
const TrafficVehicle := preload("res://game/traffic/traffic_vehicle.gd")
const TrafficManager := preload("res://game/traffic/traffic_manager.gd")
const SkillConfig := preload("res://game/skills/skill_config.gd")
const SkillScoreManager := preload("res://game/skills/skill_score_manager.gd")
const SkillHUD := preload("res://game/ui/skill_hud.gd")
const RaceManager := preload("res://game/race/race_manager.gd")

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

	await _test_collision_response(root)
	await _test_skill_system(root)
	await _test_h61_continuous_skill_and_hud(root)
	await _test_day_night_lighting(root)
	await _test_highway_density_and_isolation(root)

	return {
		"suite": "H6DrivingSkills",
		"passed": _passed,
		"failed": _failed,
		"errors": _errors,
	}


func _test_collision_response(root: Window) -> void:
	# 1. StreetVehicle fair head-on & sideswipe speed retention
	var sv_scene := preload("res://game/vehicles/street_vehicle.tscn")
	var car := sv_scene.instantiate() as StreetVehicle
	root.add_child(car)
	await root.get_tree().process_frame

	car._forward_speed = 20.0
	car._apply_fair_traffic_impact(Vector3(0.0, 0.0, 1.0), Vector3(0.0, 0.0, -1.0), 18.0)
	_assert(car._forward_speed >= 6.0 and car._forward_speed <= 14.0, "Head-on must retain partial speed (not 0), got %.2f" % car._forward_speed)

	car._forward_speed = 20.0
	car._apply_fair_traffic_impact(Vector3(1.0, 0.0, 0.0), Vector3(0.0, 0.0, -1.0), 12.0)
	_assert(car._forward_speed >= 16.0, "Sideswipe must retain >=80%% speed, got %.2f" % car._forward_speed)

	# 2. TrafficVehicle knockback, recovery brake lights, debounce & clean recovery
	var tm := TrafficManager.new()
	root.add_child(tm)
	await root.get_tree().process_frame
	var tv := tm._pool[0] as TrafficVehicle
	var eid := tm.lane_graph.edge_ids[0]
	var pos := tm.lane_graph.sample_edge_position(eid, 0.3)
	tv.activate(eid, 5.0, pos, 0.0, 14.0, 0)
	var pre_spd := tv.speed_mps

	tm.notify_player_collision(tv, 16.0, Vector3(0.0, 0.0, 1.0), false)
	_assert(tv.is_recovering(), "TrafficVehicle must enter recovery after player collision")
	_assert(tv.is_braking, "TrafficVehicle brake lights must activate during recovery")
	_assert(tv.speed_mps < pre_spd, "TrafficVehicle must lose speed on impact")
	_assert(tv.impact_vel.length() > 1.0, "TrafficVehicle must receive horizontal knockback velocity")
	_assert(absf(tv.impact_vel.y) < 0.001, "Impact impulse must stay strictly horizontal (y=0)")

	# Debounce prevents repeated impulse spam within 0.25s
	var first_imp := tv.impact_vel
	tm.notify_player_collision(tv, 25.0, Vector3(0.0, 0.0, 1.0), false)
	_assert(tv.impact_vel.is_equal_approx(first_imp), "Collision debounce must block repeated impulse spam")

	# Step recovery to completion
	for _i in range(50):
		tv.apply_kinematic_step(pos, 0.0, 0.05, false)
	_assert(not tv.is_recovering(), "TrafficVehicle must recover cleanly back to normal driving state")

	tm.queue_free()
	car.queue_free()
	await root.get_tree().process_frame


func _test_skill_system(root: Window) -> void:
	var sm := SkillScoreManager.new()
	root.add_child(sm)
	await root.get_tree().process_frame

	var banked_events: Array = []
	var broken_events: Array = []
	sm.chain_banked.connect(func(total: int, added: int, mult: float): banked_events.append({"t": total, "a": added, "m": mult}))
	sm.chain_broken.connect(func(lost: int, reason: String): broken_events.append({"l": lost, "r": reason}))

	var dummy_traffic := Node3D.new()
	var dummy_rival := Node3D.new()
	root.add_child(dummy_traffic)
	root.add_child(dummy_rival)

	# Speed points (forward >= 20 m/s)
	sm.reset_session()
	sm.step_telemetry(Vector3.ZERO, Vector3(0, 0, -1), 26.0, Vector3(0, 0, -26.0), [], [], 1.0)
	_assert(sm.pending_points > 20.0, "High forward speed must award Speed points")

	# Stationary / reverse must NOT award Speed points
	sm.reset_session()
	sm.step_telemetry(Vector3.ZERO, Vector3(0, 0, -1), -25.0, Vector3(0, 0, 25.0), [], [], 1.0)
	_assert(sm.pending_points == 0.0, "Reverse driving must NOT award Speed points")

	# Clean driving awards after interval
	sm.reset_session()
	for _i in range(7):
		sm.step_telemetry(Vector3.ZERO, Vector3(0, 0, -1), 12.0, Vector3(0, 0, -12.0), [], [], 1.0)
	_assert(sm.pending_points >= SkillConfig.CLEAN_POINTS, "Sustained clean driving must award Clean Drive points")

	# Near miss + anti-farming per-actor cooldown (speed 17.0 isolates Near Miss from Speed bonus)
	sm.reset_session()
	dummy_traffic.global_position = Vector3(3.2, 0.0, -3.0)
	sm.step_telemetry(Vector3.ZERO, Vector3(0, 0, -1), 17.0, Vector3(0, 0, -17.0), [dummy_traffic], [], 1.0 / 60.0)
	dummy_traffic.global_position = Vector3(3.2, 0.0, -2.5)
	sm.step_telemetry(Vector3.ZERO, Vector3(0, 0, -1), 17.0, Vector3(0, 0, -17.0), [dummy_traffic], [], 1.0 / 60.0)
	var after_first_nm := sm.pending_points
	_assert(after_first_nm >= SkillConfig.NEAR_MISS_POINTS, "Close fast pass must trigger Near Miss")
	dummy_traffic.global_position = Vector3(3.2, 0.0, -2.0)
	sm.step_telemetry(Vector3.ZERO, Vector3(0, 0, -1), 17.0, Vector3(0, 0, -17.0), [dummy_traffic], [], 2.0)
	_assert(is_equal_approx(sm.pending_points, after_first_nm), "Per-actor cooldown must block repeated Near Miss farming")

	# Overtake rival (continuous same-direction zero crossing)
	sm.reset_session()
	dummy_rival.rotation = Vector3.ZERO # Faces -Z (same direction as player)
	dummy_rival.global_position = Vector3(2.5, 0.0, -0.4)
	sm.step_telemetry(Vector3.ZERO, Vector3(0, 0, -1), 16.0, Vector3(0, 0, -16.0), [], [dummy_rival], 1.0 / 60.0)
	dummy_rival.global_position = Vector3(2.5, 0.0, 0.2)
	sm.step_telemetry(Vector3.ZERO, Vector3(0, 0, -1), 16.0, Vector3(0, 0, -16.0), [], [dummy_rival], 1.0 / 60.0)
	_assert(sm.pending_points >= SkillConfig.OVERTAKE_RIVAL_POINTS, "Passing rival ahead->behind must award Overtake")

	# Drifting (genuine slip angle + forward speed) vs stationary donut (0 pts)
	sm.reset_session()
	sm.step_telemetry(Vector3.ZERO, Vector3(0, 0, -1), 15.0, Vector3(8.0, 0, -12.0), [], [], 0.5)
	_assert(sm.pending_points > 20.0, "High-speed sideways slip must award Drift points")
	sm.reset_session()
	sm.step_telemetry(Vector3.ZERO, Vector3(0, 0, -1), 1.0, Vector3(2.0, 0, -0.5), [], [], 1.0)
	_assert(sm.pending_points == 0.0, "Stationary donut must NOT award Drift points")

	# Drafting / slipstream
	sm.reset_session()
	dummy_rival.global_position = Vector3(0.0, 0.0, -16.0)
	sm.step_telemetry(Vector3.ZERO, Vector3(0, 0, -1), 20.0, Vector3(0, 0, -20.0), [], [dummy_rival], 0.5)
	_assert(sm.pending_points > 20.0, "Following inside slipstream cone must award Drafting points")

	# Multiplier cap at 5x and banking after decay
	sm.reset_session()
	sm._add_skill_points("test", "BIG", 9000.0, false)
	_assert(is_equal_approx(sm.current_multiplier, SkillConfig.MAX_MULTIPLIER), "Chain multiplier must cap at 5x")
	sm.step_telemetry(Vector3.ZERO, Vector3(0, 0, -1), 0.0, Vector3.ZERO, [], [], SkillConfig.CHAIN_DECAY_SEC + 0.5)
	_assert(not banked_events.is_empty() and sm.total_banked_points > 0, "Chain must bank automatically after decay timer")

	# Scrape reduces chain; hard crash breaks chain
	sm.reset_session()
	sm._add_skill_points("test", "BUILD", 1000.0, false)
	var before_scrape := sm.pending_points
	sm.notify_collision(null, 4.0, Vector3.BACK, false)
	_assert(sm.pending_points > 0.0 and sm.pending_points < before_scrape, "Light scrape must reduce chain rather than wipe it")
	sm.notify_collision(null, 15.0, Vector3.BACK, false)
	_assert(sm.pending_points == 0.0 and not broken_events.is_empty(), "Serious crash must break chain and forfeit pending points")

	dummy_traffic.queue_free()
	dummy_rival.queue_free()
	sm.queue_free()
	await root.get_tree().process_frame


func _test_h61_continuous_skill_and_hud(root: Window) -> void:
	var sm := SkillScoreManager.new()
	var hud := SkillHUD.new()
	root.add_child(sm)
	root.add_child(hud)
	await root.get_tree().process_frame
	hud.bind_manager(sm)

	var triggered: Array[String] = []
	sm.skill_triggered.connect(func(skill_id: String, _label: String, _pts: int): triggered.append(skill_id))

	var actor := Node3D.new()
	root.add_child(actor)
	var dt := 1.0 / 60.0

	# 1. Overtaking: 60 Hz continuous pass at 10 m/s closing speed (same-direction traffic)
	sm.reset_session()
	triggered.clear()
	actor.rotation = Vector3.ZERO # Faces -Z (same direction)
	for i in range(60):
		var rel_z := -5.0 + float(i) * (10.0 * dt) # Moves -5m (ahead) -> +5m (behind)
		actor.global_position = Vector3(6.0, 0.0, rel_z) # Outside Near-Miss (5.2m), inside Overtake (7.0m)
		sm.step_telemetry(Vector3.ZERO, Vector3(0, 0, -1), 16.0, Vector3(0, 0, -16.0), [actor], [], dt)
	_assert(triggered.count("overtake") == 1, "60 Hz continuous same-dir traffic pass must trigger exactly 1 PASS, got %d" % triggered.count("overtake"))

	# 2. Overtaking: oncoming traffic (opposite heading) must NOT trigger PASS
	sm.reset_session()
	triggered.clear()
	actor.rotation = Vector3(0.0, PI, 0.0) # Faces +Z (oncoming)
	for i in range(60):
		var rel_z := -5.0 + float(i) * (15.0 * dt)
		actor.global_position = Vector3(6.0, 0.0, rel_z)
		sm.step_telemetry(Vector3.ZERO, Vector3(0, 0, -1), 16.0, Vector3(0, 0, -16.0), [actor], [], dt)
	_assert(triggered.count("overtake") == 0, "Oncoming traffic must NOT trigger Overtake/PASS")

	# 3. Overtaking: 60 Hz continuous AI rival overtake works once (with cooldown)
	sm.reset_session()
	triggered.clear()
	actor.rotation = Vector3.ZERO
	for i in range(60):
		var rel_z := -4.0 + float(i) * (8.0 * dt) # 8 m/s closing speed
		actor.global_position = Vector3(3.0, 0.0, rel_z)
		sm.step_telemetry(Vector3.ZERO, Vector3(0, 0, -1), 16.0, Vector3(0, 0, -16.0), [], [actor], dt)
	_assert(triggered.count("overtake") == 1, "60 Hz continuous AI rival pass must trigger exactly 1 OVERTAKE")
	# Immediate repeat pass inside cooldown must NOT trigger again
	for i in range(60):
		var rel_z := -4.0 + float(i) * (8.0 * dt)
		actor.global_position = Vector3(3.0, 0.0, rel_z)
		sm.step_telemetry(Vector3.ZERO, Vector3(0, 0, -1), 16.0, Vector3(0, 0, -16.0), [], [actor], dt)
	_assert(triggered.count("overtake") == 1, "Overtake cooldown must block duplicate awards on same rival")

	# 4. Actor disappearing/recycling (large jump) must NOT cause false overtake
	sm.reset_session()
	triggered.clear()
	actor.rotation = Vector3.ZERO
	actor.global_position = Vector3(3.0, 0.0, -20.0)
	sm.step_telemetry(Vector3.ZERO, Vector3(0, 0, -1), 16.0, Vector3(0, 0, -16.0), [actor], [], dt)
	actor.global_position = Vector3(3.0, 0.0, 20.0) # 40m recycle jump
	sm.step_telemetry(Vector3.ZERO, Vector3(0, 0, -1), 16.0, Vector3(0, 0, -16.0), [actor], [], dt)
	_assert(triggered.count("overtake") == 0, "Teleported/recycled actor must NOT trigger false overtake")

	# 5. Near-Miss: adjacent lane (3.2m & 4.8m) and diagonal close pass trigger cleanly
	for lat_x in [3.2, 4.8]:
		sm.reset_session()
		triggered.clear()
		actor.rotation = Vector3.ZERO
		for i in range(30):
			var rel_z := -5.0 + float(i) * (10.0 * dt)
			actor.global_position = Vector3(lat_x, 0.0, rel_z)
			sm.step_telemetry(Vector3.ZERO, Vector3(0, 0, -1), 17.0, Vector3(0, 0, -17.0), [actor], [], dt)
		_assert(triggered.count("near_miss") == 1, "Adjacent lane pass (lat=%.1fm) must trigger exactly 1 Near-Miss, got %d" % [lat_x, triggered.count("near_miss")])

	# Diagonal close pass (lat 2.6m -> 3.8m)
	sm.reset_session()
	triggered.clear()
	for i in range(30):
		var rel_z := -4.5 + float(i) * (10.0 * dt)
		var rel_x := 2.6 + float(i) * 0.04
		actor.global_position = Vector3(rel_x, 0.0, rel_z)
		sm.step_telemetry(Vector3.ZERO, Vector3(0, 0, -1), 17.0, Vector3(0, 0, -17.0), [actor], [], dt)
	_assert(triggered.count("near_miss") == 1, "Diagonal close pass must trigger Near-Miss")

	# Far pass (7.5m) must NOT trigger Near-Miss
	sm.reset_session()
	triggered.clear()
	for i in range(30):
		actor.global_position = Vector3(7.5, 0.0, -4.0 + float(i) * (10.0 * dt))
		sm.step_telemetry(Vector3.ZERO, Vector3(0, 0, -1), 17.0, Vector3(0, 0, -17.0), [actor], [], dt)
	_assert(triggered.count("near_miss") == 0, "Far pass (7.5m) must NOT trigger Near-Miss")

	# Body contact overlap (lat 1.2m < 1.85m) must NOT count as clean Near-Miss
	sm.reset_session()
	triggered.clear()
	for i in range(30):
		actor.global_position = Vector3(1.2, 0.0, -4.0 + float(i) * (10.0 * dt))
		sm.step_telemetry(Vector3.ZERO, Vector3(0, 0, -1), 17.0, Vector3(0, 0, -17.0), [actor], [], dt)
	_assert(triggered.count("near_miss") == 0, "Body contact overlap (lat=1.2m) must NOT trigger clean Near-Miss")

	# Driving alongside at matched speed (prev_along == along) must NOT trigger Near-Miss
	sm.reset_session()
	triggered.clear()
	actor.global_position = Vector3(3.0, 0.0, 0.0)
	for _i in range(30):
		sm.step_telemetry(Vector3.ZERO, Vector3(0, 0, -1), 17.0, Vector3(0, 0, -17.0), [actor], [], dt)
	_assert(triggered.count("near_miss") == 0, "Matched-speed driving alongside must NOT trigger Near-Miss")

	# 6. SkillHUD discrete notification priority hold
	sm.reset_session()
	sm._add_skill_points("near_miss", "NEAR MISS", 250.0, true)
	_assert(hud._label_sub.text == "NEAR MISS +250", "Discrete skill label must survive immediate chain_updated, got '%s'" % hud._label_sub.text)
	sm._add_skill_points("speed", "SPEED", 50.0, false)
	sm.skill_triggered.emit("speed", "SPEED +65", 65)
	_assert(hud._label_sub.text == "NEAR MISS +250", "Continuous SPEED must NOT overwrite held discrete label, got '%s'" % hud._label_sub.text)
	_assert(hud._label_main.text.begins_with("300"), "Pending points must still update during hold, got '%s'" % hud._label_main.text)
	# Newer discrete skill replaces older held label
	sm._add_skill_points("overtake", "OVERTAKE", 400.0, true)
	_assert(hud._label_sub.text == "OVERTAKE +400", "Newer discrete skill must replace held notification, got '%s'" % hud._label_sub.text)
	# After hold expiry, normal chain label resumes
	hud._process(SkillConfig.HUD_DISCRETE_HOLD_SEC + 0.1)
	sm._add_skill_points("speed", "SPEED", 20.0, false)
	_assert(hud._label_sub.text == "SPEED", "HUD must return to active chain label after hold expiry, got '%s'" % hud._label_sub.text)

	actor.queue_free()
	hud.queue_free()
	sm.queue_free()
	await root.get_tree().process_frame


func _test_day_night_lighting(root: Window) -> void:
	var world := StreetCityWorldScene.instantiate()
	root.add_child(world)
	for _i in range(6):
		await root.get_tree().process_frame

	var lighting: Node = world.get("lighting")
	var veh := world.get("vehicle") as StreetVehicle
	var tm := world.get("traffic_manager") as TrafficManager
	_assert(lighting != null and veh != null and tm != null, "World must mount lighting, vehicle, and traffic_manager")
	if lighting == null or veh == null or tm == null:
		world.queue_free()
		await root.get_tree().process_frame
		return

	veh.is_occupied = true
	# DAY preset (0)
	lighting.apply_preset(0)
	veh._update_lights(false)
	_assert(veh.head_light_spot == null or not veh.head_light_spot.visible, "DAY must disable player headlight SpotLight3D beam")
	if not veh._headlight_mats.is_empty():
		_assert(not veh._headlight_mats[0].emission_enabled, "DAY must disable player headlight emission")
	if veh._tail_mat:
		_assert(not veh._tail_mat.emission_enabled, "DAY idle must disable taillight emission")
	# Braking during DAY still activates brake lights
	veh._update_lights(true)
	if veh._tail_mat:
		_assert(veh._tail_mat.emission_enabled and veh._tail_mat.emission_energy_multiplier > 1.5, "DAY braking must still illuminate brake lights")

	# NIGHT preset (2) restores headlights & beams
	lighting.apply_preset(2)
	veh._update_lights(false)
	_assert(veh.head_light_spot == null or veh.head_light_spot.visible, "NIGHT must enable player headlight SpotLight3D beam")
	if not veh._headlight_mats.is_empty():
		_assert(veh._headlight_mats[0].emission_enabled and veh._headlight_mats[0].emission_energy_multiplier > 1.0, "NIGHT must illuminate player headlights")
	if veh._tail_mat:
		_assert(veh._tail_mat.emission_enabled and veh._tail_mat.emission_energy_multiplier > 0.5, "NIGHT must illuminate player rear lights")

	# TrafficVehicle idle rear light OFF in DAY, ON in NIGHT
	var tv := tm._pool[0] as TrafficVehicle
	tv.set_night_lights(false)
	tv.set_braking_visual(false)
	_assert(not (tv._tl_bar.material_override as StandardMaterial3D).emission_enabled, "TrafficVehicle idle rear light must NOT glow during DAY")
	tv.set_night_lights(true)
	_assert((tv._tl_bar.material_override as StandardMaterial3D).emission_enabled, "TrafficVehicle idle rear light MUST glow during NIGHT")

	# Vehicle swap preserves lighting state
	veh.is_occupied = false
	var def := preload("res://game/vehicles/vehicle_catalog.gd").get_default_definition()
	var swapped := bool(world.spawn_player_vehicle(def, null, null, true))
	if swapped and world.get("vehicle") is StreetVehicle:
		var v2 := world.get("vehicle") as StreetVehicle
		_assert(is_equal_approx(v2.get_night_factor(), 1.0), "Swapped player vehicle must inherit current night_factor")

	world.queue_free()
	await root.get_tree().process_frame


func _test_highway_density_and_isolation(root: Window) -> void:
	var g: TrafficLaneGraph = TrafficLaneGraph.build_default_nayagarh_graph()
	_assert(g.edges_by_region.has("downtown"), "TrafficLaneGraph must index downtown edges")
	_assert(g.edges_by_region.has("highway_south"), "TrafficLaneGraph must index highway_south edges")

	var tm := TrafficManager.new()
	var hw_focus := Node3D.new()
	hw_focus.position = Vector3(5.75, 0.0, 260.0) # Center of NH-48 Southbound
	root.add_child(hw_focus)
	root.add_child(tm)
	await root.get_tree().process_frame

	tm.setup(null, null, null, hw_focus, null)
	for _i in range(200):
		tm._physics_process(0.1)

	var active := tm.get_active_vehicles()
	_assert(active.size() >= 4 and active.size() <= TrafficConfig.DEFAULT_ACTIVE_COUNT, "NH-48 must populate 4..10 cars, got %d" % active.size())
	var hw_count := 0
	var excluded_hits := 0
	for tv in active:
		if tv.global_position.z >= TrafficConfig.HIGHWAY_ENTRY_Z:
			hw_count += 1
		if tv.global_position.x >= TrafficConfig.EXCLUDED_MIN_X:
			excluded_hits += 1
		if tv.global_position.z >= TrafficConfig.EXCLUDED_COASTAL_MIN_Z:
			excluded_hits += 1
		if tv.global_position.z > 350.0 and tv.global_position.x < TrafficConfig.EXCLUDED_DESERT_MAX_X:
			excluded_hits += 1
	var hw_ratio := float(hw_count) / maxf(1.0, float(active.size()))
	_assert(hw_ratio >= 0.70, "NH-48 should receive >=70%% of active spawns when player is on highway, got %.1f%% (%d/%d)" % [hw_ratio * 100.0, hw_count, active.size()])
	_assert(excluded_hits == 0, "Zero traffic allowed on GP circuit, pit, paddock, or sealed stubs")

	# Race isolation still clears all highway traffic
	tm._on_race_state_changed(RaceManager.RaceState.RACING)
	_assert(tm.get_active_count() == 0, "Race state must clear all NH-48 civilian traffic")

	tm.queue_free()
	hw_focus.queue_free()
	await root.get_tree().process_frame
