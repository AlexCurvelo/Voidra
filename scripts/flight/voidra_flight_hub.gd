## Host hibrido: modulos Simplified Flight Simulation dentro do Voidra.
## Mantem PathFollow3D, faixas 3x3, spawn por frustum e collision meter.
## O Addon fornece apenas propulsao (Engine) e entradas de direcao (Steering).
##
## Os modulos sao nos da cena (FlightEngine/FlightSteering, declarados no editor
## com PowerFactor/FuelRate/SteeringType/UsesEnergy no Inspector); este script
## so cobre o contrato de init do addon e a ordem de processamento.
extends Node3D
class_name VoidraFlightHub

const SOURCE_ENGINE := 0
const SOURCE_STEERING := 1

## Potência inicial do motor.
@export var initial_power: float = 1.0
## Velocidade mínima como proporção do cruzeiro.
@export var min_speed_ratio: float = 0.35
## Força da “mola” que puxa a nave para a faixa.
@export var lane_spring: float = 180.0
## Amortecimento do movimento lateral (menos balanço).
@export var lane_damping: float = 16.0

@onready var engine: AircraftModule_Engine = %FlightEngine as AircraftModule_Engine
@onready var steering: AircraftModule_Steering = %FlightSteering as AircraftModule_Steering

var _engine_force_local: Vector3 = Vector3.ZERO
var _source: int = SOURCE_ENGINE

func _ready() -> void:
	# O addon usa -Z como frente; a pista do Voidra avanca em +Z.
	rotation.y = PI
	if engine == null or steering == null:
		VoidraLog.warn("FLIGHT", "flight_modules_missing", {
			"engine": engine != null, "steering": steering != null,
			"fallback": "constant_speed"
		})
		return

	# Contrato do addon: setup() apos os filhos existirem, antes de processar.
	engine.setup(self)
	steering.setup(self)
	# Sem audio de motor: ligamos o modulo diretamente (engine_start() espera 1s).
	engine.is_engine_working = true
	engine.engine_set_power(initial_power)
	steering.set_x(0.0)
	steering.set_y(0.0)
	steering.set_z(0.0)

	VoidraLog.info("FLIGHT", "flight_hub_ready", {
		"source": "Simplified Flight Simulation v1.0.1 (subset MIT)",
		"engine_power": engine.current_power,
		"engine_power_factor": engine.PowerFactor,
		"steering": "THRUSTED",
		"min_speed_ratio": min_speed_ratio
	})

func _physics_process(delta: float) -> void:
	if not engine or not steering:
		return
	# Ordem exigida pelo addon:state calculado -> modulos -> forcas aplicadas.
	_engine_force_local = Vector3.ZERO
	_source = SOURCE_ENGINE
	engine.process_physic_frame(delta)
	_source = SOURCE_STEERING
	steering.process_physic_frame(delta)

func request_energy(_energy_type: String, _amount: float) -> bool:
	# Sem combustivel neste modo hibrido: propulsao sempre disponivel.
	return true

func apply_force(force: Vector3, _offset: Vector3) -> void:
	# O Engine aplica forca em coordenadas de mundo; guardamos em local.
	if _source == SOURCE_ENGINE:
		_engine_force_local += global_transform.basis.inverse() * force

func thrust_ratio() -> float:
	if not engine or engine.PowerFactor <= 0.0:
		return 0.0
	return clampf(maxf(0.0, -_engine_force_local.z) / engine.PowerFactor, 0.0, 1.0)

func steer_axes() -> Vector2:
	# x = lateral (yaw / move_left-right), y = vertical (pitch / up-down).
	if not steering:
		return Vector2.ZERO
	return Vector2(steering.axis_y, steering.axis_x)

func set_steer(lateral: float, vertical: float) -> void:
	if not steering:
		return
	steering.set_y(clampf(lateral, -1.0, 1.0))
	steering.set_x(clampf(vertical, -1.0, 1.0))

func set_power(value: float) -> void:
	if not engine:
		return
	var next := clampf(value, 0.0, 1.0)
	if absf(next - engine.current_power) > 0.001:
		engine.engine_set_power(next)

func power_value() -> float:
	return engine.current_power if engine else 1.0
