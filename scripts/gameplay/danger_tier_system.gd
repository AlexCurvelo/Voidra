extends Node
class_name DangerTierSystem
## Dono da escala de perigo e timers de spawn por tier.

var controller: Node3D = null


func configure(p_controller: Node3D) -> void:
	controller = p_controller


func reset_tier_spawn_timers() -> void:
	var c := controller
	if c == null:
		return
	c._tier_last_spawn_s.clear()
	for _i in range(c.SPAWN_TIERS.size()):
		c._tier_last_spawn_s.append(-999999.0)


func tier_spawn_ready(tier_index: int) -> bool:
	var c := controller
	if c == null:
		return true
	if tier_index < 0 or tier_index >= c.SPAWN_TIERS.size():
		return true
	if c._tier_last_spawn_s.size() != c.SPAWN_TIERS.size():
		reset_tier_spawn_timers()
	var interval: float = float(c.SPAWN_TIERS[tier_index].get("avg_interval_s", 0.0)) * c._danger_freq_mult
	if interval <= 0.0:
		return true
	var now_s := float(Time.get_ticks_msec()) / 1000.0
	return (now_s - c._tier_last_spawn_s[tier_index]) >= interval


func mark_tier_spawned(tier_index: int) -> void:
	var c := controller
	if c == null:
		return
	if tier_index < 0 or tier_index >= c.SPAWN_TIERS.size():
		return
	if c._tier_last_spawn_s.size() != c.SPAWN_TIERS.size():
		reset_tier_spawn_timers()
	c._tier_last_spawn_s[tier_index] = float(Time.get_ticks_msec()) / 1000.0


func apply_danger_scaling() -> void:
	var c := controller
	if c == null:
		return
	var df: float = c.danger_level / 100.0
	if df <= 1.0:
		df = clampf(df, 0.0, 1.0)
		# Usa exports do controller para curvas 0-100
		c._danger_freq_mult = lerpf(1.0, c.danger_freq_at_100, df)
		c._danger_speed_mult = lerpf(1.0, c.danger_speed_at_100, df)
	else:
		# Extremo: usa exports do controller para piso/teto/expoentes
		var over := df - 1.0
		if c.danger_extreme_enabled:
			c._danger_freq_mult = clampf(c.danger_freq_at_100 / (1.0 + over * c.danger_extreme_freq_exponent), c.danger_freq_extreme_floor, c.danger_freq_at_100)
			c._danger_speed_mult = clampf(c.danger_speed_at_100 + over * c.danger_extreme_speed_growth, c.danger_speed_at_100, c.danger_speed_extreme_ceiling)
		else:
			# Extremo desativado: mantém valores do 100
			c._danger_freq_mult = c.danger_freq_at_100
			c._danger_speed_mult = c.danger_speed_at_100
