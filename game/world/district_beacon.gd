## Interactive 3D District Beacon for Stage 1 Street City.
## Reuses scripts/interactable.gd without any detective dependencies.
class_name DistrictBeacon
extends Node3D

signal beacon_interacted(district_id: String, summary: String)

var district_id: String = ""
var district_summary: String = ""
var _interact_area: Interactable = null


func configure(id: String, label_text: String, role_text: String, summary: String, col: Color) -> void:
	district_id = id
	district_summary = summary
	name = "Beacon_" + id

	var chassis := MeshInstance3D.new()
	var base_box := BoxMesh.new()
	base_box.size = Vector3(0.76, 0.28, 0.76)
	var base_mat := StandardMaterial3D.new()
	base_mat.albedo_color = Color(0.08, 0.1, 0.14)
	base_mat.metallic = 0.6
	base_mat.roughness = 0.35
	base_box.material = base_mat
	chassis.mesh = base_box
	chassis.position = Vector3(0.0, 0.14, 0.0)
	add_child(chassis)

	var pillar := MeshInstance3D.new()
	var cyl := CylinderMesh.new()
	cyl.top_radius = 0.08
	cyl.bottom_radius = 0.12
	cyl.height = 1.6
	var glow_mat := StandardMaterial3D.new()
	glow_mat.albedo_color = col
	glow_mat.emission_enabled = true
	glow_mat.emission = col
	glow_mat.emission_energy_multiplier = 2.0
	cyl.material = glow_mat
	pillar.mesh = cyl
	pillar.position = Vector3(0.0, 1.05, 0.0)
	add_child(pillar)

	var light := OmniLight3D.new()
	light.light_color = col
	light.light_energy = 1.5
	light.omni_range = 6.5
	light.position = Vector3(0.0, 1.8, 0.0)
	add_child(light)

	var lbl := Label3D.new()
	lbl.text = "%s\n[%s]" % [label_text, role_text.to_upper()]
	lbl.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	lbl.font_size = 28
	lbl.outline_size = 8
	lbl.modulate = col
	lbl.position = Vector3(0.0, 2.35, 0.0)
	add_child(lbl)

	_interact_area = Interactable.new()
	_interact_area.name = "BeaconInteractable"
	_interact_area.position = Vector3(0.0, 1.0, 0.0)
	_interact_area.prompt_text = "Inspect %s" % label_text
	_interact_area.show_narrative_feedback = false
	var cshape := CollisionShape3D.new()
	var sph := SphereShape3D.new()
	sph.radius = 2.1
	cshape.shape = sph
	_interact_area.add_child(cshape)
	_interact_area.interacted.connect(func(_by: Node):
		beacon_interacted.emit(district_id, district_summary)
	)
	add_child(_interact_area)
