extends Node
## Modular input manager for Voidra.
## Supports: keyboard, Xbox 360 gamepad, mouse, and touch (mobile).
## Registers InputMap actions at startup and provides normalized input.

const ACTIONS := ["move_left", "move_right", "move_up", "move_down", "boost", "brake",
	"restart", "turbo", "fire"]

func _ready() -> void:
	_register_actions()
	Input.set_emulate_mouse_from_touch(true)
	VoidraLog.info("INPUT", "input_ready", {
		"actions": ACTIONS, "mouse_from_touch": true,
		"bindings": _count_bindings()
	})

func _count_bindings() -> Dictionary:
	var out := {}
	for action in ACTIONS:
		out[action] = InputMap.action_get_events(action).size()
	return out

func _register_actions() -> void:
	for action in ACTIONS:
		if InputMap.has_action(action):
			InputMap.erase_action(action)
		InputMap.add_action(action)

	# --- Keyboard ---
	_add_key("move_left", KEY_A)
	_add_key("move_left", KEY_LEFT)
	_add_key("move_right", KEY_D)
	_add_key("move_right", KEY_RIGHT)
	_add_key("move_up", KEY_W)
	_add_key("move_up", KEY_UP)
	_add_key("move_down", KEY_S)
	_add_key("move_down", KEY_DOWN)
	_add_key("boost", KEY_SHIFT)
	_add_key("brake", KEY_CTRL)
	_add_key("restart", KEY_SPACE)
	_add_key("restart", KEY_ENTER)
	_add_key("restart", KEY_R)
	# --- Turbo (RT do controle / tecla T / botão direito do mouse para teste) ---
	_add_key("turbo", KEY_T)
	_add_joy_axis("turbo", JOY_AXIS_TRIGGER_RIGHT, 1.0)
	_add_mouse_button("turbo", MOUSE_BUTTON_RIGHT)
	# --- Arma (Espaço, F, clique esquerdo ou X do controle) ---
	_add_key("fire", KEY_SPACE)
	_add_key("fire", KEY_F)
	_add_mouse_button("fire", MOUSE_BUTTON_LEFT)
	_add_joy_button("fire", JOY_BUTTON_X)

	# --- Xbox 360 / generic gamepad ---
	_add_joy_button("move_left", JOY_BUTTON_DPAD_LEFT)
	_add_joy_button("move_right", JOY_BUTTON_DPAD_RIGHT)
	_add_joy_button("move_up", JOY_BUTTON_DPAD_UP)
	_add_joy_button("move_down", JOY_BUTTON_DPAD_DOWN)
	_add_joy_button("boost", JOY_BUTTON_RIGHT_SHOULDER)
	_add_joy_button("brake", JOY_BUTTON_LEFT_SHOULDER)
	_add_joy_button("restart", JOY_BUTTON_A)
	_add_joy_axis("move_left", JOY_AXIS_LEFT_X, -1.0)
	_add_joy_axis("move_right", JOY_AXIS_LEFT_X, 1.0)
	_add_joy_axis("move_up", JOY_AXIS_LEFT_Y, -1.0)
	_add_joy_axis("move_down", JOY_AXIS_LEFT_Y, 1.0)

	VoidraLog.debug("INPUT", "input_actions_registered", {"bindings": _count_bindings()})

func _add_key(action: String, keycode: int) -> void:
	var ev := InputEventKey.new()
	ev.physical_keycode = keycode
	InputMap.action_add_event(action, ev)

func _add_joy_button(action: String, button: int) -> void:
	var ev := InputEventJoypadButton.new()
	ev.button_index = button
	InputMap.action_add_event(action, ev)

func _add_joy_axis(action: String, axis: int, value: float) -> void:
	var ev := InputEventJoypadMotion.new()
	ev.axis = axis
	ev.axis_value = value
	InputMap.action_add_event(action, ev)

func _add_mouse_button(action: String, button: int) -> void:
	var ev := InputEventMouseButton.new()
	ev.button_index = button
	InputMap.action_add_event(action, ev)

func _describe_event(event: InputEvent) -> Dictionary:
	var data: Dictionary = {"type": event.get_class()}
	if event is InputEventKey:
		data["keycode"] = event.physical_keycode
		data["pressed"] = event.pressed
	elif event is InputEventMouseButton:
		data["button"] = event.button_index
		data["pressed"] = event.pressed
		data["position"] = event.position
	elif event is InputEventMouseMotion:
		data["position"] = event.position
		data["relative"] = event.relative
	elif event is InputEventScreenTouch:
		data["index"] = event.index
		data["pressed"] = event.pressed
		data["position"] = event.position
	elif event is InputEventScreenDrag:
		data["index"] = event.index
		data["position"] = event.position
	elif event is InputEventJoypadButton:
		data["button"] = event.button_index
		data["pressed"] = event.pressed
	elif event is InputEventJoypadMotion:
		data["axis"] = event.axis
		data["axis_value"] = snappedf(event.axis_value, 0.01)
	return data

func _input(event: InputEvent) -> void:
	VoidraLog.trace("INPUT", "input_event_raw", _describe_event(event))

	if event is InputEventMouseButton and event.pressed:
		var vp_size: Vector2 = get_viewport().get_visible_rect().size
		var pos: Vector2 = event.position
		var half_w: float = vp_size.x / 2.0
		var half_h: float = vp_size.y / 2.0
		var actions: Array[String] = []
		var quadrant := ""
		if pos.x < half_w and pos.y < half_h:
			quadrant = "top_left"
			Input.action_press("move_up")
			Input.action_press("move_left")
			actions = ["move_up", "move_left"]
		elif pos.x >= half_w and pos.y < half_h:
			quadrant = "top_right"
			Input.action_press("move_up")
			Input.action_press("move_right")
			actions = ["move_up", "move_right"]
		elif pos.x < half_w and pos.y >= half_h:
			quadrant = "bottom_left"
			Input.action_press("move_down")
			Input.action_press("move_left")
			actions = ["move_down", "move_left"]
		else:
			quadrant = "bottom_right"
			Input.action_press("move_down")
			Input.action_press("move_right")
			actions = ["move_down", "move_right"]
		VoidraLog.debug("INPUT", "pointer_quadrant", {
			"device": "mouse", "quadrant": quadrant,
			"position": pos, "actions": actions
		})
		_release_all.call_deferred()

	if event is InputEventScreenTouch and event.pressed:
		var vp_size2: Vector2 = get_viewport().get_visible_rect().size
		var pos2: Vector2 = event.position
		var half_w2: float = vp_size2.x / 2.0
		var half_h2: float = vp_size2.y / 2.0
		var actions2: Array[String] = []
		var quadrant2 := ""
		if pos2.x < half_w2 and pos2.y < half_h2:
			quadrant2 = "top_left"
			Input.action_press("move_up")
			Input.action_press("move_left")
			actions2 = ["move_up", "move_left"]
		elif pos2.x >= half_w2 and pos2.y < half_h2:
			quadrant2 = "top_right"
			Input.action_press("move_up")
			Input.action_press("move_right")
			actions2 = ["move_up", "move_right"]
		elif pos2.x < half_w2 and pos2.y >= half_h2:
			quadrant2 = "bottom_left"
			Input.action_press("move_down")
			Input.action_press("move_left")
			actions2 = ["move_down", "move_left"]
		else:
			quadrant2 = "bottom_right"
			Input.action_press("move_down")
			Input.action_press("move_right")
			actions2 = ["move_down", "move_right"]
		VoidraLog.debug("INPUT", "pointer_quadrant", {
			"device": "touch", "quadrant": quadrant2,
			"position": pos2, "actions": actions2
		})
		_release_all.call_deferred()

func _release_all() -> void:
	VoidraLog.trace("INPUT", "pointer_actions_released", {"actions": ["move_up", "move_right", "move_down", "move_left"]})
	Input.action_release("move_up")
	Input.action_release("move_right")
	Input.action_release("move_down")
	Input.action_release("move_left")

func is_action_pressed(action: String) -> bool:
	return Input.is_action_pressed(action)

func is_action_just_pressed(action: String) -> bool:
	return Input.is_action_just_pressed(action)
