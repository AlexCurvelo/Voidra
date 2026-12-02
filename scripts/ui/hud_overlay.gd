extends CanvasLayer
class_name VoidraHUD
## Single HUD for Voidra: stats, gem, maneuvers, minimap, progress and vignette.
## Created at runtime by VehicleController (scripts/vehicle/vehicle_controller.gd).

const PROGRESS_DISTANCE := 500.0  ## 5 checkpoints of 100 = 100% of the run.
const MAX_MANEUVERS := 6

var controller = null

var _run_time := 0.0
var _max_speed := 0.0
var _prev_speed := 0.0
var _maneuvers: Array[String] = []
var _flash := 0.0
var _last_meter := 0.0

var _root: Control
var _stats: VBoxContainer
var _speed_lbl: Label
var _maxspeed_lbl: Label
var _dist_lbl: Label
var _run_lbl: Label
var _score_lbl: Label
var _collision_lbl: Label
var _stage_lbl: Label
var _mult_lbl: Label
var _danger_lbl: Label
var _gem: ColorRect
var _maneuver_list: VBoxContainer
var _minimap = null
var _progress: ProgressBar
var _vignette: TextureRect
var _status_lbl: Label


func configure(c) -> void:
	controller = c


func _ready() -> void:
	layer = 15
	_build_ui()
	if not Globals.checkpoint_reached.is_connected(_on_checkpoint):
		Globals.checkpoint_reached.connect(_on_checkpoint)
	if not Globals.player_died.is_connected(_on_player_died):
		Globals.player_died.connect(_on_player_died)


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
	_flash = maxf(_flash - delta * 2.0, 0.0)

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
	_gem.color = Color(0.2, 1.0, 0.35).lerp(Color(1.0, 0.15, 0.1), t)
	_vignette.modulate.a = clampf(t * 0.45 + _flash * 0.45, 0.0, 0.7)

	_progress.value = minf(total, PROGRESS_DISTANCE)

	_status_lbl.visible = not alive
	_status_lbl.text = "REINICIANDO"
	_minimap.queue_redraw()


func _format_time(t: float) -> String:
	var seconds := int(t)
	return "%02d:%02d" % [seconds / 60, seconds % 60]


func _push_maneuver(text: String) -> void:
	_maneuvers.push_front(text)
	while _maneuvers.size() > MAX_MANEUVERS:
		_maneuvers.pop_back()
	_rebuild_maneuvers()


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


func _build_ui() -> void:
	_root = Control.new()
	_root.name = "OverlayRoot"
	_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_root)

	# Edge-only vignette (radial gradient: transparent center, red rim).
	_vignette = TextureRect.new()
	_vignette.name = "Vignette"
	_vignette.set_anchors_preset(Control.PRESET_FULL_RECT)
	_vignette.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_vignette.stretch_mode = TextureRect.STRETCH_SCALE
	_vignette.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var grad := Gradient.new()
	grad.offsets = PackedFloat32Array([0.0, 0.55, 1.0])
	grad.colors = PackedColorArray([
		Color(0.8, 0.05, 0.05, 0.0),
		Color(0.8, 0.05, 0.05, 0.0),
		Color(0.8, 0.05, 0.05, 1.0),
	])
	var grad_tex := GradientTexture2D.new()
	grad_tex.gradient = grad
	grad_tex.width = 256
	grad_tex.height = 256
	grad_tex.fill = GradientTexture2D.FILL_RADIAL
	grad_tex.fill_from = Vector2(0.5, 0.5)
	grad_tex.fill_to = Vector2(1.0, 0.5)
	_vignette.texture = grad_tex
	_vignette.modulate = Color(1.0, 1.0, 1.0, 0.0)
	_root.add_child(_vignette)

	# Stats panel (top right).
	var panel := _make_panel()
	panel.anchor_left = 1.0
	panel.anchor_right = 1.0
	panel.offset_left = -266.0
	panel.offset_right = -16.0
	panel.offset_top = 16.0
	panel.offset_bottom = 40.0
	_root.add_child(panel)

	_stats = VBoxContainer.new()
	_stats.add_theme_constant_override("separation", 2)
	panel.add_child(_stats)

	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 8)
	_stats.add_child(head)

	_gem = ColorRect.new()
	_gem.name = "Gem"
	_gem.custom_minimum_size = Vector2(14.0, 14.0)
	_gem.color = Color(0.2, 1.0, 0.35)
	_gem.mouse_filter = Control.MOUSE_FILTER_IGNORE
	head.add_child(_gem)

	_mult_lbl = _make_label("MULT ×1", 14, Color(0.75, 0.95, 1.0))
	head.add_child(_mult_lbl)

	_stage_lbl = _make_label("STAGE 01 / 05", 12, Color(0.55, 0.85, 1.0))
	head.add_child(_stage_lbl)

	_speed_lbl = _make_label("SPEED   0.0", 13, Color(0.85, 0.98, 1.0))
	_stats.add_child(_speed_lbl)
	_maxspeed_lbl = _make_label("MAX     0.0", 13, Color(0.6, 0.85, 1.0))
	_stats.add_child(_maxspeed_lbl)
	_dist_lbl = _make_label("DIST      0.0 m", 13, Color(0.6, 0.85, 1.0))
	_stats.add_child(_dist_lbl)

	_run_lbl = _make_label("RUN   00:00", 13, Color(0.6, 0.85, 1.0))
	_stats.add_child(_run_lbl)
	_score_lbl = _make_label("SCORE 000000", 13, Color(0.6, 0.85, 1.0))
	_stats.add_child(_score_lbl)
	_collision_lbl = _make_label("COLLISION 000 / 100", 12, Color(0.9, 0.55, 0.45))
	_stats.add_child(_collision_lbl)
	_danger_lbl = _make_label("DANGER 000", 12, Color(1.0, 0.6, 0.2))
	_stats.add_child(_danger_lbl)

	# Progress toward the 5th checkpoint (100% of the run).
	_progress = ProgressBar.new()
	_progress.name = "Progress"
	_progress.anchor_left = 0.5
	_progress.anchor_right = 0.5
	_progress.offset_left = -250.0
	_progress.offset_right = 250.0
	_progress.offset_top = 20.0
	_progress.offset_bottom = 32.0
	_progress.max_value = PROGRESS_DISTANCE
	_progress.value = 0.0
	_progress.show_percentage = false
	_progress.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var bg := StyleBoxFlat.new()
	bg.bg_color = Color(0.02, 0.04, 0.08, 0.7)
	bg.border_color = Color(0.2, 0.85, 1.0, 0.5)
	bg.set_border_width_all(1)
	_progress.add_theme_stylebox_override("background", bg)
	var fill := StyleBoxFlat.new()
	fill.bg_color = Color(0.2, 0.85, 1.0, 0.8)
	_progress.add_theme_stylebox_override("fill", fill)
	_root.add_child(_progress)

	# Minimap (bottom right).
	_minimap = Minimap.new()
	_minimap.name = "Minimap"
	_minimap.hud = self
	_minimap.anchor_left = 1.0
	_minimap.anchor_top = 1.0
	_minimap.anchor_right = 1.0
	_minimap.anchor_bottom = 1.0
	_minimap.offset_left = -236.0
	_minimap.offset_top = -236.0
	_minimap.offset_right = -16.0
	_minimap.offset_bottom = -16.0
	_minimap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(_minimap)

	# Maneuver feed (bottom left, newest on top).
	_maneuver_list = VBoxContainer.new()
	_maneuver_list.name = "Maneuvers"
	_maneuver_list.alignment = BoxContainer.ALIGNMENT_END
	_maneuver_list.add_theme_constant_override("separation", 2)
	_maneuver_list.anchor_top = 1.0
	_maneuver_list.anchor_bottom = 1.0
	_maneuver_list.offset_left = 16.0
	_maneuver_list.offset_right = 360.0
	_maneuver_list.offset_top = -196.0
	_maneuver_list.offset_bottom = -16.0
	_root.add_child(_maneuver_list)

	# Restart banner.
	_status_lbl = _make_label("REINICIANDO", 32, Color(1.0, 0.9, 0.85))
	_status_lbl.name = "Status"
	_status_lbl.add_theme_constant_override("outline_size", 10)
	_status_lbl.add_theme_color_override("font_outline_color", Color(0.0, 0.0, 0.0, 0.95))
	_status_lbl.anchor_left = 0.5
	_status_lbl.anchor_right = 0.5
	_status_lbl.anchor_top = 0.5
	_status_lbl.anchor_bottom = 0.5
	_status_lbl.offset_left = -150.0
	_status_lbl.offset_right = 150.0
	_status_lbl.offset_top = -20.0
	_status_lbl.offset_bottom = 20.0
	_status_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_status_lbl.visible = false
	_root.add_child(_status_lbl)


func _make_panel() -> PanelContainer:
	var panel := PanelContainer.new()
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.02, 0.04, 0.08, 0.9)
	style.border_color = Color(0.2, 0.85, 1.0, 0.7)
	style.set_border_width_all(1)
	style.set_corner_radius_all(3)
	style.set_content_margin_all(8)
	panel.add_theme_stylebox_override("panel", style)
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return panel


func _make_label(text: String, font_size: int, color: Color) -> Label:
	var lbl := Label.new()
	lbl.text = text
	lbl.add_theme_font_size_override("font_size", font_size)
	lbl.add_theme_color_override("font_color", color)
	lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return lbl


## Radar-style minimap: ship at center, obstacles and next checkpoint in range.
class Minimap extends Control:
	var hud = null

	func _draw() -> void:
		var center := size * 0.5
		var radius: float = minf(size.x, size.y) * 0.5 - 6.0
		if radius <= 0.0:
			return

		draw_circle(center, radius, Color(0.01, 0.03, 0.06, 0.97))

		var guide := Color(0.2, 0.85, 1.0, 0.22)
		draw_line(center - Vector2(radius, 0.0), center + Vector2(radius, 0.0), guide, 1.0)
		draw_line(center - Vector2(0.0, radius), center + Vector2(0.0, radius), guide, 1.0)
		for i in range(1, 3):
			draw_arc(center, radius * float(i) / 3.0, 0.0, TAU, 48, Color(0.2, 0.85, 1.0, 0.12), 1.0)
		draw_arc(center, radius, 0.0, TAU, 64, Color(0.2, 0.85, 1.0, 0.8), 2.0)

		if hud == null or hud.controller == null:
			return

		var ctrl = hud.controller
		var radar_range: float = 200.0
		if ctrl.has_method("spawn_horizon"):
			radar_range = maxf(200.0, float(ctrl.call("spawn_horizon")))
		elif "obstacle_spawn_ahead" in ctrl:
			radar_range = maxf(200.0, float(ctrl.get("obstacle_spawn_ahead")))
		var scale_px: float = radius / maxf(radar_range, 1.0)

		# Next checkpoint: horizontal ring ahead of the ship.
		var ahead: float = ctrl.next_checkpoint_distance()
		if ahead > 0.0:
			var cy: float = center.y - ahead * scale_px
			if cy >= center.y - radius + 2.0 and cy <= center.y + radius - 2.0:
				var half_w: float = sqrt(maxf(radius * radius - (cy - center.y) * (cy - center.y), 0.0))
				draw_line(
					Vector2(center.x - half_w, cy),
					Vector2(center.x + half_w, cy),
					Color(1.0, 0.85, 0.2, 0.85),
					2.0
				)

		var ship = ctrl.get_node_or_null("Ship")
		var ship_pos: Vector3 = ship.global_position if ship else Vector3.ZERO
		for obs in ctrl.get_tree().get_nodes_in_group("obstacle"):
			if not is_instance_valid(obs) or not (obs is Node3D):
				continue
			if "kind" in obs and str(obs.get("kind")) == "meteor":
				continue
			var rel: Vector3 = obs.global_position - ship_pos
			# Asteroides que já passaram pela nave (atrás) desaparecem do radar
			# quando saem do campo de visão da câmera.
			if rel.z < 0.0:
				var in_view := true
				if ctrl.has_method("_is_in_view"):
					in_view = bool(ctrl.call("_is_in_view", obs))
				if not in_view:
					continue
			# Frente da nave é +Z: no radar isso é para cima (-Y da tela).
			var p := center + Vector2(rel.x, -rel.z) * scale_px
			var to_center := p - center
			var dist := to_center.length()
			if dist > radius - 3.0:
				continue
			var f: float = 0.0
			if ctrl.has_method("lethal_proximity"):
				f = float(ctrl.lethal_proximity(obs.global_position))
			elif bool(obs.get("lethal")):
				f = 1.0
			var c := Color(0.2, 0.45, 1.0, 0.9).lerp(Color(1.0, 0.25, 0.2, 0.95), clampf(f, 0.0, 1.0))
			# Ponto proporcional ao tamanho do asteroide (raio de colisão), cheio.
			var asteroid_radius: float = 0.6
			if "radius" in obs:
				asteroid_radius = float(obs.get("radius"))
			var rdot: float = clampf(asteroid_radius * 1.6, 2.0, 9.0)
			draw_circle(p, rdot, c)

		# Ship: triangle at the center, pointing up (-Z is forward).
		var tri := PackedVector2Array([
			center + Vector2(0.0, -7.0),
			center + Vector2(-5.0, 5.0),
			center + Vector2(5.0, 5.0),
		])
		draw_colored_polygon(tri, Color(0.35, 0.95, 1.0, 1.0))
