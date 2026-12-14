extends CanvasLayer
class_name VoidraHUD
## HUD único do Voidra: stats, gema de perigo, manobras, minimapa, progresso e vinheta.
## A árvore estática vive em `scenes/ui/hud_overlay.tscn` (Scene Dock) e é
## acessada por `%NomeUnico`. Este script só preenche valores por frame; o único
## nó criado em runtime é cada linha do feed de manobras (lista dinâmica).

const PROGRESS_DISTANCE := 500.0  ## 5 checkpoints de 100 = 100% da corrida.
const MAX_MANEUVERS := 6

var controller = null

@onready var _vignette: TextureRect = %Vignette
@onready var _gem: ColorRect = %Gem
@onready var _mult_lbl: Label = %Mult
@onready var _stage_lbl: Label = %Stage
@onready var _speed_lbl: Label = %Speed
@onready var _maxspeed_lbl: Label = %MaxSpeed
@onready var _dist_lbl: Label = %Dist
@onready var _run_lbl: Label = %Run
@onready var _score_lbl: Label = %Score
@onready var _collision_lbl: Label = %Collision
@onready var _danger_lbl: Label = %Danger
@onready var _progress: ProgressBar = %Progress
@onready var _minimap: VoidraMinimap = %Minimap
@onready var _maneuver_list: VBoxContainer = %Maneuvers
@onready var _status_lbl: Label = %Status
var _aim_reticle: Control = null
var _aim_reticle_home: Vector2 = Vector2.ZERO

var _run_time := 0.0
var _max_speed := 0.0
var _prev_speed := 0.0
var _maneuvers: Array[String] = []
var _flash := 0.0
var _last_meter := 0.0
## Minimapa redesenhado a ~12 Hz (era 60 Hz, com varredura de todos os obstáculos).
var _minimap_timer: float = 0.0
var _hit_flash: ColorRect = null


func configure(c) -> void:
	controller = c


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_vignette.modulate = Color(1.0, 1.0, 1.0, 0.0)
	_gem.visible = false  # linha verde removida
	_minimap.hud = self
	_aim_reticle = get_node_or_null("%AimReticle") as Control
	if _aim_reticle:
		_aim_reticle_home = _aim_reticle.position
	if not Globals.checkpoint_reached.is_connected(_on_checkpoint):
		Globals.checkpoint_reached.connect(_on_checkpoint)
	if not Globals.player_died.is_connected(_on_player_died):
		Globals.player_died.connect(_on_player_died)
	# Flash de impacto (criado em runtime, sem editar .tscn).
	_hit_flash = ColorRect.new()
	_hit_flash.name = "HitFlash"
	_hit_flash.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hit_flash.anchor_right = 1.0
	_hit_flash.anchor_bottom = 1.0
	_hit_flash.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_hit_flash.grow_vertical = Control.GROW_DIRECTION_BOTH
	_hit_flash.color = Color(1.0, 0.25, 0.1, 0.0)
	add_child(_hit_flash)
	move_child(_hit_flash, 0)


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("pause"):
		get_tree().paused = not get_tree().paused
		_status_lbl.visible = get_tree().paused
		_status_lbl.text = "PAUSADO" if get_tree().paused else ""
		get_viewport().set_input_as_handled()
	elif get_tree().paused and event.is_action_pressed("restart"):
		# Despausa antes de reiniciar para o fluxo normal funcionar.
		get_tree().paused = false
		_status_lbl.visible = false
		_status_lbl.text = ""


func reset() -> void:
	_run_time = 0.0
	_max_speed = 0.0
	_prev_speed = 0.0
	_last_meter = 0.0
	_flash = 0.0
	_maneuvers.clear()
	_rebuild_maneuvers()
	if _vignette:
		_vignette.modulate.a = 0.0


func _process(delta: float) -> void:
	_gem.visible = false  # nunca mostrar linha verde
	if get_tree().paused:
		_status_lbl.visible = true
		_status_lbl.text = "PAUSADO"
		return
	if controller == null:
		_status_lbl.visible = true
		_status_lbl.text = "SEM CONTROLADOR"
		return

	var alive: bool = controller.is_alive()
	if alive:
		_run_time += delta

	var ctrl = controller
	var spd: float = ctrl.flight_speed()
	_max_speed = maxf(_max_speed, spd)

	var trend := "→"
	if spd > _prev_speed + 0.5:
		trend = "↑"
	elif spd < _prev_speed - 0.5:
		trend = "↓"
	_prev_speed = spd

	# Collision: meter rising means an impact happened this frame.
	var meter: float = ctrl.collision_meter_value()
	if meter > _last_meter + 0.01:
		_push_maneuver("IMPACTO")
		_flash = 1.0
	_last_meter = meter
	_flash = maxf(_flash - delta * 2.5, 0.0)

	var total: float = ctrl.total_progress()
	_speed_lbl.text = "SPEED %5.1f %s" % [spd, trend]
	_maxspeed_lbl.text = "MAX   %5.1f" % _max_speed
	_dist_lbl.text = "DIST  %6.1f m" % total
	_run_lbl.text = "RUN   %s" % _format_time(_run_time)
	_score_lbl.text = "SCORE %06d" % Globals.score
	_collision_lbl.text = "COLLISION %03d / 100" % roundi(meter)
	var danger_v: float = 0.0
	if ctrl != null and ctrl.has_method("danger_value"):
		danger_v = float(ctrl.danger_value())
	_danger_lbl.text = "DANGER %03d" % roundi(danger_v)
	_stage_lbl.text = "STAGE %02d / 05" % mini(int(total / 100.0) + 1, 5)
	_mult_lbl.text = "MULT ×%d" % ctrl.current_multiplier()

	var t: float = clampf(meter / 100.0, 0.0, 1.0)
	_gem.visible = false  # linha verde removida
	_gem.color = Color(0.2, 1.0, 0.35).lerp(Color(1.0, 0.15, 0.1), t)
	_vignette.modulate.a = clampf(t * 0.45 + _flash * 0.45, 0.0, 0.7)
	# Flash vermelho na batida (resposta visual clara).
	if _hit_flash:
		_hit_flash.color.a = clampf(_flash * 0.35, 0.0, 0.35)

	_progress.value = minf(total, PROGRESS_DISTANCE)

	_update_aim_reticle()

	_status_lbl.visible = not alive
	_status_lbl.text = "REINICIANDO"
	_minimap_timer += delta
	if _minimap_timer >= 0.08:
		_minimap_timer = 0.0
		_minimap.queue_redraw()


func _update_aim_reticle() -> void:
	if _aim_reticle == null:
		return
	var cam := get_viewport().get_camera_3d()
	if cam and cam.has_method("get_aim_offset") and cam.has_method("is_aim_mode"):
		var offset: Vector2 = cam.call("get_aim_offset")
		var radius := 120.0
		_aim_reticle.position = _aim_reticle_home + offset * radius
		_aim_reticle.visible = bool(cam.call("is_aim_mode")) or offset.length() > 0.01
	else:
		_aim_reticle.visible = false


func _format_time(t: float) -> String:
	var seconds := int(t)
	return "%02d:%02d" % [seconds / 60, seconds % 60]


func _push_maneuver(text: String) -> void:
	_maneuvers.push_front(text)
	while _maneuvers.size() > MAX_MANEUVERS:
		_maneuvers.pop_back()
	_rebuild_maneuvers()


## Lista dinâmica: cada entrada do feed é um nó criado em runtime (por design).
func _rebuild_maneuvers() -> void:
	for child in _maneuver_list.get_children():
		_maneuver_list.remove_child(child)
		child.queue_free()
	for entry in _maneuvers:
		var lbl := _make_label(entry, 13, Color(0.92, 0.97, 1.0))
		lbl.add_theme_constant_override("outline_size", 6)
		lbl.add_theme_color_override("font_outline_color", Color(0.0, 0.0, 0.0, 0.9))
		_maneuver_list.add_child(lbl)


func _on_checkpoint() -> void:
	var mult := 1
	if controller != null:
		mult = controller.current_multiplier()
	_push_maneuver("CHECKPOINT ×%d" % mult)


func _on_player_died() -> void:
	_push_maneuver("FIM DE CORRIDA")


func _make_label(text: String, font_size: int, color: Color) -> Label:
	var lbl := Label.new()
	lbl.text = text
	lbl.add_theme_font_size_override("font_size", font_size)
	lbl.add_theme_color_override("font_color", color)
	lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return lbl
