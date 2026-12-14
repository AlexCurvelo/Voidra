extends Node

# Autoload global: sinais e estado do jogo (Voidra MVP).

signal checkpoint_reached
signal player_died
signal score_changed(value: int)

const SETTINGS_PATH := "user://settings.cfg"

var score: int = 0
var high_score: int = 0
var time_left: float = 0.0

## Preferências de controle (salvas em user://settings.cfg).
var settings: Dictionary = {
	"camera_look_speed": 12.0,
	"camera_look_max_yaw_deg": 18.0,
	"camera_look_max_pitch_deg": 10.0,
	"camera_look_return_speed": 10.0,
	"camera_look_deadzone": 0.2,
}

func _ready() -> void:
	load_settings()
	score_changed.connect(_on_score_changed)
	player_died.connect(_on_player_died)
	checkpoint_reached.connect(_on_checkpoint_reached)
	VoidraLog.debug("GLOBALS", "globals_ready", {
		"score": score, "high_score": high_score
	})


func load_settings() -> void:
	var cfg: ConfigFile = ConfigFile.new()
	if cfg.load(SETTINGS_PATH) != OK:
		return
	for k in settings.keys():
		settings[k] = cfg.get_value("controls", k, settings[k])
	VoidraLog.info("GLOBALS", "settings_loaded", {"path": SETTINGS_PATH})


func save_settings() -> void:
	var cfg: ConfigFile = ConfigFile.new()
	for k in settings.keys():
		cfg.set_value("controls", k, settings[k])
	var err: int = cfg.save(SETTINGS_PATH)
	if err == OK:
		VoidraLog.info("GLOBALS", "settings_saved", {"path": SETTINGS_PATH})
	else:
		VoidraLog.warn("GLOBALS", "settings_save_failed", {"error": err})

func _on_score_changed(value: int) -> void:
	VoidraLog.trace("GLOBALS", "signal_score_changed", {"value": value})

func _on_player_died() -> void:
	VoidraLog.warn("GLOBALS", "signal_player_died", {"score": score})

func _on_checkpoint_reached() -> void:
	VoidraLog.info("GLOBALS", "signal_checkpoint_reached", {"score": score})
