# city_coords.gd
# Coordinate conversions for NEXUS CITY hybrid procedural streaming.
# Uses strict integer mathematics for chunk and cell spatial identity.
class_name CityCoords
extends RefCounted

# Default scaling constants
const DEFAULT_CELL_SIZE: float = 20.0
const DEFAULT_CHUNK_CELLS: int = 4
const DEFAULT_CHUNK_SIZE: float = 80.0

## Converts a continuous 3D world position (X, Y, Z) to integer 2D cell coordinates (X, Z).
## Accurately handles negative coordinates via floorf.
static func world_to_cell(pos: Vector3, cell_size: float = DEFAULT_CELL_SIZE) -> Vector2i:
	return Vector2i(
		int(floorf(pos.x / cell_size)),
		int(floorf(pos.z / cell_size))
	)

## Returns the minimum (corner) world coordinate for a cell (Y = 0.0).
static func cell_to_world_min(cell: Vector2i, cell_size: float = DEFAULT_CELL_SIZE) -> Vector3:
	return Vector3(float(cell.x) * cell_size, 0.0, float(cell.y) * cell_size)

## Returns the center world coordinate for a cell (Y = 0.0).
static func cell_to_world_center(cell: Vector2i, cell_size: float = DEFAULT_CELL_SIZE) -> Vector3:
	return Vector3((float(cell.x) + 0.5) * cell_size, 0.0, (float(cell.y) + 0.5) * cell_size)

## Converts a continuous 3D world position to integer 2D chunk coordinates (X, Z).
## Guaranteed seamless continuity across negative coordinates and origin boundaries.
static func world_to_chunk(pos: Vector3, chunk_size: float = DEFAULT_CHUNK_SIZE) -> Vector2i:
	return Vector2i(
		int(floorf(pos.x / chunk_size)),
		int(floorf(pos.z / chunk_size))
	)

## Converts integer cell coordinates to its enclosing integer chunk coordinates.
static func cell_to_chunk(cell: Vector2i, chunk_cells: int = DEFAULT_CHUNK_CELLS) -> Vector2i:
	return Vector2i(
		int(floorf(float(cell.x) / float(chunk_cells))),
		int(floorf(float(cell.y) / float(chunk_cells)))
	)

## Returns the world-space minimum corner origin (X_min, 0, Z_min) of a chunk.
static func chunk_to_world_origin(chunk: Vector2i, chunk_size: float = DEFAULT_CHUNK_SIZE) -> Vector3:
	return Vector3(float(chunk.x) * chunk_size, 0.0, float(chunk.y) * chunk_size)

## Returns the world-space center point of a chunk.
static func chunk_to_world_center(chunk: Vector2i, chunk_size: float = DEFAULT_CHUNK_SIZE) -> Vector3:
	return Vector3((float(chunk.x) + 0.5) * chunk_size, 0.0, (float(chunk.y) + 0.5) * chunk_size)

## Returns an AABB enclosing the chunk volume.
static func chunk_to_aabb(chunk: Vector2i, chunk_size: float = DEFAULT_CHUNK_SIZE, height: float = 120.0) -> AABB:
	return AABB(
		Vector3(float(chunk.x) * chunk_size, 0.0, float(chunk.y) * chunk_size),
		Vector3(chunk_size, height, chunk_size)
	)

## Returns the min and max cell coordinates enclosed by a chunk.
static func chunk_to_cell_range(chunk: Vector2i, chunk_cells: int = DEFAULT_CHUNK_CELLS) -> Dictionary:
	var min_c := Vector2i(chunk.x * chunk_cells, chunk.y * chunk_cells)
	var max_c := Vector2i((chunk.x + 1) * chunk_cells - 1, (chunk.y + 1) * chunk_cells - 1)
	return { "min": min_c, "max": max_c }

## Returns true if a continuous world position falls within the specified chunk.
static func is_point_in_chunk(pos: Vector3, chunk: Vector2i, chunk_size: float = DEFAULT_CHUNK_SIZE) -> bool:
	return world_to_chunk(pos, chunk_size) == chunk
