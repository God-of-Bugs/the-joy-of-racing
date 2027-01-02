## Stage 1 Clean Street City World Coordinator.
## Reuses NexusCityStreamer and StreetLightingController with ZERO detective/narrative dependencies.
class_name StreetCityWorld
extends Node3D

const StreetSettings := preload("res://game/core/street_settings.gd")
const StreetInput := preload("res://game/core/street_input.gd")
const PlayerProfileScript := preload("res://game/core/player_profile.gd")
const LaunchContextScript := preload("res://game/core/launch_context.gd")
const VehicleCatalogScript := preload("res://game/vehicles/vehicle_catalog.gd")
const VehicleSpawnerScript := preload("res://game/vehicles/vehicle_spawner.gd")
const StreetCityLayout := preload("res://game/world/street_city_layout.gd")
const WorldRegionRegistry := preload("res://game/world/regions/world_region_registry.gd")
const WorldRegionDefinition := preload("res://game/world/regions/world_region_definition.gd")
const DistrictBeacon := preload("res://game/world/district_beacon.gd")
const ShowroomEntrance := preload("res://game/world/showroom_entrance.gd")
const GARAGE_SCENE := preload("res://game/ui/garage_screen.tscn")
const SURYA_MOTORS_ENTRANCE_POS := ShowroomEntrance.DEFAULT_WORLD_POS
const SURYA_MOTORS_DELIVERY_POS := Vector3(6.6, 0.02, -85.0)
const GARAGE_REOPEN_COOLDOWN_MS := 400
const RaceDefinition := preload("res://game/race/race_definition.gd")
const RaceEventDefinition := preload("res://game/race/race_event_definition.gd")
const RaceEventRegistry := preload("res://game/race/race_event_registry.gd")
const AIDriverProfile := preload("res://game/race/ai_driver_profile.gd")
const StreetInteractableScript := preload("res://game/core/street_interactable.gd")
const RaceManager := preload("res://game/race/race_manager.gd")
const RaceAIController := preload("res://game/race/race_ai_controller.gd")
const RaceRouteGuidanceVisuals := preload("res://game/race/race_route_guidance_visuals.gd")
const RaceHUD := preload("res://game/ui/race_hud.gd")
const WorldMapDatabase := preload("res://game/world/map/world_map_database.gd")
const MinimapHUD := preload("res://game/ui/minimap_hud.gd")
const WorldMapOverlay := preload("res://game/ui/world_map_overlay.gd")
const TrafficManagerScript := preload("res://game/traffic/traffic_manager.gd")
const SkillScoreManagerScript := preload("res://game/skills/skill_score_manager.gd")
const SkillHUDScript := preload("res://game/ui/skill_hud.gd")
const RaceEventPanelScript := preload("res://game/ui/race_event_panel.gd")
const MotorsportVisualKit := preload("res://game/world/motorsport_visual_kit.gd")
const VEHICLE_SCENE := preload("res://game/vehicles/street_vehicle.tscn")

signal return_to_menu_requested
signal garage_overlay_toggled(is_open: bool)
signal active_region_changed(old_region_id: String, new_region_id: String)

@onready var streamer: Node3D = $NexusCityStreamer
@onready var lighting: Node = $StreetLightingController
@onready var player: CharacterBody3D = $StreetPlayer
var vehicle: StreetVehicle = null
@onready var beacons_root: Node3D = $DistrictBeacons
@onready var race_manager: RaceManager = get_node_or_null("RaceManager") as RaceManager
@onready var city_hud: CanvasLayer = $UI/SharedCityHUD
@onready var race_hud: RaceHUD = get_node_or_null("UI/RaceHUD") as RaceHUD
@onready var minimap_hud: MinimapHUD = get_node_or_null("UI/MinimapHUD") as MinimapHUD
@onready var world_map: WorldMapOverlay = get_node_or_null("UI/WorldMapOverlay") as WorldMapOverlay
@onready var pause_menu: CanvasLayer = $UI/StreetPauseMenu

var _initial_district: String = "hub"
var _launch_context: LaunchContextScript = null
var _last_launch_resolution: Dictionary = {}
var _last_persisted_session_key: String = ""
var _active_beacon_idx: int = 1 # Start compass guiding toward Downtown Race Grid
var _last_zone_name: String = ""
var _rival_vehicle: StreetVehicle = null
var _rival_ai: RaceAIController = null
var _rivals: Array[Dictionary] = []
var _pending_ai_difficulty: int = 1
var _clearing_ai_field: bool = false
var _event_registry: RaceEventRegistry = null
var _active_event_id: String = RaceEventRegistry.DEFAULT_EVENT_ID
var _paddock_trigger: StreetInteractable = null
var _paddock_prompt_shown: bool = false
var _event_triggers: Dictionary = {} # String event_id -> StreetInteractable
var _event_panel: RaceEventPanelScript = null
var _event_panel_open: bool = false
var _event_panel_cooldown_until_ms: int = 0
var _nearby_event_id: String = ""
var _event_suspended_layers: Array[CanvasLayer] = []
var _event_prev_pause_pm: Node.ProcessMode = Node.PROCESS_MODE_ALWAYS
var _event_prev_map_pm: Node.ProcessMode = Node.PROCESS_MODE_ALWAYS
const PADDOCK_EVENT_POS := Vector3(132.0, 0.0, 384.0)
const PADDOCK_DRIVE_PROMPT_RADIUS := 16.0
const PADDOCK_MAX_LAUNCH_SPEED := 6.0
const EVENT_REOPEN_COOLDOWN_MS := 400
var _route_guidance_visuals: RaceRouteGuidanceVisuals = null
var _map_db: WorldMapDatabase = null
var _region_registry: WorldRegionRegistry = null
var _active_region_id: String = ""
var _last_vel_source: Node3D = null
var _wp_active: bool = false
var _wp_name: String = ""
var _wp_pos: Vector3 = Vector3.ZERO
var _wp_points: PackedVector2Array = PackedVector2Array()
var _wp_route_dist: float = 0.0
var _wp_last_calc_pos: Vector2 = Vector2(99999.0, 99999.0)
var _showroom_entrance: ShowroomEntrance = null
var _garage_overlay_layer: CanvasLayer = null
var _garage_screen: GarageScreen = null
var _garage_open: bool = false
var _garage_prev_vehicle_id: String = ""
var _garage_prev_paint: Color = Color(-1.0, -1.0, -1.0, 1.0)
var _garage_suspended_layers: Array[CanvasLayer] = []
var _garage_prev_pause_process_mode: Node.ProcessMode = Node.PROCESS_MODE_ALWAYS
var _garage_prev_map_process_mode: Node.ProcessMode = Node.PROCESS_MODE_ALWAYS
var _garage_reopen_cooldown_until_ms: int = 0
var traffic_manager: TrafficManagerScript = null
var skill_manager: SkillScoreManagerScript = null
var skill_hud: SkillHUDScript = null


func set_initial_district(district_id: String) -> void:
	if StreetCityLayout.DISTRICTS.has(district_id):
		_initial_district = district_id


func set_launch_context(ctx: LaunchContextScript) -> void:
	_launch_context = ctx


func get_launch_context() -> LaunchContextScript:
	return _launch_context


func get_last_launch_resolution() -> Dictionary:
	return _last_launch_resolution


func _ready() -> void:
	add_to_group("street_city_world")
	StreetInput.claim_virtual_lifecycle_owner(get_instance_id())
	_region_registry = WorldRegionRegistry.create_default_registry()
	if streamer and streamer.has_method("set_region_registry"):
		streamer.set_region_registry(_region_registry)
	StreetSettings.load_and_apply()
	if lighting and lighting.has_method("apply_preset"):
		if lighting.has_signal("lighting_preset_changed") and not lighting.lighting_preset_changed.is_connected(_on_lighting_preset_changed):
			lighting.lighting_preset_changed.connect(_on_lighting_preset_changed)
		lighting.apply_preset(clampi(StreetSettings.lighting_preset, 0, 2))
		_update_lighting_hud()

	PlayerProfileScript.ensure_loaded()
	_spawn_player_vehicle_from_profile()

	_spawn_district_beacons()
	_spawn_showroom_entrance()
	_setup_race_system()
	_setup_traffic_system()
	_setup_skill_system()
	_setup_navigation_map()

	if not Input.joy_connection_changed.is_connected(_on_joy_connection_changed):
		Input.joy_connection_changed.connect(_on_joy_connection_changed)

	if pause_menu:
		pause_menu.warp_requested.connect(_on_warp_requested)
		pause_menu.restart_race_requested.connect(_on_restart_race_requested)
		pause_menu.pause_toggled.connect(_on_pause_toggled)
		pause_menu.return_to_menu_requested.connect(_on_return_to_menu_requested)
		pause_menu.quit_requested.connect(func():
			persist_safe_session_on_exit()
			StreetSettings.save_settings()
			if StreetSettings.is_web_platform():
				# W2: Browsers cannot close tabs from Wasm; return safely to Main Menu.
				_on_return_to_menu_requested()
				return
			get_tree().quit(0)
		)

	if _launch_context != null:
		_apply_launch_context_on_boot()
	else:
		warp_to_district(_initial_district, true)
		if city_hud:
			var info: Dictionary = StreetCityLayout.DISTRICTS.get(_initial_district, StreetCityLayout.DISTRICTS["hub"])
			city_hud.show_notice("NAYAGARH // %s" % String(info.get("summary", "")), 4.5)


func _apply_launch_context_on_boot() -> void:
	_last_launch_resolution = _launch_context.resolve(_region_registry, _event_registry)
	var eff_ctx: LaunchContextScript = _last_launch_resolution["context"] as LaunchContextScript
	_launch_context = eff_ctx
	_initial_district = eff_ctx.spawn_id

	warp_to_district(eff_ctx.spawn_id, true)
	if eff_ctx.in_vehicle and vehicle and player and not vehicle.is_occupied:
		vehicle.enter_vehicle(player)

	if eff_ctx.launch_mode == LaunchContextScript.LaunchMode.RACE_EVENT and _event_registry:
		var ev := _event_registry.get_event(eff_ctx.event_id)
		if ev != null and LaunchContextScript.is_race_ready(vehicle, eff_ctx):
			if streamer and streamer.has_method("prewarm_region_sync"):
				streamer.prewarm_region_sync(ev.region_id)
			if streamer and streamer.has_method("force_update_streaming"):
				streamer.force_update_streaming(ev.entry_pos)
			if vehicle and is_instance_valid(vehicle):
				vehicle.reset_motion_and_camera_at(Transform3D(Basis.IDENTITY, ev.entry_pos + Vector3(0.0, 0.05, 0.0)))
			_update_active_region(ev.entry_pos)
			# Preserve H7 Event Details -> START RACE / CANCEL panel; never bypass registration.
			open_race_event_panel.call_deferred(ev.event_id)
			return

	var d_info: Dictionary = _region_registry.get_spawn_info(eff_ctx.spawn_id, eff_ctx.region_id) if _region_registry else {}
	if d_info.is_empty():
		d_info = StreetCityLayout.DISTRICTS.get(eff_ctx.spawn_id, StreetCityLayout.DISTRICTS["hub"])
	persist_safe_free_roam_session(eff_ctx.region_id, eff_ctx.spawn_id, vehicle != null and vehicle.is_occupied)
	if city_hud:
		city_hud.show_notice("NAYAGARH // %s" % String(d_info.get("summary", d_info.get("name", ""))), 4.5)


## Persists a valid Free Roam spawn only when state is safely IDLE and not inside Garage/Event overlays.
## Avoids redundant disk writes when the (region, spawn, in_vehicle) tuple has not changed.
func persist_safe_free_roam_session(region_id: String, spawn_id: String, in_vehicle: bool, force_write: bool = false) -> bool:
	if _garage_open or _event_panel_open:
		return false
	if race_manager != null and race_manager.state != RaceManager.RaceState.IDLE:
		return false
	if _region_registry == null:
		return false
	var reg := _region_registry.get_region(region_id)
	if reg == null or reg.get_spawn(spawn_id) == null:
		return false
	var key := "%s|%s|%d" % [region_id, spawn_id, 1 if in_vehicle else 0]
	if not force_write and key == _last_persisted_session_key:
		return false
	var saved_ok := PlayerProfileScript.save_last_session(region_id, spawn_id, in_vehicle, "")
	if saved_ok:
		_last_persisted_session_key = key
	return saved_ok


func persist_safe_session_on_exit() -> bool:
	if _garage_open or _event_panel_open:
		return false
	if race_manager != null and race_manager.state != RaceManager.RaceState.IDLE:
		return false
	if _region_registry == null:
		return false
	var cur_reg := _region_registry.get_region(_active_region_id)
	if cur_reg == null:
		return false
	var sp_id := _initial_district if cur_reg.get_spawn(_initial_district) != null else cur_reg.default_spawn_id
	if sp_id.is_empty() or cur_reg.get_spawn(sp_id) == null:
		return false
	return persist_safe_free_roam_session(cur_reg.region_id, sp_id, vehicle != null and vehicle.is_occupied, false)


func _spawn_player_vehicle_from_profile() -> bool:
	PlayerProfileScript.ensure_loaded()
	var vdef := PlayerProfileScript.get_selected_definition()
	var paint: Variant = PlayerProfileScript.get_vehicle_paint(vdef.vehicle_id) if vdef else null
	return spawn_player_vehicle(vdef, paint, null, true)


func spawn_player_vehicle(
	definition: VehicleDefinition = null,
	custom_paint: Variant = null,
	spawn_transform: Variant = null,
	allow_fallback: bool = true
) -> bool:
	if race_manager and race_manager.is_race_active():
		push_warning("[StreetCityWorld] Cannot replace player vehicle while race is active.")
		return false
	if vehicle != null and is_instance_valid(vehicle) and vehicle.is_occupied:
		push_warning("[StreetCityWorld] Cannot replace player vehicle while occupied.")
		return false

	var res := VehicleSpawnerScript.spawn_vehicle(definition, custom_paint, false)
	if not bool(res.get("ok", false)) or not (res.get("vehicle") is StreetVehicle):
		var err_msg := String(res.get("error", "Unknown vehicle spawn error."))
		if not allow_fallback:
			push_warning("[StreetCityWorld] Rejected player vehicle replacement (%s); keeping active vehicle." % err_msg)
			return false
		push_warning("[StreetCityWorld] Selected vehicle failed to spawn (%s); falling back to default Sedan." % err_msg)
		var fallback_def := VehicleCatalogScript.get_default_definition()
		if fallback_def != null and fallback_def != definition:
			var fallback_paint := PlayerProfileScript.get_vehicle_paint(fallback_def.vehicle_id)
			res = VehicleSpawnerScript.spawn_vehicle(fallback_def, fallback_paint, false)
		if not bool(res.get("ok", false)) or not (res.get("vehicle") is StreetVehicle):
			if vehicle != null and is_instance_valid(vehicle):
				return false
			var emergency := VEHICLE_SCENE.instantiate() as StreetVehicle
			if not emergency:
				push_error("[StreetCityWorld] Emergency fallback StreetVehicle instantiation failed.")
				return false
			res = {"ok": true, "vehicle": emergency, "error": ""}

	var new_car := res.get("vehicle") as StreetVehicle
	if new_car == null:
		return false

	new_car.ai_controlled = false
	new_car.showcase_mode = false

	var old_car := vehicle if (vehicle != null and is_instance_valid(vehicle)) else (get_node_or_null("StreetVehicle") as StreetVehicle)
	if spawn_transform is Transform3D:
		new_car.global_transform = spawn_transform as Transform3D
	elif old_car != null and is_instance_valid(old_car):
		new_car.global_transform = old_car.global_transform
	else:
		var d_info: Dictionary = StreetCityLayout.DISTRICTS.get(_initial_district, StreetCityLayout.DISTRICTS["hub"])
		new_car.global_transform = Transform3D(Basis.IDENTITY, d_info.get("spawn_car", Vector3(-4.5, 0.02, -114.0)) as Vector3)

	var old_had_parent := false
	var old_parent: Node = null
	if old_car != null and is_instance_valid(old_car):
		old_parent = old_car.get_parent()
		if old_parent == self:
			old_had_parent = true
			remove_child(old_car)

	new_car.name = "StreetVehicle"
	add_child(new_car)
	if new_car.get_parent() != self or not new_car.is_inside_tree():
		push_warning("[StreetCityWorld] Failed to mount replacement StreetVehicle; restoring previous vehicle.")
		if is_instance_valid(new_car):
			if new_car.get_parent() == self:
				remove_child(new_car)
			new_car.queue_free()
		if old_car != null and is_instance_valid(old_car) and old_had_parent and old_car.get_parent() == null:
			old_car.name = "StreetVehicle"
			add_child(old_car)
			vehicle = old_car
		return false

	if old_car != null and is_instance_valid(old_car):
		if old_car.notice_requested.is_connected(_on_vehicle_notice_requested):
			old_car.notice_requested.disconnect(_on_vehicle_notice_requested)
		if old_car.has_signal("collision_impact") and old_car.collision_impact.is_connected(_on_player_vehicle_collision):
			old_car.collision_impact.disconnect(_on_player_vehicle_collision)
		if old_car.has_signal("camera_mode_changed") and old_car.camera_mode_changed.is_connected(_on_vehicle_camera_mode_changed):
			old_car.camera_mode_changed.disconnect(_on_vehicle_camera_mode_changed)
		if old_car.is_in_group("vehicle"):
			old_car.remove_from_group("vehicle")
		old_car.queue_free()

	vehicle = new_car
	if not vehicle.notice_requested.is_connected(_on_vehicle_notice_requested):
		vehicle.notice_requested.connect(_on_vehicle_notice_requested)
	if vehicle.has_signal("collision_impact") and not vehicle.collision_impact.is_connected(_on_player_vehicle_collision):
		vehicle.collision_impact.connect(_on_player_vehicle_collision)
	if vehicle.has_signal("camera_mode_changed") and not vehicle.camera_mode_changed.is_connected(_on_vehicle_camera_mode_changed):
		vehicle.camera_mode_changed.connect(_on_vehicle_camera_mode_changed)
	if lighting and "current_night_factor" in lighting and vehicle.has_method("set_night_factor"):
		vehicle.set_night_factor(float(lighting.get("current_night_factor")))
	if race_manager and not race_manager._racers.is_empty():
		race_manager.update_player_vehicle(vehicle)
	if traffic_manager and is_instance_valid(traffic_manager):
		traffic_manager.update_player_vehicle(vehicle)
	if skill_manager and is_instance_valid(skill_manager):
		skill_manager.update_player_vehicle(vehicle)
	return true


func _setup_traffic_system() -> void:
	if traffic_manager and is_instance_valid(traffic_manager):
		return
	traffic_manager = TrafficManagerScript.new()
	traffic_manager.name = "TrafficManager"
	add_child(traffic_manager)
	traffic_manager.setup(streamer, lighting, race_manager, player, vehicle)


func _setup_skill_system() -> void:
	if skill_manager and is_instance_valid(skill_manager):
		return
	skill_manager = SkillScoreManagerScript.new()
	skill_manager.name = "SkillScoreManager"
	add_child(skill_manager)
	skill_manager.setup(vehicle, traffic_manager, race_manager)
	skill_hud = SkillHUDScript.new()
	skill_hud.name = "SkillHUD"
	var ui_root := get_node_or_null("UI")
	if ui_root:
		ui_root.add_child(skill_hud)
	else:
		add_child(skill_hud)
	skill_hud.bind_manager(skill_manager)


func _on_lighting_preset_changed(_preset: int, night_factor: float) -> void:
	if vehicle and is_instance_valid(vehicle) and vehicle.has_method("set_night_factor"):
		vehicle.set_night_factor(night_factor)
	for rv_entry: Dictionary in _rivals:
		var rv := rv_entry.get("vehicle") as Node
		if rv and is_instance_valid(rv) and rv.has_method("set_night_factor"):
			rv.set_night_factor(night_factor)


func _on_player_vehicle_collision(collider: Object, closing_speed_mps: float, contact_normal: Vector3, is_wall: bool) -> void:
	if traffic_manager and is_instance_valid(traffic_manager):
		traffic_manager.notify_player_collision(collider, closing_speed_mps, contact_normal, is_wall)
	if skill_manager and is_instance_valid(skill_manager):
		skill_manager.notify_collision(collider, closing_speed_mps, contact_normal, is_wall)


func _on_vehicle_notice_requested(msg: String) -> void:
	if city_hud:
		city_hud.show_notice(msg, 2.8)


func _on_vehicle_camera_mode_changed(_mode_idx: int, mode_name: String) -> void:
	if city_hud:
		city_hud.show_notice("CAMERA // %s" % mode_name, 1.8)


func _spawn_showroom_entrance() -> void:
	if _showroom_entrance and is_instance_valid(_showroom_entrance):
		return
	_showroom_entrance = ShowroomEntrance.new()
	_showroom_entrance.position = SURYA_MOTORS_ENTRANCE_POS
	_showroom_entrance.configure()
	_showroom_entrance.garage_requested.connect(_on_showroom_garage_requested)
	add_child(_showroom_entrance)


func get_showroom_entrance() -> ShowroomEntrance:
	return _showroom_entrance


func is_garage_open() -> bool:
	return _garage_open


func _on_showroom_garage_requested(_by: Node) -> void:
	open_showroom_garage()


func open_showroom_garage() -> bool:
	if _garage_open:
		return false
	if Time.get_ticks_msec() < _garage_reopen_cooldown_until_ms:
		return false
	if vehicle != null and is_instance_valid(vehicle) and vehicle.is_occupied:
		return false
	if pause_menu and "is_open" in pause_menu and pause_menu.is_open:
		return false
	if world_map and "is_open" in world_map and world_map.is_open:
		return false
	if race_manager and race_manager.is_race_active():
		if city_hud:
			city_hud.show_notice("Finish or abort the active race before entering the Garage.", 3.0)
		return false
	if race_manager and race_manager.state == RaceManager.RaceState.COMPLETED:
		if race_hud:
			race_hud.hide_results()
		race_manager.abort_to_free_roam()

	PlayerProfileScript.ensure_loaded()
	var cur_def: VehicleDefinition = vehicle.vehicle_definition if (vehicle != null and is_instance_valid(vehicle) and vehicle.vehicle_definition != null) else PlayerProfileScript.get_selected_definition()
	_garage_prev_vehicle_id = cur_def.vehicle_id if cur_def else PlayerProfileScript.selected_vehicle_id
	_garage_prev_paint = vehicle.body_paint_color if (vehicle != null and is_instance_valid(vehicle) and vehicle.body_paint_color.r >= 0.0) else PlayerProfileScript.get_vehicle_paint(_garage_prev_vehicle_id)

	var garage_inst := GARAGE_SCENE.instantiate() as GarageScreen
	if not garage_inst:
		push_warning("[StreetCityWorld] Failed to instantiate GarageScreen overlay.")
		return false

	_suspend_world_for_garage()

	_garage_overlay_layer = CanvasLayer.new()
	_garage_overlay_layer.name = "GarageOverlayLayer"
	_garage_overlay_layer.layer = 50
	_garage_overlay_layer.process_mode = Node.PROCESS_MODE_ALWAYS

	garage_inst.set_back_button_text("RETURN TO CITY [ESC]")
	garage_inst.back_requested.connect(close_showroom_garage)
	_garage_overlay_layer.add_child(garage_inst)

	var ui_root := get_node_or_null("UI")
	if ui_root:
		ui_root.add_child(_garage_overlay_layer)
	else:
		add_child(_garage_overlay_layer)

	_garage_screen = garage_inst
	_garage_open = true
	garage_overlay_toggled.emit(true)
	return true


func close_showroom_garage() -> void:
	if not _garage_open:
		return
	_garage_open = false

	if _garage_overlay_layer and is_instance_valid(_garage_overlay_layer):
		if _garage_overlay_layer.get_parent():
			_garage_overlay_layer.get_parent().remove_child(_garage_overlay_layer)
		_garage_overlay_layer.queue_free()
	_garage_overlay_layer = null
	_garage_screen = null

	_restore_world_from_garage()

	PlayerProfileScript.ensure_loaded()
	var next_def := PlayerProfileScript.get_selected_definition()
	var next_id := next_def.vehicle_id if next_def else PlayerProfileScript.selected_vehicle_id
	var next_paint := PlayerProfileScript.get_vehicle_paint(next_id)
	var changed := (next_id != _garage_prev_vehicle_id) or (not next_paint.is_equal_approx(_garage_prev_paint))

	if changed and next_def != null:
		var delivery_xf := Transform3D(Basis.IDENTITY, SURYA_MOTORS_DELIVERY_POS)
		var has_existing := (vehicle != null and is_instance_valid(vehicle))
		if spawn_player_vehicle(next_def, next_paint, delivery_xf, not has_existing):
			if city_hud:
				city_hud.show_notice("SURYA MOTORS // Delivered %s" % next_def.display_name, 3.2)
		elif city_hud:
			city_hud.show_notice("SURYA MOTORS // Delivery failed — kept current vehicle.", 3.5)

	garage_overlay_toggled.emit(false)


func _suspend_world_for_garage() -> void:
	StreetInput.release_all_virtual_controls()
	_garage_suspended_layers.clear()
	var ui_root := get_node_or_null("UI")
	if ui_root:
		for c in ui_root.get_children():
			if c is CanvasLayer and (c as CanvasLayer).visible:
				(c as CanvasLayer).visible = false
				_garage_suspended_layers.append(c as CanvasLayer)
	if player:
		var p_hud := player.get_node_or_null("CanvasLayer") as CanvasLayer
		if p_hud and p_hud.visible:
			p_hud.visible = false
			_garage_suspended_layers.append(p_hud)
		if player.has_method("set_player_control_enabled"):
			player.set_player_control_enabled(false)

	if pause_menu:
		_garage_prev_pause_process_mode = pause_menu.process_mode
		pause_menu.process_mode = Node.PROCESS_MODE_DISABLED
	if world_map:
		_garage_prev_map_process_mode = world_map.process_mode
		world_map.process_mode = Node.PROCESS_MODE_DISABLED
	if traffic_manager and is_instance_valid(traffic_manager):
		traffic_manager.set_ui_suspended(true)
	if skill_manager and is_instance_valid(skill_manager):
		skill_manager.set_suspended(true)

	if DisplayServer.get_name() != "headless":
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	get_tree().paused = true


func _restore_world_from_garage() -> void:
	get_tree().paused = false
	for layer_node in _garage_suspended_layers:
		if layer_node and is_instance_valid(layer_node):
			layer_node.visible = true
	_garage_suspended_layers.clear()

	if pause_menu and is_instance_valid(pause_menu):
		pause_menu.process_mode = _garage_prev_pause_process_mode
	if world_map and is_instance_valid(world_map):
		world_map.process_mode = _garage_prev_map_process_mode
	if traffic_manager and is_instance_valid(traffic_manager):
		traffic_manager.set_ui_suspended(false)
	if skill_manager and is_instance_valid(skill_manager):
		skill_manager.set_suspended(false)

	if player and is_instance_valid(player):
		if "_last_interact_time" in player:
			player._last_interact_time = Time.get_ticks_msec() / 1000.0
		if player.has_method("set_player_control_enabled"):
			player.set_player_control_enabled(true)
		var p_cam := player.get_node_or_null("CameraPivot/SpringArm3D/Camera3D") as Camera3D
		if p_cam:
			p_cam.make_current()

	if DisplayServer.get_name() != "headless":
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	_garage_reopen_cooldown_until_ms = Time.get_ticks_msec() + GARAGE_REOPEN_COOLDOWN_MS


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_WINDOW_FOCUS_OUT or what == NOTIFICATION_APPLICATION_FOCUS_OUT:
		if StreetSettings.is_web_platform() and DisplayServer.get_name() != "headless":
			handle_focus_lost()


## Releases held virtual/action controls and stops horn on browser focus loss.
## Opens Pause Menu only if no overlay is already active. Never recaptures Pointer Lock.
func handle_focus_lost(force_for_test: bool = false) -> void:
	if not force_for_test and not StreetSettings.is_web_platform():
		return

	StreetInput.release_all_virtual_controls()
	for act_name in ["move_forward", "move_back", "move_left", "move_right", "handbrake", "vehicle_horn", "sprint"]:
		if InputMap.has_action(act_name) and Input.is_action_pressed(act_name):
			Input.action_release(act_name)

	if vehicle != null and is_instance_valid(vehicle) and vehicle.horn_node != null and is_instance_valid(vehicle.horn_node):
		vehicle.horn_node.set_honk_pressed(false)

	var overlay_active: bool = (
		_garage_open
		or _event_panel_open
		or (pause_menu != null and "is_open" in pause_menu and pause_menu.is_open)
		or (world_map != null and "is_open" in world_map and world_map.is_open)
		or (race_hud != null and race_hud.results_overlay != null and race_hud.results_overlay.visible)
	)
	if not overlay_active and is_inside_tree() and pause_menu != null and pause_menu.has_method("open_pause"):
		pause_menu.open_pause()


func _exit_tree() -> void:
	if _event_panel_open:
		_event_panel_open = false
		if is_inside_tree() and get_tree():
			get_tree().paused = false
	if _garage_open:
		_garage_open = false
		if is_inside_tree() and get_tree():
			get_tree().paused = false
	clear_ai_field()
	StreetInput.clear_virtual_sources_if_owner(get_instance_id())
	_region_registry = null
	_last_vel_source = null
	_garage_overlay_layer = null
	_garage_screen = null
	_garage_suspended_layers.clear()
	_event_panel = null
	_event_triggers.clear()
	_event_suspended_layers.clear()


func _input(event: InputEvent) -> void:
	# Intercept [E] inside an eligible event zone BEFORE StreetVehicle._unhandled_input() exits the car.
	if _garage_open or _event_panel_open:
		return
	if pause_menu and "is_open" in pause_menu and pause_menu.is_open:
		return
	if world_map and "is_open" in world_map and world_map.is_open:
		return
	if get_tree().paused or (race_manager and race_manager.is_race_active()):
		return
	if event.is_action_pressed("interact") and not _nearby_event_id.is_empty():
		var in_car_now := (vehicle != null and is_instance_valid(vehicle) and vehicle.is_occupied)
		if in_car_now and absf(vehicle.get_forward_speed()) > PADDOCK_MAX_LAUNCH_SPEED:
			return
		if open_race_event_panel(_nearby_event_id):
			get_viewport().set_input_as_handled()


func _unhandled_input(event: InputEvent) -> void:
	if _garage_open or _event_panel_open:
		return
	if pause_menu and "is_open" in pause_menu and pause_menu.is_open:
		return
	if event.is_action_pressed("toggle_map"):
		if world_map:
			if world_map.is_open:
				world_map.close_map()
			elif not get_tree().paused:
				world_map.open_map()
		get_viewport().set_input_as_handled()
		return
	if get_tree().paused:
		return
	if event.is_action_pressed("cycle_beacon"):
		_active_beacon_idx = (_active_beacon_idx + 1) % StreetCityLayout.BEACON_ORDER.size()
		var target_id: String = StreetCityLayout.BEACON_ORDER[_active_beacon_idx]
		var info: Dictionary = StreetCityLayout.DISTRICTS[target_id]
		if city_hud:
			city_hud.show_notice("TARGET BEACON // %s (%s)" % [String(info["beacon_label"]), String(info["name"])], 2.5)
		get_viewport().set_input_as_handled()
	elif event.is_action_pressed("cycle_lighting"):
		if lighting and lighting.has_method("apply_preset"):
			var nxt: int = (int(lighting.current_preset) + 1) % 3
			lighting.apply_preset(nxt)
			StreetSettings.lighting_preset = nxt
			StreetSettings.save_settings()
			_update_lighting_hud()
		get_viewport().set_input_as_handled()


func _update_lighting_hud() -> void:
	if city_hud and lighting:
		city_hud.set_lighting_label(String(lighting.current_preset_name))


func _on_joy_connection_changed(device: int, connected: bool) -> void:
	if city_hud:
		if connected:
			var pad_name := Input.get_joy_name(device)
			if pad_name.is_empty():
				pad_name = "Gamepad %d" % device
			city_hud.show_notice("CONTROLLER CONNECTED // %s" % pad_name, 3.0)
		else:
			city_hud.show_notice("CONTROLLER DISCONNECTED // Keyboard Active", 3.0)


func _process(_delta: float) -> void:
	if not player or not city_hud:
		return
	var driving: bool = (vehicle != null and bool(vehicle.is_occupied))
	var vel_src: Node3D = (vehicle as Node3D) if driving else (player as Node3D)
	if vel_src != _last_vel_source and streamer and streamer.has_method("set_velocity_source"):
		_last_vel_source = vel_src
		streamer.set_velocity_source(vel_src)
	var pos := vehicle.global_position if driving else player.global_position
	var p_model := player.get_node_or_null("Model") as Node3D
	var heading_yaw: float = vehicle.rotation.y if driving else (p_model.rotation.y if p_model else 0.0)

	_update_active_region(pos)
	var zinfo := StreetCityLayout.get_zone_info_for_registry(pos, _region_registry)
	var zname := String(zinfo.get("name", "Metro Sector"))
	if zname != _last_zone_name:
		_last_zone_name = zname
		city_hud.set_district(zname, String(zinfo.get("role", "Open Street Roam")))

	_update_active_waypoint(pos)

	var active_cam := get_viewport().get_camera_3d()
	var cam_yaw := active_cam.global_rotation.y if active_cam else 0.0
	var is_racing := (race_manager != null and race_manager.is_race_active())
	var active_cp := -1
	var finish_leg := false
	if is_racing:
		if race_manager.next_checkpoint_idx < race_manager.race_definition.checkpoints.size():
			active_cp = race_manager.next_checkpoint_idx
		finish_leg = race_manager.is_finish_leg_active()
		city_hud.update_beacon_compass(
			race_manager.get_compact_target_label(),
			race_manager.get_active_target_position(),
			pos,
			cam_yaw
		)
		if race_hud:
			race_hud.update_race_telemetry(
				race_manager.race_definition.race_name,
				race_manager.current_lap,
				race_manager.race_definition.total_laps,
				race_manager.next_checkpoint_idx,
				race_manager.race_definition.checkpoints.size(),
				race_manager.race_time,
				race_manager.is_off_route,
				race_manager.get_player_rank(),
				race_manager.get_total_racers()
			)
			if _map_db and (race_manager.state == RaceManager.RaceState.COUNTDOWN or race_manager.state == RaceManager.RaceState.RACING):
				var t_gate: int = race_manager.get_active_gate_index()
				var turn_info := _map_db.get_upcoming_turn_guidance(pos, t_gate)
				race_hud.update_turn_guidance(turn_info)
			else:
				race_hud.hide_turn_guidance()
			race_hud.set_wrong_way(race_manager.is_wrong_way and race_manager.state == RaceManager.RaceState.RACING)
	elif _wp_active:
		city_hud.update_beacon_compass("GPS // " + _wp_name.to_upper(), _wp_pos, pos, cam_yaw, _wp_route_dist)
		if race_hud:
			race_hud.hide_turn_guidance()
			race_hud.set_wrong_way(false)
	else:
		var target_id := StreetCityLayout.BEACON_ORDER[_active_beacon_idx]
		var target_info: Dictionary = StreetCityLayout.DISTRICTS[target_id]
		city_hud.update_beacon_compass(String(target_info["beacon_label"]), target_info["beacon_pos"] as Vector3, pos, cam_yaw)
		if race_hud:
			race_hud.hide_turn_guidance()
			race_hud.set_wrong_way(false)

	var found_event_id := ""
	if _event_registry and (not race_manager or not race_manager.is_race_active()) and not _garage_open and not _event_panel_open:
		var best_dist := PADDOCK_DRIVE_PROMPT_RADIUS + 0.001
		for eid in _event_triggers:
			var trig := _event_triggers[eid] as Node3D
			if trig and is_instance_valid(trig):
				var d := pos.distance_to(trig.global_position)
				if d < best_dist:
					best_dist = d
					found_event_id = String(eid)
	if found_event_id != _nearby_event_id:
		_nearby_event_id = found_event_id
		if not _nearby_event_id.is_empty():
			var ev := _event_registry.get_event(_nearby_event_id)
			var ev_name := ev.display_name if ev else _nearby_event_id
			_paddock_prompt_shown = (_nearby_event_id == "gp_international")
			if city_hud:
				city_hud.show_notice("%s // PRESS E — ENTER EVENT" % ev_name, 3.8)
		else:
			_paddock_prompt_shown = false
			_paddock_prompt_shown = false
			if race_hud and race_manager and race_manager.state == RaceManager.RaceState.IDLE and _active_event_id == "street_downtown":
				var active_def := race_manager.race_definition
				race_hud.set_idle_preview(active_def.race_name, "STREET RACE // %d CARS" % _get_configured_total_cars(active_def))

	var has_rival := (_rival_vehicle != null and is_instance_valid(_rival_vehicle))
	var rival_pos := _rival_vehicle.global_position if has_rival else Vector3.ZERO
	var rival_yaw := _rival_vehicle.rotation.y if has_rival else 0.0
	var rivals_snap: Array[Dictionary] = race_manager.get_rivals_snapshot() if race_manager else []
	if minimap_hud:
		minimap_hud.update_state(pos, heading_yaw, has_rival, rival_pos, rival_yaw, is_racing, active_cp, finish_leg, rivals_snap)
	if world_map:
		world_map.update_actors(pos, heading_yaw, has_rival, rival_pos, rival_yaw, is_racing, active_cp, finish_leg, rivals_snap)


func get_region_registry() -> WorldRegionRegistry:
	return _region_registry


func get_active_region_id() -> String:
	return _active_region_id


func _update_active_region(pos: Vector3) -> void:
	if _region_registry == null:
		return
	var reg := _region_registry.get_region_for_world_pos(pos)
	var new_id := reg.region_id if reg else ""
	if new_id.is_empty() or new_id == _active_region_id:
		return
	var old_id := _active_region_id
	_active_region_id = new_id
	if lighting and lighting.has_method("set_region_environment"):
		lighting.set_region_environment(reg.environment_profile if reg else null)
	if streamer and streamer.has_method("request_region_manifest") and reg:
		for adj in _region_registry.find_adjacent_regions(new_id, 128.0):
			streamer.request_region_manifest(adj.region_id, false)
	active_region_changed.emit(old_id, new_id)


func _setup_navigation_map() -> void:
	var rdef := race_manager.race_definition if (race_manager and race_manager.race_definition) else RaceDefinition.create_downtown_circuit()
	_map_db = WorldMapDatabase.new(rdef)
	if _region_registry:
		_map_db.build_from_registry(_region_registry, rdef)
	if minimap_hud:
		minimap_hud.set_map_database(_map_db)
	if world_map:
		world_map.set_map_database(_map_db)
		if not world_map.map_toggled.is_connected(_on_world_map_toggled):
			world_map.map_toggled.connect(_on_world_map_toggled)
		if not world_map.waypoint_selected.is_connected(set_waypoint):
			world_map.waypoint_selected.connect(set_waypoint)
		if not world_map.waypoint_cleared.is_connected(clear_waypoint):
			world_map.waypoint_cleared.connect(clear_waypoint)


func _on_world_map_toggled(opened: bool) -> void:
	if minimap_hud:
		minimap_hud.visible = not opened
	if race_manager:
		race_manager.notify_pause_changed(opened)


func set_waypoint(dest_name: String, dest_world: Vector3) -> bool:
	if not _map_db:
		return false
	var cur_pos := vehicle.global_position if (vehicle and vehicle.is_occupied) else (player.global_position if player else Vector3.ZERO)
	var route := _map_db.compute_route(cur_pos, dest_world)
	if not bool(route.get("reachable", false)):
		var msg := String(route.get("reason", "Destination unreachable"))
		if world_map:
			world_map.set_waypoint_route(false, "", Vector3.ZERO, PackedVector2Array(), 0.0, "UNREACHABLE\n" + msg)
		if city_hud:
			city_hud.show_notice("GPS // %s" % msg, 3.0)
		return false
	_wp_active = true
	_wp_name = dest_name
	_wp_pos = dest_world
	_wp_points = route["points"]
	_wp_route_dist = float(route["distance"])
	_wp_last_calc_pos = Vector2(cur_pos.x, cur_pos.z)
	if minimap_hud:
		minimap_hud.set_waypoint_route(true, _wp_name, _wp_pos, _wp_points, _wp_route_dist)
	if world_map:
		world_map.set_waypoint_route(true, _wp_name, _wp_pos, _wp_points, _wp_route_dist)
	if city_hud:
		city_hud.show_notice("GPS ROUTE // %s (%d m)" % [_wp_name, int(roundf(_wp_route_dist))], 2.8)
	return true


func clear_waypoint(show_msg: bool = false) -> void:
	_wp_active = false
	_wp_name = ""
	_wp_pos = Vector3.ZERO
	_wp_points = PackedVector2Array()
	_wp_route_dist = 0.0
	if minimap_hud:
		minimap_hud.set_waypoint_route(false, "", Vector3.ZERO, PackedVector2Array(), 0.0)
	if world_map:
		world_map.set_waypoint_route(false, "", Vector3.ZERO, PackedVector2Array(), 0.0)
	if show_msg and city_hud:
		city_hud.show_notice("GPS // Waypoint Cleared", 2.0)


func _update_active_waypoint(cur_pos: Vector3) -> void:
	if not _wp_active or not _map_db:
		return
	var p2 := Vector2(cur_pos.x, cur_pos.z)
	if p2.distance_to(Vector2(_wp_pos.x, _wp_pos.z)) <= 12.0:
		var arrived_name := _wp_name
		clear_waypoint(false)
		if city_hud:
			city_hud.show_notice("ARRIVED // %s" % arrived_name, 3.0)
		return
	if p2.distance_to(_wp_last_calc_pos) >= 2.0:
		var route := _map_db.compute_route(cur_pos, _wp_pos)
		if bool(route.get("reachable", false)):
			_wp_points = route["points"]
			_wp_route_dist = float(route["distance"])
			_wp_last_calc_pos = p2
			if minimap_hud:
				minimap_hud.set_waypoint_route(true, _wp_name, _wp_pos, _wp_points, _wp_route_dist)
			if world_map:
				world_map.set_waypoint_route(true, _wp_name, _wp_pos, _wp_points, _wp_route_dist)


func get_event_registry() -> RaceEventRegistry:
	return _event_registry


func get_active_event_id() -> String:
	return _active_event_id


func get_rival_count() -> int:
	return _rivals.size()


func _get_configured_total_cars(def: RaceDefinition) -> int:
	if def == null:
		return 1
	var max_slots := maxi(1, def.grid_slots.size() - 1) if not def.grid_slots.is_empty() else 1
	var eff_ai := clampi(def.default_ai_count, 1, mini(7, max_slots))
	return eff_ai + 1


## Deterministically removes and frees all spawned race opponent vehicles without affecting
## the player vehicle or civilian traffic. Safe to call repeatedly.
func clear_ai_field() -> void:
	if _clearing_ai_field:
		return
	_clearing_ai_field = true
	var to_free := _rivals.duplicate()
	_rivals.clear()
	_rival_vehicle = null
	_rival_ai = null
	var seen_ids: Dictionary = {}
	for rv_entry: Dictionary in to_free:
		var old_v := rv_entry.get("vehicle") as Node
		if old_v == null or not is_instance_valid(old_v) or old_v == vehicle:
			continue
		var oid := old_v.get_instance_id()
		if seen_ids.has(oid):
			continue
		seen_ids[oid] = true
		if old_v.get_parent() == self:
			remove_child(old_v)
		old_v.queue_free()
	if race_manager and is_instance_valid(race_manager):
		race_manager.clear_ai_racers()
	_clearing_ai_field = false


## Spawns the AI field configured for the currently selected race definition.
## Intended exclusively for race launch (START RACE) and explicit race-lifecycle tests.
func spawn_active_event_ai_field() -> int:
	if not race_manager or not race_manager.race_definition:
		return 0
	var rdef := race_manager.race_definition
	_spawn_ai_field(rdef, rdef.default_ai_count, _pending_ai_difficulty)
	return _rivals.size()


func select_race_event(event_id: String, ai_count_override: int = -1, lap_override: int = -1, difficulty_override: int = -1, warp_to_start: bool = true) -> bool:
	if not _event_registry or not race_manager:
		return false
	if race_manager.is_race_active():
		race_manager.abort_to_free_roam()
	var ev: RaceEventDefinition = _event_registry.get_event(event_id)
	if ev == null:
		push_warning("[StreetCityWorld] Unknown race event id '%s'." % event_id)
		return false

	var rdef: RaceDefinition = ev.build_configured_race_definition(lap_override, ai_count_override)
	if rdef == null:
		return false

	_active_event_id = ev.event_id
	_pending_ai_difficulty = difficulty_override if difficulty_override >= 0 else ev.difficulty
	clear_ai_field()
	if streamer and streamer.has_method("prewarm_region_sync") and not rdef.region_id.is_empty():
		streamer.prewarm_region_sync(rdef.region_id)

	race_manager.switch_race_definition(rdef)
	_setup_route_guidance_visuals(rdef)

	if _map_db:
		_map_db.set_active_race_definition(rdef)
		if minimap_hud:
			minimap_hud.set_map_database(_map_db)
		if world_map:
			world_map.set_map_database(_map_db)

	var total_cars := _get_configured_total_cars(rdef)
	if race_hud:
		var mode_txt := "%s // %d CARS" % [("PRO CIRCUIT" if ev.category == "circuit" else "STREET RACE"), total_cars]
		race_hud.set_idle_preview(rdef.race_name, mode_txt)

	if warp_to_start and vehicle and is_instance_valid(vehicle):
		var start_xf: Transform3D = rdef.get_grid_slot(0)
		if streamer and streamer.has_method("force_update_streaming"):
			streamer.force_update_streaming(start_xf.origin)
		vehicle.reset_motion_and_camera_at(start_xf)
		if not vehicle.is_occupied and player:
			player.global_position = start_xf.origin - start_xf.basis.x * 2.8 + Vector3(0.0, 1.0, 0.0)
			player.velocity = Vector3.ZERO
		_update_active_region(start_xf.origin)
	if city_hud:
		city_hud.show_notice("EVENT // %s (%d Cars)" % [rdef.race_name, total_cars], 3.5)
	return true


func is_event_panel_open() -> bool:
	return _event_panel_open


func open_race_event_panel(event_id: String) -> bool:
	if _event_panel_open or _garage_open or not _event_registry:
		return false
	if Time.get_ticks_msec() < _event_panel_cooldown_until_ms:
		return false
	if pause_menu and "is_open" in pause_menu and pause_menu.is_open:
		return false
	if world_map and "is_open" in world_map and world_map.is_open:
		return false
	if race_manager and race_manager.is_race_active():
		return false
	var ev: RaceEventDefinition = _event_registry.get_event(event_id)
	if ev == null:
		return false

	# Registration ONLY: do NOT teleport, spawn AI, clear traffic, or start countdown!
	_suspend_world_for_event_panel()
	_event_panel = RaceEventPanelScript.new()
	_event_panel.name = "RaceEventPanel"
	_event_panel.start_requested.connect(_on_race_event_start_requested)
	_event_panel.cancel_requested.connect(close_race_event_panel)
	var ui_root := get_node_or_null("UI")
	if ui_root:
		ui_root.add_child(_event_panel)
	else:
		add_child(_event_panel)
	_event_panel.configure_event(ev)
	_event_panel_open = true
	return true


func close_race_event_panel() -> void:
	if not _event_panel_open:
		return
	_event_panel_open = false
	if _event_panel and is_instance_valid(_event_panel):
		if _event_panel.get_parent():
			_event_panel.get_parent().remove_child(_event_panel)
		_event_panel.queue_free()
	_event_panel = null
	_restore_world_from_event_panel()


func _on_race_event_start_requested(event_id: String) -> void:
	close_race_event_panel()
	var ev: RaceEventDefinition = _event_registry.get_event(event_id) if _event_registry else null
	if ev == null or not race_manager:
		return
	var ok := select_race_event(ev.event_id, ev.ai_count, ev.laps, ev.difficulty, true)
	if ok:
		if vehicle and player and not vehicle.is_occupied:
			vehicle.enter_vehicle(player)
		spawn_active_event_ai_field()
		if not race_manager.start_race(true):
			clear_ai_field()


func _suspend_world_for_event_panel() -> void:
	StreetInput.release_all_virtual_controls()
	_event_suspended_layers.clear()
	var ui_root := get_node_or_null("UI")
	if ui_root:
		for c in ui_root.get_children():
			if c is CanvasLayer and (c as CanvasLayer).visible:
				(c as CanvasLayer).visible = false
				_event_suspended_layers.append(c as CanvasLayer)
	if vehicle and is_instance_valid(vehicle) and vehicle.drive_hud and vehicle.drive_hud.visible:
		vehicle.drive_hud.visible = false
		_event_suspended_layers.append(vehicle.drive_hud)
	if player and is_instance_valid(player):
		var p_hud := player.get_node_or_null("CanvasLayer") as CanvasLayer
		if p_hud and p_hud.visible:
			p_hud.visible = false
			_event_suspended_layers.append(p_hud)
		if player.has_method("set_player_control_enabled"):
			player.set_player_control_enabled(false)
	if pause_menu:
		_event_prev_pause_pm = pause_menu.process_mode
		pause_menu.process_mode = Node.PROCESS_MODE_DISABLED
	if world_map:
		_event_prev_map_pm = world_map.process_mode
		world_map.process_mode = Node.PROCESS_MODE_DISABLED
	if traffic_manager and is_instance_valid(traffic_manager):
		traffic_manager.set_ui_suspended(true)
	if skill_manager and is_instance_valid(skill_manager):
		skill_manager.set_suspended(true)
	if DisplayServer.get_name() != "headless":
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	get_tree().paused = true


func _restore_world_from_event_panel() -> void:
	get_tree().paused = false
	for layer_node in _event_suspended_layers:
		if layer_node and is_instance_valid(layer_node):
			layer_node.visible = true
	_event_suspended_layers.clear()
	if pause_menu and is_instance_valid(pause_menu):
		pause_menu.process_mode = _event_prev_pause_pm
	if world_map and is_instance_valid(world_map):
		world_map.process_mode = _event_prev_map_pm
	if traffic_manager and is_instance_valid(traffic_manager):
		traffic_manager.set_ui_suspended(false)
	if skill_manager and is_instance_valid(skill_manager):
		skill_manager.set_suspended(false)
	if player and is_instance_valid(player):
		if "_last_interact_time" in player:
			player._last_interact_time = Time.get_ticks_msec() / 1000.0
		if player.has_method("set_player_control_enabled") and (vehicle == null or not vehicle.is_occupied):
			player.set_player_control_enabled(true)
	if DisplayServer.get_name() != "headless":
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	_event_panel_cooldown_until_ms = Time.get_ticks_msec() + EVENT_REOPEN_COOLDOWN_MS


func try_activate_paddock_event() -> bool:
	if _garage_open or _event_panel_open or (race_manager and race_manager.is_race_active()):
		return false
	var cur_pos := vehicle.global_position if (vehicle and vehicle.is_occupied) else (player.global_position if player else Vector3.ZERO)
	if cur_pos.distance_to(PADDOCK_EVENT_POS) > PADDOCK_DRIVE_PROMPT_RADIUS:
		return false
	# Prevent accidental activation while blasting past at high speed.
	if vehicle and vehicle.is_occupied and absf(vehicle.get_forward_speed()) > PADDOCK_MAX_LAUNCH_SPEED:
		if city_hud:
			city_hud.show_notice("GP CIRCUIT // Slow down (<= 22 km/h) to enter race grid", 2.2)
		return false
	var ok := select_race_event("gp_international", 7, 3, 1, true)
	if ok and vehicle and player and not vehicle.is_occupied:
		vehicle.enter_vehicle(player)
	return ok


func _spawn_district_beacons() -> void:
	if not beacons_root:
		return
	for d_id in StreetCityLayout.BEACON_ORDER:
		var d: Dictionary = StreetCityLayout.DISTRICTS[d_id]
		var beacon := DistrictBeacon.new()
		beacon.position = d["beacon_pos"] as Vector3
		beacon.configure(d_id, String(d["beacon_label"]), String(d["role"]), String(d["summary"]), d["color"] as Color)
		beacon.beacon_interacted.connect(func(_id: String, summary: String):
			if city_hud:
				city_hud.show_notice(summary, 4.5)
		)
		beacons_root.add_child(beacon)


func _spawn_paddock_event_trigger() -> void:
	if not _event_registry:
		return
	for ev in _event_registry.get_all_events():
		if _event_triggers.has(ev.event_id):
			continue
		var trig := StreetInteractableScript.new()
		# Preserve legacy node name for GP trigger compatibility with H4.1 tests
		trig.name = "CircuitPaddockTrigger" if ev.event_id == "gp_international" else ("EventTrigger_" + ev.event_id)
		trig.position = ev.entry_pos
		trig.prompt_text = "PRESS E — ENTER EVENT"
		trig.collision_layer = 2
		trig.collision_mask = 0
		var cs := CollisionShape3D.new()
		var sph := SphereShape3D.new()
		sph.radius = 6.5
		cs.shape = sph
		trig.add_child(cs)

		var is_gp := (ev.category == "circuit")
		MotorsportVisualKit.build_event_entry_tower(trig, is_gp, ev.display_name, not is_gp)

		var captured_id := ev.event_id
		trig.interacted.connect(func(_by: Node):
			open_race_event_panel(captured_id)
		)
		add_child(trig)
		_event_triggers[ev.event_id] = trig
		if ev.event_id == "gp_international":
			_paddock_trigger = trig


func _setup_race_system() -> void:
	if not race_manager:
		return
	_event_registry = RaceEventRegistry.create_default_registry()
	var default_ev: RaceEventDefinition = _event_registry.get_default_event()
	_active_event_id = default_ev.event_id if default_ev else "street_downtown"
	_pending_ai_difficulty = default_ev.difficulty if default_ev else 1
	var def: RaceDefinition = default_ev.build_configured_race_definition() if default_ev else RaceDefinition.create_downtown_circuit()
	race_manager.auto_start_on_gate_idle = false
	race_manager.setup(def, vehicle as StreetVehicle, player as StreetPlayer, streamer)
	if not race_manager.ai_cleanup_requested.is_connected(clear_ai_field):
		race_manager.ai_cleanup_requested.connect(clear_ai_field)
	_setup_route_guidance_visuals(def)
	_spawn_paddock_event_trigger()
	race_manager.countdown_tick.connect(func(sec: int, text_str: String):
		if race_hud:
			race_hud.show_countdown(text_str, 1.0 if text_str == "GO!" else 0.92)
		if race_manager and race_manager._start_gate and is_instance_valid(race_manager._start_gate):
			race_manager._start_gate.set_countdown_lights(sec, text_str)
	)
	race_manager.race_notice_requested.connect(func(msg: String):
		if race_hud:
			race_hud.show_alert(msg, 2.0)
	)
	race_manager.race_completed.connect(func(results: Dictionary):
		if race_hud:
			var active_def := race_manager.race_definition
			race_hud.update_race_telemetry(
				active_def.race_name,
				active_def.total_laps,
				active_def.total_laps,
				active_def.checkpoints.size(),
				active_def.checkpoints.size(),
				float(results.get("total_time", 0.0)),
				false,
				int(results.get("player_rank", 1)),
				int(results.get("total_racers", 1))
			)
			race_hud.show_results(results)
		if pause_menu and pause_menu.has_method("set_race_active"):
			pause_menu.set_race_active(false)
	)
	race_manager.race_state_changed.connect(func(new_state: int):
		var racing_now: bool = (new_state == RaceManager.RaceState.COUNTDOWN or new_state == RaceManager.RaceState.RACING or new_state == RaceManager.RaceState.PAUSED)
		if pause_menu and pause_menu.has_method("set_race_active"):
			pause_menu.set_race_active(racing_now)
		if _route_guidance_visuals and is_instance_valid(_route_guidance_visuals):
			_route_guidance_visuals.set_race_visible(racing_now)
		if new_state == RaceManager.RaceState.IDLE:
			clear_ai_field()
			if race_hud:
				var active_def := race_manager.race_definition
				var cat_lbl := "PRO CIRCUIT" if active_def.event_category == "circuit" else "STREET RACE"
				race_hud.set_idle_preview(active_def.race_name, "%s // %d CARS" % [cat_lbl, _get_configured_total_cars(active_def)])
			if race_manager._start_gate and is_instance_valid(race_manager._start_gate):
				race_manager._start_gate.set_countdown_lights(-1, "")
		elif race_hud and not racing_now:
			race_hud.hide_turn_guidance()
			race_hud.set_wrong_way(false)
	)
	if race_hud:
		race_hud.set_idle_preview(def.race_name, "STREET RACE // %d CARS" % _get_configured_total_cars(def))
		race_hud.restart_requested.connect(_on_restart_race_requested)
		race_hud.free_roam_requested.connect(func():
			if race_manager:
				race_manager.abort_to_free_roam()
		)


func _setup_route_guidance_visuals(def: RaceDefinition) -> void:
	if _route_guidance_visuals and is_instance_valid(_route_guidance_visuals):
		_route_guidance_visuals.queue_free()
	_route_guidance_visuals = RaceRouteGuidanceVisuals.new()
	_route_guidance_visuals.name = "RaceRouteGuidanceVisuals"
	add_child(_route_guidance_visuals)
	_route_guidance_visuals.configure(def)
	_route_guidance_visuals.set_race_visible(race_manager != null and race_manager.is_race_active())


func _spawn_ai_field(def: RaceDefinition, ai_count: int = 1, base_difficulty: int = 1) -> void:
	clear_ai_field()

	# Preserve H2-D.2 rule: AI rival(s) match class independently & NEVER read PlayerProfile selection.
	var ai_veh_id := "vikas_street_sedan"
	if def.event_category == "circuit":
		# Match the player's vehicle class without touching player selection
		if vehicle and is_instance_valid(vehicle) and vehicle.vehicle_definition:
			match vehicle.vehicle_definition.vehicle_class:
				VehicleDefinition.VehicleClass.TRACK:
					ai_veh_id = "agni_track_rs"
				VehicleDefinition.VehicleClass.SPORT:
					ai_veh_id = "nayagarh_gt_coupe"
				_:
					ai_veh_id = "vikas_street_sedan"

	var max_slots := maxi(1, def.grid_slots.size() - 1) if not def.grid_slots.is_empty() else 1
	var spawn_n := clampi(ai_count, 1, mini(7, max_slots))
	var roster := AIDriverProfile.create_default_roster(spawn_n, ai_veh_id, base_difficulty)
	var base_def := VehicleCatalogScript.get_definition(ai_veh_id)

	for i in range(roster.size()):
		var prof := roster[i]
		var slot_idx := i + 1
		var rival: StreetVehicle = null
		if def.event_category == "circuit" and base_def != null:
			var sp_res := VehicleSpawnerScript.spawn_vehicle(base_def, prof.livery_color, false)
			if bool(sp_res.get("ok", false)) and sp_res.get("vehicle") is StreetVehicle:
				rival = sp_res.get("vehicle") as StreetVehicle
		if rival == null:
			rival = VEHICLE_SCENE.instantiate() as StreetVehicle
		if not rival:
			continue
		rival.name = "RivalVehicle" if i == 0 else ("RivalVehicle_%d" % slot_idx)
		rival.ai_controlled = true
		rival.body_paint_color = Color(0.86, 0.22, 0.14, 1.0) if (i == 0 and def.event_category == "street") else prof.livery_color
		rival.global_transform = def.get_grid_slot(slot_idx)
		add_child(rival)
		rival.set_ai_controlled(true)
		if lighting and "current_night_factor" in lighting and rival.has_method("set_night_factor"):
			rival.set_night_factor(float(lighting.get("current_night_factor")))

		var ai_ctrl := RaceAIController.new()
		ai_ctrl.name = "RaceAIController"
		rival.add_child(ai_ctrl)
		ai_ctrl.setup(rival, def, prof.difficulty as RaceAIController.Difficulty, prof, i)
		if vehicle:
			ai_ctrl.set_sensing_target(vehicle)

		if i == 0:
			_rival_vehicle = rival
			_rival_ai = ai_ctrl
		_rivals.append({"id": prof.driver_id, "profile": prof, "vehicle": rival, "ai": ai_ctrl})
		race_manager.register_ai_racer(prof.driver_id, prof.display_name if def.event_category == "circuit" else ("Rival Racer" if i == 0 else prof.display_name), rival, ai_ctrl, slot_idx)


func _on_restart_race_requested() -> void:
	if race_hud:
		race_hud.hide_results()
	if race_manager:
		if _rivals.is_empty():
			spawn_active_event_ai_field()
		race_manager.restart_race()


func _on_return_to_menu_requested() -> void:
	persist_safe_session_on_exit()
	return_to_menu_requested.emit()


func _on_pause_toggled(is_paused: bool) -> void:
	if race_manager:
		race_manager.notify_pause_changed(is_paused)
	if traffic_manager and is_instance_valid(traffic_manager):
		traffic_manager.set_ui_suspended(is_paused)
	if skill_manager and is_instance_valid(skill_manager):
		skill_manager.set_suspended(is_paused)


func _on_warp_requested(district_id: String) -> void:
	if race_manager and (race_manager.is_race_active() or race_manager.state == RaceManager.RaceState.COMPLETED):
		if race_hud:
			race_hud.hide_results()
		race_manager.abort_to_free_roam()
	warp_to_district(district_id, false)


func warp_to_district(district_id: String, is_boot: bool = false) -> void:
	var d: Dictionary = _region_registry.get_spawn_info(district_id) if _region_registry else {}
	if d.is_empty():
		d = StreetCityLayout.DISTRICTS.get(district_id, StreetCityLayout.DISTRICTS["hub"])
	var spawn_p := d["spawn_player"] as Vector3
	var spawn_c := d["spawn_car"] as Vector3
	_update_active_region(spawn_c if (vehicle and vehicle.is_occupied) else spawn_p)

	if vehicle and vehicle.is_occupied:
		vehicle.reset_motion_and_camera_at(Transform3D(Basis.IDENTITY, spawn_c))
		if streamer and streamer.has_method("force_update_streaming"):
			streamer.force_update_streaming(spawn_c)
	else:
		if streamer and streamer.has_method("force_update_streaming"):
			streamer.force_update_streaming(spawn_p)
		if player:
			player.global_position = spawn_p
			player.velocity = Vector3.ZERO
			var yaw: float = float(d.get("spawn_yaw", 0.0))
			var p_model := player.get_node_or_null("Model") as Node3D
			if p_model:
				p_model.rotation.y = yaw
			var p_pivot := player.get_node_or_null("CameraPivot") as Node3D
			if p_pivot:
				p_pivot.rotation = Vector3(-0.04, yaw, 0.0)
		if vehicle:
			vehicle.reset_motion_and_camera_at(Transform3D(Basis.IDENTITY, spawn_c))

	if not is_boot:
		if not _active_region_id.is_empty() and _region_registry != null:
			var r_cur := _region_registry.get_region(_active_region_id)
			if r_cur != null and r_cur.get_spawn(district_id) != null:
				_initial_district = district_id
				persist_safe_free_roam_session(r_cur.region_id, district_id, vehicle != null and vehicle.is_occupied)
		if city_hud:
			city_hud.show_notice("ARRIVED // %s" % String(d["name"]), 2.8)
