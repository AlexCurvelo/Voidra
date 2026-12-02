## Modulo Steering do Simplified Flight Simulation (fbcosentino, MIT).
## Copiado de main/addons/simplified_flightsim/aircraft_modules/Steering/Steering.gd.
## Sem alteracoes de comportamento; o Voidra usa THRUSTED e le axis_x/axis_y.
extends AircraftModule
class_name AircraftModule_Steering

signal update_interface(values)

enum SteeringTypes {
	AIR_PASSIVE,
	THRUSTED
}

@export var SteeringType: SteeringTypes = SteeringTypes.AIR_PASSIVE
@export var PowerFactor: float = 1.0
@export var XPointDistance: float = 1.0
@export var YPointDistance: float = 0.5
@export var ZPointDistance: float = 1.0
@export var FuelRate: float = 1.0
@export var UINode: NodePath

@onready var ui_node = get_node_or_null(UINode)

var axis_x = 0.0
var axis_y = 0.0
var axis_z = 0.0
var energy_failed = false

func _ready():
	ProcessPhysics = true
	ModuleType = "steering"
	if ui_node:
		connect("update_interface", Callable(ui_node, "update_interface"))

func setup(aircraft_node):
	aircraft = aircraft_node
	request_update_interface()

func request_update_interface():
	emit_signal("update_interface", {
		"axis_x": axis_x, "axis_y": axis_y, "axis_z": axis_z,
		"energy_failed": energy_failed
	})

func process_physic_frame(delta):
	if not aircraft:
		return
	var fuel_budget
	if axis_z != 0:
		if UsesEnergy:
			fuel_budget = abs(axis_z) * FuelRate * delta
			if not aircraft.request_energy(EnergyType, fuel_budget):
				energy_failed = true
				return
			energy_failed = false
		var force_vector_right = -aircraft.global_transform.basis.y * PowerFactor * axis_z * 0.5
		var force_vector_left = aircraft.global_transform.basis.y * PowerFactor * axis_z * 0.5
		if SteeringType == SteeringTypes.AIR_PASSIVE:
			force_vector_right *= aircraft.AirDensity * aircraft.air_velocity
			force_vector_left *= aircraft.AirDensity * aircraft.air_velocity
		aircraft.apply_force(force_vector_right, aircraft.global_transform.basis.x * ZPointDistance)
		aircraft.apply_force(force_vector_left, -aircraft.global_transform.basis.x * ZPointDistance)
	if axis_x != 0:
		if UsesEnergy:
			fuel_budget = abs(axis_x) * FuelRate * delta
			if not aircraft.request_energy(EnergyType, fuel_budget):
				energy_failed = true
				return
			energy_failed = false
		var force_vector_up = -aircraft.global_transform.basis.y * PowerFactor * axis_x * 0.5
		var force_vector_down = aircraft.global_transform.basis.y * PowerFactor * axis_x * 0.5
		if SteeringType == SteeringTypes.AIR_PASSIVE:
			force_vector_up *= aircraft.AirDensity * aircraft.air_velocity
			force_vector_down *= aircraft.AirDensity * aircraft.air_velocity
		aircraft.apply_force(force_vector_up, aircraft.global_transform.basis.z * XPointDistance)
		aircraft.apply_force(force_vector_down, -aircraft.global_transform.basis.z * XPointDistance)
	if axis_y != 0:
		if UsesEnergy:
			fuel_budget = abs(axis_y) * FuelRate * delta
			if not aircraft.request_energy(EnergyType, fuel_budget):
				energy_failed = true
				return
			energy_failed = false
		var force_vector_rleft = -aircraft.global_transform.basis.x * PowerFactor * axis_y * 0.5
		var force_vector_rright = aircraft.global_transform.basis.x * PowerFactor * axis_y * 0.5
		if SteeringType == SteeringTypes.AIR_PASSIVE:
			force_vector_rleft *= aircraft.AirDensity * aircraft.air_velocity
			force_vector_rright *= aircraft.AirDensity * aircraft.air_velocity
		aircraft.apply_force(force_vector_rleft, -aircraft.global_transform.basis.z * YPointDistance)
		aircraft.apply_force(force_vector_rright, aircraft.global_transform.basis.z * YPointDistance)

func set_x(value: float):
	axis_x = value
	request_update_interface()

func set_y(value: float):
	axis_y = value
	request_update_interface()

func set_z(value: float):
	axis_z = value
	request_update_interface()
