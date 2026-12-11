## Stage 1 isolated settings persistence (`user://street_settings.cfg`).
## Standalone configuration module independent of legacy progression singletons.
class_name StreetSettings
extends RefCounted

const SETTINGS_PATH := "user://street_settings.cfg"

const DEFAULT_MASTER_VOLUME_DB := 0.0
const MIN_VOLUME_DB := -30.0
const MAX_VOLUME_DB := 0.0

const DEFAULT_MOUSE_SENS_SCALE := 1.0
const MIN_MOUSE_SENS_SCALE := 0.4
const MAX_MOUSE_SENS_SCALE := 2.0

const DEFAULT_FULLSCREEN := false
const DEFAULT_LIGHTING_PRESET := 2 # StreetLightingController.Preset.NIGHT

static var master_volume_db: float = DEFAULT_MASTER_VOLUME_DB
static var mouse_sens_scale: float = DEFAULT_MOUSE_SENS_SCALE
static var fullscreen_enabled: bool = DEFAULT_FULLSCREEN
static var lighting_preset: int = DEFAULT_LIGHTING_PRESET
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

	var cfg := ConfigFile.new()
	if cfg.load(SETTINGS_PATH) == OK:
		master_volume_db = clampf(float(cfg.get_value("audio", "master_volume_db", DEFAULT_MASTER_VOLUME_DB)), MIN_VOLUME_DB, MAX_VOLUME_DB)
		mouse_sens_scale = clampf(float(cfg.get_value("controls", "mouse_sens_scale", DEFAULT_MOUSE_SENS_SCALE)), MIN_MOUSE_SENS_SCALE, MAX_MOUSE_SENS_SCALE)
		fullscreen_enabled = bool(cfg.get_value("display", "fullscreen", DEFAULT_FULLSCREEN))
		lighting_preset = clampi(int(cfg.get_value("world", "lighting_preset", DEFAULT_LIGHTING_PRESET)), 0, 2)
	apply_runtime_settings()


static func save_settings() -> void:
	apply_runtime_settings()
	if is_automated_cli():
		return
	var cfg := ConfigFile.new()
	cfg.set_value("audio", "master_volume_db", master_volume_db)
	cfg.set_value("controls", "mouse_sens_scale", mouse_sens_scale)
	cfg.set_value("display", "fullscreen", fullscreen_enabled)
	cfg.set_value("world", "lighting_preset", lighting_preset)
	cfg.save(SETTINGS_PATH)


static func apply_runtime_settings() -> void:
	var master_idx := AudioServer.get_bus_index("Master")
	if master_idx >= 0:
		AudioServer.set_bus_volume_db(master_idx, clampf(master_volume_db, MIN_VOLUME_DB, MAX_VOLUME_DB))
	if not is_automated_cli() and DisplayServer.get_name() != "headless":
		var target_mode := DisplayServer.WINDOW_MODE_FULLSCREEN if fullscreen_enabled else DisplayServer.WINDOW_MODE_WINDOWED
		if DisplayServer.window_get_mode() != target_mode:
			DisplayServer.window_set_mode(target_mode)


static func get_effective_mouse_sens(base_sens: float) -> float:
	if not _loaded:
		load_and_apply()
	return base_sens * clampf(mouse_sens_scale, MIN_MOUSE_SENS_SCALE, MAX_MOUSE_SENS_SCALE)
