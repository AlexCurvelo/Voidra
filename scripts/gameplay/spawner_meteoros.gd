extends Node
class_name SpawnerMeteoros
## Spawner oficial dos meteoros — categoria nova, independente dos 8 tiers.
## Nasce fora da visão, mira a rota futura da nave, mantém rastro/alerta/áudio,
## recicla após sair do raio e fragmenta em cone quando o núcleo é atingido.

const METEOR_SCRIPT = preload("res://scripts/gameplay/meteor.gd")
const ALERT_SCENE = preload("res://scenes/ui/meteor_alert.tscn")
# const AUDIO_SCRIPT = preload("res://scripts/audio/meteor_audio.gd")  # audio removido a pedido do usuario

## Liga/desliga o surgimento de meteoros.
@export var enabled: bool = true
## Tempo mínimo entre um meteoro e outro.
@export var spawn_interval_min: float = 2.33
## Tempo máximo entre um meteoro e outro.
@export var spawn_interval_max: float = 4.67
## Quantidade máxima de meteoros ativos ao mesmo tempo.
@export var max_active: int = 18
## Multiplicador mínimo de velocidade do meteoro.
@export var speed_multiplier_min: float = 2.0
## Multiplicador máximo de velocidade do meteoro.
@export var speed_multiplier_max: float = 4.0
## Distância à frente onde o meteoro nasce.
@export var spawn_distance: float = 1000.0
## Distância máxima antes de remover o meteoro.
@export var despawn_radius: float = 1500.0
## Distância atrás da nave para remover o meteoro.
@export var despawn_behind: float = 180.0

var controller: Node3D = null
var _rng := RandomNumberGenerator.new()
var _active: Array[Node3D] = []
var _pool: Array[Node3D] = []
var _timer: float = 0.0
var _next_spawn: float = 4.0
var _spawned: int = 0
var _despawned: int = 0
var _chipped: int = 0
var _exploded: int = 0
var _last_spawn: Dictionary = {}
var _alert: CanvasLayer = null
# var _audio: Node = null  # audio removido
static var _mat_meteor: ShaderMaterial = null
static var _mat_mineral: ShaderMaterial = null


func configure(p_controller: Node3D) -> void:
	controller = p_controller
	_rng.seed = maxi(1, absi(hash("voidra_meteor_spawner")))
	_next_spawn = _rng.randf_range(2.0, maxf(spawn_interval_min, 3.0))
	# Alerta declarado como cena no editor (CanvasLayer layer=20 + Label estilizado).
	_alert = ALERT_SCENE.instantiate()
	add_child(_alert)
	# _audio = AUDIO_SCRIPT.new()  # audio removido a pedido do usuario
	# _audio.name = "MeteorAudio"
	# add_child(_audio)
	VoidraLog.info("METEOR", "meteor_spawner_ready", {
		"node": get_path(), "interval": [spawn_interval_min, spawn_interval_max],
		"speed_ratio": [speed_multiplier_min, speed_multiplier_max],
		"max_active": max_active, "spawn_distance": spawn_distance
	})


func _ship_pos() -> Vector3:
	if controller and controller.has_method("ship_position"):
		return controller.call("ship_position")
	return Vector3.ZERO


func _cruise_speed() -> float:
	if controller and controller.has_method("cruise_speed"):
		return maxf(float(controller.call("cruise_speed")), 1.0)
	return 12.0


func _camera() -> Camera3D:
	if controller and controller.has_method("meteor_camera"):
		var cam = controller.call("meteor_camera")
		if cam is Camera3D:
			return cam
	var root := get_tree().current_scene
	if root:
		return root.get_node_or_null("Track/Follower/Ship/Camera3D") as Camera3D
	return null


func _material(mineral: bool) -> ShaderMaterial:
	if mineral:
		if _mat_mineral == null:
			var base := load("res://materials/meteor_mineral_material.tres") as ShaderMaterial
			_mat_mineral = base.duplicate() as ShaderMaterial if base else ShaderMaterial.new()
		return _mat_mineral
	if _mat_meteor == null:
		var base := load("res://materials/meteor_material.tres") as ShaderMaterial
		_mat_meteor = base.duplicate() as ShaderMaterial if base else ShaderMaterial.new()
	return _mat_meteor


func _meteor_mesh(body: BodyProperties) -> Mesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var count: int = clampi(body.parts, 1, 3)
	for i in range(count):
		var size := body.part_size(i)
		var shape := body.part_shape(i)
		# Nariz na direção do voo (-Z local); fragmentos presos na traseira.
		var center := Vector3(0.0, 0.0, -0.45 * size + float(i) * 0.62 * size)
		var stretch := Vector3(0.85, 0.85, 1.75) if i == 0 			else Vector3(0.52, 0.52, 0.78)
		var xform := Transform3D(Basis().scaled(stretch * size), center)
		st.append_from(AsteroidModel.build(shape, Vector3.ONE), 0, xform)
	return st.commit()


func _pick_variant() -> String:
	var roll := _rng.randf()
	if roll < 0.60:
		return "errante"
	if roll < 0.88:
		return "chuva"
	return "mineral"


## Nasce fora da tela com vetor que intercepta a rota futura da nave.
func spawn_ahead(distance: float = -1.0, variant: String = "",
		aim_offset: Vector3 = Vector3.ZERO) -> Dictionary:
	if not enabled:
		return {"error": "meteor spawner disabled"}
	if _active.size() >= max_active:
		var oldest: Node3D = _active[0]
		_despawn(oldest, "pool_pressure")
	var ship := _ship_pos()
	var dist := clampf(distance if distance > 0.0 else spawn_distance, 180.0, 1700.0)
	var kind := variant if variant != "" else _pick_variant()
	var mult := _rng.randf_range(speed_multiplier_min, speed_multiplier_max)
	var body := BodyProperties.new()
	body.scale = _rng.randf_range(0.85, 1.15)
	body.density = _rng.randf_range(9.0, 16.0)
	body.restitution = 0.25
	body.rigidity = 0.98  # não se fragmenta no impacto; só a arma derruba
	body.fragility = 1.0e9
	body.radius = 0.6
	body.roll_parts(_rng.randi_range(1, 3), 0.50, 0.90, _rng)

	var obs: Node3D = null
	if not _pool.is_empty():
		obs = _pool.pop_back()
		if obs.has_method("reset_for_pool"):
			obs.call("reset_for_pool")
	if obs == null:
		obs = MeshInstance3D.new()
		obs.set_script(METEOR_SCRIPT)
	obs.mesh = _meteor_mesh(body)
	obs.body = body
	obs.mass = body.mass()
	obs.radius = body.collision_radius()
	obs.scale = Vector3(body.scale, body.scale, body.scale)

	# Origem atrás da neblina; alvo = posição futura da nave (lead lateral).
	var origin := ship + Vector3(
		_rng.randf_range(-260.0, 260.0), _rng.randf_range(-160.0, 160.0), dist)
	var target := ship + aim_offset + Vector3(
		_rng.randf_range(-16.0, 16.0), _rng.randf_range(-10.0, 10.0), 0.0)
	var direction := (target - origin).normalized()
	var speed := _cruise_speed() * mult
	# `global_position` exige nó dentro da árvore; parenta antes de posicionar.
	# Reparent centralizado no controller (raiz da cena; spawner como fallback).
	if controller and controller.has_method("attach_to_scene"):
		controller.call("attach_to_scene", obs, self)
	elif obs.get_parent() != self:
		if obs.get_parent():
			obs.get_parent().remove_child(obs)
		add_child(obs)
	obs.global_position = origin
	obs.velocity = direction * speed
	obs.lethal = true
	obs.kind = "meteor"
	obs.variant = kind
	obs.speed_multiplier = mult
	obs.meteor_armor = 3
	obs.meteor_core = false
	obs.material_override = _material(kind == "mineral")
	obs.add_to_group("meteor")
	obs.add_to_group("obstacle")
	obs.set_process(true)
	obs.visible = true
	if obs.has_method("ensure_trail"):
		obs.call("ensure_trail")
	if controller and controller.has_method("toroidal_lane"):
		obs.set("grid_lane", controller.call("toroidal_lane", origin))

	_active.append(obs)
	_spawned += 1
	_last_spawn = {
		"id": obs.get_instance_id(), "variant": kind, "parts": body.parts,
		"speed": snappedf(speed, 0.01), "multiplier": snappedf(mult, 0.01),
		"position": [snappedf(origin.x, 0.01), snappedf(origin.y, 0.01), snappedf(origin.z, 0.01)],
		"direction": [snappedf(direction.x, 0.01), snappedf(direction.y, 0.01), snappedf(direction.z, 0.01)],
		"eta_s": snappedf(dist / speed, 0.01)
	}
	VoidraLog.info("METEOR", "meteor_spawned", _last_spawn)
	return _last_spawn.duplicate(true)


func spawn_swarm(count: int = 5) -> Array:
	var results: Array = []
	var n := clampi(count, 2, 12)
	for i in range(n):
		var offset := Vector3(
			(float(i) - float(n - 1) * 0.5) * 42.0,
			_rng.randf_range(-30.0, 30.0), 0.0)
		results.append(spawn_ahead(spawn_distance, "chuva", offset))
	return results


func force_collision_ahead(distance: float = 140.0) -> Dictionary:
	var info := spawn_ahead(distance, "errante", Vector3.ZERO)
	if info.has("error"):
		return info
	# Alvo de teste: sem desvio lateral, chega rápido e com rastro visível.
	for obs in _active:
		if int(obs.get_instance_id()) == int(info.get("id", -1)):
			var speed := _cruise_speed() * float(obs.get("speed_multiplier"))
			obs.global_position = _ship_pos() + Vector3(0.0, 0.0, distance)
			obs.velocity = Vector3(0.0, 0.0, -speed)
			info["direction"] = [0.0, 0.0, -1.0]
			break
	return info


func reset() -> void:
	for obs in _active.duplicate():
		_despawn(obs, "restart")
	_timer = 0.0
	_next_spawn = _rng.randf_range(2.0, maxf(spawn_interval_min, 3.0))


func _despawn(obs: Node3D, reason: String) -> void:
	if not is_instance_valid(obs):
		return
	var idx := _active.find(obs)
	if idx >= 0:
		_active.remove_at(idx)
	VoidraLog.info("METEOR", "meteor_despawned", {
		"id": obs.get_instance_id(), "reason": reason,
		"position": obs.global_position
	})
	obs.remove_from_group("meteor")
	obs.remove_from_group("obstacle")
	obs.visible = false
	obs.set_process(false)
	obs.set_physics_process(false)
	_despawned += 1
	_pool.append(obs)


func apply_weapon_hit(target: Node3D, charged: bool = false) -> Dictionary:
	if not is_instance_valid(target) or _active.find(target) < 0:
		return {}
	var armor := maxi(int(target.get("meteor_armor")), 0)
	var dir: Vector3 = target.velocity.normalized() if target.velocity.length_squared() > 0.01 		else Vector3.FORWARD
	if charged or armor <= 1:
		_explode(target, dir)
		return {"mode": "exploded", "armor_left": 0, "target": target.get_instance_id()}
	armor -= 1
	target.set("meteor_armor", armor)
	if armor == 1:
		target.set("meteor_core", true)
		target.material_override = _material(true)
	var chip_body := BodyProperties.new()
	chip_body.scale = 0.35
	chip_body.density = 4.0
	chip_body.roll_parts(1, 0.42, 0.55, _rng)
	if controller and controller.has_method("_spawn_debris"):
		controller.call("_spawn_debris", chip_body,
			target.global_position - dir * 0.4,
			target.velocity * 0.35 + Vector3(
				_rng.randf_range(-4.0, 4.0), _rng.randf_range(-4.0, 4.0), _rng.randf_range(-4.0, 4.0)),
			Vector3(_rng.randf_range(-4.0, 4.0), _rng.randf_range(-4.0, 4.0), _rng.randf_range(-4.0, 4.0)))
	if controller and controller.has_method("_spawn_impact_flash"):
		controller.call("_spawn_impact_flash", target.global_position, -dir,
			Color(1.0, 0.65, 0.20), 12)
	_chipped += 1
	VoidraLog.info("METEOR", "meteor_chipped", {
		"id": target.get_instance_id(), "armor_left": armor, "core": armor == 1
	})
	return {"mode": "chipped", "armor_left": armor, "target": target.get_instance_id()}


func _explode(obs: Node3D, dir: Vector3) -> void:
	var body: BodyProperties = obs.get("body") if "body" in obs else null
	var pos: Vector3 = obs.global_position
	var speed: float = obs.velocity.length()
	var side := dir.cross(Vector3.UP)
	if side.length_squared() < 0.0001:
		side = dir.cross(Vector3.RIGHT)
	side = side.normalized()
	var up := dir.cross(side).normalized()
	if controller and controller.has_method("_spawn_impact_flash"):
		controller.call("_spawn_impact_flash", pos, -dir, Color(1.0, 0.45, 0.06), 30)
	for i in range(4):
		var frag := BodyProperties.new()
		frag.scale = _rng.randf_range(0.30, 0.48)
		frag.density = 6.0
		frag.roll_parts(1, 0.35, 0.55, _rng)
		var spread := (side * _rng.randf_range(-0.35, 0.35)
			+ up * _rng.randf_range(-0.35, 0.35)).normalized()
		var vel: Vector3 = (dir + spread * 0.45).normalized() * speed * _rng.randf_range(0.55, 1.05)
		if controller and controller.has_method("_spawn_debris"):
			controller.call("_spawn_debris", frag, pos + spread * float(i) * 0.3, vel,
				Vector3(_rng.randf_range(-6.0, 6.0), _rng.randf_range(-6.0, 6.0), _rng.randf_range(-6.0, 6.0)))
	_exploded += 1
	VoidraLog.info("METEOR", "meteor_exploded", {
		"id": obs.get_instance_id(), "variant": str(obs.get("variant")),
		"parts": body.parts if body else 0, "fragments": 4,
		"spoils": "rare" if str(obs.get("variant")) == "mineral" else "none"
	})
	_despawn(obs, "exploded")


func update(delta: float) -> void:
	if not enabled:
		return
	_timer += delta
	if _timer >= _next_spawn and _active.size() < max_active:
		_timer = 0.0
		_next_spawn = _rng.randf_range(spawn_interval_min, spawn_interval_max)
		spawn_ahead()
	var ship := _ship_pos()
	var camera := _camera()
	for i in range(_active.size() - 1, -1, -1):
		var obs: Node3D = _active[i]
		if not is_instance_valid(obs):
			_active.remove_at(i)
			continue
		var to_ship := obs.global_position - ship
		if to_ship.length() > despawn_radius or to_ship.z < -despawn_behind:
			_despawn(obs, "out_of_range")
	if _alert and _alert.has_method("update_alerts"):
		_alert.call("update_alerts", _active, camera, ship)
	# audio removido a pedido do usuario


func meteor_state() -> Dictionary:
	var list: Array = []
	var ship := _ship_pos()
	for obs in _active:
		if not is_instance_valid(obs):
			continue
		var speed: float = obs.velocity.length()
		var toward: float = (ship - obs.global_position).dot(obs.velocity.normalized())
		list.append({
			"id": obs.get_instance_id(), "variant": str(obs.get("variant")),
			"position": [snappedf(obs.global_position.x, 0.01),
				snappedf(obs.global_position.y, 0.01), snappedf(obs.global_position.z, 0.01)],
			"velocity": [snappedf(obs.velocity.x, 0.01),
				snappedf(obs.velocity.y, 0.01), snappedf(obs.velocity.z, 0.01)],
			"speed": snappedf(speed, 0.01),
			"eta_s": snappedf(maxf(toward, 0.0) / maxf(speed, 0.01), 0.01),
			"armor": int(obs.get("meteor_armor")),
			"core": bool(obs.get("meteor_core"))
		})
	return {
		"enabled": enabled, "active": _active.size(), "pool": _pool.size(),
		"next_spawn_s": snappedf(maxf(_next_spawn - _timer, 0.0), 0.01),
		"spawned": _spawned, "despawned": _despawned,
		"chipped": _chipped, "exploded": _exploded,
		"speed_ratio": [speed_multiplier_min, speed_multiplier_max],
		"last_spawn": _last_spawn, "meteors": list
	}
