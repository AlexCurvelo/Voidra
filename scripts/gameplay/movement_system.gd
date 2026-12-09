extends Node
class_name MovementSystem
## Dono do movimento lateral/vertical: input de faixa, stun, mola e offset da nave.

var controller: Node3D = null

## A nave não volta ao centro ao soltar a direção: a faixa escolhida fica.
## Suavização da posição final da nave (1/s; maior = responde mais rápido, menor = mais suave).
@export var ship_position_smooth: float = 7.0
## Tempo (s) para o controle voltar suavemente após colisão/stun.
@export var control_recovery_time: float = 0.4
## Autoridade lateral mínima no início da recuperação (menor = mais suave).
@export var recovery_input_scale_min: float = 0.45
## Força da mola no início da recuperação (1.0 = não perde força; menor = a
## nave fica "pesada" por um instante e depois volta ao normal).
@export var recovery_spring_scale_min: float = 0.6
# Manobra: escala com a velocidade da frente, com teto para nao ficar descontrolado no turbo.
## Velocidade mínima de manobra (proporção do cruzeiro).
@export var maneuver_speed_min_ratio: float = 0.5
## Velocidade máxima de manobra (proporção do cruzeiro).
@export var maneuver_speed_max_ratio: float = 2.0

@export_group("Atrito lateral por modo")
## Quanto do atrito entra no amortecedor (0 = nada; 1 = atrito × amortecedor).
## Valores altos demais deixam a nave "arrastando" até a faixa em vez de travar nela.
@export var friction_damping_share: float = 0.5
## Atrito lateral no cruzeiro (maior = menos derrapagem).
@export var lateral_friction_cruise: float = 3.5
## Atrito lateral no boost (maior = menos derrapagem).
@export var lateral_friction_boost: float = 2.5
## Atrito lateral no turbo (maior = menos derrapagem).
@export var lateral_friction_turbo: float = 2.0
## Atrito lateral no freio (maior = menos derrapagem).
@export var lateral_friction_brake: float = 4.5

@export_group("Zona Morta (Stick)")
## Zona morta interna: comandos abaixo disso viram zero (10%).
@export var inner_deadzone: float = 0.10
## Zona morta externa: satura o comando no máximo antes da borda física (5%).
@export var outer_deadzone: float = 0.05
## Zona morta axial: ignora eixos com magnitude mínima (8%).
@export var axial_deadzone: float = 0.05

@export_group("Controle de direção por modo")
## Sensibilidade da direção (esquerda/direita e cima/baixo) no cruzeiro.
@export var steer_gain_cruise: float = 1.3
## Sensibilidade da direção no boost (menor = mais contido).
@export var steer_gain_boost: float = 1.1
## Sensibilidade da direção no turbo (menor = mais contido).
@export var steer_gain_turbo: float = 1.0
## Sensibilidade da direção no freio.
@export var steer_gain_brake: float = 1.3

@export_group("Movimento contínuo (segurar direção)")
## Multiplicador da velocidade ao segurar direção (1.0 = mesmo ritmo do avanço).
@export var hold_move_speed_mult: float = 1.0

@export_group("Rotação da Nave (Eixo +Z aponta pro controle)")
## Rotação máxima em graus para os lados (yaw / eixo Y) ao mover esquerda/direita.
@export var steer_yaw_deg: float = 25.0
## Rotação máxima em graus para cima/baixo (pitch / eixo X) ao mover para cima/baixo.
@export var steer_pitch_deg: float = 18.0
## Offset inicial da rotação Y (graus). Use 180 se a nave estiver virada de costas.
@export var ship_rotation_offset_y: float = 180.0
## Suavidade da rotação (1/s; maior = responde mais rápido).
@export var steer_rotation_smooth: float = 8.0

var _recovery_timer: float = 0.0
var _was_stunned: bool = false


func configure(p_controller: Node3D) -> void:
	controller = p_controller


func _steer_deadzone(v: float) -> float:
	## Remapeia o curso útil do analógico para 0..1: abaixo da zona morta é 0,
	## acima da zona morta externa satura em 1.0. Antes o curso cheio era
	## multiplicado por (1 - outer_deadzone) e o comando máximo ficava em 0.95.
	var a := absf(v)
	var inner: float = maxf(inner_deadzone, axial_deadzone)
	if a <= inner:
		return 0.0
	var span: float = maxf(1.0 - inner - outer_deadzone, 0.01)
	var normalized: float = clampf((a - inner) / span, 0.0, 1.0)
	return signf(v) * normalized


func tick(delta: float) -> void:
	var c := controller
	if c == null:
		return

	# Stun: player loses control temporarily after collision
	var lateral_input := 0.0
	var vertical_input := 0.0
	var stunned: bool = c._stun_timer > 0.0
	if stunned:
		# Nunca deixa o stun ficar negativo (evita "controle travado" por erro de soma).
		c._stun_timer = maxf(0.0, c._stun_timer - delta)
		c._repeat_x = 0.0
		c._repeat_y = 0.0
		_was_stunned = true
		# nao guarda velocidade lateral residual -> volta suave ao centro/faixa
		var vel_decay := clampf(2.0 * delta, 0.0, 1.0)
		c._vel_x = lerpf(c._vel_x, 0.0, vel_decay)
		c._vel_y = lerpf(c._vel_y, 0.0, vel_decay)
	else:
		if _was_stunned:
			_was_stunned = false
			_recovery_timer = control_recovery_time
			# ao sair do stun, re-alinha casco ao horizonte suavemente
			var hull: Node = c._ship.get_node_or_null("Hull") if c._ship else null
			if hull and hull.has_method("disarm_drift"):
				hull.call("disarm_drift")
		if _recovery_timer > 0.0:
			_recovery_timer = maxf(0.0, _recovery_timer - delta)
		# Estabilizar/reset drift (L3 / Z).
		if InputMap.has_action("stabilize") and Input.is_action_just_pressed("stabilize"):
			var hull_s: Node = c._ship.get_node_or_null("Hull") if c._ship else null
			if hull_s and hull_s.has_method("disarm_drift"):
				hull_s.call("disarm_drift")
		# Toque = 1 faixa. Segurar = movimento contínuo (sem pausas).
		var hold_x := 0.0
		var hold_y := 0.0
		if Input.is_action_pressed("move_left"):
			hold_x -= 1.0
		if Input.is_action_pressed("move_right"):
			hold_x += 1.0
		if Input.is_action_pressed("move_up"):
			hold_y += 1.0
		if Input.is_action_pressed("move_down"):
			hold_y -= 1.0

		var lane_changed := false
		if absf(hold_x) > 0.001 or absf(hold_y) > 0.001:
			var bounds_move: Vector2 = c.lane_bounds()
			var next_offset: Vector3 = c._target_offset
			var just_x := Input.is_action_just_pressed("move_left") or Input.is_action_just_pressed("move_right")
			var just_y := Input.is_action_just_pressed("move_up") or Input.is_action_just_pressed("move_down")

			if just_x:
				# Toque: avança 1 faixa na hora.
				next_offset.x = clampf(next_offset.x + hold_x * c._lane_spacing_x, -bounds_move.x, bounds_move.x)
			else:
				# Segurar: desliza contínuo no ritmo da velocidade.
				var move_speed := maxf(c._flight_speed, 0.001) * hold_move_speed_mult
				next_offset.x = clampf(next_offset.x + hold_x * move_speed * delta, -bounds_move.x, bounds_move.x)

			if just_y:
				next_offset.y = clampf(next_offset.y + hold_y * c._lane_spacing_y, -bounds_move.y, bounds_move.y)
			else:
				var move_speed_y := maxf(c._flight_speed, 0.001) * hold_move_speed_mult
				next_offset.y = clampf(next_offset.y + hold_y * move_speed_y * delta, -bounds_move.y, bounds_move.y)

			# Atualiza faixa (para lógica de spawn/colisão) a partir da posição.
			var new_lane_x := clampi(int(round((next_offset.x / maxf(c._lane_spacing_x, 0.001)) + c._lane_center_x)), 0, c.grid_columns - 1)
			var new_lane_y := clampi(int(round((next_offset.y / maxf(c._lane_spacing_y, 0.001)) + c._lane_center_y)), 0, c.grid_rows - 1)
			if new_lane_x != c._lane_x or new_lane_y != c._lane_y:
				lane_changed = true
			c._lane_x = new_lane_x
			c._lane_y = new_lane_y
			c._target_offset = next_offset

			if Input.is_action_just_pressed("move_left"):
				c._log_lane_input("move_left")
			elif Input.is_action_just_pressed("move_right"):
				c._log_lane_input("move_right")
			if Input.is_action_just_pressed("move_up"):
				c._log_lane_input("move_up")
			elif Input.is_action_just_pressed("move_down"):
				c._log_lane_input("move_down")
		else:
			c._repeat_x = 0.0
			c._repeat_y = 0.0

		if lane_changed:
			c._refresh_lethal_on_lane_margin()
		# Eixos contínuos do módulo Steering enquanto a tecla está pressionada.
		# Usa força (analog): joystick parcial = comando parcial; teclado = cheio.
		var lateral_sign := 0.0
		var lateral_mag := 0.0
		if Input.is_action_pressed("move_left"):
			lateral_mag = maxf(lateral_mag, Input.get_action_strength("move_left"))
			lateral_sign = -1.0
		elif Input.is_action_pressed("move_right"):
			lateral_mag = maxf(lateral_mag, Input.get_action_strength("move_right"))
			lateral_sign = 1.0
		lateral_input = _steer_deadzone(lateral_sign * lateral_mag)
		var vertical_sign := 0.0
		var vertical_mag := 0.0
		if Input.is_action_pressed("move_up"):
			vertical_mag = maxf(vertical_mag, Input.get_action_strength("move_up"))
			vertical_sign = 1.0
		elif Input.is_action_pressed("move_down"):
			vertical_mag = maxf(vertical_mag, Input.get_action_strength("move_down"))
			vertical_sign = -1.0
		vertical_input = _steer_deadzone(vertical_sign * vertical_mag)
	if c._flight:
		# Inverte o eixo Y: subir/descer inclina no sentido oposto.
		c._flight.set_steer(lateral_input, -vertical_input)

	# Target offset: contínuo enquanto segura; encaixa no centro da faixa ao soltar.
	var bounds: Vector2 = c.lane_bounds()
	var holding := (Input.is_action_pressed("move_left") or Input.is_action_pressed("move_right")
		or Input.is_action_pressed("move_up") or Input.is_action_pressed("move_down"))
	if not holding:
		var target: Vector2 = c.lane_offset(c._lane_x, c._lane_y)
		c._target_offset.x = clampf(target.x, -bounds.x, bounds.x)
		c._target_offset.y = clampf(target.y, -bounds.y, bounds.y)
	else:
		c._target_offset.x = clampf(c._target_offset.x, -bounds.x, bounds.x)
		c._target_offset.y = clampf(c._target_offset.y, -bounds.y, bounds.y)

	# Resposta imediata: nave vai direto para a faixa alvo (sem mola/lerp).
	# Mantém recovery apenas como suavização de autoridade no stun (sem atrasar manobra).
	var recovery_blend := 1.0
	if control_recovery_time > 0.001:
		recovery_blend = clampf(1.0 - _recovery_timer / control_recovery_time, 0.0, 1.0)
	var recovery_scale := lerpf(recovery_input_scale_min, 1.0, recovery_blend)
	c._maneuver_speed = maxf(c.speed, 0.1) * 2.0 * recovery_scale
	if not stunned:
		c._vel_x = 0.0
		c._vel_y = 0.0
		c._current_offset.x = c._target_offset.x
		c._current_offset.y = c._target_offset.y
	else:
		# Durante stun, mantém só desaceleração suave do deslocamento residual.
		var vel_decay := clampf(2.0 * delta, 0.0, 1.0)
		c._vel_x = lerpf(c._vel_x, 0.0, vel_decay)
		c._vel_y = lerpf(c._vel_y, 0.0, vel_decay)
		c._current_offset.x += c._vel_x * delta
		c._current_offset.y += c._vel_y * delta

	# Apply offset to the ship (clamped to safe bounds)
	# Lerp suave (sem "passinhos"); ship_position_smooth alto = mais responsivo.
	if c._ship:
		var target_x := clampf(c._current_offset.x, -bounds.x, bounds.x)
		var target_y := clampf(c._current_offset.y, -bounds.y, bounds.y)
		if holding:
			var smooth_t := 1.0 - exp(-maxf(ship_position_smooth, 0.0) * delta)
			var smooth_t_y := 1.0 - exp(-maxf(ship_position_smooth * 0.75, 0.0) * delta)
			c._ship.position.x = lerpf(c._ship.position.x, target_x, smooth_t)
			c._ship.position.y = lerpf(c._ship.position.y, target_y, smooth_t_y)
		else:
			# Em repouso: sem lerp, vai direto (elimina "arrasto" visual parado).
			c._ship.position.x = target_x
			c._ship.position.y = target_y
		c._ship.position.z = 0.0
		# Rotação da nave: eixo +Z (frente) aponta para direção do controle.
		# Yaw (eixo Y) vira esquerda/direita; Pitch (eixo X) vira cima/baixo.
		var smooth_rot := 1.0 - exp(-maxf(steer_rotation_smooth, 0.0) * delta)
		var target_rot_y := ship_rotation_offset_y + (-lateral_input * steer_yaw_deg)
		var target_rot_x := -vertical_input * steer_pitch_deg
		c._ship.rotation_degrees.x = lerpf(c._ship.rotation_degrees.x, target_rot_x, smooth_rot)
		c._ship.rotation_degrees.y = lerpf(c._ship.rotation_degrees.y, target_rot_y, smooth_rot)
		c._ship.rotation_degrees.z = 0.0
		# Posição final do frame: origem da varredura no próximo frame.
		c._prev_ship_pos = c._ship.global_position
