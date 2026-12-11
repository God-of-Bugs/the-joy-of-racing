## Stage 1 Entry Controller (`game/core/main.tscn`).
## Owns top-level app state (MAIN_MENU <-> STREET_CITY) completely free of detective singletons.
class_name GameMain
extends Node

enum AppState { MAIN_MENU, STREET_CITY }

const StreetSettings := preload("res://game/core/street_settings.gd")
const MAIN_MENU_SCENE := preload("res://game/ui/main_menu.tscn")
const STREET_CITY_SCENE_PATH := "res://game/world/street_city.tscn"

@onready var scene_host: Node = $SceneHost

var current_state: AppState = AppState.MAIN_MENU
var _active_child: Node = null
var _pending_spawn_district: String = "hub"


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	StreetSettings.load_and_apply()
	_ensure_base_inputs()
	show_main_menu()


func _ensure_base_inputs() -> void:
	var actions := {
		"move_forward": KEY_W,
		"move_back": KEY_S,
		"move_left": KEY_A,
		"move_right": KEY_D,
		"sprint": KEY_SHIFT,
		"handbrake": KEY_SPACE,
		"interact": KEY_E,
		"crouch": KEY_CTRL,
		"toggle_map": KEY_M,
		"cycle_lighting": KEY_L,
		"cycle_beacon": KEY_TAB,
	}
	for act in actions:
		if not InputMap.has_action(act):
			InputMap.add_action(act)
			var ev := InputEventKey.new()
			ev.physical_keycode = actions[act]
			InputMap.action_add_event(act, ev)


func _clear_active_child() -> void:
	get_tree().paused = false
	if _active_child and is_instance_valid(_active_child):
		scene_host.remove_child(_active_child)
		_active_child.queue_free()
	_active_child = null


func show_main_menu() -> void:
	_clear_active_child()
	current_state = AppState.MAIN_MENU
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE

	var menu := MAIN_MENU_SCENE.instantiate()
	scene_host.add_child(menu)
	_active_child = menu

	if menu.has_signal("enter_city_requested"):
		menu.enter_city_requested.connect(_on_enter_city_requested)
	if menu.has_signal("quit_requested"):
		menu.quit_requested.connect(_on_quit_requested)


func enter_street_city(spawn_district: String = "hub") -> void:
	_pending_spawn_district = spawn_district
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


func _on_enter_city_requested(spawn_district: String) -> void:
	enter_street_city(spawn_district)


func _on_quit_requested() -> void:
	StreetSettings.save_settings()
	get_tree().quit(0)
