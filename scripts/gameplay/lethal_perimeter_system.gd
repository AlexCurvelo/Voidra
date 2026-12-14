extends Node
class_name LethalPerimeterSystem
## Dono do perímetro de letalidade, refresh de letal/fake e cinturão visual.

var controller: Node3D = null


func configure(p_controller: Node3D) -> void:
	controller = p_controller


func lethal_proximity(world_pos: Vector3) -> float:
	var c := controller
	if c == null or not c.lethal_perimeter_enabled:
		return 1.0
	var ship_pos: Vector3 = c._ship.global_position if c._ship else Vector3.ZERO
	var center: Vector3 = lethal_center(ship_pos)
	var dist: float = world_pos.distance_to(center)
	var r: float = maxf(c.lethal_radius, 1.0)
	var edge: float = maxf(c.lethal_hysteresis + 30.0, 30.0)
	if dist <= r:
		return 1.0
	return clampf(1.0 - (dist - r) / edge, 0.0, 1.0)


func lethal_center(ship_pos: Vector3) -> Vector3:
	var c := controller
	if c == null:
		return ship_pos
	return ship_pos + Vector3(0.0, 0.0, maxf(c.lethal_radius - c.lethal_rear_margin, 0.0))


func is_obstacle_in_lethal_volume(obs_pos: Vector3, ship_pos: Vector3) -> bool:
	var c := controller
	if c == null:
		return true
	if not c.lethal_perimeter_enabled:
		var bounds: Vector2 = c.lane_bounds()
		return absf(obs_pos.x) <= bounds.x and absf(obs_pos.y) <= bounds.y
	var center: Vector3 = lethal_center(ship_pos)
	return obs_pos.distance_to(center) <= maxf(c.lethal_radius, 1.0)


func is_lethal_position(world_pos: Vector3) -> bool:
	var c := controller
	if c == null:
		return true
	var ship_pos: Vector3 = c._ship.global_position if c._ship else Vector3.ZERO
	return is_obstacle_in_lethal_volume(world_pos, ship_pos)


func desired_obstacle_lethal(obs: Node3D, ship_pos: Vector3) -> bool:
	var c := controller
	if c == null or not c._is_valid_obstacle(obs):
		return false
	if obs is Meteor:
		return (obs as Obstacle).lethal
	if not c.lethal_perimeter_enabled:
		return is_obstacle_in_lethal_volume(obs.global_position, ship_pos)
	var center: Vector3 = lethal_center(ship_pos)
	var dist: float = obs.global_position.distance_to(center)
	var r: float = maxf(c.lethal_radius, 1.0)
	var currently_lethal: bool = bool(obs.get("lethal"))
	if currently_lethal:
		return dist <= r + maxf(c.lethal_hysteresis, 0.0)
	return dist <= r


func set_obstacle_lethal(obs: Node3D, lethal: bool) -> bool:
	var c := controller
	if c == null or not c._is_valid_obstacle(obs):
		return false
	if obs is Meteor:
		return false
	if not (obs is Obstacle):
		return false
	var current: bool = (obs as Obstacle).lethal
	if current == lethal:
		return false
	if obs.has_method("set_lethal_state"):
		obs.call("set_lethal_state", lethal, c._mat_lethal, c._mat_decor)
	else:
		obs.set("lethal", lethal)
		if obs is MeshInstance3D:
			var mi: MeshInstance3D = obs as MeshInstance3D
			mi.material_override = c._mat_lethal if lethal else c._mat_decor
	return true


func refresh_obstacle_lethality(ship_pos: Vector3, obstacles: Array = []) -> Dictionary:
	var c := controller
	if c == null:
		return {"changed": 0, "lethal": 0, "fake": 0}
	var changed: int = 0
	var lethal_count: int = 0
	var fake_count: int = 0
	if obstacles.is_empty():
		obstacles = get_tree().get_nodes_in_group("obstacle")
	for node in obstacles:
		var obs := node as Obstacle
		if obs == null or not c._is_valid_obstacle(obs):
			continue
		if obs is Meteor:
			continue
		var desired: bool = desired_obstacle_lethal(obs, ship_pos)
		if set_obstacle_lethal(obs, desired):
			changed += 1
		if obs.lethal:
			lethal_count += 1
		else:
			fake_count += 1
	return {"changed": changed, "lethal": lethal_count, "fake": fake_count}
