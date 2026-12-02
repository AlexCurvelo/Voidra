extends MeshInstance3D
## Estilhaço à deriva (Síndrome de Kessler): linha reta + giro sem torque.
## Não pertence ao grupo "obstacle": nunca causa dano nem pontuação.
## No impacto se divide em 1–3 pedaços menores (feito pelo vehicle_controller);
## cada pedaço encolhe e fades gradualmente até desaparecer.

@export var velocity: Vector3 = Vector3.ZERO
## Tempo de vida total, do impacto até sumir.
@export var lifetime: float = 8.0
## Tempo do encolhimento final (1× → 0), gradual. Reduzido para o desaparicao
## dos fragmentos ser mais rapido apos o impacto.
@export var shrink_time: float = 1.5

var body: BodyProperties = null
var tumble: TumbleIntegrator = null
var _age: float = 0.0
var _base_scale: Vector3 = Vector3.ONE
var _shrinking_logged: bool = false
var _camera: Camera3D = null
## Material individual só no fade: o compartilhado não pode ter alpha animado
## (senão todos os estilhaços sumiriam juntos).
var _fade_material: StandardMaterial3D = null
var _return_callback: Callable
var _in_pool: bool = false

# Material idêntico para todos os estilhaços: criado uma vez e compartilhado.
static var _shared_material: StandardMaterial3D = null

# (helpers de teste removidos; usa AsteroidModel)

static func _debris_material() -> StandardMaterial3D:
	if _shared_material == null:
		_shared_material = StandardMaterial3D.new()
		_shared_material.albedo_color = Color(0.75, 0.82, 0.9)
		_shared_material.emission = Color(0.35, 0.45, 0.6)
		_shared_material.emission_energy_multiplier = 1.4
		_shared_material.emission_enabled = true
	return _shared_material

func setup(p_body: BodyProperties, p_velocity: Vector3, p_omega: Vector3,
		p_on_return: Callable = Callable(), p_mesh: Mesh = null) -> void:
	body = p_body
	velocity = p_velocity
	tumble = TumbleIntegrator.new(
		Vector3(0.6, 1.0, 1.8),  # assimétrico: eixo intermediário instável
		p_omega
	)
	shrink_time = clampf(shrink_time, 0.05, maxf(lifetime - 0.1, 0.05))
	var shared_material := _debris_material()
	material_override = shared_material
	if _fade_material:
		_fade_material.albedo_color = shared_material.albedo_color
		_fade_material.emission_energy_multiplier = shared_material.emission_energy_multiplier
	# Estilhaço usa modelo de asteroide (em vez de forma geométrica).
	mesh = p_mesh if p_mesh else ProceduralAsteroid.build(Vector3(
		body.collision_radius() * 1.6,
		body.collision_radius() * 0.7,
		body.collision_radius() * 1.2
	), 1)
	rotation = Vector3.ZERO
	scale = Vector3.ONE
	_base_scale = scale
	_age = 0.0
	_shrinking_logged = false
	_camera = get_viewport().get_camera_3d()
	_return_callback = p_on_return
	_in_pool = false
	visible = true
	set_process(true)
	set_physics_process(false)
	add_to_group("debris")
	VoidraLog.debug("DEBRIS", "debris_spawned", {
		"id": get_instance_id(), "velocity": velocity,
		"omega": p_omega, "body": body.to_dict() if body else {},
		"shrink_time": shrink_time
	})

func _ready() -> void:
	add_to_group("debris")  # telemetria/diagnóstico; não é "obstacle"
	_camera = get_viewport().get_camera_3d()

func _process(delta: float) -> void:
	_age += delta
	if _age >= lifetime:
		return_to_pool()
		return
	position += velocity * delta  # sem gravidade, sem arrasto: reta infinita
	# Fora da frustum não há por que integrar RK4 nem desenhar o pedaço.
	# A idade e a posição continuam avançando: o ciclo de vida é inalterado.
	var in_view := _camera == null or _camera.is_position_in_frustum(global_position)
	visible = in_view
	if in_view and tumble:
		tumble.apply_to(self, delta)
	# Só reatribui escala/alpha quando começa o encolhimento final.
	if _age >= lifetime - shrink_time:
		var factor := _shrink_factor()
		scale = _base_scale * factor
		_ensure_fade_material()
		if _fade_material:
			var c := (_shared_material if _shared_material else _debris_material()).albedo_color
			c.a = factor
			_fade_material.albedo_color = c
			_fade_material.emission_energy_multiplier = 1.4 * factor

## Tamanho cheio até `lifetime - shrink_time`, depois encolhe até zero.
func _shrink_factor() -> float:
	var shrink_start := lifetime - shrink_time
	if _age < shrink_start:
		return 1.0
	if not _shrinking_logged:
		_shrinking_logged = true
		VoidraLog.debug("DEBRIS", "debris_shrinking", {
			"id": get_instance_id(), "shrink_time_s": shrink_time,
			"age_s": snappedf(_age, 0.001)
		})
	return clampf((lifetime - _age) / maxf(shrink_time, 0.001), 0.0, 1.0)

## Clona o material compartilhado uma vez por estilhaço ao entrar no fade.
## Limite de 50 estilhaços vivos mantém o custo controlado.
func _ensure_fade_material() -> void:
	if _fade_material:
		return
	var src := _shared_material if _shared_material else _debris_material()
	_fade_material = src.duplicate() as StandardMaterial3D
	if _fade_material:
		_fade_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		material_override = _fade_material

func return_to_pool() -> void:
	if _in_pool:
		return
	_in_pool = true
	visible = false
	set_process(false)
	set_physics_process(false)
	remove_from_group("debris")
	var callback := _return_callback
	_reset_for_pool()
	if callback.is_valid():
		callback.call(self)
	else:
		queue_free()
	_return_callback = Callable()

func _reset_for_pool() -> void:
	body = null
	tumble = null
	velocity = Vector3.ZERO
	_age = 0.0
	_shrinking_logged = false
	_base_scale = Vector3.ONE
	scale = Vector3.ONE
	rotation = Vector3.ZERO
	position = Vector3.ZERO
	_camera = null
	var shared_material := _debris_material()
	material_override = shared_material
	if _fade_material:
		_fade_material.albedo_color = shared_material.albedo_color
		_fade_material.emission_energy_multiplier = shared_material.emission_energy_multiplier
