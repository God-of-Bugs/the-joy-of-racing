## Stage 1 Entry Controller (`game/core/main.tscn`).
## Owns top-level app navigation (MAIN_MENU <-> MODE_SELECT / WORLD_SELECT / GARAGE <-> STREET_CITY).
class_name GameMain
extends Node

enum AppState { MAIN_MENU, GARAGE, STREET_CITY, MODE_SELECT, WORLD_SELECT }

signal navigation_route_unavailable(route_name: String)

const StreetSettings := preload("res://game/core/street_settings.gd")
const StreetInput := preload("res://game/core/street_input.gd")
const PlayerProfileScript := preload("res://game/core/player_profile.gd")
const LaunchContextScript := preload("res://game/core/launch_context.gd")
const WorldRegionRegistryScript := preload("res://game/world/regions/world_region_registry.gd")
const RaceEventRegistryScript := preload("res://game/race/race_event_registry.gd")
const MAIN_MENU_SCENE := preload("res://game/ui/main_menu.tscn")
const MODE_SELECT_SCRIPT := preload("res://game/ui/mode_select_screen.gd")
const WORLD_SELECT_SCRIPT := preload("res://game/ui/world_select_screen.gd")
const GARAGE_SCENE := preload("res://game/ui/garage_screen.tscn")
const STREET_CITY_SCENE_PATH := "res://game/world/street_city.tscn"

@onready var scene_host: Node = $SceneHost

var current_state: AppState = AppState.MAIN_MENU
var _active_child: Node = null
var _pending_spawn_district: String = "hub"
var _return_focus_garage: bool = false
var _region_registry: WorldRegionRegistry = null
var _event_registry: RaceEventRegistry = null
var _active_launch_context: LaunchContextScript = null
var _selected_mode_category: String = ""


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	StreetSettings.load_and_apply()
	PlayerProfileScript.load_profile()
	_ensure_base_inputs()
	_ensure_registries()
	show_main_menu()


func _ensure_base_inputs() -> void:
	StreetInput.ensure_actions(StreetSettings.horn_joy_button)


func _ensure_registries() -> void:
	if _region_registry == null:
		_region_registry = WorldRegionRegistryScript.create_default_registry()
	if _event_registry == null:
		_event_registry = RaceEventRegistryScript.create_default_registry()


func get_region_registry() -> WorldRegionRegistry:
	_ensure_registries()
	return _region_registry


func get_event_registry() -> RaceEventRegistry:
	_ensure_registries()
	return _event_registry


func get_active_launch_context() -> LaunchContextScript:
	return _active_launch_context


func get_selected_mode_category() -> String:
	return _selected_mode_category


func _clear_active_child() -> void:
	get_tree().paused = false
	var clearing_gameplay_city := (_active_child != null and is_instance_valid(_active_child) and _active_child.is_in_group("street_city_world"))
	var clearing_owner_id: int = _active_child.get_instance_id() if clearing_gameplay_city else 0
	if _active_child and is_instance_valid(_active_child):
		scene_host.remove_child(_active_child)
		_active_child.queue_free()
	_active_child = null
	if clearing_gameplay_city:
		StreetInput.clear_virtual_sources_if_owner(clearing_owner_id)


func show_main_menu() -> void:
	_clear_active_child()
	current_state = AppState.MAIN_MENU
	_selected_mode_category = ""
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE

	var menu := MAIN_MENU_SCENE.instantiate()
	scene_host.add_child(menu)
	_active_child = menu

	if menu.has_method("set_selected_district"):
		menu.set_selected_district(_pending_spawn_district)
	if menu.has_method("set_quick_continue_info"):
		PlayerProfileScript.ensure_loaded()
		menu.set_quick_continue_info(PlayerProfileScript.get_last_session())
	if menu.has_method("set_equipped_vehicle_name"):
		PlayerProfileScript.ensure_loaded()
		var eq_def := PlayerProfileScript.get_selected_definition()
		menu.set_equipped_vehicle_name(eq_def.display_name if eq_def != null else "")
	if menu.has_method("focus_entry_control"):
		menu.focus_entry_control(_return_focus_garage)
	_return_focus_garage = false

	if menu.has_signal("play_requested"):
		menu.play_requested.connect(show_mode_select)
	if menu.has_signal("quick_continue_requested"):
		menu.quick_continue_requested.connect(quick_continue)
	if menu.has_signal("enter_city_requested"):
		menu.enter_city_requested.connect(_on_enter_city_requested)
	if menu.has_signal("open_garage_requested"):
		menu.open_garage_requested.connect(_on_open_garage_requested)
	if menu.has_signal("quit_requested"):
		menu.quit_requested.connect(_on_quit_requested)


## H8-B Mode Select entry point. Prevents duplicate screen instances and never loads 3D regions.
func show_mode_select() -> bool:
	_ensure_registries()
	if current_state == AppState.MODE_SELECT and _active_child != null and is_instance_valid(_active_child):
		return true
	_clear_active_child()
	current_state = AppState.MODE_SELECT
	_selected_mode_category = ""
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE

	var screen := MODE_SELECT_SCRIPT.new()
	scene_host.add_child(screen)
	if screen is Control:
		(screen as Control).set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_active_child = screen

	if screen.has_signal("mode_selected"):
		screen.mode_selected.connect(show_world_select)
	if screen.has_signal("back_requested"):
		screen.back_requested.connect(show_main_menu)
	return true


## H8-C World Select entry point. Prevents duplicate screen instances and never loads 3D regions.
func show_world_select(mode_category: String = "") -> bool:
	_ensure_registries()
	var clean_cat := mode_category.strip_edges()
	if not ["city_free_roam", "city_street_racing", "gp_motorsport", "explore_regions"].has(clean_cat):
		clean_cat = "city_free_roam"
	_selected_mode_category = clean_cat

	if current_state == AppState.WORLD_SELECT and _active_child != null and is_instance_valid(_active_child):
		if _active_child.has_method("configure"):
			_active_child.configure(clean_cat, _region_registry, _event_registry)
		return true

	_clear_active_child()
	current_state = AppState.WORLD_SELECT
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE

	var screen := WORLD_SELECT_SCRIPT.new()
	if screen.has_method("configure"):
		screen.configure(clean_cat, _region_registry, _event_registry)
	scene_host.add_child(screen)
	if screen is Control:
		(screen as Control).set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_active_child = screen

	if screen.has_signal("destination_selected"):
		screen.destination_selected.connect(launch_world)
	if screen.has_signal("back_requested"):
		screen.back_requested.connect(show_mode_select)
	return true


func show_garage() -> void:
	_clear_active_child()
	current_state = AppState.GARAGE
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	_return_focus_garage = true

	var garage := GARAGE_SCENE.instantiate()
	scene_host.add_child(garage)
	_active_child = garage

	if garage.has_signal("back_requested"):
		garage.back_requested.connect(show_main_menu)


## Validates and launches StreetCityWorld from a typed LaunchContext.
## Race contexts never bypass the H7 Event Details -> START RACE / CANCEL registration panel.
func launch_world(context: LaunchContextScript = null) -> bool:
	_ensure_registries()
	var raw_ctx: LaunchContextScript = context if context != null else LaunchContextScript.create_free_roam("downtown", _pending_spawn_district, false, "default")
	var resolved := raw_ctx.resolve(_region_registry, _event_registry)
	var clean_ctx: LaunchContextScript = resolved["context"] as LaunchContextScript

	_active_launch_context = clean_ctx
	_pending_spawn_district = clean_ctx.spawn_id
	_return_focus_garage = false
	_clear_active_child()
	current_state = AppState.STREET_CITY

	var packed := load(STREET_CITY_SCENE_PATH) as PackedScene
	if not packed:
		push_error("[GameMain] Failed to load %s" % STREET_CITY_SCENE_PATH)
		show_main_menu()
		return false

	var world := packed.instantiate()
	if world.has_method("set_launch_context"):
		world.set_launch_context(clean_ctx)
	elif world.has_method("set_initial_district"):
		world.set_initial_district(clean_ctx.spawn_id)
	scene_host.add_child(world)
	_active_child = world

	if world.has_signal("return_to_menu_requested"):
		world.return_to_menu_requested.connect(show_main_menu)
	if world.has_signal("garage_overlay_toggled"):
		world.garage_overlay_toggled.connect(_on_city_garage_toggled)
	return true


## Minimum viable Quick Continue entry point: always resumes in FREE_ROAM (never auto-starts a race).
func quick_continue() -> bool:
	_ensure_registries()
	PlayerProfileScript.ensure_loaded()
	var ctx: LaunchContextScript = LaunchContextScript.create_quick_continue(PlayerProfileScript.get_last_session(), _region_registry, "quick_continue")
	return launch_world(ctx)


## Preserved backward-compatible API for existing callers and automated tests.
func enter_street_city(spawn_district: String = "hub") -> void:
	var ctx: LaunchContextScript = LaunchContextScript.create_free_roam("downtown", spawn_district, false, "legacy_enter_street_city")
	launch_world(ctx)


func _on_city_garage_toggled(is_open: bool) -> void:
	if is_open:
		current_state = AppState.GARAGE
	elif _active_child and is_instance_valid(_active_child):
		current_state = AppState.STREET_CITY


func _on_enter_city_requested(spawn_district: String) -> void:
	enter_street_city(spawn_district)


func _on_open_garage_requested(selected_district: String) -> void:
	_pending_spawn_district = selected_district
	show_garage()


func _on_quit_requested() -> void:
	if current_state == AppState.STREET_CITY and _active_child != null and is_instance_valid(_active_child) and _active_child.has_method("persist_safe_session_on_exit"):
		_active_child.persist_safe_session_on_exit()
	StreetSettings.save_settings()
	if StreetSettings.is_web_platform():
		# W2: Browsers cannot close tabs from Wasm; return safely to Main Menu instead of halting.
		if current_state != AppState.MAIN_MENU:
			show_main_menu()
		return
	get_tree().quit(0)
