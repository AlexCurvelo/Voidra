extends Control
class_name VoidraMinimap
## Radar do HUD: nave no centro, obstáculos letais e o próximo checkpoint em alcance.
## O nó vive em `scenes/ui/hud_overlay.tscn`; este script só desenha.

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
	# Reusa a lista que o controller já montou neste frame (sem nova consulta ao grupo).
	var obstacles: Array = ctrl.frame_obstacles() if ctrl.has_method("frame_obstacles") \
		else ctrl.get_tree().get_nodes_in_group("obstacle")
	var has_proximity: bool = ctrl.has_method("lethal_proximity")
	for node in obstacles:
		var obs := node as Obstacle
		if obs == null:
			continue
		if obs is Meteor:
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
		if has_proximity:
			f = float(ctrl.lethal_proximity(obs.global_position))
		elif obs.lethal:
			f = 1.0
		var c := Color(0.2, 0.45, 1.0, 0.9).lerp(Color(1.0, 0.25, 0.2, 0.95), clampf(f, 0.0, 1.0))
		# Ponto proporcional ao tamanho do asteroide (raio de colisão), cheio.
		var rdot: float = clampf(obs.radius * 1.6, 2.0, 9.0)
		draw_circle(p, rdot, c)

	# Ship: triangle at the center, pointing up (-Z is forward).
	var tri := PackedVector2Array([
		center + Vector2(0.0, -7.0),
		center + Vector2(-5.0, 5.0),
		center + Vector2(5.0, 5.0),
	])
	draw_colored_polygon(tri, Color(0.35, 0.95, 1.0, 1.0))
