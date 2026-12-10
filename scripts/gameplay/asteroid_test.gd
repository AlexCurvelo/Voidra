extends Node3D
class_name AsteroidTest
## Cena de teste isolada de asteroides.
## Spawna asteroides procedurais à frente da câmera, com material nativo do GLB
## (texturas BaseColor/MetallicRoughness/Normal) ou shader espacial como opção.
## Feedback de câmera (balanço), colisão entre asteroides e destruição/fragmentação.
## Regra: massa × velocidade = energia de impacto → afeta dano e resistência.
## Premissa: frente do jogo é +Z; câmera olha para -Z; asteroides vêm em direção à câmera.

## Shader espacial dos asteroides (shaders/asteroid.gdshader) — usado apenas se use_shader = true.
const ASTEROID_SHADER_PATH = "res://shaders/asteroid.gdshader"
static var _asteroid_shader: Shader = null
static var _asteroid_shader_material: ShaderMaterial = null

@export_group("Câmera")
## Distância de follow da câmera em relação ao ponto focal.
@export var follow_distance: float = 15.0
## FOV da câmera.
@export var fov: float = 75.0
## Intensidade do balanço/feedback de câmera (0 = sem movimento).
@export var camera_shake_intensity: float = 0.6
## Velocidade do balanço da câmera.
@export var camera_shake_speed: float = 6.0

@export_group("Spawn de Asteroides")
## Quantidade de asteroides ativos ao mesmo tempo.
@export var spawn_count: int = 10
## Quantidade de pontos de surgimento (ex.: 3 = esquerda, centro, direita).
@export var spawn_points: int = 3
## Distância inicial de spawn à frente da câmera.
@export var spawn_distance: float = 600.0
## Dispersão horizontal entre os pontos de surgimento.
@export var spawn_spread_x: float = 150.0
## Dispersão vertical dos pontos de surgimento.
@export var spawn_spread_y: float = 60.0
## Dispersão na profundidade (Z) dos pontos de surgimento.
@export var spawn_spread_z: float = 40.0
## Tamanho mínimo do asteroide.
@export var asteroid_size_min: float = 5.0
## Tamanho máximo do asteroide.
@export var asteroid_size_max: float = 20.0
## Velocidade de aproximação em direção à câmera.
@export var approach_speed: float = 20.0
## Se true, re-spawna automaticamente ao ser destruído.
@export var auto_respawn: bool = true

@export_group("Material")
## Se true, aplica o shader espacial. Se false, usa o material nativo do GLB (texturas do asset).
@export var use_shader: bool = false
## Cor base do shader (apenas se use_shader = true).
@export var shader_base_color: Color = Color(0.45, 0.42, 0.40, 1.0)
## Força da emissão do shader (apenas se use_shader = true).
@export var shader_emission_strength: float = 0.15
## Tint de perigo do shader (0 = none, 1 = full) (apenas se use_shader = true).
@export var shader_danger_tint: float = 0.0

@export_group("Deformidade Orgânica (por instância)")
## Escala mínima de deformidade por eixo (1.0 = sem deformidade).
@export var deform_min: float = 0.90
## Escala máxima de deformidade por eixo (1.0 = sem deformidade).
@export var deform_max: float = 1.10
## Se true, aplica deformidade orgânica senoidal em cada instância (evita peças gêmeas sem abrir a malha).
@export var enable_deform: bool = true

@export_group("Iluminação")
## Energia da luz direcional (sol).
@export var light_energy: float = 3.0
## Energia da luz ambiente.
@export var ambient_energy: float = 0.6

@export_group("Destruição")
## Quantidade de fragmentos ao destruir um asteroide.
@export var fragment_count: int = 4
## Se true, fragmenta ao colidir com a câmera.
@export var destroy_on_camera_contact: bool = true
## Distância mínima para considerar contato com a câmera.
@export var contact_distance: float = 3.0

@export_group("Impacto (Massa × Velocidade)")
## Energia mínima de impacto para causar dano no asteroide.
@export var impact_damage_threshold: float = 50.0
## Multiplicador da rigidez na resistência ao dano.
@export var impact_rigidity_factor: float = 1.0
## Multiplicador da fragilidade na resistência ao dano.
@export var impact_fragility_factor: float = 1.0

var _camera: Camera3D = null
var _asteroids: Array[Obstacle] = []
var _rng: RandomNumberGenerator = null
var _shake_timer: float = 0.0

func _ready() -> void:
	_camera = get_node_or_null("Camera3D")
	if _camera == null:
		push_error("AsteroidTest: Camera3D não encontrada na cena.")
		return
	_rng = RandomNumberGenerator.new()
	_rng.seed = 42
	# Carrega o shader espacial apenas se use_shader for true.
	if use_shader:
		_asteroid_shader = load(ASTEROID_SHADER_PATH) as Shader
		if _asteroid_shader:
			_asteroid_shader_material = ShaderMaterial.new()
			_asteroid_shader_material.shader = _asteroid_shader
			_aplicar_parametros_shader()
	# Aplica iluminação exportada.
	var dir_light = get_node_or_null("DirectionalLight")
	if dir_light:
		dir_light.light_energy = light_energy
	var env = get_node_or_null("WorldEnvironment")
	if env and env.environment:
		env.environment.ambient_light_color = Color(0.5, 0.5, 0.6, 1)
		env.environment.background_color = Color(0.02, 0.02, 0.04, 1)
	_spawn_asteroids()


func _aplicar_parametros_shader() -> void:
	if not _asteroid_shader_material:
		return
	_asteroid_shader_material.set_shader_parameter("base_color", shader_base_color)
	_asteroid_shader_material.set_shader_parameter("emission_strength", shader_emission_strength)
	_asteroid_shader_material.set_shader_parameter("danger_tint", shader_danger_tint)


func _deform_mesh(mesh: Mesh) -> Mesh:
	## Aplica deformidade orgânica por instância sem abrir a malha.
	## O fator de escala varia suavemente com a posição (senoidal), não por vértice isolado,
	## então faces adjacentes se deformam de forma semelhante e a malha fica conectada.
	## deform_min/deform_max limitam a variação máxima para não desconfigurar o asset.
	if not enable_deform:
		return mesh
	var out := ArrayMesh.new()
	for si in range(mesh.get_surface_count()):
		var arrays := mesh.surface_get_arrays(si)
		var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var new_verts := PackedVector3Array()
		new_verts.resize(verts.size())
		# Offset de fase aleatório por instância para cada asteroide ser diferente.
		var phase_x := _rng.randf_range(0.0, 6.28)
		var phase_y := _rng.randf_range(0.0, 6.28)
		var phase_z := _rng.randf_range(0.0, 6.28)
		for i in range(verts.size()):
			var v := verts[i]
			# Fator de escala suave baseado na posição (contínuo entre vértices vizinhos).
			var nx := sin(v.x * 1.2 + phase_x)
			var ny := sin(v.y * 1.2 + phase_y)
			var nz := sin(v.z * 1.2 + phase_z)
			var factor := 1.0 + (nx + ny + nz) / 3.0 * 0.15  # variação de ±15%
			# Limita dentro de deform_min/deform_max.
			var sx := clampf(factor, deform_min, deform_max)
			var sy := clampf(factor, deform_min, deform_max)
			var sz := clampf(factor, deform_min, deform_max)
			new_verts[i] = Vector3(v.x * sx, v.y * sy, v.z * sz)
		arrays[Mesh.ARRAY_VERTEX] = new_verts
		# Mantém as normais originais (iluminação preservada).
		out.add_surface_from_arrays(mesh.surface_get_primitive_type(si), arrays)
		var mat := mesh.surface_get_material(si)
		if mat != null:
			out.surface_set_material(out.get_surface_count() - 1, mat)
	return out


func _spawn_asteroids() -> void:
	while _asteroids.size() < spawn_count:
		var obs := Obstacle.new()
		obs.name = "Asteroid_%d" % _asteroids.size()
		# Tamanho aleatório.
		var s := _rng.randf_range(asteroid_size_min, asteroid_size_max)
		var size := Vector3(s, s, s)
		# Mesh procedural a partir do GLB base (com materiais/texturas do asset).
		var mesh := AsteroidModel.build(0, size)
		if mesh == null:
			push_warning("AsteroidTest: não foi possível carregar asteroid_base.glb")
			continue
		# Aplica deformidade randômica por instância (evita peças gêmeas).
		if enable_deform:
			mesh = _deform_mesh(mesh)
		obs.mesh = mesh
		# Aplica material: nativo do GLB ou shader espacial (opção).
		if use_shader and _asteroid_shader_material:
			obs.material_override = _asteroid_shader_material.duplicate()
		# Se use_shader = false, o material nativo do GLB fica visível (texturas do asset).
		obs.scale = Vector3.ONE
		obs.radius = s * 0.55
		obs.mass = s * s * s * 0.4
		obs.lethal = true
		# CollisionShape para colisão física.
		var shape := CollisionShape3D.new()
		shape.shape = SphereShape3D.new()
		(shape.shape as SphereShape3D).radius = s * 0.55
		obs.add_child(shape)
		# Calcula os pontos de surgimento à frente da câmera (ex.: 3 pontos: esquerda, centro, direita).
		var forward := -_camera.global_transform.basis.z
		var right := _camera.global_transform.basis.x
		var up := _camera.global_transform.basis.y
		var center := _camera.global_position + forward * spawn_distance
		# Escolhe um dos pontos de surgimento aleatoriamente.
		var point_idx := _rng.randi_range(0, maxf(spawn_points - 1, 0))
		# Distribui os pontos horizontalmente em torno do centro.
		var point_offset := right * ((float(point_idx) - float(spawn_points - 1) * 0.5) * spawn_spread_x)
		var spawn_point := center + point_offset
		# Pequeno desvio aleatório ao redor do ponto escolhido.
		var offset := right * _rng.randf_range(-spawn_spread_x * 0.25, spawn_spread_x * 0.25) \
			+ up * _rng.randf_range(-spawn_spread_y, spawn_spread_y) \
			+ forward * _rng.randf_range(-spawn_spread_z, spawn_spread_z)
		var pos := spawn_point + offset
		obs.position = pos
		# Velocidade em direção à câmera (-Z).
		var dir := (_camera.global_position - pos).normalized()
		obs.velocity = dir * approach_speed
		obs.rebuild_tumble()
		obs.add_to_group("obstacle")
		add_child(obs)
		_asteroids.append(obs)


func _process(delta: float) -> void:
	if _camera == null:
		return
	# Feedback de câmera: leve balanço para não ficar estática.
	_shake_timer += delta
	var shake_offset := Vector3(
		sin(_shake_timer * camera_shake_speed) * 0.15 * camera_shake_intensity,
		cos(_shake_timer * camera_shake_speed * 0.7) * 0.12 * camera_shake_intensity,
		0.0)
	_camera.position = Vector3(0, 0, follow_distance) + shake_offset

	var i: int = 0
	while i < _asteroids.size():
		var obs: Obstacle = _asteroids[i]
		if not is_instance_valid(obs):
			_asteroids.remove_at(i)
			continue
		# Aproxima em direção à câmera.
		obs.position += obs.velocity * delta
		if obs.tumble:
			obs.tumble.apply_to(obs, delta)
		# Colisão entre asteroides (pares).
		var j: int = i + 1
		while j < _asteroids.size():
			var other: Obstacle = _asteroids[j]
			if is_instance_valid(other) and not other.is_queued_for_deletion() \
					and not obs.is_queued_for_deletion():
				var dist: float = obs.global_position.distance_to(other.global_position)
				var min_dist: float = obs.radius + other.radius
				if dist < min_dist:
					_apply_asteroid_collision(obs, other)
			j += 1
		# Contato com a câmera → destrói e fragmenta.
		if destroy_on_camera_contact \
				and obs.global_position.distance_to(_camera.global_position) < contact_distance:
			_destroy_asteroid(obs)
			_asteroids.remove_at(i)
			if auto_respawn:
				_spawn_asteroids()
			continue
		i += 1
	if _asteroids.size() < spawn_count:
		_spawn_asteroids()


func _calcular_energia_impacto(a: Obstacle, b: Obstacle) -> float:
	## Energia cinética da colisão: 0.5 × massa × velocidade_relativa²
	var rel_vel := a.velocity - b.velocity
	var energia := 0.5 * a.mass * rel_vel.length_squared()
	return energia


func _resistencia_asteroide(obs: Obstacle) -> float:
	## Resistência baseada em rigidez e fragilidade do BodyProperties.
	var rigidez := obs.body.rigidity if obs.body else 1.0
	var fragilidade := obs.body.fragility if obs.body else 1.0e9
	## Rigidez alta = mais difícil de quebrar; fragilidade baixa = mais difícil de estilhaçar.
	var resistencia := rigidez * impact_rigidity_factor
	resistencia /= maxf(fragilidade * impact_fragility_factor, 0.001)
	return maxf(resistencia, 0.001)


func _apply_asteroid_collision(a: Obstacle, b: Obstacle) -> void:
	if not is_instance_valid(a) or not is_instance_valid(b):
		return
	if not a.is_inside_tree() or not b.is_inside_tree():
		return
	# Calcula energia de impacto (massa × velocidade).
	var energia := _calcular_energia_impacto(a, b)
	var resistencia_a := _resistencia_asteroide(a)
	var resistencia_b := _resistencia_asteroide(b)
	var dano_a := energia / maxf(resistencia_a, 0.001)
	var dano_b := energia / maxf(resistencia_b, 0.001)
	# Só causa dano se a energia exceder o threshold.
	if dano_a >= impact_damage_threshold:
		var destroyed_a := a.apply_damage(false)
		if destroyed_a:
			_destroy_asteroid(a)
	if dano_b >= impact_damage_threshold:
		var destroyed_b := b.apply_damage(false)
		if destroyed_b:
			_destroy_asteroid(b)
	# Troca de velocidade (colisão elástica simples).
	var va := a.velocity
	var vb := b.velocity
	a.velocity = vb
	b.velocity = va
	# Pequeno impulso de separação para não grudar.
	var dir := (a.global_position - b.global_position).normalized()
	if dir.length_squared() < 0.0001:
		dir = Vector3(1.0, 0.0, 0.0)
	a.position += dir * 0.5
	b.position -= dir * 0.5
	VoidraLog.info("ASTEROID_TEST", "asteroid_collision", {
		"id_a": a.get_instance_id(), "id_b": b.get_instance_id(),
		"energia": snappedf(energia, 0.01),
		"dano_a": snappedf(dano_a, 0.01),
		"dano_b": snappedf(dano_b, 0.01),
		"threshold": snappedf(impact_damage_threshold, 0.01)
	})

func _destroy_asteroid(obs: Obstacle) -> void:
	if not is_instance_valid(obs) or not obs.is_inside_tree():
		return
	# Fragmenta em pedaços menores que se afastam.
	var pos := obs.global_position
	var vel_dir := obs.velocity.normalized()
	for i in range(fragment_count):
		var frag := Obstacle.new()
		var fs := _rng.randf_range(1.0, 3.0)
		var fsize := Vector3(fs, fs, fs)
		var fmesh := AsteroidModel.build(0, fsize)
		if fmesh != null:
			frag.mesh = fmesh
			# Aplica deformidade randômica nos fragmentos também.
			if enable_deform:
				frag.mesh = _deform_mesh(fmesh)
			if use_shader and _asteroid_shader_material:
				frag.material_override = _asteroid_shader_material.duplicate()
		frag.scale = Vector3.ONE
		frag.radius = fs * 0.55
		frag.mass = fs * fs * fs * 0.2
		# Fragmentos voam para fora.
		var spread := (Vector3(
			_rng.randf_range(-1.0, 1.0),
			_rng.randf_range(-1.0, 1.0),
			_rng.randf_range(-1.0, 1.0))).normalized()
		var fvel := (vel_dir * 0.5 + spread * 1.5) * approach_speed
		frag.global_position = pos
		frag.velocity = fvel
		frag.rebuild_tumble()
		frag.add_to_group("obstacle")
		add_child(frag)
		# Remove o fragmento após 2 segundos (timer próprio do fragmento).
		var t := Timer.new()
		t.one_shot = true
		t.wait_time = 2.0
		frag.add_child(t)
		t.timeout.connect(frag.queue_free)
		t.start()
	obs.queue_free()
	VoidraLog.info("ASTEROID_TEST", "asteroid_destroyed", {
		"id": obs.get_instance_id(), "position": pos, "fragments": fragment_count
	})
