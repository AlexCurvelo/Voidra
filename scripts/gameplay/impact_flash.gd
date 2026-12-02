extends CPUParticles3D
## Burst visual de impacto: faíscas curtas e emissivas, sem física, sem dano.
## Um nó por impacto, reutilizado após `lifetime + 0,35 s`.

var _timer: Timer
var _visual_material: StandardMaterial3D
var _return_callback: Callable
var _in_pool: bool = false

func _ready() -> void:
	var quad := QuadMesh.new()
	quad.size = Vector2(0.24, 0.24)
	_visual_material = StandardMaterial3D.new()
	_visual_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_visual_material.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	_visual_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_visual_material.albedo_color = Color.WHITE
	_visual_material.vertex_color_use_as_albedo = true
	_visual_material.emission_enabled = true
	_visual_material.emission_energy_multiplier = 3.0
	quad.material = _visual_material
	mesh = quad

	_timer = Timer.new()
	_timer.one_shot = true
	_timer.timeout.connect(return_to_pool)
	add_child(_timer)

func setup(at: Vector3, dir: Vector3, tint: Color, count: int = 18,
		speed: float = 14.0, p_on_return: Callable = Callable()) -> void:
	global_position = at
	rotation = Vector3.ZERO
	scale = Vector3.ONE
	visible = true
	set_process(true)
	set_physics_process(false)
	one_shot = true
	emitting = false
	lifetime = 0.45
	amount = count
	direction = dir.normalized() if dir.length_squared() > 0.001 else Vector3.UP
	spread = 180.0
	gravity = Vector3.ZERO
	initial_velocity_min = speed * 0.35
	initial_velocity_max = speed
	angular_velocity_min = -720.0
	angular_velocity_max = 720.0
	scale_amount_min = 0.06
	scale_amount_max = 0.18
	local_coords = false
	var c := tint
	c.a = 1.0
	color = c
	_visual_material.emission = c
	_return_callback = p_on_return
	_in_pool = false
	add_to_group("impact_flash")
	_timer.stop()
	_timer.wait_time = lifetime + 0.35
	_timer.start()
	restart()
	emitting = true

func return_to_pool() -> void:
	if _in_pool:
		return
	_in_pool = true
	_timer.stop()
	emitting = false
	restart()
	emitting = false
	visible = false
	set_process(false)
	set_physics_process(false)
	remove_from_group("impact_flash")
	var callback := _return_callback
	_return_callback = Callable()
	if callback.is_valid():
		callback.call(self)
	else:
		queue_free()
