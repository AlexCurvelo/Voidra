extends SceneTree

## Teste: confere o formato da faixa do cinturão (larga, fina e cruzando o
## horizonte inteiro) e o tempo de chegada configurado no slider.
## Rodar: godot --headless --path . --script res://test/asteroid_belt_check.gd

func _initialize() -> void:
	var packed: PackedScene = load("res://scenes/gameplay/asteroid_test.tscn")
	var root = packed.instantiate()
	# Simula o slider do Inspector: 60 s para chegar.
	root.approach_time_s = 60.0
	get_root().add_child(root)
	await process_frame
	await process_frame

	var layer = root.get_node_or_null("CinturaoFundo")
	if layer == null:
		print("RESULT cinturao NAO encontrado")
		quit()
		return
	# Congela o avanço para medir as posições exatamente como foram sorteadas.
	var vel_cinturao: float = layer.scroll_speed
	layer.scroll_speed = 0.0
	layer._scroll = 0.0
	layer.position.z = 0.0

	# Toda pedra precisa estar dentro dos limites da faixa (com margem da irregularidade).
	var dentro := true
	var perto := 0
	var longe := 0
	var meio_z: float = (layer.z_near + layer.z_far) * 0.5
	for i in range(layer._local_z.size()):
		var h: float = layer._espessura_em(layer._local_x[i], layer._local_z[i])
		if absf(layer._local_x[i]) > layer.half_width + 0.5:
			dentro = false
		if absf(layer._local_y[i] - layer.center_y) > h + 1.0:
			dentro = false
		if layer._local_z[i] > meio_z:
			perto += 1
		else:
			longe += 1

	var largura: float = layer.half_width * 2.0
	var altura_longe: float = layer.half_height_far * 2.0
	var altura_perto: float = layer.half_height_near * 2.0
	# Linha no horizonte (fina) e abre perto para tomar a grade.
	var ok_linha_longe: bool = layer.half_height_far <= 160.0
	var ok_toma_grade: bool = layer.half_height_near >= 864.0 and largura >= 1728.0 * 1.5
	# Densidade: mais pedras no lado perto do que no lado longe.
	var ok_densidade: bool = perto > longe
	# Cruza o horizonte inteiro.
	var meia_tela: float = 1.364 * root.spawn_distance
	var cruza_tela: bool = layer.half_width > meia_tela

	var ok_horizonte: bool = layer.z_near <= -root.spawn_distance
	var ok_tempo: bool = absf(root.approach_speed - (root.spawn_distance + root.spawn_start_extra) / root.approach_time_s) < 0.01
	var ok_mesma_vel: bool = absf(vel_cinturao - root.approach_speed) < 0.01

	# Simula 120 s: céu limpo no início, depois entra no cinturão e o campo continua cheio.
	layer.scroll_speed = vel_cinturao
	for k in range(1200):
		layer._process(0.1)
	var cheias := 0
	var boca: float = layer.recycle_target_z
	for i in range(layer._local_z.size()):
		var zw: float = layer._local_z[i] + layer._scroll
		if zw > boca - 60.0 and zw < -60.0:
			cheias += 1
	var ok_infinito: bool = cheias >= int(layer.instance_count * 0.8)

	print("RESULT largura=", largura, " altura_longe=", altura_longe, " altura_perto=", altura_perto,
		" pedras_dentro_da_faixa=", dentro,
		" linha_no_horizonte=", ok_linha_longe, " toma_grade_perto=", ok_toma_grade,
		" denso_perto_ralo_longe=", ok_densidade, " perto=", perto, " longe=", longe,
		" cruza_tela=", cruza_tela, " comeca_no_horizonte=", ok_horizonte,
		" apos_120s_cheio=", ok_infinito, " pedras_no_campo=", cheias, "/", layer.instance_count,
		" velocidade_por_tempo=", ok_tempo, " cinturao_na_mesma_vel=", ok_mesma_vel,
		" tempo_s=", root.approach_time_s, " velocidade=", snappedf(root.approach_speed, 0.01))
	quit()
