extends SceneTree

## Teste: confere se o cinturão cobre a grade do jogo com margem 1,5x e
## se ele começa no horizonte (face da frente em spawn_distance).
## Rodar: godot --headless --path . --script res://test/asteroid_belt_check.gd

func _initialize() -> void:
	var packed: PackedScene = load("res://scenes/gameplay/asteroid_test.tscn")
	var root = packed.instantiate()
	# Simula o slider do Inspector: 60 s em vez dos 30 s padrão.
	root.approach_time_s = 60.0
	get_root().add_child(root)
	await process_frame
	await process_frame

	var layer = root.get_node_or_null("CinturaoFundo")
	if layer == null:
		print("RESULT cinturao NAO encontrado")
		quit()
		return

	var min_x: float = 1.0e9
	var max_x: float = -1.0e9
	var min_y: float = 1.0e9
	var max_y: float = -1.0e9
	for v in layer._local_x:
		min_x = minf(min_x, v)
		max_x = maxf(max_x, v)
	for v in layer._local_y:
		min_y = minf(min_y, v)
		max_y = maxf(max_y, v)

	var ok_cob = absf(layer._half_w - 864.0 * 1.5) < 0.01 and absf(layer._half_h - 576.0 * 1.5) < 0.01
	var ok_x = min_x >= -layer._half_w and max_x <= layer._half_w
	var ok_y = min_y >= -layer._half_h and max_y <= layer._half_h
	var ok_horizonte = layer.z_near <= -root.spawn_distance
	var ok_tempo = absf(root.approach_speed - root.spawn_distance / root.approach_time_s) < 0.01
	var ok_mesma_vel = absf(layer.scroll_speed - root.approach_speed) < 0.01
	print("RESULT largura=", layer._half_w * 2.0, " altura=", layer._half_h * 2.0,
		" cobre_grade_1_5x=", ok_cob, " x_dentro=", ok_x, " y_dentro=", ok_y,
		" comeca_no_horizonte=", ok_horizonte,
		" velocidade_por_tempo=", ok_tempo, " cinturao_na_mesma_vel=", ok_mesma_vel,
		" tempo_s=", root.approach_time_s, " velocidade=", snappedf(root.approach_speed, 0.01))
	quit()
