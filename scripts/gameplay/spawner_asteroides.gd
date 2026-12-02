extends Node
class_name SpawnerAsteroides
## Spawner oficial dos asteroides (os 6 tiers originais).
## Dono da implementação de spawn/despawn/maintain; lê config/estado do controller.
## Meteoros têm spawner próprio (SpawnerMeteoros) e nunca passam por aqui.

var controller: Node3D = null


func configure(p_controller: Node3D) -> void:
	controller = p_controller
	VoidraLog.info("SPAWNER", "asteroid_spawner_ready", {
		"node": get_path(), "controller": p_controller.get_path() if p_controller else ""
	})


## Spawn inicial (usado no _ready e no restart).
func spawn_initial() -> void:
	spawn_obstacles()


func despawn(delta: float, obstacles: Array = []) -> void:
	despawn_old_obstacles(delta, obstacles)


func maintain(obstacles: Array = []) -> void:
	maintain_obstacle_count(obstacles)


func state() -> Dictionary:
	var d := {"spawner": "asteroides", "controller": controller != null}
	if controller and controller.has_method("spawn_state"):
		var base: Dictionary = controller.call("spawn_state")
		for k in base.keys():
			d[k] = base[k]
	return d


# --- Horizonte / distribuição -------------------------------------------------

## Horizonte dinâmico: distância fixa + tempo de antecedência × velocidade.
## Fica abaixo do far plane da câmera para o frustum não cullar no nascer.
func spawn_horizon() -> float:
	var c := controller
	if c == null:
		return 0.0
	var horizon: float = c.obstacle_spawn_ahead + maxf(c._flight_speed, 0.0) * maxf(c.spawn_horizon_seconds, 0.0)
	var far := 600.0
	if c._camera != null and is_instance_valid(c._camera):
		far = c._camera.far
	var ceiling := maxf(far - 20.0, c.obstacle_spawn_min_ahead + 1.0)
	return clampf(horizon, c.obstacle_spawn_min_ahead + 1.0, ceiling)


## Horizonte FIXO usado apenas na CONTAGEM de obstáculos "ahead".
## Não depende da velocidade: assim a região não encolhe ao frear e não
## dispara surgimento em massa. Spawn de novos continua usando spawn_horizon().
func spawn_count_horizon() -> float:
	var c := controller
	if c == null:
		return 0.0
	var far := 600.0
	if c._camera != null and is_instance_valid(c._camera):
		far = c._camera.far
	var ceiling := maxf(far - 20.0, c.obstacle_spawn_min_ahead + 1.0)
	# Horizonte de boost (velocidade máxima) como piso fixo de contagem.
	var boost_horizon: float = c.obstacle_spawn_ahead + (c.boost_speed_ratio * c.speed) * maxf(c.spawn_horizon_seconds, 0.0)
	boost_horizon = clampf(boost_horizon, c.obstacle_spawn_min_ahead + 1.0, ceiling)
	return maxf(boost_horizon, c.obstacle_spawn_min_ahead + 1.0)


func near_band_end() -> float:
	var c := controller
	if c == null:
		return 40.0
	return maxf(c.obstacle_spawn_near, 40.0) + clampf(c.spawn_z_band, 0.0, 200.0)


## Distribui spawns entre a faixa próxima e o horizonte. A fração "near"
## mantém densidade legível perto da nave; o restante preenche todo o alcance
## até o horizonte para evitar lacuna vazia no meio do radar.
func spawn_z_offset(force_near: bool = false) -> float:
	var c := controller
	var horizon := spawn_horizon()
	var nearest := maxf(c.obstacle_spawn_near, 40.0)
	var near_end := clampf(nearest + clampf(c.spawn_z_band, 0.0, 200.0), nearest, horizon)
	if force_near or c._srandf() < clampf(c.obstacle_near_fraction, 0.0, 1.0):
		return c._srandf_range(nearest, near_end)
	return c._srandf_range(nearest, maxf(horizon, nearest + 1.0))


## Corpos perto da nave precisam ter tamanho legível na tela; no horizonte
## distante a roleta original (34/29/20/12/4/1%) permanece intacta.
func visible_template_index(z_offset: float) -> int:
	var c := controller
	if z_offset <= near_band_end() \
			and c._srandf() < clampf(c.obstacle_near_tier_bias, 0.0, 1.0):
		return c._pick_template_index(clampi(c.obstacle_near_min_tier, 0, c.SPAWN_TIERS.size() - 1))
	return -1


# --- Implementação real -------------------------------------------------------

func spawn_obstacles() -> void:
	var c := controller
	if c == null:
		return
	# Remove old obstacles safely; filter is_queued_for_deletion() before respawn.
	clear_obstacles()
	# Spread new obstacles across the whole viewport at the far threshold.
	var spawned := 0
	while spawned < c.obstacle_count:
		var z_offset := spawn_z_offset()
		# Cursor de spawn: tempo mínimo de reação entre grupos no near band.
		if z_offset <= near_band_end() and absf(z_offset - c._last_cluster_z) < 60.0:
			z_offset = c._last_cluster_z + 60.0
		c._last_cluster_z = z_offset
		var tpl := visible_template_index(z_offset)
		if c._srandf() < c.cluster_chance and c.obstacle_count - spawned >= c.cluster_size_min:
			spawned += spawn_cluster(z_offset, tpl)
		else:
			create_obstacle(random_spawn_position(z_offset), null, tpl)
			spawned += 1
	var ship_pos: Vector3 = c._ship.global_position if c._ship else Vector3.ZERO
	var lethal_stats: Dictionary = c._refresh_obstacle_lethality(ship_pos)
	VoidraLog.info("SPAWN", "obstacles_spawned", {
		"requested": c.obstacle_count, "progress": c.progress, "alive": c._alive,
		"lethal": lethal_stats.get("lethal", 0), "fake": lethal_stats.get("fake", 0)
	})


## Grupo convergente: corpos próximos com velocidades que se aproximam.
## Eles se alcançam sem precisar da nave e disparam a mesma cadeia de regras
## (impulso/torque/desmembramento/fragmentação) do resolvedor de pares.
func spawn_cluster(z_offset: float, template_index: int = -1) -> int:
	var c := controller
	var center := random_spawn_position(z_offset)
	# Um template por grupo: sem isso cada satélite sortearia um tier e um
	# corpo enorme podia nascer dentro de um pequeno (split instantâneo).
	if template_index < 0:
		template_index = c._pick_template_index()
	var tier_index: int = clampi(template_index / maxi(c._templates_per_type, 1), 0, c.SPAWN_TIERS.size() - 1)
	var tier: Dictionary = c.SPAWN_TIERS[tier_index]
	var axis := Vector3(
		c._srandf_range(-1.0, 1.0), c._srandf_range(-1.0, 1.0), c._srandf_range(-0.2, 0.2)
	).normalized()
	# Folga mínima = soma dos raios (+ margem para o jitter de escala de cada
	# instância): o grupo nasce separado e só converge depois.
	var body_ref: BodyProperties = c._spawn_templates[template_index] \
		if template_index >= 0 and template_index < c._spawn_templates.size() else null
	var body_radius: float = body_ref.collision_radius() if body_ref else 1.0
	# Tiers grandes (grande+) não convergem: corpos pesados interpenetrando no
	# horizonte geravam splits antes de o jogador ver. Mantém agrupamento visual,
	# sem velocidade relativa de fechamento.
	var closing: float = c.cluster_closing_speed
	if tier_index >= 3:
		closing = 0.0
	elif tier_index == 2:
		closing *= 0.35
	var spacing := maxf(c.cluster_gap, body_radius * 2.6)
	# Corpos do mesmo lado ocupam múltiplos exatos dessa folga; o deslocamento
	# sorteado é do grupo inteiro, então deixa o conjunto irregular sem encurtar
	# a distância entre vizinhos (era o que causava split logo após o spawn).
	var origin_jitter: float = c._srandf_range(0.0, spacing * 0.4)
	# Âncora deriva devagar no sentido do eixo; os satélites vêm ao encontro dela.
	create_obstacle(center, axis * closing * 0.35, template_index)
	var count: int = c._srandi_range(c.cluster_size_min, c.cluster_size_max)
	var per_side := [0, 0]
	for i in range(count):
		var side_index: int = i % 2
		var side := 1.0 if side_index == 0 else -1.0
		var slot: int = int(per_side[side_index]) + 1
		per_side[side_index] = slot
		var gap: float = spacing * float(slot) + origin_jitter
		create_obstacle(
			center + axis * side * gap, -axis * side * closing,
			template_index
		)
	VoidraLog.debug("SPAWN", "cluster_spawned", {
		"center": center, "axis": axis, "bodies": count + 1,
		"tier_index": tier_index, "closing_speed": closing, "progress": c.progress
	})
	return count + 1


func random_spawn_position(z_offset: float) -> Vector3:
	var c := controller
	# Pick a random screen point and intersect its camera ray with the target Z plane.
	# This fills the whole background instead of a small lane box.
	var ship_z: float = c._ship.global_position.z if c._ship else 0.0
	var target_z: float = ship_z + z_offset  # nave fixa no limiar próximo; spawn no limiar distante
	VoidraLog.trace("SPAWN", "spawn_target_plane", {"z_offset": z_offset, "target_z": target_z})
	var viewport := get_viewport()
	if c._camera != null and is_instance_valid(c._camera) and viewport:
		var size := viewport.get_visible_rect().size
		if size.x > 0.0 and size.y > 0.0:
			var m := clampf(c.spawn_screen_margin, 0.0, 0.45)
			var screen_pos := Vector2(
				c._srandf_range(size.x * m, size.x * (1.0 - m)),
				c._srandf_range(size.y * m, size.y * (1.0 - m))
			)
			var origin: Vector3 = c._camera.project_ray_origin(screen_pos)
			var dir: Vector3 = c._camera.project_ray_normal(screen_pos)
			if absf(dir.z) > 0.0001:
				var t: float = (target_z - origin.z) / dir.z
				if t > 0.0:
					var hit: Vector3 = origin + dir * t
					# Perímetro 3D: metade dos hits fora do volume é puxada para perto
					# da nave para manter densidade letal; o resto fica visual/fake.
					var outside: bool = not c._is_lethal_position(hit)
					var remapped := false
					if outside and c._srandf() < 0.5:
						var ship_p: Vector3 = c._ship.global_position if c._ship else Vector3.ZERO
						var pull_r := maxf(c.lethal_radius * 0.45, 30.0)
						hit.x = ship_p.x + c._srandf_range(-pull_r, pull_r)
						hit.y = ship_p.y + c._srandf_range(-pull_r * 0.65, pull_r * 0.65)
						remapped = true
					var lane: Vector2i = c.toroidal_lane(hit)
					# Distribuição livre na área visível (sem snap 3x3) para espalhar.
					VoidraLog.trace("SPAWN", "spawn_ray", {
						"screen": screen_pos, "origin": origin, "dir": dir,
						"t": snappedf(t, 0.01), "hit": hit,
						"grid_lane": [lane.x, lane.y],
						"lethal": c._is_lethal_position(hit),
						"remapped": remapped
					})
					return hit
	# Fallback when there is no usable camera/viewport.
	VoidraLog.warn("SPAWN", "spawn_ray_fallback", {"target_z": target_z})
	var bounds: Vector2 = c.lane_bounds()
	return Vector3(
		c._srandf_range(-bounds.x, bounds.x),
		c._srandf_range(-bounds.y, bounds.y),
		target_z
	)


func despawn_old_obstacles(_delta: float, obstacles: Array = []) -> void:
	var c := controller
	if c == null:
		return
	# Frustum exit remove obstáculos que já passaram ou saíram claramente.
	# Obstáculos à frente dentro do horizonte de contagem ganham margem para
	# não sumirem no limite lateral/frontal (radar/frustum).
	var to_remove: Array = []
	var ship_z: float = c._ship.global_position.z if c._ship else 0.0
	var keep_ahead_z: float = ship_z + spawn_count_horizon() + 30.0
	for obs in obstacles:
		# Meteoros têm ciclo de vida próprio no SpawnerMeteoros.
		if "kind" in obs and str(obs.get("kind")) == "meteor":
			continue
		if not c._is_valid_obstacle(obs):
			to_remove.append(obs)
			continue
		if _is_in_view(obs):
			continue
		var oz: float = obs.global_position.z
		# À frente e dentro do horizonte: mantém (evita pop no limite do radar/frustum).
		if oz >= ship_z and oz <= keep_ahead_z:
			continue
		to_remove.append(obs)
	for obs in to_remove:
		if c._is_valid_obstacle(obs):
			VoidraLog.debug("SPAWN", "obstacle_culled", {
				"id": obs.get_instance_id(), "position": obs.global_position,
				"reason": "frustum_exit", "progress": c.progress
			})
			c._collision_cooldowns.erase(obs.get_instance_id())
			# Pool: desativa e reutiliza em vez de destruir.
			obs.visible = false
			obs.set_process(false)
			obs.set_physics_process(false)
			obs.remove_from_group("obstacle")
			c._obstacle_pool.append(obs)


func _is_in_view(obs: Node3D) -> bool:
	var c := controller
	if c._camera == null or not is_instance_valid(c._camera):
		return true  # no camera: never cull blindly
	# Frustum only (no occlusion test). Keep the sphere until fully outside.
	var center := obs.global_position
	if c._camera.is_position_in_frustum(center):
		return true
	var radius: float = c._obstacle_radius(obs)
	for offset in [Vector3(radius, 0, 0), Vector3(-radius, 0, 0),
			Vector3(0, radius, 0), Vector3(0, -radius, 0),
			Vector3(0, 0, radius), Vector3(0, 0, -radius)]:
		if c._camera.is_position_in_frustum(center + offset):
			return true
	return false


func maintain_obstacle_count(obstacles: Array = []) -> void:
	var c := controller
	if c == null:
		return
	# Contagem usa um horizonte FIXO (máximo, não dinâmico): assim a região
	# "ahead" não encolhe quando o jogador freia, evitando surgimento em massa
	# de spawns. O spawn de novos continua usando spawn_horizon() (dinâmico).
	var ship_z: float = c._ship.global_position.z if c._ship else 0.0
	var count_horizon := spawn_count_horizon()
	var ahead_count := 0
	var near_count := 0
	var near_end: float = ship_z + near_band_end()
	for obs in obstacles:
		if not c._is_valid_obstacle(obs):
			continue
		if "kind" in obs and str(obs.get("kind")) == "meteor":
			continue
		var p: Vector3 = obs.global_position
		if p.z > ship_z and p.z <= ship_z + count_horizon:
			ahead_count += 1
		if p.z > ship_z and p.z <= near_end:
			near_count += 1
	# Spawn gradual: no máximo MAX_SPAWN_PER_FRAME por chamada, para nunca
	# haver "parede" de spawns mesmo em edge cases. A cota visível tem
	# prioridade: sem ela o campo parece vazio depois de alguns segundos.
	const MAX_SPAWN_PER_FRAME := 2
	var replenished := 0
	while (ahead_count < c.obstacle_count or near_count < c.obstacle_near_target) \
			and replenished < MAX_SPAWN_PER_FRAME:
		var force_near: bool = near_count < c.obstacle_near_target
		var z_offset := spawn_z_offset(force_near)
		var tpl := visible_template_index(z_offset)
		if force_near:
			near_count += 1
		if c._srandf() < c.cluster_chance and c.obstacle_count - ahead_count >= c.cluster_size_min:
			var added := spawn_cluster(z_offset, tpl)
			ahead_count += added
			replenished += added
		else:
			create_obstacle(random_spawn_position(z_offset), null, tpl)
			ahead_count += 1
			replenished += 1
	if replenished > 0:
		VoidraLog.debug("SPAWN", "obstacles_replenished", {
			"added": replenished, "ahead_total": ahead_count, "target": c.obstacle_count,
			"near": near_count, "near_target": c.obstacle_near_target,
			"ship_z": ship_z, "count_horizon": snappedf(count_horizon, 0.01),
			"spawn_horizon": snappedf(spawn_horizon(), 0.01)
		})


func clear_obstacles() -> void:
	var c := controller
	var to_remove: Array = []
	for obs in get_tree().get_nodes_in_group("obstacle"):
		if is_instance_valid(obs) and not obs.is_queued_for_deletion():
			to_remove.append(obs)
	for obs in to_remove:
		obs.queue_free()
	if c:
		c._collision_cooldowns.clear()
	if not to_remove.is_empty():
		VoidraLog.info("SPAWN", "obstacles_cleared", {"count": to_remove.size()})


func create_obstacle(pos: Vector3, forced_velocity = null,
		forced_template_index: int = -1, is_split: bool = false) -> Node3D:
	var c := controller
	if c == null:
		return null
	var obs: Node3D = null
	if not c._obstacle_pool.is_empty():
		obs = c._obstacle_pool.pop_front()
		if obs.has_method("reset_for_pool"):
			obs.call("reset_for_pool")
	# Tier: usa forced_template_index se válido, senão sorteia pela roleta.
	var template_index: int = forced_template_index if forced_template_index >= 0 \
		else c._pick_template_index()
	template_index = clampi(template_index, 0, c._spawn_templates.size() - 1)
	var tier_index: int = clampi(template_index / maxi(c._templates_per_type, 1), 0, c.SPAWN_TIERS.size() - 1)
	var tier: Dictionary = c.SPAWN_TIERS[tier_index]
	# Filhos de split não são spawns do spawner: não devem consumir/atrasar
	# a janela avg_interval_s do tier de destino.
	if not is_split:
		c._mark_tier_spawned(tier_index)
	var body: BodyProperties = c._spawn_templates[template_index].duplicate(true) as BodyProperties
	var s_min := float(tier["scale_min"])
	var s_max := float(tier["scale_max"])
	body.scale = clampf(body.scale * c._srandf_range(0.94, 1.06), s_min, s_max)
	# Densidade do template já vem calibrada pelo volume real das partes (pode
	# passar da faixa do material, 7–14); prender à faixa antiga mudaria a massa.
	body.density = maxf(body.density * c._srandf_range(0.94, 1.06), 0.01)
	body.parts = int(tier.get("parts_max", 2))

	if obs == null:
		obs = MeshInstance3D.new()
		obs.set_script(c.OBSTACLE_SCRIPT)
	# Visual do aglomerado (núcleo + módulos fundidos) com 4 estados de dano.
	var damage_meshes: Array[Mesh] = []
	var visual: Dictionary = c._template_visual_for(template_index)
	for m in visual.get("damage_meshes", []):
		damage_meshes.append(m)
	if damage_meshes.is_empty():
		# Fallback: malha procedural única (assets de asteroide indisponíveis).
		var mesh_seed: int = absi(hash("voidra_obs_%d_%d" % [template_index, c._sector_seed]))
		var base_size := Vector3(1.2, 0.9, 1.1) * 0.6
		for d in range(4):
			var m2 = ProceduralAsteroid.build(base_size, mesh_seed, d)
			if m2:
				damage_meshes.append(m2)
		if damage_meshes.is_empty():
			damage_meshes.append(ProceduralAsteroid.build(Vector3(0.6, 0.6, 0.6), 1, 0))
	obs.mesh = damage_meshes[0] if damage_meshes.size() > 0 else null
	obs.set("damage_meshes", damage_meshes)
	obs.set("damage_level", 0)
	obs.scale = Vector3(body.scale, body.scale, body.scale)
	obs.body = body
	obs.mass = body.mass()
	obs.radius = body.collision_radius()
	if obs.has_method("rebuild_tumble"):
		obs.call("rebuild_tumble")
	if forced_velocity is Vector3:
		obs.velocity = forced_velocity
	else:
		obs.velocity = c._random_debris_velocity(c.obstacle_drift_speed * c._srandf_range(0.2, 1.0))
	obs.position = pos
	obs.add_to_group("obstacle")
	obs.lethal = c._is_lethal_position(pos)
	obs.grid_lane = c.toroidal_lane(pos)
	obs.set("sector", c._sector_index)
	obs.set("hibernated", false)
	obs.set("lod_distance", c.lod_distance)
	obs.set("lod_level", 1)
	var mat: StandardMaterial3D = c._mat_lethal if obs.lethal else c._mat_decor
	obs.material_override = mat
	# Split nasce já no tamanho final: emerge de 3,5 s faria o fragmento
	# parecer invisível justo no momento em que deveria ser legível.
	if not is_split and obs.has_method("begin_emerge"):
		obs.call("begin_emerge", mat, c.spawn_emerge_seconds)
	obs.set("template_index", template_index)
	obs.set("tier", str(tier["name"]))
	obs.set("tier_index", tier_index)
	obs.set("monster", tier["name"] == "monstro")
	var tier_name: String = str(tier["name"])
	if not is_split:
		c._spawn_tier_counts[tier_name] = int(c._spawn_tier_counts.get(tier_name, 0)) + 1
	obs.radius = body.collision_radius()
	var main_node: Node = c._scene_root()
	if main_node:
		if obs.get_parent() != main_node:
			if obs.get_parent():
				obs.get_parent().remove_child(obs)
			main_node.add_child(obs)
	elif obs.get_parent() != self:
		if obs.get_parent():
			obs.get_parent().remove_child(obs)
		add_child(obs)
	VoidraLog.debug("SPAWN", "obstacle_created", {
		"id": obs.get_instance_id(), "position": pos, "radius": obs.radius,
		"progress": c.progress, "sector": c._sector_index, "seed": c._sector_seed,
		"lethal": obs.lethal, "grid_lane": [obs.grid_lane.x, obs.grid_lane.y],
		"body": body.to_dict(), "tier": str(tier["name"])
	})
	return obs
