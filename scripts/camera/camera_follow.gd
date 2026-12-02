extends Camera3D
## Camera that follows the ship from behind, always looking forward.
## Robust regardless of PathFollow3D orientation.
##
## Convenção do Voidra: "frente" é +Z no mundo (spawn, fluxo, arma e IA já
## usam essa base). Antes a câmera usava -Z e os asteroides nasciam atrás dela.
const TRACK_FORWARD := Vector3(0.0, 0.0, 1.0)

@export var follow_distance: float = 8.0
@export var follow_height: float = 4.0
@export var look_ahead: float = 15.0
@export var view_distance: float = 1800.0  # far plane: cobre o horizonte máximo (1100 + 4 s × 120 = 1580 u)

# Sensação de velocidade sem mexer na leitura dos obstáculos:
# só um deslocamento curto em Z e uma mudança sutil de FOV.
@export var base_fov: float = 75.0
@export var boost_fov_delta: float = 8.0   # 75° → 83° no boost
@export var brake_fov_delta: float = -5.0  # 75° → 70° no freio
@export var fov_response: float = 1.0      # 1/s da interpolação exponencial (mais suave)
@export var boost_z_lag: float = 3.0       # câmera fica até 3,0 m atrás
@export var brake_z_lag: float = 1.0       # câmera chega até 1,0 m mais perto
@export var position_response: float = 1.5 # 1/s da interpolação do deslocamento em Z (mais suave)
## Tranco de impacto: deslocamento curto da câmera, sem mudar a mira/horizonte.
@export var shake_decay: float = 6.0
## Referência declarada no editor (".." = o nó Ship dentro de ship.tscn).
@export var ship_path: NodePath = NodePath("..")

var _ship: Node3D = null
var speed_line_stretch_base: float = 9.0
var _vehicle: Node = null
var _has_vehicle_state: bool = false
var _z_lag: float = 0.0
var _desired_z_lag: float = 0.0
var _sky_material: ShaderMaterial = null
var _shake: float = 0.0

## Chamado pela colisão: sacolejo posicional, sem rotação da câmera.
func add_shake(strength: float) -> void:
	_shake = maxf(_shake, clampf(strength, 0.0, 2.0))

func _ready() -> void:
	# Limita o frustum ao horizonte de spawn (560 u + margem); o default 4000 nunca cullaria.
	far = view_distance
	fov = base_fov
	VoidraLog.info("CAMERA", "camera_ready", {
		"far": far, "follow_distance": follow_distance,
		"follow_height": follow_height, "look_ahead": look_ahead,
		"base_fov": base_fov, "boost_fov_delta": boost_fov_delta,
		"brake_fov_delta": brake_fov_delta, "boost_z_lag": boost_z_lag,
		"brake_z_lag": brake_z_lag, "sky_material_found": _sky_material != null
	})
	# Localiza o material do céu para injetar o efeito de speed lines (após a árvore pronta).
	call_deferred("_find_sky_material")

	# Ship declarado por NodePath no editor — sem get_parent().
	_ship = get_node_or_null(ship_path) as Node3D

## Call down: o VehicleController entrega a si mesmo e o nó Ship.
func configure_from_vehicle(vehicle: Node, ship: Node3D = null) -> void:
	_vehicle = vehicle
	if ship != null:
		_ship = ship
	# Follower expõe _boosting/_braking/_stun_timer.
	_has_vehicle_state = _vehicle != null and _vehicle.get("_boosting") != null

func _find_sky_material() -> void:
	var env_nodes := get_tree().root.find_children("*", "WorldEnvironment", true, false)
	for node in env_nodes:
		var env: Environment = (node as WorldEnvironment).environment
		if env and env.sky and env.sky.sky_material is ShaderMaterial:
			_sky_material = env.sky.sky_material
			break
	VoidraLog.info("CAMERA", "sky_material_found", {"found": _sky_material != null})

func _process(delta: float) -> void:
	if not _ship:
		VoidraLog.trace("CAMERA", "camera_frame_skipped", {"reason": "no_ship"})
		return
	var ship_pos := _ship.global_position
	# Usa a direção de voo do jogo (+Z), não a orientação local do nó Ship.
	var ship_forward := TRACK_FORWARD

	# Boost afasta a câmera (até +1,5 m); freio/estun a aproxima (até 0,5 m).
	# Turbo afasta proporcionalmente ao multiplicador (até +4,5 m no 6x).
	# X/Y acompanham a nave sem atraso: a leitura dos obstáculos continua precisa.
	var boosting := _has_vehicle_state and bool(_vehicle.get("_boosting"))
	var braking := _has_vehicle_state and bool(_vehicle.get("_braking"))
	var stun_value: Variant = _vehicle.get("_stun_timer") if _has_vehicle_state else null
	var stunned := stun_value != null and float(stun_value) > 0.0
	var turbo_active := _has_vehicle_state and bool(_vehicle.get("_turbo_active"))
	# Turbo agora vai direto a 40x; usa o max_multiplier como alvo.
	var turbo_mult := 40.0 if turbo_active else 1.0
	var flight_speed: float = float(_vehicle.get("_flight_speed")) if _has_vehicle_state else 0.0
	var cruise: float = float(_vehicle.get("speed")) if _has_vehicle_state else 12.0
	# Deriva (drift): lê do tumble state do Hull.
	var drift_factor := 0.0
	var hull := _ship.get_node_or_null("Hull") if _ship else null
	if hull and hull.has_method("get_tumble_state"):
		var ts: Dictionary = hull.call("get_tumble_state")
		drift_factor = float(ts.get("drift", 0.0))
	# Alvo de lag: transição suave entre todos os estados.
	var target_lag := 0.0
	if boosting:
		target_lag = boost_z_lag
	elif braking or stunned:
		target_lag = -brake_z_lag
	if turbo_active:
		# Afasta proporcionalmente à velocidade real (12→480 → 0→6,0 m).
		var ratio := clampf(flight_speed / maxf(cruise * turbo_mult, 0.001), 0.0, 1.0)
		target_lag += ratio * 6.0
	if drift_factor > 0.1:
		target_lag += drift_factor * 1.0  # deriva afasta até 1,0 m
	# Lerp suave do alvo (evita mudanças bruscas).
	_desired_z_lag = lerpf(_desired_z_lag, target_lag, 1.0 - exp(-2.0 * delta))
	var pos_response := position_response
	if turbo_active:
		pos_response = 1.5
	_z_lag = lerpf(_z_lag, _desired_z_lag, 1.0 - exp(-pos_response * delta))
	var max_lag := maxf(boost_z_lag, 6.0 + drift_factor * 1.0)
	_z_lag = clampf(_z_lag, -brake_z_lag, max_lag)

	var target_fov := base_fov
	if boosting:
		target_fov += boost_fov_delta
	elif braking or stunned:
		target_fov += brake_fov_delta
	fov = lerpf(fov, target_fov, 1.0 - exp(-fov_response * delta))

	# Posição final: atraso exclusivo no eixo Z local, altura fixa.
	global_position = ship_pos - ship_forward * (follow_distance + _z_lag) + Vector3(0, follow_height, 0)
	# Look ahead of the ship
	look_at(ship_pos + ship_forward * look_ahead, Vector3.UP)

	# Tranco de impacto: jitter posicional DEPOIS do look_at — a orientação
	# (horizonte/mira) permanece intacta.
	if _shake > 0.001:
		global_position += Vector3(
			randf_range(-1.0, 1.0), randf_range(-1.0, 1.0), randf_range(-0.4, 0.4)
		) * _shake
		_shake = maxf(0.0, _shake - shake_decay * delta)

	# Speed lines: intensidade proporcional à velocidade real de voo.
	# O centro é fixo no shader (+Z da spline): não gira com a câmera.
	if _sky_material:
		var fs2: float = float(_vehicle.get("_flight_speed")) if _has_vehicle_state else 0.0
		var cruise2: float = float(_vehicle.get("speed")) if _has_vehicle_state else 12.0
		var boost_ratio2: float = float(_vehicle.get("boost_speed_ratio")) if _has_vehicle_state else 10.0
		var turbo_active2 := _has_vehicle_state and bool(_vehicle.get("_turbo_active"))
		var turbo_mult2 := float(_vehicle.get("_turbo_multiplier")) if _has_vehicle_state else 1.0
		var max_speed2 := maxf(cruise2 * boost_ratio2, 0.001)
		var intensity := clampf(fs2 / max_speed2, 0.0, 1.0)
		if turbo_active2:
			intensity = clampf(intensity * (1.0 + (turbo_mult2 - 1.0) * 0.5), 0.0, 1.0)
		_sky_material.set_shader_parameter("speed_lines", intensity)
		# Riscos das estrelas mais alongados no turbo.
		var stretch := speed_line_stretch_base
		if turbo_active2:
			stretch = speed_line_stretch_base + (turbo_mult2 - 1.0) * 6.0
		_sky_material.set_shader_parameter("speed_line_stretch", stretch)
	if VoidraLog.is_enabled(VoidraLog.LEVEL_TRACE, "CAMERA"):
		VoidraLog.trace("CAMERA", "camera_frame", {
			"position": global_position, "forward": ship_forward,
			"ship": ship_pos, "far": far, "fov": snappedf(fov, 0.01),
			"z_lag": snappedf(_z_lag, 0.01), "boost": boosting,
			"brake": braking, "stun": stunned,
			"speed_lines": snappedf(float(_sky_material.get_shader_parameter("speed_lines")) if _sky_material else 0.0, 0.01),
			"coasting": _has_vehicle_state and bool(_vehicle.get("_coasting"))
		})