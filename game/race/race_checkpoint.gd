## Reusable 3D Race Gate / Checkpoint trigger for THE JOY OF RACING.
## Uses collision_layer = 0 and collision_mask = 1 so only PhysicsBody3D vehicles trigger it
## without interfering with player interaction areas (layer 2) or world raycasts (layer 1).
class_name RaceCheckpoint
extends Area3D

signal gate_triggered(gate: RaceCheckpoint, body: Node3D)

enum VisualState { INACTIVE, NEXT_TARGET, UPCOMING_SECONDARY, START_READY, FINISH_READY }

@export var checkpoint_index: int = 0
@export var is_finish_gate: bool = false
@export var gate_label: String = "Checkpoint"

var _col_shape: CollisionShape3D = null
var _left_pillar: MeshInstance3D = null
var _right_pillar: MeshInstance3D = null
var _top_bar: MeshInstance3D = null
var _ground_strip: MeshInstance3D = null
var _gate_mat: StandardMaterial3D = null
var _ground_mat: StandardMaterial3D = null
var _label_3d: Label3D = null
var _visual_state: VisualState = VisualState.INACTIVE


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
	checkpoint_index = idx
	is_finish_gate = finish_gate
	gate_label = label_text
	name = "StartFinishGate" if finish_gate else ("Checkpoint_%02d" % (idx + 1))

	for child in get_children():
		child.queue_free()

	_col_shape = CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = gate_size
	_col_shape.shape = box
	_col_shape.position = Vector3(0.0, gate_size.y * 0.5, 0.0)
	add_child(_col_shape)

	_gate_mat = StandardMaterial3D.new()
	_gate_mat.albedo_color = Color(0.25, 0.78, 0.96, 0.85)
	_gate_mat.emission_enabled = true
	_gate_mat.emission = Color(0.25, 0.78, 0.96)
	_gate_mat.emission_energy_multiplier = 1.6
	_gate_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA

	_ground_mat = StandardMaterial3D.new()
	_ground_mat.albedo_color = Color(0.25, 0.78, 0.96, 0.45)
	_ground_mat.emission_enabled = true
	_ground_mat.emission = Color(0.25, 0.78, 0.96)
	_ground_mat.emission_energy_multiplier = 1.1
	_ground_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA

	var half_w := gate_size.x * 0.5
	var pillar_h := gate_size.y

	_left_pillar = _make_box_mesh(Vector3(0.26, pillar_h, 0.26), Vector3(-half_w, pillar_h * 0.5, 0.0), _gate_mat)
	_right_pillar = _make_box_mesh(Vector3(0.26, pillar_h, 0.26), Vector3(half_w, pillar_h * 0.5, 0.0), _gate_mat)
	_top_bar = _make_box_mesh(Vector3(gate_size.x + 0.26, 0.24, 0.30), Vector3(0.0, pillar_h + 0.12, 0.0), _gate_mat)
	_ground_strip = _make_box_mesh(Vector3(gate_size.x, 0.04, 0.65), Vector3(0.0, 0.03, 0.0), _ground_mat)

	add_child(_left_pillar)
	add_child(_right_pillar)
	add_child(_top_bar)
	add_child(_ground_strip)

	_label_3d = Label3D.new()
	_label_3d.text = "START / FINISH" if finish_gate else ("CP %d" % (idx + 1))
	_label_3d.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_label_3d.font_size = 36
	_label_3d.outline_size = 8
	_label_3d.position = Vector3(0.0, pillar_h + 0.85, 0.0)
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
	var col := Color(0.32, 0.44, 0.54, 0.28)
	var emit := 0.25
	var ground_alpha := 0.12
	var show_arch := false

	match state:
		VisualState.INACTIVE:
			col = Color(0.32, 0.44, 0.54, 0.24)
			emit = 0.20
			ground_alpha = 0.10
			show_arch = false
		VisualState.NEXT_TARGET:
			col = Color(0.24, 0.90, 1.0, 0.92)
			emit = 2.2
			ground_alpha = 0.52
			show_arch = true
		VisualState.UPCOMING_SECONDARY:
			col = Color(0.98, 0.76, 0.22, 0.56)
			emit = 0.82
			ground_alpha = 0.22
			show_arch = true
		VisualState.START_READY:
			col = Color(0.98, 0.68, 0.18, 0.92)
			emit = 2.0
			ground_alpha = 0.48
			show_arch = true
		VisualState.FINISH_READY:
			col = Color(0.28, 0.98, 0.48, 0.95)
			emit = 2.6
			ground_alpha = 0.58
			show_arch = true

	_gate_mat.albedo_color = col
	_gate_mat.emission = Color(col.r, col.g, col.b, 1.0)
	_gate_mat.emission_energy_multiplier = emit

	_ground_mat.albedo_color = Color(col.r, col.g, col.b, ground_alpha)
	_ground_mat.emission = Color(col.r, col.g, col.b, 1.0)
	_ground_mat.emission_energy_multiplier = emit * 0.7

	if _top_bar:
		_top_bar.visible = show_arch or is_finish_gate
	if _label_3d:
		_label_3d.visible = show_arch or is_finish_gate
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
