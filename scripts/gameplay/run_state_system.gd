extends Node
class_name RunStateSystem
## Dono da telemetria de corrida, score/high score e marcos de run.

var controller: Node3D = null


func configure(p_controller: Node3D) -> void:
	controller = p_controller


func load_high_score() -> void:
	var c := controller
	if c == null:
		return
	var cfg := ConfigFile.new()
	if cfg.load("user://voidra_highscore.cfg") == OK:
		c._high_score = int(cfg.get_value("score", "best", 0))


func run_elapsed_s(now_ms: int = -1) -> float:
	var c := controller
	if c == null or c._run_start_ms <= 0:
		return 0.0
	var ms := Time.get_ticks_msec() if now_ms < 0 else now_ms
	return maxf(float(ms - c._run_start_ms) / 1000.0, 0.0)


func begin_run_telemetry() -> void:
	var c := controller
	if c == null:
		return
	c._run_seq += 1
	c._run_start_ms = Time.get_ticks_msec()
	c._run_id = "run_%d_%d" % [c._run_start_ms, c._run_seq]
	c._time_to_danger_100_ms = -1
	c._time_to_collision_max_ms = -1
	c._game_over_reason = ""
	c._game_over_at_ms = -1
	c._danger_100_reached = false
	c._collision_max_reached = false
	c._game_over_emitted = false
	VoidraLog.info("RUN", "run_started", {
		"run_id": c._run_id,
		"started_at_ms": c._run_start_ms,
		"config": {
			"danger_ramp_per_100m": c.danger_ramp_per_100m,
			"collision_meter_max": c.collision_meter_max,
			"collision_meter_damage": c.collision_meter_damage,
			"collision_recovery_amount": c.collision_recovery_amount,
			"collision_recovery_interval": c.collision_recovery_interval
		}
	})


func telemetry_snapshot() -> Dictionary:
	var c := controller
	if c == null:
		return {}
	var now_ms := Time.get_ticks_msec()
	var elapsed := run_elapsed_s(now_ms)
	var danger_meter := maxf(c.danger_level, 0.0)
	var danger_display := clampf(danger_meter, 0.0, 100.0)
	var collision_meter := clampf(c._collision_meter, 0.0, c.collision_meter_max)
	var collision_max := maxf(c.collision_meter_max, 0.001)
	return {
		"danger": {
			"level": snappedf(danger_meter, 0.01),
			"level_max": 100.0,
			"percent": snappedf(danger_display, 0.01),
			"in_critical_zone": danger_meter >= c.DANGER_CRITICAL_ZONE,
			"extreme": danger_meter > 100.0
		},
		"collision": {
			"meter": snappedf(collision_meter, 0.01),
			"meter_max": snappedf(c.collision_meter_max, 0.01),
			"percent": snappedf((collision_meter / collision_max) * 100.0, 0.01)
		},
		"run": {
			"run_id": c._run_id,
			"started_at_ms": c._run_start_ms,
			"elapsed_s": snappedf(elapsed, 0.001),
			"time_to_danger_100_s": null if c._time_to_danger_100_ms < 0 else snappedf(float(c._time_to_danger_100_ms - c._run_start_ms) / 1000.0, 0.001),
			"time_to_collision_max_s": null if c._time_to_collision_max_ms < 0 else snappedf(float(c._time_to_collision_max_ms - c._run_start_ms) / 1000.0, 0.001),
			"game_over_reason": c._game_over_reason if c._game_over_reason != "" else null,
			"game_over_at_s": null if c._game_over_at_ms < 0 else snappedf(float(c._game_over_at_ms - c._run_start_ms) / 1000.0, 0.001)
		}
	}


func mark_danger_100_reached() -> void:
	var c := controller
	if c == null or c._danger_100_reached or c.danger_level < 100.0:
		return
	c._danger_100_reached = true
	c._time_to_danger_100_ms = Time.get_ticks_msec()
	VoidraLog.info("RUN", "danger_100_reached", {
		"run_id": c._run_id,
		"elapsed_s": snappedf(run_elapsed_s(c._time_to_danger_100_ms), 0.001),
		"score": c._score,
		"progress": snappedf(c._total_progress, 0.01),
		"danger_level": snappedf(c.danger_level, 0.01)
	})


func mark_collision_max_reached() -> void:
	var c := controller
	if c == null or c._collision_max_reached or c._collision_meter < c.collision_meter_max:
		return
	c._collision_max_reached = true
	c._time_to_collision_max_ms = Time.get_ticks_msec()
	VoidraLog.info("RUN", "collision_meter_max_reached", {
		"run_id": c._run_id,
		"elapsed_s": snappedf(run_elapsed_s(c._time_to_collision_max_ms), 0.001),
		"score": c._score,
		"progress": snappedf(c._total_progress, 0.01),
		"meter": snappedf(c._collision_meter, 0.01),
		"meter_max": snappedf(c.collision_meter_max, 0.01)
	})


func update_high_score() -> void:
	var c := controller
	if c == null:
		return
	if c._score > c._high_score:
		c._high_score = c._score
		var cfg := ConfigFile.new()
		cfg.set_value("score", "best", c._high_score)
		cfg.save("user://voidra_highscore.cfg")
		Globals.high_score = c._high_score
		VoidraLog.info("RUN", "high_score_updated", {"high_score": c._high_score})
