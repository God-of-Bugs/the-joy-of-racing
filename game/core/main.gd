## Stage 1 Entry Controller (`game/core/main.tscn`).
## Owns top-level app state (MAIN_MENU <-> STREET_CITY) completely free of detective singletons.
class_name GameMain
extends Node

enum AppState { MAIN_MENU, GARAGE, STREET_CITY }

const StreetSettings := preload("res://game/core/street_settings.gd")
const StreetInput := preload("res://game/core/street_input.gd")
const PlayerProfileScript := preload("res://game/core/player_profile.gd")
const MAIN_MENU_SCENE := preload("res://game/ui/main_menu.tscn")
const GARAGE_SCENE := preload("res://game/ui/garage_screen.tscn")
const STREET_CITY_SCENE_PATH := "res://game/world/street_city.tscn"

@onready var scene_host: Node = $SceneHost

var current_state: AppState = AppState.MAIN_MENU
var _active_child: Node = null
var _pending_spawn_district: String = "hub"
var _return_focus_garage: bool = false


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	StreetSettings.load_and_apply()
	PlayerProfileScript.load_profile()
	_ensure_base_inputs()
	show_main_menu()


func _ensure_base_inputs() -> void:
	StreetInput.ensure_actions(StreetSettings.horn_joy_button)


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
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE

	var menu := MAIN_MENU_SCENE.instantiate()
	scene_host.add_child(menu)
	_active_child = menu

	if menu.has_method("set_selected_district"):
		menu.set_selected_district(_pending_spawn_district)
	if menu.has_method("focus_entry_control"):
		menu.focus_entry_control(_return_focus_garage)
	_return_focus_garage = false

	if menu.has_signal("enter_city_requested"):
		menu.enter_city_requested.connect(_on_enter_city_requested)
	if menu.has_signal("open_garage_requested"):
		menu.open_garage_requested.connect(_on_open_garage_requested)
	if menu.has_signal("quit_requested"):
		menu.quit_requested.connect(_on_quit_requested)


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


func enter_street_city(spawn_district: String = "hub") -> void:
	_pending_spawn_district = spawn_district
	_return_focus_garage = false
	_clear_active_child()
	current_state = AppState.STREET_CITY

	var packed := load(STREET_CITY_SCENE_PATH) as PackedScene
	if not packed:
		push_error("[GameMain] Failed to load %s" % STREET_CITY_SCENE_PATH)
		show_main_menu()
		return

	var world := packed.instantiate()
	if world.has_method("set_initial_district"):
		world.set_initial_district(_pending_spawn_district)
	scene_host.add_child(world)
	_active_child = world

	if world.has_signal("return_to_menu_requested"):
		world.return_to_menu_requested.connect(show_main_menu)
	if world.has_signal("garage_overlay_toggled"):
		world.garage_overlay_toggled.connect(_on_city_garage_toggled)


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
	StreetSettings.save_settings()
	get_tree().quit(0)
