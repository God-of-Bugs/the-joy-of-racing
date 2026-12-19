## Persistent Surya Motors Showroom Entrance Interactable for THE JOY OF RACING.
## Uses StreetInteractable on physics layer 2 with zero layer-1 colliders so line-of-sight
## and vehicle exit [E] controls never conflict.
class_name ShowroomEntrance
extends Node3D

signal garage_requested(by: Node)

const DEFAULT_WORLD_POS := Vector3(12.5, 0.14, -85.0)
const PROMPT_OPEN_GARAGE := "Open Garage"
const INTERACT_RADIUS := 2.0

## Brand-matched to Surya Motors storefront signage (`sign_surya_motors.png`) and NAYAGARH HUD accents.
const COLOR_PANEL_DARK := Color(0.055, 0.075, 0.115, 1.0)
const COLOR_SURYA_GOLD := Color(0.92, 0.65, 0.20, 1.0)
const COLOR_ENTER_CYAN := Color(0.32, 0.85, 0.95, 1.0)
const COLOR_SIGN_WHITE := Color(0.96, 0.97, 0.99, 1.0)

var _interact_area: StreetInteractable = null


func configure() -> void:
	name = "ShowroomEntrance"

	for child in get_children():
		child.queue_free()
	_interact_area = null

	var panel_mat := StandardMaterial3D.new()
	panel_mat.albedo_color = COLOR_PANEL_DARK
	panel_mat.metallic = 0.55
	panel_mat.roughness = 0.34

	var gold_mat := StandardMaterial3D.new()
	gold_mat.albedo_color = COLOR_SURYA_GOLD
	gold_mat.metallic = 0.25
	gold_mat.roughness = 0.28
	gold_mat.emission_enabled = true
	gold_mat.emission = COLOR_SURYA_GOLD
	gold_mat.emission_energy_multiplier = 1.45

	var gold_badge_mat := StandardMaterial3D.new()
	gold_badge_mat.albedo_color = COLOR_SURYA_GOLD
	gold_badge_mat.emission_enabled = true
	gold_badge_mat.emission = COLOR_SURYA_GOLD
	gold_badge_mat.emission_energy_multiplier = 0.65

	var cyan_mat := StandardMaterial3D.new()
	cyan_mat.albedo_color = COLOR_ENTER_CYAN
	cyan_mat.emission_enabled = true
	cyan_mat.emission = COLOR_ENTER_CYAN
	cyan_mat.emission_energy_multiplier = 1.6

	_build_entrance_pad(panel_mat, gold_mat)
	_build_directional_chevrons(cyan_mat, gold_mat)
	_build_garage_portal_arch(panel_mat, gold_mat, gold_badge_mat, cyan_mat)
	_build_curbside_totem_pylon(panel_mat, gold_mat, gold_badge_mat, cyan_mat)

	var light := OmniLight3D.new()
	light.name = "ShowroomMarkerLight"
	light.light_color = COLOR_SURYA_GOLD
	light.light_energy = 1.55
	light.omni_range = 7.2
	light.position = Vector3(-0.15, 2.35, 0.0)
	add_child(light)

	_interact_area = StreetInteractable.new()
	_interact_area.name = "ShowroomInteractable"
	_interact_area.position = Vector3(0.0, 1.0, 0.0)
	_interact_area.prompt_text = PROMPT_OPEN_GARAGE
	var cshape := CollisionShape3D.new()
	var sph := SphereShape3D.new()
	sph.radius = INTERACT_RADIUS
	cshape.shape = sph
	_interact_area.add_child(cshape)
	_interact_area.interacted.connect(_on_interactable_triggered)
	add_child(_interact_area)


func _build_entrance_pad(panel_mat: StandardMaterial3D, gold_mat: StandardMaterial3D) -> void:
	_add_box("EntrancePad", Vector3(1.36, 0.04, 1.56), Vector3(0.0, 0.02, 0.0), panel_mat)
	for side_z in [-0.76, 0.76]:
		_add_box("PadTrimZ", Vector3(1.40, 0.046, 0.055), Vector3(0.0, 0.023, side_z), gold_mat)
	for side_x in [-0.66, 0.66]:
		_add_box("PadTrimX", Vector3(0.055, 0.046, 1.47), Vector3(side_x, 0.023, 0.0), gold_mat)


func _build_directional_chevrons(cyan_mat: StandardMaterial3D, gold_mat: StandardMaterial3D) -> void:
	# Flush sidewalk chevrons from curb edge (x=-3.15) leading east (+X) to EntrancePad.
	var x_offsets: Array[float] = [-3.15, -2.25, -1.35]
	for idx in range(x_offsets.size()):
		var cx: float = x_offsets[idx]
		var mat := gold_mat if idx == x_offsets.size() - 1 else cyan_mat
		for wing_sign in [-1.0, 1.0]:
			var wing := _add_box(
				"GuideChevron_%d" % idx,
				Vector3(0.42, 0.018, 0.09),
				Vector3(cx, 0.012, wing_sign * 0.145),
				mat
			)
			wing.rotation.y = wing_sign * deg_to_rad(42.0)


func _build_garage_portal_arch(
	panel_mat: StandardMaterial3D,
	gold_mat: StandardMaterial3D,
	gold_badge_mat: StandardMaterial3D,
	cyan_mat: StandardMaterial3D
) -> void:
	const ARCH_X := 0.58
	const PILLAR_HALF_Z := 1.68

	for side_z in [-PILLAR_HALF_Z, PILLAR_HALF_Z]:
		_add_box("PortalPillar", Vector3(0.18, 3.16, 0.20), Vector3(ARCH_X, 1.58, side_z), panel_mat)
		_add_box("PortalPillarAccent", Vector3(0.04, 2.92, 0.045), Vector3(ARCH_X - 0.10, 1.58, side_z), gold_mat)

	# Main Surya Motors branded header fascia facing -X (road & delivery bay), below the 5.56m canopy
	const HEADER_W := 3.78
	_add_box("PortalHeader", Vector3(0.28, 0.96, HEADER_W), Vector3(ARCH_X, 3.28, 0.0), panel_mat)
	_add_box("HeaderTrimTop", Vector3(0.32, 0.048, HEADER_W + 0.06), Vector3(ARCH_X, 3.78, 0.0), gold_mat)
	_add_box("HeaderTrimBottom", Vector3(0.32, 0.042, HEADER_W + 0.06), Vector3(ARCH_X, 2.78, 0.0), gold_mat)
	for edge_z in [-HEADER_W * 0.5 - 0.01, HEADER_W * 0.5 + 0.01]:
		_add_box("HeaderTrimSide", Vector3(0.32, 1.00, 0.045), Vector3(ARCH_X, 3.28, edge_z), gold_mat)

	# Left amber-gold badge block echoing Surya Motors' main facade signage
	const BADGE_Z := -1.26
	const FACE_X := ARCH_X - 0.155
	_add_box("GarageBadgePlate", Vector3(0.025, 0.72, 0.76), Vector3(ARCH_X - 0.138, 3.28, BADGE_Z), gold_badge_mat)
	for roof_sign in [-1.0, 1.0]:
		var roof_bar := _add_box(
			"GarageIconRoof",
			Vector3(0.028, 0.045, 0.30),
			Vector3(FACE_X, 3.43, BADGE_Z + roof_sign * 0.125),
			panel_mat
		)
		roof_bar.rotation.x = roof_sign * deg_to_rad(28.0)
	for post_z in [BADGE_Z - 0.21, BADGE_Z + 0.21]:
		_add_box("GarageIconPost", Vector3(0.028, 0.28, 0.045), Vector3(FACE_X, 3.19, post_z), panel_mat)
	for slat_y in [3.09, 3.17, 3.25]:
		_add_box("GarageIconSlat", Vector3(0.026, 0.036, 0.30), Vector3(FACE_X, slat_y, BADGE_Z), panel_mat)

	# Bold white GARAGE title + cyan/gold ENTER subtitle facing -X
	const LABEL_Z := 0.36
	var title_lbl := Label3D.new()
	title_lbl.name = "GarageTitleLabel"
	title_lbl.text = "GARAGE"
	title_lbl.font_size = 82
	title_lbl.outline_size = 12
	title_lbl.pixel_size = 0.0080
	title_lbl.modulate = COLOR_SIGN_WHITE
	title_lbl.position = Vector3(ARCH_X - 0.165, 3.40, LABEL_Z)
	title_lbl.rotation.y = -PI * 0.5
	title_lbl.visibility_range_end = 160.0
	add_child(title_lbl)

	var sub_lbl := Label3D.new()
	sub_lbl.name = "GarageEnterLabel"
	sub_lbl.text = "ENTER"
	sub_lbl.font_size = 34
	sub_lbl.outline_size = 8
	sub_lbl.pixel_size = 0.0080
	sub_lbl.modulate = COLOR_ENTER_CYAN
	sub_lbl.position = Vector3(ARCH_X - 0.165, 2.98, LABEL_Z)
	sub_lbl.rotation.y = -PI * 0.5
	sub_lbl.visibility_range_end = 130.0
	add_child(sub_lbl)


func _build_curbside_totem_pylon(
	panel_mat: StandardMaterial3D,
	gold_mat: StandardMaterial3D,
	gold_badge_mat: StandardMaterial3D,
	cyan_mat: StandardMaterial3D
) -> void:
	# Dealership totem monolith near south edge of Surya Motors frontage (world x=9.65, z=-81.75),
	# 1.15m inside the Vikas Marg curb and 3.25m south of the walkway so both northbound and
	# southbound drivers see GARAGE / ENTER past sidewalk trees with zero overlap on the portal arch.
	const PYLON_X := -2.85
	const PYLON_Z := 4.55
	const PYLON_W := 1.28
	const PYLON_D := 0.22

	_add_box("TotemBase", Vector3(PYLON_W + 0.14, 0.14, PYLON_D + 0.14), Vector3(PYLON_X, 0.07, PYLON_Z), panel_mat)
	_add_box("TotemColumn", Vector3(PYLON_W, 3.25, PYLON_D), Vector3(PYLON_X, 1.72, PYLON_Z), panel_mat)
	_add_box("TotemEdgeOuter", Vector3(0.036, 3.30, PYLON_D + 0.03), Vector3(PYLON_X - PYLON_W * 0.5, 1.72, PYLON_Z), gold_mat)
	_add_box("TotemEdgeInner", Vector3(0.036, 3.30, PYLON_D + 0.03), Vector3(PYLON_X + PYLON_W * 0.5, 1.72, PYLON_Z), gold_mat)
	_add_box("TotemCapTop", Vector3(PYLON_W + 0.06, 0.05, PYLON_D + 0.05), Vector3(PYLON_X, 3.37, PYLON_Z), gold_mat)
	_add_box("TotemBandMid", Vector3(PYLON_W + 0.03, 0.036, PYLON_D + 0.04), Vector3(PYLON_X, 2.02, PYLON_Z), cyan_mat)

	# Double-sided gold garage badge header + GARAGE / ENTER facing both -Z (southbound) and +Z (northbound)
	_add_box("TotemBadgeBar", Vector3(0.76, 0.42, PYLON_D + 0.02), Vector3(PYLON_X, 3.04, PYLON_Z), gold_badge_mat)
	for roof_sign in [-1.0, 1.0]:
		var t_roof := _add_box(
			"TotemIconRoof",
			Vector3(0.24, 0.04, PYLON_D + 0.04),
			Vector3(PYLON_X + roof_sign * 0.10, 3.14, PYLON_Z),
			panel_mat
		)
		t_roof.rotation.z = -roof_sign * deg_to_rad(28.0)
	for post_x in [PYLON_X - 0.17, PYLON_X + 0.17]:
		_add_box("TotemIconPost", Vector3(0.036, 0.22, PYLON_D + 0.04), Vector3(post_x, 2.95, PYLON_Z), panel_mat)
	_add_box("TotemIconSlat", Vector3(0.24, 0.032, PYLON_D + 0.04), Vector3(PYLON_X, 2.96, PYLON_Z), panel_mat)

	for dir_idx in [1.0, -1.0]:
		var t_title := Label3D.new()
		t_title.name = "TotemTitle_%s" % ("S" if dir_idx > 0.0 else "N")
		t_title.text = "GARAGE"
		t_title.font_size = 44
		t_title.outline_size = 9
		t_title.pixel_size = 0.0048
		t_title.modulate = COLOR_SIGN_WHITE
		t_title.position = Vector3(PYLON_X, 2.55, PYLON_Z + dir_idx * (PYLON_D * 0.5 + 0.02))
		t_title.rotation.y = 0.0 if dir_idx > 0.0 else PI
		t_title.visibility_range_end = 160.0
		add_child(t_title)

		var t_sub := Label3D.new()
		t_sub.name = "TotemEnter_%s" % ("S" if dir_idx > 0.0 else "N")
		t_sub.text = "ENTER"
		t_sub.font_size = 26
		t_sub.outline_size = 7
		t_sub.pixel_size = 0.0048
		t_sub.modulate = COLOR_SURYA_GOLD
		t_sub.position = Vector3(PYLON_X, 2.24, PYLON_Z + dir_idx * (PYLON_D * 0.5 + 0.02))
		t_sub.rotation.y = 0.0 if dir_idx > 0.0 else PI
		t_sub.visibility_range_end = 130.0
		add_child(t_sub)


func _add_box(node_name: String, box_size: Vector3, local_pos: Vector3, mat: Material) -> MeshInstance3D:
	var mesh_inst := MeshInstance3D.new()
	mesh_inst.name = node_name
	var box := BoxMesh.new()
	box.size = box_size
	box.material = mat
	mesh_inst.mesh = box
	mesh_inst.position = local_pos
	mesh_inst.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mesh_inst)
	return mesh_inst


func get_interactable() -> StreetInteractable:
	return _interact_area


func _on_interactable_triggered(by: Node) -> void:
	if by == null or not (by is CharacterBody3D) or not by.is_in_group("player"):
		return
	if "control_enabled" in by and not bool(by.control_enabled):
		return
	garage_requested.emit(by)
