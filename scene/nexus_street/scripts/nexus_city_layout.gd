# nexus_city_layout.gd
# Deterministic city block, district, road, and landmark blueprint for NEXUS CITY.
# Coordinates use 64m x 64m chunk modules centered at (cx * 64, 0, cz * 64).
# Chunk (0, 0) preserves the exact approved Hero Street prototype as visual source of truth.
extends RefCounted

const CHUNK_SIZE := 64.0
const CITY_HALF_EXTENT := 2 # Core city spans cx, cz in [-2, +2] (5x5 = 25 blocks = 320m x 320m)
const NATIONAL_RESERVE_CHUNK := Vector2i(0, -2)
const NATIONAL_RESERVE_BUILDING_SCALE := 0.68
const NATIONAL_RESERVE_BUILDING_ORIGIN := Vector3(0.0, 0.15, -132.0)
const NATIONAL_RESERVE_ENTRANCE_POS := Vector3(0.0, 1.5, -118.264)
const NATIONAL_RESERVE_WAYPOINT_POS := Vector3(0.0, 6.0, -118.264)

enum District {
	HERO_COMMERCIAL,
	NATIONAL_RESERVE,
	COMMERCIAL,
	MARKET,
	CORPORATE,
	RESIDENTIAL,
	CIVIC_PARK,
	CIVIC_TRANSIT,
	CIVIC_PLAZA,
	PERIMETER_EDGE
}


static func world_to_chunk(pos: Vector3) -> Vector2i:
	return Vector2i(
		int(floorf((pos.x + CHUNK_SIZE * 0.5) / CHUNK_SIZE)),
		int(floorf((pos.z + CHUNK_SIZE * 0.5) / CHUNK_SIZE))
	)


static func chunk_to_world_center(chunk: Vector2i) -> Vector3:
	return Vector3(float(chunk.x) * CHUNK_SIZE, 0.0, float(chunk.y) * CHUNK_SIZE)


static func get_district(chunk: Vector2i) -> int:
	if abs(chunk.x) > CITY_HALF_EXTENT or abs(chunk.y) > CITY_HALF_EXTENT:
		return District.PERIMETER_EDGE

	if chunk == Vector2i(0, 0):
		return District.HERO_COMMERCIAL
	if chunk == Vector2i(0, -2):
		return District.NATIONAL_RESERVE
	if chunk == Vector2i(-1, -1):
		return District.CIVIC_PARK
	if chunk == Vector2i(-1, -2):
		return District.CIVIC_TRANSIT
	if chunk == Vector2i(2, 1) or chunk == Vector2i(-2, 2):
		return District.CIVIC_PLAZA

	# Commercial artery & hub
	if chunk in [Vector2i(0, -1), Vector2i(0, 1), Vector2i(-1, 0)]:
		return District.COMMERCIAL

	# East Market / Bazaar District
	if chunk in [Vector2i(1, 0), Vector2i(1, 1), Vector2i(2, 0)]:
		return District.MARKET

	# South-West Corporate Financial & Tech Hub
	if chunk in [Vector2i(-1, 1), Vector2i(-2, 1), Vector2i(-2, 0), Vector2i(-1, 2), Vector2i(0, 2)]:
		return District.CORPORATE

	# North-East & Outer Residential Societies
	return District.RESIDENTIAL


static func get_district_display_name(chunk: Vector2i) -> String:
	match get_district(chunk):
		District.HERO_COMMERCIAL:
			return "Commercial Spine (Sector 7 Hero Street)"
		District.NATIONAL_RESERVE:
			return "Financial Plaza — National Reserve of India"
		District.COMMERCIAL:
			return "Commercial District"
		District.MARKET:
			return "Market District (Old Bazaar)"
		District.CORPORATE:
			return "Corporate & Financial District"
		District.RESIDENTIAL:
			return "Residential District (Housing Societies)"
		District.CIVIC_PARK:
			return "Civic District — Central Park & Plaza"
		District.CIVIC_TRANSIT:
			return "Civic District — Transit Bus Terminal"
		District.CIVIC_PLAZA:
			return "Civic District — Clocktower Square"
		District.PERIMETER_EDGE:
			return "City Ring Boulevard (Perimeter)"
		_:
			return "Nexus City"


static func get_chunk_road_type(chunk: Vector2i) -> String:
	match get_district(chunk):
		District.HERO_COMMERCIAL:
			return "road_ns"
		District.NATIONAL_RESERVE:
			return "plaza_base"
		District.COMMERCIAL:
			return "road_ew" if chunk == Vector2i(-1, 0) else "road_ns"
		District.MARKET:
			return "road_bazaar"
		District.CORPORATE:
			return "road_ns" if ((chunk.x + chunk.y) % 2 == 0) else "plaza_base"
		District.RESIDENTIAL:
			return "road_ew" if (abs(chunk.x + chunk.y) % 2 == 1) else "plaza_base"
		_:
			return "plaza_base"


static func deterministic_hash(cx: int, cz: int, salt: int = 0) -> int:
	var h: int = (cx * 73856093) ^ (cz * 19349663) ^ ((salt + 1337) * 83492791)
	h = (h ^ (h >> 13)) * 1274126177
	h = h ^ (h >> 16)
	return abs(h)
