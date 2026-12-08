extends CanvasLayer
## Alerta de borda para meteoros que se aproximam. A cena
## (res://scenes/ui/meteor_alert.tscn) declara o Label no editor; este script so
## atualiza visibilidade, texto e posicao a partir de unproject_position().
##
## MVP: posicionado no TOPO CENTRAL (faixa dedicada) para nao sobrepor HUD
## superior direito (SCORE/SPEED/COLLISION/DANGER) nem o radar inferior direito.

const WARN_SECONDS := 3.0

@onready var _label: Label = %MeteorWarning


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
	
	# Área dedicada no TOPO CENTRAL: faixa horizontal centralizada, acima do HUD.
	# Evita sobreposição com StatsPanel (top-right) e ProgressBar (top-center).
	var center_x := size.x * 0.5
	var band_y := 50.0  # faixa fixa no topo, abaixo da ProgressBar (que está em y=20..32)
	
	# Determina direção horizontal relativa ao centro
	var dir_x := screen.x - center_x
	var arrow := "▼"
	if dir_x < -size.x * 0.25:
		arrow = "◀"
	elif dir_x > size.x * 0.25:
		arrow = "▶"
	elif screen.y < size.y * 0.5:
		arrow = "▲"
	
	# Posiciona na faixa central superior
	_label.position = Vector2(center_x - 180.0, band_y)
	_label.text = "%s METEORO %s  %.1fs" % [arrow, str(best.get("variant")), best_eta]
	_label.visible = true
