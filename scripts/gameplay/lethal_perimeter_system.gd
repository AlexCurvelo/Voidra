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
	if "kind" in obs and str(obs.get("kind")) == "meteor":
		return bool(obs.get("lethal"))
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
	if "kind" in obs and str(obs.get("kind")) == "meteor":
		return false
	var current: bool = bool(obs.get("lethal"))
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


func refresh_obstacle_lethality(ship_pos: Vector3) -> Dictionary:
	var c := controller
	if c == null:
		return {"changed": 0, "lethal": 0, "fake": 0}
	var changed: int = 0
	var lethal_count: int = 0
	var fake_count: int = 0
	for obs in get_tree().get_nodes_in_group("obstacle"):
		if not c._is_valid_obstacle(obs):
			continue
		if "kind" in obs and str(obs.get("kind")) == "meteor":
			continue
		var desired: bool = desired_obstacle_lethal(obs, ship_pos)
		if set_obstacle_lethal(obs, desired):
			changed += 1
		if bool(obs.get("lethal")):
			lethal_count += 1
		else:
			fake_count += 1
	return {"changed": changed, "lethal": lethal_count, "fake": fake_count}


func setup_asteroid_belt() -> void:
	var c := controller
	if c == null:
		return
	if c._asteroid_belt != null and is_instance_valid(c._asteroid_belt):
		return
	c._asteroid_belt = c.BELT_SCRIPT.new()
	c._asteroid_belt.name = "AsteroidBelt"
	if c._asteroid_belt.has_method("configure"):
		c._asteroid_belt.call("configure", c._ship, c)
	var belt_parent: Node = c._scene_root()
	if belt_parent:
		belt_parent.call_deferred("add_child", c._asteroid_belt)
	else:
		c.call_deferred("add_child", c._asteroid_belt)
	VoidraLog.info("BELT", "belt_attached", {
		"parent": str(belt_parent.get_path()) if belt_parent else str(c.get_path())
	})
