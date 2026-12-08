extends MeshInstance3D
## Perda de estabilização (RCS) — casco visual apenas.
## O nó "Ship", a câmera e o controle de faixas NÃO giram.
##
## A deriva só é armada quando a aceleração TERMINA (Shift solto). Enquanto o
## jogador acelera, os motores religam e a nave endireita para o horizonte.
## 3 estágios (fração de min_stable_speed):
##   100%..40%  -> firme: damping alto, giro aleatório zero
##    40%..10%  -> tremor: estabilizadores falhando, controle pesado
##    <10%      -> deriva total: damping zero, tombamento livre (Dzhanibekov)
##
## A ponta do casco aponta para a direção do movimento em X/Y (yaw/pitch visual),
## composta com o tombamento sem afetar a câmera.

## Velocidade de referência para estabilizar (0 = usa a velocidade do boost).
@export var min_stable_speed: float = 0.0
## Quanto a nave já começa a tremer ao soltar o acelerador.
@export var release_drift_floor: float = 0.05
## Movimento mínimo em X/Y para considerar que ainda está manobrando.
@export var xy_motion_threshold: float = 0.5
## Tempo parado em X/Y antes de a deriva voltar.
@export var xy_settle_delay: float = 0.25
## Velocidade máxima do giro aleatório quando perde estabilidade.
@export var max_tumble_speed: float = 1.2
## Força do estabilizador quando a nave está firme.
@export var max_angular_damping: float = 4.0
## Rapidez com que a nave recupera/entra em deriva.
@export var drift_response: float = 3.0
## Rapidez com que o giro aleatório muda de direção.
@export var tumble_response: float = 1.5
## Força com que o controle do jogador combate o giro.
@export var control_torque: float = 1.0
## Rapidez para alinhar a nave de volta ao horizonte.
@export var straighten_response: float = 1.5
## Inclinação máxima da nave ao mover para os lados/cima/baixo.
@export var max_lean_angle: float = 0.35
## Inclinação máxima (rolamento/bank) ao ir para os lados.
@export var max_bank_angle: float = 0.35
## Rapidez da inclinação da nave.
@export var lean_response: float = 6.0
## Inércia da nave (como ela resiste a girar em cada eixo).
@export var inertia: Vector3 = Vector3(1.0, 2.0, 3.5)
## Giro inicial da nave.
@export var initial_omega: Vector3 = Vector3(0.4, 2.4, 0.35)
## Velocidade do giro lento quando está quase parada.
@export var idle_spin_speed: float = 0.35
## Abaixo dessa velocidade, permite o giro lento.
@export var idle_spin_speed_threshold: float = 6.0
## Faixa de velocidade (proporção) onde o giro lento também pode acontecer.
@export var idle_spin_speed_ratio: float = 0.11
## Caminho do nó do veículo (normalmente vazio).
@export var vehicle_path: NodePath = NodePath("")

var current_drift_factor: float = 0.0
var tumble_axis: Vector3 = Vector3.ZERO
var drift_armed: bool = false  # true depois que o controle ativo termina
var _last_rcs_active: bool = false

var _integrator: TumbleIntegrator = null
var _vehicle: Node = null
var _stage: int = 1
var _was_rcs_active: bool = false
var _drift_eligible: bool = false
var _xy_idle_timer: float = 0.0
var _tumble_pivot: Node3D = null
var _lean_quat: Quaternion = Quaternion(0.0, 0.0, 0.0, 1.0)
var _base_rotation: Quaternion = Quaternion(0.0, 0.0, 0.0, 1.0)  # rotação base do casco (editor) preservada em runtime
var _idle_spin_active: bool = false

func _ready() -> void:
	_base_rotation = quaternion  # preserva a rotação definida no editor (ex.: 90° X de up-axis)
	_integrator = TumbleIntegrator.new(inertia, initial_omega)
	_tumble_pivot = Node3D.new()  # fora da árvore: só acumula o tombamento
	if not vehicle_path.is_empty():
		_vehicle = get_node_or_null(vehicle_path)
	VoidraLog.info("TUMBLE", "ship_tumble_ready", {
		"min_stable_speed": _reference_speed(), "max_tumble_speed": max_tumble_speed,
		"max_angular_damping": max_angular_damping,
		"release_drift_floor": release_drift_floor,
		"xy_motion_threshold": xy_motion_threshold,
		"xy_settle_delay": xy_settle_delay,
		"max_lean_angle": snappedf(rad_to_deg(max_lean_angle), 0.1),
		"inertia": [inertia.x, inertia.y, inertia.z]
	})

## Call down: o VehicleController entrega a si mesmo e o nó Ship.
func configure_from_vehicle(vehicle: Node, _ship: Node3D = null) -> void:
	_vehicle = vehicle

func _reference_speed() -> float:
	if min_stable_speed > 0.0:
		return min_stable_speed
	var cruise: float = float(_vehicle.get("speed")) if _vehicle else 12.0
	var ratio: float = float(_vehicle.get("boost_speed_ratio")) if _vehicle else 10.0
	return maxf(cruise * ratio, 0.001)

func _process(delta: float) -> void:
	if not _integrator or not _tumble_pivot:
		return
	var speed: float = float(_vehicle.get("_flight_speed")) if _vehicle else 0.0
	var reference := _reference_speed()
	var boosting := bool(_vehicle.get("_boosting")) if _vehicle else false
	var vx: float = float(_vehicle.get("_vel_x")) if _vehicle else 0.0
	var vy: float = float(_vehicle.get("_vel_y")) if _vehicle else 0.0
	var steer := Vector2(
		Input.get_action_strength("move_right") - Input.get_action_strength("move_left"),
		Input.get_action_strength("move_up") - Input.get_action_strength("move_down")
	)
	var moving_xy := absf(vx) > xy_motion_threshold or absf(vy) > xy_motion_threshold
	var rcs_active := boosting or steer.length_squared() > 0.0 or moving_xy
	_last_rcs_active = rcs_active

	# 0. A deriva começa quando todo o controle ativo termina (aceleração OU
	#    manobra em X/Y) e é desarmada assim que o acelerador ou a direção
	#    voltam a ser usados. Enquanto a nave está se movendo em X/Y, não deriva.
	if rcs_active:
		if drift_armed:
			var reason := "accelerator_pressed" if boosting else "xy_maneuver"
			VoidraLog.info("TUMBLE", "drift_disarmed", {"reason": reason})
		drift_armed = false
		_drift_eligible = false
		_xy_idle_timer = 0.0
	else:
		_xy_idle_timer += delta
		if _was_rcs_active:
			_drift_eligible = true
		if _drift_eligible and _xy_idle_timer >= xy_settle_delay and not drift_armed:
			drift_armed = true
			VoidraLog.info("TUMBLE", "drift_armed", {"speed": snappedf(speed, 0.01)})
	_was_rcs_active = rcs_active

	# 1. drift_factor: 0 = firme, 1 = totalmente à deriva. Sem aceleração
	#    encerrada a nave permanece firme, mesmo no cruzeiro.
	var target_drift := 0.0
	if drift_armed:
		target_drift = maxf(
			clampf(1.0 - speed / reference, 0.0, 1.0), release_drift_floor
		)
	current_drift_factor = lerpf(
		current_drift_factor, target_drift, 1.0 - exp(-drift_response * delta)
	)

	# 2. Sorteia o eixo ao entrar no tremor; reseta ao acelerar de novo.
	if current_drift_factor > 0.05 and tumble_axis == Vector3.ZERO:
		tumble_axis = Vector3(
			randf_range(-1.0, 1.0), randf_range(-1.0, 1.0), randf_range(-1.0, 1.0)
		).normalized()
		VoidraLog.debug("TUMBLE", "tumble_axis_picked", {"axis": tumble_axis})
	elif current_drift_factor <= 0.05:
		tumble_axis = Vector3.ZERO

	# 3. Angular damping cai com a perda de velocidade (4,0 -> 0,0).
	var damping := lerpf(max_angular_damping, 0.0, current_drift_factor)
	_integrator.step(delta)  # dinâmica de Euler sem torque
	_integrator.omega *= exp(-damping * delta)

	# 4. Giro aleatório proporcional à perda de velocidade (só no tremor/deriva).
	#    Quase parada: eixo longitudinal estável, giro leve sobre si mesma.
	var spin_axis := tumble_axis
	var spin_speed := max_tumble_speed * current_drift_factor
	# Deriva profunda: abaixo de ~11% da referência (cruzeiro 12 u/s incluído).
	var idle_limit := maxf(idle_spin_speed_threshold, reference * idle_spin_speed_ratio)
	var nearly_stopped := drift_armed and speed <= idle_limit
	if nearly_stopped:
		spin_axis = Vector3.BACK  # eixo nariz-cauda do casco (giro sem wobble)
		spin_speed = idle_spin_speed
	if spin_axis != Vector3.ZERO:
		var target_omega := spin_axis * spin_speed
		_integrator.omega = _integrator.omega.lerp(
			target_omega, 1.0 - exp(-tumble_response * delta)
		)
	if nearly_stopped != _idle_spin_active:
		_idle_spin_active = nearly_stopped
		VoidraLog.info("TUMBLE", "idle_spin_toggled", {
			"active": nearly_stopped, "speed": snappedf(speed, 0.01),
			"limit": snappedf(idle_limit, 0.01),
			"spin_rad_s": snappedf(spin_speed, 0.01),
			"axis": spin_axis
		})

	# 5. No tremor o jogador ainda luta contra o giro (controle mais pesado).
	#    Na deriva total authority = 0: perde o controle até acelerar.
	var authority := 1.0 - current_drift_factor
	if steer.length_squared() > 0.0 and authority > 0.0:
		_integrator.omega.x += steer.y * control_torque * authority * delta
		_integrator.omega.y -= steer.x * control_torque * authority * delta

	# Tombamento acumulado em um pivô separado, composto com a inclinação abaixo.
	_integrator.rotate_by_omega(_tumble_pivot, delta)
	if authority > 0.01:
		_tumble_pivot.quaternion = _tumble_pivot.quaternion.slerp(
			Quaternion(0.0, 0.0, 0.0, 1.0),
			1.0 - exp(-straighten_response * authority * delta)
		)

	# 6. A ponta da nave aponta para a frente de voo (+Z no mundo; o nó Ship
	#    foi girado 180° na cena). _vel_x/_vel_y vêm da propulsão de faixas.
	#    Escala com a autoridade do RCS.
	var denom := maxf(speed, 0.001)
	var lean_weight := authority * authority  # some suavemente na deriva
	var yaw_input := steer.x
	if absf(yaw_input) < 0.01:
		yaw_input = clampf(vx / denom, -1.0, 1.0)
	var pitch_input := steer.y
	if absf(pitch_input) < 0.01:
		pitch_input = clampf(vy / denom, -1.0, 1.0)
	var yaw := clampf(yaw_input * max_lean_angle, -max_lean_angle, max_lean_angle) * lean_weight
	var pitch := clampf(-pitch_input * max_lean_angle, -max_lean_angle, max_lean_angle) * lean_weight
	# Roll/bank visual: inclina para o lado do movimento (arcade).
	# Usa input direto (mais responsivo) e completa com velocidade lateral.
	var roll_input := steer.x
	if absf(roll_input) < 0.01:
		roll_input = clampf(vx / denom, -1.0, 1.0)
	var roll := clampf(-roll_input * max_bank_angle, -max_bank_angle, max_bank_angle) * lean_weight
	var target_lean := Quaternion.from_euler(Vector3(pitch, yaw, roll))
	_lean_quat = _lean_quat.slerp(target_lean, 1.0 - exp(-lean_response * delta))
	quaternion = _base_rotation * _lean_quat * _tumble_pivot.quaternion

	var flips := _integrator.consume_flips()
	if flips > 0:
		VoidraLog.info("TUMBLE", "dzhanibekov_flip", {
			"flips": _integrator.flip_count, "omega": _integrator.state()["omega"]
		})
	_report_stage(speed, reference, damping)
	if VoidraLog.is_enabled(VoidraLog.LEVEL_TRACE, "TUMBLE"):
		VoidraLog.trace("TUMBLE", "ship_tumble_frame", {
			"speed": snappedf(speed, 0.01), "drift": snappedf(current_drift_factor, 0.01),
			"armed": drift_armed, "boosting": boosting,
			"rcs_active": rcs_active, "moving_xy": moving_xy,
			"damping": snappedf(damping, 0.01), "omega": _integrator.state()["omega"],
			"stage": _stage, "axis": tumble_axis, "idle_spin": _idle_spin_active,
			"lean": [snappedf(rad_to_deg(pitch), 0.1), snappedf(rad_to_deg(yaw), 0.1)]
		})

func _report_stage(speed: float, reference: float, damping: float) -> void:
	var stage := 1
	if drift_armed:
		if current_drift_factor >= 0.88 or speed <= reference * 0.1:
			stage = 3
		elif current_drift_factor >= 0.6 or speed < reference * 0.4:
			stage = 2
	if stage != _stage:
		_stage = stage
		VoidraLog.info("TUMBLE", "stabilizer_stage", {
			"stage": stage, "speed": snappedf(speed, 0.01),
			"reference": snappedf(reference, 0.01),
			"drift": snappedf(current_drift_factor, 0.01),
			"damping": snappedf(damping, 0.01),
			"authority": snappedf(1.0 - current_drift_factor, 0.01)
		})

## Tranco visual no casco após um impacto. O nó Ship/câmera/mira NÃO giram;
## o RCS amortecedor logo devolve o casco ao horizonte (estilo arcade).
func apply_impact_torque(impulse: Vector3, point: Vector3, mass_kg: float) -> void:
	if not _integrator:
		return
	var lever := point - global_position
	var torque := lever.cross(impulse)
	var gain := 0.25 / maxf(mass_kg, 0.001)
	_integrator.omega += Vector3(
		torque.x / inertia.x, torque.y / inertia.y, torque.z / inertia.z
	) * gain
	VoidraLog.debug("TUMBLE", "ship_impact_torque", {
		"torque": torque, "omega": _integrator.state()["omega"], "mass": mass_kg
	})

func disarm_drift() -> void:
	var was_active := drift_armed or _drift_eligible or current_drift_factor > 0.0
	drift_armed = false
	_drift_eligible = false
	_xy_idle_timer = 0.0
	current_drift_factor = 0.0
	if was_active:
		VoidraLog.info("TUMBLE", "drift_disarmed", {"reason": "boost_pressed"})

func get_tumble_state() -> Dictionary:
	var s := _integrator.state() if _integrator else {}
	s["drift"] = snappedf(current_drift_factor, 0.01)
	s["damping"] = snappedf(lerpf(max_angular_damping, 0.0, current_drift_factor), 0.01)
	s["authority"] = snappedf(1.0 - current_drift_factor, 0.01)
	s["stage"] = _stage
	s["axis"] = [tumble_axis.x, tumble_axis.y, tumble_axis.z]
	s["idle_spin"] = _idle_spin_active
	s["idle_spin_speed"] = idle_spin_speed if _idle_spin_active else 0.0
	s["idle_spin_limit"] = snappedf(maxf(
		idle_spin_speed_threshold, _reference_speed() * idle_spin_speed_ratio
	), 0.01)
	s["reference_speed"] = snappedf(_reference_speed(), 0.01)
	s["drift_armed"] = drift_armed
	s["rcs_active"] = _last_rcs_active
	s["lean_deg"] = [
		snappedf(rad_to_deg(_lean_quat.get_euler().x), 0.1),
		snappedf(rad_to_deg(_lean_quat.get_euler().y), 0.1)
	]
	return s
