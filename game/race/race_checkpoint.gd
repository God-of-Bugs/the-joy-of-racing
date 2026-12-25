## Reusable 3D Race Gate / Checkpoint trigger for THE JOY OF RACING.
## Uses collision_layer = 0 and collision_mask = 1 so only PhysicsBody3D vehicles trigger it
## without interfering with player interaction areas (layer 2) or world raycasts (layer 1).
## Visuals use shared opaque MotorsportVisualKit assets:
## - Intermediate checkpoints: slim gunmetal pylons + angled reflector fins + restrained LEDs.
## - Start/Finish gate: beefier dual-tower branded gantry + 5-pod starting lights + checkered strip.
class_name RaceCheckpoint
extends Area3D

const Kit := preload("res://game/world/motorsport_visual_kit.gd")

signal gate_triggered(gate: RaceCheckpoint, body: Node3D)

enum VisualState { INACTIVE, NEXT_TARGET, UPCOMING_SECONDARY, START_READY, FINISH_READY }

@export var checkpoint_index: int = 0
@export var is_finish_gate: bool = false
@export var gate_label: String = "Checkpoint"

static var _shared_ready: bool = false
static var _mesh_base: BoxMesh = null
static var _mesh_cap: BoxMesh = null
static var _mesh_center_pod: BoxMesh = null

var _col_shape: CollisionShape3D = null
var _visual_root: Node3D = null
var _left_pillar: MeshInstance3D = null
var _right_pillar: MeshInstance3D = null
var _top_bar: MeshInstance3D = null
var _ground_strip: MeshInstance3D = null
var _left_led: MeshInstance3D = null
var _right_led: MeshInstance3D = null
var _top_led: MeshInstance3D = null
var _center_pod: MeshInstance3D = null
var _gate_mat: StandardMaterial3D = null
var _ground_mat: StandardMaterial3D = null
var _label_3d: Label3D = null
var _visual_state: VisualState = VisualState.INACTIVE
var _countdown_pods_front: Array[MeshInstance3D] = []
var _countdown_pods_back: Array[MeshInstance3D] = []
var _go_emerald_strip: MeshInstance3D = null
var _countdown_state: int = -1 # -1 = idle/dim, 3/2/1 = red pods, 0 = GO!


static func _ensure_shared_assets() -> void:
	Kit.ensure_materials()
	if _shared_ready:
		return
	_shared_ready = true

	_mesh_base = BoxMesh.new()
	_mesh_base.size = Vector3(0.54, 0.22, 0.72)
	_mesh_base.material = Kit.mat_frame

	_mesh_cap = BoxMesh.new()
	_mesh_cap.size = Vector3(0.24, 0.12, 0.42)
	_mesh_cap.material = Kit.mat_trim

	_mesh_center_pod = BoxMesh.new()
	_mesh_center_pod.size = Vector3(1.18, 0.28, 0.42)
	_mesh_center_pod.material = Kit.mat_trim


func _ready() -> void:
	collision_layer = 0
	collision_mask = 1
	monitoring = true
	monitorable = false
	if not body_entered.is_connected(_on_body_entered):
		body_entered.connect(_on_body_entered)


func configure(
	idx: int,
	finish_gate: bool,
	label_text: String,
	gate_size: Vector3
) -> void:
	_ensure_shared_assets()
	checkpoint_index = idx
	is_finish_gate = finish_gate
	gate_label = label_text
	name = "StartFinishGate" if finish_gate else ("Checkpoint_%02d" % (idx + 1))

	for child in get_children():
		child.queue_free()
	_visual_root = null
	_countdown_pods_front.clear()
	_countdown_pods_back.clear()
	_go_emerald_strip = null
	_countdown_state = -1

	# Preserved exact gameplay trigger geometry & collision properties
	_col_shape = CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = gate_size
	_col_shape.shape = box
	_col_shape.position = Vector3(0.0, gate_size.y * 0.5, 0.0)
	add_child(_col_shape)

	# Visual-only hierarchy isolated from Area3D collision/monitoring
	_visual_root = Node3D.new()
	_visual_root.name = "VisualRoot"
	add_child(_visual_root)

	# Restrained per-gate LED state material (opaque — avoids alpha overdraw on Intel UHD)
	_gate_mat = StandardMaterial3D.new()
	_gate_mat.albedo_color = Color(0.18, 0.82, 0.96, 1.0)
	_gate_mat.emission_enabled = true
	_gate_mat.emission = Color(0.18, 0.82, 0.96)
	_gate_mat.emission_energy_multiplier = 1.15
	_gate_mat.roughness = 0.22

	_ground_mat = StandardMaterial3D.new()
	_ground_mat.albedo_color = Color(0.18, 0.82, 0.96, 0.36)
	_ground_mat.emission_enabled = true
	_ground_mat.emission = Color(0.18, 0.82, 0.96)
	_ground_mat.emission_energy_multiplier = 0.72
	_ground_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA

	if is_finish_gate:
		_build_start_finish_gantry(gate_size)
	else:
		_build_intermediate_checkpoint(gate_size)

	set_visual_state(VisualState.START_READY if finish_gate else VisualState.INACTIVE)
	if is_finish_gate:
		set_countdown_lights(-1, "")


func _build_intermediate_checkpoint(gate_size: Vector3) -> void:
	var half_w := gate_size.x * 0.5
	var pillar_h := gate_size.y
	var led_h := maxf(1.2, pillar_h - 0.55)

	# Slim gunmetal pylons + plinth bases + brushed collars
	_left_pillar = Kit.make_box(Vector3(0.18, pillar_h, 0.34), Vector3(-half_w, pillar_h * 0.5, 0.0), Kit.mat_frame, 190.0)
	_right_pillar = Kit.make_box(Vector3(0.18, pillar_h, 0.34), Vector3(half_w, pillar_h * 0.5, 0.0), Kit.mat_frame, 190.0)
	_visual_root.add_child(_left_pillar)
	_visual_root.add_child(_right_pillar)

	for side_x in [-half_w, half_w]:
		var base_mi := MeshInstance3D.new()
		base_mi.mesh = _mesh_base
		base_mi.position = Vector3(side_x, 0.11, 0.0)
		base_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		base_mi.visibility_range_end = 190.0
		_visual_root.add_child(base_mi)

		var cap_mi := MeshInstance3D.new()
		cap_mi.mesh = _mesh_cap
		cap_mi.position = Vector3(side_x, pillar_h + 0.04, 0.0)
		cap_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		cap_mi.visibility_range_end = 190.0
		_visual_root.add_child(cap_mi)

		# Subtle angled side reflector fin for clean daytime silhouette
		var fin := Kit.make_box(Vector3(0.26, 0.42, 0.08), Vector3(side_x + (0.18 if side_x > 0.0 else -0.18), pillar_h - 0.85, 0.0), Kit.mat_trim, 190.0)
		fin.rotation.z = -0.28 if side_x > 0.0 else 0.28
		_visual_root.add_child(fin)

	# Slim recessed vertical LED accent strips inside inner pylon edge
	var inner_off := 0.095
	_left_led = Kit.make_box(Vector3(0.055, led_h, 0.14), Vector3(-half_w + inner_off, 0.24 + led_h * 0.5, 0.0), _gate_mat, 190.0)
	_right_led = Kit.make_box(Vector3(0.055, led_h, 0.14), Vector3(half_w - inner_off, 0.24 + led_h * 0.5, 0.0), _gate_mat, 190.0)
	_visual_root.add_child(_left_led)
	_visual_root.add_child(_right_led)

	# Sleek overhead housing beam + center pod + underside LED
	_top_bar = Kit.make_box(Vector3(gate_size.x + 0.36, 0.20, 0.32), Vector3(0.0, pillar_h + 0.12, 0.0), Kit.mat_frame, 190.0)
	_top_led = Kit.make_box(Vector3(maxf(1.0, gate_size.x - 0.30), 0.055, 0.14), Vector3(0.0, pillar_h + 0.02, 0.0), _gate_mat, 190.0)
	_center_pod = MeshInstance3D.new()
	_center_pod.mesh = _mesh_center_pod
	_center_pod.position = Vector3(0.0, pillar_h + 0.14, 0.0)
	_center_pod.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_center_pod.visibility_range_end = 190.0
	_visual_root.add_child(_top_bar)
	_visual_root.add_child(_top_led)
	_visual_root.add_child(_center_pod)

	# Restrained low-profile ground-level illuminated accent strip
	_ground_strip = Kit.make_box(Vector3(maxf(1.0, gate_size.x - 0.20), 0.025, 0.22), Vector3(0.0, 0.02, 0.0), _ground_mat, 180.0)
	_visual_root.add_child(_ground_strip)

	_label_3d = Label3D.new()
	_label_3d.text = "CP %d" % (checkpoint_index + 1)
	_label_3d.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_label_3d.font_size = 30
	_label_3d.outline_size = 6
	_label_3d.position = Vector3(0.0, pillar_h + 0.80, 0.0)
	_label_3d.visibility_range_end = 175.0
	_visual_root.add_child(_label_3d)


func _build_start_finish_gantry(gate_size: Vector3) -> void:
	var half_w := gate_size.x * 0.5
	var tower_h := gate_size.y + 1.15
	var fascia_y := tower_h - 0.10

	# Reinforced dual gunmetal side towers with stepped plinths
	_left_pillar = Kit.make_box(Vector3(0.36, tower_h, 0.68), Vector3(-half_w - 0.10, tower_h * 0.5, 0.0), Kit.mat_frame, 240.0, "GantryTower_L")
	_right_pillar = Kit.make_box(Vector3(0.36, tower_h, 0.68), Vector3(half_w + 0.10, tower_h * 0.5, 0.0), Kit.mat_frame, 240.0, "GantryTower_R")
	_visual_root.add_child(_left_pillar)
	_visual_root.add_child(_right_pillar)

	for side_x in [-half_w - 0.10, half_w + 0.10]:
		_visual_root.add_child(Kit.make_box(Vector3(0.84, 0.28, 1.14), Vector3(side_x, 0.14, 0.0), Kit.mat_frame, 240.0))
		_visual_root.add_child(Kit.make_box(Vector3(0.68, 0.12, 0.94), Vector3(side_x, 0.34, 0.0), Kit.mat_trim, 240.0))
		_visual_root.add_child(Kit.make_box(Vector3(0.46, 0.16, 0.82), Vector3(side_x, tower_h + 0.08, 0.0), Kit.mat_trim, 240.0))

	# Inner vertical accent strips on towers
	_left_led = Kit.make_box(Vector3(0.06, tower_h - 0.8, 0.16), Vector3(-half_w + 0.11, 0.5 + (tower_h - 0.8) * 0.5, 0.0), _gate_mat, 220.0)
	_right_led = Kit.make_box(Vector3(0.06, tower_h - 0.8, 0.16), Vector3(half_w - 0.11, 0.5 + (tower_h - 0.8) * 0.5, 0.0), _gate_mat, 220.0)
	_visual_root.add_child(_left_led)
	_visual_root.add_child(_right_led)

	# Full-width dark branded overhead fascia + metallic trim rails
	var gantry_w := gate_size.x + 0.96
	_top_bar = Kit.make_box(Vector3(gantry_w, 0.92, 0.62), Vector3(0.0, fascia_y, 0.0), Kit.mat_fascia, 250.0, "GantryFascia")
	_visual_root.add_child(_top_bar)
	_visual_root.add_child(Kit.make_box(Vector3(gantry_w + 0.08, 0.09, 0.68), Vector3(0.0, fascia_y + 0.48, 0.0), Kit.mat_trim, 250.0))
	_visual_root.add_child(Kit.make_box(Vector3(gantry_w + 0.08, 0.09, 0.68), Vector3(0.0, fascia_y - 0.48, 0.0), Kit.mat_trim, 250.0))

	# Top underside LED accent + dedicated GO/finish emerald strip
	_top_led = Kit.make_box(Vector3(maxf(1.2, gate_size.x - 0.4), 0.06, 0.18), Vector3(0.0, fascia_y - 0.53, 0.0), _gate_mat, 240.0)
	_visual_root.add_child(_top_led)
	_go_emerald_strip = Kit.make_box(Vector3(maxf(1.2, gate_size.x - 1.2), 0.08, 0.24), Vector3(0.0, fascia_y + 0.55, 0.0), Kit.mat_led_dim, 240.0, "GantryGoStrip")
	_visual_root.add_child(_go_emerald_strip)

	# 5-pod F1-style starting light housing (both sides of gantry fascia)
	_center_pod = Kit.make_box(Vector3(3.10, 0.44, 0.72), Vector3(0.0, fascia_y - 0.08, 0.0), Kit.mat_frame, 240.0, "StartLightsHousing")
	_visual_root.add_child(_center_pod)
	for i in range(5):
		var lx := -1.12 + float(i) * 0.56
		var pod_f := Kit.make_box(Vector3(0.28, 0.24, 0.06), Vector3(lx, fascia_y - 0.08, 0.37), Kit.mat_led_dim, 240.0, "StartPodF_%d" % i)
		var pod_b := Kit.make_box(Vector3(0.28, 0.24, 0.06), Vector3(lx, fascia_y - 0.08, -0.37), Kit.mat_led_dim, 240.0, "StartPodB_%d" % i)
		_visual_root.add_child(pod_f)
		_visual_root.add_child(pod_b)
		_countdown_pods_front.append(pod_f)
		_countdown_pods_back.append(pod_b)

	# Subtle ground-level opaque checkered start/finish strip (zero alpha overdraw)
	var tile_count := maxi(6, int(floor(gate_size.x / 0.90)))
	var tile_w := gate_size.x / float(tile_count)
	for row in range(2):
		for col in range(tile_count):
			var is_w := ((row + col) % 2 == 0)
			var tx := -half_w + tile_w * (float(col) + 0.5)
			var tz := -0.35 + float(row) * 0.70
			_visual_root.add_child(Kit.make_box(Vector3(tile_w, 0.02, 0.66), Vector3(tx, 0.015, tz), Kit.mat_checker_white if is_w else Kit.mat_checker_dark, 180.0))

	_ground_strip = Kit.make_box(Vector3(maxf(1.0, gate_size.x - 0.2), 0.018, 0.16), Vector3(0.0, 0.026, 0.0), _ground_mat, 180.0)
	_visual_root.add_child(_ground_strip)

	_label_3d = Label3D.new()
	_label_3d.text = "NAYAGARH // START • FINISH"
	_label_3d.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_label_3d.font_size = 34
	_label_3d.outline_size = 7
	_label_3d.position = Vector3(0.0, fascia_y + 1.15, 0.0)
	_label_3d.visibility_range_end = 220.0
	_visual_root.add_child(_label_3d)


## Visual-only starting lights driven strictly by RaceManager.countdown_tick(seconds_remaining, display_text).
## Mapping: -1/IDLE = all dim; 3 = 1 red; 2 = 2 red; 1 = 3 red; 0/"GO!" = red off + emerald flash.
func set_countdown_lights(seconds_remaining: int, display_text: String) -> void:
	if not is_finish_gate:
		return
	var is_go := (seconds_remaining == 0 and display_text == "GO!")
	var red_count := 0
	if seconds_remaining == 3:
		red_count = 1
	elif seconds_remaining == 2:
		red_count = 2
	elif seconds_remaining == 1:
		red_count = 3
	elif seconds_remaining > 3:
		red_count = 1
	_countdown_state = 0 if is_go else (seconds_remaining if red_count > 0 else -1)

	for i in range(_countdown_pods_front.size()):
		var mat := Kit.mat_led_emerald if is_go else (Kit.mat_led_red if i < red_count else Kit.mat_led_dim)
		if is_instance_valid(_countdown_pods_front[i]):
			_countdown_pods_front[i].material_override = mat
		if i < _countdown_pods_back.size() and is_instance_valid(_countdown_pods_back[i]):
			_countdown_pods_back[i].material_override = mat

	if _go_emerald_strip and is_instance_valid(_go_emerald_strip):
		var show_em := is_go or _visual_state == VisualState.FINISH_READY
		_go_emerald_strip.material_override = Kit.mat_led_emerald if show_em else Kit.mat_led_dim


func get_countdown_light_state() -> int:
	return _countdown_state


func set_visual_state(state: VisualState) -> void:
	_visual_state = state
	if not _gate_mat or not _ground_mat:
		return
	var col := Color(0.28, 0.36, 0.44, 1.0)
	var emit := 0.12
	var ground_alpha := 0.08

	match state:
		VisualState.INACTIVE:
			col = Color(0.28, 0.36, 0.44, 1.0)
			emit = 0.12
			ground_alpha = 0.08
		VisualState.NEXT_TARGET:
			col = Color(0.18, 0.82, 0.96, 1.0)
			emit = 1.15
			ground_alpha = 0.36
		VisualState.UPCOMING_SECONDARY:
			col = Color(0.95, 0.72, 0.20, 1.0)
			emit = 0.62
			ground_alpha = 0.18
		VisualState.START_READY:
			col = Color(0.96, 0.66, 0.16, 1.0)
			emit = 1.25
			ground_alpha = 0.32
		VisualState.FINISH_READY:
			col = Color(0.22, 0.92, 0.44, 1.0)
			emit = 1.35
			ground_alpha = 0.38

	_gate_mat.albedo_color = col
	_gate_mat.emission = Color(col.r, col.g, col.b, 1.0)
	_gate_mat.emission_energy_multiplier = emit

	_ground_mat.albedo_color = Color(col.r, col.g, col.b, ground_alpha)
	_ground_mat.emission = Color(col.r, col.g, col.b, 1.0)
	_ground_mat.emission_energy_multiplier = emit * 0.55

	if _visual_root:
		_visual_root.visible = is_finish_gate or (state != VisualState.INACTIVE)

	var arch_vis := is_finish_gate or (state == VisualState.NEXT_TARGET)
	if _top_bar:
		_top_bar.visible = arch_vis
	if _top_led:
		_top_led.visible = arch_vis
	if _center_pod:
		_center_pod.visible = arch_vis
	if is_finish_gate and _go_emerald_strip and is_instance_valid(_go_emerald_strip):
		var show_em := (state == VisualState.FINISH_READY) or (_countdown_state == 0)
		_go_emerald_strip.material_override = Kit.mat_led_emerald if show_em else Kit.mat_led_dim
	if _label_3d:
		_label_3d.visible = arch_vis
		_label_3d.modulate = Color(col.r, col.g, col.b, 1.0)
		if is_finish_gate:
			_label_3d.text = "NEXT: FINISH" if state == VisualState.UPCOMING_SECONDARY else "NAYAGARH // START • FINISH"
		else:
			_label_3d.text = ("NEXT: CP %d" % (checkpoint_index + 1)) if state == VisualState.UPCOMING_SECONDARY else ("CP %d" % (checkpoint_index + 1))


func get_visual_state() -> VisualState:
	return _visual_state


func _on_body_entered(body: Node3D) -> void:
	if body and body.is_in_group("vehicle"):
		gate_triggered.emit(self, body)
