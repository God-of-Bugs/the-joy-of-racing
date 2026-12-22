## H5 Civilian Traffic System + Road AI regression test suite.
## Verifies Indian LHT polarity, lane graph validation, exclusions (GP circuit, pit lane,
## paddock, sealed future portals), pool capacity, gap spacing, junction reservations,
## stuck recovery, unloaded-chunk safety, race isolation, Garage/pause suspension,
## teardown hygiene, and zero interference with competitive racing AI.
extends RefCounted

const TrafficConfig := preload("res://game/traffic/traffic_config.gd")
const TrafficLaneGraph := preload("res://game/traffic/traffic_lane_graph.gd")
const TrafficVehicle := preload("res://game/traffic/traffic_vehicle.gd")
const TrafficManager := preload("res://game/traffic/traffic_manager.gd")
const StreetCityWorldScene := preload("res://game/world/street_city.tscn")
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

	_test_lane_graph_and_lht()
	_test_exclusions()
	await _test_traffic_manager_standalone(root)
	await _test_world_integration_and_race_isolation(root)

	return {
		"suite": "TrafficH5",
		"passed": _passed,
		"failed": _failed,
		"errors": _errors,
	}


func _test_lane_graph_and_lht() -> void:
	var g: TrafficLaneGraph = TrafficLaneGraph.build_default_nayagarh_graph()
	var errs: Array[String] = g.validate()
	_assert(errs.is_empty(), "Lane graph validate() must return 0 errors: %s" % str(errs))
	_assert(g.nodes.size() >= 100, "Expected >=100 lane nodes, got %d" % g.nodes.size())
	_assert(g.edge_ids.size() >= 120, "Expected >=120 lane edges, got %d" % g.edge_ids.size())

	# Indian LHT polarity unit checks
	_assert(TrafficLaneGraph.lht_left_normal(Vector2(0.0, 1.0)).is_equal_approx(Vector2(1.0, 0.0)), "LHT South (+Z) offset must be East (+X)")
	_assert(TrafficLaneGraph.lht_left_normal(Vector2(0.0, -1.0)).is_equal_approx(Vector2(-1.0, 0.0)), "LHT North (-Z) offset must be West (-X)")
	_assert(TrafficLaneGraph.lht_left_normal(Vector2(1.0, 0.0)).is_equal_approx(Vector2(0.0, -1.0)), "LHT East (+X) offset must be North (-Z)")
	_assert(TrafficLaneGraph.lht_left_normal(Vector2(-1.0, 0.0)).is_equal_approx(Vector2(0.0, 1.0)), "LHT West (-X) offset must be South (+Z)")

	# Verify actual Vikas Marg & NH-48 carriageway polarity + zero dead ends + valid lane widths
	var found_vikas_nb := false
	var found_vikas_sb := false
	var found_hw_nb := false
	var found_hw_sb := false
	var all_widths_valid := true
	var all_have_next := true
	var dt_to_hw := false
	var hw_to_dt := false

	for eid in g.edge_ids:
		var e: Dictionary = g.get_edge(eid)
		var pa: Vector2 = e["a"] as Vector2
		var pb: Vector2 = e["b"] as Vector2
		var dir: Vector2 = e["dir"] as Vector2
		var lw := float(e["lane_width"])
		if lw < 3.5 or lw > 6.0:
			all_widths_valid = false
		if g.get_next_edge_choices(eid).is_empty():
			all_have_next = false
		# Vikas Marg NB (-4.5) must go North (-Z)
		if is_equal_approx(pa.x, -4.5) and is_equal_approx(pb.x, -4.5) and pa.y < 130.0:
			_assert(dir.y < -0.9, "Vikas Marg West (-4.5) must be northbound (-Z), got dir=%s" % str(dir))
			found_vikas_nb = true
		# Vikas Marg SB (+4.5) must go South (+Z)
		if is_equal_approx(pa.x, 4.5) and is_equal_approx(pb.x, 4.5) and pa.y < 130.0:
			_assert(dir.y > 0.9, "Vikas Marg East (+4.5) must be southbound (+Z), got dir=%s" % str(dir))
			found_vikas_sb = true
		# NH-48 NB (-5.75) must go North (-Z)
		if is_equal_approx(pa.x, -5.75) and is_equal_approx(pb.x, -5.75) and pa.y >= 160.0 and pa.y <= 379.0:
			_assert(dir.y < -0.9, "NH-48 West (-5.75) must be northbound (-Z), got dir=%s" % str(dir))
			found_hw_nb = true
		# NH-48 SB (+5.75) must go South (+Z)
		if is_equal_approx(pa.x, 5.75) and is_equal_approx(pb.x, 5.75) and pa.y >= 160.0 and pa.y <= 379.0:
			_assert(dir.y > 0.9, "NH-48 East (+5.75) must be southbound (+Z), got dir=%s" % str(dir))
			found_hw_sb = true
		# Downtown <-> NH-48 connectivity
		if pa.y < 140.0 and pb.y >= 155.0:
			dt_to_hw = true
		if pa.y >= 155.0 and pb.y < 140.0:
			hw_to_dt = true

	_assert(all_widths_valid, "All traffic lane widths must be in [3.5, 6.0] m")
	_assert(all_have_next, "Every lane edge must have >=1 outgoing edge (zero dead ends)")
	_assert(found_vikas_nb and found_vikas_sb, "Both Vikas Marg NB and SB LHT edges must exist")
	_assert(found_hw_nb and found_hw_sb, "Both NH-48 NB and SB LHT edges must exist")
	_assert(dt_to_hw and hw_to_dt, "Downtown <-> NH-48 must be bidirectionally connected")


func _test_exclusions() -> void:
	var g: TrafficLaneGraph = TrafficLaneGraph.build_default_nayagarh_graph()
	var circuit_hits := 0
	var desert_hits := 0
	var coastal_hits := 0
	for nid in g.nodes:
		var p: Vector2 = g.nodes[nid]["pos"] as Vector2
		if p.x >= TrafficConfig.EXCLUDED_MIN_X:
			circuit_hits += 1
		if p.y > 350.0 and p.x < TrafficConfig.EXCLUDED_DESERT_MAX_X:
			desert_hits += 1
		if p.y >= TrafficConfig.EXCLUDED_COASTAL_MIN_Z:
			coastal_hits += 1
	_assert(circuit_hits == 0, "Zero lane nodes may enter GP circuit/pit/paddock (X >= %.1f), got %d" % [TrafficConfig.EXCLUDED_MIN_X, circuit_hits])
	_assert(desert_hits == 0, "Zero lane nodes may enter sealed West Desert stub, got %d" % desert_hits)
	_assert(coastal_hits == 0, "Zero lane nodes may enter sealed South Coastal stub, got %d" % coastal_hits)


func _test_traffic_manager_standalone(root: Window) -> void:
	var tm := TrafficManager.new()
	tm.name = "TestTrafficManager"
	var dummy_focus := Node3D.new()
	dummy_focus.position = Vector3(-4.5, 0.0, 0.0)
	root.add_child(dummy_focus)
	root.add_child(tm)
	await root.get_tree().process_frame

	_assert(tm.target_active_count == 10, "Default active traffic count must be 10, got %d" % tm.target_active_count)
	_assert(tm.get_pool_capacity() == 16, "Pool capacity must be 16, got %d" % tm.get_pool_capacity())
	_assert(tm.get_active_count() == 0, "Traffic starts pooled/inactive before ticking")

	# Verify pool members are lightweight TrafficVehicle nodes with ONLY traffic_vehicle group
	var sample_tv := tm._pool[0] as TrafficVehicle
	_assert(sample_tv != null, "Pool must hold TrafficVehicle instances")
	_assert(sample_tv.is_in_group("traffic_vehicle"), "TrafficVehicle must be in 'traffic_vehicle' group")
	_assert(not sample_tv.is_in_group("vehicle"), "TrafficVehicle must NOT be in player/race 'vehicle' group")

	# Fake streamer where NO chunks are loaded -> must spawn 0 vehicles
	var mock_streamer := Node.new()
	var unloaded_script := GDScript.new()
	unloaded_script.source_code = "extends Node\nvar _loaded_chunks: Dictionary = {}\n"
	unloaded_script.reload()
	mock_streamer.set_script(unloaded_script)
	root.add_child(mock_streamer)

	tm.setup(mock_streamer, null, null, dummy_focus, null)
	for _i in range(20):
		tm._physics_process(0.1)
	_assert(tm.get_active_count() == 0, "Traffic must NOT spawn when no chunks are loaded")

	# Remove mock streamer -> traffic spawns gradually up to 10 (never > 16)
	tm.setup(null, null, null, dummy_focus, null)
	for _i in range(180):
		tm._physics_process(0.1)
	var active_n := tm.get_active_count()
	_assert(active_n >= 1 and active_n <= TrafficConfig.DEFAULT_ACTIVE_COUNT, "Gradual spawn expected 1..10 active cars, got %d" % active_n)

	# No duplicate active instance IDs
	var seen_ids := {}
	var dupes := 0
	for tv in tm.get_active_vehicles():
		var id := tv.get_instance_id()
		if seen_ids.has(id):
			dupes += 1
		seen_ids[id] = true
	_assert(dupes == 0, "Active vehicles must never be duplicated in pool")

	# Test spacing & braking behind a lead vehicle on a straight Vikas Marg edge
	tm.clear_all_active()
	var test_eid := -1
	for eid in tm.lane_graph.edge_ids:
		var e: Dictionary = tm.lane_graph.get_edge(eid)
		if is_equal_approx((e["a"] as Vector2).x, 4.5) and is_equal_approx((e["b"] as Vector2).x, 4.5) and float(e["length"]) >= 45.0:
			test_eid = eid
			break
	_assert(test_eid != -1, "Expected a straight Vikas Marg SB edge >= 45m for spacing test")
	if test_eid != -1:
		var tv_lead := tm._pool[0]
		var tv_follow := tm._pool[1]
		var e_test: Dictionary = tm.lane_graph.get_edge(test_eid)
		var lead_pos := tm.lane_graph.sample_edge_position(test_eid, 36.0 / float(e_test["length"]))
		var fol_pos := tm.lane_graph.sample_edge_position(test_eid, 12.0 / float(e_test["length"]))
		var yaw := atan2(-(e_test["dir"] as Vector2).x, -(e_test["dir"] as Vector2).y)
		tv_lead.activate(test_eid, 36.0, lead_pos, yaw, 0.0, 0)
		tv_follow.activate(test_eid, 12.0, fol_pos, yaw, 12.0, 1)
		for _i in range(80):
			tm._update_vehicle(tv_follow, dummy_focus.global_position, Vector2(999.0, 999.0), 0.05)
		var gap := tv_lead.global_position.distance_to(tv_follow.global_position) - TrafficConfig.VEHICLE_LENGTH_M
		_assert(gap >= TrafficConfig.MIN_FOLLOW_GAP_M - 0.5, "Following vehicle must respect min gap (~6m), got %.2f m" % gap)
		_assert(tv_follow.speed_mps < 2.0, "Following vehicle must brake smoothly behind stopped leader, speed=%.2f" % tv_follow.speed_mps)

		# Junction reservation conflict prevention & timeout expiration
		_assert(tm._request_junction_lock(tv_lead, "dt_test_jk") == true, "First vehicle acquires junction lock")
		_assert(tm._request_junction_lock(tv_follow, "dt_test_jk") == false, "Second vehicle must be blocked by active junction lock")
		tm._sim_time += TrafficConfig.JUNCTION_RESERVE_TIMEOUT_SEC + 0.5
		tm._expire_stale_junction_locks()
		_assert(tm._request_junction_lock(tv_follow, "dt_test_jk") == true, "Expired junction lock must be acquirable")
		tm._release_junction_lock(tv_follow)

		# Stuck recovery recycle at STUCK_RECYCLE_TIMEOUT_SEC (blocked by player vehicle parked ahead)
		var blocker_2d := Vector2(tv_lead.global_position.x, tv_lead.global_position.z + 6.5)
		tv_lead.speed_mps = 0.0
		tv_lead.stuck_timer = 0.0
		for _i in range(190):
			if not tv_lead.is_active:
				break
			tm._update_vehicle(tv_lead, dummy_focus.global_position, blocker_2d, 0.05)
		_assert(not tv_lead.is_active, "Stuck vehicle must deactivate/recycle after timeout")

	# Teardown hygiene
	mock_streamer.queue_free()
	tm.queue_free()
	dummy_focus.queue_free()
	await root.get_tree().process_frame
	_assert(not is_instance_valid(tm), "TrafficManager must clean up cleanly on queue_free")


func _test_world_integration_and_race_isolation(root: Window) -> void:
	var world := StreetCityWorldScene.instantiate()
	root.add_child(world)
	for _i in range(6):
		await root.get_tree().process_frame

	var tm := world.get("traffic_manager") as TrafficManager
	_assert(tm != null and is_instance_valid(tm), "StreetCityWorld must mount TrafficManager")
	if tm == null:
		world.queue_free()
		await root.get_tree().process_frame
		return

	var rm := world.get("race_manager") as RaceManager
	_assert(rm != null, "StreetCityWorld must have RaceManager")

	# Spawn some traffic in IDLE free roam
	for _i in range(120):
		tm._physics_process(0.1)
	_assert(tm.get_active_count() > 0, "Free roam should spawn active civilian traffic")

	# Race isolation: COUNTDOWN(1), RACING(2), PAUSED(3), COMPLETED(4) MUST clear all traffic
	for rstate in [RaceManager.RaceState.COUNTDOWN, RaceManager.RaceState.RACING, RaceManager.RaceState.PAUSED, RaceManager.RaceState.COMPLETED]:
		tm._on_race_state_changed(rstate)
		_assert(tm.get_active_count() == 0, "Race state %d must clear all civilian traffic" % rstate)
		tm._physics_process(0.5)
		_assert(tm.get_active_count() == 0, "Race state %d must keep traffic cleared during ticking" % rstate)

	# Return to IDLE restores traffic gradually
	tm._on_race_state_changed(RaceManager.RaceState.IDLE)
	for _i in range(100):
		tm._physics_process(0.1)
	_assert(tm.get_active_count() > 0, "Returning to IDLE must restore civilian traffic gradually")

	# UI suspension (Garage / Pause) pauses updates without crashing
	tm.set_ui_suspended(true)
	var before_ui_cnt := tm.get_active_count()
	tm.clear_all_active()
	tm._physics_process(0.5)
	_assert(tm.get_active_count() == 0, "UI suspension must halt traffic spawning (prev=%d)" % before_ui_cnt)
	tm.set_ui_suspended(false)

	# Competitive AI vehicles must never be in 'traffic_vehicle' group
	var ai_clean := true
	for rv_entry: Dictionary in world.get("_rivals"):
		var rv := rv_entry.get("vehicle") as Node
		if rv and is_instance_valid(rv) and rv.is_in_group("traffic_vehicle"):
			ai_clean = false
	_assert(ai_clean, "Competitive racing AI must remain strictly separate from traffic_vehicle group")

	world.queue_free()
	await root.get_tree().process_frame
