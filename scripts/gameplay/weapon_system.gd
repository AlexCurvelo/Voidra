extends Node
class_name WeaponSystem
## Dono da arma hitscan e telemetria de tiro.

var controller: Node3D = null


func configure(p_controller: Node3D) -> void:
	controller = p_controller


func tick(delta: float) -> void:
	var c := controller
	if c == null:
		return
	c._weapon_cooldown_timer = maxf(c._weapon_cooldown_timer - delta, 0.0)
	if Input.is_action_pressed("fire"):
		fire_weapon(false)
	if InputMap.has_action("special_weapon") and Input.is_action_just_pressed("special_weapon"):
		# Tiro especial/carregado (mesma arma, mais impacto).
		fire_weapon(true)


func fire_weapon(charged: bool = false) -> void:
	var c := controller
	if c == null:
		return
	if not c._alive or c._weapon_cooldown_timer > 0.0:
		return
	c._weapon_cooldown_timer = c.weapon_cooldown
	c._shots_fired += 1
	var origin: Vector3 = c._ship.global_position if c._ship else Vector3.ZERO
	var dir := Vector3(0.0, 0.0, 1.0)
	if c._camera != null and is_instance_valid(c._camera):
		var vp := get_viewport()
		if vp:
			var center: Vector2 = vp.get_visible_rect().size * 0.5
			origin = c._camera.project_ray_origin(center)
			dir = c._camera.project_ray_normal(center)
	dir = dir.normalized()
	var target: Node3D = null
	var best_t: float = c.weapon_range
	var best_score := INF
	var cone_tan: float = tan(deg_to_rad(clampf(c.weapon_aim_angle_deg, 0.0, 30.0)))
	for obs in get_tree().get_nodes_in_group("obstacle"):
		if not c._is_valid_obstacle(obs):
			continue
		var to_center: Vector3 = obs.global_position - origin
		var t: float = to_center.dot(dir)
		if t < 0.0 or t > c.weapon_range:
			continue
		var r: float = c._obstacle_radius(obs)
		var lateral: float = sqrt(maxf(to_center.length_squared() - t * t, 0.0))
		if lateral > r + t * cone_tan:
			continue
		var score: float = lateral / maxf(t, 1.0)
		if lateral <= r:
			score -= 10.0
		if score < best_score or (is_equal_approx(score, best_score) and t < best_t):
			best_score = score
			best_t = t
			target = obs
	c._last_shot = {
		"shot": c._shots_fired, "hit": target != null,
		"distance": snappedf(best_t, 0.01) if target else -1.0,
		"damage": c.weapon_modules_per_shot if target else 0,
		"charged": charged
	}
	if target == null:
		VoidraLog.debug("WEAPON", "weapon_miss", c._last_shot)
		return
	if "kind" in target and str(target.get("kind")) == "meteor" and c._meteor_spawner \
			and c._meteor_spawner.has_method("apply_weapon_hit"):
		var mh: Dictionary = c._meteor_spawner.call("apply_weapon_hit", target, charged)
		c._last_shot["damage"] = 1
		c._last_shot["mode"] = str(mh.get("mode", ""))
		c._last_shot["armor_left"] = int(mh.get("armor_left", 0))
		c._last_shot["kind"] = "meteor"
		c._last_shot["charged"] = charged
		VoidraLog.info("WEAPON", "weapon_hit", c._last_shot)
		return
	var destroyed := false
	if target.has_method("apply_damage"):
		destroyed = bool(target.call("apply_damage", charged))
	var base_vel: Vector3 = target.get("velocity") if "velocity" in target else Vector3.ZERO
	var dpos: Vector3 = target.global_position
	var dbody := BodyProperties.new()
	if target.get("body"):
		var tb = target.get("body")
		dbody.scale = tb.scale * 0.4
		dbody.density = tb.density
		dbody.restitution = tb.restitution
		dbody.rigidity = tb.rigidity
		dbody.fragility = tb.fragility
		dbody.radius = tb.radius
	dbody.parts = 1
	var dvel: Vector3 = base_vel + Vector3(
		randf_range(-3.0, 3.0), randf_range(-3.0, 3.0), randf_range(-3.0, 3.0))
	c._spawn_debris(dbody, dpos, dvel, Vector3(
		randf_range(-4.0, 4.0), randf_range(-4.0, 4.0), randf_range(-4.0, 4.0)))
	c._spawn_impact_flash(dpos, -dir, Color(0.55, 0.85, 1.0), 14)
	if destroyed and target.has_method("begin_shrink_and_despawn"):
		target.call("begin_shrink_and_despawn")
	c._last_shot["removed"] = 1 if destroyed else 0
	c._last_shot["finished"] = destroyed
	c._last_shot["obstacle_id"] = target.get_instance_id()
	c._last_shot["tier"] = str(target.get("tier"))
	c._last_shot["monster"] = bool(target.get("monster"))
	VoidraLog.info("WEAPON", "weapon_hit", c._last_shot)


func fire_charged_weapon() -> void:
	fire_weapon(true)


func weapon_state() -> Dictionary:
	var c := controller
	if c == null:
		return {}
	return {
		"shots": c._shots_fired,
		"cooldown": snappedf(c._weapon_cooldown_timer, 0.01),
		"modules_per_shot": c.weapon_modules_per_shot,
		"interval_s": c.weapon_cooldown,
		"range": c.weapon_range,
		"aim_cone_deg": c.weapon_aim_angle_deg,
		"avg_frame_ms": snappedf(c._perf_avg_frame_ms, 0.01),
		"last_shot": c._last_shot
	}
