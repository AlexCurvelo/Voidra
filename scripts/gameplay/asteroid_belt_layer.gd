extends Node3D
class_name AsteroidBeltLayer
## Cinturão de asteroides decorativo (fundo).
##
## Centenas de pedras desenhadas em UM único MultiMesh = 1 chamada de desenho.
## Não colide e não causa dano: é cenário.
##
## Tamanho: o cinturão cobre a grade de jogo (96×96 faixas = ±864 × ±576 u) com
## uma margem de 1,5× — ou seja, ±1296 × ±864. Assim, quando a nave está dentro
## do cinturão, ele cobre toda a grade e sobra margem nas bordas.
##
## Como funciona:
## - As pedras são distribuídas num volume largo (x, y) que vai de z_far até
##   perto da câmera. Com a perspectiva, isso desenha a faixa do horizonte.
## - O nó inteiro avança em +Z (mesma velocidade do jogo); cada pedra que passa
##   da câmera volta para o fim do cinturão — paralaxe real, sem "sumir no nada".
## - Perto da câmera as pedras se dissolvem na cor do fundo (fade suave), então
##   elas nunca tapam a visão.
## - O giro (tumble) é feito no shader, sem custo de CPU.

const BELT_MATERIAL_PATH := "res://materials/belt_asteroid_material.tres"
const BELT_SHADER_PATH := "res://shaders/belt_asteroid.gdshader"

## Grade do jogo: 96 faixas de 18 u em X (±864) e 96 faixas de 12 u em Y (±576).
const GRID_HALF_WIDTH := 864.0
const GRID_HALF_HEIGHT := 576.0

@export_group("Tamanho")
## Quantas vezes a grade de jogo o cinturão ocupa (1,5 = 50% de margem).
@export_range(1.0, 3.0, 0.05) var grid_coverage: float = 1.5

@export_group("Quantidade e Tamanho das Pedras")
## Quantas pedras decorativas o cinturão tem (custo: 1 draw call).
@export var instance_count: int = 1500
## Tamanho mínimo de uma pedra (u).
@export var rock_size_min: float = 6.0
## Tamanho máximo de uma pedra (u).
@export var rock_size_max: float = 36.0
## >1 = mais pedras pequenas que grandes (2 = maioria pequena).
@export_range(1.0, 4.0, 0.1) var small_rock_bias: float = 2.0

@export_group("Profundidade")
## Profundidade mais próxima da câmera no início (local, negativo).
@export var z_near: float = -260.0
## Profundidade mais distante do cinturão (local, negativo).
@export var z_far: float = -1750.0

@export_group("Movimento")
## Velocidade de aproximação (u/s) — use a mesma dos asteroides de perigo.
@export var scroll_speed: float = 20.0
## z do mundo em que a pedra "passa" a câmera e volta para o fim do cinturão.
@export var recycle_z: float = 75.0
## Semente do formato: mesmo valor = mesmo cinturão toda vez.
@export var belt_seed: int = 20261210

@export_group("Visual")
## Distância máxima desenhada (esconde a borda do cinturão).
@export var fade_end: float = 1780.0
## Distância a partir da qual as pedras começam a desaparecer ao se aproximar.
@export var fade_near: float = 250.0
## Largura da faixa de desaparecimento perto da câmera (fade suave).
@export var fade_band: float = 350.0
## Cor para a qual as pedras se dissolvem ao se aproximar (use a cor do fundo/fog).
@export var fade_color: Color = Color(0.02, 0.02, 0.04, 1.0)
## Se true, as pedras giram lentamente (feito no shader).
@export var enable_tumble: bool = true
## Força do giro das pedras (shader) — 0 = pedras paradas.
@export_range(0.0, 4.0, 0.05) var tumble_strength: float = 0.6
## Brilho de borda das pedras (0 = sem contorno iluminado).
@export_range(0.0, 2.0, 0.01) var rim_strength: float = 0.18
## Emissão das pedras (0 = sem brilho próprio, só luz do sol).
@export_range(0.0, 2.0, 0.01) var emission_strength: float = 0.0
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
var _half_w: float = GRID_HALF_WIDTH * 1.5
var _half_h: float = GRID_HALF_HEIGHT * 1.5


func _ready() -> void:
	_rng = RandomNumberGenerator.new()
	_rng.seed = belt_seed
	_half_w = GRID_HALF_WIDTH * grid_coverage
	_half_h = GRID_HALF_HEIGHT * grid_coverage
	_construir()


func _construir() -> void:
	## Monta o MultiMesh com todas as pedras e adiciona ao nó.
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
		_local_z[i] = _rng.randf_range(z_far, z_near)
		_local_x[i] = _rng.randf_range(-_half_w, _half_w)
		_local_y[i] = _rng.randf_range(-_half_h, _half_h)
		_scale[i] = _sortear_escala()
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
	# O nó se move em +Z, então a caixa de visibilidade precisa cobrir o deslocamento.
	_mm.custom_aabb = AABB(
		Vector3(-_half_w - 100.0, -_half_h - 100.0, z_far - _rebase_dist - 200.0),
		Vector3((_half_w + 100.0) * 2.0, (_half_h + 100.0) * 2.0, _rebase_dist + 1000.0))
	add_child(_mm)
	VoidraLog.info("ASTEROID_TEST", "cinturao_criado", {
		"pedras": n,
		"largura": _half_w * 2.0,
		"altura": _half_h * 2.0,
		"cobertura_grade": grid_coverage,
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
	mat.set_shader_parameter("fade_color", fade_color)
	mat.set_shader_parameter("enable_tumble", enable_tumble)
	mat.set_shader_parameter("tumble_strength", tumble_strength)
	mat.set_shader_parameter("rim_strength", rim_strength)
	mat.set_shader_parameter("emission_strength", emission_strength)
	mat.set_shader_parameter("roughness", roughness)
	mat.set_shader_parameter("belt_curve_x", curve_x)
	return mat


func _sortear_escala() -> Vector3:
	## Tamanho aleatório com viés para pedras pequenas.
	var u := pow(_rng.randf(), small_rock_bias)
	var s := lerpf(rock_size_min, rock_size_max, u)
	return Vector3(s, s * _rng.randf_range(0.85, 1.15), s * _rng.randf_range(0.85, 1.15))


func _escrever(i: int) -> void:
	## Grava a transformação da instância i (posição local + tamanho).
	_multimesh.set_instance_transform(i, Transform3D(
		Basis().scaled(_scale[i]),
		Vector3(_local_x[i], _local_y[i], _local_z[i])))


func _recycle(i: int) -> void:
	## Pedra passou da câmera: volta para o fim do cinturão com novo formato.
	_local_z[i] = z_far - _scroll
	_local_x[i] = _rng.randf_range(-_half_w, _half_w)
	_local_y[i] = _rng.randf_range(-_half_h, _half_h)
	_scale[i] = _sortear_escala()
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


func _process(delta: float) -> void:
	if _multimesh == null:
		return
	_scroll += scroll_speed * delta
	position.z = _scroll
	var n := _multimesh.instance_count
	for i in range(n):
		if _scroll + _local_z[i] > recycle_z:
			_recycle(i)
	if _scroll > _rebase_dist:
		_rebase()
