## Nayagarh Downtown (Day 1) district layout mapping 64m chunks to playable zones & spawns.
class_name StreetCityLayout
extends RefCounted

const CHUNK_SIZE := 64.0
const CITY_HALF_EXTENT_X := 1
const CITY_HALF_EXTENT_Z := 2

const DISTRICTS: Dictionary = {
	"hub": {
		"id": "hub",
		"name": "Nayagarh Civic Hub Plaza",
		"role": "North Circle Meetup & Transit Concourse",
		"beacon_label": "CENTRAL HUB",
		"spawn_player": Vector3(-5.0, 1.05, -138.0),
		"spawn_car": Vector3(-4.5, 0.02, -114.0),
		"spawn_yaw": PI,
		"beacon_pos": Vector3(0.0, 0.15, -142.0),
		"color": Color(0.32, 0.85, 0.96, 1.0),
		"summary": "Nayagarh Civic Hub connects Vikas Marg Main Avenue with dense commercial side streets."
	},
	"downtown": {
		"id": "downtown",
		"name": "Nayagarh Downtown — Vikas Marg",
		"role": "Wide Main Avenue & Commercial Core",
		"beacon_label": "DOWNTOWN AVE",
		"spawn_player": Vector3(-11.4, 1.05, 18.0),
		"spawn_car": Vector3(-5.8, 0.02, 16.0),
		"spawn_yaw": 0.0,
		"beacon_pos": Vector3(-12.8, 0.15, 11.5),
		"color": Color(0.96, 0.64, 0.16, 1.0),
		"summary": "Vikas Marg multi-lane boulevard — Surya One Tower, Nayagarh Central Mall & side-street loops."
	},
	"commercial": {
		"id": "commercial",
		"name": "Downtown West — Bazaar & Cafe Lane",
		"role": "Dense Side Streets & Local Frontage",
		"beacon_label": "WEST SIDE ST",
		"spawn_player": Vector3(-50.0, 1.05, 6.2),
		"spawn_car": Vector3(-61.5, 0.02, 14.0),
		"spawn_yaw": -PI * 0.5,
		"beacon_pos": Vector3(-57.5, 0.15, 6.2),
		"color": Color(0.36, 0.92, 0.62, 1.0),
		"summary": "West side streets featuring Deccan Roastery, Verma Electronics, roadside chai stalls & parking bays."
	},
	"industrial": {
		"id": "industrial",
		"name": "Downtown East — Tech & Auto Corridor",
		"role": "Side Streets, Auto Stand & Service Lanes",
		"beacon_label": "EAST SIDE ST",
		"spawn_player": Vector3(50.0, 1.05, -6.2),
		"spawn_car": Vector3(61.5, 0.02, 14.0),
		"spawn_yaw": PI * 0.5,
		"beacon_pos": Vector3(57.5, 0.15, -6.2),
		"color": Color(0.95, 0.44, 0.24, 1.0),
		"summary": "East Downtown side corridor with Bharat Tech Hub, Auto-Rickshaw Stand & utility lanes."
	},
	"arena": {
		"id": "arena",
		"name": "Downtown North-West — Crossings & Plaza",
		"role": "12m Cross Street & Corner Arcade",
		"beacon_label": "NW PLAZA",
		"spawn_player": Vector3(-56.5, 1.05, -55.0),
		"spawn_car": Vector3(-61.5, 0.02, -48.0),
		"spawn_yaw": -PI * 0.25,
		"beacon_pos": Vector3(-57.0, 0.15, -53.5),
		"color": Color(0.92, 0.28, 0.42, 1.0),
		"summary": "North-West intersection connecting Vikas Marg to the parallel West Side Avenue loop."
	}
}

const BEACON_ORDER: Array[String] = ["hub", "downtown", "commercial", "industrial", "arena"]


static func world_to_chunk(pos: Vector3) -> Vector2i:
	return Vector2i(
		int(floorf((pos.x + CHUNK_SIZE * 0.5) / CHUNK_SIZE)),
		int(floorf((pos.z + CHUNK_SIZE * 0.5) / CHUNK_SIZE))
	)


static func chunk_to_world_center(chunk: Vector2i) -> Vector3:
	return Vector3(float(chunk.x) * CHUNK_SIZE, 0.0, float(chunk.y) * CHUNK_SIZE)


static func get_zone_info(world_pos: Vector3) -> Dictionary:
	var c := world_to_chunk(world_pos)
	if abs(c.x) > CITY_HALF_EXTENT_X or abs(c.y) > CITY_HALF_EXTENT_Z:
		return {"name": "Nayagarh Metro Perimeter", "role": "District Boundary"}
	if c == Vector2i(0, -2):
		return DISTRICTS["hub"]
	if c == Vector2i(0, 2):
		return {"name": "Downtown South Gateway", "role": "South Loop Boulevard & Skyline"}
	if c.x == 0:
		return DISTRICTS["downtown"]
	if c == Vector2i(-1, -1):
		return DISTRICTS["arena"]
	if c.x == -1:
		return DISTRICTS["commercial"]
	if c.x == 1:
		return DISTRICTS["industrial"]
	return {"name": "Nayagarh Downtown", "role": "Metropolitan District"}


static func get_zone_info_for_registry(world_pos: Vector3, registry: Object) -> Dictionary:
	if registry and registry.has_method("get_region_for_world_pos"):
		var reg: Variant = registry.call("get_region_for_world_pos", world_pos)
		if reg != null and "region_id" in reg and String(reg.region_id) != "downtown":
			return {"name": String(reg.display_name), "role": String(reg.region_type).capitalize() + " Region"}
	return get_zone_info(world_pos)
