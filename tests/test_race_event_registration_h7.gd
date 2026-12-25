## H7.0 Race Event Registration regression test suite.
## Covers registry-driven triggers, proximity prompt, E opening panel without teleporting/
## spawning AI/starting countdown, CANCEL & ESC restoration, vehicle exit preservation,
## START RACE launching grid + AI + countdown + traffic clearing, and IDLE gate safety.
extends RefCounted

const StreetCityWorldScene := preload("res://game/world/street_city.tscn")
const RaceEventPanel := preload("res://game/ui/race_event_panel.gd")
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

	await _test_registry_and_panel_lifecycle(root)
	await _test_input_priority_and_start_race(root)
	await _test_context_aware_checkpoint_visibility(root)

	return {
		"suite": "RaceEventRegH7",
		"passed": _passed,
		"failed": _failed,
		"errors": _errors,
	}


func _test_registry_and_panel_lifecycle(root: Window) -> void:
	var world := StreetCityWorldScene.instantiate()
	root.add_child(world)
	for _i in range(6):
		await root.get_tree().process_frame

	var reg: Variant = world.get_event_registry()
	var rm := world.get("race_manager") as RaceManager
	var veh := world.get("vehicle") as StreetVehicle
	var tm: Node = world.get("traffic_manager")
	_assert(reg != null and reg.get_event("street_downtown") != null, "Registry must expose street_downtown")
	_assert(reg != null and reg.get_event("gp_international") != null, "Registry must expose gp_international")
	_assert(world.get_node_or_null("EventTrigger_street_downtown") != null, "Registry must spawn street_downtown trigger")
	_assert(world.get_node_or_null("CircuitPaddockTrigger") != null, "Registry must spawn gp_international trigger (CircuitPaddockTrigger)")
	_assert(not rm.auto_start_on_gate_idle, "StreetCityWorld must disable IDLE auto-start on finish gate drive-through")

	# Spawn some traffic to verify registration does NOT clear it
	if tm:
		for _i in range(80):
			tm._physics_process(0.1)
	var pre_traffic_cnt: int = int(tm.call("get_active_count")) if tm else 0
	var pre_pos := veh.global_position
	var pre_rivals := int(world.get_rival_count())

	# 1. IDLE drive-through finish gate must NOT start race
	rm._handle_finish_gate_crossed(rm._racers[0])
	_assert(rm.state == RaceManager.RaceState.IDLE, "IDLE finish gate drive-through must NOT start race in Free Roam")

	# 2. Opening event panel MUST NOT teleport player, change AI count, clear traffic, or start countdown
	_assert(bool(world.open_race_event_panel("gp_international")), "open_race_event_panel(gp_international) must succeed")
	await root.get_tree().process_frame
	_assert(bool(world.is_event_panel_open()), "is_event_panel_open() must be true")
	_assert(root.get_tree().paused, "SceneTree must pause while event panel is open")
	_assert(veh.global_position.is_equal_approx(pre_pos), "Opening event panel must NOT teleport player")
	_assert(int(world.get_rival_count()) == pre_rivals, "Opening event panel must NOT prematurely spawn AI")
	_assert(rm.state == RaceManager.RaceState.IDLE, "Opening event panel must NOT start race countdown")
	if tm:
		_assert(int(tm.call("get_active_count")) == pre_traffic_cnt, "Opening event panel must NOT clear civilian traffic")

	# Verify panel metadata matches RaceEventDefinition
	var panel := world.get("_event_panel") as RaceEventPanel
	_assert(panel != null and panel.get_event_id() == "gp_international", "Event panel must hold gp_international id")

	# 3. Cancel restores Free Roam, unpauses, and blocks immediate reopen cooldown
	world.close_race_event_panel()
	await root.get_tree().process_frame
	_assert(not bool(world.is_event_panel_open()), "close_race_event_panel() must close panel")
	_assert(not root.get_tree().paused, "Closing event panel must unpause SceneTree")
	_assert(not bool(world.open_race_event_panel("gp_international")), "Reopen cooldown must block accidental immediate reopen")

	world.queue_free()
	await root.get_tree().process_frame


func _test_input_priority_and_start_race(root: Window) -> void:
	var world := StreetCityWorldScene.instantiate()
	root.add_child(world)
	for _i in range(6):
		await root.get_tree().process_frame

	var veh := world.get("vehicle") as StreetVehicle
	var player := world.get("player") as CharacterBody3D
	var rm := world.get("race_manager") as RaceManager
	var tm: Node = world.get("traffic_manager")

	# Move player into car at street_downtown entry_pos
	veh.enter_vehicle(player)
	veh.global_position = Vector3(-4.5, 0.02, 24.0)
	veh._forward_speed = 0.0
	world._process(0.016)
	_assert(String(world.get("_nearby_event_id")) == "street_downtown", "Proximity inside street_downtown must set _nearby_event_id")

	# Press E inside event zone -> opens panel & keeps player IN vehicle
	var ev_e := InputEventAction.new()
	ev_e.action = "interact"
	ev_e.pressed = true
	world._input(ev_e)
	await root.get_tree().process_frame
	_assert(bool(world.is_event_panel_open()), "Pressing E inside event zone must open event panel")
	_assert(veh.is_occupied, "Pressing E inside eligible event zone must NOT exit vehicle")

	# Press ESC -> cancels safely
	var panel := world.get("_event_panel") as RaceEventPanel
	var ev_esc := InputEventAction.new()
	ev_esc.action = "ui_cancel"
	ev_esc.pressed = true
	if panel:
		panel._input(ev_esc)
	await root.get_tree().process_frame
	_assert(not bool(world.is_event_panel_open()), "Pressing ESC must close event panel")
	_assert(not root.get_tree().paused, "ESC cancel must unpause SceneTree")

	# START RACE initializes event, spawns correct AI count, places grid, starts countdown, clears traffic
	world.set("_event_panel_cooldown_until_ms", 0)
	_assert(bool(world.open_race_event_panel("street_downtown")), "Reopening street_downtown panel must succeed")
	await root.get_tree().process_frame
	world._on_race_event_start_requested("street_downtown")
	await root.get_tree().process_frame
	_assert(not bool(world.is_event_panel_open()), "START RACE must close event panel")
	_assert(rm.state == RaceManager.RaceState.COUNTDOWN, "START RACE must start countdown (3, 2, 1, GO!)")
	_assert(int(world.get_rival_count()) == 1, "street_downtown spawns 1 AI capped by its 2 grid slots (got %d)" % int(world.get_rival_count()))
	if tm:
		_assert(int(tm.call("get_active_count")) == 0, "START RACE must clear civilian traffic")

	# Verify gp_international START RACE spawns all 7 AI opponents (8 total cars)
	rm.abort_to_free_roam()
	world.set("_event_panel_cooldown_until_ms", 0)
	_assert(bool(world.open_race_event_panel("gp_international")), "Opening gp_international panel must succeed")
	await root.get_tree().process_frame
	world._on_race_event_start_requested("gp_international")
	await root.get_tree().process_frame
	_assert(rm.state == RaceManager.RaceState.COUNTDOWN, "GP START RACE must start countdown")
	_assert(int(world.get_rival_count()) == 7, "gp_international must spawn 7 AI opponents (8 cars total), got %d" % int(world.get_rival_count()))

	# Outside event zone, _nearby_event_id clears so E exits vehicle normally
	rm.abort_to_free_roam()
	veh.global_position = Vector3(-40.0, 0.02, -40.0)
	world._process(0.016)
	_assert(String(world.get("_nearby_event_id")).is_empty(), "Moving away from event zone must clear _nearby_event_id")

	world.queue_free()
	await root.get_tree().process_frame


func _test_context_aware_checkpoint_visibility(root: Window) -> void:
	var world := StreetCityWorldScene.instantiate()
	root.add_child(world)
	for _i in range(6):
		await root.get_tree().process_frame

	var rm := world.get("race_manager") as RaceManager
	var start_gate: RaceCheckpoint = rm.get("_start_gate") as RaceCheckpoint
	var gates: Array = rm.get("_checkpoints")

	_assert(start_gate != null and start_gate._visual_root != null, "StartFinishGate must have _visual_root")
	_assert(start_gate._col_shape != null and start_gate._col_shape.get_parent() == start_gate, "StartFinishGate CollisionShape3D must stay outside _visual_root")
	_assert(gates.size() >= 3, "World must have at least 3 intermediate checkpoints for H7.2 visibility check")

	# 1. FREE ROAM / IDLE: intermediate checkpoints hidden, StartFinishGate visible, collision active
	_assert(rm.state == RaceManager.RaceState.IDLE, "Initial race state must be IDLE")
	_assert(start_gate._visual_root.visible, "StartFinishGate must remain visible in IDLE Free Roam")
	_assert(start_gate.monitoring and not start_gate._col_shape.disabled, "StartFinishGate collision must remain active in IDLE")
	for g in gates:
		var cp := g as RaceCheckpoint
		_assert(cp._visual_root != null and not cp._visual_root.visible, "Intermediate %s must be hidden in IDLE Free Roam" % cp.name)
		_assert(cp._col_shape != null and cp._col_shape.get_parent() == cp and not cp._col_shape.disabled, "Intermediate %s CollisionShape3D must stay active outside _visual_root" % cp.name)
		_assert(cp.monitoring, "Intermediate %s Area3D monitoring must stay enabled in IDLE" % cp.name)

	# 2. ACTIVE RACE (COUNTDOWN): CP0 = NEXT_TARGET (full arch), CP1 = UPCOMING_SECONDARY (no arch), others INACTIVE (hidden)
	world.set("_event_panel_cooldown_until_ms", 0)
	_assert(bool(world.open_race_event_panel("street_downtown")), "Opening street_downtown for H7.2 check must succeed")
	await root.get_tree().process_frame
	world._on_race_event_start_requested("street_downtown")
	await root.get_tree().process_frame
	gates = rm.get("_checkpoints")
	start_gate = rm.get("_start_gate") as RaceCheckpoint
	_assert(start_gate._visual_root.visible, "StartFinishGate must remain visible during COUNTDOWN/RACING")

	var cp0 := gates[0] as RaceCheckpoint
	_assert(cp0.get_visual_state() == RaceCheckpoint.VisualState.NEXT_TARGET, "CP1 must be NEXT_TARGET at race start")
	_assert(cp0._visual_root.visible and cp0._top_bar.visible and cp0._top_led.visible and cp0._center_pod.visible and cp0._label_3d.visible, "NEXT_TARGET checkpoint must show full visual including overhead arch")

	var cp1 := gates[1] as RaceCheckpoint
	_assert(cp1.get_visual_state() == RaceCheckpoint.VisualState.UPCOMING_SECONDARY, "CP2 must be UPCOMING_SECONDARY at race start")
	_assert(cp1._visual_root.visible, "UPCOMING_SECONDARY roadside indicator must be visible")
	_assert(not cp1._top_bar.visible and not cp1._top_led.visible and not cp1._center_pod.visible and not cp1._label_3d.visible, "UPCOMING_SECONDARY intermediate checkpoint must hide overhead beam/LED/pod/label")

	for i in range(2, gates.size()):
		var cpi := gates[i] as RaceCheckpoint
		_assert(cpi.get_visual_state() == RaceCheckpoint.VisualState.INACTIVE, "Distant %s must be INACTIVE" % cpi.name)
		_assert(not cpi._visual_root.visible, "INACTIVE %s must be completely hidden" % cpi.name)
		_assert(cpi.monitoring and not cpi._col_shape.disabled, "Hidden %s collision/monitoring must remain active" % cpi.name)

	# 3. COMPLETED: intermediate checkpoints hidden again, StartFinishGate stays visible
	rm.state = RaceManager.RaceState.RACING
	rm._racers[0]["current_lap"] = rm.race_definition.total_laps
	rm._racers[0]["next_checkpoint_idx"] = gates.size()
	rm._handle_finish_gate_crossed(rm._racers[0])
	await root.get_tree().process_frame
	_assert(rm.state == RaceManager.RaceState.COMPLETED, "Crossing finish on final lap must transition to COMPLETED")
	_assert(start_gate._visual_root.visible, "StartFinishGate must remain visible when COMPLETED")
	for g in gates:
		var cp := g as RaceCheckpoint
		_assert(not cp._visual_root.visible, "Intermediate %s must be hidden when COMPLETED" % cp.name)

	# 4. H7.2.1: abort_to_free_roam() immediately resets all 5 gantry countdown pods to dim (-1)
	world.set("_event_panel_cooldown_until_ms", 0)
	world._on_race_event_start_requested("gp_international")
	await root.get_tree().process_frame
	start_gate = rm.get("_start_gate") as RaceCheckpoint
	_assert(start_gate != null, "GP StartFinishGate must exist after launch")
	start_gate.set_countdown_lights(2, "2")
	_assert(start_gate.get_countdown_light_state() == 2, "Countdown lights must reflect active countdown before abort")
	rm.abort_to_free_roam()
	await root.get_tree().process_frame
	_assert(rm.state == RaceManager.RaceState.IDLE, "abort_to_free_roam() must transition state to IDLE")
	_assert(start_gate.get_countdown_light_state() == -1, "abort_to_free_roam() must reset countdown light state to -1 (dim)")
	var dim_mat := MotorsportVisualKit.mat_led_dim
	_assert(start_gate._countdown_pods_front.size() == 5 and start_gate._countdown_pods_back.size() == 5, "Gantry must have 5 front and 5 back countdown pods")
	for i in range(start_gate._countdown_pods_front.size()):
		_assert(start_gate._countdown_pods_front[i].material_override == dim_mat, "Front pod %d must be dim after abort" % i)
		_assert(start_gate._countdown_pods_back[i].material_override == dim_mat, "Back pod %d must be dim after abort" % i)

	world.queue_free()
	await root.get_tree().process_frame
