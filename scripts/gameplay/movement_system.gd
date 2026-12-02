extends Node
class_name MovementSystem
## Dono do movimento lateral/vertical: input de faixa, stun, mola e offset da nave.

var controller: Node3D = null


func configure(p_controller: Node3D) -> void:
	controller = p_controller


func tick(delta: float) -> void:
	var c := controller
	if c == null:
		return
		# Stun: player loses control temporarily after collision
		var lateral_input := 0.0
		var vertical_input := 0.0
		if c._stun_timer > 0.0:
			c._stun_timer -= delta
			c._repeat_x = 0.0
			c._repeat_y = 0.0
		else:
			# Um toque = uma faixa; segurar = atravessa a grade (12x12) sem exigir 11 toques.
			var step_x := 0
			var step_y := 0
			if Input.is_action_just_pressed("move_left"):
				step_x = -1
				c._repeat_x = c._lane_step_interval(0)
			elif Input.is_action_just_pressed("move_right"):
				step_x = 1
				c._repeat_x = c._lane_step_interval(0)
			elif Input.is_action_pressed("move_left") or Input.is_action_pressed("move_right"):
				c._repeat_x -= delta
				if c._repeat_x <= 0.0:
					step_x = -1 if Input.is_action_pressed("move_left") else 1
					c._repeat_x = c._lane_step_interval(0)
			else:
				c._repeat_x = 0.0

			if Input.is_action_just_pressed("move_up"):
				step_y = 1
				c._repeat_y = c._lane_step_interval(1)
			elif Input.is_action_just_pressed("move_down"):
				step_y = -1
				c._repeat_y = c._lane_step_interval(1)
			elif Input.is_action_pressed("move_up") or Input.is_action_pressed("move_down"):
				c._repeat_y -= delta
				if c._repeat_y <= 0.0:
					step_y = 1 if Input.is_action_pressed("move_up") else -1
					c._repeat_y = c._lane_step_interval(1)
			else:
				c._repeat_y = 0.0

			var lane_changed := false
			if step_x != 0:
				c._lane_x = clampi(c._lane_x + step_x, 0, c.grid_columns - 1)
				c._log_lane_input("move_left" if step_x < 0 else "move_right")
				lane_changed = true
			if step_y != 0:
				c._lane_y = clampi(c._lane_y + step_y, 0, c.grid_rows - 1)
				c._log_lane_input("move_up" if step_y > 0 else "move_down")
				lane_changed = true
			if lane_changed:
				c._refresh_lethal_on_lane_margin()
			# Eixos contínuos do módulo Steering enquanto a tecla está pressionada.
			if Input.is_action_pressed("move_left"):
				lateral_input = -1.0
			elif Input.is_action_pressed("move_right"):
				lateral_input = 1.0
			if Input.is_action_pressed("move_up"):
				vertical_input = 1.0
			elif Input.is_action_pressed("move_down"):
				vertical_input = -1.0
		if c._flight:
			c._flight.set_steer(lateral_input, vertical_input)

		# Target offset with clamp for the expanded grid area
		var bounds: Vector2 = c.lane_bounds()
		var target: Vector3 = c.lane_offset(c._lane_x, c._lane_y)
		c._target_offset.x = clampf(target.x, -bounds.x, bounds.x)
		c._target_offset.y = clampf(target.y, -bounds.y, bounds.y)

		# Inércia: mola/amortecedor em vez de lerp rígido. Os eixos do módulo
		# Steering aumentam a resposta enquanto há input; sem input a mola
		# continua levando a nave até a faixa escolhida.
		# Manobra (X/Y) tem o mesmo teto da propulsão (Z): cruzeiro 12 u/s,
		# boost 120 u/s, freio ~4 u/s. Antes era fixo em 30 u/s e não acompanhava o boost.
		var maneuver_speed := maxf(c._flight_speed, 0.0)
		c._maneuver_speed = maneuver_speed
		if c._stun_timer <= 0.0:
			var axes: Vector2 = c._flight.steer_axes() if c._flight else Vector2(1.0, 1.0)
			var gain_x: float = 0.5 + 0.5 * absf(axes.x)
			var gain_y: float = 0.5 + 0.5 * absf(axes.y)
			var spring: float = c._flight.lane_spring if c._flight else 90.0
			var damping_rate: float = c._flight.lane_damping if c._flight else 16.0
			var ax: float = (c._target_offset.x - c._current_offset.x) * spring * gain_x - c._vel_x * damping_rate
			var ay: float = (c._target_offset.y - c._current_offset.y) * spring * gain_y - c._vel_y * damping_rate
			c._vel_x = clampf(c._vel_x + ax * delta, -maneuver_speed, maneuver_speed)
			c._vel_y = clampf(c._vel_y + ay * delta, -maneuver_speed, maneuver_speed)
		c._current_offset.x += c._vel_x * delta
		c._current_offset.y += c._vel_y * delta

		# Apply offset to the ship (clamped to safe bounds)
		if c._ship:
			c._ship.position.x = clampf(c._current_offset.x, -bounds.x, bounds.x)
			c._ship.position.y = clampf(c._current_offset.y, -bounds.y, bounds.y)
			c._ship.position.z = 0.0
			# Posição final do frame: origem da varredura no próximo frame.
			c._prev_ship_pos = c._ship.global_position
