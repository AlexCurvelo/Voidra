extends ColorRect
class_name RadialBlurOverlay
## Borrão radial em tela cheia, centrado na nave (mais fraco no centro). Só visual.

## Liga/desliga o efeito de borrão radial.
@export var enabled := true
## Força máxima do borrão.
@export var max_strength: float = 0.018
## Velocidade em que o borrão chega no máximo.
@export var speed_reference: float = 120.0
## Suavidade da mudança do borrão.
@export var smooth: float = 2.0
## Área central mais nítida (menos borrão no centro).
@export var sharp_radius: float = 0.12
## Quantidade de amostras do borrão (mais = mais pesado).
@export var samples := 8

var _mat: ShaderMaterial
var _strength: float = 0.0

func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	color = Color(0, 0, 0, 0)
	self_modulate = Color(1, 1, 1, 1)
	set_anchors_preset(Control.PRESET_FULL_RECT)
	size = get_viewport().get_visible_rect().size
	var base_mat := load("res://materials/radial_motion_blur_material.tres") as ShaderMaterial
	_mat = base_mat.duplicate() as ShaderMaterial if base_mat else ShaderMaterial.new()
	if _mat.shader == null:
		_mat.shader = load("res://shaders/radial_motion_blur.gdshader")
	# valores visuais ficam no .tres; aqui só runtime (força/centro)
	_mat.set_shader_parameter("strength", 0.0)
	_mat.set_shader_parameter("center", Vector2(0.5, 0.5))
	material = _mat
	add_to_group("radial_blur_overlay")

func _process(delta: float) -> void:
	if _mat == null:
		return
	if not enabled:
		_mat.set_shader_parameter("strength", 0.0)
		return
	var speed: float = 0.0
	var nodes := get_tree().get_nodes_in_group("vehicle_controller")
	if not nodes.is_empty():
		var n = nodes[0]
		if "_flight_speed" in n:
			speed = float(n.get("_flight_speed"))
	var t: float = clampf(speed / maxf(speed_reference, 0.001), 0.0, 1.0)
	var target: float = max_strength * t
	_strength = lerpf(_strength, target, clampf(delta * smooth, 0.0, 1.0))
	_mat.set_shader_parameter("strength", _strength)
