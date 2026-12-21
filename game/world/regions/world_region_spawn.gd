## Typed region spawn / district beacon descriptor for H3 WorldRegionDefinition.
class_name WorldRegionSpawn
extends Resource

@export var spawn_id: String = ""
@export var display_name: String = ""
@export var role: String = ""
@export var beacon_label: String = ""
@export var player_pos: Vector3 = Vector3.ZERO
@export var car_pos: Vector3 = Vector3.ZERO
@export var spawn_yaw: float = 0.0
@export var beacon_pos: Vector3 = Vector3.ZERO
@export var color: Color = Color(0.32, 0.85, 0.96, 1.0)
@export var summary: String = ""


func to_district_dict() -> Dictionary:
	return {
		"id": spawn_id,
		"name": display_name,
		"role": role,
		"beacon_label": beacon_label,
		"spawn_player": player_pos,
		"spawn_car": car_pos,
		"spawn_yaw": spawn_yaw,
		"beacon_pos": beacon_pos,
		"color": color,
		"summary": summary,
	}


static func from_district_dict(d: Dictionary):
	var sp := new()
	sp.spawn_id = String(d.get("id", ""))
	sp.display_name = String(d.get("name", sp.spawn_id))
	sp.role = String(d.get("role", ""))
	sp.beacon_label = String(d.get("beacon_label", sp.spawn_id.to_upper()))
	sp.player_pos = d.get("spawn_player", Vector3.ZERO) as Vector3
	sp.car_pos = d.get("spawn_car", Vector3.ZERO) as Vector3
	sp.spawn_yaw = float(d.get("spawn_yaw", 0.0))
	sp.beacon_pos = d.get("beacon_pos", Vector3.ZERO) as Vector3
	sp.color = d.get("color", Color.CYAN) as Color
	sp.summary = String(d.get("summary", ""))
	return sp
