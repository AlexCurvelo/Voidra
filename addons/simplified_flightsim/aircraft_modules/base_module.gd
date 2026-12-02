## Subconjunto vendido de Simplified Flight Simulation (fbcosentino, MIT).
## Apenas a base dos modulos usados pelo Voidra; ver NOTICE.md.
class_name AircraftModule
extends Node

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
