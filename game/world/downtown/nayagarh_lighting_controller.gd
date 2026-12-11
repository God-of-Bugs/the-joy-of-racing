## Lighting controller extension for Nayagarh Downtown.
## Preserves StreetLightingController preset logic while registering Downtown bilingual signage & windows.
class_name NayagarhLightingController
extends "res://scene/nexus_street/scripts/street_lighting_controller.gd"

const MatLib := preload("res://game/world/downtown/builders/downtown_material_library.gd")

var _dt_win_warm: StandardMaterial3D = null
var _dt_win_cool: StandardMaterial3D = null


func _ready() -> void:
	super._ready()
	_dt_win_warm = load(MatLib.DT_MAT_DIR + "mat_window_lit_warm.tres") as StandardMaterial3D
	_dt_win_cool = load(MatLib.DT_MAT_DIR + "mat_window_lit_cool.tres") as StandardMaterial3D
	for spath in MatLib.get_downtown_sign_material_paths():
		if ResourceLoader.exists(spath):
			var sm := load(spath) as StandardMaterial3D
			if sm and not _sign_mats.has(sm):
				_sign_mats.append(sm)
	_update_lights_and_materials(current_night_factor)


func _update_lights_and_materials(night_factor: float) -> void:
	super._update_lights_and_materials(night_factor)
	if _dt_win_warm:
		_dt_win_warm.emission_energy_multiplier = 0.72 * night_factor
		_dt_win_warm.albedo_color = Color(0.10, 0.14, 0.18) if night_factor < 0.2 else Color(0.84, 0.68, 0.44)
	if _dt_win_cool:
		_dt_win_cool.emission_energy_multiplier = 0.68 * night_factor
		_dt_win_cool.albedo_color = Color(0.09, 0.14, 0.20) if night_factor < 0.2 else Color(0.62, 0.76, 0.88)


func _exit_tree() -> void:
	_dt_win_warm = null
	_dt_win_cool = null
	super._exit_tree()
