# city_day_night.gd
# Dynamic Day/Night Cycle controller for NEXUS CITY.
# Manages directional sun/moon rotation, atmospheric sky, ambient lighting, volumetric fog,
# and synchronizes city-wide streetlights and window illumination.
class_name CityDayNight
extends Node

signal time_changed(time_of_day: float, phase_name: String)

enum Phase {
	DAWN,
	DAY,
	SUNSET,
	NIGHT
}

@export var enabled: bool = true
@export var time_of_day: float = 22.0: # Default to 22:00 (Neo-Indian Noir night baseline)
	set(val):
		time_of_day = fposmod(val, 24.0)
		_apply_lighting()

@export var cycle_speed: float = 0.05 # Hours per real second (24h in ~8 mins; or 0.0 when testing)
@export var is_paused: bool = false

@export var directional_light: DirectionalLight3D
@export var world_environment: WorldEnvironment

var current_phase: Phase = Phase.NIGHT
var current_phase_name: String = "Night"
var night_factor: float = 1.0

func _ready() -> void:
	if not directional_light:
		directional_light = get_parent().get_node_or_null("DirectionalLight3D_Moon") as DirectionalLight3D
	if not directional_light:
		directional_light = get_parent().get_node_or_null("DirectionalLight3D") as DirectionalLight3D
		
	if not world_environment:
		world_environment = get_parent().get_node_or_null("WorldEnvironment") as WorldEnvironment
		
	_apply_lighting()

func _process(delta: float) -> void:
	if not enabled or is_paused:
		return
		
	time_of_day = fposmod(time_of_day + cycle_speed * delta, 24.0)
	_apply_lighting()

func _input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo:
		match event.keycode:
			KEY_1:
				set_phase(Phase.DAWN)
			KEY_2:
				set_phase(Phase.DAY)
			KEY_3:
				set_phase(Phase.SUNSET)
			KEY_4:
				set_phase(Phase.NIGHT)
			KEY_SPACE:
				is_paused = not is_paused
				print("[CityDayNight] Cycle paused: ", is_paused)
			KEY_EQUAL, KEY_PLUS:
				cycle_speed = minf(cycle_speed * 1.5 + 0.02, 5.0)
				print("[CityDayNight] Cycle speed: %.2f h/s" % cycle_speed)
			KEY_MINUS:
				cycle_speed = maxf(cycle_speed * 0.7 - 0.01, 0.01)
				print("[CityDayNight] Cycle speed: %.2f h/s" % cycle_speed)

func set_phase(phase: Phase) -> void:
	match phase:
		Phase.DAWN:
			time_of_day = 6.0
		Phase.DAY:
			time_of_day = 12.0
		Phase.SUNSET:
			time_of_day = 18.0
		Phase.NIGHT:
			time_of_day = 22.0
	print("[CityDayNight] Jumped to phase: %s (Time: %.1f:00)" % [current_phase_name, time_of_day])

func _apply_lighting() -> void:
	# Determine phase and continuous blend factors
	# 05:00 - 07:30 = Dawn transition
	# 07:30 - 16:30 = Day
	# 16:30 - 19:30 = Sunset transition
	# 19:30 - 05:00 = Night
	var t: float = time_of_day
	
	if t >= 5.0 and t < 8.0:
		current_phase = Phase.DAWN
		current_phase_name = "Dawn"
	elif t >= 8.0 and t < 16.5:
		current_phase = Phase.DAY
		current_phase_name = "Day"
	elif t >= 16.5 and t < 19.5:
		current_phase = Phase.SUNSET
		current_phase_name = "Sunset"
	else:
		current_phase = Phase.NIGHT
		current_phase_name = "Night"
		
	# Calculate continuous night_factor (0.0 = day, 1.0 = full night)
	if t >= 7.5 and t < 16.5:
		night_factor = 0.0
	elif t >= 16.5 and t < 19.5:
		# Sunset ramp from 0.0 to 1.0
		night_factor = smoothstep(16.5, 19.5, t)
	elif t >= 5.0 and t < 7.5:
		# Dawn ramp from 1.0 to 0.0
		night_factor = 1.0 - smoothstep(5.0, 7.5, t)
	else:
		night_factor = 1.0
		
	# Synchronize material emission across all chunks
	CityMaterials.set_night_factor(night_factor)
	
	# Update Directional Light (Sun / Moon)
	if directional_light:
		_update_sun_moon(t)
		
	# Update WorldEnvironment (Sky / Ambient / Fog)
	if world_environment and world_environment.environment:
		_update_environment(t)
		
	# Update streetlights
	_update_streetlights()
	
	time_changed.emit(time_of_day, current_phase_name)

func _update_sun_moon(t: float) -> void:
	# Calculate sun angle based on 24-hour clock
	# At 06:00: rising East (yaw ~ 90), pitch low ~ 10 deg
	# At 12:00: high South (yaw ~ 180), pitch high ~ 65 deg
	# At 18:00: setting West (yaw ~ 270), pitch low ~ 8 deg
	# At 22:00 - 04:00: moonlight from high North-East (yaw ~ 45), pitch ~ 45 deg
	
	var sun_color: Color
	var sun_energy: float
	var pitch_deg: float
	var yaw_deg: float
	var shadows: bool = true
	
	if t >= 5.5 and t < 8.0:
		# Dawn
		var dawn_t := (t - 5.5) / 2.5
		pitch_deg = lerpf(8.0, 28.0, dawn_t)
		yaw_deg = lerpf(80.0, 120.0, dawn_t)
		sun_color = Color(1.0, 0.74, 0.54).lerp(Color(1.0, 0.94, 0.82), dawn_t)
		sun_energy = lerpf(0.9, 1.3, dawn_t)
		shadows = true
	elif t >= 8.0 and t < 16.5:
		# Day
		var day_t := (t - 8.0) / 8.5
		pitch_deg = sin(day_t * PI) * 32.0 + 32.0 # 32 -> 64 -> 32
		yaw_deg = lerpf(135.0, 225.0, day_t)
		sun_color = Color(1.0, 0.96, 0.88)
		sun_energy = 1.4
		shadows = true
	elif t >= 16.5 and t < 19.5:
		# Sunset / Golden Hour
		var sunset_t := (t - 16.5) / 3.0
		pitch_deg = lerpf(28.0, 6.0, sunset_t)
		yaw_deg = lerpf(240.0, 285.0, sunset_t)
		sun_color = Color(1.0, 0.92, 0.78).lerp(Color(1.0, 0.48, 0.18), sunset_t)
		sun_energy = lerpf(1.35, 1.6, sunset_t) # Intense cinematic golden hour rim
		shadows = true
	else:
		# Night (Moon)
		pitch_deg = 42.0
		yaw_deg = 45.0
		sun_color = Color(0.62, 0.72, 0.92) # Soft cool blue moonlight
		sun_energy = 0.45
		shadows = false # Soft moonlight without harsh daytime shadows
		
	directional_light.rotation_degrees = Vector3(-pitch_deg, yaw_deg, 0.0)
	directional_light.light_color = sun_color
	directional_light.light_energy = sun_energy
	directional_light.shadow_enabled = shadows

func _update_environment(t: float) -> void:
	var env: Environment = world_environment.environment
	
	var bg_color: Color
	var amb_color: Color
	var amb_energy: float
	var fog_color: Color
	var fog_density: float
	
	if t >= 5.5 and t < 8.0:
		# Dawn
		var dawn_t := (t - 5.5) / 2.5
		bg_color = Color(0.12, 0.15, 0.25).lerp(Color(0.48, 0.58, 0.75), dawn_t)
		amb_color = Color(0.24, 0.28, 0.38).lerp(Color(0.55, 0.60, 0.68), dawn_t)
		amb_energy = lerpf(0.6, 0.8, dawn_t)
		fog_color = Color(0.35, 0.42, 0.55).lerp(Color(0.62, 0.68, 0.78), dawn_t)
		fog_density = lerpf(0.0045, 0.0025, dawn_t)
	elif t >= 8.0 and t < 16.5:
		# Day
		bg_color = Color(0.42, 0.58, 0.78)
		amb_color = Color(0.45, 0.50, 0.58)
		amb_energy = 0.65
		fog_color = Color(0.62, 0.70, 0.80)
		fog_density = 0.002
	elif t >= 16.5 and t < 19.5:
		# Sunset
		var sunset_t := (t - 16.5) / 3.0
		bg_color = Color(0.52, 0.68, 0.88).lerp(Color(0.18, 0.08, 0.14), sunset_t)
		amb_color = Color(0.58, 0.64, 0.72).lerp(Color(0.55, 0.32, 0.22), sunset_t)
		amb_energy = lerpf(0.85, 0.65, sunset_t)
		fog_color = Color(0.68, 0.74, 0.82).lerp(Color(0.88, 0.45, 0.20), sunset_t)
		fog_density = lerpf(0.002, 0.0038, sunset_t)
	else:
		# Night (Neo-Indian Noir)
		bg_color = Color(0.02, 0.025, 0.04)
		amb_color = Color(0.18, 0.22, 0.28)
		amb_energy = 1.15
		fog_color = Color(0.04, 0.05, 0.08)
		fog_density = 0.004
		
	env.background_color = bg_color
	env.ambient_light_color = amb_color
	env.ambient_light_energy = amb_energy
	env.fog_light_color = fog_color
	env.fog_density = fog_density

func _update_streetlights() -> void:
	# Modulate streetlights in scene
	var lights := get_tree().get_nodes_in_group("city_streetlights")
	for node in lights:
		if node is Light3D:
			node.light_energy = 1.8 * night_factor
			node.visible = (night_factor > 0.05)
