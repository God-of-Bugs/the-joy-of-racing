## Lightweight pooled civilian traffic vehicle actor (H5).
## NO camera, SpringArm, DrivingHUD, door Area3D, SpotLight3D, StreetHorn, or "vehicle" group.
## Uses shared static meshes/materials and belongs exclusively to "traffic_vehicle" group.
class_name TrafficVehicle
extends CharacterBody3D

const TrafficConfig := preload("res://game/traffic/traffic_config.gd")

static var _shared_ready: bool = false
static var _mesh_lower: BoxMesh = null
static var _mesh_cabin: BoxMesh = null
static var _mesh_bumper: BoxMesh = null
static var _mesh_wheel: CylinderMesh = null
static var _mesh_hl: BoxMesh = null
static var _mesh_tl: BoxMesh = null
static var _col_box: BoxShape3D = null
static var _paint_mats: Array[StandardMaterial3D] = []
static var _mat_glass: StandardMaterial3D = null
static var _mat_trim: StandardMaterial3D = null
static var _mat_hl_day: StandardMaterial3D = null
static var _mat_hl_night: StandardMaterial3D = null
static var _mat_tl_idle_day: StandardMaterial3D = null
static var _mat_tl_idle_night: StandardMaterial3D = null
static var _mat_tl_brake: StandardMaterial3D = null

var is_active: bool = false
var current_edge_id: int = -1
var edge_dist_m: float = 0.0
var speed_mps: float = 0.0
var target_speed_mps: float = 0.0
var stuck_timer: float = 0.0
var reserved_junction: String = ""
var reserved_until_sec: float = 0.0
var paint_index: int = 0
var is_braking: bool = false
var impact_vel: Vector3 = Vector3.ZERO
var impact_yaw_vel: float = 0.0
var recovery_timer: float = 0.0
var last_hit_time: float = -10.0
var _night_mode: bool = false
var _body_mi: MeshInstance3D = null
var _hl_l: MeshInstance3D = null
var _hl_r: MeshInstance3D = null
var _tl_bar: MeshInstance3D = null
var _col_shape: CollisionShape3D = null
var _wheels: Array[MeshInstance3D] = []


static func _ensure_shared_assets() -> void:
	if _shared_ready:
		return
	_shared_ready = true

	_col_box = BoxShape3D.new()
	_col_box.size = Vector3(TrafficConfig.VEHICLE_WIDTH_M, TrafficConfig.VEHICLE_HEIGHT_M, TrafficConfig.VEHICLE_LENGTH_M)

	_mesh_lower = BoxMesh.new()
	_mesh_lower.size = Vector3(TrafficConfig.VEHICLE_WIDTH_M, 0.56, TrafficConfig.VEHICLE_LENGTH_M)
	_mesh_cabin = BoxMesh.new()
	_mesh_cabin.size = Vector3(1.52, 0.50, 2.15)
	_mesh_bumper = BoxMesh.new()
	_mesh_bumper.size = Vector3(1.80, 0.22, 0.16)
	_mesh_wheel = CylinderMesh.new()
	_mesh_wheel.top_radius = 0.32
	_mesh_wheel.bottom_radius = 0.32
	_mesh_wheel.height = 0.22
	_mesh_wheel.radial_segments = 10
	_mesh_hl = BoxMesh.new()
	_mesh_hl.size = Vector3(0.32, 0.12, 0.06)
	_mesh_tl = BoxMesh.new()
	_mesh_tl.size = Vector3(1.48, 0.11, 0.06)

	_paint_mats.clear()
	for col: Color in TrafficConfig.PAINT_PALETTE:
		var m := StandardMaterial3D.new()
		m.albedo_color = col
		m.roughness = 0.36
		m.metallic = 0.35
		_paint_mats.append(m)

	_mat_glass = StandardMaterial3D.new()
	_mat_glass.albedo_color = Color(0.08, 0.11, 0.14, 1.0)
	_mat_glass.roughness = 0.15
	_mat_glass.metallic = 0.25

	_mat_trim = StandardMaterial3D.new()
	_mat_trim.albedo_color = Color(0.08, 0.08, 0.09, 1.0)
	_mat_trim.roughness = 0.85

	_mat_hl_day = StandardMaterial3D.new()
	_mat_hl_day.albedo_color = Color(0.92, 0.92, 0.86, 1.0)
	_mat_hl_day.roughness = 0.25

	_mat_hl_night = StandardMaterial3D.new()
	_mat_hl_night.albedo_color = Color(1.0, 0.96, 0.84, 1.0)
	_mat_hl_night.emission_enabled = true
	_mat_hl_night.emission = Color(1.0, 0.94, 0.78)
	_mat_hl_night.emission_energy_multiplier = 2.4
	_mat_hl_night.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED

	_mat_tl_idle_day = StandardMaterial3D.new()
	_mat_tl_idle_day.albedo_color = Color(0.45, 0.07, 0.07, 1.0)
	_mat_tl_idle_day.emission_enabled = false
	_mat_tl_idle_day.roughness = 0.35

	_mat_tl_idle_night = StandardMaterial3D.new()
	_mat_tl_idle_night.albedo_color = Color(0.55, 0.08, 0.08, 1.0)
	_mat_tl_idle_night.emission_enabled = true
	_mat_tl_idle_night.emission = Color(0.85, 0.10, 0.08)
	_mat_tl_idle_night.emission_energy_multiplier = 0.55

	_mat_tl_brake = StandardMaterial3D.new()
	_mat_tl_brake.albedo_color = Color(1.0, 0.14, 0.10, 1.0)
	_mat_tl_brake.emission_enabled = true
	_mat_tl_brake.emission = Color(1.0, 0.12, 0.08)
	_mat_tl_brake.emission_energy_multiplier = 2.6
	_mat_tl_brake.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED


func _ready() -> void:
	_ensure_shared_assets()
	add_to_group("traffic_vehicle")
	collision_layer = 1
	collision_mask = 1

	_col_shape = CollisionShape3D.new()
	_col_shape.shape = _col_box
	_col_shape.position = Vector3(0.0, 0.69, 0.0)
	add_child(_col_shape)

	_body_mi = MeshInstance3D.new()
	_body_mi.mesh = _mesh_lower
	_body_mi.position = Vector3(0.0, 0.58, 0.0)
	_body_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_body_mi.visibility_range_end = 190.0
	add_child(_body_mi)

	var cab := MeshInstance3D.new()
	cab.mesh = _mesh_cabin
	cab.material_override = _mat_glass
	cab.position = Vector3(0.0, 1.10, 0.14)
	cab.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	cab.visibility_range_end = 180.0
	add_child(cab)

	for bz in [-2.14, 2.14]:
		var bmp := MeshInstance3D.new()
		bmp.mesh = _mesh_bumper
		bmp.material_override = _mat_trim
		bmp.position = Vector3(0.0, 0.36, bz)
		bmp.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		bmp.visibility_range_end = 140.0
		add_child(bmp)

	for wx in [-0.82, 0.82]:
		for wz in [-1.32, 1.32]:
			var w := MeshInstance3D.new()
			w.mesh = _mesh_wheel
			w.material_override = _mat_trim
			w.position = Vector3(wx, 0.32, wz)
			w.rotation.z = PI * 0.5
			w.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			w.visibility_range_end = 130.0
			add_child(w)
			_wheels.append(w)

	_hl_l = MeshInstance3D.new()
	_hl_l.mesh = _mesh_hl
	_hl_l.position = Vector3(-0.62, 0.64, -2.14)
	_hl_l.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_hl_l.visibility_range_end = 180.0
	add_child(_hl_l)

	_hl_r = MeshInstance3D.new()
	_hl_r.mesh = _mesh_hl
	_hl_r.position = Vector3(0.62, 0.64, -2.14)
	_hl_r.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_hl_r.visibility_range_end = 180.0
	add_child(_hl_r)

	_tl_bar = MeshInstance3D.new()
	_tl_bar.mesh = _mesh_tl
	_tl_bar.position = Vector3(0.0, 0.68, 2.14)
	_tl_bar.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_tl_bar.visibility_range_end = 180.0
	add_child(_tl_bar)

	_sync_paint_and_lights()
	deactivate()


func activate(edge_id: int, dist_m: float, spawn_pos: Vector3, yaw: float, init_speed: float, p_idx: int) -> void:
	is_active = true
	current_edge_id = edge_id
	edge_dist_m = dist_m
	speed_mps = init_speed
	target_speed_mps = init_speed
	stuck_timer = 0.0
	reserved_junction = ""
	reserved_until_sec = 0.0
	paint_index = posmod(p_idx, maxi(1, _paint_mats.size()))
	is_braking = false
	impact_vel = Vector3.ZERO
	impact_yaw_vel = 0.0
	recovery_timer = 0.0
	last_hit_time = -10.0
	velocity = Vector3.ZERO
	global_transform = Transform3D(Basis(Vector3.UP, yaw), spawn_pos)
	visible = true
	if _col_shape:
		_col_shape.disabled = false
	_sync_paint_and_lights()


func deactivate() -> void:
	is_active = false
	current_edge_id = -1
	edge_dist_m = 0.0
	speed_mps = 0.0
	target_speed_mps = 0.0
	stuck_timer = 0.0
	reserved_junction = ""
	reserved_until_sec = 0.0
	is_braking = false
	impact_vel = Vector3.ZERO
	impact_yaw_vel = 0.0
	recovery_timer = 0.0
	last_hit_time = -10.0
	velocity = Vector3.ZERO
	visible = false
	if _col_shape:
		_col_shape.disabled = true
	global_position = Vector3(0.0, -50.0, 0.0)


func set_night_lights(is_night: bool) -> void:
	if _night_mode == is_night:
		return
	_night_mode = is_night
	_sync_paint_and_lights()


func set_braking_visual(braking: bool) -> void:
	if is_braking == braking:
		return
	is_braking = braking
	if _tl_bar:
		_tl_bar.material_override = _mat_tl_brake if braking else (_mat_tl_idle_night if _night_mode else _mat_tl_idle_day)


func apply_impact(impulse_xz: Vector3, yaw_impulse: float, recovery_sec: float) -> void:
	var horiz := Vector3(impulse_xz.x, 0.0, impulse_xz.z)
	if horiz.length() > TrafficConfig.IMPACT_MAX_IMPULSE_MPS:
		horiz = horiz.normalized() * TrafficConfig.IMPACT_MAX_IMPULSE_MPS
	impact_vel = horiz
	impact_yaw_vel = clampf(yaw_impulse, -TrafficConfig.IMPACT_MAX_YAW_RAD_S, TrafficConfig.IMPACT_MAX_YAW_RAD_S)
	recovery_timer = maxf(recovery_timer, clampf(recovery_sec, TrafficConfig.IMPACT_RECOVERY_MIN_SEC, TrafficConfig.IMPACT_RECOVERY_MAX_SEC))
	speed_mps *= 0.45
	set_braking_visual(true)


func is_recovering() -> bool:
	return recovery_timer > 0.01 or impact_vel.length_squared() > 0.05


func _sync_paint_and_lights() -> void:
	if _body_mi and not _paint_mats.is_empty():
		_body_mi.material_override = _paint_mats[posmod(paint_index, _paint_mats.size())]
	var hmat := _mat_hl_night if _night_mode else _mat_hl_day
	if _hl_l:
		_hl_l.material_override = hmat
	if _hl_r:
		_hl_r.material_override = hmat
	if _tl_bar:
		_tl_bar.material_override = _mat_tl_brake if is_braking else (_mat_tl_idle_night if _night_mode else _mat_tl_idle_day)


func apply_kinematic_step(target_pos: Vector3, target_yaw: float, delta: float, use_physics_slide: bool) -> void:
	if recovery_timer > 0.0:
		recovery_timer = maxf(0.0, recovery_timer - delta)
	var yaw_blend := 1.0 - exp(-(4.5 if recovery_timer > 0.0 else 10.0) * delta)
	rotation.y = lerp_angle(rotation.y, target_yaw, yaw_blend) + impact_yaw_vel * delta
	impact_yaw_vel = move_toward(impact_yaw_vel, 0.0, TrafficConfig.IMPACT_YAW_DAMPING * delta)

	var has_impact := impact_vel.length_squared() > 0.01
	if has_impact:
		impact_vel = impact_vel.move_toward(Vector3.ZERO, TrafficConfig.IMPACT_VEL_DAMPING * delta)
	if use_physics_slide or has_impact:
		var desired_vel := Vector3.ZERO
		if recovery_timer > 0.0 and has_impact:
			desired_vel = impact_vel
		else:
			desired_vel = (target_pos - global_position) / maxf(delta, 0.001) + impact_vel
		desired_vel.y = 0.0
		velocity = desired_vel
		move_and_slide()
		global_position.y = target_pos.y
	else:
		velocity = Vector3.ZERO
		global_position = target_pos
	var spin := speed_mps * delta / 0.32
	for w in _wheels:
		w.rotate_object_local(Vector3.UP, spin)
