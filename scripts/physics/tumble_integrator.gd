extends RefCounted
class_name TumbleIntegrator
## Rotação livre sem torque de um corpo rígido assimétrico (equações de Euler).
## I1 < I2 < I3 => o eixo intermediário (I2) é instável: Efeito Dzhanibekov.
## Amortecimento angular é zero: no vácuo o giro nunca para sozinho.

## Momentos de inércia principais (Ixx, Iyy, Izz). Devem ser diferentes.
var inertia: Vector3 = Vector3(1.0, 2.0, 3.5)
## Velocidade angular no referencial do corpo (rad/s).
var omega: Vector3 = Vector3.ZERO
## Teto de giro: impulsos muito fortes não podem estourar o RK4/rotação.
@export var max_angular_speed: float = 30.0
## Contagem de inversões do eixo dominante (Dzhanibekov).
var flip_count: int = 0

var _last_sign: int = 0
var _flips_since_log: int = 0
# Coeficientes de Euler constantes para um dado tensor: calculados uma vez.
var _k1: float = 0.0
var _k2: float = 0.0
var _k3: float = 0.0

func _init(p_inertia: Vector3 = Vector3(1.0, 2.0, 3.5),
		p_omega: Vector3 = Vector3(0.4, 2.4, 0.35)) -> void:
	inertia = Vector3(
		maxf(p_inertia.x, 0.001), maxf(p_inertia.y, 0.001), maxf(p_inertia.z, 0.001)
	)
	omega = p_omega
	_k1 = (inertia.y - inertia.z) / inertia.x
	_k2 = (inertia.z - inertia.x) / inertia.y
	_k3 = (inertia.x - inertia.y) / inertia.z
	_last_sign = _sign(omega.y)

static func _sign(v: float) -> int:
	return 1 if v >= 0.0 else -1

func _derivatives(w: Vector3) -> Vector3:
	# I1*w1' + (I3-I2)*w2*w3 = 0  (eixo 1)
	# I2*w2' + (I1-I3)*w3*w1 = 0  (eixo 2)
	# I3*w3' + (I2-I1)*w1*w2 = 0  (eixo 3)
	return Vector3(_k1 * w.y * w.z, _k2 * w.z * w.x, _k3 * w.x * w.y)

func step(delta: float) -> void:
	# RK4 com subpassos curtos: energia preservada mesmo em giro rápido.
	var substeps := maxi(1, ceili(delta / 0.004))
	var h: float = delta / float(substeps)
	for _i in substeps:
		var k1 := _derivatives(omega)
		var k2 := _derivatives(omega + k1 * h * 0.5)
		var k3 := _derivatives(omega + k2 * h * 0.5)
		var k4 := _derivatives(omega + k3 * h)
		omega += (k1 + 2.0 * k2 + 2.0 * k3 + k4) * (h / 6.0)
	# Estabilidade: um impacto de cluster pode injetar torque enorme; sem teto
	# o RK4 diverge e `omega/|omega|` vira NaN (eixo de rotação inválido).
	var speed := omega.length()
	if not is_finite(speed):
		omega = Vector3.ZERO
	elif speed > max_angular_speed:
		omega = omega * (max_angular_speed / speed)
	var s := _sign(omega.y)
	if _last_sign != 0 and s != _last_sign:
		flip_count += 1
		_flips_since_log += 1
	_last_sign = s

func apply_to(node: Node3D, delta: float) -> void:
	step(delta)
	rotate_by_omega(node, delta)

func rotate_by_omega(node: Node3D, delta: float) -> void:
	# Aplica o omega atual sem integrar as equações (útil com torque/RCS externo).
	var speed := omega.length()
	if not is_finite(speed) or speed <= 0.000001:
		return
	# Eixo local = referencial do corpo, exatamente como pedem as equações.
	var axis := omega / speed
	if not is_finite(axis.x) or not is_finite(axis.y) or not is_finite(axis.z):
		return
	node.rotate_object_local(axis, speed * delta)

func damp(rate: float, delta: float) -> void:
	# Torque de controle (RCS) apenas quando os propulsores estão ativos.
	omega *= exp(-maxf(rate, 0.0) * delta)

func consume_flips() -> int:
	var n := _flips_since_log
	_flips_since_log = 0
	return n

func state() -> Dictionary:
	return {
		"omega": [snappedf(omega.x, 0.001), snappedf(omega.y, 0.001), snappedf(omega.z, 0.001)],
		"omega_deg": snappedf(rad_to_deg(omega.length()), 0.1),
		"flips": flip_count,
		"inertia": [inertia.x, inertia.y, inertia.z]
	}
