extends Node
## InputManager - fonte unica de acoes e bindings do Voidra.
##
## Fonte de verdade: InputMap da ENGINE (project.godot, secao [input]).
## Este autoload NAO apaga nem re-escreve o que ja existe; so:
##   - garante que as acoes existem;
##   - preenche bindings padrao SO nas acoes que estiverem VAZIAS (fallback).
## Sem _input, sem quadrant, sem emulate_mouse_from_touch. Sem action_press.

const ACTIONS: Array[String] = [
	"move_left",
	"move_right",
	"move_up",
	"move_down",
	"boost",
	"brake",
	"turbo",
	"fire",
	"restart",
]


func _ready() -> void:
	_register_actions()
	_apply_window_focus()
	VoidraLog.info("INPUT", "input_ready", {"bindings": _count_bindings()})


func _apply_window_focus() -> void:
	# Godot precisa da janela com foco para receber teclado fisico no X11.
	# Input injetado (input.simulate/TCP/action_press) funciona sem foco; OS keyboard nao.
	# Nao forca foco em mobile/web.
	if OS.has_feature("mobile") or OS.has_feature("web"):
		return
	call_deferred("_grab_window_focus")


func _grab_window_focus() -> void:
	var w := get_window()
	if w != null:
		w.grab_focus()


func _register_actions() -> void:
	# 1) Garante que todas as acoes existam. NUNCA erase_action (nao clobber engine).
	for action in ACTIONS:
		if not InputMap.has_action(action):
			InputMap.add_action(action)

	# 2) Fallback: se a engine ja tem eventos (project.godot [input]), nao duplica.
	#    So preenche acoes que estejam sem nenhum binding.
	_fill_missing_bindings()


func _fill_missing_bindings() -> void:
	# Por acao: se ja tem qualquer binding (engine ou runtime), nao toca.
	# So preenche acoes VAZIAS com defaults (fallback se project.godot [input] vazio).

	# --- Movimento ---
	if _is_action_empty("move_left"):
		_add_if_missing("move_left", _key(KEY_A))
		_add_if_missing("move_left", _key(KEY_LEFT))
		_add_if_missing("move_left", _joy_button(JOY_BUTTON_DPAD_LEFT))
		_add_if_missing("move_left", _joy_axis(JOY_AXIS_LEFT_X, -1.0))
	if _is_action_empty("move_right"):
		_add_if_missing("move_right", _key(KEY_D))
		_add_if_missing("move_right", _key(KEY_RIGHT))
		_add_if_missing("move_right", _joy_button(JOY_BUTTON_DPAD_RIGHT))
		_add_if_missing("move_right", _joy_axis(JOY_AXIS_LEFT_X, 1.0))
	if _is_action_empty("move_up"):
		_add_if_missing("move_up", _key(KEY_W))
		_add_if_missing("move_up", _key(KEY_UP))
		_add_if_missing("move_up", _joy_button(JOY_BUTTON_DPAD_UP))
		_add_if_missing("move_up", _joy_axis(JOY_AXIS_LEFT_Y, -1.0))
	if _is_action_empty("move_down"):
		_add_if_missing("move_down", _key(KEY_S))
		_add_if_missing("move_down", _key(KEY_DOWN))
		_add_if_missing("move_down", _joy_button(JOY_BUTTON_DPAD_DOWN))
		_add_if_missing("move_down", _joy_axis(JOY_AXIS_LEFT_Y, 1.0))

	# --- Boost / Brake ---
	if _is_action_empty("boost"):
		_add_if_missing("boost", _key(KEY_SHIFT))
		_add_if_missing("boost", _joy_button(JOY_BUTTON_RIGHT_SHOULDER))
	if _is_action_empty("brake"):
		_add_if_missing("brake", _key(KEY_CTRL))
		_add_if_missing("brake", _joy_button(JOY_BUTTON_LEFT_SHOULDER))

	# --- Turbo ---
	if _is_action_empty("turbo"):
		_add_if_missing("turbo", _key(KEY_T))
		_add_if_missing("turbo", _joy_axis(JOY_AXIS_TRIGGER_RIGHT, 1.0))

	# --- Fire ---
	if _is_action_empty("fire"):
		_add_if_missing("fire", _key(KEY_SPACE))
		_add_if_missing("fire", _key(KEY_F))
		_add_if_missing("fire", _mouse_button(MOUSE_BUTTON_LEFT))
		_add_if_missing("fire", _joy_button(JOY_BUTTON_X))

	# --- Restart ---
	if _is_action_empty("restart"):
		_add_if_missing("restart", _key(KEY_R))
		_add_if_missing("restart", _key(KEY_ENTER))
		_add_if_missing("restart", _joy_button(JOY_BUTTON_A))


func _is_action_empty(action: String) -> bool:
	return not InputMap.has_action(action) or InputMap.action_get_events(action).is_empty()


func _count_bindings() -> Dictionary:
	var out := {}
	for action in ACTIONS:
		out[action] = InputMap.action_get_events(action).size() if InputMap.has_action(action) else 0
	return out


func _key(keycode: Key) -> InputEventKey:
	var ev := InputEventKey.new()
	ev.physical_keycode = keycode
	return ev


func _joy_button(button: JoyButton) -> InputEventJoypadButton:
	var ev := InputEventJoypadButton.new()
	ev.button_index = button
	return ev


func _joy_axis(axis: JoyAxis, value: float) -> InputEventJoypadMotion:
	var ev := InputEventJoypadMotion.new()
	ev.axis = axis
	ev.axis_value = value
	return ev


func _mouse_button(button: MouseButton) -> InputEventMouseButton:
	var ev := InputEventMouseButton.new()
	ev.button_index = button
	return ev


func _add_if_missing(action: String, ev: InputEvent) -> void:
	# Nao duplica evento ja presente.
	for existing in InputMap.action_get_events(action):
		if existing.is_match(ev):
			return
	InputMap.action_add_event(action, ev)
