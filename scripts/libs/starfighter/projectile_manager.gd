# projectile_manager.gd
# Extracted from Open Star Fighter (MIT) - adapted for Voidra
# Source: https://github.com/teeeece/godot_open_star_fighter

class_name ProjectileManager
extends Node

# Centralized projectile spawning system
# Usage: ProjectileManager.spawn_blaster_bolt(owner, blaster_data, position, direction)
#        ProjectileManager.spawn_missile(owner, missile_data, position, direction, target)

signal projectile_spawned(projectile: Node)

# Internal
var _projectile_scene: PackedScene
var _missile_scene: PackedScene

func _ready() -> void:
	# Load projectile scenes - override these in your project
	# _projectile_scene = preload("res://projectiles/blaster_bolt.tscn")
	# _missile_scene = preload("res://src/projectiles/missile.tscn")
	pass

static func rpm_to_sbr(rpm: int) -> float:
	return 60.0 / max(rpm, 1)

func set_projectile_scenes(blaster_scene: PackedScene, missile_scene: PackedScene) -> void:
	_projectile_scene = blaster_scene
	_missile_scene = missile_scene

func spawn_blaster_bolt(owner: Node, blaster: Resource, position: Vector3, direction: Vector3) -> Node:
	if _projectile_scene == null:
		push_error("ProjectileManager: Blaster scene not set! Call set_projectile_scenes() first.")
		return null
	
	var bolt = _projectile_scene.instantiate()
	bolt.global_position = position
	bolt.global_rotation = direction.get_rotation()
	
	# Configure bolt
	if bolt.has_method("setup"):
		bolt.setup(owner, direction, blaster)
	
	get_tree().root.add_child(bolt)
	projectile_spawned.emit(bolt)
	return bolt

func spawn_missile(owner: Node, missile: Resource, position: Vector3, direction: Vector3, target: Node = null) -> Node:
	if _missile_scene == null:
		push_error("ProjectileManager: Missile scene not set! Call set_projectile_scenes() first.")
		return null
	
	var missile_node = _missile_scene.instantiate()
	missile_node.global_position = position
	missile_node.global_rotation = direction.get_rotation()
	
	if missile_node.has_method("setup"):
		missile_node.setup(owner, direction, missile, target)
	
	get_tree().root.add_child(missile_node)
	projectile_spawned.emit(missile_node)
	return missile_node

func spawn_blaster_burst(owner: Node, blaster: Resource, positions: Array[Vector3], direction: Vector3, spread_deg: float = 5.0) -> Array[Node]:
	var projectiles: Array[Node] = []
	var spread_rad = deg_to_rad(spread_deg * 0.5)
	
	for pos in positions:
		var dir = direction
		if spread_deg > 0:
			var deflection = spread_rad * randf_range(-1.0, 1.0)
			dir = direction.rotated(Vector3.RIGHT, deflection)
			dir = dir.rotated(-direction, randf_range(0, TAU))
		
		var bolt = spawn_blaster_bolt(owner, blaster, slot_pos, dir)
		if bolt:
			bolts.append(bolt)
	
	return projectiles