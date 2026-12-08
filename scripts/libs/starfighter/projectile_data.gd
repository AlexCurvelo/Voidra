# projectile_data.gd
# Data classes for projectiles - extracted from Open Star Fighter (MIT)
# Source: https://github.com/teeeece/godot_open_star_fighter

class_name ProjectileData
extends Resource

@export var damage: float = 10.0
@export var speed: float = 100.0
@export var lifetime: float = 2.0
@export var spread_deg: float = 0.0
@export var size: float = 1.0
@export var color: Color = Color.WHITE
@export var trail_enabled: bool = false
@export var trail_color: Color = Color.WHITE
@export var trail_length: float = 10.0
@export var hit_sound: AudioStream
@export var hit_effect: PackedScene


class_name BlasterData
extends ProjectileData

@export var rpm: int = 600
@export var charge_per_shot: float = 10.0
@export var spread_deg: float = 2.0
@export var range: float = 1000.0
@export var projectile_color: Color = Color(0.2, 0.8, 1.0)
@export var trail_color: Color = Color(0.2, 0.8, 1.0, 0.8)
@export var accuracy: float = 1.0

func _init() -> void:
	damage = 10.0
	speed = 500.0
	lifetime = 2.0
	size = 0.5
	color = Color(0.2, 0.8, 1.0)
	spread_deg = 2.0
	trail_enabled = true
	trail_length = 5.0


class_name MissileData
extends ProjectileData

@export var turn_speed: float = 5.0
@export var max_time: float = 15.0
@export var rpm: int = 30
@export var acceleration: float = 50.0
@export var max_speed: float = 200.0
@export var lock_angle_deg: float = 30.0
@export var lock_range: float = 2000.0
@export var lock_time: float = 1.0
@export var proximity_radius: float = 10.0
@export var explosion_radius: float = 20.0
@export var explosion_damage: float = 50.0
@export var trail_enabled: bool = true
@export var trail_color: Color = Color(1.0, 0.5, 0.0, 0.8)
@export var smoke_enabled: bool = true

func _init() -> void:
	damage = 50.0
	speed = 100.0
	lifetime = 15.0
	size = 2.0
	color = Color(1.0, 0.5, 0.0)
	spread_deg = 0.0
	trail_enabled = true
	trail_length = 20.0