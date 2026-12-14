extends Node3D
class_name AsteroidBeltLayer
## Cinturão de asteroides decorativo (fundo).
##
## Centenas de pedras desenhadas em UM único MultiMesh = 1 chamada de desenho.
## Não colide e não causa dano: é cenário.
##
## Formato: um FUNIL que começa como linha no horizonte e abre perto.
## - Largura de 2.074 u (1.037 para cada lado): 1,2× a grade, atravessa a tela.
## - Espessura de 2 × half_height_far (36 u) no horizonte: parece uma linha de
##   pedras. Perto da câmera abre até 2 × half_height_near e cobre a visão toda.
##   A altura é interpolada pela distância à câmera (ver _altura_em).
##
## Como funciona:
## - As pedras são distribuídas num volume que vai de z_far até perto da câmera.
##   Com a perspectiva, isso desenha a faixa do horizonte.
## - O nó inteiro avança em +Z (mesma velocidade do jogo); cada pedra que passa
##   da câmera volta para o fim do cinturão — paralaxe real, sem "sumir no nada".
## - Perto da câmera as pedras se dissolvem na cor do fundo (fade suave), então
##   elas nunca tapam a visão.
## - O giro (tumble) é feito no shader, sem custo de CPU.

const BELT_MATERIAL_PATH := "res://materials/belt_asteroid_material.tres"
const BELT_SHADER_PATH := "res://shaders/belt_asteroid.gdshader"
const BELT_TEXTURE_PATH := "res://assets/models/Asteroid/asteroid_base_moon_land_BaseColor.png"

## Grade do jogo: 96 faixas de 18 u em X (±864) e 96 faixas de 12 u em Y (±576).
const GRID_HALF_WIDTH := 864.0
const GRID_HALF_HEIGHT := 576.0

@export_group("Formato da Faixa")
## Largura da faixa, de cada lado (u) — 1,2× a grade (1037 = 864×1,2).
@export_range(500.0, 8000.0, 10.0, "suffix:u") var half_width: float = 1037.0
## Espessura no horizonte (longe), para cima e para baixo (u) — começa minúsculo.
@export_range(2.0, 900.0, 2.0, "suffix:u") var half_height_far: float = 30.0
## Espessura perto da nave (u) — cresce para tomar a grade (691 = 576×1,2).
@export_range(40.0, 2000.0, 10.0, "suffix:u") var half_height_near: float = 1000.0
## Altura do centro da faixa (0 = linha do horizonte).
@export_range(-600.0, 600.0, 5.0, "suffix:u") var center_y: float = 0.0
## Quanto a borda da faixa é irregular (0 = reta, 1 = bem recortada).
@export_range(0.0, 1.0, 0.05) var irregularity: float = 0.55
## Tamanho das "ondas" da borda irregular (maior = recortes mais largos).
@export_range(100.0, 2000.0, 50.0, "suffix:u") var irregularity_scale: float = 600.0

@export_group("Quantidade e Tamanho das Pedras")
## Quantas pedras decorativas o cinturão tem (custo: 1 draw call).
## Com z_far perto do far plane, ~2.200 já dão a mesma densidade visível que 15.000
## distribuídas até -15.250 (as que passavam do far plane nunca apareciam).
@export var instance_count: int = 2200
## Tamanho mínimo de uma pedra (u).
@export var rock_size_min: float = 12.0
## Tamanho máximo de uma pedra (u).
@export var rock_size_max: float = 40.0
## >1 = mais pedras pequenas que grandes (2 = maioria pequena).
@export_range(1.0, 4.0, 0.1) var small_rock_bias: float = 2.0
## Quanto os asteroides maiores se concentram no centro da faixa (0 = espalhados).
@export_range(0.0, 1.0, 0.05) var big_center_bias: float = 0.0
## Densidade: >1 concentra mais pedras perto da nave (longe fica ralo, perto fica cheio).
@export_range(0.2, 4.0, 0.1) var density_near_bias: float = 1.8

@export_group("Profundidade")
## Profundidade mais próxima da câmera no início (local, negativo).
## Para "já aparecer" no início, use um valor próximo (ex.: -800). Para "surgir do horizonte", use distante (ex.: -4750).
@export var z_near: float = -800.0
## Profundidade mais distante do cinturão (local, negativo).
## Mantenha dentro do far plane da câmera (1800): além dele a pedra existe,
## é processada e é descartada sem desenhar nada.
@export var z_far: float = -1740.0
## Se true, cinturão contínuo/infinito (sem curva de camadas nas pontas).
@export var depth_mode_infinite: bool = false

@export_group("Movimento")
## Velocidade visual do cinturão como múltiplo da velocidade da nave.
## O scroll real = flight_speed da nave × este fator (única fonte de verdade).
@export_range(0.0, 3.0, 0.05) var scroll_speed_factor: float = 1.0
## Velocidade fixa de fallback (u/s) se a nave não for encontrada.
@export_range(0.0, 2000.0, 10.0, "suffix:u") var scroll_speed_fallback: float = 175.0
## Margem atrás da câmera (u) para reciclar a pedra (quando há câmera ativa).
## Também usado como limiar absoluto se a câmera não for encontrada.
@export var recycle_z: float = 65.0
## (Legado) Distância à frente da câmera para reciclagem antecipada.
## Mantido em 0 para que as pedras cheguem até a nave; valores > 0 reciclam antes.
@export_range(0.0, 5000.0, 10.0, "suffix:u") var recycle_safe_distance: float = 0.0
## Profundidade (z do mundo) onde a pedra reciclada reaparece — logo à frente do
## far plane, para o campo nunca esvaziar depois que a nave entra no cinturão.
@export var recycle_target_z: float = -1740.0
## Semente do formato: mesmo valor = mesmo cinturão toda vez.
@export var belt_seed: int = 20261210
## Deriva vertical das pedras (amplitude da oscilação no shader, u).
## Algumas sobem, outras descem. Custo de CPU zero (feito no GPU).
@export_range(0.0, 120.0, 0.5, "suffix:u") var drift_y_max: float = 60.0
## Deriva lateral das pedras (amplitude da oscilação no shader, u).
@export_range(0.0, 120.0, 0.5, "suffix:u") var drift_x_max: float = 32.0

@export_group("Perigos (colisão)")
## Quantidade de asteroides perigosos ativos (dentro da área da nave).
@export_range(0, 60, 1) var hazard_count: int = 16
## Se true, cria asteroides perigosos com colisão.
@export var hazard_enabled: bool = true
## Metade da largura da área onde perigos aparecem (alcançável pela nave).
@export_range(100.0, 4000.0, 10.0, "suffix:u") var hazard_half_width: float = 648.0
## Metade da altura da área onde perigos aparecem.
@export_range(100.0, 4000.0, 10.0, "suffix:u") var hazard_half_height: float = 432.0
## Tamanho mínimo do asteroide perigoso.
@export var hazard_size_min: float = 24.0
## Tamanho máximo do asteroide perigoso.
@export var hazard_size_max: float = 48.0
## Deriva lateral máxima dos perigos (u/s) — movimento próprio além da nave.
@export_range(0.0, 30.0, 0.5, "suffix:u/s") var hazard_drift_x_max: float = 3.0
## Deriva vertical máxima dos perigos (u/s) — movimento próprio além da nave.
@export_range(0.0, 30.0, 0.5, "suffix:u/s") var hazard_drift_y_max: float = 3.0
## Distância mínima entre perigos para evitar sobreposição (u).
@export_range(0.0, 500.0, 5.0, "suffix:u") var hazard_min_separation: float = 60.0

@export_group("Visual")
## Distância máxima desenhada (esconde a borda do cinturão).
@export var fade_end: float = 1790.0
## Distância a partir da qual as pedras começam a desaparecer ao se aproximar.
@export var fade_near: float = 40.0
## Largura da faixa de desaparecimento perto da câmera (fade suave).
@export var fade_band: float = 100.0
## Faixa de surgimento no horizonte (u): quanto maior, mais suave a entrada.
@export_range(0.0, 3000.0, 10.0, "suffix:u") var fade_far_band: float = 500.0
## Distância para ficar "completo": longe = pontos, perto = asteroide com material.
@export_range(100.0, 4000.0, 10.0, "suffix:u") var detail_distance: float = 2200.0
## Cor para a qual as pedras se dissolvem ao se aproximar (use a cor do fundo/fog).
@export var fade_color: Color = Color(0.02, 0.02, 0.04, 1.0)
## Se true, as pedras giram lentamente (feito no shader).
@export var enable_tumble: bool = true
## Força do giro das pedras (shader) — 0 = pedras paradas.
@export_range(0.0, 4.0, 0.05) var tumble_strength: float = 0.6
## Brilho de borda das pedras (0 = sem contorno iluminado).
@export_range(0.0, 2.0, 0.01) var rim_strength: float = 0.45
## Emissão das pedras (0 = sem brilho próprio, só luz do sol).
@export_range(0.0, 2.0, 0.01) var emission_strength: float = 0.08
## Rugosidade do material (0 = espelhado, 1 = fosco como pedra).
@export_range(0.0, 1.0, 0.01) var roughness: float = 0.9
## Quanto maior, mais forte a curvatura visual do cinturão nas laterais.
@export var curve_x: float = 0.0

var _mm: MultiMeshInstance3D = null
var _multimesh: MultiMesh = null
var _rng: RandomNumberGenerator = null
var _local_x: PackedFloat32Array = PackedFloat32Array()
var _local_y: PackedFloat32Array = PackedFloat32Array()
var _local_z: PackedFloat32Array = PackedFloat32Array()
var _scale: PackedVector3Array = PackedVector3Array()
var _scroll: float = 0.0
var _rebase_dist: float = 5000.0
var _direcao_configurada: bool = false
var _frames_dir: int = 0
var _hazards: Array = []
var _hazard_rng: RandomNumberGenerator = null
var _hazards_prontos: bool = false
var _controller: Node3D = null
var _hazard_min_sep_sq: float = 0.0
## Malhas dos perigos em cache por tamanho inteiro: reciclar não aloca Mesh nova.
static var _hazard_mesh_cache: Dictionary = {}


func _ready() -> void:
	_rng = RandomNumberGenerator.new()
	_rng.seed = belt_seed
	_hazard_min_sep_sq = hazard_min_separation * hazard_min_separation
	# Direção é resolvida após alguns frames (a câmera pode mudar orientação no start).
	# O cinturão é construído só depois que a direção foi configurada.
	# Referência ao controller para ler a velocidade da nave (fonte de verdade).
	var root := get_parent()
	if root:
		_controller = root.get_node_or_null("Track/Follower")


func _configurar_direcao_pela_camera() -> bool:
	## Alinha o cinturão ao lado para o qual a câmera olha.
	## Se a câmera olha para +Z mas os valores estão no lado -Z (ou vice-versa),
	## inverte z_near/z_far/recycle_target_z e o sinal da velocidade.
	var cam := get_viewport().get_camera_3d()
	if cam == null:
		return false
	var forward_z: float = -cam.global_transform.basis.z.z
	# margem pequena para evitar flip quando quase ortogonal
	if absf(forward_z) < 0.2:
		return false
	var mudou := false
	if forward_z > 0.0 and z_near < 0.0:
		z_near = -z_near
		z_far = -z_far
		recycle_target_z = -recycle_target_z
		mudou = true
	elif forward_z < 0.0 and z_near > 0.0:
		z_near = -z_near
		z_far = -z_far
		recycle_target_z = -recycle_target_z
		mudou = true
	_direcao_configurada = true
	return mudou


func _dir_viagem() -> float:
	## Direção de viagem baseada na orientação da câmera (+Z ou -Z).
	var cam := get_viewport().get_camera_3d()
	if cam == null:
		return 1.0
	var forward_z: float = -cam.global_transform.basis.z.z
	return 1.0 if forward_z >= 0.0 else -1.0


func _obter_velocidade_nave() -> float:
	## Lê a velocidade atual da nave (fonte única de verdade).
	## Retorna o valor absoluto com sinal da direção de viagem.
	if _controller and _controller.has_method("flight_speed"):
		var v: float = float(_controller.call("flight_speed"))
		return v * _dir_viagem()
	# Fallback se o controller não for encontrado.
	return scroll_speed_fallback * _dir_viagem()


func _fator_profundidade(z_local: float) -> float:
	## 0 = longe (horizonte, linha fina/ralo) · 1 = perto da nave (toma a grade, denso).
	# Baseado na distância até a câmera (estável mesmo com profundidade infinita).
	var z_world := _scroll + z_local
	var depth := -z_world * _dir_viagem()
	var inicio := maxf(fade_near + fade_band, 50.0)
	var fim := maxf(fade_end - 100.0, inicio + 1.0)
	return clampf(1.0 - (depth - inicio) / (fim - inicio), 0.0, 1.0)


func _camada_fator(z_local: float) -> float:
	## Fator de densidade/espessura ao longo da profundidade do cinturão.
	## Infinito: rampa suave 0 -> 30 -> 100 e depois contínuo (sem fim).
	## Finito: 0 -> 30 -> 100 (10%) | 100 por 80% do tempo | 100 -> 30 -> 0 (10%).
	var dir := _dir_viagem()
	var vao := absf(z_near - z_far)
	if vao <= 0.001:
		return 1.0
	var da_frente := (z_near - z_local) * dir
	var do_fundo := (z_local - z_far) * dir

	if depth_mode_infinite:
		# Infinito: rampa de entrada proporcional pequena e depois contínuo.
		var rampa_in := vao * 0.10
		if rampa_in <= 0.0:
			return 1.0
		var te := clampf(da_frente / rampa_in, 0.0, 1.0)
		if te < 0.5:
			return lerpf(0.0, 0.30, smoothstep(0.0, 1.0, te / 0.5))
		return lerpf(0.30, 1.0, smoothstep(0.0, 1.0, (te - 0.5) / 0.5))

	# Finito: 10% entrada, 80% miolo (100), 10% saída.
	var rampa := vao * 0.10
	if rampa <= 0.0:
		return 1.0
	var tef := clampf(da_frente / rampa, 0.0, 1.0)
	var f_entrada := 1.0
	if tef < 0.5:
		f_entrada = lerpf(0.0, 0.30, smoothstep(0.0, 1.0, tef / 0.5))
	else:
		f_entrada = lerpf(0.30, 1.0, smoothstep(0.0, 1.0, (tef - 0.5) / 0.5))
	var tsf := clampf(do_fundo / rampa, 0.0, 1.0)
	var f_saida := 1.0
	if tsf < 0.5:
		f_saida = lerpf(0.0, 0.30, smoothstep(0.0, 1.0, tsf / 0.5))
	else:
		f_saida = lerpf(0.30, 1.0, smoothstep(0.0, 1.0, (tsf - 0.5) / 0.5))
	return minf(f_entrada, f_saida)
func _altura_em(z_local: float) -> float:
	## Altura medida pela distância à câmera (não pelo índice de camada).
	## Horizonte (depth ~ fade_end) = half_height_far: uma linha fina.
	## Perto da câmera = half_height_near: abre em funil e cerca a visão.
	var z_world := _scroll + z_local
	var depth := -z_world * _dir_viagem()
	var inicio := maxf(fade_near + fade_band, 50.0)
	var fim := maxf(fade_end - 100.0, inicio + 1.0)
	var t := clampf(1.0 - (depth - inicio) / (fim - inicio), 0.0, 1.0)
	return lerpf(half_height_far, half_height_near, smoothstep(0.0, 1.0, t))


func _espessura_em(x: float, z: float) -> float:
	## Espessura local da faixa: cresce perto + borda irregular.
	var base := _altura_em(z)
	if irregularity <= 0.0:
		return base
	var s := maxf(irregularity_scale, 1.0)
	var onda := sin(x * 1.7 / s + z * 0.9 / s) * 0.55
	onda += sin(x * 0.6 / s - z * 1.3 / s + 1.2) * 0.3
	onda += sin(x * 3.1 / s + z * 0.4 / s + 2.4) * 0.15
	# 1.0 = borda normal; varia entre (1-irregularity) e (1+irregularity*0.4).
	var fator: float = clampf(1.0 + onda * irregularity, 0.25, 1.5)
	return base * fator


func _sortear_z() -> float:
	## Z com viés: mais pedras perto da nave, menos no horizonte (linha rala ao longe).
	# Respeita as 5 camadas (30/60/100/60/30 de densidade).
	for _i in range(8):
		var u := pow(_rng.randf(), 1.0 / maxf(density_near_bias, 0.01))
		var z := lerpf(z_far, z_near, u)
		if _rng.randf() <= _camada_fator(z):
			return z
	var u := pow(_rng.randf(), 1.0 / maxf(density_near_bias, 0.01))
	return lerpf(z_far, z_near, u)


func _sortear_ponto(i: int, z_local: float) -> void:
	## Sorteia posição dentro da faixa irregular. Pedras maiores ficam mais perto do centro.
	_local_z[i] = z_local
	_local_x[i] = _rng.randf_range(-half_width, half_width)
	var h := _espessura_em(_local_x[i], z_local)
	# Distribuição uniforme: espalha por toda a altura (cima/baixo).
	# A deriva (subir/descer) é feita no shader; aqui só a posição inicial.
	_local_y[i] = center_y + _rng.randf_range(-h, h)


func _construir() -> void:
	## Monta o MultiMesh com todas as pedras e adiciona ao nó.
	if _mm != null and is_instance_valid(_mm):
		_mm.queue_free()
		_mm = null
	var unit := AsteroidModel.build(0, Vector3.ONE)
	if unit == null:
		push_warning("AsteroidBeltLayer: asteroid_base.glb não encontrado — cinturão desativado.")
		return
	var mat := _criar_material()
	var n := maxi(instance_count, 0)
	_multimesh = MultiMesh.new()
	_multimesh.transform_format = MultiMesh.TRANSFORM_3D
	_multimesh.use_custom_data = true
	_multimesh.mesh = unit
	_multimesh.instance_count = n
	_local_x.resize(n)
	_local_y.resize(n)
	_local_z.resize(n)
	_scale.resize(n)
	for i in range(n):
		_sortear_ponto(i, _sortear_z())
		_scale[i] = _sortear_escala(_local_x[i], _local_y[i], _local_z[i])
		_escrever(i)
		_multimesh.set_instance_custom_data(i, Color(
			_rng.randf(),
			_rng.randf_range(0.2, 1.6),
			_rng.randf_range(0.2, 1.6),
			_rng.randf_range(0.2, 1.6)))
	_mm = MultiMeshInstance3D.new()
	_mm.name = "BeltMultiMesh"
	_mm.multimesh = _multimesh
	_mm.material_override = mat
	_mm.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# O nó se move no eixo Z e as pedras reciclam: a caixa de visibilidade precisa cobrir tudo.
	var meia_altura := maxf(half_height_far, half_height_near) + absf(center_y) + 200.0
	var z_min := minf(z_near, z_far) - 1000.0
	var z_max := maxf(z_near, z_far) + 1000.0
	_mm.custom_aabb = AABB(
		Vector3(-half_width - 200.0, -meia_altura, z_min),
		Vector3((half_width + 200.0) * 2.0, meia_altura * 2.0, z_max - z_min))
	add_child(_mm)
	VoidraLog.info("ASTEROID_TEST", "cinturao_criado", {
		"pedras": n,
		"largura": half_width * 2.0,
		"altura_horizonte": half_height_far * 2.0,
		"altura_perto": half_height_near * 2.0,
		"distancia_fim": z_far
	})


func _criar_material() -> ShaderMaterial:
	## Usa o material do cinturão já existente; cria um a partir do shader se faltar.
	var base: Material = null
	if ResourceLoader.exists(BELT_MATERIAL_PATH):
		base = load(BELT_MATERIAL_PATH) as Material
	var mat: ShaderMaterial = null
	if base is ShaderMaterial:
		mat = (base as ShaderMaterial).duplicate() as ShaderMaterial
	else:
		var sh: Shader = load(BELT_SHADER_PATH) as Shader
		mat = ShaderMaterial.new()
		mat.shader = sh
	mat.set_shader_parameter("fade_end", fade_end)
	mat.set_shader_parameter("fade_near", fade_near)
	mat.set_shader_parameter("fade_band", fade_band)
	mat.set_shader_parameter("fade_far_band", fade_far_band)
	mat.set_shader_parameter("fade_color", fade_color)
	mat.set_shader_parameter("detail_distance", detail_distance)
	mat.set_shader_parameter("drift_x_amp", drift_x_max)
	mat.set_shader_parameter("drift_y_amp", drift_y_max)
	# Lente (vesica piscis) desativada por padrão: não ficou boa visualmente.
	mat.set_shader_parameter("lens_enabled", false)
	mat.set_shader_parameter("lens_center_y", center_y)
	mat.set_shader_parameter("lens_r_min", 90.0)
	mat.set_shader_parameter("lens_r_full", 1123.0)
	mat.set_shader_parameter("lens_d_ratio_far", 0.86)
	mat.set_shader_parameter("lens_d_ratio_near", 0.385)
	mat.set_shader_parameter("lens_soft", 60.0)
	mat.set_shader_parameter("enable_tumble", enable_tumble)
	mat.set_shader_parameter("tumble_strength", tumble_strength)
	mat.set_shader_parameter("rim_strength", rim_strength)
	mat.set_shader_parameter("emission_strength", emission_strength)
	mat.set_shader_parameter("roughness", roughness)
	mat.set_shader_parameter("belt_curve_x", curve_x)
	var tex: Texture2D = null
	if ResourceLoader.exists(BELT_TEXTURE_PATH):
		tex = load(BELT_TEXTURE_PATH) as Texture2D
	if tex:
		mat.set_shader_parameter("albedo_texture", tex)
		mat.set_shader_parameter("use_texture", true)
	return mat


func _sortear_escala(x: float, y: float, z_local: float) -> Vector3:
	## Tamanho aleatório: pedras maiores no centro, menores nas bordas (X e Y).
	var u := pow(_rng.randf(), small_rock_bias)
	var base := lerpf(rock_size_min, rock_size_max, u)
	var h := maxf(_espessura_em(x, z_local), 1.0)
	var dy: float = clampf(absf(y - center_y) / h, 0.0, 1.0)
	var dx: float = clampf(absf(x) / maxf(half_width, 1.0), 0.0, 1.0)
	# Distância ao centro em ambos os eixos (proporcional).
	var dist_centro: float = clampf(sqrt(dx * dx * 0.35 + dy * dy * 0.65), 0.0, 1.0)
	# Exceção aleatória rara: às vezes ignora a regra (pedra grande na borda ou pequena no centro).
	var excecao: float = _rng.randf()
	var fator_centro: float
	if excecao < 0.06:
		# Rara: tamanho quase livre (pode ficar grande na borda).
		fator_centro = lerpf(0.75, 1.0, _rng.randf())
	elif excecao < 0.12:
		# Rara: força pequeno mesmo perto do centro.
		fator_centro = lerpf(0.45, 0.7, _rng.randf())
	else:
		# Normal: centro grande, borda pequena.
		fator_centro = lerpf(1.0, 1.0 - dist_centro * 0.75, big_center_bias)
	var s: float = maxf(rock_size_min * 0.5, base * fator_centro)
	var sv := Vector3(s, s * _rng.randf_range(0.85, 1.15), s * _rng.randf_range(0.85, 1.15))
	# Deformação: estica sempre em 1 ou 2 eixos, de 10% a 50%.
	var eixos := [0, 1, 2]
	eixos.shuffle()
	var quantos := 1 + _rng.randi_range(0, 1)
	for k in range(quantos):
		var eixo: int = eixos[k]
		var fator := _rng.randf_range(1.10, 1.70)
		if eixo == 0:
			sv.x *= fator
		elif eixo == 1:
			sv.y *= fator
		else:
			sv.z *= fator
	return sv


func _escrever(i: int) -> void:
	## Grava a transformação da instância i (posição local + tamanho).
	_multimesh.set_instance_transform(i, Transform3D(
		Basis().scaled(_scale[i]),
		Vector3(_local_x[i], _local_y[i], _local_z[i])))


func _recycle(i: int) -> void:
	## Pedra passou da câmera: volta para a boca do cinturão (junto ao far plane)
	## com novo formato e nova posição na faixa.
	_sortear_ponto(i, recycle_target_z - _scroll + _rng.randf_range(-120.0, 120.0))
	_scale[i] = _sortear_escala(_local_x[i], _local_y[i], _local_z[i])
	_escrever(i)


func _rebase() -> void:
	## Traz o deslocamento de volta para perto de zero (evita perda de precisão).
	var t := _scroll
	_scroll = 0.0
	position.z = 0.0
	var n := _multimesh.instance_count
	for i in range(n):
		_local_z[i] += t
		_escrever(i)


func _garantir_hazards() -> void:
	if not hazard_enabled or _hazards_prontos:
		return
	if not _direcao_configurada:
		return
	_hazard_rng = RandomNumberGenerator.new()
	_hazard_rng.seed = belt_seed + 777
	var alvo: int = maxi(hazard_count, 0)
	for i in range(alvo):
		_criar_hazard()
	_hazards_prontos = true


func _criar_hazard() -> void:
	var obs := Obstacle.new()
	obs.name = "Hazard_%d" % _hazards.size()
	var parent := get_parent()
	if parent:
		parent.add_child(obs)
	else:
		add_child(obs)
	_configurar_hazard(obs)
	_hazards.append(obs)


func _hazard_mesh(s: float) -> Mesh:
	## Malha do perigo por tamanho inteiro (24..48 u). Mesmo valor = mesma malha,
	## então reciclar reaproveita a Mesh em vez de construir uma nova.
	var key: int = int(round(s))
	var cached: Mesh = _hazard_mesh_cache.get(key) as Mesh
	if cached != null:
		return cached
	var mesh: Mesh = AsteroidModel.build(0, Vector3(float(key), float(key), float(key)))
	if mesh != null:
		_hazard_mesh_cache[key] = mesh
	return mesh


func _hazard_shape(obs: Obstacle) -> CollisionShape3D:
	## Reaproveita o CollisionShape3D já filho do perigo (sem queue_free a cada respawn).
	for c in obs.get_children():
		if c is CollisionShape3D:
			return c as CollisionShape3D
	var shape := CollisionShape3D.new()
	shape.name = "HazardShape"
	shape.shape = SphereShape3D.new()
	obs.add_child(shape)
	return shape


func _configurar_hazard(obs: Obstacle) -> void:
	var s: float = _hazard_rng.randf_range(hazard_size_min, hazard_size_max)
	var mesh: Mesh = _hazard_mesh(s)
	if mesh == null:
		return
	obs.mesh = mesh
	# A malha já vem no tamanho certo: escala do nó fica 1 e o raio físico acompanha s.
	obs.scale = Vector3.ONE
	obs.radius = s * 0.55
	obs.mass = s * s * s * 0.4
	obs.lethal = true
	obs.fragmented = false
	# colisão: shape existente recebe só o novo raio
	var shape: CollisionShape3D = _hazard_shape(obs)
	var sphere: SphereShape3D = shape.shape as SphereShape3D
	if sphere == null:
		sphere = SphereShape3D.new()
		shape.shape = sphere
	sphere.radius = s * 0.55
	# body: reaproveita o recurso do nó quando ele já existe
	var body: BodyProperties = obs.body
	if body == null:
		body = BodyProperties.new()
		obs.body = body
	body.scale = s
	body.radius = s * 0.55
	body.density = 1.0
	body.restitution = 0.55
	obs.rebuild_tumble()
	# posição: à frente da câmera, dentro da área alcançável pela nave (grade)
	var cam := get_viewport().get_camera_3d()
	var cam_pos := cam.global_position if cam else Vector3.ZERO
	var dir := _dir_viagem()
	var dist := _hazard_rng.randf_range(750.0, 1100.0)
	var z_world := cam_pos.z + dir * dist
	# separação mínima: reposiciona se estiver muito perto de outro perigo
	var tentativas: int = 0
	var pos_ok: bool = false
	var x: float = 0.0
	var y: float = 0.0
	while tentativas < 20 and not pos_ok:
		x = _hazard_rng.randf_range(-hazard_half_width, hazard_half_width)
		y = _hazard_rng.randf_range(-hazard_half_height, hazard_half_height)
		pos_ok = true
		for h in _hazards:
			if h == null or not is_instance_valid(h):
				continue
			if h == obs:
				continue
			var d2: float = (h.global_position - Vector3(x, y, z_world)).length_squared()
			if d2 < _hazard_min_sep_sq:
				pos_ok = false
				break
		tentativas += 1
	obs.global_position = Vector3(x, y, z_world)
	# A aproximação no eixo Z vem do fluxo do mundo (WorldFlowSystem);
	# aqui apenas a deriva própria (vx/vy) e o corpo (velocity) são mantidos.
	var vx: float = _hazard_rng.randf_range(-hazard_drift_x_max, hazard_drift_x_max)
	var vy: float = _hazard_rng.randf_range(-hazard_drift_y_max, hazard_drift_y_max)
	var vz: float = 0.0
	obs.velocity = Vector3(vx, vy, vz)
	if not obs.is_in_group("obstacle"):
		obs.add_to_group("obstacle")
	obs.visible = true
	obs.set_process(true)
	obs.set_physics_process(true)


func _reciclar_hazards() -> void:
	if not _hazards_prontos:
		return
	var cam := get_viewport().get_camera_3d()
	if cam == null:
		return
	var cam_z := cam.global_position.z
	var dir := _dir_viagem()
	var margem: float = maxf(recycle_z, 120.0)
	for i in range(_hazards.size()):
		var raw = _hazards[i]
		if not is_instance_valid(raw):
			_hazards[i] = null
			_respawn_slot(i)
			continue
		var obs: Obstacle = raw as Obstacle
		if obs == null:
			continue
		var z_world: float = obs.global_position.z
		var passou: bool = (z_world < cam_z - margem) if dir >= 0.0 else (z_world > cam_z + margem)
		if passou or obs.fragmented:
			_respawn_hazard(obs)


func _respawn_hazard(obs: Obstacle) -> void:
	# Reaproveita malha, shape e body do próprio nó: reciclagem sem alocação.
	_configurar_hazard(obs)

func _respawn_slot(i: int) -> void:
	# Slot livre (nó destruído, ex.: por colisão): cria um novo hazard
	# e guarda no slot i, sem duplicar a contagem.
	var obs := Obstacle.new()
	obs.name = "Hazard_%d" % i
	var parent := get_parent()
	if parent:
		parent.add_child(obs)
	_configurar_hazard(obs)
	_hazards[i] = obs


func _process(delta: float) -> void:
	if not _direcao_configurada:
		_frames_dir += 1
		if _frames_dir >= 3:
			var mudou := _configurar_direcao_pela_camera()
			if mudou:
				_scroll = 0.0
				position.z = 0.0
				_construir()
				return
			if not _direcao_configurada:
				# câmera ainda não encontrada: tenta de novo depois
				_frames_dir = 0
	if _multimesh == null:
		# Constrói o cinturão apenas depois que a direção foi configurada.
		if _direcao_configurada:
			_construir()
		return
	_garantir_hazards()
	_reciclar_hazards()
	# Velocidade do cinturão acompanha a nave (fonte única de verdade).
	var vel_nave: float = _obter_velocidade_nave()
	var scroll_speed_atual: float = vel_nave * scroll_speed_factor
	_scroll -= scroll_speed_atual * delta
	position.z = _scroll
	var cam := get_viewport().get_camera_3d()
	var cam_z: float = 0.0
	if cam != null:
		cam_z = cam.global_position.z
	var n := _multimesh.instance_count
	# Direção: scroll_speed_atual > 0 => move para +Z; < 0 => move para -Z.
	var dir := 1.0 if scroll_speed_atual >= 0.0 else -1.0
	# Reciclagem: depois que a pedra passa da câmera (para trás) por recycle_z.
	var limiar_reciclagem := recycle_z
	if cam != null:
		if dir >= 0.0:
			limiar_reciclagem = cam_z + maxf(recycle_z, 0.0)
			if recycle_safe_distance > 0.0:
				limiar_reciclagem = minf(limiar_reciclagem, cam_z - recycle_safe_distance)
		else:
			limiar_reciclagem = cam_z - maxf(recycle_z, 0.0)
			if recycle_safe_distance > 0.0:
				limiar_reciclagem = maxf(limiar_reciclagem, cam_z + recycle_safe_distance)
	elif recycle_safe_distance > 0.0:
		limiar_reciclagem = minf(recycle_z, cam_z - recycle_safe_distance)
	for i in range(n):
		var z_world := _scroll + _local_z[i]
		var passou := z_world > limiar_reciclagem if dir >= 0.0 else z_world < limiar_reciclagem
		if passou:
			var pode_reciclar := depth_mode_infinite
			if not pode_reciclar:
				# Finito: recicla enquanto ainda há faixa à frente; para quando o rabo passa.
				var frente_ok: float = recycle_target_z - _scroll + 120.0
				pode_reciclar = frente_ok <= z_far if dir >= 0.0 else frente_ok >= z_far
			if pode_reciclar:
				_recycle(i)
			else:
				# Fim do cinturão: não recicla mais.
				_local_z[i] = 999999.0 * dir
				_multimesh.set_instance_transform(i, Transform3D(Basis().scaled(Vector3.ZERO), Vector3(0, 0, 999999.0 * dir)))
	# A deriva é feita no shader: nenhuma instância é reescrita por frame aqui.
	if absf(_scroll) > _rebase_dist:
		_rebase()
