## Decoupled third-person on-foot controller for Stage 1 Street City.
## Reuses locomotion, crouch, stair step-up, shoulder camera smoothing, and StreetPlayerAnimationController
## with zero dependencies on legacy detective autoloads or investigation UI.
class_name StreetPlayer
extends CharacterBody3D

const StreetSettings := preload("res://game/core/street_settings.gd")

@export var walk_speed := 2.7
@export var sprint_speed := 5.5
@export var crouch_speed := 1.65
@export var accel := 13.5
@export var decel := 16.5
@export var turn_speed := 14.0
@export var mouse_sens := 0.002

const MIN_PITCH_RAD := -0.767945
const MAX_PITCH_RAD := 0.349066
const BASE_SPRING_LENGTH := 2.6
const MIN_SPRING_LENGTH := 0.65
const BASE_SHOULDER_X := 0.45
const BASE_FOV := 70.0
const SPRINT_FOV := 73.5
const INTERACTION_COOLDOWN := 0.35

@onready var pivot: Node3D = $CameraPivot
@onready var spring: SpringArm3D = $CameraPivot/SpringArm3D
@onready var model: Node3D = $Model
@onready var interact_area: Area3D = $Model/InteractArea
@onready var prompt_label: Label = $CanvasLayer/PromptLabel
@onready var anim_controller: StreetPlayerAnimationController = get_node_or_null("AnimationController") as StreetPlayerAnimationController
@onready var body_col: CollisionShape3D = get_node_or_null("CollisionShape3D") as CollisionShape3D

var current_interactable: StreetInteractable = null
var control_enabled: bool = true
var is_crouching: bool = false
var gravity: float = ProjectSettings.get_setting("physics/3d/default_gravity", 9.8)

var _last_interact_time: float = 0.0
var _target_yaw: float = 0.0
var _target_pitch: float = 0.0
var _last_applied_rot: Vector3 = Vector3.ZERO
var _base_pivot_y: float = 0.6
var _prev_global_y: float = 0.0
var _current_shoulder_x: float = BASE_SHOULDER_X
var _sprint_weight: float = 0.0
var _prev_model_rotation_y: float = 0.0
var _angular_velocity_y: float = 0.0
var _interact_face_pos: Vector3 = Vector3.ZERO
var _interact_turn_timer: float = 0.0
var _crouch_weight: float = 0.0
var _standing_pivot_y: float = 0.6
var _standing_capsule_height: float = 2.0
var _standing_capsule_y: float = 0.0

var _ray_exclude: Array[RID] = []
var _crouch_ray_query: PhysicsRayQueryParameters3D = null
var _shoulder_ray_query: PhysicsRayQueryParameters3D = null
var _los_ray_query: PhysicsRayQueryParameters3D = null
var _step_col: KinematicCollision3D = null
var _step_down_col: KinematicCollision3D = null


func _ready() -> void:
	add_to_group("player")
	_setup_inputs()

	var parent_node := get_parent()
	if parent_node:
		var spawn := parent_node.get_node_or_null("PlayerSpawn") as Marker3D
		if spawn:
			global_transform = spawn.global_transform

	spring.add_excluded_object(get_rid())
	if spring.shape == null:
		var cam_sphere := SphereShape3D.new()
		cam_sphere.radius = 0.14
		spring.shape = cam_sphere
	spring.spring_length = BASE_SPRING_LENGTH
	var cam := spring.get_node_or_null("Camera3D") as Camera3D
	if cam:
		cam.fov = BASE_FOV
		cam.make_current()

	if DisplayServer.get_name() != "headless":
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	interact_area.collision_layer = 0
	interact_area.collision_mask = 2
	prompt_label.text = ""
	floor_snap_length = 0.3
	floor_constant_speed = true

	_base_pivot_y = pivot.position.y
	_standing_pivot_y = _base_pivot_y
	_prev_global_y = global_position.y
	if body_col:
		_standing_capsule_y = body_col.position.y
		if body_col.shape is CapsuleShape3D:
			_standing_capsule_height = (body_col.shape as CapsuleShape3D).height
	_target_pitch = clampf(pivot.rotation.x, MIN_PITCH_RAD, MAX_PITCH_RAD)
	_target_yaw = pivot.rotation.y
	pivot.rotation.x = _target_pitch
	_last_applied_rot = pivot.rotation
	_prev_model_rotation_y = model.rotation.y if model else 0.0

	_ray_exclude = [get_rid()]
	_crouch_ray_query = _make_ray_query()
	_shoulder_ray_query = _make_ray_query()
	_los_ray_query = _make_ray_query()
	_step_col = KinematicCollision3D.new()
	_step_down_col = KinematicCollision3D.new()

	if anim_controller:
		anim_controller.walk_clip_speed = walk_speed
		anim_controller.sprint_clip_speed = sprint_speed
		anim_controller.crouch_walk_clip_speed = crouch_speed
		anim_controller.setup()


func _make_ray_query() -> PhysicsRayQueryParameters3D:
	var q := PhysicsRayQueryParameters3D.new()
	q.collision_mask = 1
	q.exclude = _ray_exclude
	return q


func _setup_inputs() -> void:
	var keys := {
		"move_forward": KEY_W,
		"move_back": KEY_S,
		"move_left": KEY_A,
		"move_right": KEY_D,
		"sprint": KEY_SHIFT,
		"handbrake": KEY_SPACE,
		"interact": KEY_E,
		"crouch": KEY_CTRL,
	}
	for action in keys:
		if not InputMap.has_action(action):
			InputMap.add_action(action)
			var ev := InputEventKey.new()
			ev.physical_keycode = keys[action]
			InputMap.action_add_event(action, ev)
	if InputMap.has_action("crouch"):
		var has_c := false
		for ev in InputMap.action_get_events("crouch"):
			if ev is InputEventKey and ev.physical_keycode == KEY_C:
				has_c = true
		if not has_c:
			var ev_c := InputEventKey.new()
			ev_c.physical_keycode = KEY_C
			InputMap.action_add_event("crouch", ev_c)


func _unhandled_input(event: InputEvent) -> void:
	if not control_enabled:
		return

	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		if Input.mouse_mode == Input.MOUSE_MODE_VISIBLE and not get_tree().paused:
			Input.mouse_mode = Input.MOUSE_MODE_CAPTURED

	if event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		var eff_sens := StreetSettings.get_effective_mouse_sens(mouse_sens)
		_sync_external_pivot_rotation()
		_target_yaw -= event.relative.x * eff_sens
		_target_pitch = clampf(_target_pitch - event.relative.y * eff_sens, MIN_PITCH_RAD, MAX_PITCH_RAD)

	if event.is_action_pressed("crouch"):
		set_crouching(not is_crouching)
		get_viewport().set_input_as_handled()

	if event.is_action_pressed("interact") and current_interactable:
		var now := Time.get_ticks_msec() / 1000.0
		if now - _last_interact_time >= INTERACTION_COOLDOWN and _has_line_of_sight(current_interactable):
			_last_interact_time = now
			_interact_face_pos = current_interactable.global_position
			_interact_turn_timer = 0.28
			current_interactable.interact(self)


func set_crouching(enable: bool) -> void:
	if not enable and is_crouching and not _can_stand_up():
		return
	is_crouching = enable


func _can_stand_up() -> bool:
	if not is_inside_tree() or not get_world_3d():
		return true
	var space := get_world_3d().direct_space_state
	_crouch_ray_query.from = global_position + Vector3(0.0, 0.15, 0.0)
	_crouch_ray_query.to = global_position + Vector3(0.0, 0.92, 0.0)
	return space.intersect_ray(_crouch_ray_query).is_empty()


func _update_crouch_state(delta: float) -> void:
	var target_w := 1.0 if is_crouching else 0.0
	_crouch_weight = lerpf(_crouch_weight, target_w, 1.0 - exp(-12.0 * delta))
	_base_pivot_y = lerpf(_standing_pivot_y, 0.16, _crouch_weight)

	if body_col and body_col.shape is CapsuleShape3D:
		var cap := body_col.shape as CapsuleShape3D
		var target_h := lerpf(_standing_capsule_height, 1.25, _crouch_weight)
		cap.height = target_h
		var half_delta := (_standing_capsule_height - target_h) * 0.5 * body_col.scale.y
		body_col.position.y = _standing_capsule_y - half_delta


func set_player_control_enabled(enable: bool) -> void:
	control_enabled = enable
	if not enable:
		velocity.x = 0.0
		velocity.z = 0.0
		_sprint_weight = 0.0
		_interact_turn_timer = 0.0
		current_interactable = null
		if prompt_label:
			prompt_label.text = ""


func play_interaction_anim(kind: String = "examine") -> void:
	if anim_controller:
		anim_controller.play_interaction_anim(kind)


func set_vehicle_mode(in_vehicle: bool) -> void:
	set_player_control_enabled(not in_vehicle)
	if in_vehicle:
		is_crouching = false
		_crouch_weight = 0.0
		_update_crouch_state(1.0)
		if anim_controller:
			anim_controller.set_active_evaluation(false)
	visible = not in_vehicle
	velocity = Vector3.ZERO
	if in_vehicle:
		set_physics_process(false)
		set_process(false)
		if body_col:
			body_col.disabled = true
	else:
		_prev_global_y = global_position.y
		_current_shoulder_x = BASE_SHOULDER_X
		_sprint_weight = 0.0
		_prev_model_rotation_y = model.rotation.y if model else 0.0
		if pivot:
			pivot.position.y = _base_pivot_y
			_target_pitch = clampf(pivot.rotation.x, MIN_PITCH_RAD, MAX_PITCH_RAD)
			_target_yaw = pivot.rotation.y
			pivot.rotation.x = _target_pitch
			_last_applied_rot = pivot.rotation
		if spring:
			spring.spring_length = BASE_SPRING_LENGTH
			spring.position.x = BASE_SHOULDER_X
		if anim_controller:
			anim_controller.set_active_evaluation(true)
			anim_controller.reset_state()
		if body_col:
			body_col.set_deferred("disabled", false)
		set_physics_process.call_deferred(true)
		set_process.call_deferred(true)


func _physics_process(delta: float) -> void:
	if not is_on_floor():
		velocity.y -= gravity * delta

	_update_crouch_state(delta)

	if not control_enabled:
		velocity.x = 0.0
		velocity.z = 0.0
		move_and_slide()
		return

	if Input.is_action_pressed("sprint") and is_crouching:
		set_crouching(false)

	var input_dir := Input.get_vector("move_left", "move_right", "move_forward", "move_back")
	var dir := (Basis(Vector3.UP, pivot.global_rotation.y) * Vector3(input_dir.x, 0, input_dir.y)).normalized()
	var target_speed := crouch_speed if is_crouching else (sprint_speed if Input.is_action_pressed("sprint") else walk_speed)

	if dir != Vector3.ZERO:
		_interact_turn_timer = 0.0
		var accel_t := 1.0 - exp(-accel * delta)
		velocity.x = lerpf(velocity.x, dir.x * target_speed, accel_t)
		velocity.z = lerpf(velocity.z, dir.z * target_speed, accel_t)
		var desired_yaw := atan2(-dir.x, -dir.z)
		var yaw_gap := absf(angle_difference(model.rotation.y, desired_yaw))
		var eff_turn := turn_speed * (1.3 if yaw_gap > PI * 0.55 else 1.0)
		model.rotation.y = lerp_angle(model.rotation.y, desired_yaw, 1.0 - exp(-eff_turn * delta))
	else:
		var decel_t := 1.0 - exp(-decel * delta)
		velocity.x = lerpf(velocity.x, 0.0, decel_t)
		velocity.z = lerpf(velocity.z, 0.0, decel_t)
		if Vector2(velocity.x, velocity.z).length() < 0.03:
			velocity.x = 0.0
			velocity.z = 0.0

	var horiz_vel := Vector3(velocity.x, 0.0, velocity.z)
	if is_on_floor() and horiz_vel.length_squared() > 0.01:
		var step_check_dist := horiz_vel * delta
		if test_move(global_transform, step_check_dist, _step_col):
			var step_height := 0.25
			var up_trans := global_transform.translated(Vector3(0, step_height, 0))
			if not test_move(up_trans, step_check_dist):
				if test_move(up_trans.translated(step_check_dist), Vector3(0, -step_height, 0), _step_down_col):
					var new_y := up_trans.origin.y + _step_down_col.get_travel().y
					if new_y > global_position.y:
						global_position.y = new_y

	move_and_slide()


func _process(delta: float) -> void:
	if _interact_turn_timer > 0.0 and model:
		_interact_turn_timer = maxf(0.0, _interact_turn_timer - delta)
		var to_obj := _interact_face_pos - global_position
		to_obj.y = 0.0
		if to_obj.length_squared() > 0.0025:
			model.rotation.y = lerp_angle(model.rotation.y, atan2(-to_obj.x, -to_obj.z), 1.0 - exp(-12.0 * delta))

	if control_enabled:
		_update_interactable()
		_update_camera(delta)
	else:
		current_interactable = null
		if prompt_label:
			prompt_label.text = ""
	_update_character_animation(delta)


func _sync_external_pivot_rotation() -> void:
	if not pivot:
		return
	if not pivot.rotation.is_equal_approx(_last_applied_rot):
		_target_pitch = clampf(pivot.rotation.x, MIN_PITCH_RAD, MAX_PITCH_RAD)
		_target_yaw = pivot.rotation.y
		pivot.rotation.x = _target_pitch
		_last_applied_rot = pivot.rotation


func _update_camera(delta: float) -> void:
	if not pivot:
		return
	_sync_external_pivot_rotation()
	var rot_t := 1.0 - exp(-24.0 * delta)
	pivot.rotation.x = lerpf(pivot.rotation.x, _target_pitch, rot_t)
	pivot.rotation.y = lerp_angle(pivot.rotation.y, _target_yaw, rot_t)
	_last_applied_rot = pivot.rotation

	var dy := global_position.y - _prev_global_y
	if absf(dy) > 0.002 and absf(dy) < 0.45:
		pivot.position.y = clampf(pivot.position.y - dy, _base_pivot_y - 0.35, _base_pivot_y + 0.35)
	_prev_global_y = global_position.y
	pivot.position.y = lerpf(pivot.position.y, _base_pivot_y, 1.0 - exp(-14.0 * delta))

	_update_camera_obstruction(delta)

	var cam := spring.get_node_or_null("Camera3D") as Camera3D if spring else null
	if cam:
		var horiz_speed := Vector2(velocity.x, velocity.z).length()
		var sprinting_now := control_enabled and not is_crouching and is_on_floor() and horiz_speed > walk_speed + 0.15
		var target_sprint := clampf((horiz_speed - walk_speed) / maxf(sprint_speed - walk_speed, 0.1), 0.0, 1.0) if sprinting_now else 0.0
		_sprint_weight = lerpf(_sprint_weight, target_sprint, 1.0 - exp(-8.5 * delta))
		cam.fov = lerpf(cam.fov, lerpf(BASE_FOV, SPRINT_FOV, _sprint_weight), 1.0 - exp(-6.0 * delta))


func _update_camera_obstruction(delta: float) -> void:
	if not spring or not pivot or not is_inside_tree() or not get_world_3d():
		return
	var space := get_world_3d().direct_space_state
	var p_origin := pivot.global_position
	var right_dir := pivot.global_transform.basis.x.normalized()
	_shoulder_ray_query.from = p_origin
	_shoulder_ray_query.to = p_origin + right_dir * (BASE_SHOULDER_X + 0.25)
	var target_shoulder_x := BASE_SHOULDER_X
	var hit_s := space.intersect_ray(_shoulder_ray_query)
	if not hit_s.is_empty():
		target_shoulder_x = clampf(p_origin.distance_to(hit_s.position as Vector3) - 0.24, 0.12, BASE_SHOULDER_X)
	_current_shoulder_x = lerpf(_current_shoulder_x, target_shoulder_x, 1.0 - exp(-16.0 * delta))
	spring.position.x = _current_shoulder_x
	if not is_equal_approx(spring.spring_length, BASE_SPRING_LENGTH):
		spring.spring_length = lerpf(spring.spring_length, BASE_SPRING_LENGTH, 1.0 - exp(-10.0 * delta))


func _update_character_animation(delta: float) -> void:
	var current_rot_y := model.rotation.y if model else 0.0
	var delta_rot := wrapf(current_rot_y - _prev_model_rotation_y, -PI, PI)
	_angular_velocity_y = lerpf(_angular_velocity_y, delta_rot / maxf(delta, 0.001), clampf(10.0 * delta, 0.0, 1.0))
	_prev_model_rotation_y = current_rot_y

	if anim_controller:
		anim_controller.update_locomotion(
			Vector2(velocity.x, velocity.z).length(),
			is_crouching,
			is_on_floor(),
			control_enabled,
			_angular_velocity_y,
			delta
		)


func _update_interactable() -> void:
	var closest: StreetInteractable = null
	var best := INF
	for a in interact_area.get_overlapping_areas():
		if a is StreetInteractable:
			var candidate := a as StreetInteractable
			if not candidate.prompt_text.is_empty():
				var d := global_position.distance_to(a.global_position)
				if d < best and d <= 2.8 and _has_line_of_sight(candidate):
					best = d
					closest = candidate
	current_interactable = closest
	prompt_label.text = ("[E] " + closest.prompt_text) if (closest and not closest.prompt_text.is_empty()) else ""


func _has_line_of_sight(target: StreetInteractable) -> bool:
	if not is_inside_tree() or not target or not target.is_inside_tree():
		return false
	var space := get_world_3d().direct_space_state
	if not space:
		return true

	var from_pos := global_position + Vector3(0.0, 1.2, 0.0)
	var to_pos := target.global_position
	var col := target.get_node_or_null("CollisionShape3D") as CollisionShape3D
	if col:
		to_pos = col.global_position

	_los_ray_query.from = from_pos
	_los_ray_query.to = to_pos
	var hit := space.intersect_ray(_los_ray_query)
	if hit.is_empty():
		return true

	var hit_collider: Object = hit.get("collider")
	if hit_collider and (hit_collider == target or hit_collider.get_parent() == target or hit_collider.get_parent() == target.get_parent()):
		return true

	return (hit.get("position", Vector3.ZERO) as Vector3).distance_to(to_pos) < 0.35
