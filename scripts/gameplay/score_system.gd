extends Node
class_name ScoreSystem
## Dono de score, multiplicador e checkpoints.

var controller: Node3D = null


func configure(p_controller: Node3D) -> void:
	controller = p_controller


func reset() -> void:
	var c := controller
	if c == null:
		return
	c._score = 0
	c._last_emitted_score = -1
	c._multiplier = 1
	c._next_checkpoint = c.checkpoint_interval
	c._total_progress = 0.0
	Globals.score = 0


func tick(delta: float) -> void:
	var c := controller
	if c == null or not c._alive:
		return
	# Progressão/score
	c._score = int(c._total_progress) * c._multiplier
	Globals.score = c._score
	if c._score != c._last_emitted_score:
		c._last_emitted_score = c._score
		Globals.score_changed.emit(c._score)

	# Checkpoint system (score multiplier only; no timer)
	if c._total_progress >= c._next_checkpoint:
		c._multiplier = mini(c._multiplier + 1, 5)
		c._next_checkpoint += c.checkpoint_interval
		VoidraLog.info("CHECKPOINT", "checkpoint_reached", {
			"multiplier": c._multiplier,
			"total_progress": snappedf(c._total_progress, 0.1),
			"next": c._next_checkpoint,
			"score": c._score
		})
		Globals.checkpoint_reached.emit()
