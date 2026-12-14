extends MeshInstance3D
class_name Obstacle
## Obstáculo (asteroide) procedural simples: um corpo único, sem aglomeração.
## Guarda velocidade para refletir a reação ao ser atingido (3ª Lei de Newton).

## Massa do obstáculo.
@export var mass: float = 1.0
## Tamanho do raio de colisão.
@export var radius: float = 0.6
## false = detrito visual fora da grade navegável (preenche a tela, não causa dano).
## Se ligado, este obstáculo causa dano.
@export var lethal: bool = true
var grid_lane: Vector2i = Vector2i(-1, -1)  # índice toroidal da grade (telemetria)
## Escala/densidade/restituição/rigidez compartilhadas com nave e estilhaços.
var body: BodyProperties = null
var fragmented: bool = false  # destruído no impacto: não volta a colidir
var velocity: Vector3 = Vector3.ZERO  # velocidade atual (m/s)
## No vácuo não há arrasto: toda a energia do impacto vira movimento/torque.
## Arrasto por segundo (0 = sem arrasto no espaço).
@export var drag_per_second: float = 0.0
var tumble: TumbleIntegrator = null
var tier: String = ""
var tier_index: int = -1
var monster: bool = false
var damage_level: int = 0
var damage_meshes: Array[Mesh] = []
var max_damage: int = 3
## Corpo encolhe e desaparece.
## Tempo para encolher e sumir.
@export var shrink_duration: float = 0.35
var _shrinking: bool = false
var _shrink_timer: float = 0.0
var _shrink_base_scale: Vector3 = Vector3.ONE
## Setor determinístico que gerou o corpo (telemetria).
var sector: int = 0
## Hibernação: tumble/deriva pausados; o fluxo em Z continua no controller.
var hibernated: bool = false
## LOD visual: simplificado (apenas visibilidade).
var lod_level: int = 1
## Distância para simplificar/ocultar detalhe visual.
@export var lod_distance: float = 700.0
## Surgimento suave no horizonte.
var emerging: bool = false
var emerge_elapsed: float = 0.0
var emerge_duration: float = 3.5
var _emerge_base_scale: Vector3 = Vector3.ONE
var _emerge_material: StandardMaterial3D = null
var _emerge_shared_material: Material = null
var _emerge_base_alpha: float = 1.0
var _emerge_base_emission: float = 1.0

func _enter_tree() -> void:
	# TRACE: perigos reciclam muito e o dicionário+JSON custava em cada respawn.
	if not VoidraLog.is_enabled(VoidraLog.LEVEL_TRACE, "OBSTACLE"):
		return
	VoidraLog.trace("OBSTACLE", "obstacle_entered_tree", {
		"id": get_instance_id(), "position": global_position,
		"mass": mass, "radius": radius, "lethal": lethal,
		"grid_lane": [grid_lane.x, grid_lane.y]
	})

func _exit_tree() -> void:
	if not VoidraLog.is_enabled(VoidraLog.LEVEL_TRACE, "OBSTACLE"):
		return
	VoidraLog.trace("OBSTACLE", "obstacle_exited_tree", {
		"id": get_instance_id(), "position": global_position,
		"velocity": velocity
	})

## Corpos compostos têm mais inércia: giram mais devagar.
func rebuild_tumble() -> void:
	var inertia := Vector3(1.0, 2.0, 3.5)
	var inertia_scale := 1.0
	if body:
		inertia = body.inertia_tensor()
		inertia_scale = maxf(inertia.y / 2.0, 1.0)
	var omega0 := Vector3(
		randf_range(-0.7, 0.7),
		randf_range(1.8, 3.0) * (1.0 if randf() < 0.5 else -1.0),
		randf_range(-0.7, 0.7)
	) / inertia_scale
	tumble = TumbleIntegrator.new(inertia, omega0)

## Volta ao estado de "novo" para reaproveitar o nó culled.
func reset_for_pool() -> void:
	_finish_emerge()
	tier = ""
	tier_index = -1
	monster = false
	damage_level = 0
	damage_meshes.clear()
	visible = true
	set_process(true)
	set_physics_process(true)
	lethal = true
	fragmented = false
	velocity = Vector3.ZERO
	tumble = null
	body = null
	sector = 0
	hibernated = false
	lod_level = 1
	_shrinking = false
	_shrink_timer = 0.0
	_shrink_base_scale = Vector3.ONE
	scale = Vector3.ONE
	mass = 1.0
	radius = 0.6

## Inicia o surgimento suave.
func begin_emerge(mat: Material, seconds: float) -> void:
	# Captura a escala antes de `_finish_emerge()` (que restaura a base anterior):
	# senão o corpo nasce em escala 1 e fica menor que o próprio raio de colisão.
	var base_scale := scale
	_finish_emerge()
	_emerge_base_scale = base_scale
	emerge_duration = maxf(seconds, 0.01)
	emerge_elapsed = 0.0
	_emerge_shared_material = mat
	if mat is StandardMaterial3D:
		var src: StandardMaterial3D = mat as StandardMaterial3D
		var fade := src.duplicate(true) as StandardMaterial3D
		_emerge_base_alpha = src.albedo_color.a
		_emerge_base_emission = src.emission_energy_multiplier
		fade.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		fade.albedo_color.a = 0.0
		fade.emission_energy_multiplier = 0.0
		_emerge_material = fade
		material_override = fade
	scale = _emerge_base_scale * 0.12
	emerging = true

func update_emerge(delta: float) -> void:
	if not emerging:
		return
	emerge_elapsed += maxf(delta, 0.0)
	var t := clampf(emerge_elapsed / maxf(emerge_duration, 0.01), 0.0, 1.0)
	var smooth := t * t * (3.0 - 2.0 * t)
	scale = _emerge_base_scale * lerpf(0.12, 1.0, smooth)
	if _emerge_material:
		_emerge_material.albedo_color.a = _emerge_base_alpha * smooth
		_emerge_material.emission_energy_multiplier = _emerge_base_emission * smooth
	if t >= 1.0:
		_finish_emerge()

func _finish_emerge() -> void:
	_emerge_material = null
	if emerging:
		material_override = _emerge_shared_material
	scale = _emerge_base_scale if _emerge_base_scale != Vector3.ZERO else scale
	emerging = false
	_emerge_shared_material = null
	emerge_elapsed = 0.0

## Atualiza letalidade em runtime (perímetro dinâmico), preservando fade de emerge.
func set_lethal_state(is_lethal: bool, mat_lethal: Material, mat_decor: Material) -> void:
	if lethal == is_lethal:
		return
	lethal = is_lethal
	var target_mat: Material = mat_lethal if is_lethal else mat_decor
	if emerging:
		_emerge_shared_material = target_mat
		if target_mat is StandardMaterial3D and _emerge_material != null:
			var src := target_mat as StandardMaterial3D
			_emerge_base_alpha = src.albedo_color.a
			_emerge_base_emission = src.emission_energy_multiplier
			var t := clampf(emerge_elapsed / maxf(emerge_duration, 0.01), 0.0, 1.0)
			var smooth := t * t * (3.0 - 2.0 * t)
			_emerge_material.albedo_color = Color(src.albedo_color.r, src.albedo_color.g, src.albedo_color.b, _emerge_base_alpha * smooth)
			_emerge_material.emission_enabled = src.emission_enabled
			_emerge_material.emission = src.emission
			_emerge_material.emission_energy_multiplier = _emerge_base_emission * smooth
		return
	material_override = target_mat

## LOD barato e honesto: longe o corpo continua visível (é o cenário), mas
## deixa de projetar sombra. Antes esta função só reafirmava `visible = true`
## e não economizava nada.
func update_lod(distance: float) -> void:
	var simple := distance > maxf(lod_distance, 0.0)
	var level: int = 0 if simple else 1
	if level == lod_level:
		return
	lod_level = level
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF if simple \
		else GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	if VoidraLog.is_enabled(VoidraLog.LEVEL_TRACE, "SPAWN"):
		VoidraLog.trace("SPAWN", "obstacle_lod_changed", {
			"id": get_instance_id(), "distance": snappedf(distance, 0.1), "level": level
		})

func _process(delta: float) -> void:
	if _shrinking:
		_shrink_timer += delta
		var t := clampf(_shrink_timer / maxf(shrink_duration, 0.001), 0.0, 1.0)
		scale = _shrink_base_scale * (1.0 - t)
		if t >= 1.0:
			queue_free()
		return
	if tumble and not hibernated:
		tumble.apply_to(self, delta)
		var flips := tumble.consume_flips()
		if flips > 0:
			VoidraLog.trace("TUMBLE", "obstacle_dzhanibekov", {
				"id": get_instance_id(), "flips": tumble.flip_count
			})
	if velocity.length() > 0.001:
		position += velocity * delta
		if drag_per_second > 0.0:
			velocity *= exp(-drag_per_second * delta)
		if velocity.length() < 0.01:
			velocity = Vector3.ZERO

## Arranca o corpo: como não há partes, gera um estilhaço com o corpo inteiro
## reduzido e marca para encolher. Mantém compatibilidade com arma/colisão.
func detach_module(count: int = 1) -> Dictionary:
	if body == null:
		return {}
	var b := body.duplicate(true) as BodyProperties
	b.scale = body.scale * 0.5
	b.parts = 1
	var pos := global_position
	return {"position": pos, "body": b, "removed": 1,
		"parts_left": 0, "shape": 0}

## Aplica um "hit" de dano: troca a malha pelo próximo estado de dano.
## Retorna true se o corpo foi destruído (atingiu o último estado).
func apply_damage(charged: bool = false) -> bool:
	if monster and not charged:
		return false
	if damage_meshes.is_empty():
		begin_shrink_and_despawn()
		return true
	damage_level = mini(damage_level + 1, damage_meshes.size() - 1)
	if damage_level < damage_meshes.size():
		mesh = damage_meshes[damage_level]
	if damage_level >= max_damage:
		begin_shrink_and_despawn()
		return true
	return false

func begin_shrink_and_despawn() -> void:
	if _shrinking or is_queued_for_deletion():
		return
	_shrinking = true
	_shrink_timer = 0.0
	_shrink_base_scale = scale
	lethal = false
	fragmented = true
	if is_in_group("obstacle"):
		remove_from_group("obstacle")
	VoidraLog.info("OBSTACLE", "obstacle_shrinking", {
		"id": get_instance_id(), "parts": body.parts if body else -1,
		"duration_s": shrink_duration
	})

func apply_impulse(impulse: Vector3, point: Vector3 = Vector3.ZERO) -> void:
	var before := velocity
	velocity += impulse / maxf(mass, 0.001)
	var torque := Vector3.ZERO
	if point != Vector3.ZERO and tumble:
		var lever := point - global_position
		torque = lever.cross(impulse)
		var inertia := Vector3(1.0, 2.0, 3.5)
		var gain: float = 0.6 + 0.4 * (body.rigidity if body else 0.6)
		tumble.omega += Vector3(
			torque.x / inertia.x, torque.y / inertia.y, torque.z / inertia.z
		) * gain
	VoidraLog.debug("OBSTACLE", "obstacle_impulse", {
		"id": get_instance_id(), "impulse": impulse, "mass": mass,
		"velocity_before": before, "velocity_after": velocity,
		"torque": torque, "omega": tumble.omega if tumble else Vector3.ZERO,
		"body": body.to_dict() if body else {}
	})