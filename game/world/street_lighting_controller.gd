## Racing-owned Day / Sunset / Night atmosphere & lighting controller base.
## Isolated from legacy scene/nexus_street/scripts/ while keeping active shared materials.
class_name StreetLightingBase
extends Node

enum Preset { DAY, SUNSET, NIGHT }

signal lighting_preset_changed(preset: int, night_factor: float)

@export var initial_preset: Preset = Preset.SUNSET
@export var world_environment: WorldEnvironment
@export var sun_light: DirectionalLight3D
@export var allow_debug_hotkeys: bool = false

var current_preset: Preset = Preset.DAY
var current_preset_name: String = "Daylight"
var current_night_factor: float = 0.0
var _debug_hotkeys_active: bool = false

const SHARED_MAT_DIR := "res://scene/nexus_street/materials/"
const WorldRegionEnvironment := preload("res://game/world/regions/world_region_environment.gd")

var _active_region_env: WorldRegionEnvironment = null

var _mat_lamp: StandardMaterial3D
var _mat_warm: StandardMaterial3D
var _mat_cool: StandardMaterial3D
var _mat_atm: StandardMaterial3D
var _mat_beacon: StandardMaterial3D
var _sign_mats: Array[StandardMaterial3D] = []


func _ready() -> void:
	if not world_environment:
		world_environment = get_parent().get_node_or_null("WorldEnvironment") as WorldEnvironment
	if not sun_light:
		sun_light = get_parent().get_node_or_null("DirectionalLight3D") as DirectionalLight3D

	_mat_lamp = load(SHARED_MAT_DIR + "mat_lamp_lens.tres")
	_mat_warm = load(SHARED_MAT_DIR + "mat_interior_warm_lit.tres")
	_mat_cool = load(SHARED_MAT_DIR + "mat_interior_cool_lit.tres")
	_mat_atm = load(SHARED_MAT_DIR + "mat_atm_glow.tres")
	_mat_beacon = load(SHARED_MAT_DIR + "mat_beacon_red.tres")
	for sign_name: String in [
		"mat_sign_verma", "mat_sign_apex", "mat_sign_sharma", "mat_sign_nagrik",
		"mat_sign_spice_cafe", "mat_sign_shanti_medical", "mat_sign_metro_hardware",
		"mat_sign_nexus_fincorp", "mat_sign_indra_infotech"
	]:
		var sp: String = SHARED_MAT_DIR + sign_name + ".tres"
		if ResourceLoader.exists(sp):
			_sign_mats.append(load(sp))

	apply_preset(initial_preset)
	var all_args := OS.get_cmdline_args() + OS.get_cmdline_user_args()
	_debug_hotkeys_active = OS.is_debug_build() and (allow_debug_hotkeys or "--debug-lighting" in all_args or "--smoke-test" in all_args)


func _input(event: InputEvent) -> void:
	if not _debug_hotkeys_active:
		return
	if event is InputEventKey and event.pressed and not event.echo:
		match event.keycode:
			KEY_2:
				apply_preset(Preset.DAY)
			KEY_3:
				apply_preset(Preset.SUNSET)
			KEY_4:
				apply_preset(Preset.NIGHT)


func set_region_environment(env_profile: WorldRegionEnvironment) -> void:
	_active_region_env = env_profile if (env_profile and env_profile.enabled) else null
	apply_preset(current_preset)


func _exit_tree() -> void:
	_active_region_env = null
	_sign_mats.clear()
	_mat_lamp = null
	_mat_warm = null
	_mat_cool = null
	_mat_atm = null
	_mat_beacon = null


func apply_preset(preset: Preset) -> void:
	current_preset = preset
	var env := world_environment.environment if world_environment else null
	var sky_mat: ProceduralSkyMaterial = null
	if env and env.sky and env.sky.sky_material is ProceduralSkyMaterial:
		sky_mat = env.sky.sky_material as ProceduralSkyMaterial

	var night_factor := 0.0
	match preset:
		Preset.DAY:
			current_preset_name = "Daylight"
			night_factor = 0.0
			if sun_light:
				sun_light.rotation_degrees = Vector3(-52.0, 34.0, 0.0)
				sun_light.light_color = Color(1.0, 0.96, 0.89)
				sun_light.light_energy = 1.08
				sun_light.shadow_enabled = true
			if sky_mat:
				sky_mat.sky_top_color = Color(0.28, 0.50, 0.78)
				sky_mat.sky_horizon_color = Color(0.66, 0.75, 0.84)
				sky_mat.ground_bottom_color = Color(0.18, 0.19, 0.20)
				sky_mat.ground_horizon_color = Color(0.54, 0.58, 0.62)
				sky_mat.sun_angle_max = 18.0
			if env:
				env.ambient_light_sky_contribution = 0.52
				env.ambient_light_energy = 0.85
				env.tonemap_exposure = 0.94
				env.tonemap_white = 1.45
				env.fog_light_color = Color(0.68, 0.75, 0.82)
				env.fog_density = 0.0045
				env.glow_enabled = false

		Preset.SUNSET:
			current_preset_name = "Dusk (Golden)"
			night_factor = 0.55
			if sun_light:
				sun_light.rotation_degrees = Vector3(-16.0, 58.0, 0.0)
				sun_light.light_color = Color(1.0, 0.62, 0.34)
				sun_light.light_energy = 1.25
				sun_light.shadow_enabled = true
			if sky_mat:
				sky_mat.sky_top_color = Color(0.20, 0.24, 0.42)
				sky_mat.sky_horizon_color = Color(0.86, 0.52, 0.32)
				sky_mat.ground_bottom_color = Color(0.12, 0.11, 0.14)
				sky_mat.ground_horizon_color = Color(0.58, 0.38, 0.28)
			if env:
				env.ambient_light_sky_contribution = 0.52
				env.ambient_light_energy = 0.85
				env.tonemap_exposure = 1.0
				env.tonemap_white = 1.25
				env.fog_light_color = Color(0.70, 0.50, 0.38)
				env.fog_density = 0.0042
				env.glow_enabled = true
				env.glow_intensity = 0.18
				env.glow_strength = 0.72
				env.glow_bloom = 0.03
				env.glow_hdr_threshold = 1.1

		Preset.NIGHT:
			current_preset_name = "Night (Neo-Indian Noir)"
			night_factor = 1.0
			if sun_light:
				sun_light.rotation_degrees = Vector3(-42.0, -35.0, 0.0)
				sun_light.light_color = Color(0.62, 0.74, 0.96)
				sun_light.light_energy = 0.44
				sun_light.shadow_enabled = true
			if sky_mat:
				sky_mat.sky_top_color = Color(0.02, 0.03, 0.07)
				sky_mat.sky_horizon_color = Color(0.065, 0.088, 0.155)
				sky_mat.ground_bottom_color = Color(0.02, 0.02, 0.03)
				sky_mat.ground_horizon_color = Color(0.045, 0.055, 0.095)
			if env:
				env.ambient_light_sky_contribution = 0.46
				env.ambient_light_energy = 0.84
				env.tonemap_exposure = 1.02
				env.tonemap_white = 1.25
				env.fog_light_color = Color(0.055, 0.08, 0.145)
				env.fog_density = 0.0056
				env.glow_enabled = true
				env.glow_intensity = 0.36
				env.glow_strength = 0.82
				env.glow_bloom = 0.06
				env.glow_hdr_threshold = 1.05

	if _active_region_env and _active_region_env.enabled:
		if env:
			env.fog_light_color = _active_region_env.get_fog_color_for_preset(int(preset))
			env.fog_density = _active_region_env.get_fog_density_for_preset(int(preset))
			env.ambient_light_energy *= clampf(_active_region_env.ambient_energy_scale, 0.1, 3.0)
		if sun_light:
			sun_light.light_energy *= clampf(_active_region_env.sun_energy_scale, 0.1, 3.0)

	_update_lights_and_materials(night_factor)
	lighting_preset_changed.emit(int(preset), night_factor)


func _update_lights_and_materials(night_factor: float) -> void:
	current_night_factor = night_factor
	if is_inside_tree():
		for node in get_tree().get_nodes_in_group("street_lights"):
			_apply_light_factor(node, night_factor)

	if _mat_lamp:
		_mat_lamp.emission_energy_multiplier = 3.0 * night_factor
	if _mat_beacon:
		_mat_beacon.emission_energy_multiplier = lerpf(0.35, 3.2, night_factor)
	if _mat_atm:
		_mat_atm.emission_energy_multiplier = lerpf(0.3, 2.2, night_factor)

	if _mat_warm:
		_mat_warm.emission_energy_multiplier = 1.95 * night_factor
		_mat_warm.albedo_color = Color(0.08, 0.09, 0.10) if night_factor < 0.2 else Color(0.95, 0.82, 0.56)
	if _mat_cool:
		_mat_cool.emission_energy_multiplier = 1.65 * night_factor
		_mat_cool.albedo_color = Color(0.07, 0.09, 0.12) if night_factor < 0.2 else Color(0.76, 0.88, 0.98)

	var sign_mult := lerpf(0.0, 0.85, night_factor)
	for sm in _sign_mats:
		if sm:
			sm.emission_energy_multiplier = sign_mult


func sync_chunk_lights(node: Node) -> void:
	if node.is_in_group("street_lights"):
		_apply_light_factor(node, current_night_factor)
	for c in node.get_children():
		sync_chunk_lights(c)


func _apply_light_factor(node: Node, night_factor: float) -> void:
	if node is SpotLight3D:
		node.light_energy = 5.5 * night_factor
		node.visible = night_factor > 0.02
	elif node is OmniLight3D:
		node.light_energy = 1.65 * night_factor
		node.visible = night_factor > 0.02
