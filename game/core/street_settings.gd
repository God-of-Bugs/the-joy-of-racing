## Stage 1 isolated settings persistence (`user://street_settings.cfg` on desktop).
## On Web (W2), settings remain strictly session-only in memory: zero IndexedDB/disk
## reads or writes, no desktop VSync calls, and no automatic startup fullscreen.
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
const DEFAULT_VSYNC_ENABLED := true
const DEFAULT_LIGHTING_PRESET := 1 # StreetLightingController.Preset.SUNSET (Golden Dusk)
const LIGHTING_DEFAULT_VERSION := 1 # Bump when changing the default launch atmosphere.
const DEFAULT_HORN_JOY_BUTTON := JOY_BUTTON_Y

static var master_volume_db: float = DEFAULT_MASTER_VOLUME_DB
static var mouse_sens_scale: float = DEFAULT_MOUSE_SENS_SCALE
static var fullscreen_enabled: bool = DEFAULT_FULLSCREEN
static var vsync_enabled: bool = DEFAULT_VSYNC_ENABLED
static var lighting_preset: int = DEFAULT_LIGHTING_PRESET
static var horn_joy_button: int = DEFAULT_HORN_JOY_BUTTON
static var _loaded: bool = false
# Test seam: -1 = auto OS.has_feature("web"), 0 = force desktop, 1 = force web.
static var _web_platform_override: int = -1


static func is_web_platform() -> bool:
	if _web_platform_override == 1:
		return true
	if _web_platform_override == 0:
		return false
	return OS.has_feature("web")


static func set_web_platform_override(mode: int) -> void:
	_web_platform_override = clampi(mode, -1, 1)


static func is_automated_cli() -> bool:
	var args := OS.get_cmdline_args() + OS.get_cmdline_user_args()
	for a in args:
		if a == "--script" or a == "--smoke-test" or a == "--perf-check":
			return true
	return false


static func reset_to_defaults() -> void:
	master_volume_db = DEFAULT_MASTER_VOLUME_DB
	mouse_sens_scale = DEFAULT_MOUSE_SENS_SCALE
	fullscreen_enabled = DEFAULT_FULLSCREEN
	vsync_enabled = false if is_web_platform() else DEFAULT_VSYNC_ENABLED
	lighting_preset = DEFAULT_LIGHTING_PRESET
	horn_joy_button = DEFAULT_HORN_JOY_BUTTON
	_loaded = false


static func load_and_apply() -> void:
	if _loaded:
		apply_runtime_settings(false)
		return
	if is_web_platform():
		reset_to_defaults()
		_loaded = true
		apply_runtime_settings(false)
		return
	_loaded = true
	if is_automated_cli():
		apply_runtime_settings(false)
		return
	load_from_path(SETTINGS_PATH)


static func load_from_path(path: String, force_io: bool = false) -> void:
	if is_web_platform():
		# W2: Web settings are strictly session-only; never read user:// on Web.
		_loaded = true
		apply_runtime_settings(false)
		return
	if is_automated_cli() and not force_io:
		apply_runtime_settings(false)
		return
	var cfg := ConfigFile.new()
	if cfg.load(path) == OK:
		master_volume_db = clampf(float(cfg.get_value("audio", "master_volume_db", DEFAULT_MASTER_VOLUME_DB)), MIN_VOLUME_DB, MAX_VOLUME_DB)
		mouse_sens_scale = clampf(float(cfg.get_value("controls", "mouse_sens_scale", DEFAULT_MOUSE_SENS_SCALE)), MIN_MOUSE_SENS_SCALE, MAX_MOUSE_SENS_SCALE)
		fullscreen_enabled = bool(cfg.get_value("display", "fullscreen", DEFAULT_FULLSCREEN))
		vsync_enabled = bool(cfg.get_value("display", "vsync", DEFAULT_VSYNC_ENABLED))
		var saved_lighting_ver := int(cfg.get_value("world", "lighting_default_version", 0))
		if saved_lighting_ver < LIGHTING_DEFAULT_VERSION:
			lighting_preset = DEFAULT_LIGHTING_PRESET
		else:
			lighting_preset = clampi(int(cfg.get_value("world", "lighting_preset", DEFAULT_LIGHTING_PRESET)), 0, 2)
		horn_joy_button = int(cfg.get_value("controls", "horn_joy_button", DEFAULT_HORN_JOY_BUTTON))
	_loaded = true
	apply_runtime_settings(false)


static func save_settings() -> void:
	save_to_path(SETTINGS_PATH)


static func save_to_path(path: String, force_io: bool = false) -> void:
	apply_runtime_settings(false)
	if is_web_platform():
		# W2: Web settings remain session-only to avoid continuous IndexedDB writes.
		return
	if is_automated_cli() and not force_io:
		return
	var cfg := ConfigFile.new()
	cfg.set_value("audio", "master_volume_db", master_volume_db)
	cfg.set_value("controls", "mouse_sens_scale", mouse_sens_scale)
	cfg.set_value("controls", "horn_joy_button", horn_joy_button)
	cfg.set_value("display", "fullscreen", fullscreen_enabled)
	cfg.set_value("display", "vsync", vsync_enabled)
	cfg.set_value("world", "lighting_preset", lighting_preset)
	cfg.set_value("world", "lighting_default_version", LIGHTING_DEFAULT_VERSION)
	cfg.save(path)


## Direct user-gesture entry point for toggling fullscreen.
## On Web, this is the only code path permitted to request DisplayServer fullscreen mode.
static func set_fullscreen_from_user_gesture(enabled: bool) -> bool:
	fullscreen_enabled = enabled
	apply_runtime_settings(true)
	if not is_web_platform() and not is_automated_cli():
		save_to_path(SETTINGS_PATH)
	return true


## Syncs cached fullscreen flag with actual display mode (handles browser ESC / F11 exit).
static func sync_fullscreen_state_from_display() -> bool:
	if DisplayServer.get_name() != "headless":
		var mode := DisplayServer.window_get_mode()
		fullscreen_enabled = (
			mode == DisplayServer.WINDOW_MODE_FULLSCREEN
			or mode == DisplayServer.WINDOW_MODE_EXCLUSIVE_FULLSCREEN
		)
	return fullscreen_enabled


static func apply_runtime_settings(from_user_gesture: bool = false) -> void:
	StreetInput.ensure_actions(horn_joy_button)
	var master_idx := AudioServer.get_bus_index("Master")
	if master_idx >= 0:
		AudioServer.set_bus_volume_db(master_idx, clampf(master_volume_db, MIN_VOLUME_DB, MAX_VOLUME_DB))
	if DisplayServer.get_name() == "headless":
		return
	if is_web_platform():
		# Browser frame pacing manages VSync; fullscreen is only allowed from a direct user gesture.
		if from_user_gesture:
			var web_target := DisplayServer.WINDOW_MODE_FULLSCREEN if fullscreen_enabled else DisplayServer.WINDOW_MODE_WINDOWED
			if DisplayServer.window_get_mode() != web_target:
				DisplayServer.window_set_mode(web_target)
		return
	var target_vsync := DisplayServer.VSYNC_ENABLED if vsync_enabled else DisplayServer.VSYNC_DISABLED
	if DisplayServer.window_get_vsync_mode() != target_vsync:
		DisplayServer.window_set_vsync_mode(target_vsync)
	if not is_automated_cli():
		var target_mode := DisplayServer.WINDOW_MODE_FULLSCREEN if fullscreen_enabled else DisplayServer.WINDOW_MODE_WINDOWED
		if DisplayServer.window_get_mode() != target_mode:
			DisplayServer.window_set_mode(target_mode)


static func should_apply_fullscreen_automatically() -> bool:
	return not is_web_platform() and not is_automated_cli()


static func should_apply_vsync() -> bool:
	return not is_web_platform()


static func get_effective_mouse_sens(base_sens: float) -> float:
	if not _loaded:
		load_and_apply()
	return base_sens * clampf(mouse_sens_scale, MIN_MOUSE_SENS_SCALE, MAX_MOUSE_SENS_SCALE)
