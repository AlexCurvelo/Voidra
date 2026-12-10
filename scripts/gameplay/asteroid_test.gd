extends Node3D
class_name AsteroidTest
## Cena de teste isolada para asteroides.
## Spawna asteroides procedurais à frente da câmera e os aproxima,
## permitindo validar visual, escala, shader e rotação sem rodar o jogo inteiro.
## Depois de aprovado, o conteúdo é copiado para o fluxo principal (WorldFlowSystem).

@export_group("Teste de Asteroides")
## Quantidade de asteroides ativos ao mesmo tempo.
@export var spawn_count: int = 8
## Distância inicial de spawn à frente da câmera.
@export var spawn_distance: float = 90.0
## Tamanho mínimo do asteroide (unidades).
@export var asteroid_size_min: float = 4.0
## Tamanho máximo do asteroide (unidades).
@export var asteroid_size_max: float = 16.0
## Velocidade de aproximação em direção à câmera.
@export var approach_speed: float = 18.0
## Se true, re-spawna automaticamente ao sumir.
@export var auto_respawn: bool = true

var _camera: Camera3D = null
var _asteroids: Array[Obstacle] = []
var _rng: RandomNumberGenerator = null

func _ready() -> void:
	_camera = get_node_or_null("Camera3D")
	if _camera == null:
		push_error("AsteroidTest: Camera3D não encontrada na cena.")
		return
	_rng = RandomNumberGenerator.new()
	_rng.seed = 42
	_spawn_asteroids()


func _spawn_asteroids() -> void:
	while _asteroids.size() < spawn_count:
		var obs := Obstacle.new()
		obs.name = "Asteroid_%d" % _asteroids.size()
		# Tamanho aleatório (esfera aproximada).
		var s := _rng.randf_range(asteroid_size_min, asteroid_size_max)
		var size := Vector3(s, s, s)
		# Mesh procedural a partir do GLB base (asteroid_base.glb).
		var mesh := AsteroidModel.build(0, size)
		if mesh == null:
			push_warning("AsteroidTest: não foi possível carregar asteroid_base.glb")
			continue
		obs.mesh = mesh
		obs.scale = Vector3.ONE
		obs.radius = s * 0.55
		obs.mass = s * s * s * 0.4
		obs.lethal = true
		# Posiciona à frente da câmera com desvio aleatório.
		var forward := _camera.global_transform.basis.z
		var pos := _camera.global_position + forward * spawn_distance
		pos.x += _rng.randf_range(-40.0, 40.0)
		pos.y += _rng.randf_range(-25.0, 25.0)
		pos.z += _rng.randf_range(-15.0, 15.0)
		obs.position = pos
		# Velocidade em direção à câmera.
		var dir := (_camera.global_position - pos).normalized()
		obs.velocity = dir * approach_speed
		obs.rebuild_tumble()
		obs.add_to_group("obstacle")
		add_child(obs)
		_asteroids.append(obs)


func _process(delta: float) -> void:
	if _camera == null:
		return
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
		# Remove quando passa da câmera.
		if obs.global_position.distance_to(_camera.global_position) < 2.5:
			obs.queue_free()
			_asteroids.remove_at(i)
			if auto_respawn:
				_spawn_asteroids()
			continue
		i += 1
	# Garante que nunca fique abaixo do mínimo.
	if _asteroids.size() < spawn_count:
		_spawn_asteroids()
