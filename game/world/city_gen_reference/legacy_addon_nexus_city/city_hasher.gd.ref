# city_hasher.gd
# Deterministic integer hashing algorithms for reproducible procedural generation in NEXUS CITY.
# Produces strictly repeatable, platform-independent pseudo-random values.
class_name CityHasher
extends RefCounted

## Wang/Murmur-inspired 32-bit deterministic integer mixing function.
## Maps any (x, z) coordinate pair and seed to a positive 31-bit integer [0, 0x7FFFFFFF].
static func hash_2i(x: int, z: int, seed_val: int = 0) -> int:
	var h: int = (seed_val ^ 0x9e3779b9) & 0x7FFFFFFF
	h = (h ^ (int(x) * 0x85ebca6b)) & 0x7FFFFFFF
	h = (h ^ ((h >> 13) | ((h << 18) & 0x7FFFFFFF))) & 0x7FFFFFFF
	h = (h ^ (int(z) * 0xc2b2ae35)) & 0x7FFFFFFF
	h = (h ^ ((h >> 16) | ((h << 15) & 0x7FFFFFFF))) & 0x7FFFFFFF
	h = ((h * 0x27d4eb2d) ^ (h >> 15)) & 0x7FFFFFFF
	return h

## Returns a deterministic float normalized in [0.0, 1.0).
static func hash_2i_float(x: int, z: int, seed_val: int = 0) -> float:
	var h: int = hash_2i(x, z, seed_val)
	return float(h) / float(0x7FFFFFFF + 1)

## Returns a deterministic integer in the inclusive range [min_val, max_val].
static func hash_2i_range(x: int, z: int, min_val: int, max_val: int, seed_val: int = 0) -> int:
	if min_val >= max_val:
		return min_val
	var count: int = max_val - min_val + 1
	var h: int = hash_2i(x, z, seed_val)
	return min_val + (h % count)

## Deterministic edge identifier for cross-chunk boundary stitching.
## axis: 0 for an East-West road crossing a North-South boundary (constant X line).
## axis: 1 for a North-South road crossing an East-West boundary (constant Z line).
## line_coord: The world integer boundary coordinate (e.g., chunk X or chunk Z).
## segment_index: The segment/cell index along that boundary.
static func hash_edge(axis: int, line_coord: int, segment_index: int, seed_val: int = 0) -> int:
	var edge_seed: int = (seed_val + (axis * 10007)) & 0x7FFFFFFF
	return hash_2i(line_coord, segment_index, edge_seed)

## Returns a deterministic float in [0.0, 1.0) for a shared edge.
static func hash_edge_float(axis: int, line_coord: int, segment_index: int, seed_val: int = 0) -> float:
	var h: int = hash_edge(axis, line_coord, segment_index, seed_val)
	return float(h) / float(0x7FFFFFFF + 1)
