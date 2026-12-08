extends RefCounted
class_name AsteroidModel
## Modelo de asteroide: usa o GLB base exportado (asteroid_base.glb).
## Mantém a API antiga (6 "modelos") para compatibilidade.

const MODEL_COUNT := 1
const MODEL_NAMES := ["asteroid_base"]
const MODEL_PATH := "res://assets/models/Asteroid/asteroid_base.glb"
const SIZE_QUANTUM := 0.02

static var _src_mesh: Mesh = null
static var _src_size: Vector3 = Vector3.ONE
static var _mesh_cache: Dictionary = {}


static func _ensure_loaded() -> void:
	if _src_mesh != null:
		return
	if not ResourceLoader.exists(MODEL_PATH):
		return
	var res := load(MODEL_PATH)
	if res is PackedScene:
		var inst: Node = (res as PackedScene).instantiate()
		_src_mesh = _find_mesh(inst)
		inst.free()
	elif res is Mesh:
		_src_mesh = res
	if _src_mesh != null:
		var aabb := _src_mesh.get_aabb()
		_src_size = Vector3(maxf(aabb.size.x, 0.001), maxf(aabb.size.y, 0.001), maxf(aabb.size.z, 0.001))


static func _find_mesh(node: Node) -> Mesh:
	if node is MeshInstance3D:
		var mi := node as MeshInstance3D
		if mi.mesh != null:
			return mi.mesh
	for c in node.get_children():
		var m := _find_mesh(c)
		if m != null:
			return m
	return null


static func random_model(_rng: RandomNumberGenerator = null) -> int:
	return 0


static func model_name(_model: int) -> String:
	return MODEL_NAMES[0]


static func build(_model: int, size: Vector3) -> Mesh:
	_ensure_loaded()
	if _src_mesh == null:
		return null
	var qx := snappedf(maxf(size.x, 0.01), SIZE_QUANTUM)
	var qy := snappedf(maxf(size.y, 0.01), SIZE_QUANTUM)
	var qz := snappedf(maxf(size.z, 0.01), SIZE_QUANTUM)
	var key := "base_%.2f_%.2f_%.2f" % [qx, qy, qz]
	if _mesh_cache.has(key):
		return _mesh_cache[key]
	var mesh := _scale_mesh(_src_mesh, qx, qy, qz)
	_mesh_cache[key] = mesh
	return mesh


static func _scale_mesh(src: Mesh, tx: float, ty: float, tz: float) -> ArrayMesh:
	var sx := tx / maxf(_src_size.x, 0.001)
	var sy := ty / maxf(_src_size.y, 0.001)
	var sz := tz / maxf(_src_size.z, 0.001)
	var out := ArrayMesh.new()
	for si in range(src.get_surface_count()):
		var arrays := src.surface_get_arrays(si)
		var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var new_verts := PackedVector3Array()
		new_verts.resize(verts.size())
		for i in range(verts.size()):
			var v := verts[i]
			new_verts[i] = Vector3(v.x * sx, v.y * sy, v.z * sz)
		arrays[Mesh.ARRAY_VERTEX] = new_verts
		var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
		if normals != null and normals.size() == verts.size():
			var nn := PackedVector3Array()
			nn.resize(normals.size())
			for i in range(normals.size()):
				var n := Vector3(normals[i].x / maxf(sx, 0.001), normals[i].y / maxf(sy, 0.001), normals[i].z / maxf(sz, 0.001)).normalized()
				nn[i] = n
			arrays[Mesh.ARRAY_NORMAL] = nn
		out.add_surface_from_arrays(src.surface_get_primitive_type(si), arrays)
		var mat := src.surface_get_material(si)
		if mat != null:
			out.surface_set_material(out.get_surface_count() - 1, mat)
	return out
