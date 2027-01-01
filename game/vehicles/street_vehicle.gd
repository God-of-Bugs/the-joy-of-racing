## Decoupled vehicle controller for Stage 1 Street City (foundation for Stage 2 RaceVehicleController).
## Inherits chassis/rig visuals cleanly without coupling to legacy progression or dialogue UI.
class_name StreetVehicle
extends CharacterBody3D

const StreetSettings := preload("res://game/core/street_settings.gd")
const StreetInput := preload("res://game/core/street_input.gd")
const StreetHorn := preload("res://game/vehicles/street_horn.gd")
const VehicleDefScript := preload("res://game/vehicles/vehicle_definition.gd")

signal driver_entered(driver: Node3D)
signal driver_exited(driver: Node3D)
signal notice_requested(message: String)
signal collision_impact(collider: Object, closing_speed_mps: float, contact_normal: Vector3, is_wall: bool)
signal camera_mode_changed(mode_idx: int, mode_name: String)

enum CameraMode { CHASE_STANDARD, CHASE_CLOSE, CHASE_WIDE }

const CAMERA_PRESETS: Array[Dictionary] = [
	{"name": "Standard Chase", "spring_length": 4.8, "base_pitch": -0.18, "fov_min": 64.0, "fov_max": 75.0},
	{"name": "Close Chase", "spring_length": 3.5, "base_pitch": -0.14, "fov_min": 66.0, "fov_max": 77.0},
	{"name": "Wide Chase", "spring_length": 6.6, "base_pitch": -0.22, "fov_min": 62.0, "fov_max": 72.0},
]

@export_group("Handling")
@export var max_forward_speed: float = 26.5
@export var max_reverse_speed: float = 8.0
@export var accel_rate: float = 16.0
@export var reverse_accel_rate: float = 9.0
@export var brake_rate: float = 28.0
@export var handbrake_rate: float = 31.0
@export var coast_drag: float = 2.1
@export var max_steer_rad: float = 0.44
@export var steer_speed: float = 6.2
@export var steer_return_speed: float = 10.0
@export var turn_response: float = 1.88
@export var high_speed_turn_response: float = 0.86
@export var yaw_damping: float = 12.0
@export var handbrake_turn_boost: float = 1.18
@export var lateral_grip: float = 18.5
@export var handbrake_lateral_grip: float = 9.2
@export var reverse_engage_delay: float = 0.25
@export var max_exit_speed: float = 1.6

@export_group("Camera")
@export var camera_follow_lerp: float = 8.5
@export var camera_mouse_sens: float = 0.002

@export_group("AI & Appearance")
@export var vehicle_definition: VehicleDefinition = null
@export var ai_controlled: bool = false
@export var showcase_mode: bool = false
@export var body_paint_color: Color = Color(-1.0, -1.0, -1.0, 1.0)

const INTERACT_COOLDOWN := 0.35
const CURB_STEP_HEIGHT := 0.18
const WHEEL_RADIUS := 0.33
const BASE_SPRING_LENGTH := 4.8
const MIN_SPRING_LENGTH := 1.05
const CAMERA_SPHERE_RADIUS := 0.22
const IMPACT_DEBOUNCE_SEC := 0.25
const IMPACT_MAX_PUSH_MPS := 4.8
const IMPACT_MAX_YAW_RAD_S := 0.65
const IMPACT_RECOVERY_MAX_SEC := 0.85

@onready var chassis_visual: Node3D = $ChassisVisual
@onready var wheel_fl_pivot: Node3D = $ChassisVisual/Wheel_FL_Pivot
@onready var wheel_fr_pivot: Node3D = $ChassisVisual/Wheel_FR_Pivot
@onready var wheel_fl: Node3D = $ChassisVisual/Wheel_FL_Pivot/Wheel_FL
@onready var wheel_fr: Node3D = $ChassisVisual/Wheel_FR_Pivot/Wheel_FR
@onready var wheel_rl: Node3D = $ChassisVisual/Wheel_RL
@onready var wheel_rr: Node3D = $ChassisVisual/Wheel_RR
@onready var tail_light_mesh: MeshInstance3D = get_node_or_null("ChassisVisual/TailLightBar") as MeshInstance3D
@onready var head_light_l_mesh: MeshInstance3D = get_node_or_null("ChassisVisual/Headlight_L") as MeshInstance3D
@onready var head_light_r_mesh: MeshInstance3D = get_node_or_null("ChassisVisual/Headlight_R") as MeshInstance3D
@onready var head_light_spot: SpotLight3D = get_node_or_null("ChassisVisual/HeadLightBeam") as SpotLight3D
@onready var head_light_spot_r: SpotLight3D = get_node_or_null("ChassisVisual/HeadLightBeam_R") as SpotLight3D
@onready var door_left: StreetInteractable = $DoorInteractable_Left
@onready var door_right: StreetInteractable = $DoorInteractable_Right
@onready var cam_pivot: Node3D = $VehicleCameraPivot
@onready var cam_spring: SpringArm3D = $VehicleCameraPivot/SpringArm3D
@onready var cam: Camera3D = $VehicleCameraPivot/SpringArm3D/Camera3D
@onready var drive_hud: CanvasLayer = get_node_or_null("DrivingHUD") as CanvasLayer

var is_occupied: bool = false
var race_controls_locked: bool = false
var _ai_throttle: float = 0.0
var _ai_steer_in: float = 0.0
var _ai_handbrake: bool = false
var _clearance_override_active: bool = false
var _clearance_throttle: float = 0.0
var _clearance_steer: float = 0.0
var _clearance_handbrake: bool = false
var _driver: CharacterBody3D = null
var _forward_speed: float = 0.0
var _prev_forward_speed: float = 0.0
var _longitudinal_accel: float = 0.0
var _reverse_hold_timer: float = 0.0
var _hud_is_reverse: bool = false
var _hud_handbrake_active: bool = false
var _steer_angle: float = 0.0
var _yaw_rate: float = 0.0
var _wheel_spin: float = 0.0
var horn_node: StreetHorn = null
var camera_mode_idx: int = CameraMode.CHASE_STANDARD
var _orbit_yaw_offset: float = 0.0
var _orbit_pitch: float = -0.18
var _chase_world_yaw: float = 0.0
var _prev_car_yaw: float = 0.0
var _current_spring_len: float = BASE_SPRING_LENGTH
var _wall_blocked_normal: Vector3 = Vector3.ZERO
var _mouse_look_idle_time: float = 99.0
var _last_toggle_time: float = -10.0
var _gravity: float = ProjectSettings.get_setting("physics/3d/default_gravity", 9.8)
var _tail_mat: StandardMaterial3D = null
var _headlight_mats: Array[StandardMaterial3D] = []
var _paint_mat: StandardMaterial3D = null
var _has_explicit_definition_call: bool = false
var _last_lights_occupied: int = -1
var _last_lights_braking: int = -1
var _night_factor: float = 0.0
var _last_night_bucket: int = -1
var _collision_debounce: Dictionary = {} # instance_id -> last_sec
var _collision_sim_time: float = 0.0
var _impact_recovery_timer: float = 0.0
var _impact_push_vel: Vector3 = Vector3.ZERO
var _impact_yaw_vel: float = 0.0
var _ground_ray_query: PhysicsRayQueryParameters3D = null
var _cam_ray_query: PhysicsRayQueryParameters3D = null
var _ray_excl: Array[RID] = []


func _exit_tree() -> void:
	_ground_ray_query = null
	_cam_ray_query = null
	_ray_excl.clear()
	_headlight_mats.clear()
	_tail_mat = null
	_paint_mat = null


func _ready() -> void:
	add_to_group("vehicle")
	_setup_inputs()
	floor_snap_length = 0.35
	floor_max_angle = deg_to_rad(30.0)
	_chase_world_yaw = rotation.y
	_prev_car_yaw = rotation.y

	if cam_spring:
		cam_spring.add_excluded_object(get_rid())
		if cam_spring.shape == null:
			var cam_sphere := SphereShape3D.new()
			cam_sphere.radius = CAMERA_SPHERE_RADIUS
			cam_spring.shape = cam_sphere
		cam_spring.spring_length = BASE_SPRING_LENGTH
	if cam:
		cam.current = false

	for door in [door_left, door_right]:
		if door:
			door.prompt_text = "Enter Vehicle"
			if not door.interacted.is_connected(_on_door_interacted):
				door.interacted.connect(_on_door_interacted)

	if tail_light_mesh and tail_light_mesh.get_active_material(0):
		_tail_mat = tail_light_mesh.get_active_material(0).duplicate() as StandardMaterial3D
		tail_light_mesh.material_override = _tail_mat

	_headlight_mats.clear()
	for hm in [head_light_l_mesh, head_light_r_mesh]:
		if hm:
			var hmat := hm.material_override as StandardMaterial3D
			if not hmat and hm.get_active_material(0):
				hmat = hm.get_active_material(0).duplicate() as StandardMaterial3D
				hm.material_override = hmat
			if hmat:
				_headlight_mats.append(hmat)

	_ray_excl = [get_rid()]
	_ground_ray_query = PhysicsRayQueryParameters3D.new()
	_ground_ray_query.collision_mask = 1
	_ground_ray_query.exclude = _ray_excl
	_cam_ray_query = PhysicsRayQueryParameters3D.new()
	_cam_ray_query.collision_mask = 1
	_cam_ray_query.exclude = _ray_excl

	if not ai_controlled and not showcase_mode:
		horn_node = StreetHorn.new()
		add_child(horn_node)

	if _has_explicit_definition_call:
		_apply_body_paint_color()
	elif vehicle_definition != null:
		apply_vehicle_definition(vehicle_definition, body_paint_color.r < 0.0)
	else:
		_apply_body_paint_color()
	if showcase_mode:
		_apply_showcase_state()
	elif ai_controlled:
		set_ai_controlled(true)

	_update_driving_hud()
	_update_lights(false)


func apply_vehicle_definition(definition: VehicleDefinition, apply_default_paint: bool = true) -> bool:
	if definition == null or not definition.is_valid_definition():
		push_warning("[StreetVehicle] Ignored null or invalid VehicleDefinition.")
		return false
	vehicle_definition = definition
	_has_explicit_definition_call = true
	max_forward_speed = definition.max_forward_speed
	max_reverse_speed = definition.max_reverse_speed
	accel_rate = definition.accel_rate
	reverse_accel_rate = definition.reverse_accel_rate
	brake_rate = definition.brake_rate
	handbrake_rate = definition.handbrake_rate
	coast_drag = definition.coast_drag
	max_steer_rad = definition.max_steer_rad
	steer_speed = definition.steer_speed
	steer_return_speed = definition.steer_return_speed
	turn_response = definition.turn_response
	high_speed_turn_response = definition.high_speed_turn_response
	yaw_damping = definition.yaw_damping
	handbrake_turn_boost = definition.handbrake_turn_boost
	lateral_grip = definition.lateral_grip
	handbrake_lateral_grip = definition.handbrake_lateral_grip
	reverse_engage_delay = definition.reverse_engage_delay
	max_exit_speed = definition.max_exit_speed
	if apply_default_paint:
		body_paint_color = definition.default_paint_color
	if is_node_ready():
		_apply_body_paint_color()
	return true


func apply_paint_color(color: Color) -> void:
	body_paint_color = color
	if is_node_ready():
		_apply_body_paint_color()


## Returns the active chase camera preset dictionary.
func get_active_camera_preset() -> Dictionary:
	return CAMERA_PRESETS[posmod(camera_mode_idx, CAMERA_PRESETS.size())]


func get_camera_mode() -> int:
	return camera_mode_idx


func get_camera_mode_name() -> String:
	return String(get_active_camera_preset()["name"])


## Selects a rear-facing chase camera preset without snapping camera transforms.
func set_camera_mode(idx: int) -> void:
	var next_idx := posmod(idx, CAMERA_PRESETS.size())
	if next_idx == camera_mode_idx:
		return
	camera_mode_idx = next_idx
	var preset := CAMERA_PRESETS[camera_mode_idx]
	if _mouse_look_idle_time > 0.5:
		_orbit_pitch = float(preset["base_pitch"])
	camera_mode_changed.emit(camera_mode_idx, String(preset["name"]))


## Cycles Standard -> Close -> Wide -> Standard smoothly.
func cycle_camera_mode() -> void:
	set_camera_mode(camera_mode_idx + 1)


## Resets chase-camera orbit, pitch, idle timer, spring length, and pivot alignment
## while preserving the currently selected camera mode.
func reset_chase_orbit() -> void:
	var preset := get_active_camera_preset()
	var target_len := float(preset["spring_length"])
	_orbit_yaw_offset = 0.0
	_orbit_pitch = float(preset["base_pitch"])
	_chase_world_yaw = rotation.y
	_prev_car_yaw = rotation.y
	_mouse_look_idle_time = 99.0
	_current_spring_len = target_len
	if cam_spring:
		cam_spring.spring_length = target_len
	if cam_pivot:
		cam_pivot.rotation = Vector3(_orbit_pitch, 0.0, 0.0)


## Safely teleports vehicle and resets residual motion, steering, and chase-camera state.
func reset_motion_and_camera_at(xf: Transform3D) -> void:
	global_transform = xf
	velocity = Vector3.ZERO
	_forward_speed = 0.0
	_prev_forward_speed = 0.0
	_longitudinal_accel = 0.0
	_reverse_hold_timer = 0.0
	_steer_angle = 0.0
	_yaw_rate = 0.0
	_wheel_spin = 0.0
	reset_chase_orbit()
	_clearance_override_active = false
	_clearance_throttle = 0.0
	_clearance_steer = 0.0
	_clearance_handbrake = false
	_impact_recovery_timer = 0.0
	_impact_push_vel = Vector3.ZERO
	_impact_yaw_vel = 0.0
	_collision_debounce.clear()
	if ai_controlled:
		set_ai_inputs(0.0, 0.0, true)


func is_showcase_mode() -> bool:
	return showcase_mode


func set_showcase_mode(enabled: bool) -> void:
	if showcase_mode == enabled:
		if is_node_ready():
			_apply_showcase_state()
		return
	showcase_mode = enabled
	if is_node_ready():
		_apply_showcase_state()


func _apply_showcase_state() -> void:
	if showcase_mode:
		ai_controlled = false
		is_occupied = false
		_driver = null
		race_controls_locked = false
		_forward_speed = 0.0
		_prev_forward_speed = 0.0
		_steer_angle = 0.0
		_yaw_rate = 0.0
		velocity = Vector3.ZERO
		set_physics_process(false)
		set_process_unhandled_input(false)
		for door in [door_left, door_right]:
			if door:
				door.prompt_text = ""
				door.monitoring = false
				door.monitorable = false
				door.collision_layer = 0
		if cam:
			cam.current = false
		if drive_hud:
			if drive_hud.has_method("set_active"):
				drive_hud.set_active(false)
			drive_hud.visible = false
		if horn_node:
			horn_node.set_honk_pressed(false)
			horn_node.set_process(false)
		_last_lights_occupied = -1
		_last_lights_braking = -1
		_update_lights(false)
	else:
		set_physics_process(true)
		set_process_unhandled_input(true)
		if not ai_controlled:
			for door in [door_left, door_right]:
				if door:
					door.prompt_text = "Enter Vehicle"
					door.monitoring = true
					door.monitorable = true
					door.collision_layer = 2
			if horn_node == null:
				horn_node = StreetHorn.new()
				add_child(horn_node)
			else:
				horn_node.set_process(true)
		_update_driving_hud()
		_update_lights(false)


func _apply_body_paint_color() -> void:
	if body_paint_color.r < 0.0 or not chassis_visual:
		return
	var lower := chassis_visual.get_node_or_null("LowerHull") as MeshInstance3D
	if not lower:
		return
	if _paint_mat == null:
		var base_mat := lower.get_active_material(0)
		if not base_mat:
			return
		_paint_mat = base_mat.duplicate() as StandardMaterial3D
		if not _paint_mat:
			return
	_paint_mat.albedo_color = body_paint_color
	for part_name in ["LowerHull", "HoodSlope", "TrunkDeck", "B_Pillar", "CabinRoof"]:
		var mi := chassis_visual.get_node_or_null(part_name) as MeshInstance3D
		if mi:
			mi.material_override = _paint_mat
	for child in chassis_visual.get_children():
		if child is MeshInstance3D and child.is_in_group("vehicle_paint_part"):
			(child as MeshInstance3D).material_override = _paint_mat


func set_ai_controlled(enabled: bool) -> void:
	if showcase_mode and enabled:
		return
	ai_controlled = enabled
	if ai_controlled:
		is_occupied = false
		_driver = null
		for door in [door_left, door_right]:
			if door:
				door.prompt_text = ""
				door.monitoring = false
				door.collision_layer = 0
		if cam:
			cam.current = false
		if drive_hud:
			if drive_hud.has_method("set_active"):
				drive_hud.set_active(false)
			drive_hud.visible = false
		_update_lights(false)


func set_ai_inputs(throttle: float, steer_in: float, handbrake: bool) -> void:
	_ai_throttle = clampf(throttle, -1.0, 1.0)
	_ai_steer_in = clampf(steer_in, -1.0, 1.0)
	_ai_handbrake = handbrake


## Post-finish cooldown/clearance override used solely by RaceManager to glide a finished
## vehicle safely past the Start/Finish gate without unlocking player controls.
func set_finish_clearance_inputs(enabled: bool, throttle: float = 0.0, steer_in: float = 0.0, handbrake: bool = false) -> void:
	_clearance_override_active = enabled
	_clearance_throttle = clampf(throttle, -1.0, 1.0)
	_clearance_steer = clampf(steer_in, -1.0, 1.0)
	_clearance_handbrake = handbrake


func is_finish_clearance_active() -> bool:
	return _clearance_override_active


func _setup_inputs() -> void:
	StreetInput.ensure_actions(StreetSettings.horn_joy_button)


func _on_door_interacted(by: Node) -> void:
	if showcase_mode:
		return
	var now := Time.get_ticks_msec() / 1000.0
	if now - _last_toggle_time < INTERACT_COOLDOWN:
		return
	if is_occupied or not (by is CharacterBody3D):
		return
	enter_vehicle(by as CharacterBody3D)


func _unhandled_input(event: InputEvent) -> void:
	if showcase_mode or ai_controlled or not is_occupied or not is_inside_tree() or get_tree().paused:
		return

	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		if Input.mouse_mode == Input.MOUSE_MODE_VISIBLE:
			Input.mouse_mode = Input.MOUSE_MODE_CAPTURED

	if event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		var eff_sens := StreetSettings.get_effective_mouse_sens(camera_mouse_sens)
		_orbit_yaw_offset = wrapf(_orbit_yaw_offset - event.relative.x * eff_sens, -PI, PI)
		_orbit_pitch = clampf(_orbit_pitch - event.relative.y * eff_sens, deg_to_rad(-34.0), deg_to_rad(6.0))
		_mouse_look_idle_time = 0.0

	if event is InputEventKey:
		var kev := event as InputEventKey
		if kev.pressed and not kev.echo and kev.keycode == KEY_C:
			cycle_camera_mode()
			get_viewport().set_input_as_handled()
			return

	if event.is_action_pressed("interact"):
		if race_controls_locked:
			get_viewport().set_input_as_handled()
			return
		var now := Time.get_ticks_msec() / 1000.0
		if now - _last_toggle_time >= INTERACT_COOLDOWN:
			attempt_exit()
			get_viewport().set_input_as_handled()


func enter_vehicle(player: CharacterBody3D) -> void:
	if showcase_mode or ai_controlled or is_occupied or not player:
		return
	_last_toggle_time = Time.get_ticks_msec() / 1000.0
	_driver = player
	is_occupied = true
	reset_chase_orbit()
	_hud_is_reverse = false
	_hud_handbrake_active = false

	if cam_spring:
		cam_spring.add_excluded_object(player.get_rid())
	_ray_excl = [get_rid(), player.get_rid()]
	_cam_ray_query.exclude = _ray_excl
	_ground_ray_query.exclude = _ray_excl

	if player.has_method("set_vehicle_mode"):
		player.set_vehicle_mode(true)
	else:
		player.set_player_control_enabled(false)
		player.visible = false

	for door in [door_left, door_right]:
		if door:
			door.prompt_text = ""

	if cam:
		cam.make_current()

	_update_driving_hud()
	_update_lights(false)
	driver_entered.emit(_driver)


func attempt_exit() -> bool:
	if not is_occupied or not _driver:
		return false
	if absf(_forward_speed) > max_exit_speed:
		notice_requested.emit("Slow down before exiting the vehicle.")
		return false
	var exit_xform := _find_safe_exit_transform()
	if exit_xform == Transform3D.IDENTITY:
		notice_requested.emit("Exit blocked — move to clearer space.")
		return false
	_exit_vehicle_at(exit_xform)
	return true


func _exit_vehicle_at(exit_xform: Transform3D) -> void:
	var now := Time.get_ticks_msec() / 1000.0
	_last_toggle_time = now
	is_occupied = false
	if not ai_controlled and not showcase_mode:
		StreetInput.release_all_virtual_controls()
	_steer_angle = 0.0
	_yaw_rate = 0.0
	_forward_speed = 0.0
	velocity = Vector3.ZERO
	if horn_node:
		horn_node.set_honk_pressed(false)

	var driver := _driver
	_driver = null
	_ray_excl = [get_rid()]
	_cam_ray_query.exclude = _ray_excl
	_ground_ray_query.exclude = _ray_excl

	if driver:
		add_collision_exception_with(driver)
		driver.global_position = exit_xform.origin
		driver.velocity = Vector3.ZERO
		if "_last_interact_time" in driver:
			driver._last_interact_time = now
		if driver.has_method("set_vehicle_mode"):
			driver.set_vehicle_mode(false)
		else:
			driver.visible = true
			driver.set_player_control_enabled(true)

		if is_inside_tree():
			var d_ref := driver
			get_tree().create_timer(0.25).timeout.connect(func():
				if is_instance_valid(self) and is_instance_valid(d_ref):
					remove_collision_exception_with(d_ref)
			)

		var p_model := driver.get_node_or_null("Model") as Node3D
		if p_model:
			p_model.rotation.y = rotation.y
		var p_pivot := driver.get_node_or_null("CameraPivot") as Node3D
		if p_pivot:
			p_pivot.rotation = Vector3(-0.08, _chase_world_yaw + _orbit_yaw_offset, 0.0)
		var p_cam := driver.get_node_or_null("CameraPivot/SpringArm3D/Camera3D") as Camera3D
		if p_cam:
			p_cam.make_current()

	for door in [door_left, door_right]:
		if door:
			door.prompt_text = "Enter Vehicle"

	_update_driving_hud()
	_update_lights(false)
	driver_exited.emit(driver)


func _find_safe_exit_transform() -> Transform3D:
	if not is_inside_tree() or not get_world_3d():
		return Transform3D(Basis.IDENTITY, global_position + Vector3(-1.55, 0.9, 0.0))

	var space := get_world_3d().direct_space_state
	var candidates := [
		Vector3(-1.65, 0.2, 0.0),
		Vector3(1.65, 0.2, 0.0),
		Vector3(-1.65, 0.2, 1.3),
		Vector3(1.65, 0.2, 1.3),
		Vector3(0.0, 0.2, 3.1),
		Vector3(0.0, 0.2, -3.1),
	]
	var cap := CapsuleShape3D.new()
	cap.radius = 0.40
	cap.height = 1.62
	var excl: Array[RID] = [get_rid()]
	if _driver:
		excl.append(_driver.get_rid())

	for local_off: Vector3 in candidates:
		var world_xy := to_global(local_off)
		var q_floor := PhysicsRayQueryParameters3D.create(
			Vector3(world_xy.x, global_position.y + 1.6, world_xy.z),
			Vector3(world_xy.x, global_position.y - 2.0, world_xy.z)
		)
		q_floor.collision_mask = 1
		q_floor.exclude = excl
		var floor_hit := space.intersect_ray(q_floor)
		if floor_hit.is_empty():
			continue
		var feet_y: float = floor_hit.position.y
		if absf(feet_y - global_position.y) > 0.65:
			continue
		var capsule_pos := Vector3(world_xy.x, feet_y + 0.95, world_xy.z)
		var shape_q := PhysicsShapeQueryParameters3D.new()
		shape_q.shape = cap
		shape_q.transform = Transform3D(Basis.IDENTITY, capsule_pos)
		shape_q.collision_mask = 1
		shape_q.exclude = excl
		if space.intersect_shape(shape_q, 1).is_empty():
			return Transform3D(Basis.IDENTITY, capsule_pos)

	return Transform3D.IDENTITY


func _physics_process(delta: float) -> void:
	if showcase_mode:
		return
	_apply_grounding_gravity(delta)
	var paused := is_inside_tree() and get_tree().paused
	var braking_visual := false
	var prev_speed := _forward_speed
	var active_grip := lateral_grip
	_hud_handbrake_active = false

	if not ai_controlled:
		StreetInput.prune_stale_virtual_sources()

	var has_driver := is_occupied or ai_controlled
	if horn_node:
		var honk_now := is_occupied and not ai_controlled and not paused and StreetInput.is_horn_pressed()
		horn_node.set_honk_pressed(honk_now)

	var use_clearance := _clearance_override_active and not paused
	if (has_driver and not paused and not race_controls_locked) or use_clearance:
		var throttle: float = _clearance_throttle if use_clearance else (_ai_throttle if ai_controlled else StreetInput.get_vehicle_throttle())
		var steer_in: float = _clearance_steer if use_clearance else (_ai_steer_in if ai_controlled else StreetInput.get_vehicle_steer())
		var handbrake: bool = _clearance_handbrake if use_clearance else (_ai_handbrake if ai_controlled else StreetInput.is_handbrake_pressed())
		_hud_handbrake_active = handbrake

		var speed_ratio := clampf(absf(_forward_speed) / maxf(max_forward_speed, 0.01), 0.0, 1.0)
		var shaped_steer := signf(steer_in) * pow(absf(steer_in), 1.25) if (not ai_controlled and not use_clearance) else steer_in
		var speed_steer_cap := lerpf(1.0, 0.42, pow(speed_ratio, 0.85))
		var target_steer := shaped_steer * max_steer_rad * speed_steer_cap
		var active_steer_rate := lerpf(steer_speed, 5.2, speed_ratio) if absf(steer_in) > 0.03 else steer_return_speed
		_steer_angle = lerpf(_steer_angle, target_steer, 1.0 - exp(-active_steer_rate * delta))

		if handbrake:
			_forward_speed = move_toward(_forward_speed, 0.0, handbrake_rate * delta)
			braking_visual = true
			active_grip = handbrake_lateral_grip
			_hud_is_reverse = _forward_speed < -0.15
		elif throttle > 0.05:
			_reverse_hold_timer = 0.0
			if _forward_speed < -0.35:
				_forward_speed = move_toward(_forward_speed, 0.0, brake_rate * delta)
				braking_visual = true
				_hud_is_reverse = true
			else:
				_hud_is_reverse = false
				var fwd_ratio := clampf(maxf(_forward_speed, 0.0) / maxf(max_forward_speed, 0.01), 0.0, 1.0)
				var torque_mult := lerpf(1.25, 0.65, pow(fwd_ratio, 0.85))
				_forward_speed = move_toward(_forward_speed, throttle * max_forward_speed, accel_rate * torque_mult * delta)
		elif throttle < -0.05:
			if _forward_speed > 0.35:
				_forward_speed = move_toward(_forward_speed, 0.0, brake_rate * delta)
				_reverse_hold_timer = reverse_engage_delay
				braking_visual = true
				_hud_is_reverse = false
			elif _reverse_hold_timer > 0.0:
				_forward_speed = 0.0
				_reverse_hold_timer = maxf(0.0, _reverse_hold_timer - delta)
				braking_visual = true
				_hud_is_reverse = false
			else:
				_forward_speed = move_toward(_forward_speed, throttle * max_reverse_speed, reverse_accel_rate * delta)
				braking_visual = true
				_hud_is_reverse = true
		else:
			_reverse_hold_timer = 0.0
			_forward_speed = move_toward(_forward_speed, 0.0, coast_drag * delta)
			_hud_is_reverse = _forward_speed < -0.15

		if throttle >= -0.05 and absf(_forward_speed) > 10.0 and absf(_steer_angle) > 0.14:
			_forward_speed = move_toward(_forward_speed, 0.0, (absf(_steer_angle) / maxf(max_steer_rad, 0.01)) * speed_ratio * 1.15 * delta)

		var target_yaw_rate := 0.0
		if absf(_forward_speed) > 0.25:
			var speed_factor := clampf(absf(_forward_speed) / 3.8, 0.0, 1.0)
			var max_yaw := lerpf(turn_response, high_speed_turn_response, pow(speed_ratio, 0.85))
			var hb_mult := handbrake_turn_boost if (handbrake and absf(_forward_speed) > 4.0) else 1.0
			var reverse_sign := 1.0 if _forward_speed >= 0.0 else -1.0
			var eff_cap := max_steer_rad * speed_steer_cap
			var steer_norm := clampf(_steer_angle / maxf(eff_cap, 0.01), -1.0, 1.0)
			target_yaw_rate = steer_norm * max_yaw * speed_factor * hb_mult * reverse_sign
		elif _wall_blocked_normal != Vector3.ZERO and absf(steer_in) > 0.1 and absf(throttle) > 0.05:
			target_yaw_rate = steer_in * 0.75 * (1.0 if throttle >= 0.0 else -1.0)

		var yaw_blend := 1.0 - exp(-(yaw_damping if absf(target_yaw_rate) > 0.01 else yaw_damping * 1.35) * delta)
		_yaw_rate = lerpf(_yaw_rate, target_yaw_rate, yaw_blend)
		rotation.y += _yaw_rate * delta
	else:
		_reverse_hold_timer = 0.0
		_steer_angle = lerpf(_steer_angle, 0.0, 1.0 - exp(-steer_return_speed * delta))
		_yaw_rate = lerpf(_yaw_rate, 0.0, 1.0 - exp(-yaw_damping * 1.5 * delta))
		_forward_speed = move_toward(_forward_speed, 0.0, handbrake_rate * 0.65 * delta)
		if has_driver and race_controls_locked:
			_forward_speed = 0.0
			_hud_handbrake_active = true
			braking_visual = true

	_impact_recovery_timer = maxf(0.0, _impact_recovery_timer - delta)
	_impact_push_vel = _impact_push_vel.move_toward(Vector3.ZERO, 9.5 * delta)
	_impact_yaw_vel = move_toward(_impact_yaw_vel, 0.0, 4.2 * delta)
	if absf(_impact_yaw_vel) > 0.001 and not paused:
		rotation.y += _impact_yaw_vel * delta

	var forward_dir := -transform.basis.z
	var blended_horiz := Vector3(velocity.x, 0.0, velocity.z).lerp(forward_dir * _forward_speed, 1.0 - exp(-active_grip * delta))
	if _wall_blocked_normal != Vector3.ZERO and has_driver and not paused and not race_controls_locked:
		blended_horiz += _wall_blocked_normal * 0.75
	if not paused and _impact_push_vel.length_squared() > 0.0001:
		blended_horiz += _impact_push_vel
	velocity.x = blended_horiz.x
	velocity.z = blended_horiz.z

	_try_curb_step_up(delta)
	move_and_slide()

	_wall_blocked_normal = Vector3.ZERO
	_collision_sim_time += delta
	var col_count := get_slide_collision_count()
	if col_count > 0:
		var wall_n_sum := Vector3.ZERO
		var hit_vehicle := false
		for i in range(col_count):
			var col := get_slide_collision(i)
			var n := col.get_normal()
			if absf(n.y) >= 0.5:
				continue
			var n_xz := Vector3(n.x, 0.0, n.z).normalized() if (n.x * n.x + n.z * n.z) > 0.0001 else Vector3.ZERO
			if n_xz == Vector3.ZERO:
				continue
			wall_n_sum += n_xz
			var collider := col.get_collider()
			var is_traffic := collider != null and (collider is Node) and (collider as Node).is_in_group("traffic_vehicle")
			var is_other_car := collider != null and (collider is Node) and (collider as Node).is_in_group("vehicle")
			var is_veh := is_traffic or is_other_car
			if is_veh:
				hit_vehicle = true
			var other_vel := Vector3.ZERO
			if collider is CharacterBody3D:
				other_vel = (collider as CharacterBody3D).velocity
			var rel_v := Vector3(velocity.x - other_vel.x, 0.0, velocity.z - other_vel.z)
			var closing_spd := maxf(0.0, -rel_v.dot(n_xz))
			if closing_spd < 0.8:
				closing_spd = maxf(0.0, -(forward_dir * _forward_speed - other_vel).dot(n_xz))
			var cid := collider.get_instance_id() if collider != null else 0
			var last_hit_t := float(_collision_debounce.get(cid, -10.0))
			if (_collision_sim_time - last_hit_t) >= IMPACT_DEBOUNCE_SEC and (closing_spd >= 1.2 or is_veh):
				_collision_debounce[cid] = _collision_sim_time
				if is_veh:
					_apply_fair_vehicle_impact(n_xz, forward_dir, closing_spd)
					if is_other_car and collider is StreetVehicle and collider != self:
						(collider as StreetVehicle).apply_external_impact(-n_xz, closing_spd, self)
				collision_impact.emit(collider, closing_spd, n_xz, not is_veh)
		if wall_n_sum.length_squared() > 0.001:
			_wall_blocked_normal = wall_n_sum.normalized()
		if not hit_vehicle:
			var post_fwd := Vector2(velocity.x, velocity.z).dot(Vector2(forward_dir.x, forward_dir.z))
			if absf(post_fwd) < absf(_forward_speed) * 0.85:
				_forward_speed = post_fwd
		if _collision_debounce.size() > 32:
			_prune_collision_debounce()

	_longitudinal_accel = lerpf(_longitudinal_accel, (_forward_speed - prev_speed) / maxf(delta, 0.001), clampf(10.0 * delta, 0.0, 1.0))
	_prev_forward_speed = _forward_speed

	if is_occupied and _driver and is_instance_valid(_driver):
		_driver.global_position = global_position + Vector3(0.0, 0.75, 0.0)

	_update_visual_rig(delta, braking_visual)
	if not ai_controlled:
		_update_camera(delta)
		_update_driving_hud()


func _apply_grounding_gravity(delta: float) -> void:
	if is_on_floor():
		velocity.y = 0.0
		return
	if is_inside_tree() and get_world_3d():
		var space := get_world_3d().direct_space_state
		_ground_ray_query.from = global_position + Vector3(0.0, 0.8, 0.0)
		_ground_ray_query.to = global_position + Vector3(0.0, -3.0, 0.0)
		var hit := space.intersect_ray(_ground_ray_query)
		if hit.is_empty():
			velocity.y = 0.0
			return
		var surface_y: float = hit.position.y
		if global_position.y < surface_y - 0.08:
			global_position.y = surface_y + 0.01
			velocity.y = 0.0
			return
	velocity.y -= _gravity * delta


func _try_curb_step_up(delta: float) -> void:
	var horiz := Vector3(velocity.x, 0.0, velocity.z)
	if not is_on_floor() or horiz.length_squared() < 0.02:
		return
	var step_dist := horiz * delta
	if test_move(global_transform, step_dist):
		var up_xf := global_transform.translated(Vector3(0.0, CURB_STEP_HEIGHT, 0.0))
		if not test_move(up_xf, step_dist):
			var down_col := KinematicCollision3D.new()
			if test_move(up_xf.translated(step_dist), Vector3(0.0, -CURB_STEP_HEIGHT, 0.0), down_col):
				var new_y := up_xf.origin.y + down_col.get_travel().y
				if new_y > global_position.y:
					global_position.y = new_y


func _update_visual_rig(delta: float, braking: bool) -> void:
	if wheel_fl_pivot:
		wheel_fl_pivot.rotation.y = _steer_angle
	if wheel_fr_pivot:
		wheel_fr_pivot.rotation.y = _steer_angle
	_wheel_spin = wrapf(_wheel_spin - (_forward_speed / WHEEL_RADIUS) * delta, -TAU, TAU)
	for w in [wheel_fl, wheel_fr, wheel_rl, wheel_rr]:
		if w:
			w.rotation.x = _wheel_spin
	if chassis_visual:
		var accel_pitch := clampf((_longitudinal_accel / 18.0) * 0.024, -0.028, 0.022)
		if braking and absf(_forward_speed) < 0.35:
			accel_pitch = 0.0
		var turn_roll := (_steer_angle / maxf(max_steer_rad, 0.01)) * clampf(_forward_speed / 12.0, -1.0, 1.0) * 0.028
		chassis_visual.rotation.x = lerpf(chassis_visual.rotation.x, accel_pitch, clampf(9.0 * delta, 0.0, 1.0))
		chassis_visual.rotation.z = lerpf(chassis_visual.rotation.z, turn_roll, clampf(9.0 * delta, 0.0, 1.0))
	_update_lights(braking)


func set_night_factor(factor: float) -> void:
	_night_factor = clampf(factor, 0.0, 1.0)
	_last_night_bucket = -1
	_update_lights(_hud_handbrake_active)


func get_night_factor() -> float:
	return _night_factor


func is_impact_recovering() -> bool:
	return _impact_recovery_timer > 0.01


func get_impact_recovery_timer() -> float:
	return _impact_recovery_timer


## Symmetric vehicle-to-vehicle impact response (player <-> AI, AI <-> AI).
## Strictly horizontal, clamped, debounced per actor, and low restitution.
func apply_external_impact(contact_normal_xz: Vector3, closing_spd: float, from_vehicle: Object = null) -> bool:
	var n_xz := Vector3(contact_normal_xz.x, 0.0, contact_normal_xz.z)
	if n_xz.length_squared() < 0.0001:
		return false
	n_xz = n_xz.normalized()
	var cid := from_vehicle.get_instance_id() if from_vehicle != null else 0
	var last_hit_t := float(_collision_debounce.get(cid, -10.0))
	if (_collision_sim_time - last_hit_t) < IMPACT_DEBOUNCE_SEC:
		return false
	_collision_debounce[cid] = _collision_sim_time

	var forward_dir := -transform.basis.z
	forward_dir.y = 0.0
	if forward_dir.length_squared() < 0.0001:
		forward_dir = Vector3.FORWARD
	else:
		forward_dir = forward_dir.normalized()

	var clamped_closing := clampf(closing_spd, 0.0, 42.0)
	var align := absf(forward_dir.dot(n_xz))
	var fwd_dot := n_xz.dot(forward_dir)
	if align > 0.72 and fwd_dot > 0.35:
		# Rear-ended: pushed forward modestly (never stopped dead)
		var boost := minf(clamped_closing * 0.28, 5.5)
		_forward_speed = minf(_forward_speed + boost, max_forward_speed * 1.04)
	else:
		_apply_fair_vehicle_impact(n_xz, forward_dir, clamped_closing)

	var push_mag := clampf(clamped_closing * 0.20, 0.4, IMPACT_MAX_PUSH_MPS)
	_impact_push_vel = n_xz * push_mag
	_impact_push_vel.y = 0.0
	var side_sign := 1.0 if (forward_dir.cross(n_xz).y >= 0.0) else -1.0
	_impact_yaw_vel = clampf(side_sign * clamped_closing * 0.025 * (1.0 - align * 0.5), -IMPACT_MAX_YAW_RAD_S, IMPACT_MAX_YAW_RAD_S)
	if ai_controlled:
		var sev := clampf(clamped_closing / 22.0, 0.0, 1.0)
		_impact_recovery_timer = maxf(_impact_recovery_timer, lerpf(0.28, IMPACT_RECOVERY_MAX_SEC, sev))
	collision_impact.emit(from_vehicle, clamped_closing, n_xz, false)
	return true


func _apply_fair_vehicle_impact(contact_normal_xz: Vector3, forward_dir: Vector3, closing_spd: float) -> void:
	# Classify angle: 1.0 = head-on, 0.0 = pure sideswipe
	var clamped_closing := clampf(closing_spd, 0.0, 42.0)
	var align := absf(forward_dir.dot(contact_normal_xz))
	var retain := 0.90
	if align > 0.72:
		# Head-on / rear-end: significant but controlled speed loss (never instant zero)
		var severity := clampf(clamped_closing / 24.0, 0.0, 1.0)
		retain = lerpf(0.62, 0.36, severity)
	elif align > 0.35:
		# Angled impact
		var severity := clampf(clamped_closing / 24.0, 0.0, 1.0)
		retain = lerpf(0.80, 0.56, severity)
	else:
		# Sideswipe / scrape: keep control & most speed
		retain = lerpf(0.94, 0.84, clampf(clamped_closing / 20.0, 0.0, 1.0))
	_forward_speed *= retain
	# Gentle lateral nudge away from vehicle (low restitution, no pinball bouncing)
	var push := contact_normal_xz * minf(clamped_closing * 0.16, 2.8)
	_impact_push_vel = Vector3(push.x, 0.0, push.z)
	velocity.x = forward_dir.x * _forward_speed + push.x
	velocity.z = forward_dir.z * _forward_speed + push.z


## Backward-compatible alias for existing H6 unit tests.
func _apply_fair_traffic_impact(contact_normal_xz: Vector3, forward_dir: Vector3, closing_spd: float) -> void:
	_apply_fair_vehicle_impact(contact_normal_xz, forward_dir, closing_spd)


func _prune_collision_debounce() -> void:
	var stale: Array = []
	for k in _collision_debounce:
		if (_collision_sim_time - float(_collision_debounce[k])) > 1.5:
			stale.append(k)
	for k in stale:
		_collision_debounce.erase(k)


func _update_lights(braking: bool) -> void:
	var active_veh := is_occupied or ai_controlled
	var occ_int := 1 if active_veh else 0
	var brk_int := 1 if braking else 0
	var night_bucket := 0 if _night_factor <= 0.2 else (1 if _night_factor <= 0.7 else 2)
	if occ_int == _last_lights_occupied and brk_int == _last_lights_braking and night_bucket == _last_night_bucket:
		return
	_last_lights_occupied = occ_int
	_last_lights_braking = brk_int
	_last_night_bucket = night_bucket

	var is_dark := _night_factor > 0.2
	if _tail_mat:
		if braking and active_veh:
			_tail_mat.emission_enabled = true
			_tail_mat.emission_energy_multiplier = 2.8 if is_dark else 2.4
		elif active_veh and is_dark:
			_tail_mat.emission_enabled = true
			_tail_mat.emission_energy_multiplier = lerpf(0.55, 1.1, _night_factor)
		elif is_dark:
			_tail_mat.emission_enabled = true
			_tail_mat.emission_energy_multiplier = 0.3 * _night_factor
		else:
			_tail_mat.emission_enabled = false
			_tail_mat.emission_energy_multiplier = 0.0

	for hmat in _headlight_mats:
		if active_veh and is_dark:
			hmat.emission_enabled = true
			hmat.emission_energy_multiplier = lerpf(0.85, 1.9, _night_factor)
		else:
			hmat.emission_enabled = false
			hmat.emission_energy_multiplier = 0.0

	var spot_on := is_occupied and not ai_controlled and is_dark
	if head_light_spot:
		head_light_spot.visible = spot_on
		if spot_on:
			head_light_spot.light_energy = lerpf(1.4, 2.8, _night_factor)
	if head_light_spot_r:
		head_light_spot_r.visible = spot_on
		if spot_on:
			head_light_spot_r.light_energy = lerpf(1.4, 2.8, _night_factor)


func _update_camera(delta: float) -> void:
	if not is_occupied or not cam_pivot:
		return
	var preset := get_active_camera_preset()
	var base_pitch := float(preset["base_pitch"])
	var fov_min := float(preset["fov_min"])
	var fov_max := float(preset["fov_max"])
	if absf(_forward_speed) < 0.25 and absf(angle_difference(_prev_car_yaw, rotation.y)) > 0.55:
		_chase_world_yaw = rotation.y
	_prev_car_yaw = rotation.y
	_chase_world_yaw = lerp_angle(_chase_world_yaw, rotation.y, 1.0 - exp(-camera_follow_lerp * delta))

	_mouse_look_idle_time += delta
	if _mouse_look_idle_time > 1.35 and absf(_forward_speed) > 1.5:
		_orbit_yaw_offset = lerp_angle(_orbit_yaw_offset, 0.0, 2.4 * delta)
		_orbit_pitch = lerpf(_orbit_pitch, base_pitch, 2.4 * delta)

	cam_pivot.rotation.x = lerpf(cam_pivot.rotation.x, _orbit_pitch, 1.0 - exp(-10.0 * delta))
	cam_pivot.rotation.y = lerp_angle(cam_pivot.rotation.y, wrapf(_chase_world_yaw - rotation.y + _orbit_yaw_offset, -PI, PI), 1.0 - exp(-12.0 * delta))
	_update_camera_obstruction(delta)
	if cam:
		var target_fov := lerpf(fov_min, fov_max, clampf(absf(_forward_speed) / maxf(max_forward_speed, 0.01), 0.0, 1.0))
		cam.fov = lerpf(cam.fov, target_fov, 1.0 - exp(-4.5 * delta))


func _update_camera_obstruction(delta: float) -> void:
	if not cam_spring or not cam_pivot or not is_inside_tree() or not get_world_3d():
		return
	var desired_len := float(get_active_camera_preset()["spring_length"])
	var space := get_world_3d().direct_space_state
	var origin := cam_pivot.global_position
	var back_dir := cam_pivot.global_transform.basis.z.normalized()
	_cam_ray_query.from = origin
	_cam_ray_query.to = origin + back_dir * desired_len
	var target_len := desired_len
	var hit := space.intersect_ray(_cam_ray_query)
	if not hit.is_empty():
		target_len = clampf(origin.distance_to(hit.position as Vector3) - CAMERA_SPHERE_RADIUS, MIN_SPRING_LENGTH, desired_len)
	_current_spring_len = lerpf(_current_spring_len, target_len, 1.0 - exp(-(22.0 if target_len < _current_spring_len else 5.5) * delta))
	cam_spring.spring_length = _current_spring_len


func _update_driving_hud() -> void:
	if not drive_hud:
		return
	if ai_controlled:
		if drive_hud.visible:
			if drive_hud.has_method("set_active"):
				drive_hud.set_active(false)
			drive_hud.visible = false
		return
	if drive_hud.has_method("set_active"):
		if not is_occupied:
			drive_hud.set_active(false)
			return
		drive_hud.visible = true
	else:
		drive_hud.visible = is_occupied
		if not is_occupied:
			return
	if drive_hud.has_method("update_telemetry"):
		drive_hud.update_telemetry(Vector3(velocity.x, 0.0, velocity.z), _hud_is_reverse, _hud_handbrake_active, absf(_forward_speed) <= max_exit_speed)


func get_forward_speed() -> float:
	return _forward_speed
