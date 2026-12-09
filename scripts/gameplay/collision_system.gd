extends Node
class_name CollisionSystem
## Dono da lógica de colisão: nave↔obstáculo, obstáculo↔obstáculo, quebra e recuperação.
## Lê/escreve estado no controller (velocidade, stun, meter, cooldowns, telemetria).

## Tamanho mínimo para o objeto dividir em pedaços.
@export var min_split_size: float = 0.25
## Se ligado, objetos podem se dividir ao colidir.
@export var split_on_collision: bool = true

var controller: Node3D = null


func configure(p_controller: Node3D) -> void:
	controller = p_controller


func tick_cooldowns(delta: float) -> void:
	var c := controller
	if c == null:
		return
	for id in c._collision_cooldowns.keys():
		c._collision_cooldowns[id] -= delta
		if c._collision_cooldowns[id] <= 0.0:
			c._collision_cooldowns.erase(id)
	for id in c._obstacle_pair_cooldowns.keys():
		c._obstacle_pair_cooldowns[id] -= delta
		if c._obstacle_pair_cooldowns[id] <= 0.0:
			c._obstacle_pair_cooldowns.erase(id)


func update_collision_recovery(delta: float) -> void:
	var c := controller
	if c == null:
		return
	if c._had_collision_this_frame:
		c._collision_recovery_timer = 0.0
		return
	c._collision_recovery_timer += delta
	while c._collision_recovery_timer >= c.collision_recovery_interval:
		c._collision_recovery_timer -= c.collision_recovery_interval
		if c._collision_meter > 0.0:
			var before: float = c._collision_meter
			c._collision_meter = max(0.0, c._collision_meter - c.collision_recovery_amount)
			VoidraLog.debug("COLLISION", "meter_recovered", {
				"from": before, "to": c._collision_meter,
				"amount": c.collision_recovery_amount, "interval_s": c.collision_recovery_interval
			})


func handle_collision(ship_pos: Vector3, obs_pos: Vector3, obs: Node3D, obs_radius: float) -> void:
	var c := controller
	if c == null:
		return
	## Colisão entre dois corpos: Conservação do Momento Linear + 3ª Lei de Newton.
	var normal: Vector3 = (ship_pos - obs_pos)
	var total_radius: float = c.collision_radius + obs_radius
	if normal.length() < 0.001:
		normal = Vector3.LEFT
	else:
		normal = normal.normalized()

	# Penetração → separar os corpos
	var penetration: float = total_radius - ship_pos.distance_to(obs_pos)
	if penetration > 0.0:
		c._current_offset += normal * penetration
		if c._ship:
			c._ship.position += normal * penetration
		obs.position -= normal * penetration * 0.5

	# Massas e restituição
	var m1: float = c.ship_body.mass() if c.ship_body else 10.0
	var obs_body: BodyProperties = obs.get("body") if "body" in obs else null
	var m2: float = obs_body.mass() if obs_body else (
		float(obs.get("mass")) if "mass" in obs else 1.0
	)
	var e: float = c.ship_body.effective_restitution(obs_body) if c.ship_body else 0.55
	var reduced_mass: float = (m1 * m2) / maxf(m1 + m2, 0.001)

	var ship_vel := Vector3(c._vel_x, c._vel_y, c._flight_speed)
	var obs_vel: Vector3 = obs.velocity if "velocity" in obs else Vector3.ZERO
	var v_rel: Vector3 = ship_vel - obs_vel
	var v_rel_n: float = v_rel.dot(normal)

	var tangent: Vector3 = v_rel - normal * v_rel_n
	var tangent_len: float = tangent.length()
	if tangent_len < 0.01:
		tangent = normal.cross(Vector3.UP)
		tangent_len = tangent.length()
	if tangent_len < 0.01:
		tangent = normal.cross(Vector3.RIGHT)
		tangent_len = tangent.length()
	tangent = tangent.normalized()
	var glancing: float = clampf(tangent_len / maxf(v_rel.length(), 0.001), 0.0, 1.0)
	var contact_offset: Vector3 = tangent * minf(obs_radius, c.collision_radius) * (
		0.15 + 0.55 * glancing
	) * (1.0 if randf() < 0.5 else -1.0)
	var contact_point: Vector3 = obs_pos + normal * obs_radius + contact_offset
	var obstacle_id: int = obs.get_instance_id()
	var cooldown_left: float = c._collision_cooldowns.get(obstacle_id, 0.0)
	var approaching: bool = v_rel_n < -c.collision_min_approach_speed
	var can_damage: bool = approaching and cooldown_left <= 0.0

	var impulse := Vector3.ZERO
	var impact_energy := 0.0
	var forward_recoil := 0.0
	var ricochet_ideal := Vector3.ZERO
	var ricochet_applied := Vector3.ZERO
	var lateral_delta := Vector2.ZERO
	var cap := 0.0
	if can_damage:
		var impulse_mag: float = -(1.0 + e) * v_rel_n / (1.0 / m1 + 1.0 / m2)
		impulse = impulse_mag * normal
		impact_energy = 0.5 * reduced_mass * v_rel_n * v_rel_n

		var ideal_delta: Vector3 = impulse / m1
		cap = c.ricochet_lateral_cap if c.ricochet_lateral_cap > 0.0 else 30.0
		lateral_delta = Vector2(
			clampf(ideal_delta.x, -cap, cap),
			clampf(ideal_delta.y, -cap, cap)
		)
		c._vel_x += lateral_delta.x
		c._vel_y += lateral_delta.y
		forward_recoil = clampf(
			ideal_delta.z, -c._flight_speed * c.collision_speed_loss_ratio, 0.0
		)
		c._flight_speed = maxf(0.0, c._flight_speed + forward_recoil)
		ricochet_ideal = ship_vel + ideal_delta
		ricochet_applied = Vector3(lateral_delta.x, lateral_delta.y, forward_recoil)

		if obs.has_method("apply_impulse"):
			obs.call("apply_impulse", -impulse, contact_point)
		else:
			obs.set("velocity", Vector3(obs.get("velocity")) - impulse / m2)

	if not can_damage:
		VoidraLog.trace("COLLISION", "contact_ignored", {
			"obstacle_id": obstacle_id, "approach_speed": snappedf(v_rel_n, 0.01),
			"reason": "separating" if not approaching else "cooldown",
			"cooldown_left": snappedf(cooldown_left, 0.01),
			"meter": c._collision_meter
		})
		return

	c._collision_cooldowns[obstacle_id] = c.collision_damage_cooldown
	c._stun_timer = c.stun_duration
	c._repeat_x = 0.0
	c._repeat_y = 0.0
	c._boosting = false
	c._braking = false
	if c._flight:
		c._flight.set_power(c.collision_power)

	c._had_collision_this_frame = true
	c._collision_recovery_timer = 0.0
	c._collision_meter = min(c._collision_meter + c.collision_meter_damage, c.collision_meter_max)
	c._mark_collision_max_reached()

	var shake := 0.0
	if c._camera and c._camera.has_method("add_shake"):
		shake = clampf(impact_energy * c.shake_per_energy, 0.25, 1.0)
		c._camera.call("add_shake", shake)
	var hull: Node = c._ship.get_node_or_null("Hull") if c._ship else null
	if hull and hull.has_method("apply_impact_torque"):
		hull.call("apply_impact_torque", impulse, contact_point, m1)
	c._spawn_impact_flash(contact_point, normal, Color(1.0, 0.52, 0.16), 22)

	var breaks: Dictionary = resolve_obstacle_break(
		obs, obs_body, obs_pos, normal, impact_energy, v_rel_n,
		Vector3(obs.get("velocity")) if "velocity" in obs else Vector3.ZERO
	)
	var detached: int = breaks.get("detached", 0)
	var fragments: int = breaks.get("fragments", 0)
	var obs_velocity_after: Vector3 = Vector3(obs.get("velocity")) if "velocity" in obs else Vector3.ZERO

	c._last_impact = {
		"obstacle_id": obstacle_id,
		"masses": [snappedf(m1, 0.01), snappedf(m2, 0.01)],
		"restitution": snappedf(e, 0.01),
		"approach_speed": snappedf(v_rel_n, 0.01),
		"impact_energy": snappedf(impact_energy, 0.01),
		"break_energy": snappedf(obs_body.break_energy(), 0.01) if obs_body else -1.0,
		"fragments": fragments, "detached": detached,
		"shake": snappedf(shake, 0.01),
		"forward_recoil": snappedf(forward_recoil, 0.01),
		"speed_after": snappedf(c._flight_speed, 0.01),
		"engine_power": snappedf(c._flight.power_value() if c._flight else 1.0, 0.01),
		"impulse": [snappedf(impulse.x, 0.01), snappedf(impulse.y, 0.01), snappedf(impulse.z, 0.01)],
		"ricochet_ideal": [snappedf(ricochet_ideal.x, 0.01), snappedf(ricochet_ideal.y, 0.01), snappedf(ricochet_ideal.z, 0.01)],
		"ricochet_applied": [snappedf(ricochet_applied.x, 0.01), snappedf(ricochet_applied.y, 0.01), snappedf(ricochet_applied.z, 0.01)],
		"ricochet_lateral_speed": snappedf(lateral_delta.length(), 0.01),
		"ricochet_lateral_cap": cap,
		"contact_offset": snappedf(contact_offset.length(), 0.01)
	}
	VoidraLog.info("COLLISION", "ship_obstacle_collision", {
		"obstacle_id": obstacle_id, "obstacle_pos": obs_pos,
		"ship_pos": ship_pos, "normal": normal,
		"penetration": snappedf(penetration, 0.001),
		"masses": [m1, m2], "velocities": [ship_vel, obs_vel],
		"approach_speed": snappedf(v_rel_n, 0.01), "impulse": impulse,
		"restitution": snappedf(e, 0.01),
		"impact_energy": snappedf(impact_energy, 0.01),
		"break_energy": snappedf(obs_body.break_energy(), 0.01) if obs_body else -1.0,
		"contact_offset": snappedf(contact_offset.length(), 0.01),
		"fragments": fragments, "detached": detached,
		"shake": snappedf(shake, 0.01),
		"ship_velocity_after": [c._vel_x, c._vel_y],
		"ricochet_ideal": ricochet_ideal,
		"ricochet_applied": ricochet_applied,
		"ricochet_lateral_speed": lateral_delta.length(),
		"obstacle_velocity_after": obs_velocity_after,
		"stun_s": c.stun_duration, "cooldown_s": c.collision_damage_cooldown,
		"engine_power": c._flight.power_value() if c._flight else 1.0,
		"meter": c._collision_meter, "meter_max": c.collision_meter_max
	})
	if c._collision_meter >= c.collision_meter_max:
		c._die("collision_meter")


func resolve_obstacle_break(obs: Node3D, obs_body: BodyProperties, obs_pos: Vector3,
		normal: Vector3, impact_energy: float, approach_speed: float,
		inherited: Vector3) -> Dictionary:
	var c := controller
	var detached := 0
	var fragments := 0
	if not obs_body:
		return {"detached": 0, "fragments": 0}
	if bool(obs.get("fragmented")):
		return {"detached": 0, "fragments": 0}
	var break_energy: float = obs_body.break_energy()
	if "kind" in obs and str(obs.get("kind")) == "meteor":
		if impact_energy > break_energy and obs_body.rigidity < 0.95:
			fragments = c._spawn_fragments(obs_body, obs_pos, normal, approach_speed, impact_energy)
		return {"detached": 0, "fragments": fragments}
	var ti: int = int(obs.get("tier_index")) if "tier_index" in obs else -1
	if impact_energy >= break_energy:
		if ti <= 0:
			var dbody := BodyProperties.new()
			dbody.scale = obs_body.scale * 0.6
			dbody.density = obs_body.density
			dbody.restitution = obs_body.restitution
			dbody.rigidity = obs_body.rigidity
			dbody.fragility = obs_body.fragility
			dbody.radius = obs_body.radius
			dbody.parts = 1
			var dvel: Vector3 = inherited - normal * approach_speed * 0.30 + Vector3(
				randf_range(-1.0, 1.0), randf_range(-1.0, 1.0), randf_range(-1.0, 1.0)
			) * 2.0
			c._spawn_debris(dbody, obs_pos, dvel, Vector3(
				randf_range(-2.0, 2.0), randf_range(-3.0, 3.0), randf_range(-2.0, 2.0)
			))
			if obs.has_method("begin_shrink_and_despawn"):
				obs.call("begin_shrink_and_despawn")
			detached = 1
			VoidraLog.info("COLLISION", "obstacle_micro_broken", {"id": obs.get_instance_id()})
		elif split_on_collision and obs_body.scale > min_split_size:
			var next_scene: PackedScene = obs.get("next_tier_scene") if "next_tier_scene" in obs else null
			var can_template_split: bool = ti > 0 and c._templates_per_type > 0
			if next_scene == null and not can_template_split:
				# Sem cena de tier e sem template menor: só dano/estilhaço.
				pass
			else:
				var obs_count_now: int = get_tree().get_nodes_in_group("obstacle").size()
				if obs_count_now > c.obstacle_count + 40:
					c._spawn_fragments(obs_body, obs_pos, normal, approach_speed, impact_energy * 0.5)
					if obs.has_method("begin_shrink_and_despawn"):
						obs.call("begin_shrink_and_despawn")
					return {"detached": 1, "fragments": 1}
				var child_tier: int = maxi(ti - 1, 0)
				for _k in 2:
					var spread: Vector3 = Vector3(
						randf_range(-1.0, 1.0), randf_range(-1.0, 1.0), randf_range(-1.0, 1.0)
					).normalized()
					var cvel: Vector3 = inherited + spread * maxf(approach_speed, 2.0) * 0.4
					var spawn_pos := obs_pos  # quebra no mesmo ponto; sem aglomerado
					if next_scene != null:
						var child := next_scene.instantiate() as Node3D
						if child != null:
							if child.has_method("reset_for_pool"):
								child.call("reset_for_pool")
							var cbody := obs_body.duplicate(true) as BodyProperties
							cbody.scale = maxf(obs_body.scale * 0.5, min_split_size * 0.5)
							child.set("body", cbody)
							child.set("mass", cbody.mass())
							child.set("radius", cbody.collision_radius())
							child.set("velocity", cvel)
							child.set("lethal", true)
							child.set("fragmented", false)
							child.scale = Vector3(cbody.scale, cbody.scale, cbody.scale)
							child.set("tier_index", child_tier)
							if child_tier >= 0 and child_tier < c.SPAWN_TIERS.size():
								var tier: Dictionary = c.SPAWN_TIERS[child_tier]
								child.set("tier", str(tier.get("name","")))
								child.set("monster", str(tier.get("name","")) == "monstro")
							if child.has_method("rebuild_tumble"):
								child.call("rebuild_tumble")
							child.position = spawn_pos
							child.add_to_group("obstacle")
							if child.has_method("on_spawned"):
								child.call("on_spawned", randi())
							c.attach_to_scene(child, self)
					else:
						pass
				if obs.has_method("begin_shrink_and_despawn"):
					obs.call("begin_shrink_and_despawn")
				detached = 2
				VoidraLog.info("COLLISION", "obstacle_split", {
					"id": obs.get_instance_id(), "from_tier": ti, "to_tier": child_tier, "count": 2,
					"scene_split": next_scene != null
				})
		return {"detached": detached, "fragments": fragments}
	elif impact_energy > break_energy * 0.2:
		if obs.has_method("apply_damage"):
			obs.call("apply_damage", false)
	return {"detached": detached, "fragments": fragments}


func resolve_obstacle_collisions(obstacles: Array = []) -> void:
	var c := controller
	if c == null:
		return
	var valid: Array[Node3D] = []
	var max_radius := 0.0
	for obs in obstacles:
		if not c._is_valid_obstacle(obs):
			continue
		if bool(obs.get("fragmented")):
			continue
		valid.append(obs)
		max_radius = maxf(max_radius, c._obstacle_radius(obs))
	valid.sort_custom(func(a, b): return a.global_position.z < b.global_position.z)
	var max_gap: float = max_radius * 2.0
	for i in range(valid.size()):
		var a: Node3D = valid[i]
		if not c._is_valid_obstacle(a):
			continue
		var pa: Vector3 = a.global_position
		for j in range(i + 1, valid.size()):
			var b: Node3D = valid[j]
			if not c._is_valid_obstacle(b):
				continue
			var pb: Vector3 = b.global_position
			if pb.z - pa.z > max_gap:
				break
			var ra: float = c._obstacle_radius(a)
			var rb: float = c._obstacle_radius(b)
			var total: float = ra + rb
			var delta: Vector3 = pa - pb
			var dist: float = delta.length()
			if dist >= total:
				continue
			var n: Vector3 = delta / dist if dist > 0.0001 else Vector3.RIGHT
			var ma: float = float(a.mass) if "mass" in a else 1.0
			var mb: float = float(b.mass) if "mass" in b else 1.0
			var denom: float = maxf(ma + mb, 0.001)
			var overlap: float = total - dist
			a.position += n * overlap * (mb / denom)
			b.position -= n * overlap * (ma / denom)
			var both_lethal: bool = bool(a.get("lethal")) and bool(b.get("lethal"))
			var id_a: int = a.get_instance_id()
			var id_b: int = b.get_instance_id()
			var key: String = str(mini(id_a, id_b)) + ":" + str(maxi(id_a, id_b))
			if c._obstacle_pair_cooldowns.has(key):
				continue
			var va: Vector3 = a.velocity if "velocity" in a else Vector3.ZERO
			var vb: Vector3 = b.velocity if "velocity" in b else Vector3.ZERO
			var v_rel: Vector3 = va - vb
			var vn: float = v_rel.dot(n)
			if vn > -c.collision_min_approach_speed:
				continue
			var ba: BodyProperties = a.body if "body" in a else null
			var bb: BodyProperties = b.body if "body" in b else null
			var e: float = ba.effective_restitution(bb) if ba else 0.5
			var impulse_mag: float = -(1.0 + e) * vn / (1.0 / ma + 1.0 / mb)
			var tangent: Vector3 = v_rel - n * vn
			if tangent.length_squared() < 0.0001:
				tangent = n.cross(Vector3.UP)
			if tangent.length_squared() < 0.0001:
				tangent = n.cross(Vector3.RIGHT)
			var off: Vector3 = tangent.normalized() * minf(ra, rb) * 0.25
			if a.has_method("apply_impulse"):
				a.call("apply_impulse", impulse_mag * n, pa - n * ra + off)
			else:
				a.set("velocity", va + impulse_mag * n / ma)
			if b.has_method("apply_impulse"):
				b.call("apply_impulse", -impulse_mag * n, pb + n * rb - off)
			else:
				b.set("velocity", vb - impulse_mag * n / mb)
			if both_lethal:
				c._spawn_impact_flash(pa - n * ra + off, n, Color(1.0, 0.75, 0.25), 16)
			var reduced: float = (ma * mb) / denom
			var energy: float = 0.5 * reduced * vn * vn
			var va_after: Vector3 = a.velocity if "velocity" in a else va
			var vb_after: Vector3 = b.velocity if "velocity" in b else vb
			var a_breaks: Dictionary = {"detached": 0, "fragments": 0}
			var b_breaks: Dictionary = {"detached": 0, "fragments": 0}
			var can_shatter: bool = both_lethal \
				and not bool(a.get("emerging")) and not bool(b.get("emerging"))
			if can_shatter:
				a_breaks = resolve_obstacle_break(a, ba, pa, -n, energy, vn, va_after)
				b_breaks = resolve_obstacle_break(b, bb, pb, n, energy, vn, vb_after)
			c._obstacle_pair_cooldowns[key] = c.collision_damage_cooldown
			c._last_obstacle_collision = {
				"ids": [id_a, id_b],
				"masses": [snappedf(ma, 0.01), snappedf(mb, 0.01)],
				"restitution": snappedf(e, 0.01),
				"approach_speed": snappedf(vn, 0.01),
				"impact_energy": snappedf(energy, 0.01),
				"impulse": snappedf(impulse_mag, 0.01),
				"detached": int(a_breaks.get("detached", 0)) + int(b_breaks.get("detached", 0)),
				"fragments": int(a_breaks.get("fragments", 0)) + int(b_breaks.get("fragments", 0))
			}
			VoidraLog.debug("COLLISION", "obstacle_obstacle_collision", c._last_obstacle_collision)
