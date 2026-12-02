extends Node
class_name SpawnTemplateSystem
## Dono de RNG por setor, templates visuais e seleção de tier/template.

const VISUAL_LAYOUT_LAYER := 0.38
const VISUAL_MODULE_OVERLAP := 0.28
const VISUAL_MODULE_JITTER := 0.45

var controller: Node3D = null


func configure(p_controller: Node3D) -> void:
	controller = p_controller


# --- RNG por setor -----------------------------------------------------------

func ensure_sector_rng() -> void:
	var c := controller
	if c == null:
		return
	if c._sector_seed == 0:
		reseed_sector()


func reseed_sector() -> void:
	var c := controller
	if c == null:
		return
	c._sector_seed = maxi(1, absi(hash("voidra_sector_%d" % c._sector_index)))
	c._sector_rng.seed = c._sector_seed


func srandf() -> float:
	var c := controller
	if c == null:
		return randf()
	ensure_sector_rng()
	return c._sector_rng.randf()


func srandf_range(a: float, b: float) -> float:
	var c := controller
	if c == null:
		return randf_range(a, b)
	ensure_sector_rng()
	return c._sector_rng.randf_range(a, b)


func srandi_range(a: int, b: int) -> int:
	var c := controller
	if c == null:
		return randi_range(a, b)
	ensure_sector_rng()
	return c._sector_rng.randi_range(a, b)


func update_sector() -> void:
	var c := controller
	if c == null:
		return
	var idx: int = int(floor(c._travel_distance / maxf(c.spawn_sector_size, 1.0)))
	if idx == c._sector_index:
		return
	c._sector_index = idx
	reseed_sector()
	VoidraLog.debug("SPAWN", "sector_changed", {
		"sector": c._sector_index, "seed": c._sector_seed,
		"travel_distance": snappedf(c._travel_distance, 0.1)
	})


# --- Modelos pré-gerados -----------------------------------------------------

func build_spawn_templates() -> void:
	var c := controller
	if c == null:
		return
	c._spawn_templates.clear()
	c._spawn_template_visuals.clear()
	c._templates_per_type = maxi(1, c.spawn_template_count)
	for tier in c.SPAWN_TIERS:
		for v in range(c._templates_per_type):
			var tpl := BodyProperties.new()
			var rng := RandomNumberGenerator.new()
			var seed: int = maxi(1, absi(hash("voidra_tpl_%s_v%d" % [tier["name"], v])))
			rng.seed = seed
			tpl.scale = rng.randf_range(float(tier["scale_min"]), float(tier["scale_max"]))
			tpl.density = rng.randf_range(c.obstacle_density_min, c.obstacle_density_max)
			var top: bool = str(tier["name"]) == "monstro"
			tpl.restitution = 0.98 if top else rng.randf_range(0.40, 0.70)
			tpl.rigidity = 0.98 if top else rng.randf_range(0.35, 0.85)
			tpl.fragility = 1.0e9 if top else rng.randf_range(8000.0, 30000.0)
			tpl.radius = 0.6
			tpl.parts = int(tier.get("parts_max", 2))
			tpl.part_sizes.clear()
			tpl.part_shapes.clear()
			var size_mean: float = clampf(c.obstacle_part_size_mean,
				c.obstacle_part_size_min, c.obstacle_part_size_max)
			var size_spread: float = clampf(c.obstacle_part_size_spread, 0.0, 1.0)
			for _p in range(tpl.parts):
				tpl.part_sizes.append(clampf(
					size_mean * rng.randf_range(1.0 - size_spread, 1.0 + size_spread),
					c.obstacle_part_size_min, c.obstacle_part_size_max))
				tpl.part_shapes.append(AsteroidModel.random_model(rng))
			tpl.calibrate_part_volume()
			c._spawn_templates.append(tpl)
	c._reset_tier_spawn_timers()
	VoidraLog.info("SPAWN", "templates_built", {
		"total": c._spawn_templates.size(), "tiers": c.SPAWN_TIERS.size(),
		"templates_per_type": c._templates_per_type
	})


# --- Visual do aglomerado ----------------------------------------------------

func _unit_meshes() -> Array[Mesh]:
	var meshes: Array[Mesh] = []
	for shape in range(AsteroidModel.MODEL_COUNT):
		var m := AsteroidModel.build(shape, Vector3.ONE)
		if m == null:
			return []
		meshes.append(m)
	return meshes


func _mesh_half_extent(mesh: Mesh) -> Vector3:
	if not mesh:
		return Vector3.ONE * 0.5
	return mesh.get_aabb().size * 0.5


func _mesh_center(mesh: Mesh) -> Vector3:
	if not mesh:
		return Vector3.ZERO
	return mesh.get_aabb().get_center()


func _fuse_mesh(pieces: Array[Dictionary], keep: int) -> Mesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in range(clampi(keep, 0, pieces.size())):
		var piece: Dictionary = pieces[i]
		st.append_from(piece["mesh"] as Mesh, 0, piece["xform"] as Transform3D)
	return st.commit()


func build_template_visual(tpl: BodyProperties, seed: int) -> Dictionary:
	var c := controller
	if c == null:
		return {}
	var rng := RandomNumberGenerator.new()
	rng.seed = maxi(seed, 1)
	var parts: int = maxi(tpl.parts, 1)
	var unit_meshes: Array[Mesh] = _unit_meshes()
	if unit_meshes.is_empty():
		return {}
	var faces: Array[Vector3] = [Vector3.RIGHT, Vector3.LEFT, Vector3.UP,
			Vector3.DOWN, Vector3.FORWARD, Vector3.BACK]
	var core_mesh: Mesh = unit_meshes[tpl.part_shape(0)]
	var core_size: float = tpl.part_size(0)
	var core_half: Vector3 = _mesh_half_extent(core_mesh) * core_size
	var lo: Vector3 = -core_half
	var hi: Vector3 = core_half
	var pieces: Array[Dictionary] = [{
		"mesh": core_mesh,
		"xform": Transform3D(Basis().scaled(Vector3.ONE * core_size),
			-_mesh_center(core_mesh) * core_size),
	}]
	for i in range(1, parts):
		var size: float = tpl.part_size(i)
		var mesh: Mesh = unit_meshes[tpl.part_shape(i)]
		var half: Vector3 = _mesh_half_extent(mesh) * size
		var face_index: int = (i - 1) % faces.size()
		var axis: int = face_index / 2
		var overlap: float = VISUAL_MODULE_OVERLAP * minf(core_half[axis], half[axis])
		var layer: int = (i - 1) / faces.size()
		var offset: float = core_half[axis] + half[axis] - overlap \
			+ float(layer) * half[axis] * VISUAL_LAYOUT_LAYER
		var pos: Vector3 = faces[face_index] * offset + Vector3(
			rng.randf_range(-1.0, 1.0), rng.randf_range(-1.0, 1.0),
			rng.randf_range(-1.0, 1.0)) * half * VISUAL_MODULE_JITTER \
			- _mesh_center(mesh) * size
		lo = Vector3(minf(lo.x, pos.x - half.x), minf(lo.y, pos.y - half.y),
			minf(lo.z, pos.z - half.z))
		hi = Vector3(maxf(hi.x, pos.x + half.x), maxf(hi.y, pos.y + half.y),
			maxf(hi.z, pos.z + half.z))
		pieces.append({
			"mesh": mesh,
			"xform": Transform3D(Basis().scaled(Vector3.ONE * size), pos),
		})
	var target: float = maxf(tpl.radius, 0.01) * pow(tpl.part_volume_sum(), 1.0 / 3.0)
	var span: Vector3 = hi - lo
	var k: float = target / maxf(maxf(span.x, maxf(span.y, span.z)) * 0.5, 0.001)
	var center: Vector3 = (lo + hi) * 0.5 * k
	for i in range(pieces.size()):
		var piece: Dictionary = pieces[i]
		var xform: Transform3D = piece["xform"]
		piece["xform"] = Transform3D(
			xform.basis.scaled(Vector3.ONE * k), xform.origin * k - center)
	var damage_meshes: Array[Mesh] = []
	var last_keep: int = -1
	var last_mesh: Mesh = null
	for frac in [1.0, 0.72, 0.5, 0.28]:
		var keep: int = maxi(1, int(ceil(float(parts) * frac)))
		if keep != last_keep:
			last_mesh = _fuse_mesh(pieces, keep)
			last_keep = keep
		damage_meshes.append(last_mesh)
	return {
		"damage_meshes": damage_meshes,
		"half_extent": target,
		"parts": parts,
	}


func template_visual_for(template_index: int) -> Dictionary:
	var c := controller
	if c == null:
		return {}
	if template_index < 0 or template_index >= c._spawn_templates.size():
		return {}
	if c._spawn_template_visuals.size() != c._spawn_templates.size():
		c._spawn_template_visuals.resize(c._spawn_templates.size())
	var cached: Dictionary = c._spawn_template_visuals[template_index]
	if not cached.is_empty():
		return cached
	var tpl: BodyProperties = c._spawn_templates[template_index]
	var seed: int = absi(hash("voidra_vis_%d" % template_index))
	var visual: Dictionary = build_template_visual(tpl, seed)
	if visual.is_empty():
		return {}
	c._spawn_template_visuals[template_index] = visual
	VoidraLog.debug("SPAWN", "template_visual_built", {
		"template": template_index, "parts": int(visual.get("parts", 0)),
		"half_extent": snappedf(float(visual.get("half_extent", 0.0)), 0.001)
	})
	return visual


func pick_template_index(min_tier_index: int = 0) -> int:
	var c := controller
	if c == null:
		return -1
	if c._spawn_templates.is_empty():
		build_spawn_templates()
	if c._spawn_templates.is_empty():
		return -1
	var min_tier: int = clampi(min_tier_index, 0, c.SPAWN_TIERS.size() - 1)
	var eligible: Array[int] = []
	var eligible_weight: float = 0.0
	for i in range(min_tier, c.SPAWN_TIERS.size()):
		if c._tier_spawn_ready(i):
			eligible.append(i)
			eligible_weight += c._danger_tier_weight(i, float(c.SPAWN_TIERS[i]["weight"]))
	if eligible.is_empty():
		for i in range(min_tier, c.SPAWN_TIERS.size()):
			eligible.append(i)
			eligible_weight += c._danger_tier_weight(i, float(c.SPAWN_TIERS[i]["weight"]))
	var tier_index: int = min_tier
	var roll: float = srandf() * maxf(eligible_weight, 0.001)
	var cumulative: float = 0.0
	for i in eligible:
		cumulative += c._danger_tier_weight(i, float(c.SPAWN_TIERS[i]["weight"]))
		if roll < cumulative:
			tier_index = i
			break
	var offset: int = tier_index * c._templates_per_type
	var idx: int = offset + srandi_range(0, c._templates_per_type - 1)
	return clampi(idx, 0, c._spawn_templates.size() - 1)
