extends CanvasLayer
## Alerta de borda para meteoros que se aproximam. Sem HUD legado: cria só um
## Label no CanvasLayer e atualiza com unproject_position() da câmera fixa.

const WARN_SECONDS := 3.0

var _label: Label = null


func _ready() -> void:
	layer = 20
	_label = Label.new()
	_label.name = "MeteorWarning"
	_label.text = ""
	_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_label.add_theme_color_override("font_color", Color(1.0, 0.55, 0.12))
	_label.add_theme_font_size_override("font_size", 22)
	_label.visible = false
	add_child(_label)


func update_alerts(meteors: Array, camera: Camera3D, ship_pos: Vector3) -> void:
	if _label == null or camera == null:
		return
	var best: Node3D = null
	var best_eta := WARN_SECONDS
	for obs in meteors:
		if not is_instance_valid(obs) or obs.velocity.length() < 0.01:
			continue
		var toward: float = (ship_pos - obs.global_position).dot(obs.velocity.normalized())
		if toward <= 0.0:
			continue
		var eta: float = toward / obs.velocity.length()
		if eta < best_eta:
			best_eta = eta
			best = obs
	if best == null:
		_label.visible = false
		return
	var screen := camera.unproject_position(best.global_position)
	var vp := get_viewport()
	var size := vp.get_visible_rect().size if vp else Vector2.ZERO
	var margin := Vector2(120.0, 70.0)
	var pos := Vector2(
		clampf(screen.x, margin.x, maxf(margin.x, size.x - margin.x)),
		clampf(screen.y, margin.y, maxf(margin.y, size.y - margin.y)))
	_label.position = pos - Vector2(160.0, 16.0)
	var arrow := "▼"
	if pos.y < size.y * 0.35:
		arrow = "▲"
	elif screen.x < size.x * 0.35:
		arrow = "◀"
	elif screen.x > size.x * 0.65:
		arrow = "▶"
	_label.text = "%s METEORO %s  %.1fs" % [arrow, str(best.get("variant")), best_eta]
	_label.visible = true
