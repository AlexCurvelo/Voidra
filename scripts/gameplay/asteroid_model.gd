extends RefCounted
class_name AsteroidModel
## Modelos de asteroide importados (Aster_Small_1..6) usados no lugar das
## formas geométricas (tetra/hexa/octa) nas peças dos aglomerados.
## Cada modelo é escalado ao tamanho pedido (volume equivalente) e cacheado.

const MODEL_COUNT := 6
const MODEL_NAMES := [
	"Aster_Small_1", "Aster_Small_2", "Aster_Small_3",
	"Aster_Small_4", "Aster_Small_5", "Aster_Small_6"
]
# Tamanho médio do modelo normalizado (bbox ~1.0).
const MODEL_SIZE := 1.0
const SIZE_QUANTUM := 0.02

const SCENES := [
	preload("res://assets/models/Asteroid/glb_edited/Aster_Small_1.glb"),
	preload("res://assets/models/Asteroid/glb_edited/Aster_Small_2.glb"),
	preload("res://assets/models/Asteroid/glb_edited/Aster_Small_3.glb"),
	preload("res://assets/models/Asteroid/glb_edited/Aster_Small_4.glb"),
	preload("res://assets/models/Asteroid/glb_edited/Aster_Small_5.glb"),
	preload("res://assets/models/Asteroid/glb_edited/Aster_Small_6.glb"),
]

static var _meshes: Array = []
static var _mesh_cache: Dictionary = {}

static func _ensure_loaded() -> void:
	if _meshes.size() >= MODEL_COUNT:
		return
	for s in SCENES:
		var inst = s.instantiate()
		var mi := _find_mesh_instance(inst)
		_meshes.append(mi.mesh if mi else null)
		inst.queue_free()

static func _find_mesh_instance(node: Node) -> MeshInstance3D:
	if node is MeshInstance3D:
		return node as MeshInstance3D
	for c in node.get_children():
		var r := _find_mesh_instance(c)
		if r:
			return r
	return null

static func random_model(rng: RandomNumberGenerator = null) -> int:
	if rng:
		return rng.randi_range(0, MODEL_COUNT - 1)
	return randi_range(0, MODEL_COUNT - 1)

static func model_name(model: int) -> String:
	var i := clampi(model, 0, MODEL_NAMES.size() - 1)
	return MODEL_NAMES[i]

static func build(model: int, size: Vector3) -> Mesh:
	_ensure_loaded()
	var idx := clampi(model, 0, MODEL_COUNT - 1)
	var qx := snappedf(size.x, SIZE_QUANTUM)
	var qy := snappedf(size.y, SIZE_QUANTUM)
	var qz := snappedf(size.z, SIZE_QUANTUM)
	var key := "%d_%.2f_%.2f_%.2f" % [idx, qx, qy, qz]
	if _mesh_cache.has(key):
		return _mesh_cache[key]
	var src: Mesh = _meshes[idx]
	if src == null:
		return null
	var volume := maxf(qx * qy * qz, 0.0001)
	var side := maxf(pow(volume, 1.0 / 3.0), 0.01)
	var factor := side / MODEL_SIZE
	var mesh := _scale_mesh(src, factor)
	_mesh_cache[key] = mesh
	return mesh

static func _scale_mesh(src: Mesh, factor: float) -> ArrayMesh:
	var arrays := src.surface_get_arrays(0)
	var verts := arrays[Mesh.ARRAY_VERTEX] as PackedVector3Array
	var new_verts := PackedVector3Array()
	for v in verts:
		new_verts.append(v * factor)
	arrays[Mesh.ARRAY_VERTEX] = new_verts
	# scale normals are unchanged direction (unit), keep as is
	var new_mesh := ArrayMesh.new()
	new_mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return new_mesh
