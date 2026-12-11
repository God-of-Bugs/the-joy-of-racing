## Reusable geometry and scene-building primitives for Nayagarh Downtown modular assets.
class_name DowntownMeshHelper
extends RefCounted


static func get_st(buckets: Dictionary, mat_key: String) -> SurfaceTool:
	if not buckets.has(mat_key):
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		buckets[mat_key] = st
	return buckets[mat_key]


static func add_box(buckets: Dictionary, mat_key: String, center: Vector3, size: Vector3, tile_m: float = 2.0) -> void:
	var st := get_st(buckets, mat_key)
	var hx := size.x * 0.5
	var hy := size.y * 0.5
	var hz := size.z * 0.5
	var x0 := center.x - hx
	var x1 := center.x + hx
	var y0 := center.y - hy
	var y1 := center.y + hy
	var z0 := center.z - hz
	var z1 := center.z + hz
	var inv := 1.0 / maxf(tile_m, 0.05)

	st.set_normal(Vector3.UP)
	st.set_uv(Vector2(x0 * inv, z0 * inv)); st.add_vertex(Vector3(x0, y1, z0))
	st.set_uv(Vector2(x1 * inv, z0 * inv)); st.add_vertex(Vector3(x1, y1, z0))
	st.set_uv(Vector2(x1 * inv, z1 * inv)); st.add_vertex(Vector3(x1, y1, z1))
	st.set_uv(Vector2(x0 * inv, z0 * inv)); st.add_vertex(Vector3(x0, y1, z0))
	st.set_uv(Vector2(x1 * inv, z1 * inv)); st.add_vertex(Vector3(x1, y1, z1))
	st.set_uv(Vector2(x0 * inv, z1 * inv)); st.add_vertex(Vector3(x0, y1, z1))

	st.set_normal(Vector3.DOWN)
	st.set_uv(Vector2(x0 * inv, z1 * inv)); st.add_vertex(Vector3(x0, y0, z1))
	st.set_uv(Vector2(x1 * inv, z1 * inv)); st.add_vertex(Vector3(x1, y0, z1))
	st.set_uv(Vector2(x1 * inv, z0 * inv)); st.add_vertex(Vector3(x1, y0, z0))
	st.set_uv(Vector2(x0 * inv, z1 * inv)); st.add_vertex(Vector3(x0, y0, z1))
	st.set_uv(Vector2(x1 * inv, z0 * inv)); st.add_vertex(Vector3(x1, y0, z0))
	st.set_uv(Vector2(x0 * inv, z0 * inv)); st.add_vertex(Vector3(x0, y0, z0))

	st.set_normal(Vector3.BACK)
	st.set_uv(Vector2(x0 * inv, -y1 * inv)); st.add_vertex(Vector3(x0, y1, z1))
	st.set_uv(Vector2(x1 * inv, -y1 * inv)); st.add_vertex(Vector3(x1, y1, z1))
	st.set_uv(Vector2(x1 * inv, -y0 * inv)); st.add_vertex(Vector3(x1, y0, z1))
	st.set_uv(Vector2(x0 * inv, -y1 * inv)); st.add_vertex(Vector3(x0, y1, z1))
	st.set_uv(Vector2(x1 * inv, -y0 * inv)); st.add_vertex(Vector3(x1, y0, z1))
	st.set_uv(Vector2(x0 * inv, -y0 * inv)); st.add_vertex(Vector3(x0, y0, z1))

	st.set_normal(Vector3.FORWARD)
	st.set_uv(Vector2(-x1 * inv, -y1 * inv)); st.add_vertex(Vector3(x1, y1, z0))
	st.set_uv(Vector2(-x0 * inv, -y1 * inv)); st.add_vertex(Vector3(x0, y1, z0))
	st.set_uv(Vector2(-x0 * inv, -y0 * inv)); st.add_vertex(Vector3(x0, y0, z0))
	st.set_uv(Vector2(-x1 * inv, -y1 * inv)); st.add_vertex(Vector3(x1, y1, z0))
	st.set_uv(Vector2(-x0 * inv, -y0 * inv)); st.add_vertex(Vector3(x0, y0, z0))
	st.set_uv(Vector2(-x1 * inv, -y0 * inv)); st.add_vertex(Vector3(x1, y0, z0))

	st.set_normal(Vector3.RIGHT)
	st.set_uv(Vector2(-z1 * inv, -y1 * inv)); st.add_vertex(Vector3(x1, y1, z1))
	st.set_uv(Vector2(-z0 * inv, -y1 * inv)); st.add_vertex(Vector3(x1, y1, z0))
	st.set_uv(Vector2(-z0 * inv, -y0 * inv)); st.add_vertex(Vector3(x1, y0, z0))
	st.set_uv(Vector2(-z1 * inv, -y1 * inv)); st.add_vertex(Vector3(x1, y1, z1))
	st.set_uv(Vector2(-z0 * inv, -y0 * inv)); st.add_vertex(Vector3(x1, y0, z0))
	st.set_uv(Vector2(-z1 * inv, -y0 * inv)); st.add_vertex(Vector3(x1, y0, z1))

	st.set_normal(Vector3.LEFT)
	st.set_uv(Vector2(z0 * inv, -y1 * inv)); st.add_vertex(Vector3(x0, y1, z0))
	st.set_uv(Vector2(z1 * inv, -y1 * inv)); st.add_vertex(Vector3(x0, y1, z1))
	st.set_uv(Vector2(z1 * inv, -y0 * inv)); st.add_vertex(Vector3(x0, y0, z1))
	st.set_uv(Vector2(z0 * inv, -y1 * inv)); st.add_vertex(Vector3(x0, y1, z0))
	st.set_uv(Vector2(z1 * inv, -y0 * inv)); st.add_vertex(Vector3(x0, y0, z1))
	st.set_uv(Vector2(z0 * inv, -y0 * inv)); st.add_vertex(Vector3(x0, y0, z0))


static func add_uv_panel_x(buckets: Dictionary, mat_key: String, center: Vector3, width_z: float, height_y: float, facing_x: float, uv_scale_x: float = 1.0, uv_scale_y: float = 1.0) -> void:
	var st := get_st(buckets, mat_key)
	var hw := width_z * 0.5
	var hh := height_y * 0.5
	var x := center.x
	var y0 := center.y - hh
	var y1 := center.y + hh
	var z0 := center.z - hw
	var z1 := center.z + hw
	if facing_x > 0.0:
		st.set_normal(Vector3.RIGHT)
		st.set_uv(Vector2(0, 0)); st.add_vertex(Vector3(x, y1, z1))
		st.set_uv(Vector2(uv_scale_x, 0)); st.add_vertex(Vector3(x, y1, z0))
		st.set_uv(Vector2(uv_scale_x, uv_scale_y)); st.add_vertex(Vector3(x, y0, z0))
		st.set_uv(Vector2(0, 0)); st.add_vertex(Vector3(x, y1, z1))
		st.set_uv(Vector2(uv_scale_x, uv_scale_y)); st.add_vertex(Vector3(x, y0, z0))
		st.set_uv(Vector2(0, uv_scale_y)); st.add_vertex(Vector3(x, y0, z1))
	else:
		st.set_normal(Vector3.LEFT)
		st.set_uv(Vector2(0, 0)); st.add_vertex(Vector3(x, y1, z0))
		st.set_uv(Vector2(uv_scale_x, 0)); st.add_vertex(Vector3(x, y1, z1))
		st.set_uv(Vector2(uv_scale_x, uv_scale_y)); st.add_vertex(Vector3(x, y0, z1))
		st.set_uv(Vector2(0, 0)); st.add_vertex(Vector3(x, y1, z0))
		st.set_uv(Vector2(uv_scale_x, uv_scale_y)); st.add_vertex(Vector3(x, y0, z1))
		st.set_uv(Vector2(0, uv_scale_y)); st.add_vertex(Vector3(x, y0, z0))


static func add_uv_panel_z(buckets: Dictionary, mat_key: String, center: Vector3, width_x: float, height_y: float, facing_z: float, uv_scale_x: float = 1.0, uv_scale_y: float = 1.0) -> void:
	var st := get_st(buckets, mat_key)
	var hw := width_x * 0.5
	var hh := height_y * 0.5
	var z := center.z
	var y0 := center.y - hh
	var y1 := center.y + hh
	var x0 := center.x - hw
	var x1 := center.x + hw
	if facing_z > 0.0:
		st.set_normal(Vector3.BACK)
		st.set_uv(Vector2(0, 0)); st.add_vertex(Vector3(x0, y1, z))
		st.set_uv(Vector2(uv_scale_x, 0)); st.add_vertex(Vector3(x1, y1, z))
		st.set_uv(Vector2(uv_scale_x, uv_scale_y)); st.add_vertex(Vector3(x1, y0, z))
		st.set_uv(Vector2(0, 0)); st.add_vertex(Vector3(x0, y1, z))
		st.set_uv(Vector2(uv_scale_x, uv_scale_y)); st.add_vertex(Vector3(x1, y0, z))
		st.set_uv(Vector2(0, uv_scale_y)); st.add_vertex(Vector3(x0, y0, z))
	else:
		st.set_normal(Vector3.FORWARD)
		st.set_uv(Vector2(0, 0)); st.add_vertex(Vector3(x1, y1, z))
		st.set_uv(Vector2(uv_scale_x, 0)); st.add_vertex(Vector3(x0, y1, z))
		st.set_uv(Vector2(uv_scale_x, uv_scale_y)); st.add_vertex(Vector3(x0, y0, z))
		st.set_uv(Vector2(0, 0)); st.add_vertex(Vector3(x1, y1, z))
		st.set_uv(Vector2(uv_scale_x, uv_scale_y)); st.add_vertex(Vector3(x0, y0, z))
		st.set_uv(Vector2(0, uv_scale_y)); st.add_vertex(Vector3(x1, y0, z))


static func add_tapered_cylinder(buckets: Dictionary, mat_key: String, p0: Vector3, p1: Vector3, r0: float, r1: float, segs: int = 10, tile_m: float = 1.5) -> void:
	var st := get_st(buckets, mat_key)
	var axis := p1 - p0
	var h := axis.length()
	if h < 0.001:
		return
	var up := axis / h
	var ref := Vector3.FORWARD if absf(up.dot(Vector3.FORWARD)) < 0.9 else Vector3.RIGHT
	var tangent := up.cross(ref).normalized()
	var bitangent := up.cross(tangent).normalized()
	for i in range(segs):
		var a0 := float(i) / float(segs) * TAU
		var a1 := float(i + 1) / float(segs) * TAU
		var d0 := tangent * cos(a0) + bitangent * sin(a0)
		var d1 := tangent * cos(a1) + bitangent * sin(a1)
		var v00 := p0 + d0 * r0; var v10 := p0 + d1 * r0
		var v01 := p1 + d0 * r1; var v11 := p1 + d1 * r1
		var u0 := float(i) / float(segs); var u1 := float(i + 1) / float(segs)
		var vh := h / tile_m
		st.set_normal(d0); st.set_uv(Vector2(u0, 0.0)); st.add_vertex(v01)
		st.set_normal(d1); st.set_uv(Vector2(u1, 0.0)); st.add_vertex(v11)
		st.set_normal(d1); st.set_uv(Vector2(u1, vh)); st.add_vertex(v10)
		st.set_normal(d0); st.set_uv(Vector2(u0, 0.0)); st.add_vertex(v01)
		st.set_normal(d1); st.set_uv(Vector2(u1, vh)); st.add_vertex(v10)
		st.set_normal(d0); st.set_uv(Vector2(u0, vh)); st.add_vertex(v00)
		st.set_normal(up)
		st.set_uv(Vector2(0.5, 0.5)); st.add_vertex(p1)
		st.set_uv(Vector2(0.5 + cos(a1) * 0.5, 0.5 + sin(a1) * 0.5)); st.add_vertex(v11)
		st.set_uv(Vector2(0.5 + cos(a0) * 0.5, 0.5 + sin(a0) * 0.5)); st.add_vertex(v01)


static func add_cable_sag(buckets: Dictionary, mat_key: String, p0: Vector3, p1: Vector3, sag: float = 0.45, segs: int = 8) -> void:
	var prev := p0
	for i in range(1, segs + 1):
		var t := float(i) / float(segs)
		var pt := p0.lerp(p1, t)
		pt.y -= sag * 4.0 * t * (1.0 - t)
		add_tapered_cylinder(buckets, mat_key, prev, pt, 0.016, 0.016, 5, 1.0)
		prev = pt


static func add_collider(body: StaticBody3D, center: Vector3, size: Vector3) -> void:
	var cs := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = size
	cs.shape = box
	cs.position = center
	body.add_child(cs)


static func commit_and_save_mesh(buckets: Dictionary, mats: Dictionary, mesh_path: String) -> ArrayMesh:
	var mesh := ArrayMesh.new()
	var idx := 0
	for mat_key in buckets.keys():
		var st: SurfaceTool = buckets[mat_key]
		st.generate_tangents()
		st.commit(mesh)
		if mats.has(mat_key):
			mesh.surface_set_material(idx, mats[mat_key])
		idx += 1
	ResourceSaver.save(mesh, mesh_path)
	return load(mesh_path) as ArrayMesh


static func save_scene(root: Node, scene_path: String) -> void:
	for c in root.get_children():
		_set_owner_recursive(c, root)
	var ps := PackedScene.new()
	ps.pack(root)
	ResourceSaver.save(ps, scene_path)
	root.queue_free()


static func _set_owner_recursive(node: Node, owner: Node) -> void:
	node.owner = owner
	for c in node.get_children():
		_set_owner_recursive(c, owner)
