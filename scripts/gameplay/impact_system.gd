extends Node
class_name ImpactSystem
## Dono dos efeitos de impacto: faíscas (flash) e detritos (debris).
## Mantém pools, reciclagem e fragmentação; lê config do controller.

const DEBRIS_SCRIPT = preload("res://scripts/gameplay/debris.gd")
const IMPACT_FLASH_SCRIPT = preload("res://scripts/gameplay/impact_flash.gd")
const DEBRIS_POOL_CAPACITY := 50
const IMPACT_FLASH_POOL_CAPACITY := 24

var controller: Node3D = null
var _debris_pool: Array[MeshInstance3D] = []
var _impact_flash_pool: Array[CPUParticles3D] = []


func configure(p_controller: Node3D) -> void:
	controller = p_controller


func clear_transients() -> void:
	for node in get_tree().get_nodes_in_group("debris"):
		if is_instance_valid(node) and node.has_method("return_to_pool"):
			node.call("return_to_pool")
	for node in get_tree().get_nodes_in_group("impact_flash"):
		if is_instance_valid(node) and node.has_method("return_to_pool"):
			node.call("return_to_pool")


func spawn_impact_flash(at: Vector3, dir: Vector3, tint: Color, count: int) -> void:
	var c := controller
	if c == null:
		return
	var main: Node = c._scene_root()
	if main == null:
		return
	var flash: CPUParticles3D
	var flash_reused := false
	if not _impact_flash_pool.is_empty():
		flash = _impact_flash_pool.pop_back()
		flash_reused = true
	else:
		flash = CPUParticles3D.new()
		flash.set_script(IMPACT_FLASH_SCRIPT)
	if flash_reused:
		VoidraLog.debug("POOL", "impact_flash_reused", {
			"pool": _impact_flash_pool.size(), "cap": IMPACT_FLASH_POOL_CAPACITY
		})
	if flash.get_parent() == null:
		c.call("attach_to_scene", flash, main)
	flash.call("setup", at, dir, tint, count, 14.0, Callable(self, "_recycle_impact_flash"))


func _recycle_impact_flash(node: CPUParticles3D) -> void:
	if not is_instance_valid(node) or node.is_queued_for_deletion():
		return
	if _impact_flash_pool.has(node):
		return
	if _impact_flash_pool.size() >= IMPACT_FLASH_POOL_CAPACITY:
		node.queue_free()
		return
	_impact_flash_pool.append(node)
	VoidraLog.debug("POOL", "impact_flash_recycled", {
		"pool": _impact_flash_pool.size(), "cap": IMPACT_FLASH_POOL_CAPACITY
	})


func _recycle_debris(node: MeshInstance3D) -> void:
	if not is_instance_valid(node) or node.is_queued_for_deletion():
		return
	if _debris_pool.has(node):
		return
	if _debris_pool.size() >= DEBRIS_POOL_CAPACITY:
		node.queue_free()
		return
	_debris_pool.append(node)
	VoidraLog.debug("POOL", "debris_recycled", {
		"pool": _debris_pool.size(), "cap": DEBRIS_POOL_CAPACITY,
		"active": get_tree().get_nodes_in_group("debris").size()
	})


## No impacto o estilhaço se divide em 1–3 pedaços menores (sem recursão).
## Cada pedaço herda a forma e encolhe gradualmente até sumir.
func spawn_debris(body: BodyProperties, at: Vector3, vel: Vector3, omega: Vector3) -> void:
	var c := controller
	if c == null:
		return
	if c.max_debris <= 0:
		for node in get_tree().get_nodes_in_group("debris"):
			if is_instance_valid(node) and node.has_method("return_to_pool"):
				node.call("return_to_pool")
		return
	# Limite de estilhaços vivos: remove os mais antigos se exceder.
	var debris_list := get_tree().get_nodes_in_group("debris")
	if debris_list.size() >= c.max_debris:
		var max_piece_count := maxi(maxi(c.debris_split_min, 1), c.debris_split_max)
		var room_for_split := mini(c.max_debris, max_piece_count)
		var to_remove: int = debris_list.size() - c.max_debris + room_for_split
		for i in range(mini(to_remove, debris_list.size())):
			if is_instance_valid(debris_list[i]):
				debris_list[i].call("return_to_pool")
	var main_node: Node = c._scene_root()
	if not main_node:
		return
	var requested_pieces := randi_range(
		maxi(c.debris_split_min, 1), maxi(maxi(c.debris_split_min, 1), c.debris_split_max)
	)
	var available_slots: int = c.max_debris - get_tree().get_nodes_in_group("debris").size()
	var pieces := mini(requested_pieces, available_slots)
	if pieces <= 0:
		return
	# Volume aproximadamente preservado, mas cada parte visivelmente menor.
	var piece_scale := pow(1.0 / float(pieces), 0.5)
	for _i in pieces:
		var child_body := body.duplicate() as BodyProperties
		if child_body == null:
			child_body = body
		child_body.scale = body.scale * piece_scale
		# Estilhaço mais leve que o corpo: o mesmo impulso arremessa mais longe.
		child_body.density = maxf(body.density * c.debris_density_ratio, 0.01)
		var spread := Vector3(
			randf_range(-1.0, 1.0), randf_range(-1.0, 1.0), randf_range(-1.0, 1.0)
		).normalized()
		var debris: MeshInstance3D
		var reused := false
		if not _debris_pool.is_empty():
			debris = _debris_pool.pop_back()
			reused = true
		else:
			debris = MeshInstance3D.new()
			debris.set_script(DEBRIS_SCRIPT)
		if reused:
			VoidraLog.debug("POOL", "debris_reused", {
				"pool": _debris_pool.size(), "cap": DEBRIS_POOL_CAPACITY,
				"active": get_tree().get_nodes_in_group("debris").size()
			})
		if debris.get_parent() == null:
			c.call("attach_to_scene", debris, main_node)
		debris.global_position = at + spread * body.collision_radius() * 0.35
		var debris_mesh: Mesh = c._fragment_meshes[randi() % c._fragment_meshes.size()] \
			if not c._fragment_meshes.is_empty() else null
		debris.call("setup", child_body,
			vel + spread * randf_range(1.0, 4.0),
			omega + Vector3(
				randf_range(-1.0, 1.0), randf_range(-1.0, 1.0), randf_range(-1.0, 1.0)
			), Callable(self, "_recycle_debris"), debris_mesh)
	VoidraLog.debug("DEBRIS", "debris_split", {
		"pieces": pieces, "piece_scale": snappedf(piece_scale, 0.001),
		"density_ratio": c.debris_density_ratio,
		"position": at, "source_mass": snappedf(body.mass(), 0.001),
		"velocity": [snappedf(vel.x, 0.01), snappedf(vel.y, 0.01), snappedf(vel.z, 0.01)]
	})


## Velocidade inicial de um estilhaço: direção e magnitude totalmente aleatórias.
func random_debris_velocity(p_max_speed: float) -> Vector3:
	var dir := Vector3(
		randf_range(-1.0, 1.0), randf_range(-1.0, 1.0), randf_range(-1.0, 1.0)
	).normalized()
	return dir * randf_range(0.0, maxf(p_max_speed, 0.001))


## Fragmentação: estilhaços fora do grupo "obstacle" (não causam dano).
func spawn_fragments(body: BodyProperties, center: Vector3, normal: Vector3,
		approach_speed: float, energy: float) -> int:
	var c := controller
	if c == null:
		return 0
	var main_node: Node = c._scene_root()
	if not main_node:
		return 0
	var count := randi_range(c.fragment_spawn_min, c.fragment_spawn_max)
	for _i in count:
		var frag_body := BodyProperties.new()
		frag_body.scale = body.scale * randf_range(0.14, 0.28)
		frag_body.density = body.density
		frag_body.restitution = body.restitution
		frag_body.rigidity = body.rigidity
		frag_body.fragility = body.fragility
		frag_body.radius = body.radius
		# Momento do impacto (sentido do voo) + explosão isotrópica; sem arrasto.
		var spread := Vector3(
			randf_range(-1.0, 1.0), randf_range(-1.0, 1.0), randf_range(-1.0, 1.0)
		).normalized()
		var kick := sqrt(maxf(energy, 0.0) / maxf(frag_body.mass(), 0.001)) * 0.5
		var vel := random_debris_velocity(kick)
		var omega := Vector3(
			randf_range(-2.0, 2.0), randf_range(-3.0, 3.0), randf_range(-2.0, 2.0)
		)
		spawn_debris(frag_body, center + spread * body.collision_radius() * 0.5, vel, omega)
	VoidraLog.info("COLLISION", "fragmentation", {
		"count": count, "impact_energy": snappedf(energy, 0.01),
		"break_energy": snappedf(body.break_energy(), 0.01),
		"source_mass": snappedf(body.mass(), 0.01)
	})
	return count


func pool_stats() -> Dictionary:
	return {
		"debris_pool": _debris_pool.size(),
		"impact_flash_pool": _impact_flash_pool.size(),
		"debris_pool_cap": DEBRIS_POOL_CAPACITY,
		"impact_flash_pool_cap": IMPACT_FLASH_POOL_CAPACITY
	}
