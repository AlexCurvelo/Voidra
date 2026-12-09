extends Node
class_name FlightControlSystem
## Dono do controle de velocidade: boost/freio/turbo/coast/lerp.

@export_group("Gatilho por modo")
## Curva do gatilho no boost (1 = linear, maior = mais controle no começo).
@export var trigger_curve_boost: float = 2.2
## Curva do gatilho no turbo (1 = linear, maior = mais controle no começo).
@export var trigger_curve_turbo: float = 1.8

@export_group("Freio ao soltar por modo")
## Freio automático ao soltar em cruzeiro.
@export var release_drag_cruise: float = 0.8
## Freio automático ao soltar no boost.
@export var release_drag_boost: float = 1.2
## Freio automático ao soltar no turbo.
@export var release_drag_turbo: float = 1.8

var controller: Node3D = null


func configure(p_controller: Node3D) -> void:
	controller = p_controller


func tick(delta: float) -> void:
	var c := controller
	if c == null:
		return

	# Aceleração (Shift/RB) e frenagem (Ctrl/LB) manuais; soltar volta ao cruzeiro.
	c._desired_power = c.cruise_power
	c._desired_speed_ratio = 1.0
	var turbo_input: float = 0.0
	var boost_strength: float = 0.0
	if c._stun_timer > 0.0:
		c._desired_power = c.collision_power
	else:
		# Curva do gatilho: meio = pouca força, fundo = força total (mais controle).
		var boost_raw: float = Input.get_action_strength("boost")
		turbo_input = Input.get_action_strength("turbo")
		boost_strength = pow(clampf(boost_raw, 0.0, 1.0), maxf(trigger_curve_boost, 1.0))
		var turbo_strength: float = pow(clampf(turbo_input, 0.0, 1.0), maxf(trigger_curve_turbo, 1.0))
		c._boosting = boost_strength > 0.05
		c._braking = Input.is_action_pressed("brake")
		if c._braking:
			c._desired_power = c.brake_power
		elif c._boosting:
			c._desired_power = lerpf(c.cruise_power, 1.0, boost_strength)
			c._desired_speed_ratio = lerpf(1.0, c.boost_speed_ratio, boost_strength)
			var hull: Node = c._ship.get_node_or_null("Hull") if c._ship else null
			if hull and hull.has_method("disarm_drift"):
				hull.call("disarm_drift")
		elif turbo_input > 0.05:
			# RT sozinho: prepara aceleração base (turbo cuida do multiplicador).
			c._desired_power = lerpf(c.cruise_power, 1.0, turbo_strength)
			c._desired_speed_ratio = lerpf(1.0, c.boost_speed_ratio, turbo_strength)
			var hull_t: Node = c._ship.get_node_or_null("Hull") if c._ship else null
			if hull_t and hull_t.has_method("disarm_drift"):
				hull_t.call("disarm_drift")
		else:
			# Ao soltar, puxa um pouco mais para o cruzeiro (menos "sabão").
			var drag := release_drag_cruise
			if c._turbo_active or c._turbo_decay_active:
				drag = release_drag_turbo
			elif c._flight_speed > c.speed * 1.2:
				drag = release_drag_boost
			c._desired_power = c.cruise_power * clampf(1.0 - drag * 0.05, 0.5, 1.0)

	# Turbo cooldown
	if c._turbo_on_cooldown:
		c._turbo_cooldown_timer -= delta
		if c._turbo_cooldown_timer <= 0.0:
			c._turbo_on_cooldown = false
			c._turbo_cooldown_timer = 0.0
			VoidraLog.info("TURBO", "turbo_cooldown_ended", {})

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
		if c._stun_timer <= 0.0:
			c._desired_speed_ratio = maxf(c._desired_speed_ratio, decay_mult)
			c._desired_power = 1.0
		if progress_t >= 1.0:
			c._turbo_decay_active = false
			c._turbo_decay_timer = 0.0
			c._turbo_peak_multiplier = 1.0
			c._turbo_on_cooldown = true
			c._turbo_cooldown_timer = c.turbo_cooldown
			VoidraLog.info("TURBO", "turbo_decay_ended", {"cooldown": c.turbo_cooldown})

	# Turbo só com combo RB + RT (RT sozinho não dispara).
	if c._stun_timer <= 0.0 and turbo_input > 0.3 and boost_strength > 0.05 and not c._turbo_on_cooldown and not c._turbo_active and not c._turbo_decay_active:
		c._turbo_active = true
		c._turbo_duration_timer = 0.0
		VoidraLog.info("TURBO", "turbo_started", {
			"input": snappedf(turbo_input, 0.01), "combo": boost_strength > 0.05
		})

	if c._turbo_active and c._stun_timer <= 0.0:
		c._desired_power = 1.0
		# Combo RB+RT = overdrive (máximo); RT sozinho = turbo solo.
		var combo_active := boost_strength > 0.05
		var target_mult: float = float(c.turbo_max_multiplier) if combo_active else float(c.turbo_solo_multiplier)
		c._desired_speed_ratio = maxf(c._desired_speed_ratio, target_mult)

	# Lerp suave de speed_ratio e target_power
	c._speed_ratio = lerpf(c._speed_ratio, c._desired_speed_ratio, 1.0 - exp(-c.speed_ratio_response * delta))
	c._target_power = lerpf(c._target_power, c._desired_power, 1.0 - exp(-c.power_response * delta))
	if c._flight:
		c._flight.set_power(c._target_power)

	var min_ratio: float = c._flight.min_speed_ratio if c._flight else 0.35
	var target_speed: float = c.speed * (min_ratio + (c._speed_ratio - min_ratio) * c._target_power) * c._danger_speed_mult
	c._coasting = (not c._boosting and turbo_input <= 0.05 and not c._turbo_active and not c._turbo_decay_active
		and not c._braking and c._stun_timer <= 0.0 and c._flight_speed > c.speed)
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
