## Typed per-region atmosphere/lighting override applied over StreetLightingBase presets.
class_name WorldRegionEnvironment
extends Resource

@export var enabled: bool = false
@export var day_fog_color: Color = Color(0.68, 0.75, 0.82, 1.0)
@export var day_fog_density: float = 0.0045
@export var sunset_fog_color: Color = Color(0.62, 0.44, 0.36, 1.0)
@export var sunset_fog_density: float = 0.0065
@export var night_fog_color: Color = Color(0.055, 0.08, 0.145, 1.0)
@export var night_fog_density: float = 0.0056
@export var sun_energy_scale: float = 1.0
@export var ambient_energy_scale: float = 1.0


func get_fog_color_for_preset(preset_idx: int) -> Color:
	match preset_idx:
		0:
			return day_fog_color
		1:
			return sunset_fog_color
		_:
			return night_fog_color


func get_fog_density_for_preset(preset_idx: int) -> float:
	match preset_idx:
		0:
			return day_fog_density
		1:
			return sunset_fog_density
		_:
			return night_fog_density
