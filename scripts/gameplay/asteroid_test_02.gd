extends Node3D
class_name AsteroidTest02

## Cena de teste isolada — Cinturão com grade de nascimento + sólido lenticular toroidal.
##
## Os asteroides nascem dentro de um volume invisível em forma de toroide biconvexo
## (anel espesso no centro, fino nas pontas), estendido no eixo Y.
## A frente do sólido surge primeiro (perto da câmera) e forma uma vesica piscis
## em certo momento/distância.

@export_group("Grade de Nascimento")
## Quantidade de células em X.
@export_range(1, 50, 1) var celulas_x: int = 11
## Quantidade de células em Y.
@export_range(1, 50, 1) var celulas_y: int = 11
## Quantidade de células em Z.
@export_range(1, 200, 1) var celulas_z: int = 83
## Porcentagem de células ativas dentro do volume (0..100).
@export_range(0, 100, 5) var densidade_celulas_pct: int = 85

@export_group("Volume Lenticular Toroidal")
## Ativa o volume toroidal (se false, usa caixa simples).
@export var volume_ativado: bool = true
## Raio maior do toroide (distância centro-anelo).
@export_range(200.0, 4000.0, 50.0, "suffix:u") var toro_raio_maior: float = 1900.0
## Raio menor do toroide (espessura do tubo).
@export_range(100.0, 2000.0, 10.0, "suffix:u") var toro_raio_menor: float = 1000.0
## Achatamento em Y (1 = circular, >1 = mais alto).
@export_range(1.0, 5.0, 0.1) var toro_achatamento_y: float = 2.5
## Fator de espessura biconvexa no centro Z (0.3..1).
@export_range(0.3, 1.0, 0.05) var toro_biconvexo: float = 0.7

@export_group("Vesica Piscis (Frente)")
## Distância da câmera onde a frente começa a aparecer.
@export_range(0.0, 5000.0, 50.0, "suffix:u") var vesica_distancia_inicio: float = 3000.0
## Distância onde a vesica piscis está mais aberta.
@export_range(0.0, 5000.0, 50.0, "suffix:u") var vesica_distancia_pico: float = 1500.0
## Largura máxima da amêndoa (interseção).
@export_range(100.0, 2000.0, 10.0, "suffix:u") var vesica_largura_maxima: float = 800.0
## Altura máxima da amêndoa.
@export_range(100.0, 2000.0, 10.0, "suffix:u") var vesica_altura_maxima: float = 600.0

@export_group("Câmera e Cinturão")
@export_range(5.0, 180.0, 1.0, "suffix:s") var approach_time_s: float = 10.0
@export_range(0.0, 300.0, 1.0, "suffix:s (0=infinito)") var belt_cross_time_s: float = 60.0
@export_range(500.0, 8000.0, 10.0, "suffix:u") var belt_half_width: float = 1037.0
@export_range(2.0, 900.0, 2.0, "suffix:u") var belt_half_height_far: float = 30.0
@export_range(40.0, 4000.0, 10.0, "suffix:u") var belt_half_height_near: float = 1800.0
@export_range(-600.0, 600.0, 5.0, "suffix:u") var belt_center_y: float = 0.0
## Recicla antes de entrar na zona de frustum estreito (0 = só ao passar da câmera).
@export_range(0.0, 5000.0, 50.0, "suffix:u") var recycle_safe_distance: float = 3500.0
@export_range(1.0, 80.0, 1.0, "suffix:u") var belt_rock_size_min: float = 18.0
@export_range(1.0, 500.0, 5.0, "suffix:u") var belt_rock_size_max: float = 225.0
## Margem mínima entre asteroides de spawn (porcentagem do tamanho base s).
@export_range(0.0, 100.0, 5.0) var spawn_margin_pct: float = 30.0

var _camera: Camera3D = null
var _rng: RandomNumberGenerator = null
var _celulas_ativas: Array = []
var _proximo_id: int = 0

const ASTEROID_MODEL_PATH := "res://assets/models/Asteroid/asteroid_base.glb"
## Fator de aleatoriedade (1.0 = padrão; >1 = mais agressivo).
@export_range(0.5, 3.0, 0.1) var aleatoriedade: float = 1.5

func _ready() -> void:
	_camera = get_node_or_null("Camera3D")
	if _camera == null:
		push_error("AsteroidTest02: Camera3D não encontrada na cena.")
		return
	_rng = RandomNumberGenerator.new()
	_rng.randomize()  # CORRIGIDO: seed fixo repetia as mesmas posições toda run
	_gerar_grade()
	_criar_asteroides_iniciais()

func _gerar_grade() -> void:
	## Monta a grade de células e calcula máscara toroidal-biconvexa + vesica piscis.
	_celulas_ativas.clear()
	var z_near: float = -(belt_half_height_near * 0.1)  # boca perto
	var z_far: float = -4750.0  # CORRIGIDO: era -33250, fora do alcance visível
	var profundidade: float = abs(z_far - z_near)
	var passo_x: float = (belt_half_width * 2.0) / float(celulas_x)
	var passo_y: float = (belt_half_height_near * 2.0) / float(celulas_y)
	var passo_z: float = profundidade / float(celulas_z)

	var centro_z: float = (z_near + z_far) * 0.5

	for ix in range(celulas_x):
		var x: float = -belt_half_width + (float(ix) + 0.5) * passo_x
		for iy in range(celulas_y):
			var y: float = -belt_half_height_near + (float(iy) + 0.5) * passo_y
			for iz in range(celulas_z):
				var z: float = z_far + (float(iz) + 0.5) * passo_z
				var dentro: bool = _esta_dentro_volume(x, y, z, centro_z, profundidade)
				if dentro and _rng.randf() * 100.0 < float(densidade_celulas_pct):
					_celulas_ativas.append({"x": x, "y": y, "z": z, "dentro": true})

func _esta_dentro_volume(x: float, y: float, z: float, centro_z: float, profundidade: float) -> bool:
	## Máscara toroidal-biconvexa + vesica piscis.
	if not volume_ativado:
		return abs(x) <= belt_half_width and abs(y - belt_center_y) <= belt_half_height_near

	var dz: float = z - centro_z
	var dist_centro_anel: float = sqrt(x * x + dz * dz)
	var fator_z: float = 1.0 - abs(dz) / maxf(profundidade * 0.5, 0.001)
	var espessura: float = toro_raio_menor * (toro_biconvexo + (1.0 - toro_biconvexo) * fator_z)

	# Dentro do toroide?
	var dentro_toroide: bool = (dist_centro_anel - toro_raio_maior) * (dist_centro_anel - toro_raio_maior) + (y * y / (toro_achatamento_y * toro_achatamento_y)) <= espessura * espessura

	if dentro_toroide:
		return true

	# Vesica piscis (frente se aproximando da câmera).
	var cam_z: float = 0.0
	if _camera:
		cam_z = _camera.global_position.z
	var dist_camera: float = abs(cam_z - z)
	if dist_camera > vesica_distancia_inicio:
		return false
	var fator_vesica: float = smoothstep(vesica_distancia_inicio, vesica_distancia_pico, dist_camera)
	if fator_vesica <= 0.0:
		return false
	var largura_vesica: float = vesica_largura_maxima * fator_vesica
	var altura_vesica: float = vesica_altura_maxima * fator_vesica
	var dentro_vesica: bool = (x * x) / (largura_vesica * largura_vesica) + ((y - belt_center_y) * (y - belt_center_y)) / (altura_vesica * altura_vesica) <= 1.0
	return dentro_vesica


func _criar_asteroides_iniciais() -> void:
	## Spawna um asteroide por célula ativa (apenas para teste visual).
	var posicoes: Array = []
	for cel in _celulas_ativas:
		# Tamanho base + deformação aleatória (1 ou 2 eixos esticados 1.10-1.70).
		var s: float = belt_rock_size_min + (belt_rock_size_max - belt_rock_size_min) * pow(_rng.randf(), 0.6)
		var size: Vector3 = Vector3(s, s, s)
		var eixos := [0, 1, 2]
		eixos.shuffle()
		var quantos: int = 1 + _rng.randi_range(0, 1)
		for k in range(quantos):
			var fator: float = _rng.randf_range(1.10 * aleatoriedade, 1.70 * aleatoriedade)
			if eixos[k] == 0:
				size.x *= fator
			elif eixos[k] == 1:
				size.y *= fator
			else:
				size.z *= fator
		var mesh: Mesh = AsteroidModel.build(0, size)
		if mesh == null:
			push_error("AsteroidTest02: não foi possível carregar asteroid_base.glb")
			continue
		var obs: Obstacle = Obstacle.new()
		obs.name = "Asteroid_%d" % _get_unique_id()
		var pos: Vector3 = Vector3(cel.x, cel.y, cel.z)
		var tentativas: int = 0
		while tentativas < 200:
			var jx: float = _rng.randf_range(-0.3 * aleatoriedade, 0.3 * aleatoriedade) * (belt_half_width * 2.0 / float(celulas_x))
			var jy: float = _rng.randf_range(-0.3 * aleatoriedade, 0.3 * aleatoriedade) * (belt_half_height_near * 2.0 / float(celulas_y))
			var jz: float = _rng.randf_range(-200.0 * aleatoriedade, 200.0 * aleatoriedade)
			var cand: Vector3 = Vector3(cel.x + jx, cel.y + jy, cel.z + jz)
			var ok: bool = true
			for p in posicoes:
				var margem_par: float = spawn_margin_pct * 0.01 * maxf(s, p.s)
				if (cand - (p.pos as Vector3)).length() < margem_par:
					ok = false
					break
			pos = cand
			if ok:
				break
			tentativas += 1
		add_child(obs)
		# CORRIGIDO: usa cel.z (profundidade real da célula), não um plano fixo.
		obs.global_position = pos
		posicoes.append({"pos": pos, "s": s})
		obs.mesh = mesh
		obs.scale = Vector3.ONE
		# Velocidade com deriva y/x (trajetória não reta).
		var vx: float = _rng.randf_range(-5.0 * aleatoriedade, 5.0 * aleatoriedade)
		var vy: float = _rng.randf_range(-5.0 * aleatoriedade, 5.0 * aleatoriedade)
		obs.velocity = Vector3(vx, vy, 79.17)
	print("ASTEROID_TEST02: criados %d asteroides" % _celulas_ativas.size())


func _get_unique_id() -> int:
	_proximo_id += 1
	return _proximo_id

func _process(delta: float) -> void:
	if _camera == null:
		return
	# Reciclagem simples: remove asteroides que passaram da câmera.
	# (o movimento vem da velocity definida em _criar_asteroides_iniciais)
	for child in get_children():
		var obs: Obstacle = child as Obstacle
		if obs == null:
			continue
		if obs.global_position.z > _camera.global_position.z + 50.0:
			obs.queue_free()
