extends Node
class_name SpawnerAsteroides
## Spawner oficial dos asteroides (os 6 tiers originais).
## Ponte explícita para a lógica já validada do VehicleController: os números
## de física, massa, diâmetro, peças e arma continuam exatamente os mesmos.
## Meteoros têm spawner próprio (SpawnerMeteoros) e nunca passam por aqui.

var controller: Node3D = null


func configure(p_controller: Node3D) -> void:
	controller = p_controller
	VoidraLog.info("SPAWNER", "asteroid_spawner_ready", {
		"node": get_path(), "controller": p_controller.get_path() if p_controller else ""
	})


## Spawn inicial (usado no _ready e no restart).
func spawn_initial() -> void:
	if controller and controller.has_method("_spawn_obstacles"):
		controller.call("_spawn_obstacles")
	else:
		VoidraLog.warn("SPAWNER", "asteroid_spawner_no_controller")


func despawn(delta: float, obstacles: Array = []) -> void:
	if controller and controller.has_method("_despawn_old_obstacles"):
		controller.call("_despawn_old_obstacles", delta, obstacles)


func maintain(obstacles: Array = []) -> void:
	if controller and controller.has_method("_maintain_obstacle_count"):
		controller.call("_maintain_obstacle_count", obstacles)


func state() -> Dictionary:
	var d := {"spawner": "asteroides", "controller": controller != null}
	if controller and controller.has_method("spawn_state"):
		var base: Dictionary = controller.call("spawn_state")
		for k in base.keys():
			d[k] = base[k]
	return d
