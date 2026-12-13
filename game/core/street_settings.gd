## Stage 1 isolated settings persistence (`user://street_settings.cfg`).
## Standalone configuration module independent of legacy progression singletons.
class_name StreetSettings
extends RefCounted

const StreetInput := preload("res://game/core/street_input.gd")

const SETTINGS_PATH := "user://street_settings.cfg"

const DEFAULT_MASTER_VOLUME_DB := 0.0
const MIN_VOLUME_DB := -30.0
const MAX_VOLUME_DB := 0.0

const DEFAULT_MOUSE_SENS_SCALE := 1.0
const MIN_MOUSE_SENS_SCALE := 0.4
const MAX_MOUSE_SENS_SCALE := 2.0

const DEFAULT_FULLSCREEN := false
const DEFAULT_VSYNC_ENABLED := false
const DEFAULT_LIGHTING_PRESET := 2 # StreetLightingController.Preset.NIGHT
const DEFAULT_HORN_JOY_BUTTON := JOY_BUTTON_Y

static var master_volume_db: float = DEFAULT_MASTER_VOLUME_DB
static var mouse_sens_scale: float = DEFAULT_MOUSE_SENS_SCALE
static var fullscreen_enabled: bool = DEFAULT_FULLSCREEN
static var vsync_enabled: bool = DEFAULT_VSYNC_ENABLED
static var lighting_preset: int = DEFAULT_LIGHTING_PRESET
static var horn_joy_button: int = DEFAULT_HORN_JOY_BUTTON
static var _loaded: bool = false


static func is_automated_cli() -> bool:
	var args := OS.get_cmdline_args() + OS.get_cmdline_user_args()
	for a in args:
		if a == "--script" or a == "--smoke-test" or a == "--perf-check":
			return true
	return false


static func load_and_apply() -> void:
	if _loaded:
		apply_runtime_settings()
		return
	_loaded = true
	if is_automated_cli():
		apply_runtime_settings()
		return
	load_from_path(SETTINGS_PATH)


static func load_from_path(path: String, force_io: bool = false) -> void:
	if is_automated_cli() and not force_io:
		apply_runtime_settings()
		return
	var cfg := ConfigFile.new()
	if cfg.load(path) == OK:
		master_volume_db = clampf(float(cfg.get_value("audio", "master_volume_db", DEFAULT_MASTER_VOLUME_DB)), MIN_VOLUME_DB, MAX_VOLUME_DB)
		mouse_sens_scale = clampf(float(cfg.get_value("controls", "mouse_sens_scale", DEFAULT_MOUSE_SENS_SCALE)), MIN_MOUSE_SENS_SCALE, MAX_MOUSE_SENS_SCALE)
		fullscreen_enabled = bool(cfg.get_value("display", "fullscreen", DEFAULT_FULLSCREEN))
		vsync_enabled = bool(cfg.get_value("display", "vsync", DEFAULT_VSYNC_ENABLED))
		lighting_preset = clampi(int(cfg.get_value("world", "lighting_preset", DEFAULT_LIGHTING_PRESET)), 0, 2)
		horn_joy_button = int(cfg.get_value("controls", "horn_joy_button", DEFAULT_HORN_JOY_BUTTON))
	_loaded = true
	apply_runtime_settings()


static func save_settings() -> void:
	save_to_path(SETTINGS_PATH)


static func save_to_path(path: String, force_io: bool = false) -> void:
	apply_runtime_settings()
	if is_automated_cli() and not force_io:
		return
	var cfg := ConfigFile.new()
	cfg.set_value("audio", "master_volume_db", master_volume_db)
	cfg.set_value("controls", "mouse_sens_scale", mouse_sens_scale)
	cfg.set_value("controls", "horn_joy_button", horn_joy_button)
	cfg.set_value("display", "fullscreen", fullscreen_enabled)
	cfg.set_value("display", "vsync", vsync_enabled)
	cfg.set_value("world", "lighting_preset", lighting_preset)
	cfg.save(path)


static func apply_runtime_settings() -> void:
	StreetInput.ensure_actions(horn_joy_button)
	var master_idx := AudioServer.get_bus_index("Master")
	if master_idx >= 0:
		AudioServer.set_bus_volume_db(master_idx, clampf(master_volume_db, MIN_VOLUME_DB, MAX_VOLUME_DB))
	if DisplayServer.get_name() != "headless":
		var target_vsync := DisplayServer.VSYNC_ENABLED if vsync_enabled else DisplayServer.VSYNC_DISABLED
		if DisplayServer.window_get_vsync_mode() != target_vsync:
			DisplayServer.window_set_vsync_mode(target_vsync)
		if not is_automated_cli():
			var target_mode := DisplayServer.WINDOW_MODE_FULLSCREEN if fullscreen_enabled else DisplayServer.WINDOW_MODE_WINDOWED
			if DisplayServer.window_get_mode() != target_mode:
				DisplayServer.window_set_mode(target_mode)


static func get_effective_mouse_sens(base_sens: float) -> float:
	if not _loaded:
		load_and_apply()
	return base_sens * clampf(mouse_sens_scale, MIN_MOUSE_SENS_SCALE, MAX_MOUSE_SENS_SCALE)
