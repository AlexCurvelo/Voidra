## Subconjunto vendido de Simplified Flight Simulation (fbcosentino, MIT).
## Versao Node3D da base dos modulos; ver NOTICE.md.
class_name AircraftModuleSpatial
extends Node3D

@export var ReceiveInput: bool = false
@export var ProcessPhysics: bool = false
@export var ProcessRender: bool = false
@export var ModuleType: String = ""
@export var ModuleTags: Array = []
@export var UsesEnergy: bool = false
@export var EnergyType: String = "fuel"

var aircraft = null

func setup(aircraft_node):
	aircraft = aircraft_node
