extends Node
class_name WorldFlowSystem
## Dono do fluxo de obstáculos, hibernação/LOD e varredura de colisão da nave.

var controller: Node3D = null


func configure(p_controller: Node3D) -> void:
	controller = p_controller


func tick(delta: float, flow_step: float, flow_ship_z: float, obstacles: Array = []) -> void:
	var c := controller
	if c == null:
		return
	# Lista compartilhada com o controller quando disponível (evita nova query ao grupo).
	if obstacles.is_empty():
		obstacles = get_tree().get_nodes_in_group("obstacle")
	# Fluxo: obstáculos descem na direção da nave.
	for node in obstacles:
		var obs := node as Obstacle
		if obs == null or not c._is_valid_obstacle(obs):
			continue
		if obs is Meteor:
			continue
		obs.global_position.z -= flow_step
		if obs.emerging:
			obs.update_emerge(delta)
		var dz: float = absf(obs.global_position.z - flow_ship_z)
		var dormant: bool = dz > c.hibernation_distance
		if obs.hibernated != dormant:
			obs.hibernated = dormant
			obs.set_process(not dormant)
			if VoidraLog.is_enabled(VoidraLog.LEVEL_TRACE, "SPAWN"):
				VoidraLog.trace("SPAWN", "hibernation_toggled", {
					"id": obs.get_instance_id(), "distance": snappedf(dz, 0.01),
					"hibernated": dormant, "sector": c._sector_index
				})
		obs.update_lod(dz)


func sweep_ship_collisions(delta: float, flow_step: float, obstacles: Array = []) -> void:
	var c := controller
	if c == null:
		return
	var ship_pos: Vector3 = c._ship.global_position if c._ship else Vector3.ZERO
	c._lethal_refresh_timer += delta
	if c.lethal_perimeter_enabled and c._lethal_refresh_timer >= c.LETHAL_REFRESH_INTERVAL:
		c._lethal_refresh_timer = 0.0
		c._refresh_obstacle_lethality(ship_pos)
	var prev_pos: Vector3 = c._prev_ship_pos - Vector3(0.0, 0.0, flow_step)
	var sweep_end: Vector3 = ship_pos
	if obstacles.is_empty():
		obstacles = get_tree().get_nodes_in_group("obstacle")
	for node in obstacles:
		var obs := node as Obstacle
		if obs == null or not c._is_valid_obstacle(obs):
			continue
		if not obs.lethal:
			continue
		var obs_radius: float = obs.radius if "radius" in obs else 0.6
		var obs_pos: Vector3 = obs.global_position
		var reach: float = c.collision_radius + obs_radius
		if absf(obs_pos.z - ship_pos.z) > reach + absf(ship_pos.z - prev_pos.z):
			continue
		if absf(obs_pos.x - ship_pos.x) > reach or absf(obs_pos.y - ship_pos.y) > reach:
			continue
		var sweep: Dictionary = c._sweep_sphere(prev_pos, sweep_end, obs_pos, reach)
		if sweep.get("hit", false):
			c._handle_collision(sweep["point"], obs_pos, obs, obs_radius)
			break
