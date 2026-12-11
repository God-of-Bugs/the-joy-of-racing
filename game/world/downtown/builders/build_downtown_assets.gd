## Headless builder script that generates all Nayagarh Downtown .tres, .res, and .tscn assets.
extends SceneTree

const MatLib := preload("res://game/world/downtown/builders/downtown_material_library.gd")
const RoadBuilder := preload("res://game/world/downtown/builders/downtown_road_builder.gd")
const BldgBuilder := preload("res://game/world/downtown/builders/downtown_building_builder.gd")
const PropBuilder := preload("res://game/world/downtown/builders/downtown_prop_builder.gd")


func _init() -> void:
	print("[NayagarhBuilder] Loading shared materials & building Downtown PBR library...")
	var mats := MatLib.load_or_build_all()

	print("[NayagarhBuilder] Building modular 64x64 road & sidewalk chunks...")
	RoadBuilder.build_all(mats)

	print("[NayagarhBuilder] Building modern Indian metropolitan towers, mall, showroom & landmarks...")
	BldgBuilder.build_all(mats)

	print("[NayagarhBuilder] Building Indian urban street furniture, signals, gantry, auto-rickshaw & kiosks...")
	PropBuilder.build_all(mats)

	print("[NayagarhBuilder] Complete!")
	quit(0)
