extends RefCounted
class_name ProceduralAsteroid
## Gera asteroides procedurais (icosaedro deformado) sem assets importados.
## Uma malha por (tamanho, seed), cacheada para reuso entre spawns.

const SIZE_QUANTUM := 0.05

static var _mesh_cache: Dictionary = {}

static func build(size: Vector3, seed: int, damage: int = 0) -> Mesh:
	var qx := snappedf(size.x, SIZE_QUANTUM)
	var qy := snappedf(size.y, SIZE_QUANTUM)
	var qz := snappedf(size.z, SIZE_QUANTUM)
	var key := "%d_%.2f_%.2f_%.2f_d%d" % [seed, qx, qy, qz, damage]
	if _mesh_cache.has(key):
		return _mesh_cache[key]
	var mesh := _generate(qx, qy, qz, seed, damage)
	_mesh_cache[key] = mesh
	return mesh

static func _generate(sx: float, sy: float, sz: float, seed: int, damage: int) -> ArrayMesh:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed if seed != 0 else 1
	# Icosaedro base.
	var t: float = (1.0 + sqrt(5.0)) / 2.0
	var verts: Array[Vector3] = [
		Vector3(-1.0, t, 0.0), Vector3(1.0, t, 0.0),
		Vector3(-1.0, -t, 0.0), Vector3(1.0, -t, 0.0),
		Vector3(0.0, -1.0, t), Vector3(0.0, 1.0, t),
		Vector3(0.0, -1.0, -t), Vector3(0.0, 1.0, -t),
		Vector3(t, 0.0, -1.0), Vector3(t, 0.0, 1.0),
		Vector3(-t, 0.0, -1.0), Vector3(-t, 0.0, 1.0)
	]
	for i in range(verts.size()):
		verts[i] = verts[i].normalized()
	var faces: Array = [
		[0, 11, 5], [0, 5, 1], [0, 1, 7], [0, 7, 10], [0, 10, 11],
		[1, 5, 9], [5, 11, 4], [11, 10, 2], [10, 7, 6], [7, 1, 8],
		[3, 9, 4], [3, 4, 2], [3, 2, 6], [3, 6, 8], [3, 8, 9],
		[4, 9, 5], [2, 4, 11], [6, 2, 10], [8, 6, 7], [9, 8, 1]
	]
	# Duas subdivisões.
	for _sub in range(2):
		var midpoints: Dictionary = {}
		var next_faces: Array = []
		for face in faces:
			var a: int = face[0]; var b: int = face[1]; var c: int = face[2]
			var ab := _midpoint(verts, midpoints, a, b)
			var bc := _midpoint(verts, midpoints, b, c)
			var ca := _midpoint(verts, midpoints, c, a)
			next_faces.append([a, ab, ca])
			next_faces.append([b, bc, ab])
			next_faces.append([c, ca, bc])
			next_faces.append([ab, bc, ca])
		faces = next_faces
	# Deformação radial por vértice.
	var displaced: Array[Vector3] = []
	for v in verts:
		var n := _noise(v, seed)
		var r := 0.75 + 0.35 * n  # fator radial [0.4, 1.1]
		displaced.append(v * r)
	# Estados de dano: craters determinísticas (Híbrido A).
	var crng := RandomNumberGenerator.new()
	crng.seed = seed ^ (damage * 0x9E3779B9)
	for _c in range(damage):
		var center := Vector3(crng.randf_range(-1.0, 1.0),
			crng.randf_range(-1.0, 1.0), crng.randf_range(-1.0, 1.0)).normalized()
		var cr := crng.randf_range(0.28, 0.42)
		var depth := crng.randf_range(0.35, 0.55)
		for i in range(displaced.size()):
			var dir := displaced[i].normalized()
			var ang := acos(clampf(dir.dot(center), -1.0, 1.0))
			if ang < cr:
				var f := 1.0 - (ang / cr)
				displaced[i] *= (1.0 - depth * f * f)
	if damage >= 3:
		for i in range(displaced.size()):
			var n2 := _noise(displaced[i] * 2.7, seed + 7)
			displaced[i] *= (0.85 + 0.15 * n2)
	# Escala para o tamanho alvo.
	var maxr := 0.001
	for v in displaced:
		maxr = maxf(maxr, v.length())
	var sx2 := maxf(sx * 0.5, 0.01)
	var sy2 := maxf(sy * 0.5, 0.01)
	var sz2 := maxf(sz * 0.5, 0.01)
	var scale := Vector3(sx2 / maxr, sy2 / maxr, sz2 / maxr)
	for i in range(displaced.size()):
		displaced[i] = Vector3(
			displaced[i].x * scale.x,
			displaced[i].y * scale.y,
			displaced[i].z * scale.z
		)
	# Triangulação por faces (flat shading via SurfaceTool normals).
	var tri_verts: Array[Vector3] = []
	for face in faces:
		var ia: int = face[0]; var ib: int = face[1]; var ic: int = face[2]
		var a: Vector3 = displaced[ia]
		var b: Vector3 = displaced[ib]
		var c: Vector3 = displaced[ic]
		var normal := (b - a).cross(c - a)
		if normal.dot(a + b + c) < 0.0:
			tri_verts.append(a); tri_verts.append(c); tri_verts.append(b)
		else:
			tri_verts.append(a); tri_verts.append(b); tri_verts.append(c)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for v in tri_verts:
		st.add_vertex(v)
	st.generate_normals()
	return st.commit()

static func _midpoint(verts: Array[Vector3], cache: Dictionary, a: int, b: int) -> int:
	var key := "%d_%d" % [mini(a, b), maxi(a, b)]
	if not cache.has(key):
		cache[key] = verts.size()
		verts.append(((verts[a] + verts[b]) * 0.5).normalized())
	return int(cache[key])

static func _noise(v: Vector3, seed: int) -> float:
	# Combinação de senos determinísticos para irregularidade barata.
	var x := v.x * 3.7 + float(seed) * 0.13
	var y := v.y * 4.1 + float(seed) * 0.29
	var z := v.z * 3.3 + float(seed) * 0.47
	return (sin(x + y) + sin(y + z) + sin(z + x) + sin(x * 1.7 + z * 2.3)) * 0.25