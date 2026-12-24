## Reusable 3D Race Gate / Checkpoint trigger for THE JOY OF RACING.
## Uses collision_layer = 0 and collision_mask = 1 so only PhysicsBody3D vehicles trigger it
## without interfering with player interaction areas (layer 2) or world raycasts (layer 1).
## Visuals use opaque shared gunmetal/metallic motorsport pylons with restrained LED accents.
class_name RaceCheckpoint
extends Area3D

signal gate_triggered(gate: RaceCheckpoint, body: Node3D)

enum VisualState { INACTIVE, NEXT_TARGET, UPCOMING_SECONDARY, START_READY, FINISH_READY }

@export var checkpoint_index: int = 0
@export var is_finish_gate: bool = false
@export var gate_label: String = "Checkpoint"

static var _shared_ready: bool = false
static var _mat_frame: StandardMaterial3D = null
static var _mat_trim: StandardMaterial3D = null
static var _mesh_base: BoxMesh = null
static var _mesh_cap: BoxMesh = null
static var _mesh_center_pod: BoxMesh = null

var _col_shape: CollisionShape3D = null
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


static func _ensure_shared_assets() -> void:
	if _shared_ready:
		return
	_shared_ready = true

	_mat_frame = StandardMaterial3D.new()
	_mat_frame.albedo_color = Color(0.10, 0.12, 0.15, 1.0)
	_mat_frame.metallic = 0.68
	_mat_frame.roughness = 0.34

	_mat_trim = StandardMaterial3D.new()
	_mat_trim.albedo_color = Color(0.56, 0.62, 0.68, 1.0)
	_mat_trim.metallic = 0.85
	_mat_trim.roughness = 0.22

	_mesh_base = BoxMesh.new()
	_mesh_base.size = Vector3(0.54, 0.22, 0.72)
	_mesh_base.material = _mat_frame

	_mesh_cap = BoxMesh.new()
	_mesh_cap.size = Vector3(0.24, 0.12, 0.42)
	_mesh_cap.material = _mat_trim

	_mesh_center_pod = BoxMesh.new()
	_mesh_center_pod.size = Vector3(1.18, 0.28, 0.42)
	_mesh_center_pod.material = _mat_trim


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

	# Preserved exact gameplay trigger geometry & collision properties
	_col_shape = CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = gate_size
	_col_shape.shape = box
	_col_shape.position = Vector3(0.0, gate_size.y * 0.5, 0.0)
	add_child(_col_shape)

	# Restrained LED emissive material (opaque — avoids alpha overdraw on Intel UHD)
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

	var half_w := gate_size.x * 0.5
	var pillar_h := gate_size.y
	var led_h := maxf(1.2, pillar_h - 0.55)

	# Structural motorsport pylons (slim gunmetal towers + plinth bases + brushed collars)
	_left_pillar = _make_box_mesh(Vector3(0.18, pillar_h, 0.34), Vector3(-half_w, pillar_h * 0.5, 0.0), _mat_frame)
	_right_pillar = _make_box_mesh(Vector3(0.18, pillar_h, 0.34), Vector3(half_w, pillar_h * 0.5, 0.0), _mat_frame)
	add_child(_left_pillar)
	add_child(_right_pillar)

	for side_x in [-half_w, half_w]:
		var base_mi := MeshInstance3D.new()
		base_mi.mesh = _mesh_base
		base_mi.position = Vector3(side_x, 0.11, 0.0)
		base_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		base_mi.visibility_range_end = 190.0
		add_child(base_mi)

		var cap_mi := MeshInstance3D.new()
		cap_mi.mesh = _mesh_cap
		cap_mi.position = Vector3(side_x, pillar_h + 0.04, 0.0)
		cap_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		cap_mi.visibility_range_end = 190.0
		add_child(cap_mi)

	# Slim recessed vertical LED accent strips inside inner pylon edge
	var inner_off := 0.095
	_left_led = _make_box_mesh(Vector3(0.055, led_h, 0.14), Vector3(-half_w + inner_off, 0.24 + led_h * 0.5, 0.0), _gate_mat)
	_right_led = _make_box_mesh(Vector3(0.055, led_h, 0.14), Vector3(half_w - inner_off, 0.24 + led_h * 0.5, 0.0), _gate_mat)
	add_child(_left_led)
	add_child(_right_led)

	# Refined aerodynamic overhead housing beam + center trim pod + underside LED strip
	_top_bar = _make_box_mesh(Vector3(gate_size.x + 0.36, 0.22, 0.36), Vector3(0.0, pillar_h + 0.14, 0.0), _mat_frame)
	_top_led = _make_box_mesh(Vector3(maxf(1.0, gate_size.x - 0.30), 0.06, 0.14), Vector3(0.0, pillar_h + 0.02, 0.0), _gate_mat)
	_center_pod = MeshInstance3D.new()
	_center_pod.mesh = _mesh_center_pod
	_center_pod.position = Vector3(0.0, pillar_h + 0.16, 0.0)
	_center_pod.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_center_pod.visibility_range_end = 190.0
	add_child(_top_bar)
	add_child(_top_led)
	add_child(_center_pod)

	# Restrained low-profile ground-level illuminated accent strip
	_ground_strip = _make_box_mesh(Vector3(maxf(1.0, gate_size.x - 0.20), 0.025, 0.22), Vector3(0.0, 0.02, 0.0), _ground_mat)
	add_child(_ground_strip)

	_label_3d = Label3D.new()
	_label_3d.text = "START / FINISH" if finish_gate else ("CP %d" % (idx + 1))
	_label_3d.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_label_3d.font_size = 30
	_label_3d.outline_size = 6
	_label_3d.position = Vector3(0.0, pillar_h + 0.82, 0.0)
	_label_3d.visibility_range_end = 175.0
	add_child(_label_3d)

	set_visual_state(VisualState.START_READY if finish_gate else VisualState.INACTIVE)


func _make_box_mesh(sz: Vector3, pos: Vector3, mat: StandardMaterial3D) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = sz
	bm.material = mat
	mi.mesh = bm
	mi.position = pos
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.visibility_range_end = 190.0
	return mi


func set_visual_state(state: VisualState) -> void:
	_visual_state = state
	if not _gate_mat or not _ground_mat:
		return
	var col := Color(0.28, 0.36, 0.44, 1.0)
	var emit := 0.12
	var ground_alpha := 0.08
	var show_arch := false

	match state:
		VisualState.INACTIVE:
			col = Color(0.28, 0.36, 0.44, 1.0)
			emit = 0.12
			ground_alpha = 0.08
			show_arch = false
		VisualState.NEXT_TARGET:
			col = Color(0.18, 0.82, 0.96, 1.0)
			emit = 1.15
			ground_alpha = 0.36
			show_arch = true
		VisualState.UPCOMING_SECONDARY:
			col = Color(0.95, 0.72, 0.20, 1.0)
			emit = 0.62
			ground_alpha = 0.18
			show_arch = true
		VisualState.START_READY:
			col = Color(0.96, 0.66, 0.16, 1.0)
			emit = 1.25
			ground_alpha = 0.32
			show_arch = true
		VisualState.FINISH_READY:
			col = Color(0.22, 0.92, 0.44, 1.0)
			emit = 1.35
			ground_alpha = 0.38
			show_arch = true

	_gate_mat.albedo_color = col
	_gate_mat.emission = Color(col.r, col.g, col.b, 1.0)
	_gate_mat.emission_energy_multiplier = emit

	_ground_mat.albedo_color = Color(col.r, col.g, col.b, ground_alpha)
	_ground_mat.emission = Color(col.r, col.g, col.b, 1.0)
	_ground_mat.emission_energy_multiplier = emit * 0.55

	var arch_vis := show_arch or is_finish_gate
	if _top_bar:
		_top_bar.visible = arch_vis
	if _top_led:
		_top_led.visible = arch_vis
	if _center_pod:
		_center_pod.visible = arch_vis
	if _label_3d:
		_label_3d.visible = arch_vis
		_label_3d.modulate = Color(col.r, col.g, col.b, 1.0)
		if is_finish_gate:
			_label_3d.text = "NEXT: FINISH" if state == VisualState.UPCOMING_SECONDARY else "START / FINISH"
		else:
			_label_3d.text = ("NEXT: CP %d" % (checkpoint_index + 1)) if state == VisualState.UPCOMING_SECONDARY else ("CP %d" % (checkpoint_index + 1))


func get_visual_state() -> VisualState:
	return _visual_state


func _on_body_entered(body: Node3D) -> void:
	if body and body.is_in_group("vehicle"):
		gate_triggered.emit(self, body)
