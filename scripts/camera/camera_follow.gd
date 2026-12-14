extends Camera3D
## Câmera de perseguição (terceira pessoa) do Voidra.
##
## Regra de ouro: a nave fica sempre no mesmo ponto da tela, em qualquer
## velocidade. Para isso a posição X/Z acompanha a nave SEM suavização
## (sem atraso acumulado) e a mira não depende de um ponto solto no espaço:
## ela é calculada por ângulo (`ship_screen_offset_deg`), então o enquadramento
## não muda quando a câmera recua no boost/turbo.
##
## Convenção do Voidra: "frente" é +Z no mundo (spawn, fluxo, arma e IA já usam
## essa base).
const TRACK_FORWARD := Vector3(0.0, 0.0, 1.0)

@export_group("Eixos de Seguimento da Câmera")
## A câmera acompanha a nave no X? (deixe LIGADO: a nave anda até ±1620 u na
## grade 180×180 e, com isso desligado, sai da tela em qualquer troca de faixa.)
@export var follow_x: bool = true
## A câmera acompanha a altura da nave? (ligado = sobe/desce com ela).
@export var follow_y: bool = true
## A câmera acompanha o avanço (Z)? (deixe LIGADO: é o que mantém a nave
## atrás da câmera em qualquer velocidade).
@export var follow_z: bool = true

## Nó da nave que a câmera deve seguir (declarado no editor; ".." = o nó Ship).
@export var ship_path: NodePath = NodePath("..")

@export_group("Enquadramento")
## Distância da câmera atrás da nave no cruzeiro (maior = nave menor na tela).
@export var follow_distance: float = 5.0
## Altura da câmera acima da nave (maior = câmera olhando mais de cima).
@export var follow_height: float = 0.0
## Quantos graus a nave aparece ABAIXO do centro da tela. É o controle de
## centralização: 0 = nave morta no centro; 5–8 = nave um pouco abaixo, com o
## horizonte à mostra (padrão arcade). Vale para cruzeiro, boost e turbo.
@export var ship_screen_offset_deg: float = 6.0

@export_group("Recuo por Estado (só visual)")
## Quanto a câmera recua no boost (u).
@export var boost_z_lag: float = 1.5
## Quanto a câmera recua no turbo (u).
@export var turbo_z_lag: float = 2.5
## Quanto a câmera se aproxima no freio/impacto (u).
@export var brake_z_lag: float = 1.0
## Teto inviolável do recuo (u). 0 = a câmera nunca recua.
## É o parafuso principal: menor = câmera colada na nave.
@export var max_boost_lag: float = 3.0
## Distância mínima entre câmera e nave (u). Trava de segurança: a nave nunca
## chega perto da lente, nem no freio.
@export var min_follow_distance: float = 3.0
## Rapidez com que o recuo acompanha o estado (1/s; maior = responde antes).
@export var lag_response: float = 6.0
## Recuo extra por deriva do casco (u no máximo).
@export var drift_extra_lag: float = 0.5
## Suavidade da altura da câmera (1/s; maior = segue mais rápido).
## Só a altura é suavizada — X e Z são exatos.
@export var camera_follow_smooth: float = 10.0
## Y exato (alinhado com a nave, sem atraso).
@export var camera_y_exact: bool = true

@export_group("Shader da Câmera (Pós-processamento)")
## Ativa o shader de pós-processamento da câmera.
@export var use_camera_shader: bool = true
## Vignette (escurece bordas).
@export var vignette_strength: float = 0.4
@export var vignette_size: float = 0.6
@export var vignette_smoothness: float = 0.4
## Aberração cromática (separa RGB nas bordas).
@export var chromatic_aberration: float = 0.015
@export var chromatic_center: float = 0.5
## Film grain (ruído de filme).
@export var film_grain_strength: float = 0.08
@export var film_grain_size: float = 3.0
## Motion blur (força).
@export var motion_blur_strength: float = 0.0
@export var motion_blur_samples: float = 16.0
## Color grading.
@export var contrast: float = 1.05
@export var saturation: float = 1.1
@export var lift: Color = Color(0.0, 0.0, 0.0, 1.0)
@export var gamma: Color = Color(1.0, 1.0, 1.0, 1.0)
@export var gain: Color = Color(1.0, 1.0, 1.0, 1.0)

@export_group("Balanço Lateral")
## Rapidez com que o balanço volta ao centro (1/s).
@export var sway_return: float = 3.0
## Deslocamento lateral no sentido oposto ao movimento (u).
## 0 = desligado (MVP: mantém horizonte estável para leitura em 0.5s).
@export var opposite_input_sway: float = 0.0

@export_group("Campo de Visão")
## Campo de visão normal (padrão arcade: 75° a 90°).
@export var base_fov: float = 75.0
## Quanto o campo de visão aumenta no boost.
@export var boost_fov_delta: float = 15.0
## Campo de visão no turbo (visão de túnel).
@export var turbo_fov: float = 100.0
## Quanto o campo de visão diminui no freio/impacto.
@export var brake_fov_delta: float = -5.0
## Velocidade com que o campo de visão muda (1/s).
@export var fov_response: float = 1.0
## Distância máxima de visão (far plane). Precisa cobrir o horizonte de spawn.
@export var view_distance: float = 1800.0

@export_group("Estilo NFS (Cinemática)")
## Intensidade do banking inercial (roll/pitch). 0 = desligado; 0.05 = leve; 0.1 = forte.
@export var nfs_banking_intensity: float = 0.12
## Roll máximo em graus nas trocas de faixa (lado que a nave anda).
@export var max_banking_roll_deg: float = 6.0
## Pitch no freio (graus; positivo = câmera mergulha).
@export var brake_pitch_deg: float = 1.5
## Pitch no turbo (graus; positivo = câmera olha para cima).
@export var turbo_pitch_deg: float = 2.0
## Suavização do banking (1/s; maior = mais rápido).
@export var banking_smooth: float = 3.0
## Alongamento base das estrelas (speed lines) no cruzeiro.
## Limitado para não competir com leitura de obstáculos.
@export var speed_line_stretch_base: float = 6.0

@export_group("Impacto e Feedback")
## Rapidez com que o tremor de impacto some (1/s).
@export var shake_decay: float = 6.0

@export_group("Olhar Câmera (Analógico Direito)")
## Zona morta do analógico direito para olhar a câmera (0..1).
@export var camera_look_deadzone: float = 0.2
## Ângulo máximo que a câmera pode olhar para os lados (graus).
## MVP: reduzido para nudge sutil sem atrapalhar leitura.
@export var camera_look_max_yaw_deg: float = 6.0
## Ângulo máximo que a câmera pode olhar para cima/baixo (graus).
## MVP: reduzido para nudge sutil sem atrapalhar leitura.
@export var camera_look_max_pitch_deg: float = 4.0
## Velocidade com que o olhar volta ao centro ao soltar o stick (1/s). 0 = volta instantâneo.
@export var camera_look_return_speed: float = 10.0
## Velocidade com que o olhar acompanha o stick (1/s). 0 = imediato.
@export var camera_look_speed: float = 12.0
## Quando ligado, o RS controla a MIRA (não o nudge da câmera). Usar no modo armas.
@export var aim_mode: bool = false

var _ship: Node3D = null
## Casco da nave (cache: era buscado por nome e convertido em Dicionário a cada frame).
var _hull: Node = null
var _vehicle: Node = null
var _has_vehicle_state: bool = false
var _z_lag: float = 0.0
var _sky_material: ShaderMaterial = null
var _shake: float = 0.0
var _cam_pos: Vector3 = Vector3.ZERO
var _cam_pos_ready: bool = false
var _sway: Vector3 = Vector3.ZERO
# NFS banking state
var _banking_roll: float = 0.0
var _banking_pitch: float = 0.0
# Camera look (right stick) state
var _look_yaw: float = 0.0
var _look_pitch: float = 0.0
# Aim (right stick in aim mode)
var _aim_x: float = 0.0
var _aim_y: float = 0.0

## Chamado pela colisão: sacolejo posicional, sem rotação da câmera.
func add_shake(strength: float) -> void:
	_shake = maxf(_shake, clampf(strength, 0.0, 2.0))

## Fase inicial: antes de seguir a nave, a câmera faz um lerp suave olhando
## para ela. Depois que chega perto, entra no modo de seguimento normal.
@export_group("Acomodação Inicial")
## Rapidez com que a câmera se aproxima da nave no início (1/s).
@export var follow_init_smooth: float = 4.0
## Distância mínima para considerar que a câmera "chegou" e pode seguir.
@export var follow_init_threshold: float = 0.3
## Tempo máximo da fase de acomodação (s). MVP: reduzido para 0.35 s
## para não bloquear recuo/FOV no arranque em boost/turbo.
@export var follow_init_max_time: float = 0.35

var _init_timer: float = 0.0
var _init_done: bool = false

func _ready() -> void:
	far = view_distance
	fov = base_fov
	# Ship declarado por NodePath no editor — sem get_parent().
	_ship = get_node_or_null(ship_path) as Node3D
	_apply_saved_settings()
	# Começa na fase de acomodação: olha para a nave antes de segui-la.
	_init_done = false
	_init_timer = 0.0
	if not follow_x:
		VoidraLog.warn("CAMERA", "follow_x_disabled", {
			"aviso": "nave sai da tela em trocas de faixa",
			"fallback": "nave fixa em X"
		})
	if not follow_z:
		VoidraLog.warn("CAMERA", "follow_z_disabled", {
			"aviso": "nave pode sair do enquadramento em velocidade alta",
			"fallback": "camera fixa em Z"
		})
	VoidraLog.info("CAMERA", "camera_ready", {
		"far": far, "follow_distance": follow_distance,
		"follow_height": follow_height,
		"ship_screen_offset_deg": ship_screen_offset_deg,
		"follow_x": follow_x, "follow_y": follow_y, "follow_z": follow_z,
		"base_fov": base_fov, "boost_fov_delta": boost_fov_delta,
		"turbo_fov": turbo_fov, "brake_fov_delta": brake_fov_delta,
		"boost_z_lag": boost_z_lag, "turbo_z_lag": turbo_z_lag,
		"brake_z_lag": brake_z_lag, "max_boost_lag": max_boost_lag,
		"min_follow_distance": min_follow_distance
	})
	# Localiza o material do céu para injetar o efeito de speed lines.
	call_deferred("_find_sky_material")
	if use_camera_shader:
		call_deferred("_setup_camera_shader")

## Call down: o VehicleController entrega a si mesmo e o nó Ship.
func configure_from_vehicle(vehicle: Node, ship: Node3D = null) -> void:
	_vehicle = vehicle
	if ship != null:
		_ship = ship
	_hull = null
	# O Follower expõe _boosting/_braking/_stun_timer (variáveis do controller).
	_has_vehicle_state = _vehicle != null and _vehicle.get("_boosting") != null

func _find_sky_material() -> void:
	var env_nodes := get_tree().root.find_children("*", "WorldEnvironment", true, false)
	for node in env_nodes:
		var env: Environment = (node as WorldEnvironment).environment
		if env and env.sky and env.sky.sky_material is ShaderMaterial:
			_sky_material = env.sky.sky_material
			break
	VoidraLog.info("CAMERA", "sky_material_found", {"found": _sky_material != null})

func _setup_camera_shader() -> void:
	# CompositorEffect só funciona com renderer real (não headless dummy).
	if RenderingServer.get_rendering_device() == null:
		VoidraLog.info("CAMERA", "camera_shader_skipped", {"reason": "headless_dummy_renderer"})
		return
	
	var shader = preload("res://shaders/camera_post.gdshader")
	var material = ShaderMaterial.new()
	material.shader = shader
	material.set_shader_parameter("vignette_strength", vignette_strength)
	material.set_shader_parameter("vignette_size", vignette_size)
	material.set_shader_parameter("vignette_smoothness", vignette_smoothness)
	material.set_shader_parameter("chromatic_aberration", chromatic_aberration)
	material.set_shader_parameter("chromatic_center", chromatic_center)
	material.set_shader_parameter("film_grain_strength", film_grain_strength)
	material.set_shader_parameter("film_grain_size", film_grain_size)
	material.set_shader_parameter("motion_blur_strength", motion_blur_strength)
	material.set_shader_parameter("motion_blur_samples", motion_blur_samples)
	material.set_shader_parameter("contrast", contrast)
	material.set_shader_parameter("saturation", saturation)
	material.set_shader_parameter("lift", lift)
	material.set_shader_parameter("gamma", gamma)
	material.set_shader_parameter("gain", gain)
	
	var compositor = CompositorEffect.new()
	compositor.material = material
	self.compositor_effect = compositor
	
	VoidraLog.info("CAMERA", "camera_shader_applied", {"enabled": true})

func _process(delta: float) -> void:
	if not _ship:
		VoidraLog.trace("CAMERA", "camera_frame_skipped", {"reason": "no_ship"})
		return
	# Lê o estado uma vez por frame (o controller roda antes, no mesmo frame).
	if _vehicle != null and not _has_vehicle_state:
		_has_vehicle_state = _vehicle.get("_boosting") != null
	var boosting := _has_vehicle_state and bool(_vehicle.get("_boosting"))
	var braking := _has_vehicle_state and bool(_vehicle.get("_braking"))
	var stun_value: Variant = _vehicle.get("_stun_timer") if _has_vehicle_state else null
	var stunned := stun_value != null and float(stun_value) > 0.0
	var turbo_active := _has_vehicle_state and bool(_vehicle.get("_turbo_active"))
	# Deriva (drift): lê a propriedade do casco (Hull) — sem Dicionário por frame.
	var drift_factor := 0.0
	if (_hull == null or not is_instance_valid(_hull)) and _ship != null:
		_hull = _ship.get_node_or_null("Hull")
	if _hull != null and is_instance_valid(_hull) and "current_drift_factor" in _hull:
		var drift_value: Variant = _hull.get("current_drift_factor")
		if drift_value != null:
			drift_factor = float(drift_value)

	var ship_pos := _ship.global_position

	# --- Fase inicial: acomodação. A câmera faz lerp suave olhando para a
	# --- nave antes de começar a segui-la normalmente.
	if not _init_done:
		var max_back := follow_distance + max_boost_lag
		var back := clampf(follow_distance,
			minf(min_follow_distance, max_back), max_back)
		var desired_pos := ship_pos - TRACK_FORWARD * back \
			+ Vector3(0.0, follow_height, 0.0)
		# Lerp suave em direção à posição alvo (sem balanço nem banking aqui).
		_cam_pos = _cam_pos.lerp(desired_pos,
			1.0 - exp(-follow_init_smooth * delta))
		global_position = _cam_pos
		# Olha diretamente para a nave durante a acomodação.
		look_at(ship_pos, Vector3.UP)
		# Aplica FOV e recuo já na fase inicial (não bloqueia feedback visual).
		# Recuo suave respeitando teto.
		var target_lag := 0.0
		if boosting:
			target_lag = boost_z_lag
		if turbo_active:
			target_lag = maxf(target_lag, turbo_z_lag)
		if braking or stunned:
			target_lag = -brake_z_lag
		if drift_factor > 0.1:
			target_lag += drift_factor * drift_extra_lag
		var lag_cap := maxf(max_boost_lag, 0.0)
		target_lag = clampf(target_lag, -brake_z_lag, lag_cap)
		_z_lag = lerpf(_z_lag, target_lag, 1.0 - exp(-lag_response * delta))
		_z_lag = clampf(_z_lag, -brake_z_lag, lag_cap)
		# FOV dinâmico já ativo.
		var target_fov := base_fov
		if turbo_active:
			target_fov = turbo_fov
		elif boosting:
			target_fov += boost_fov_delta
		elif braking or stunned:
			target_fov += brake_fov_delta
		fov = lerpf(fov, target_fov, 1.0 - exp(-fov_response * delta))
		# Avança o temporizador e verifica se já chegou.
		_init_timer += delta
		var close_enough := (_cam_pos - ship_pos).distance_to(
			desired_pos) < follow_init_threshold
		var time_up := follow_init_max_time > 0.0 and _init_timer >= follow_init_max_time
		if close_enough or time_up:
			_init_done = true
			_cam_pos_ready = true
			VoidraLog.info("CAMERA", "camera_init_done", {
				"timer": snappedf(_init_timer, 0.01),
				"reason": "close_enough" if close_enough else "time_up"
			})

	# --- Analógico direito (RS): câmera no voo, mira no modo armas ---
	# Proporcional: stick leve = mexe pouco, stick no fundo = máximo.
	var rs_x := 0.0
	var rs_y := 0.0
	if InputMap.has_action("camera_look_right"):
		rs_x = Input.get_action_strength("camera_look_right") - Input.get_action_strength("camera_look_left")
		rs_y = Input.get_action_strength("camera_look_down") - Input.get_action_strength("camera_look_up")
	rs_x = _look_deadzone(rs_x)
	rs_y = _look_deadzone(rs_y)
	if InputMap.has_action("camera_recenter") and Input.is_action_just_pressed("camera_recenter"):
		_look_yaw = 0.0
		_look_pitch = 0.0
		_aim_x = 0.0
		_aim_y = 0.0

	if aim_mode:
		# Contexto mira: RS move a mira; câmera volta suavemente ao centro.
		_aim_x = rs_x
		_aim_y = rs_y
		_look_yaw = lerpf(_look_yaw, 0.0, 1.0 - exp(-maxf(camera_look_return_speed, 10.0) * delta))
		_look_pitch = lerpf(_look_pitch, 0.0, 1.0 - exp(-maxf(camera_look_return_speed, 10.0) * delta))
	else:
		# Contexto voo: RS move o nudge da câmera.
		_aim_x = 0.0
		_aim_y = 0.0
		var target_look_yaw := rs_x * deg_to_rad(camera_look_max_yaw_deg)
		var target_look_pitch := rs_y * deg_to_rad(camera_look_max_pitch_deg)
		if absf(rs_x) < 0.001 and absf(rs_y) < 0.001:
			# Soltou o stick: volta ao centro.
			if camera_look_return_speed <= 0.0:
				_look_yaw = 0.0
				_look_pitch = 0.0
			else:
				var rt := 1.0 - exp(-camera_look_return_speed * delta)
				_look_yaw = lerpf(_look_yaw, 0.0, rt)
				_look_pitch = lerpf(_look_pitch, 0.0, rt)
		else:
			# Segurando o stick: acompanha.
			if camera_look_speed <= 0.0:
				_look_yaw = target_look_yaw
				_look_pitch = target_look_pitch
			else:
				var st := 1.0 - exp(-camera_look_speed * delta)
				_look_yaw = lerpf(_look_yaw, target_look_yaw, st)
				_look_pitch = lerpf(_look_pitch, target_look_pitch, st)

	# --- Recuo desejado (só visual) ---
	var target_lag := 0.0
	if boosting:
		target_lag = boost_z_lag
	if turbo_active:
		target_lag = maxf(target_lag, turbo_z_lag)
	if braking or stunned:
		target_lag = -brake_z_lag
	if drift_factor > 0.1:
		target_lag += drift_factor * drift_extra_lag
	var lag_cap := maxf(max_boost_lag, 0.0)
	target_lag = clampf(target_lag, -brake_z_lag, lag_cap)
	# Amortecimento exponencial único: suave, sem saltos entre estados.
	_z_lag = lerpf(_z_lag, target_lag, 1.0 - exp(-lag_response * delta))
	_z_lag = clampf(_z_lag, -brake_z_lag, lag_cap)

	# --- Balanço lateral (oposto ao movimento) ---
	_sway = _sway.lerp(_opposite_input_dir() * opposite_input_sway,
		1.0 - exp(-sway_return * delta))

	# --- NFS banking: roll inercial + pitch de freio/turbo ---
	# MVP: desligado (nfs_banking_intensity = 0.0) para leitura estável (Pilar 1).
	# Roll reage à velocidade lateral (colisão) E ao input direto do jogador,
	# já que troca de faixa é instantânea (teleporte) e não gera _vel_x.
	var lat_vel_norm := 0.0
	if _vehicle != null and _vehicle.get("_vel_x") != null:
		var cap := float(_vehicle.get("_maneuver_speed")) if _vehicle.get("_maneuver_speed") != null else 20.0
		if cap > 0.001:
			lat_vel_norm = clampf(float(_vehicle.get("_vel_x")) / cap, -1.0, 1.0)  # inclina PARA O LADO que a nave anda

	# Input direto: inclina enquanto o jogador segura esquerda/direita
	var input_roll := 0.0
	if Input.is_action_pressed("move_right"):
		input_roll = 1.0
	elif Input.is_action_pressed("move_left"):
		input_roll = -1.0

	# Usa o maior dos dois (velocidade lateral ou input direto), mantendo o sinal
	var banking_norm := lat_vel_norm
	if absf(input_roll) > absf(lat_vel_norm):
		banking_norm = input_roll
	banking_norm = clampf(banking_norm, -1.0, 1.0)

	var target_roll := banking_norm * deg_to_rad(max_banking_roll_deg) * nfs_banking_intensity
	var target_pitch := 0.0
	if braking or stunned:
		target_pitch = deg_to_rad(brake_pitch_deg)
	elif turbo_active:
		target_pitch = -deg_to_rad(turbo_pitch_deg)
	# Só interpola se intensity > 0 (evita custo e drift residual quando desligado)
	if nfs_banking_intensity > 0.0:
		_banking_roll = lerpf(_banking_roll, target_roll, 1.0 - exp(-banking_smooth * delta))
		_banking_pitch = lerpf(_banking_pitch, target_pitch, 1.0 - exp(-banking_smooth * delta))
	else:
		_banking_roll = 0.0
		_banking_pitch = 0.0

	# --- Posição: X/Z exatos, Y suavizado ---
	var max_back := follow_distance + lag_cap
	var back := clampf(follow_distance + _z_lag,
		minf(min_follow_distance, max_back), max_back)
	var desired_pos := ship_pos - TRACK_FORWARD * back \
		+ Vector3(0.0, follow_height, 0.0) + _sway
	# Nudge de olhar (RS): desloca a câmera um pouco, mas look_at mantém a mira na nave.
	desired_pos.x += _look_yaw * follow_distance * 0.5
	desired_pos.y += -_look_pitch * follow_distance * 0.3
	if not _cam_pos_ready:
		_cam_pos = desired_pos
		_cam_pos_ready = true
	if not follow_x:
		desired_pos.x = _cam_pos.x
	if not follow_y:
		desired_pos.y = _cam_pos.y
	if not follow_z:
		desired_pos.z = _cam_pos.z
	# X/Z exatos (nave nunca foge da tela), Y exato ou suavizado.
	_cam_pos.x = desired_pos.x
	_cam_pos.z = desired_pos.z
	if camera_y_exact:
		_cam_pos.y = desired_pos.y
	else:
		_cam_pos.y = lerpf(_cam_pos.y, desired_pos.y, 1.0 - exp(-camera_follow_smooth * delta))
		var max_y_gap := 2.0
		_cam_pos.y = clampf(_cam_pos.y, desired_pos.y - max_y_gap, desired_pos.y + max_y_gap)
	global_position = _cam_pos

	# --- Mira por ângulo de tela (horizonte estável) ---
	var dy := _cam_pos.y - ship_pos.y
	var down_angle := atan2(dy, maxf(back, 0.001))
	var view_pitch := down_angle - deg_to_rad(ship_screen_offset_deg)
	var view_forward := Vector3(0.0, -sin(view_pitch), cos(view_pitch))
	look_at(_cam_pos + view_forward, Vector3.UP)

	# NFS: roll/pitch inercial aplicados DEPOIS do look_at — a mira continua
	# na nave, só a imagem inclina (efeito "força G").
	if _banking_roll != 0.0 or _banking_pitch != 0.0:
		rotate_object_local(Vector3(0, 0, 1), _banking_roll)
		rotate_object_local(Vector3(1, 0, 0), _banking_pitch)

	# Feedback de impacto: jitter posicional, orientação intacta.
	if _shake > 0.001:
		global_position += Vector3(
			randf_range(-1.0, 1.0), randf_range(-1.0, 1.0), randf_range(-0.4, 0.4)
		) * _shake
		_shake = maxf(0.0, _shake - shake_decay * delta)

	# --- Speed lines no céu (proporcional à velocidade real) ---
	# Limitado para não competir com leitura de obstáculos (Pilar 1).
	# MVP: intensity teto 0.75, stretch teto 15.0.
	if _sky_material is ShaderMaterial:
		var sm := _sky_material as ShaderMaterial
		var fs2: float = float(_vehicle.get("_flight_speed")) if _has_vehicle_state else 0.0
		var cruise2: float = float(_vehicle.get("speed")) if _has_vehicle_state else 20.0
		var boost_ratio2: float = float(_vehicle.get("boost_speed_ratio")) if _has_vehicle_state else 30.0
		var turbo_active2 := _has_vehicle_state and bool(_vehicle.get("_turbo_active"))
		var turbo_mult2 := float(_vehicle.get("_turbo_multiplier")) if _has_vehicle_state else 1.0
		var max_speed2 := maxf(cruise2 * boost_ratio2, 0.001)
		var intensity := clampf(fs2 / max_speed2, 0.0, 0.75)  # teto 0.75 no gameplay normal
		if turbo_active2:
			intensity = clampf(intensity * (1.0 + (turbo_mult2 - 1.0) * 0.25), 0.0, 1.0)
		sm.set_shader_parameter("speed_lines", intensity)
		var stretch := speed_line_stretch_base
		if turbo_active2:
			stretch = speed_line_stretch_base + (turbo_mult2 - 1.0) * 2.0
		stretch = clampf(stretch, 0.0, 15.0)  # teto 15.0 para não virar ruído visual
		sm.set_shader_parameter("speed_line_stretch", stretch)

	# --- FOV dinâmico (3 patamares + turbo) ---
	var target_fov := base_fov
	if turbo_active:
		target_fov = turbo_fov
	elif boosting:
		target_fov += boost_fov_delta
	elif braking or stunned:
		target_fov += brake_fov_delta
	fov = lerpf(fov, target_fov, 1.0 - exp(-fov_response * delta))

	if VoidraLog.is_enabled(VoidraLog.LEVEL_TRACE, "CAMERA"):
		var speed_lines_val := 0.0
		if _sky_material is ShaderMaterial:
			speed_lines_val = float((_sky_material as ShaderMaterial).get_shader_parameter("speed_lines"))
		VoidraLog.trace("CAMERA", "camera_frame", {
			"position": global_position, "ship": ship_pos,
			"back": snappedf(back, 0.01), "z_lag": snappedf(_z_lag, 0.01),
			"screen_offset_deg": ship_screen_offset_deg,
			"far": far, "fov": snappedf(fov, 0.01),
			"boost": boosting, "brake": braking, "stun": stunned,
			"speed_lines": snappedf(speed_lines_val, 0.01),
			"coasting": _has_vehicle_state and bool(_vehicle.get("_coasting"))
		})

## Direção oposta ao input da nave (X/Y). Usa velocidade lateral ou lê InputMap.
## Retorna ZERO se opposite_input_sway = 0 (MVP: desligado para leitura estável).
func _opposite_input_dir() -> Vector3:
	if opposite_input_sway <= 0.0:
		return Vector3.ZERO
	var dx := 0.0
	var dy := 0.0

	# 1) Velocidade lateral do veículo (colisão/deriva)
	var vel_dx := 0.0
	var vel_dy := 0.0
	if _vehicle != null:
		vel_dx = -float(_vehicle.get("_vel_x")) if _vehicle.get("_vel_x") != null else 0.0
		vel_dy = -float(_vehicle.get("_vel_y")) if _vehicle.get("_vel_y") != null else 0.0
		var cap := float(_vehicle.get("_maneuver_speed")) if _vehicle.get("_maneuver_speed") != null else 20.0
		if cap <= 0.001:
			cap = 20.0
		vel_dx = clampf(vel_dx / cap, -1.0, 1.0)
		vel_dy = clampf(vel_dy / cap, -1.0, 1.0)

	# 2) Input direto do jogador (contrapeso quando a nave teleporta de faixa)
	var input_dx := 0.0
	var input_dy := 0.0
	if InputMap.has_action("move_left") and Input.is_action_pressed("move_left"):
		input_dx += 1.0   # oposto ao input
	if InputMap.has_action("move_right") and Input.is_action_pressed("move_right"):
		input_dx -= 1.0
	if InputMap.has_action("move_up") and Input.is_action_pressed("move_up"):
		input_dy -= 1.0
	if InputMap.has_action("move_down") and Input.is_action_pressed("move_down"):
		input_dy += 1.0

	# Usa o que tiver maior magnitude (velocidade ou input direto)
	if absf(vel_dx) > absf(input_dx):
		dx = vel_dx
	else:
		dx = input_dx
	if absf(vel_dy) > absf(input_dy):
		dy = vel_dy
	else:
		dy = input_dy

	return Vector3(dx, dy, 0.0)


func _look_deadzone(v: float) -> float:
	## Zona morta do analógico direito (mesma ideia do movimento da nave).
	var a := absf(v)
	if a <= camera_look_deadzone:
		return 0.0
	var span: float = maxf(1.0 - camera_look_deadzone, 0.01)
	return signf(v) * clampf((a - camera_look_deadzone) / span, 0.0, 1.0)


func _apply_saved_settings() -> void:
	## Aplica preferências salvas (user://settings.cfg) se existirem.
	if not Engine.has_singleton("Globals") and get_node_or_null("/root/Globals") == null:
		return
	var g := get_node_or_null("/root/Globals")
	if g == null or not (g.get("settings") is Dictionary):
		return
	var s: Dictionary = g.get("settings")
	if s.has("camera_look_speed"):
		camera_look_speed = float(s["camera_look_speed"])
	if s.has("camera_look_max_yaw_deg"):
		camera_look_max_yaw_deg = float(s["camera_look_max_yaw_deg"])
	if s.has("camera_look_max_pitch_deg"):
		camera_look_max_pitch_deg = float(s["camera_look_max_pitch_deg"])
	if s.has("camera_look_return_speed"):
		camera_look_return_speed = float(s["camera_look_return_speed"])
	if s.has("camera_look_deadzone"):
		camera_look_deadzone = float(s["camera_look_deadzone"])


func get_aim_offset() -> Vector2:
	## Offset de mira do RS (modo armas). x = direita, y = baixo.
	return Vector2(_aim_x, _aim_y)


func is_aim_mode() -> bool:
	return aim_mode
