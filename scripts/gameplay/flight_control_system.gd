extends Node
class_name FlightControlSystem
## Dono do controle de velocidade: boost/freio/turbo/coast/lerp.

var controller: Node3D = null


func configure(p_controller: Node3D) -> void:
	controller = p_controller


func tick(delta: float) -> void:
	var c := controller
	if c == null:
		return

	# Aceleração (Shift) e frenagem (Ctrl) manuais; soltar volta ao cruzeiro.
	c._desired_power = c.cruise_power
	c._desired_speed_ratio = 1.0
	if c._stun_timer > 0.0:
		c._desired_power = c.collision_power
	else:
		c._boosting = Input.is_action_pressed("boost")
		c._braking = Input.is_action_pressed("brake")
		if c._braking:
			c._desired_power = c.brake_power
		elif c._boosting:
			c._desired_power = 1.0
			c._desired_speed_ratio = c.boost_speed_ratio
			var hull: Node = c._ship.get_node_or_null("Hull") if c._ship else null
			if hull and hull.has_method("disarm_drift"):
				hull.call("disarm_drift")

	# Turbo cooldown
	if c._turbo_on_cooldown:
		c._turbo_cooldown_timer -= delta
		if c._turbo_cooldown_timer <= 0.0:
			c._turbo_on_cooldown = false
			c._turbo_cooldown_timer = 0.0
			VoidraLog.info("TURBO", "turbo_cooldown_ended", {})

	var turbo_input: float = Input.get_action_strength("turbo")
	if c._turbo_active:
		c._turbo_duration_timer += delta

	if c._turbo_active and c._turbo_duration_timer >= c.turbo_min_duration:
		var dur: float = c._turbo_duration_timer
		c._turbo_peak_multiplier = maxf(c._flight_speed / maxf(c.speed, 0.001), 1.0)
		c._turbo_active = false
		c._turbo_duration_timer = 0.0
		c._turbo_decay_active = true
		c._turbo_decay_timer = 0.0
		VoidraLog.info("TURBO", "turbo_ended", {
			"duration": snappedf(dur, 0.01), "decay": c.turbo_decay_duration,
			"peak_ratio": snappedf(c._turbo_peak_multiplier, 0.01)
		})

	if c._turbo_decay_active:
		c._turbo_decay_timer += delta
		var progress_t: float = clampf(c._turbo_decay_timer / maxf(c.turbo_decay_duration, 0.001), 0.0, 1.0)
		var decay_mult: float = lerpf(c._turbo_peak_multiplier, 1.0, progress_t)
		c._desired_speed_ratio = maxf(c._desired_speed_ratio, decay_mult)
		c._desired_power = 1.0
		if progress_t >= 1.0:
			c._turbo_decay_active = false
			c._turbo_decay_timer = 0.0
			c._turbo_peak_multiplier = 1.0
			c._turbo_on_cooldown = true
			c._turbo_cooldown_timer = c.turbo_cooldown
			VoidraLog.info("TURBO", "turbo_decay_ended", {"cooldown": c.turbo_cooldown})

	if c._stun_timer <= 0.0 and turbo_input > 0.5 and c._boosting and not c._turbo_on_cooldown and not c._turbo_active and not c._turbo_decay_active:
		c._turbo_active = true
		c._turbo_duration_timer = 0.0
		VoidraLog.info("TURBO", "turbo_started", {"input": snappedf(turbo_input, 0.01)})

	if c._turbo_active:
		c._desired_power = 1.0
		c._desired_speed_ratio = maxf(c._desired_speed_ratio, c.turbo_max_multiplier)

	# Lerp suave de speed_ratio e target_power
	c._speed_ratio = lerpf(c._speed_ratio, c._desired_speed_ratio, 1.0 - exp(-c.speed_ratio_response * delta))
	c._target_power = lerpf(c._target_power, c._desired_power, 1.0 - exp(-c.power_response * delta))
	if c._flight:
		c._flight.set_power(c._target_power)

	var min_ratio: float = c._flight.min_speed_ratio if c._flight else 0.35
	var target_speed: float = c.speed * (min_ratio + (c._speed_ratio - min_ratio) * c._target_power) * c._danger_speed_mult
	c._coasting = not c._boosting and not c._braking and c._stun_timer <= 0.0 and c._flight_speed > c.speed
	var lag_time: float = c.accel_time if target_speed >= c._flight_speed else c.brake_time
	if c._turbo_active:
		lag_time = maxf(lag_time, 1.8)
	if c._turbo_decay_active:
		lag_time = maxf(lag_time, 3.0)
	if c._coasting:
		var excess_ratio: float = (c._flight_speed - c.speed) / maxf(c.speed, 0.001)
		lag_time = c.brake_time + excess_ratio * c.coast_time_per_ratio * (1.0 + excess_ratio * 0.15)
		lag_time = minf(lag_time, 8.0)
	var rate: float = c.EXP_SETTLE_FACTOR / maxf(lag_time, 0.001)
	c._flight_speed += (target_speed - c._flight_speed) * (1.0 - exp(-rate * delta))
