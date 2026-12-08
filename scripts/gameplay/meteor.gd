extends Obstacle
class_name Meteor
## Meteoro: ameaça balística da categoria nova (separada dos 8 tiers de asteroides).
## Herda toda a física de Obstacle (sem arrasto, colisão, desmembramento), mas
## adiciona rastro de plasma e identidade de meteoro para HUD/arma/telemetria.

const TRAIL_LENGTH := 4.6

var kind: String = "meteor"
## Tipo do meteoro (errante, chuva, mineral).
@export var variant: String = "errante"
## Multiplicador de velocidade do meteoro.
@export var speed_multiplier: float = 3.0
## Tiros comuns lascam; só o núcleo/carga derruba. 3 lascas → explosão.
var meteor_armor: int = 3
var meteor_core: bool = false
var trail: MeshInstance3D = null
static var _trail_material: StandardMaterial3D = null


func _ready() -> void:
	ensure_trail()


func reset_for_pool() -> void:
	super.reset_for_pool()
	kind = "meteor"
	variant = "errante"
	speed_multiplier = 3.0
	meteor_armor = 3
	meteor_core = false
	ensure_trail()


func ensure_trail() -> void:
	if trail != null and is_instance_valid(trail):
		trail.visible = true
		return
	if _trail_material == null:
		var mat := StandardMaterial3D.new()
		mat.albedo_color = Color(1.0, 0.45, 0.10, 0.35)
		mat.emission = Color(1.0, 0.30, 0.02)
		mat.emission_energy_multiplier = 3.0
		mat.emission_enabled = true
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
		_trail_material = mat
	trail = MeshInstance3D.new()
	trail.name = "PlasmaTrail"
	var sphere := SphereMesh.new()
	sphere.radius = 0.5
	sphere.height = 1.0
	trail.mesh = sphere
	trail.material_override = _trail_material
	trail.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(trail)


func _process(delta: float) -> void:
	super._process(delta)
	if not is_inside_tree():
		return
	_update_trail()


func _update_trail() -> void:
	if trail == null or not is_instance_valid(trail):
		return
	# Durante o encolhimento final o escala do pai chega a zero. Escrever
	# `global_transform` num filho exige inverter a base do pai (det == 0).
	if is_queued_for_deletion() or scale.x < 0.02 or scale.y < 0.02 or scale.z < 0.02:
		trail.visible = false
		return
	var v: Vector3 = velocity
	# Velocidade não-finita (ex.: explosão com massa muito pequena) quebrava a
	# base do rastro com `det == 0`; melhor esconder o rastro do que gerar erro.
	if not (is_finite(v.x) and is_finite(v.y) and is_finite(v.z)) \
			or v.length_squared() < 0.01:
		trail.visible = false
		return
	trail.visible = true
	var z_axis := v.normalized()
	var x_axis := z_axis.cross(Vector3.UP)
	if x_axis.length_squared() < 0.0001:
		x_axis = z_axis.cross(Vector3.RIGHT)
	if x_axis.length_squared() < 0.0001:
		trail.visible = false
		return
	x_axis = x_axis.normalized()
	var y_axis := z_axis.cross(x_axis).normalized()
	# Re-ortogonaliza: Basis invert() exige determinante != 0.
	z_axis = x_axis.cross(y_axis).normalized()
	var basis := Basis(x_axis, y_axis, z_axis)
	basis = basis.scaled(Vector3(0.55, 0.55, TRAIL_LENGTH))
	# Transform LOCAL: escrever global_transform obriga o Godot a inverter a
	# base do pai (cujo scaling chega a zero no despawn) → `det == 0`.
	trail.transform = Transform3D(
		basis, -z_axis * TRAIL_LENGTH * 0.5 / maxf(scale.x, 0.01))
