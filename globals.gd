extends Node

# Autoload global: sinais e estado do jogo (Voidra MVP).

signal checkpoint_reached
signal player_died
signal score_changed(value: int)

var score: int = 0
var high_score: int = 0
var time_left: float = 0.0

func _ready() -> void:
	score_changed.connect(_on_score_changed)
	player_died.connect(_on_player_died)
	checkpoint_reached.connect(_on_checkpoint_reached)
	VoidraLog.debug("GLOBALS", "globals_ready", {
		"score": score, "high_score": high_score
	})

func _on_score_changed(value: int) -> void:
	VoidraLog.trace("GLOBALS", "signal_score_changed", {"value": value})

func _on_player_died() -> void:
	VoidraLog.warn("GLOBALS", "signal_player_died", {"score": score})

func _on_checkpoint_reached() -> void:
	VoidraLog.info("GLOBALS", "signal_checkpoint_reached", {"score": score})
