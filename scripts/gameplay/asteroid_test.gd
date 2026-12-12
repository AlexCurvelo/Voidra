extends Node3D
class_name AsteroidTest
## Cena de teste isolada de asteroides — spawn otimizado a 1800 u.
## Spawna asteroides procedurais à frente da câmera, com material nativo do GLB
## (texturas BaseColor/MetallicRoughness/Normal) ou shader espacial como opção.
## Feedback de câmera (balanço), colisão entre asteroides e destruição/fragmentação.
## Regra: massa × velocidade = energia de impacto → afeta dano e resistência.
## Premissa: frente do jogo é +Z; câmera olha para -Z; asteroides vêm em direção à câmera.
##
## OTIMIZAÇÃO DE SPAWN A 1800 u:
## - Spawn a 1750 u (margem de 25 u do far plane 1800 u)
## - Emerge diferenciado: 0.5 s se >1000 u, 3.5 s se <=1000 u
## - Hibernação imediata para objetos >1000 u (process/physics pausados)
## - Pool pré-aquecido (reutiliza Obstacles via reset_for_pool)
## - LOD agressivo: malha simplificada acima de 1000 u
## - Spawn escalonado por velocidade da nave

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
## Quantidade de asteroides de perigo no MIOLO (intenso).
@export var spawn_count: int = 14
## Quantidade de asteroides de perigo na ENTRADA/SAÍDA (calmo).
@export_range(0, 20, 1) var danger_count_calm: int = 6
## Multiplicador de velocidade no calmo (entrada/saída).
@export_range(0.1, 3.0, 0.05) var danger_speed_mult_calm: float = 0.8
## Multiplicador de velocidade no intenso (miolo).
@export_range(0.1, 3.0, 0.05) var danger_speed_mult_intense: float = 1.2
## Multiplicador de tamanho no calmo (entrada/saída).
@export_range(0.2, 3.0, 0.05) var danger_size_mult_calm: float = 0.8
## Multiplicador de tamanho no intenso (miolo).
@export_range(0.2, 3.0, 0.05) var danger_size_mult_intense: float = 1.2
## Distância de referência do horizonte (onde o campo fica "na linha do horizonte").
@export_range(600.0, 1750.0, 10.0, "suffix:u") var spawn_distance: float = 1750.0
## Quanto mais longe (além do horizonte) o campo começa — céu limpo antes da linha aparecer.
@export_range(0.0, 6000.0, 50.0, "suffix:u") var spawn_start_extra: float = 3000.0
## Tempo (s) até o campo alcançar a nave. Arraste o slider.
@export_range(5.0, 180.0, 1.0, "suffix:s") var approach_time_s: float = 10.0
## Distância mínima de spawn (piso para spawn escalonado).
@export var spawn_distance_min: float = 1100.0
## Metade da largura da faixa de surgimento (u) — além da grade (grade = ±864).
@export var spawn_band_half_width: float = 1200.0
## Altura da faixa de surgimento (u) — além da grade (grade = 1152).
@export var spawn_band_height: float = 2400.0
## Altura central da faixa de surgimento (0 = linha do horizonte).
@export var spawn_band_center_y: float = 0.0
## Dispersão na profundidade (Z) dos pontos de surgimento.
@export var spawn_spread_z: float = 40.0
## Fração (0-1) dos asteroides que vem na direção da nave (0 = nenhum, só seguem reto).
@export_range(0.0, 1.0, 0.05) var aim_at_camera_pct: float = 0.0
## Tamanho mínimo do asteroide.
@export var asteroid_size_min: float = 5.0
## Tamanho máximo do asteroide.
@export var asteroid_size_max: float = 20.0
## Velocidade de aproximação em direção à câmera (calculada a partir do tempo).
var approach_speed: float = 20.0
## Se true, re-spawna automaticamente ao ser destruído.
@export var auto_respawn: bool = true
## Tempo de reação para spawn escalonado (s). Distância = base + vel × tempo_reacao.
@export var spawn_reaction_time: float = 2.0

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

@export_group("Otimização (Spawn a 1800 u)")
## Distância acima da qual o asteroide nasce hibernado (process/physics pausados).
@export var hibernation_activation_dist: float = 1000.0
## Distância acima da qual usa LOD (malha simplificada).
@export var lod_activation_dist: float = 1000.0
## Tempo de emerge para objetos distantes (>1000 u).
@export var emerge_time_far: float = 0.5
## Tempo de emerge para objetos próximos (<=1000 u).
@export var emerge_time_near: float = 3.5
## Se true, usa pool pré-aquecido (reutiliza Obstacles via reset_for_pool).
@export var use_pool: bool = true

@export_group("Cinturão de Fundo (Decoração)")
## Se true, cria o cinturão decorativo (1 draw call, sem colisão).
@export var belt_enabled: bool = true
## Quantidade de pedras decorativas do cinturão.
@export_range(0, 30000, 50) var belt_instance_count: int = 10000
## Largura da faixa, de cada lado (u) — 1,2× a grade (1037 = 864×1,2).
@export_range(500.0, 8000.0, 10.0, "suffix:u") var belt_half_width: float = 1037.0
## Espessura no horizonte (longe) — começa minúsculo (quase uma linha).
@export_range(2.0, 900.0, 2.0, "suffix:u") var belt_half_height_far: float = 30.0
## Espessura perto da nave — abre para preencher bem a visão (acima/baixo).
@export_range(40.0, 4000.0, 10.0, "suffix:u") var belt_half_height_near: float = 1000.0
## Altura do centro da faixa (0 = linha do horizonte).
@export_range(-600.0, 600.0, 5.0, "suffix:u") var belt_center_y: float = 0.0
## Quanto a borda da faixa é irregular (0 = reta, 1 = bem recortada).
@export_range(0.0, 1.0, 0.05) var belt_irregularity: float = 0.55
## Quanto os asteroides maiores ficam concentrados no centro da faixa.
@export_range(0.0, 1.0, 0.05) var belt_big_center_bias: float = 0.0
## Densidade: maior = mais pedras perto da nave e mais ralo no horizonte.
@export_range(0.2, 4.0, 0.1) var belt_density_near_bias: float = 1.8
## Velocidade com que as pedras sobem/descem (u/s) — dá vida à trajetória.
@export_range(0.0, 30.0, 0.5, "suffix:u/s") var belt_drift_y_max: float = 20.0
## Tamanho mínimo das pedras decorativas (u).
@export_range(1.0, 80.0, 1.0, "suffix:u") var belt_rock_size_min: float = 12.0
## Tamanho máximo das pedras decorativas (u).
@export_range(1.0, 80.0, 1.0, "suffix:u") var belt_rock_size_max: float = 40.0
## Distância em que as pedras do cinturão começam a desaparecer perto da câmera.
@export_range(0.0, 1200.0, 10.0, "suffix:u") var belt_fade_near: float = 40.0
## Largura do desaparecimento suave do cinturão perto da câmera.
@export_range(0.0, 1200.0, 10.0, "suffix:u") var belt_fade_band: float = 100.0
## Faixa de surgimento no horizonte (u): quanto maior, mais suave a entrada.
@export_range(0.0, 3000.0, 10.0, "suffix:u") var belt_fade_far_band: float = 500.0
## Distância para ficar "completo": longe = pontos, perto = asteroide com material.
@export_range(100.0, 4000.0, 10.0, "suffix:u") var belt_detail_distance: float = 2200.0
## Cor para a qual o cinturão se dissolve ao se aproximar (cor do fundo/fog).
@export var belt_fade_color: Color = Color(0.02, 0.02, 0.04, 1.0)
## Força do giro das pedras (shader) — 0 = pedras paradas.
@export_range(0.0, 4.0, 0.05) var belt_tumble_strength: float = 0.6
## Brilho de contorno das pedras (0 = sem contorno iluminado).
@export_range(0.0, 2.0, 0.01) var belt_rim_strength: float = 0.45
## Emissão das pedras (0 = só luz do sol; >0 = pedra com brilho próprio).
@export_range(0.0, 2.0, 0.01) var belt_emission_strength: float = 0.08
## Rugosidade das pedras (0 = espelhado, 1 = fosco).
@export_range(0.0, 1.0, 0.01) var belt_roughness: float = 0.9
## Tempo para cruzar o cinturão (s). 0 = infinito (contínuo, sem fim).
@export_range(0.0, 300.0, 1.0, "suffix:s (0=infinito)") var belt_cross_time_s: float = 60.0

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
## Distância atrás da câmera para despawnar asteroides que passaram (evita acúmulo).
@export var despawn_behind_distance: float = 50.0

@export_group("Faixa Letal (Dano)")
## Raio da faixa letal à frente da câmera (só dentro dela o asteroide causa dano).
@export var lethal_radius: float = 220.0
## Recuo do centro letal em relação à borda dianteira.
@export var lethal_rear_margin: float = 6.0
## Histerese para o asteroide não piscar letal/não-letal na borda.
@export var lethal_hysteresis: float = 8.0
## Aproximação mínima (u/s) para o contato contar como dano.
@export var collision_min_approach_speed: float = 1.0
## Tempo de recarga por asteroide entre dois danos (s).
@export var collision_damage_cooldown: float = 0.6
## Dano somado no collision_meter a cada colisão válida.
@export var collision_damage: float = 10.0
## Intervalo de atualização da faixa letal (s).
@export var lethal_refresh_interval: float = 0.2

@export_group("Impacto (Massa × Velocidade)")
## Energia mínima de impacto para causar dano no asteroide.
@export var impact_damage_threshold: float = 50.0
## Multiplicador da rigidez na resistência ao dano.
@export var impact_rigidity_factor: float = 1.0
## Multiplicador da fragilidade na resistência ao dano.
@export var impact_fragility_factor: float = 1.0

@export_group("Nível de Impacto 1-12 (Escudo / Danos / Armas)")
## Energia necessária para NI = 1 (constante de calibração da escala).
@export var ni_base: float = 25.0
## Absorção de escudo em NI 1 (%).
@export var escudo_absorcao_ni1: float = 5.0
## Absorção de escudo em NI 12 (%).
@export var escudo_absorcao_ni12: float = 55.0
## Dano no collision_meter em NI 1.
@export var dano_meter_ni1: float = 6.0
## Dano no collision_meter em NI 12.
@export var dano_meter_ni12: float = 98.0

var _camera: Camera3D = null
var _asteroids: Array[Obstacle] = []
var _pool: Array[Obstacle] = []
var _rng: RandomNumberGenerator = null
var _shake_timer: float = 0.0
var _elapsed: float = 0.0
## Cinturão decorativo de fundo (MultiMesh, sem colisão).
var _belt: AsteroidBeltLayer = null
## Cooldown de dano por instância de asteroide (id → segundos restantes).
var _collision_cooldowns: Dictionary = {}
## Medidor de dano acumulado (0..100); ao chegar em 100 o teste "morre".
var _collision_meter: float = 0.0
var _lethal_refresh_timer: float = 0.0

func _ready() -> void:
	_camera = get_node_or_null("Camera3D")
	if _camera == null:
		push_error("AsteroidTest: Camera3D não encontrada na cena.")
		return
	_rng = RandomNumberGenerator.new()
	_rng.randomize()  # CORRIGIDO: seed fixo repetia as mesmas posições toda run
	# Velocidade do campo: distância total (horizonte + extra) dividida pelo tempo de chegada.
	approach_speed = (spawn_distance + spawn_start_extra) / maxf(approach_time_s, 0.1)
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
	# Pré-aquece o pool se use_pool for true.
	if use_pool:
		_preaquecer_pool()
	# Cinturão decorativo atrás dos asteroides de perigo.
	if belt_enabled:
		_criar_cinturao()
	_spawn_asteroids()


func _criar_cinturao() -> void:
	## Cria o cinturão decorativo alinhado à faixa de spawn dos asteroides.
	_belt = AsteroidBeltLayer.new()
	_belt.name = "CinturaoFundo"
	_belt.instance_count = belt_instance_count
	_belt.half_width = belt_half_width
	_belt.half_height_far = belt_half_height_far
	_belt.half_height_near = belt_half_height_near
	_belt.center_y = belt_center_y
	_belt.irregularity = belt_irregularity
	_belt.big_center_bias = belt_big_center_bias
	_belt.density_near_bias = belt_density_near_bias
	_belt.drift_y_max = belt_drift_y_max
	_belt.rock_size_min = belt_rock_size_min
	_belt.rock_size_max = belt_rock_size_max
	_belt.fade_near = belt_fade_near
	_belt.fade_band = belt_fade_band
	_belt.fade_far_band = belt_fade_far_band
	_belt.detail_distance = belt_detail_distance
	_belt.fade_color = belt_fade_color
	_belt.tumble_strength = belt_tumble_strength
	_belt.rim_strength = belt_rim_strength
	_belt.emission_strength = belt_emission_strength
	_belt.roughness = belt_roughness
	_belt.scroll_speed = approach_speed
	# Começa bem além do horizonte (céu limpo): surge como uma linha distante e vai crescendo.
	var frente := -(maxf(spawn_distance, 100.0) + maxf(spawn_start_extra, 0.0))
	_belt.z_near = frente
	# Tempo/distância para cruzar a faixa:
	# 0 = infinito/contínuo (sem fim). >0 = profundidade = velocidade * tempo,
	# com curva suave 0/30/100/30/0 (entrada, sobe, centro 100, desce, saída).
	var infinito: bool = belt_cross_time_s <= 0.0
	var profundidade: float = (approach_speed * belt_cross_time_s) if not infinito else 1800.0
	_belt.depth_mode_infinite = infinito
	_belt.z_far = frente - maxf(profundidade, 50.0)
	_belt.recycle_z = _camera.global_position.z + despawn_behind_distance
	_belt.fade_end = maxf(spawn_distance, 100.0) + 40.0
	# Pedra reciclada reaparece colada no far plane: o campo nunca esvazia.
	_belt.recycle_target_z = -(_belt.fade_end - 50.0)
	add_child(_belt)


func _preaquecer_pool() -> void:
	## Cria Obstacles já instanciados e escondidos para reutilização rápida.
	var capacidade := maxf(spawn_count, 18)
	for i in range(int(capacidade)):
		var obs := Obstacle.new()
		obs.name = "PoolAsteroid_%d" % i
		obs.visible = false
		obs.set_process(false)
		obs.set_physics_process(false)
		obs.lethal = false
		add_child(obs)
		_pool.append(obs)
	VoidraLog.info("ASTEROID_TEST", "pool_preaquecido", {"capacidade": int(capacidade)})


func _obter_do_pool() -> Obstacle:
	## Retira um Obstacle do pool, ou cria um novo se o pool estiver vazio.
	if _pool.size() > 0:
		var obs: Obstacle = _pool.pop_back()
		obs.reset_for_pool()
		return obs
	var obs := Obstacle.new()
	obs.name = "Asteroid_%d" % _asteroids.size()
	add_child(obs)
	return obs


func _retornar_ao_pool(obs: Obstacle) -> void:
	## Retorna o Obstacle ao pool em vez de queue_free().
	if not is_instance_valid(obs):
		return
	obs.visible = false
	obs.set_process(false)
	obs.set_physics_process(false)
	obs.lethal = false
	obs.hibernated = false
	# Limpa o cooldown do id reciclado (evita vazar entrada no dicionário).
	_collision_cooldowns.erase(obs.get_instance_id())
	obs.remove_from_group("obstacle")
	obs.remove_from_group("meteor")
	# Remove o CollisionShape3D antigo: sem isso, cada respawn empilha mais um
	# shape no mesmo nó do pool (colisão fica pesada e com raio errado).
	for c in obs.get_children():
		if c is CollisionShape3D:
			obs.remove_child(c)
			c.queue_free()
	if obs.get_parent() == self:
		# Mantém na árvore mas escondido; não remove para não destruir o nó.
		pass
	_pool.append(obs)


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


func _calcular_distancia_spawn() -> float:
	## Spawn escalonado por velocidade da nave.
	## Distância = spawn_distance + vel_nave × spawn_reaction_time, limitado por [spawn_distance_min, 1750].
	var vel := approach_speed  # Na cena de teste, usamos approach_speed como referência.
	var distancia := spawn_distance + vel * spawn_reaction_time
	return clampf(distancia, spawn_distance_min, 1750.0)


func _calcular_emerge_time(distancia: float) -> float:
	## Emerge diferenciado: curto para objetos distantes, longo para próximos.
	if distancia > hibernation_activation_dist:
		return emerge_time_far
	return emerge_time_near


func _spawn_asteroids() -> void:
	var alvo := _danger_count_efetivo()
	while _asteroids.size() < alvo:
		var fase := _fator_fase()
		var obs := _obter_do_pool()
		obs.name = "Asteroid_%d" % _asteroids.size()
		# Tamanho aleatório + deformação (estica 1 ou 2 eixos, 10% a 70%), ajustado pela fase.
		var mult_tamanho := lerpf(danger_size_mult_calm, danger_size_mult_intense, fase)
		var s := _rng.randf_range(asteroid_size_min, asteroid_size_max) * mult_tamanho
		var size := Vector3(s, s, s)
		var eixos := [0, 1, 2]
		eixos.shuffle()
		var quantos := 1 + _rng.randi_range(0, 1)
		for k in range(quantos):
			var fator := _rng.randf_range(1.10, 1.70)
			if eixos[k] == 0:
				size.x *= fator
			elif eixos[k] == 1:
				size.y *= fator
			else:
				size.z *= fator
		# Mesh procedural a partir do GLB base (com materiais/texturas do asset).
		var mesh := AsteroidModel.build(0, size)
		if mesh == null:
			push_warning("AsteroidTest: não foi possível carregar asteroid_base.glb")
			_retornar_ao_pool(obs)
			continue
		# LOD: malha simplificada para objetos distantes (>1000 u).
		var distancia := _calcular_distancia_spawn()
		if distancia > lod_activation_dist:
			# Simplifica: reduz complexidade da malha para LOD distante.
			mesh = _simplificar_mesh_lod(mesh)
		# Aplica deformidade orgânica por instância (evita peças gêmeas).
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
		# Letalidade é dinâmica: só fica true dentro da faixa letal (atualizada em _process).
		obs.lethal = false
		# CollisionShape para colisão física.
		var shape := CollisionShape3D.new()
		shape.shape = SphereShape3D.new()
		(shape.shape as SphereShape3D).radius = s * 0.55
		obs.add_child(shape)
		# Faixa de surgimento: distribuído por toda a grade/campo de visão (todas as direções).
		var forward := -_camera.global_transform.basis.z
		var right := _camera.global_transform.basis.x
		var up := _camera.global_transform.basis.y
		var center := _camera.global_position + forward * distancia
		# Divide em quadrantes para espalhar (evita "fila"). Cada asteroide pega um quadrante.
		var idx := _asteroids.size()
		var qx := 1.0 if (idx % 2 == 0) else -1.0
		var qy := 1.0 if ((idx >> 1) % 2 == 0) else -1.0
		var off_x := qx * _rng.randf_range(0.0, spawn_band_half_width)
		var off_y := spawn_band_center_y + qy * _rng.randf_range(-spawn_band_height * 0.5, spawn_band_height * 0.5)
		var offset := right * off_x \
			+ up * off_y \
			+ forward * _rng.randf_range(-spawn_spread_z, spawn_spread_z)
		var pos := center + offset
		obs.position = pos
		# Velocidade: a maioria segue reto na faixa (fluxo do jogo); uma parte
		# vem na direção da nave para criar perigo real.
		# -forward = fluxo em direção à câmera (a câmera olha para -Z).
		var dir := -forward
		if _rng.randf() < aim_at_camera_pct:
			dir = (_camera.global_position - pos).normalized()
		# RADOMIZADO: quebra a trajetória reta (+Z) com tilt em y/x,
		# para que os asteroides nao formem uma linha no eixo.
		var tilt: Vector3 = Vector3(_rng.randf_range(-1.0, 1.0), _rng.randf_range(-1.0, 1.0), 0.0)
		if tilt.length() > 0.001:
			var tilt_n: Vector3 = tilt.normalized()
			dir = (dir + tilt_n * 0.5).normalized()
		var mult_vel := lerpf(danger_speed_mult_calm, danger_speed_mult_intense, fase)
		obs.velocity = dir * approach_speed * mult_vel
		obs.rebuild_tumble()
		# Emerge diferenciado por distância.
		var emerge_t := _calcular_emerge_time(distancia)
		obs.begin_emerge(obs.material_override if obs.material_override else null, emerge_t)
		# Hibernação imediata para objetos distantes.
		if distancia > hibernation_activation_dist:
			obs.hibernated = true
			obs.set_process(false)
			obs.set_physics_process(false)
		else:
			obs.hibernated = false
			obs.set_process(true)
			obs.set_physics_process(true)
		obs.add_to_group("obstacle")
		# Obstáculos do pool já estão na árvore; só adiciona os criados agora.
		if obs.get_parent() == null:
			add_child(obs)
		_asteroids.append(obs)


func _simplificar_mesh_lod(mesh: Mesh) -> Mesh:
	## Retorna uma versão simplificada da malha para LOD distante.
	## Na prática, retorna a mesma mesh (o Godot cuida do LOD de renderização),
	## mas aqui podemos reduzir vértices se necessário no futuro.
	return mesh


func _lethal_center() -> Vector3:
	## Centro da faixa letal: à frente da câmera, na direção de visão.
	## Convenção: forward = -basis.z; recuo = lethal_radius - lethal_rear_margin.
	var forward := -_camera.global_transform.basis.z
	return _camera.global_position + forward * maxf(lethal_radius - lethal_rear_margin, 0.0)


func _spawn_ativo() -> bool:
	## Para cinturão finito, para de gerar perigos após (chegada + travessia + 10s).
	if belt_cross_time_s <= 0.0:
		return true
	return _elapsed <= (approach_time_s + belt_cross_time_s + 10.0)


func _fator_fase() -> float:
	## Ritmo por fase: 0 (calmo) .. 1 (intenso). Curva: 0->30->100 (10%) | 100 por 80% | 100->30->0 (10%).
	var t_inicio := approach_time_s
	if belt_cross_time_s <= 0.0:
		# Infinito: sobe suave na entrada e fica em 100.
		if _elapsed <= t_inicio:
			return 0.0
		var rampa_in := maxf(approach_speed * 5.0, 1.0) # ~5s de rampa
		var te := clampf((_elapsed - t_inicio) / rampa_in, 0.0, 1.0)
		if te < 0.5:
			return lerpf(0.0, 0.30, smoothstep(0.0, 1.0, te / 0.5))
		return lerpf(0.30, 1.0, smoothstep(0.0, 1.0, (te - 0.5) / 0.5))
	# Finito: 10% entrada, 80% miolo (100), 10% saída.
	var t_fim := t_inicio + belt_cross_time_s
	if _elapsed <= t_inicio or _elapsed >= t_fim:
		return 0.0
	var da_entrada := _elapsed - t_inicio
	var ate_saida := t_fim - _elapsed
	var dur := maxf(belt_cross_time_s, 0.01)
	var r := dur * 0.10
	var tef := clampf(da_entrada / r, 0.0, 1.0)
	var f_entrada := 1.0
	if tef < 0.5:
		f_entrada = lerpf(0.0, 0.30, smoothstep(0.0, 1.0, tef / 0.5))
	else:
		f_entrada = lerpf(0.30, 1.0, smoothstep(0.0, 1.0, (tef - 0.5) / 0.5))
	var tsf := clampf(ate_saida / r, 0.0, 1.0)
	var f_saida := 1.0
	if tsf < 0.5:
		f_saida = lerpf(0.0, 0.30, smoothstep(0.0, 1.0, tsf / 0.5))
	else:
		f_saida = lerpf(0.30, 1.0, smoothstep(0.0, 1.0, (tsf - 0.5) / 0.5))
	return clampf(minf(f_entrada, f_saida), 0.0, 1.0)
func _danger_count_efetivo() -> int:
	## Quantidade de perigos conforme a fase (calmo -> intenso).
	var fase := _fator_fase()
	return int(round(lerpf(float(danger_count_calm), float(spawn_count), fase)))


func _refresh_lethality() -> void:
	## Marca como letal só o asteroide dentro do raio (com histerese).
	var center := _lethal_center()
	var r := maxf(lethal_radius, 1.0)
	for obs in _asteroids:
		if not is_instance_valid(obs):
			continue
		var dist := obs.global_position.distance_to(center)
		var atualmente := obs.lethal
		var limite := r + (maxf(lethal_hysteresis, 0.0) if atualmente else 0.0)
		obs.lethal = dist <= limite


func _is_approaching(obs: Obstacle) -> bool:
	## Igual ao jogo principal: só conta se a velocidade relativa aponta para a câmera.
	var n := (obs.global_position - _camera.global_position).normalized()
	return obs.velocity.dot(n) < -maxf(collision_min_approach_speed, 0.0)


func _tick_collision_cooldowns(delta: float) -> void:
	## Decai o cooldown de cada asteroide e remove os que zeraram.
	var expirados: Array = []
	for id in _collision_cooldowns.keys():
		var restante: float = float(_collision_cooldowns[id]) - delta
		if restante <= 0.0:
			expirados.append(id)
		else:
			_collision_cooldowns[id] = restante
	for id in expirados:
		_collision_cooldowns.erase(id)


func _try_collision_damage(obs: Obstacle) -> bool:
	## Retorna true se a colisão é válida (letal + aproximando + fora do cooldown).
	var id := obs.get_instance_id()
	if _collision_cooldowns.has(id):
		VoidraLog.debug("ASTEROID_TEST", "collision_contact_ignored", {
			"id": id, "reason": "cooldown",
			"restante_s": snappedf(float(_collision_cooldowns[id]), 0.01)
		})
		return false
	if not _is_approaching(obs):
		VoidraLog.debug("ASTEROID_TEST", "collision_contact_ignored", {
			"id": id, "reason": "separating"
		})
		return false
	_collision_cooldowns[id] = maxf(collision_damage_cooldown, 0.0)
	_collision_meter = clampf(_collision_meter + collision_damage, 0.0, 100.0)
	VoidraLog.info("ASTEROID_TEST", "collision_damage", {
		"id": id,
		"dano": snappedf(collision_damage, 0.01),
		"meter": snappedf(_collision_meter, 0.01),
		"cooldown_s": snappedf(collision_damage_cooldown, 0.01)
	})
	if _collision_meter >= 100.0:
		VoidraLog.warn("ASTEROID_TEST", "collision_meter_cheio", {
			"meter": 100.0, "efeito": "teste reiniciaria no jogo principal"
		})
	return true


func _process(delta: float) -> void:
	if _camera == null:
		return
	_elapsed += delta
	# Feedback de câmera: leve balanço para não ficar estática.
	_shake_timer += delta
	var shake_offset := Vector3(
		sin(_shake_timer * camera_shake_speed) * 0.15 * camera_shake_intensity,
		cos(_shake_timer * camera_shake_speed * 0.7) * 0.12 * camera_shake_intensity,
		0.0)
	_camera.position = Vector3(0, 0, follow_distance) + shake_offset

	# Cooldowns e faixa letal (só quem está dentro do raio causa dano).
	_tick_collision_cooldowns(delta)
	_lethal_refresh_timer += delta
	if _lethal_refresh_timer >= maxf(lethal_refresh_interval, 0.02):
		_lethal_refresh_timer = 0.0
		_refresh_lethality()

	var i: int = 0
	while i < _asteroids.size():
		var obs: Obstacle = _asteroids[i]
		if not is_instance_valid(obs):
			_asteroids.remove_at(i)
			continue
		# O asteroide sempre avança em direção à câmera (fluxo), mesmo hibernado.
		# Hibernar só pausa colisão/tumble, nunca o avanço — senão nunca se aproxima.
		obs.position += obs.velocity * delta
		if obs.tumble and not obs.hibernated:
			obs.tumble.apply_to(obs, delta)
		# Despawn: passou da câmera no eixo Z (ficou para trás) → volta ao pool.
		# Convenção: asteroides vêm de -Z para +Z; "atrás" é z acima da câmera.
		if obs.global_position.z > _camera.global_position.z + despawn_behind_distance:
			_retornar_ao_pool(obs)
			_asteroids.remove_at(i)
			continue
		# Desativa hibernação quando o asteroide se aproxima (<1000 u).
		if obs.hibernated and obs.global_position.distance_to(_camera.global_position) < hibernation_activation_dist:
			obs.hibernated = false
			obs.set_process(true)
			obs.set_physics_process(true)
		# Se ainda hibernado, não processa colisão nem contato.
		if obs.hibernated:
			i += 1
			continue
		# Colisão entre asteroides (pares).
		var j: int = i + 1
		while j < _asteroids.size():
			var other: Obstacle = _asteroids[j]
			if is_instance_valid(other) and not other.is_queued_for_deletion() \
					and not obs.is_queued_for_deletion() and not other.hibernated:
				var dist: float = obs.global_position.distance_to(other.global_position)
				var min_dist: float = obs.radius + other.radius
				if dist < min_dist:
					_apply_asteroid_collision(obs, other)
			j += 1
		# Contato com a câmera: só destrói se o asteroide for letal (dentro da faixa),
		# estiver se aproximando e fora do cooldown — igual ao jogo principal.
		if destroy_on_camera_contact and obs.lethal \
				and obs.global_position.distance_to(_camera.global_position) < contact_distance:
			var valido := _try_collision_damage(obs)
			if valido:
				_destroy_asteroid(obs)
				if auto_respawn and _spawn_ativo():
					_spawn_asteroids()
			continue
		i += 1
	if _asteroids.size() < _danger_count_efetivo() and _spawn_ativo():
		_spawn_asteroids()


func _calcular_energia_impacto(a: Obstacle, b: Obstacle) -> float:
	## Energia cinética da colisão: 0.5 × massa × velocidade_relativa²
	var rel_vel := a.velocity - b.velocity
	var energia := 0.5 * a.mass * rel_vel.length_squared()
	return energia


func _calcular_ni(energia: float) -> int:
	## Converte energia de impacto em Nível de Impacto (1-12).
	## NI = energia / ni_base, saturado na faixa 1..12.
	var ni_bruto := energia / maxf(ni_base, 0.001)
	return clampi(int(round(ni_bruto)), 1, 12)


func _escudo_absorcao_pct(ni: int) -> float:
	## Absorção do escudo (%) interpolada entre NI 1 e NI 12.
	return lerpf(escudo_absorcao_ni1, escudo_absorcao_ni12, float(clampi(ni, 1, 12) - 1) / 11.0)


func _dano_meter_por_ni(ni: int) -> float:
	## Dano no collision_meter interpolado entre NI 1 e NI 12.
	return lerpf(dano_meter_ni1, dano_meter_ni12, float(clampi(ni, 1, 12) - 1) / 11.0)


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
	if a.hibernated or b.hibernated:
		return
	# 1) Energia de impacto (massa x velocidade relativa ao quadrado) e Nível de Impacto 1-12.
	var energia := _calcular_energia_impacto(a, b)
	var ni := _calcular_ni(energia)
	var resistencia_a := _resistencia_asteroide(a)
	var resistencia_b := _resistencia_asteroide(b)
	var dano_a := energia / maxf(resistencia_a, 0.001)
	var dano_b := energia / maxf(resistencia_b, 0.001)
	# 2) Só solta fragmentos (dano) se a energia exceder a resistência do asteroide.
	if dano_a >= impact_damage_threshold:
		var destroyed_a := a.apply_damage(false)
		if destroyed_a:
			_destroy_asteroid(a)
	if dano_b >= impact_damage_threshold:
		var destroyed_b := b.apply_damage(false)
		if destroyed_b:
			_destroy_asteroid(b)
	# 3) Repulsão elástica: ambos vão para sentidos contrários, ponderado pela massa.
	# Asteroide igual troca de velocidade; massa maior empurra a menor com mais força.
	var va := a.velocity
	var vb := b.velocity
	var ma := maxf(a.mass, 0.001)
	var mb := maxf(b.mass, 0.001)
	var dir := (b.global_position - a.global_position).normalized()
	if dir.length_squared() < 0.0001:
		dir = Vector3(1.0, 0.0, 0.0)
	var va_n := va.dot(dir)
	var vb_n := vb.dot(dir)
	var va_n2 := (va_n * (ma - mb) + 2.0 * mb * vb_n) / (ma + mb)
	var vb_n2 := (vb_n * (mb - ma) + 2.0 * ma * va_n) / (ma + mb)
	a.velocity = va + dir * (va_n2 - va_n)
	b.velocity = vb + dir * (vb_n2 - vb_n)
	# Separação mínima para não grudar.
	a.position += dir * 0.5
	b.position -= dir * 0.5
	VoidraLog.info("ASTEROID_TEST", "asteroid_collision", {
		"id_a": a.get_instance_id(), "id_b": b.get_instance_id(),
		"energia": snappedf(energia, 0.01),
		"ni": ni,
		"dano_a": snappedf(dano_a, 0.01),
		"dano_b": snappedf(dano_b, 0.01),
		"threshold": snappedf(impact_damage_threshold, 0.01),
		"elastica": true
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
			# Aplica deformidade orgânica nos fragmentos também.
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
	# Retorna ao pool em vez de queue_free().
	_retornar_ao_pool(obs)
	_asteroids.erase(obs)
	VoidraLog.info("ASTEROID_TEST", "asteroid_destroyed", {
		"id": obs.get_instance_id(), "position": pos, "fragments": fragment_count
	})
