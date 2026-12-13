class_name StreetPlayerAnimationController
extends Node

## Neutral AnimationPlayer + AnimationTree locomotion and interaction controller.
## Keeps locomotion state machine, speed blendspaces, start/stop/turn polish,
## crouch stance, and upper-body interaction OneShot decoupled from movement physics.
## Supports configurable character rigs and clip mappings for drop-in rig replacement.

const DEFAULT_UPPER_BODY_BONES: Array[String] = [
	"Spine", "Chest", "UpperChest", "Neck", "Head",
	"Shoulder.L", "UpperArm.L", "Forearm.L", "Hand.L",
	"Shoulder.R", "UpperArm.R", "Forearm.R", "Hand.R",
]

const DEFAULT_LOOPING_CLIPS: Array[String] = [
	"idle", "walk", "jog", "sprint",
	"crouch_idle", "crouch_walk",
	"turn_left", "turn_right",
	"interact_idle",
]

const DEFAULT_ONE_SHOT_CLIPS: Array[String] = [
	"start_move", "stop_move",
	"interact_examine", "interact_terminal", "interact_biometric",
]

@export var rig_root_path: NodePath = NodePath("../Model/AaravRig")
@export var upper_body_bones: Array[String] = DEFAULT_UPPER_BODY_BONES.duplicate()
@export var animation_clip_map: Dictionary = {
	"idle": "idle",
	"walk": "walk",
	"jog": "jog",
	"sprint": "sprint",
	"crouch_idle": "crouch_idle",
	"crouch_walk": "crouch_walk",
	"start_move": "start_move",
	"stop_move": "stop_move",
	"turn_left": "turn_left",
	"turn_right": "turn_right",
	"interact_idle": "interact_idle",
	"interact_examine": "interact_examine",
	"interact_terminal": "interact_terminal",
	"interact_biometric": "interact_biometric",
}
@export var walk_clip_speed: float = 2.7
@export var jog_clip_speed: float = 4.1
@export var sprint_clip_speed: float = 5.5
@export var crouch_walk_clip_speed: float = 1.65

var anim_player: AnimationPlayer = null
var anim_tree: AnimationTree = null
var skeleton: Skeleton3D = null

var _initialized: bool = false
var _state_machine_playback: AnimationNodeStateMachinePlayback = null
var _smoothed_speed: float = 0.0
var _was_moving: bool = false
var _last_turn_dir: int = 0
var _current_state: StringName = &"IdleMove"
var _interact_hold_timer: float = 0.0


func _ready() -> void:
	call_deferred("setup")


func setup() -> bool:
	if _initialized and is_instance_valid(anim_tree):
		return true

	var rig := get_node_or_null(rig_root_path)
	if not rig:
		var model_node := get_node_or_null(NodePath("../Model"))
		if model_node and model_node.get_child_count() > 0:
			for c in model_node.get_children():
				if _find_node_of_type(c, "AnimationPlayer"):
					rig = c
					break
	if not rig:
		return false

	anim_player = _find_node_of_type(rig, "AnimationPlayer") as AnimationPlayer
	skeleton = _find_node_of_type(rig, "Skeleton3D") as Skeleton3D
	if not anim_player or not skeleton:
		return false

	_configure_clip_loops()
	_build_animation_tree(rig)
	_initialized = true
	return true


func _find_node_of_type(root: Node, type_name: String) -> Node:
	if root.is_class(type_name):
		return root
	for c in root.get_children():
		var found := _find_node_of_type(c, type_name)
		if found:
			return found
	return null


func _resolve_anim_name(logical_name: String) -> StringName:
	var mapped := String(animation_clip_map.get(logical_name, logical_name))
	if anim_player.has_animation(mapped):
		return StringName(mapped)
	for candidate in anim_player.get_animation_list():
		var s := String(candidate)
		if s.ends_with("/" + mapped) or s == mapped:
			return StringName(s)
	return StringName(mapped)


func _configure_clip_loops() -> void:
	for clip_name in DEFAULT_LOOPING_CLIPS:
		var resolved := _resolve_anim_name(clip_name)
		if anim_player.has_animation(resolved):
			anim_player.get_animation(resolved).loop_mode = Animation.LOOP_LINEAR
	for clip_name in DEFAULT_ONE_SHOT_CLIPS:
		var resolved := _resolve_anim_name(clip_name)
		if anim_player.has_animation(resolved):
			anim_player.get_animation(resolved).loop_mode = Animation.LOOP_NONE


func _build_animation_tree(rig: Node) -> void:
	var existing := rig.get_node_or_null("PlayerAnimationTree") as AnimationTree
	if existing:
		existing.queue_free()

	anim_tree = AnimationTree.new()
	anim_tree.name = "PlayerAnimationTree"
	rig.add_child(anim_tree)

	var bt := AnimationNodeBlendTree.new()

	# 1. Locomotion StateMachine
	var sm := AnimationNodeStateMachine.new()

	# IdleMove BlendSpace1D: 0.0 idle -> walk -> jog -> sprint
	var bs_move := AnimationNodeBlendSpace1D.new()
	bs_move.min_space = 0.0
	bs_move.max_space = sprint_clip_speed
	bs_move.blend_mode = AnimationNodeBlendSpace1D.BLEND_MODE_INTERPOLATED
	for pt in [
		[0.0, "idle"],
		[walk_clip_speed, "walk"],
		[jog_clip_speed, "jog"],
		[sprint_clip_speed, "sprint"],
	]:
		var node := AnimationNodeAnimation.new()
		node.animation = _resolve_anim_name(pt[1])
		bs_move.add_blend_point(node, float(pt[0]), -1, StringName(pt[1]))
	sm.add_node(&"IdleMove", bs_move, Vector2(220, 60))

	# Crouch BlendSpace1D: 0.0 crouch_idle -> crouch_walk
	var bs_crouch := AnimationNodeBlendSpace1D.new()
	bs_crouch.min_space = 0.0
	bs_crouch.max_space = crouch_walk_clip_speed
	bs_crouch.blend_mode = AnimationNodeBlendSpace1D.BLEND_MODE_INTERPOLATED
	for pt in [
		[0.0, "crouch_idle"],
		[crouch_walk_clip_speed, "crouch_walk"],
	]:
		var node := AnimationNodeAnimation.new()
		node.animation = _resolve_anim_name(pt[1])
		bs_crouch.add_blend_point(node, float(pt[0]), -1, StringName(pt[1]))
	sm.add_node(&"Crouch", bs_crouch, Vector2(220, 240))

	for st_info in [
		[&"StartMove", "start_move", Vector2(20, 60)],
		[&"StopMove", "stop_move", Vector2(440, 60)],
		[&"TurnLeft", "turn_left", Vector2(20, 200)],
		[&"TurnRight", "turn_right", Vector2(440, 200)],
		[&"InteractIdle", "interact_idle", Vector2(220, -100)],
	]:
		var an := AnimationNodeAnimation.new()
		an.animation = _resolve_anim_name(st_info[1])
		sm.add_node(st_info[0], an, st_info[2])

	# StateMachine transitions with crisp crossfades
	var t_start := AnimationNodeStateMachineTransition.new()
	t_start.xfade_time = 0.08
	sm.add_transition(&"Start", &"IdleMove", t_start)

	var pairs := [
		[&"IdleMove", &"Crouch", 0.18],
		[&"Crouch", &"IdleMove", 0.18],
		[&"IdleMove", &"StartMove", 0.08],
		[&"IdleMove", &"StopMove", 0.14],
		[&"IdleMove", &"TurnLeft", 0.12],
		[&"TurnLeft", &"IdleMove", 0.14],
		[&"IdleMove", &"TurnRight", 0.12],
		[&"TurnRight", &"IdleMove", 0.14],
		[&"IdleMove", &"InteractIdle", 0.16],
		[&"InteractIdle", &"IdleMove", 0.18],
		[&"Crouch", &"TurnLeft", 0.14],
		[&"TurnLeft", &"Crouch", 0.14],
		[&"Crouch", &"TurnRight", 0.14],
		[&"TurnRight", &"Crouch", 0.14],
	]
	for p in pairs:
		var tr := AnimationNodeStateMachineTransition.new()
		tr.xfade_time = float(p[2])
		sm.add_transition(p[0], p[1], tr)

	var tr_start_done := AnimationNodeStateMachineTransition.new()
	tr_start_done.switch_mode = AnimationNodeStateMachineTransition.SWITCH_MODE_AT_END
	tr_start_done.xfade_time = 0.12
	sm.add_transition(&"StartMove", &"IdleMove", tr_start_done)

	var tr_stop_done := AnimationNodeStateMachineTransition.new()
	tr_stop_done.switch_mode = AnimationNodeStateMachineTransition.SWITCH_MODE_AT_END
	tr_stop_done.xfade_time = 0.16
	sm.add_transition(&"StopMove", &"IdleMove", tr_stop_done)

	var tr_start_crouch := AnimationNodeStateMachineTransition.new()
	tr_start_crouch.xfade_time = 0.14
	sm.add_transition(&"StartMove", &"Crouch", tr_start_crouch)

	var tr_stop_crouch := AnimationNodeStateMachineTransition.new()
	tr_stop_crouch.xfade_time = 0.14
	sm.add_transition(&"StopMove", &"Crouch", tr_stop_crouch)

	bt.add_node(&"Locomotion", sm, Vector2(0, 0))

	# 2. TimeScale synced to movement velocity to prevent foot sliding
	var ts := AnimationNodeTimeScale.new()
	bt.add_node(&"LocoSpeed", ts, Vector2(260, 0))
	bt.connect_node(&"LocoSpeed", 0, &"Locomotion")

	# 3. Upper-body interaction Transition + filtered OneShot
	var itrans := AnimationNodeTransition.new()
	itrans.xfade_time = 0.10
	itrans.input_count = 4
	itrans.set_input_name(0, "examine")
	itrans.set_input_name(1, "terminal")
	itrans.set_input_name(2, "biometric")
	itrans.set_input_name(3, "inspect")
	bt.add_node(&"InteractSelect", itrans, Vector2(20, 240))

	var interact_clips := [
		[&"ClipExamine", "interact_examine", 0],
		[&"ClipTerminal", "interact_terminal", 1],
		[&"ClipBiometric", "interact_biometric", 2],
		[&"ClipInspect", "interact_examine", 3],
	]
	for idx_c in range(interact_clips.size()):
		var info: Array = interact_clips[idx_c]
		var can := AnimationNodeAnimation.new()
		can.animation = _resolve_anim_name(info[1])
		bt.add_node(info[0], can, Vector2(-240, 200 + idx_c * 80))
		bt.connect_node(&"InteractSelect", int(info[2]), info[0])

	var oneshot := AnimationNodeOneShot.new()
	oneshot.fadein_time = 0.12
	oneshot.fadeout_time = 0.18
	oneshot.mix_mode = AnimationNodeOneShot.MIX_MODE_BLEND
	oneshot.filter_enabled = true

	var skel_subpath := String(rig.get_path_to(skeleton))
	for bname in upper_body_bones:
		oneshot.set_filter_path(NodePath(skel_subpath + ":" + bname), true)

	bt.add_node(&"UpperBodyOneShot", oneshot, Vector2(520, 40))
	bt.connect_node(&"UpperBodyOneShot", 0, &"LocoSpeed")
	bt.connect_node(&"UpperBodyOneShot", 1, &"InteractSelect")
	bt.connect_node(&"output", 0, &"UpperBodyOneShot")

	anim_tree.tree_root = bt
	anim_tree.anim_player = anim_tree.get_path_to(anim_player)
	anim_tree.active = true
	_state_machine_playback = anim_tree.get("parameters/Locomotion/playback") as AnimationNodeStateMachinePlayback
	if _state_machine_playback:
		_state_machine_playback.start(&"IdleMove")


func set_active_evaluation(enabled: bool) -> void:
	if not _initialized and enabled:
		setup()
	if anim_tree:
		anim_tree.active = enabled


func reset_state() -> void:
	_smoothed_speed = 0.0
	_was_moving = false
	_last_turn_dir = 0
	_interact_hold_timer = 0.0
	_current_state = &"IdleMove"
	if anim_tree and _state_machine_playback:
		anim_tree.set("parameters/Locomotion/IdleMove/blend_position", 0.0)
		anim_tree.set("parameters/Locomotion/Crouch/blend_position", 0.0)
		anim_tree.set("parameters/LocoSpeed/scale", 1.0)
		anim_tree.set("parameters/UpperBodyOneShot/request", AnimationNodeOneShot.ONE_SHOT_REQUEST_ABORT)
		_state_machine_playback.travel(&"IdleMove")


func play_interaction_anim(kind: String = "examine") -> void:
	if not _initialized and not setup():
		return
	if not anim_tree:
		return
	var clean_kind := kind.to_lower()
	match clean_kind:
		"terminal", "console", "computer":
			clean_kind = "terminal"
			_interact_hold_timer = 0.95
		"biometric", "scanner", "door":
			clean_kind = "biometric"
			_interact_hold_timer = 0.75
		"inspect", "interact":
			clean_kind = "inspect"
			_interact_hold_timer = 0.85
		_:
			clean_kind = "examine"
			_interact_hold_timer = 0.85

	anim_tree.set("parameters/InteractSelect/transition_request", clean_kind)
	anim_tree.set("parameters/UpperBodyOneShot/request", AnimationNodeOneShot.ONE_SHOT_REQUEST_FIRE)


func update_locomotion(
	horiz_speed: float,
	is_crouching: bool,
	is_on_floor: bool,
	control_enabled: bool,
	yaw_rate: float,
	delta: float
) -> void:
	if not _initialized and not setup():
		return
	if not anim_tree or not anim_tree.active or not _state_machine_playback:
		return

	if _interact_hold_timer > 0.0:
		_interact_hold_timer = maxf(0.0, _interact_hold_timer - delta)

	# Guard against stray horizontal drift when control is disabled
	var effective_speed := horiz_speed if (control_enabled or horiz_speed > 0.15) else 0.0
	_smoothed_speed = lerpf(_smoothed_speed, effective_speed, clampf(delta * 14.0, 0.0, 1.0))
	var moving_now := _smoothed_speed > 0.35

	var desired_state: StringName = &"IdleMove"
	if is_crouching:
		desired_state = &"Crouch"
		anim_tree.set("parameters/Locomotion/Crouch/blend_position", clampf(_smoothed_speed, 0.0, crouch_walk_clip_speed))
	else:
		anim_tree.set("parameters/Locomotion/IdleMove/blend_position", clampf(_smoothed_speed, 0.0, sprint_clip_speed))
		if not moving_now and _interact_hold_timer > 0.0:
			desired_state = &"InteractIdle"
		elif not moving_now and absf(yaw_rate) > 1.8:
			desired_state = &"TurnLeft" if yaw_rate > 0.0 else &"TurnRight"
		elif moving_now and not _was_moving and is_on_floor and _current_state == &"IdleMove":
			# Subtle start impulse only on clear start-from-rest
			if _state_machine_playback.get_current_node() == &"IdleMove":
				_state_machine_playback.travel(&"StartMove")
		elif not moving_now and _was_moving and is_on_floor and _smoothed_speed < 0.25 and _interact_hold_timer <= 0.0:
			if _state_machine_playback.get_current_node() == &"IdleMove":
				_state_machine_playback.travel(&"StopMove")

	# Apply state travel when target state changes (respecting StartMove/StopMove auto-return)
	var cur_node := _state_machine_playback.get_current_node()
	if desired_state == &"Crouch":
		if cur_node != &"Crouch":
			_state_machine_playback.travel(&"Crouch")
	elif desired_state == &"InteractIdle":
		if cur_node != &"InteractIdle":
			_state_machine_playback.travel(&"InteractIdle")
	elif desired_state == &"TurnLeft" or desired_state == &"TurnRight":
		if cur_node != desired_state:
			_state_machine_playback.travel(desired_state)
	else:
		if cur_node == &"Crouch" or cur_node == &"InteractIdle" or cur_node == &"TurnLeft" or cur_node == &"TurnRight":
			_state_machine_playback.travel(&"IdleMove")

	_current_state = desired_state
	_was_moving = moving_now

	# TimeScale sync so feet track velocity without noticeable skating
	var time_scale := 1.0
	if is_crouching:
		if _smoothed_speed > 0.25:
			time_scale = clampf(_smoothed_speed / maxf(0.5, crouch_walk_clip_speed), 0.72, 1.32)
	elif _smoothed_speed > 0.25:
		if _smoothed_speed <= walk_clip_speed:
			time_scale = clampf(_smoothed_speed / maxf(0.8, walk_clip_speed), 0.78, 1.15)
		elif _smoothed_speed <= jog_clip_speed:
			time_scale = clampf(_smoothed_speed / 3.4, 0.88, 1.22)
		else:
			time_scale = clampf(_smoothed_speed / sprint_clip_speed, 0.92, 1.24)
	anim_tree.set("parameters/LocoSpeed/scale", time_scale)


func get_active_state_name() -> String:
	if _state_machine_playback:
		return String(_state_machine_playback.get_current_node())
	return ""
