# road_network.gd
# Procedural road network generator for NEXUS CITY.
# Builds deterministic roadways, striped curbs, paver sidewalks, crosswalks, drainage grates,
# streetlights, bus shelters, and roadside infrastructure across chunk boundaries.
class_name RoadNetwork
extends RefCounted

enum RoadType {
	NONE = 0,
	LOCAL_NS = 1,
	LOCAL_EW = 2,
	AVENUE_NS = 3,
	AVENUE_EW = 4,
	INTERSECTION_LOCAL = 5,
	INTERSECTION_AVENUE = 6
}

## Mathematical positive modulo for consistent coordinate wrapping across negative space.
static func pos_mod(a: int, b: int) -> int:
	var m: int = a % b
	return m + b if m < 0 else m

## Returns the deterministic road classification for any global cell coordinate.
static func get_cell_road_type(cell: Vector2i, config: CityConfig) -> int:
	# Check if inside handcrafted facility core [-45, 45] x [-35, 35]
	var cell_min := CityCoords.cell_to_world_min(cell, config.cell_size)
	var cell_max := cell_min + Vector3(config.cell_size, 10.0, config.cell_size)
	var cell_box := AABB(cell_min, cell_max - cell_min)
	
	# Strict exclusion of facility building footprint (X in [-46, 46], Z in [-36, 36])
	var facility_core := AABB(Vector3(-46.0, -10.0, -36.0), Vector3(92.0, 50.0, 72.0))
	if facility_core.intersects(cell_box):
		return RoadType.NONE
	
	var is_ew_line: bool = (pos_mod(cell.y, config.chunk_cells) == 2)
	var is_ns_line: bool = (pos_mod(cell.x, config.chunk_cells) == 2)
	
	# Macro Avenue intervals (every 2 chunks = 160m)
	var is_ew_avenue: bool = is_ew_line and (pos_mod(cell.y, config.chunk_cells * 2) == 2)
	var is_ns_avenue: bool = is_ns_line and (pos_mod(cell.x, config.chunk_cells * 2) == 2)
	
	if is_ew_line and is_ns_line:
		if is_ew_avenue or is_ns_avenue:
			return RoadType.INTERSECTION_AVENUE
		else:
			return RoadType.INTERSECTION_LOCAL
	elif is_ew_line:
		return RoadType.AVENUE_EW if is_ew_avenue else RoadType.LOCAL_EW
	elif is_ns_line:
		return RoadType.AVENUE_NS if is_ns_avenue else RoadType.LOCAL_NS
	
	return RoadType.NONE

## Generates procedural road and sidewalk geometry for a chunk, attaching to the target Node3D.
static func build_chunk_roads(chunk: Vector2i, config: CityConfig, parent_node: Node3D) -> Dictionary:
	var st_asphalt := SurfaceTool.new()
	var st_paver := SurfaceTool.new()
	var st_curb_yellow := SurfaceTool.new()
	var st_curb_black := SurfaceTool.new()
	var st_marking_white := SurfaceTool.new()
	var st_marking_yellow := SurfaceTool.new()
	var st_manhole := SurfaceTool.new()
	var st_metal_props := SurfaceTool.new()
	var st_signs := SurfaceTool.new()
	var st_foliage := SurfaceTool.new()
	var st_bark := SurfaceTool.new()
	var st_lamp := SurfaceTool.new()
	
	st_asphalt.begin(Mesh.PRIMITIVE_TRIANGLES)
	st_paver.begin(Mesh.PRIMITIVE_TRIANGLES)
	st_curb_yellow.begin(Mesh.PRIMITIVE_TRIANGLES)
	st_curb_black.begin(Mesh.PRIMITIVE_TRIANGLES)
	st_marking_white.begin(Mesh.PRIMITIVE_TRIANGLES)
	st_marking_yellow.begin(Mesh.PRIMITIVE_TRIANGLES)
	st_manhole.begin(Mesh.PRIMITIVE_TRIANGLES)
	st_metal_props.begin(Mesh.PRIMITIVE_TRIANGLES)
	st_signs.begin(Mesh.PRIMITIVE_TRIANGLES)
	st_foliage.begin(Mesh.PRIMITIVE_TRIANGLES)
	st_bark.begin(Mesh.PRIMITIVE_TRIANGLES)
	st_lamp.begin(Mesh.PRIMITIVE_TRIANGLES)
	
	var static_body := StaticBody3D.new()
	static_body.name = "RoadColliders"
	static_body.collision_layer = 1
	static_body.collision_mask = 0
	
	var road_cell_count: int = 0
	var cell_range := CityCoords.chunk_to_cell_range(chunk, config.chunk_cells)
	var cell_min: Vector2i = cell_range["min"]
	var cell_max: Vector2i = cell_range["max"]
	
	# Continuous foundation ground slab across entire chunk
	var chunk_origin := CityCoords.chunk_to_world_origin(chunk, config.chunk_size)
	var chunk_center := CityCoords.chunk_to_world_center(chunk, config.chunk_size)
	var cs_total: float = config.chunk_size
	var facility_core := AABB(Vector3(-46.0, -10.0, -36.0), Vector3(92.0, 50.0, 72.0))
	var chunk_aabb := AABB(chunk_origin, Vector3(cs_total, 10.0, cs_total))
	if not facility_core.encloses(chunk_aabb):
		_add_box_mesh(st_paver, Vector3(chunk_center.x, -0.1, chunk_center.z), Vector3(cs_total, 0.2, cs_total))
		_add_box_collider(static_body, Vector3(chunk_center.x, -0.1, chunk_center.z), Vector3(cs_total, 0.2, cs_total))
	
	for cz in range(cell_min.y, cell_max.y + 1):
		for cx in range(cell_min.x, cell_max.x + 1):
			var cell := Vector2i(cx, cz)
			var road_type := get_cell_road_type(cell, config)
			if road_type == RoadType.NONE:
				continue
			
			road_cell_count += 1
			var cell_world_min := CityCoords.cell_to_world_min(cell, config.cell_size)
			_generate_cell_road(
				cell,
				cell_world_min,
				road_type,
				config,
				st_asphalt,
				st_paver,
				st_curb_yellow,
				st_curb_black,
				st_marking_white,
				st_marking_yellow,
				st_manhole,
				st_metal_props,
				st_signs,
				st_foliage,
				st_bark,
				st_lamp,
				static_body,
				parent_node
			)
	
	var mesh_count: int = 0
	if road_cell_count > 0:
		mesh_count += _commit_mesh(st_asphalt, "RoadAsphalt", "road_asphalt", parent_node)
		mesh_count += _commit_mesh(st_paver, "SidewalkPavers", "sidewalk_paver", parent_node)
		mesh_count += _commit_mesh(st_curb_yellow, "CurbsYellow", "curb_striped_yellow", parent_node)
		mesh_count += _commit_mesh(st_curb_black, "CurbsBlack", "curb_striped_black", parent_node)
		mesh_count += _commit_mesh(st_marking_white, "MarkingsWhite", "road_marking_white", parent_node)
		mesh_count += _commit_mesh(st_marking_yellow, "MarkingsYellow", "road_marking_yellow", parent_node)
		mesh_count += _commit_mesh(st_manhole, "RoadManholes", "manhole_iron", parent_node)
		mesh_count += _commit_mesh(st_metal_props, "StreetPropsMetal", "metal_steel", parent_node)
		mesh_count += _commit_mesh(st_signs, "StreetSigns", "sign_highway_green", parent_node)
		mesh_count += _commit_mesh(st_foliage, "StreetTreesFoliage", "foliage_green", parent_node)
		mesh_count += _commit_mesh(st_bark, "StreetTreesBark", "tree_bark", parent_node)
		mesh_count += _commit_mesh(st_lamp, "StreetlightGlass", "amber_lamp", parent_node)
		
		parent_node.add_child(static_body)
	
	return {
		"road_cells": road_cell_count,
		"meshes_created": mesh_count,
		"colliders_created": static_body.get_child_count()
	}

static func _commit_mesh(st: SurfaceTool, node_name: String, mat_name: String, parent_node: Node3D) -> int:
	var m := st.commit()
	if m and m.get_surface_count() > 0:
		var mi := MeshInstance3D.new()
		mi.name = node_name
		mi.mesh = m
		mi.material_override = CityMaterials.get_material(mat_name)
		parent_node.add_child(mi)
		return 1
	return 0

static func _generate_cell_road(
	cell: Vector2i,
	cell_min: Vector3,
	road_type: int,
	config: CityConfig,
	st_asphalt: SurfaceTool,
	st_paver: SurfaceTool,
	st_curb_y: SurfaceTool,
	st_curb_k: SurfaceTool,
	st_mark_w: SurfaceTool,
	st_mark_y: SurfaceTool,
	st_manhole: SurfaceTool,
	st_metal: SurfaceTool,
	st_signs: SurfaceTool,
	st_foliage: SurfaceTool,
	st_bark: SurfaceTool,
	st_lamp: SurfaceTool,
	static_body: StaticBody3D,
	parent_node: Node3D
) -> void:
	var cs: float = config.cell_size
	var is_avenue: bool = (road_type == RoadType.AVENUE_EW or road_type == RoadType.AVENUE_NS or road_type == RoadType.INTERSECTION_AVENUE)
	var rw: float = config.avenue_road_width if is_avenue else config.local_road_width
	var sw: float = (cs - rw) * 0.5
	var ch: float = config.curb_height # 0.15m
	var curb_w: float = 0.35 # Width of curb stone edge
	
	var cx: float = cell_min.x + cs * 0.5
	var cz: float = cell_min.z + cs * 0.5
	var cell_hash: int = CityHasher.hash_2i(cell.x, cell.y, config.world_seed)
	
	match road_type:
		RoadType.LOCAL_EW, RoadType.AVENUE_EW:
			# Asphalt Roadway along X
			_add_quad_mesh(st_asphalt, Vector3(cell_min.x, 0.0, cz - rw * 0.5), Vector3(cs, 0.0, rw), Vector3.UP)
			_add_box_collider(static_body, Vector3(cx, -0.1, cz), Vector3(cs, 0.2, rw))
			
			# Curbs with Indian black & yellow alternating blocks along North & South road edges
			var curb_z_north: float = cz - rw * 0.5 + curb_w * 0.5
			var curb_z_south: float = cz + rw * 0.5 - curb_w * 0.5
			_add_striped_curb_x(st_curb_y, st_curb_k, cell_min.x, cs, curb_z_north, ch, curb_w)
			_add_striped_curb_x(st_curb_y, st_curb_k, cell_min.x, cs, curb_z_south, ch, curb_w)
			
			# Sidewalk stone pavers (North & South)
			var sw_pave: float = sw - curb_w
			var north_pave_z: float = cell_min.z + sw_pave * 0.5
			var south_pave_z: float = cell_min.z + cs - sw_pave * 0.5
			_add_box_mesh(st_paver, Vector3(cx, ch * 0.5, north_pave_z), Vector3(cs, ch, sw_pave))
			_add_box_collider(static_body, Vector3(cx, ch * 0.5, north_pave_z), Vector3(cs, ch, sw_pave))
			_add_box_mesh(st_paver, Vector3(cx, ch * 0.5, south_pave_z), Vector3(cs, ch, sw_pave))
			_add_box_collider(static_body, Vector3(cx, ch * 0.5, south_pave_z), Vector3(cs, ch, sw_pave))
			
			# Road Lane Markings
			if is_avenue:
				# Avenue Center Concrete Median Divider (0.35m high, 0.8m wide)
				_add_box_mesh(st_paver, Vector3(cx, 0.18, cz), Vector3(cs, 0.35, 0.8))
				_add_box_collider(static_body, Vector3(cx, 0.18, cz), Vector3(cs, 0.35, 0.8))
				# White lane divider dashed lines on both north and south carriageways
				_add_dashed_line_x(st_mark_w, cell_min.x, cs, cz - rw * 0.25, false)
				_add_dashed_line_x(st_mark_w, cell_min.x, cs, cz + rw * 0.25, false)
				# Solid white edge lines near curbs
				_add_solid_line_x(st_mark_w, cell_min.x, cs, cz - rw * 0.5 + curb_w + 0.15)
				_add_solid_line_x(st_mark_w, cell_min.x, cs, cz + rw * 0.5 - curb_w - 0.15)
			else:
				# Local road center yellow dashed line
				_add_dashed_line_x(st_mark_y, cell_min.x, cs, cz, false)
				# Solid white edge lines
				_add_solid_line_x(st_mark_w, cell_min.x, cs, cz - rw * 0.5 + curb_w + 0.15)
				_add_solid_line_x(st_mark_w, cell_min.x, cs, cz + rw * 0.5 - curb_w - 0.15)
				
			# Drainage Grates & Manholes
			_add_drainage_and_manholes_x(st_manhole, cell_min.x, cs, cz, rw, curb_w, cell_hash)
			
			# Street Furniture & Props (Streetlights, Bus stops, Trees, Signs)
			_place_street_props_ew(
				cell_min, cs, cx, cz, rw, sw, ch, is_avenue, cell_hash,
				st_metal, st_signs, st_foliage, st_bark, st_lamp, parent_node
			)

		RoadType.LOCAL_NS, RoadType.AVENUE_NS:
			# Asphalt Roadway along Z
			_add_quad_mesh(st_asphalt, Vector3(cx - rw * 0.5, 0.0, cell_min.z), Vector3(rw, 0.0, cs), Vector3.UP)
			_add_box_collider(static_body, Vector3(cx, -0.1, cz), Vector3(rw, 0.2, cs))
			
			# Curbs with Indian black & yellow alternating blocks along West & East road edges
			var curb_x_west: float = cx - rw * 0.5 + curb_w * 0.5
			var curb_x_east: float = cx + rw * 0.5 - curb_w * 0.5
			_add_striped_curb_z(st_curb_y, st_curb_k, curb_x_west, cell_min.z, cs, ch, curb_w)
			_add_striped_curb_z(st_curb_y, st_curb_k, curb_x_east, cell_min.z, cs, ch, curb_w)
			
			# Sidewalk stone pavers (West & East)
			var sw_pave_ns: float = sw - curb_w
			var west_pave_x: float = cell_min.x + sw_pave_ns * 0.5
			var east_pave_x: float = cell_min.x + cs - sw_pave_ns * 0.5
			_add_box_mesh(st_paver, Vector3(west_pave_x, ch * 0.5, cz), Vector3(sw_pave_ns, ch, cs))
			_add_box_collider(static_body, Vector3(west_pave_x, ch * 0.5, cz), Vector3(sw_pave_ns, ch, cs))
			_add_box_mesh(st_paver, Vector3(east_pave_x, ch * 0.5, cz), Vector3(sw_pave_ns, ch, cs))
			_add_box_collider(static_body, Vector3(east_pave_x, ch * 0.5, cz), Vector3(sw_pave_ns, ch, cs))
			
			# Road Lane Markings
			if is_avenue:
				# Avenue Center Concrete Median Divider
				_add_box_mesh(st_paver, Vector3(cx, 0.18, cz), Vector3(0.8, 0.35, cs))
				_add_box_collider(static_body, Vector3(cx, 0.18, cz), Vector3(0.8, 0.35, cs))
				# White dashed lane dividers
				_add_dashed_line_z(st_mark_w, cx - rw * 0.25, cell_min.z, cs, false)
				_add_dashed_line_z(st_mark_w, cx + rw * 0.25, cell_min.z, cs, false)
				# Solid white edge lines
				_add_solid_line_z(st_mark_w, cx - rw * 0.5 + curb_w + 0.15, cell_min.z, cs)
				_add_solid_line_z(st_mark_w, cx + rw * 0.5 - curb_w - 0.15, cell_min.z, cs)
			else:
				# Local road center yellow dashed line
				_add_dashed_line_z(st_mark_y, cx, cell_min.z, cs, false)
				# Solid white edge lines
				_add_solid_line_z(st_mark_w, cx - rw * 0.5 + curb_w + 0.15, cell_min.z, cs)
				_add_solid_line_z(st_mark_w, cx + rw * 0.5 - curb_w - 0.15, cell_min.z, cs)
				
			# Drainage Grates & Manholes
			_add_drainage_and_manholes_z(st_manhole, cx, cell_min.z, cs, rw, curb_w, cell_hash)
			
			# Street Furniture & Props
			_place_street_props_ns(
				cell_min, cs, cx, cz, rw, sw, ch, is_avenue, cell_hash,
				st_metal, st_signs, st_foliage, st_bark, st_lamp, parent_node
			)

		RoadType.INTERSECTION_LOCAL, RoadType.INTERSECTION_AVENUE:
			# Full intersection asphalt
			_add_quad_mesh(st_asphalt, Vector3(cell_min.x, 0.0, cell_min.z), Vector3(cs, 0.0, cs), Vector3.UP)
			_add_box_collider(static_body, Vector3(cx, -0.1, cz), Vector3(cs, 0.2, cs))
			
			# 4 Corner sidewalk curbs with paver surface
			var sw_c: float = sw
			# Northwest corner
			_add_box_mesh(st_paver, Vector3(cell_min.x + sw_c * 0.5, ch * 0.5, cell_min.z + sw_c * 0.5), Vector3(sw_c, ch, sw_c))
			_add_box_collider(static_body, Vector3(cell_min.x + sw_c * 0.5, ch * 0.5, cell_min.z + sw_c * 0.5), Vector3(sw_c, ch, sw_c))
			# Northeast corner
			_add_box_mesh(st_paver, Vector3(cell_min.x + cs - sw_c * 0.5, ch * 0.5, cell_min.z + sw_c * 0.5), Vector3(sw_c, ch, sw_c))
			_add_box_collider(static_body, Vector3(cell_min.x + cs - sw_c * 0.5, ch * 0.5, cell_min.z + sw_c * 0.5), Vector3(sw_c, ch, sw_c))
			# Southwest corner
			_add_box_mesh(st_paver, Vector3(cell_min.x + sw_c * 0.5, ch * 0.5, cell_min.z + cs - sw_c * 0.5), Vector3(sw_c, ch, sw_c))
			_add_box_collider(static_body, Vector3(cell_min.x + sw_c * 0.5, ch * 0.5, cell_min.z + cs - sw_c * 0.5), Vector3(sw_c, ch, sw_c))
			# Southeast corner
			_add_box_mesh(st_paver, Vector3(cell_min.x + cs - sw_c * 0.5, ch * 0.5, cell_min.z + cs - sw_c * 0.5), Vector3(sw_c, ch, sw_c))
			_add_box_collider(static_body, Vector3(cell_min.x + cs - sw_c * 0.5, ch * 0.5, cell_min.z + cs - sw_c * 0.5), Vector3(sw_c, ch, sw_c))
			
			# Corner curved curb strips
			_add_corner_curbs(st_curb_y, st_curb_k, cell_min, cs, sw_c, ch, curb_w)
			
			# Crosswalk zebra markings on all 4 intersection branches
			_add_crosswalk(st_mark_w, cx, cz, cs, rw, sw_c)
			
			# Solid white stop lines
			_add_stop_lines(st_mark_w, cx, cz, rw)
			
			# Intersection traffic light / high-mast streetlights at corners
			_place_intersection_lighting(cell_min, cs, cx, cz, sw_c, st_metal, st_lamp, parent_node)

# -------------------------------------------------------------
# CURBS & SIDEWALKS
# -------------------------------------------------------------
static func _add_striped_curb_x(st_y: SurfaceTool, st_k: SurfaceTool, start_x: float, length: float, z: float, ch: float, cw: float) -> void:
	var block_len: float = 1.0 # 1 meter alternating yellow and black blocks
	var cur_x: float = start_x
	var is_yellow: bool = true
	while cur_x < start_x + length:
		var l: float = minf(block_len, (start_x + length) - cur_x)
		var center := Vector3(cur_x + l * 0.5, ch * 0.5, z)
		var sz := Vector3(l, ch, cw)
		if is_yellow:
			_add_box_mesh(st_y, center, sz)
		else:
			_add_box_mesh(st_k, center, sz)
		cur_x += l
		is_yellow = not is_yellow

static func _add_striped_curb_z(st_y: SurfaceTool, st_k: SurfaceTool, x: float, start_z: float, length: float, ch: float, cw: float) -> void:
	var block_len: float = 1.0
	var cur_z: float = start_z
	var is_yellow: bool = true
	while cur_z < start_z + length:
		var l: float = minf(block_len, (start_z + length) - cur_z)
		var center := Vector3(x, ch * 0.5, cur_z + l * 0.5)
		var sz := Vector3(cw, ch, l)
		if is_yellow:
			_add_box_mesh(st_y, center, sz)
		else:
			_add_box_mesh(st_k, center, sz)
		cur_z += l
		is_yellow = not is_yellow

static func _add_corner_curbs(st_y: SurfaceTool, st_k: SurfaceTool, cell_min: Vector3, cs: float, sw: float, ch: float, cw: float) -> void:
	# NW corner curb edge
	_add_box_mesh(st_y, Vector3(cell_min.x + sw * 0.5, ch * 0.5, cell_min.z + sw - cw * 0.5), Vector3(sw, ch, cw))
	_add_box_mesh(st_k, Vector3(cell_min.x + sw - cw * 0.5, ch * 0.5, cell_min.z + sw * 0.5), Vector3(cw, ch, sw))
	# NE corner curb edge
	_add_box_mesh(st_k, Vector3(cell_min.x + cs - sw * 0.5, ch * 0.5, cell_min.z + sw - cw * 0.5), Vector3(sw, ch, cw))
	_add_box_mesh(st_y, Vector3(cell_min.x + cs - sw + cw * 0.5, ch * 0.5, cell_min.z + sw * 0.5), Vector3(cw, ch, sw))
	# SW corner curb edge
	_add_box_mesh(st_y, Vector3(cell_min.x + sw * 0.5, ch * 0.5, cell_min.z + cs - sw + cw * 0.5), Vector3(sw, ch, cw))
	_add_box_mesh(st_k, Vector3(cell_min.x + sw - cw * 0.5, ch * 0.5, cell_min.z + cs - sw * 0.5), Vector3(cw, ch, sw))
	# SE corner curb edge
	_add_box_mesh(st_k, Vector3(cell_min.x + cs - sw * 0.5, ch * 0.5, cell_min.z + cs - sw + cw * 0.5), Vector3(sw, ch, cw))
	_add_box_mesh(st_y, Vector3(cell_min.x + cs - sw + cw * 0.5, ch * 0.5, cell_min.z + cs - sw * 0.5), Vector3(cw, ch, sw))

# -------------------------------------------------------------
# DRAINAGE & MANHOLES
# -------------------------------------------------------------
static func _add_drainage_and_manholes_x(st: SurfaceTool, start_x: float, cs: float, cz: float, rw: float, cw: float, h: int) -> void:
	# Circular cast-iron manhole in lane center (offset by hash)
	var mh_x: float = start_x + 5.0 + float(h % 10)
	var mh_z: float = cz - rw * 0.25 if (h % 2 == 0) else cz + rw * 0.25
	_add_box_mesh(st, Vector3(mh_x, 0.01, mh_z), Vector3(0.9, 0.02, 0.9))
	
	# Storm drainage grate set into curb gutter
	var dg_x: float = start_x + 12.0
	_add_box_mesh(st, Vector3(dg_x, 0.01, cz - rw * 0.5 + cw + 0.35), Vector3(1.2, 0.02, 0.55))
	_add_box_mesh(st, Vector3(dg_x + 3.0, 0.01, cz + rw * 0.5 - cw - 0.35), Vector3(1.2, 0.02, 0.55))

static func _add_drainage_and_manholes_z(st: SurfaceTool, cx: float, start_z: float, cs: float, rw: float, cw: float, h: int) -> void:
	var mh_z: float = start_z + 5.0 + float(h % 10)
	var mh_x: float = cx - rw * 0.25 if (h % 2 == 0) else cx + rw * 0.25
	_add_box_mesh(st, Vector3(mh_x, 0.01, mh_z), Vector3(0.9, 0.02, 0.9))
	
	var dg_z: float = start_z + 12.0
	_add_box_mesh(st, Vector3(cx - rw * 0.5 + cw + 0.35, 0.01, dg_z), Vector3(0.55, 0.02, 1.2))
	_add_box_mesh(st, Vector3(cx + rw * 0.5 - cw - 0.35, 0.01, dg_z + 3.0), Vector3(0.55, 0.02, 1.2))

# -------------------------------------------------------------
# STREET FURNITURE & INFRASTRUCTURE
# -------------------------------------------------------------
static func _place_street_props_ew(
	cell_min: Vector3, cs: float, cx: float, cz: float, rw: float, sw: float, ch: float,
	is_avenue: bool, h: int,
	st_metal: SurfaceTool, st_signs: SurfaceTool, st_foliage: SurfaceTool, st_bark: SurfaceTool, st_lamp: SurfaceTool,
	parent_node: Node3D
) -> void:
	var north_sidewalk_z: float = cz - rw * 0.5 - sw * 0.5
	var south_sidewalk_z: float = cz + rw * 0.5 + sw * 0.5
	
	if is_avenue:
		# Double-mast streetlight on central median
		_build_avenue_streetlight(Vector3(cx, 0.35, cz), st_metal, st_lamp, parent_node)
		
		# Modern Indian bus shelter on North sidewalk (every 3rd cell)
		if h % 3 == 0:
			_build_bus_shelter(Vector3(cell_min.x + 6.0, ch, north_sidewalk_z), 0.0, st_metal, st_signs)
			
		# Municipal DP Box on South sidewalk
		if h % 3 == 1:
			_build_dp_box(Vector3(cell_min.x + 14.0, ch, south_sidewalk_z), st_metal)
			
		# Sidewalk Shade Trees
		_build_sidewalk_tree(Vector3(cell_min.x + 16.0, ch, north_sidewalk_z), st_bark, st_foliage)
		_build_sidewalk_tree(Vector3(cell_min.x + 4.0, ch, south_sidewalk_z), st_bark, st_foliage)
		
		# Overhead Highway Directional Signboard (bilingual NH-48 / Central Secretariat)
		if h % 4 == 0:
			_build_overhead_sign(Vector3(cx, 0.0, cz), cs, rw, 0, st_metal, st_signs)
	else:
		# Local street single swan-neck streetlights
		_build_local_streetlight(Vector3(cell_min.x + 4.0, ch, north_sidewalk_z), 1, st_metal, st_lamp, parent_node)
		_build_local_streetlight(Vector3(cell_min.x + 16.0, ch, south_sidewalk_z), -1, st_metal, st_lamp, parent_node)
		
		# Swachh Bharat Dustbins (Blue & Green pair)
		_build_dustbin_pair(Vector3(cell_min.x + 10.0, ch, north_sidewalk_z), st_metal)
		
		# Sidewalk Tree
		_build_sidewalk_tree(Vector3(cell_min.x + 15.0, ch, north_sidewalk_z), st_bark, st_foliage)

static func _place_street_props_ns(
	cell_min: Vector3, cs: float, cx: float, cz: float, rw: float, sw: float, ch: float,
	is_avenue: bool, h: int,
	st_metal: SurfaceTool, st_signs: SurfaceTool, st_foliage: SurfaceTool, st_bark: SurfaceTool, st_lamp: SurfaceTool,
	parent_node: Node3D
) -> void:
	var west_sidewalk_x: float = cx - rw * 0.5 - sw * 0.5
	var east_sidewalk_x: float = cx + rw * 0.5 + sw * 0.5
	
	if is_avenue:
		# Double-mast streetlight on central median
		_build_avenue_streetlight(Vector3(cx, 0.35, cz), st_metal, st_lamp, parent_node)
		
		# Bus shelter on West sidewalk
		if h % 3 == 0:
			_build_bus_shelter(Vector3(west_sidewalk_x, ch, cell_min.z + 6.0), PI * 0.5, st_metal, st_signs)
			
		# Municipal DP Box on East sidewalk
		if h % 3 == 1:
			_build_dp_box(Vector3(east_sidewalk_x, ch, cell_min.z + 14.0), st_metal)
			
		# Sidewalk Trees
		_build_sidewalk_tree(Vector3(west_sidewalk_x, ch, cell_min.z + 16.0), st_bark, st_foliage)
		_build_sidewalk_tree(Vector3(east_sidewalk_x, ch, cell_min.z + 4.0), st_bark, st_foliage)
		
		# Overhead Highway Signboard
		if h % 4 == 0:
			_build_overhead_sign(Vector3(cx, 0.0, cz), cs, rw, 1, st_metal, st_signs)
	else:
		# Local street single-arm streetlights
		_build_local_streetlight(Vector3(west_sidewalk_x, ch, cell_min.z + 4.0), 1, st_metal, st_lamp, parent_node)
		_build_local_streetlight(Vector3(east_sidewalk_x, ch, cell_min.z + 16.0), -1, st_metal, st_lamp, parent_node)
		
		# Swachh Bharat Dustbin pair
		_build_dustbin_pair(Vector3(east_sidewalk_x, ch, cell_min.z + 10.0), st_metal)
		
		# Sidewalk Tree
		_build_sidewalk_tree(Vector3(west_sidewalk_x, ch, cell_min.z + 15.0), st_bark, st_foliage)

static func _build_avenue_streetlight(pos: Vector3, st_metal: SurfaceTool, st_lamp: SurfaceTool, parent_node: Node3D) -> void:
	# Tall 5.5m dual-outreach steel mast
	_add_box_mesh(st_metal, pos + Vector3(0.0, 2.75, 0.0), Vector3(0.24, 5.5, 0.24))
	# Dual outreach arms
	_add_box_mesh(st_metal, pos + Vector3(0.0, 5.2, 0.0), Vector3(2.2, 0.12, 0.12))
	# Sodium vapor luminaires
	_add_box_mesh(st_lamp, pos + Vector3(-1.0, 5.0, 0.0), Vector3(0.45, 0.22, 0.35))
	_add_box_mesh(st_lamp, pos + Vector3(1.0, 5.0, 0.0), Vector3(0.45, 0.22, 0.35))
	
	# Light node
	var light := OmniLight3D.new()
	light.position = pos + Vector3(0.0, 5.4, 0.0)
	light.light_color = Color(1.0, 0.78, 0.35)
	light.light_energy = 1.8
	light.omni_range = 22.0
	light.omni_attenuation = 1.4
	light.shadow_enabled = false
	light.add_to_group("city_streetlights")
	parent_node.add_child(light)

static func _build_local_streetlight(pos: Vector3, arm_dir: int, st_metal: SurfaceTool, st_lamp: SurfaceTool, parent_node: Node3D) -> void:
	# 4.2m pole with curved outreach arm towards street
	_add_box_mesh(st_metal, pos + Vector3(0.0, 2.1, 0.0), Vector3(0.18, 4.2, 0.18))
	var arm_offset := float(arm_dir) * 0.6
	_add_box_mesh(st_metal, pos + Vector3(arm_offset * 0.5, 4.1, 0.0), Vector3(absf(arm_offset), 0.10, 0.10))
	_add_box_mesh(st_lamp, pos + Vector3(arm_offset, 3.95, 0.0), Vector3(0.38, 0.18, 0.28))
	
	var light := OmniLight3D.new()
	light.position = pos + Vector3(arm_offset, 4.2, 0.0)
	light.light_color = Color(1.0, 0.76, 0.38)
	light.light_energy = 1.4
	light.omni_range = 14.0
	light.omni_attenuation = 1.6
	light.shadow_enabled = false
	light.add_to_group("city_streetlights")
	parent_node.add_child(light)

static func _build_bus_shelter(pos: Vector3, rot: float, st_metal: SurfaceTool, st_signs: SurfaceTool) -> void:
	# Modern steel bus shelter (3.2m long, 1.6m wide, 2.6m high)
	# 2 Support posts
	_add_box_mesh(st_metal, pos + Vector3(-1.4, 1.3, 0.0), Vector3(0.12, 2.6, 0.12))
	_add_box_mesh(st_metal, pos + Vector3(1.4, 1.3, 0.0), Vector3(0.12, 2.6, 0.12))
	# Curved steel roof canopy
	_add_box_mesh(st_metal, pos + Vector3(0.0, 2.6, 0.3), Vector3(3.2, 0.10, 1.8))
	# Back ad / route map panel
	_add_box_mesh(st_signs, pos + Vector3(0.0, 1.3, -0.6), Vector3(2.6, 1.8, 0.06))
	# Stainless steel bench
	_add_box_mesh(st_metal, pos + Vector3(0.0, 0.45, -0.2), Vector3(2.4, 0.10, 0.45))
	_add_box_mesh(st_metal, pos + Vector3(-1.0, 0.22, -0.2), Vector3(0.08, 0.45, 0.45))
	_add_box_mesh(st_metal, pos + Vector3(1.0, 0.22, -0.2), Vector3(0.08, 0.45, 0.45))

static func _build_dp_box(pos: Vector3, st_metal: SurfaceTool) -> void:
	# Concrete plinth
	_add_box_mesh(st_metal, pos + Vector3(0.0, 0.15, 0.0), Vector3(1.0, 0.3, 0.6))
	# Metal cabinet (Distribution Pillar)
	_add_box_mesh(st_metal, pos + Vector3(0.0, 0.85, 0.0), Vector3(0.85, 1.1, 0.45))

static func _build_dustbin_pair(pos: Vector3, st_metal: SurfaceTool) -> void:
	# Steel pole
	_add_box_mesh(st_metal, pos + Vector3(0.0, 0.5, 0.0), Vector3(0.06, 1.0, 0.06))
	# Blue bin (Dry)
	_add_box_mesh(st_metal, pos + Vector3(-0.25, 0.55, 0.0), Vector3(0.35, 0.55, 0.35))
	# Green bin (Wet)
	_add_box_mesh(st_metal, pos + Vector3(0.25, 0.55, 0.0), Vector3(0.35, 0.55, 0.35))

static func _build_sidewalk_tree(pos: Vector3, st_bark: SurfaceTool, st_foliage: SurfaceTool) -> void:
	# Concrete tree planter border
	_add_box_mesh(st_bark, pos + Vector3(0.0, 0.08, 0.0), Vector3(1.4, 0.16, 1.4))
	# Trunk
	_add_box_mesh(st_bark, pos + Vector3(0.0, 1.8, 0.0), Vector3(0.32, 3.6, 0.32))
	# Tiered dense green canopy
	_add_box_mesh(st_foliage, pos + Vector3(0.0, 3.8, 0.0), Vector3(2.4, 1.6, 2.4))
	_add_box_mesh(st_foliage, pos + Vector3(0.0, 4.8, 0.0), Vector3(1.8, 1.2, 1.8))

static func _build_overhead_sign(pos: Vector3, cs: float, rw: float, axis: int, st_metal: SurfaceTool, st_signs: SurfaceTool) -> void:
	var span_w: float = rw + 2.0
	if axis == 0:
		# Gantry spans across Z (for EW road)
		_add_box_mesh(st_metal, pos + Vector3(0.0, 3.0, -span_w * 0.5), Vector3(0.25, 6.0, 0.25))
		_add_box_mesh(st_metal, pos + Vector3(0.0, 3.0, span_w * 0.5), Vector3(0.25, 6.0, 0.25))
		_add_box_mesh(st_metal, pos + Vector3(0.0, 5.8, 0.0), Vector3(0.25, 0.3, span_w))
		# Green Signboard
		_add_box_mesh(st_signs, pos + Vector3(0.0, 5.0, 0.0), Vector3(0.12, 1.4, span_w * 0.65))
	else:
		# Gantry spans across X (for NS road)
		_add_box_mesh(st_metal, pos + Vector3(-span_w * 0.5, 3.0, 0.0), Vector3(0.25, 6.0, 0.25))
		_add_box_mesh(st_metal, pos + Vector3(span_w * 0.5, 3.0, 0.0), Vector3(0.25, 6.0, 0.25))
		_add_box_mesh(st_metal, pos + Vector3(0.0, 5.8, 0.0), Vector3(span_w, 0.3, 0.25))
		_add_box_mesh(st_signs, pos + Vector3(0.0, 5.0, 0.0), Vector3(span_w * 0.65, 1.4, 0.12))

static func _place_intersection_lighting(cell_min: Vector3, cs: float, cx: float, cz: float, sw: float, st_metal: SurfaceTool, st_lamp: SurfaceTool, parent_node: Node3D) -> void:
	# Corner streetlight on NW sidewalk corner
	var corner_pos := Vector3(cell_min.x + sw * 0.6, 0.15, cell_min.z + sw * 0.6)
	_build_avenue_streetlight(corner_pos, st_metal, st_lamp, parent_node)

# -------------------------------------------------------------
# ROAD MARKINGS & STRIPES
# -------------------------------------------------------------
static func _add_dashed_line_x(st: SurfaceTool, start_x: float, length: float, z: float, is_avenue: bool) -> void:
	var dash_len: float = 3.0
	var gap_len: float = 2.0
	var step: float = dash_len + gap_len
	var line_w: float = 0.22 if not is_avenue else 0.32
	var y: float = 0.006
	var cur_x: float = start_x
	while cur_x < start_x + length:
		var d_len: float = minf(dash_len, (start_x + length) - cur_x)
		_add_quad_mesh(st, Vector3(cur_x, y, z - line_w * 0.5), Vector3(d_len, 0.0, line_w), Vector3.UP)
		cur_x += step

static func _add_dashed_line_z(st: SurfaceTool, x: float, start_z: float, length: float, is_avenue: bool) -> void:
	var dash_len: float = 3.0
	var gap_len: float = 2.0
	var step: float = dash_len + gap_len
	var line_w: float = 0.22 if not is_avenue else 0.32
	var y: float = 0.006
	var cur_z: float = start_z
	while cur_z < start_z + length:
		var d_len: float = minf(dash_len, (start_z + length) - cur_z)
		_add_quad_mesh(st, Vector3(x - line_w * 0.5, y, cur_z), Vector3(line_w, 0.0, d_len), Vector3.UP)
		cur_z += step

static func _add_solid_line_x(st: SurfaceTool, start_x: float, length: float, z: float) -> void:
	_add_quad_mesh(st, Vector3(start_x, 0.006, z - 0.08), Vector3(length, 0.0, 0.16), Vector3.UP)

static func _add_solid_line_z(st: SurfaceTool, x: float, start_z: float, length: float) -> void:
	_add_quad_mesh(st, Vector3(x - 0.08, 0.006, start_z), Vector3(0.16, 0.0, length), Vector3.UP)

static func _add_crosswalk(st: SurfaceTool, cx: float, cz: float, cs: float, rw: float, sw: float) -> void:
	var stripe_w: float = 0.55
	var gap: float = 0.45
	var y: float = 0.008
	var band_len: float = 2.4
	
	# North entrance
	var start_x: float = cx - rw * 0.5 + 0.6
	var end_x: float = cx + rw * 0.5 - 0.6
	var x: float = start_x
	while x < end_x:
		_add_quad_mesh(st, Vector3(x, y, cz - rw * 0.5 - band_len), Vector3(stripe_w, 0.0, band_len), Vector3.UP)
		x += stripe_w + gap
		
	# South entrance
	x = start_x
	while x < end_x:
		_add_quad_mesh(st, Vector3(x, y, cz + rw * 0.5), Vector3(stripe_w, 0.0, band_len), Vector3.UP)
		x += stripe_w + gap
		
	# West entrance
	var start_z: float = cz - rw * 0.5 + 0.6
	var end_z: float = cz + rw * 0.5 - 0.6
	var z: float = start_z
	while z < end_z:
		_add_quad_mesh(st, Vector3(cx - rw * 0.5 - band_len, y, z), Vector3(band_len, 0.0, stripe_w), Vector3.UP)
		z += stripe_w + gap
		
	# East entrance
	z = start_z
	while z < end_z:
		_add_quad_mesh(st, Vector3(cx + rw * 0.5, y, z), Vector3(band_len, 0.0, stripe_w), Vector3.UP)
		z += stripe_w + gap

static func _add_stop_lines(st: SurfaceTool, cx: float, cz: float, rw: float) -> void:
	var line_w: float = 0.4
	var y: float = 0.008
	# Stop line 3.0m back from crosswalk
	_add_quad_mesh(st, Vector3(cx - rw * 0.5 + 0.6, y, cz - rw * 0.5 - 3.0), Vector3(rw - 1.2, 0.0, line_w), Vector3.UP)
	_add_quad_mesh(st, Vector3(cx - rw * 0.5 + 0.6, y, cz + rw * 0.5 + 2.6), Vector3(rw - 1.2, 0.0, line_w), Vector3.UP)
	_add_quad_mesh(st, Vector3(cx - rw * 0.5 - 3.0, y, cz - rw * 0.5 + 0.6), Vector3(line_w, 0.0, rw - 1.2), Vector3.UP)
	_add_quad_mesh(st, Vector3(cx + rw * 0.5 + 2.6, y, cz - rw * 0.5 + 0.6), Vector3(line_w, 0.0, rw - 1.2), Vector3.UP)

# -------------------------------------------------------------
# CORE GEOMETRY HELPERS (100% PRESERVED CONTRACT)
# -------------------------------------------------------------
static func _add_quad_mesh(st: SurfaceTool, origin: Vector3, size: Vector3, normal: Vector3) -> void:
	var p0 := origin
	var p1 := origin + Vector3(size.x, 0.0, 0.0)
	var p2 := origin + Vector3(size.x, 0.0, size.z)
	var p3 := origin + Vector3(0.0, 0.0, size.z)
	
	st.set_normal(normal)
	st.set_uv(Vector2(0, 0)); st.add_vertex(p0)
	st.set_uv(Vector2(1, 0)); st.add_vertex(p1)
	st.set_uv(Vector2(1, 1)); st.add_vertex(p2)
	
	st.set_uv(Vector2(0, 0)); st.add_vertex(p0)
	st.set_uv(Vector2(1, 1)); st.add_vertex(p2)
	st.set_uv(Vector2(0, 1)); st.add_vertex(p3)

static func _add_box_mesh(st: SurfaceTool, center: Vector3, size: Vector3) -> void:
	var hx: float = size.x * 0.5
	var hy: float = size.y * 0.5
	var hz: float = size.z * 0.5
	
	# Top Face
	var p0 := center + Vector3(-hx, hy, -hz)
	var p1 := center + Vector3(hx, hy, -hz)
	var p2 := center + Vector3(hx, hy, hz)
	var p3 := center + Vector3(-hx, hy, hz)
	
	st.set_normal(Vector3.UP)
	st.set_uv(Vector2(0, 0)); st.add_vertex(p0)
	st.set_uv(Vector2(1, 0)); st.add_vertex(p1)
	st.set_uv(Vector2(1, 1)); st.add_vertex(p2)
	st.set_uv(Vector2(0, 0)); st.add_vertex(p0)
	st.set_uv(Vector2(1, 1)); st.add_vertex(p2)
	st.set_uv(Vector2(0, 1)); st.add_vertex(p3)

	# North Face
	st.set_normal(Vector3.FORWARD)
	st.add_vertex(center + Vector3(-hx, -hy, -hz))
	st.add_vertex(center + Vector3(hx, hy, -hz))
	st.add_vertex(center + Vector3(hx, -hy, -hz))
	st.add_vertex(center + Vector3(-hx, -hy, -hz))
	st.add_vertex(center + Vector3(-hx, hy, -hz))
	st.add_vertex(center + Vector3(hx, hy, -hz))

	# South Face
	st.set_normal(Vector3.BACK)
	st.add_vertex(center + Vector3(-hx, -hy, hz))
	st.add_vertex(center + Vector3(hx, -hy, hz))
	st.add_vertex(center + Vector3(hx, hy, hz))
	st.add_vertex(center + Vector3(-hx, -hy, hz))
	st.add_vertex(center + Vector3(hx, hy, hz))
	st.add_vertex(center + Vector3(-hx, hy, hz))

	# West Face
	st.set_normal(Vector3.LEFT)
	st.add_vertex(center + Vector3(-hx, -hy, -hz))
	st.add_vertex(center + Vector3(-hx, hy, hz))
	st.add_vertex(center + Vector3(-hx, -hy, hz))
	st.add_vertex(center + Vector3(-hx, -hy, -hz))
	st.add_vertex(center + Vector3(-hx, hy, -hz))
	st.add_vertex(center + Vector3(-hx, hy, hz))

	# East Face
	st.set_normal(Vector3.RIGHT)
	st.add_vertex(center + Vector3(hx, -hy, -hz))
	st.add_vertex(center + Vector3(hx, -hy, hz))
	st.add_vertex(center + Vector3(hx, hy, hz))
	st.add_vertex(center + Vector3(hx, -hy, -hz))
	st.add_vertex(center + Vector3(hx, hy, hz))
	st.add_vertex(center + Vector3(hx, -hy, hz))

static func _add_box_collider(static_body: StaticBody3D, center: Vector3, size: Vector3) -> void:
	var col := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = size
	col.shape = box
	col.position = center
	static_body.add_child(col)
