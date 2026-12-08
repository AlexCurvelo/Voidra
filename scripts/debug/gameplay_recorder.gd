extends Node
## Gravador de gameplay - registra tudo para treinar/alimentar um "jogador IA" (player2).
##
## Inclui:
##   - INPUTS: todo evento de teclado/mouse/joypad/gatilho + quais acoes do InputMap
##     estao pressionadas/just pressed (move_*, boost, brake, turbo, fire, restart).
##   - POSICAO: pose da nave (ship), faixa (lane), offset, velocidade, progresso,
##     score, collision meter, stun, potencia/turbo...
##   - AREA VISIVEL: TODO objeto visivel na viewport (obstaculos + meteoros + nave):
##     posicao mundial, posicao em tela (pixels), `behind`, `visible`, tier, diametro,
##     raio, `astro_class`, `parts`, velocidade...
##
## Saida (sem poluir logs do jogo):
##   - arquivo JSONL `user://voidra/recordings/<session>.jsonl` (1 evento por linha);
##   - tambem emite no `VoidraLog` (categoria `RECORDER`) no nivel TRACE/DEBUG.
##
## Player2: o consumidor externo (IA) pode reproduzir `inputs` + `snapshot.visible`
## e injetar acoes por TCP `game_server` (`move_*`,`boost`,`brake`,`turbo`,`fire`,
## `restart`,`boost_release`,`turbo_release`) ou MCP `input.simulate`; este recorder
## marca `player` (default "player1") para distinguir player1 x player2.

const ACTIONS: Array[String] = [
	"move_left", "move_right", "move_up", "move_down",
	"boost", "brake", "turbo", "fire", "restart",
]

const OBSTACLE_GROUPS: Array[String] = ["obstacle", "meteor"]

## Liga/desliga a gravação de gameplay.
@export var recording: bool = false
## Tempo entre um registro e outro.
@export var snapshot_interval: float = 0.25
## Incluir objetos visíveis na área da tela.
@export var include_visible_area: bool = true
## Incluir inputs brutos (teclas/ações).
@export var include_raw_inputs: bool = true
## Também enviar registros para o log do Voidra.
@export var mirror_to_voidra_log: bool = true
## Salvar gravação em arquivo.
@export var file_enabled: bool = true
## Nome/etiqueta do jogador nos registros.
@export var player: String = "player1"
## Tipo do jogador: humano ou NPC.
@export var actor_type: String = "human"
## Placar usado (único).
@export var scoreboard: String = "single"

func set_player(p_name: String, p_actor_type: String = "human") -> void:
	player = p_name
	actor_type = p_actor_type

func single_score() -> int:
	if Globals != null and "score" in Globals:
		return int(Globals.score)
	return int(_num(_controller, "_score")) if _controller != null else 0

var recording_path: String = ""

var _file: FileAccess = null
var _timer: float = 0.0
var _start_ms: int = 0
var _session_id: String = ""
var _controller: Node = null
var _events_written: int = 0

func _ready() -> void:
	# Só em debug/editor (não em export release).
	if not OS.is_debug_build():
		recording = false
		set_process(false)
		set_process_input(false)
		return
	_start_ms = Time.get_ticks_msec()
	_session_id = Time.get_datetime_string_from_system(false, true).replace(":", "-").replace(" ", "_")
	_resolve_controller()
	if file_enabled:
		_open_file()
	_emit("recorder_ready", {
		"actions": ACTIONS, "player": player,
		"snapshot_interval": snapshot_interval, "visible_area": include_visible_area,
		"path": recording_path,
	})

func _process(delta: float) -> void:
	if not recording:
		return
	if _controller == null or not is_instance_valid(_controller):
		_resolve_controller()
	_timer += delta
	if _timer < snapshot_interval:
		return
	_timer = 0.0
	_emit("snapshot", _snapshot())

func _exit_tree() -> void:
	if _file != null:
		_file.flush()
		_file.close()
		_file = null

# ---- INPUTS -----------------------------------------------------------------

func _input(event: InputEvent) -> void:
	if not recording or not include_raw_inputs:
		return
	var info: Dictionary = {"type": event.get_class()}
	if event is InputEventKey:
		info["keycode"] = event.keycode
		info["physical_keycode"] = event.physical_keycode
		info["key_label"] = event.key_label
		info["pressed"] = event.pressed
		info["echo"] = event.echo
		info["key_name"] = OS.get_keycode_string(event.physical_keycode)
		info["shift"] = event.shift_pressed
		info["ctrl"] = event.ctrl_pressed
		info["alt"] = event.alt_pressed
		info["meta"] = event.meta_pressed
	elif event is InputEventMouseButton:
		info["button_index"] = event.button_index
		info["pressed"] = event.pressed
		info["position"] = _vec2(event.position)
		info["button_mask"] = event.button_mask
		info["double_click"] = event.double_click
	elif event is InputEventMouseMotion:
		info["position"] = _vec2(event.position)
		info["relative"] = _vec2(event.relative)
		info["button_mask"] = event.button_mask
	elif event is InputEventJoypadButton:
		info["button_index"] = event.button_index
		info["pressed"] = event.pressed
		info["device"] = event.device
	elif event is InputEventJoypadMotion:
		info["axis"] = event.axis
		info["axis_value"] = snappedf(event.axis_value, 0.001)
		info["device"] = event.device
	elif event is InputEventScreenTouch:
		info["pressed"] = event.pressed
		info["position"] = _vec2(event.position)
		info["index"] = event.index
	else:
		return  # ignora eventos sem interesse
	_emit("input", info)

func _snapshot() -> Dictionary:
	var c := _controller
	var ship: Node3D = _ship()
	var cam := _camera()
	var snap := {
		"player": player,
		"actor_type": actor_type,
		"scoreboard": scoreboard,
		"single_score": single_score(),
		"time_s": snappedf((Time.get_ticks_msec() - _start_ms) / 1000.0, 0.001),
		"frame": Engine.get_process_frames(),
		"actions_pressed": _actions_pressed(),
		"actions_just_pressed": _actions_just_pressed(),
	}
	if ship != null:
		snap["ship"] = {
			"global_position": _vec3(ship.global_position),
			"position": _vec3(ship.position),
			"basis_x": _vec3(ship.global_basis.x),
			"basis_y": _vec3(ship.global_basis.y),
			"basis_z": _vec3(ship.global_basis.z),
			"rotation_deg": _vec3(Vector3(ship.global_rotation_degrees.x, ship.global_rotation_degrees.y, ship.global_rotation_degrees.z)),
		}
	if c != null:
		snap["vehicle"] = {
			"progress": snappedf(_num(c, "_total_progress"), 0.01),
			"score": single_score(),
			"alive": bool(c.get("_alive")) if c.get("_alive") != null else true,
			"stun_timer": snappedf(_num(c, "_stun_timer"), 0.001),
			"flight_speed": snappedf(_num(c, "_flight_speed"), 0.01),
			"vel_x": snappedf(_num(c, "_vel_x"), 0.01),
			"vel_y": snappedf(_num(c, "_vel_y"), 0.01),
			"target_offset": _vec3(c.get("_target_offset")),
			"current_offset": _vec3(c.get("_current_offset")),
			"lane_x": int(_num(c, "_lane_x", -1)),
			"lane_y": int(_num(c, "_lane_y", -1)),
			"grid": _vec2i(c.get("grid_columns"), c.get("grid_rows")),
			"collision_meter": snappedf(_num(c, "_collision_meter"), 0.01),
			"boosting": bool(c.get("_boosting")),
			"braking": bool(c.get("_braking")),
			"turbo_active": bool(c.get("_turbo_active")),
			"target_power": snappedf(_num(c, "_target_power"), 0.01),
			"speed_ratio": snappedf(_num(c, "_speed_ratio"), 0.01),
			"restart_pending": bool(c.get("_restart_pending")),
		}
	if include_visible_area:
		snap["visible_area"] = _visible_area(ship, cam)
	return snap

func _visible_area(ship: Node3D, cam: Camera3D) -> Dictionary:
	var viewport: Vector2 = Vector2(1280.0, 720.0)
	var vp := get_viewport()
	if vp != null:
		viewport = vp.get_visible_rect().size
	var out := {
		"viewport_size": _vec2(viewport),
		"count": 0, "obstacle_count": 0, "meteor_count": 0,
		"objects": [],
	}
	var objects: Array = []
	if ship != null:
		var ship_obj := {"kind": "ship", "name": ship.name, "visible": ship.visible}
		if cam != null:
			ship_obj["screen_px"] = _vec2(cam.unproject_position(ship.global_position))
			ship_obj["behind"] = cam.is_position_behind(ship.global_position)
			ship_obj["in_frustum"] = cam.is_position_in_frustum(ship.global_position)
		objects.append(ship_obj)
	for group in OBSTACLE_GROUPS:
		for n in get_tree().get_nodes_in_group(group):
			if n == null or not is_instance_valid(n) or not (n is Node3D):
				continue
			var obj: Dictionary = _object_info(n as Node3D, group, cam, viewport)
			if obj.get("visible_in_viewport", false):
				objects.append(obj)
				if group == "obstacle":
					out["obstacle_count"] += 1
				else:
					out["meteor_count"] += 1
	out["objects"] = objects
	out["count"] = objects.size()
	return out

func _object_info(n: Node3D, group: String, cam: Camera3D, viewport: Vector2) -> Dictionary:
	var world := n.global_position
	var obj := {
		"kind": group, "name": n.name,
		"world": _vec3(world),
		"global_scale": _vec3(n.global_transform.basis.get_scale()),
		"screen_px": [-1.0, -1.0],
		"behind": false, "in_frustum": false, "visible_in_viewport": false, "node_visible": n.visible,
		"group": group,
	}
	# info procedural se existir
	for key in ["radius", "tier", "astro_class", "parts", "diameter_m"]:
		var v = n.get(key)
		if v != null:
			obj[key] = v
	if n.has_method("is_lethal"):
		obj["lethal"] = n.call("is_lethal")
	if cam != null:
		var screen: Vector2 = cam.unproject_position(world)  # pixels
		obj["screen_px"] = _vec2(screen)
		obj["behind"] = cam.is_position_behind(world)
		obj["in_frustum"] = cam.is_position_in_frustum(world)
		var inside := screen.x >= 0.0 and screen.x <= viewport.x and screen.y >= 0.0 and screen.y <= viewport.y
		obj["visible_in_viewport"] = (not obj["behind"]) and inside and n.visible
	return obj

# ---- INPUT query ------------------------------------------------------------

func _actions_pressed() -> Array:
	var out := []
	for a in ACTIONS:
		if InputMap.has_action(a) and Input.is_action_pressed(a):
			out.append(a)
	return out

func _actions_just_pressed() -> Array:
	var out := []
	for a in ACTIONS:
		if InputMap.has_action(a) and Input.is_action_just_pressed(a):
			out.append(a)
	return out

# ---- emission ---------------------------------------------------------------

func _emit(event: String, data: Dictionary) -> void:
	var entry := {
		"t": snappedf((Time.get_ticks_msec() - _start_ms) / 1000.0, 0.001),
		"frame": Engine.get_process_frames(),
		"event": event,
		"player": player,
		"actor_type": actor_type,
		"scoreboard": scoreboard,
		"single_score": single_score(),
		"data": data,
	}
	_write(entry)
	if mirror_to_voidra_log and VoidraLog != null:
		# TRACE alto volume; recorder tem arquivo próprio.
		VoidraLog.log_event(VoidraLog.LEVEL_TRACE, "RECORDER", event, data)

func _write(entry: Dictionary) -> void:
	if _file != null:
		_file.store_line(JSON.stringify(entry))
		_events_written += 1
		if _events_written % 64 == 0:
			_file.flush()

func _open_file() -> void:
	var dir := ProjectSettings.globalize_path("user://voidra/recordings")
	DirAccess.make_dir_recursive_absolute(dir)
	var rel := "user://voidra/recordings/voidra-rec-" + _session_id + ".jsonl"
	_file = FileAccess.open(rel, FileAccess.WRITE)
	recording_path = ProjectSettings.globalize_path(rel) if _file else ""
	if _file == null:
		push_warning("GameplayRecorder: could not open " + rel)

# ---- helpers ----------------------------------------------------------------

func _resolve_controller() -> void:
	_controller = null
	if is_inside_tree():
		_controller = get_tree().get_first_node_in_group("vehicle_controller")

func _ship() -> Node3D:
	var c := _controller
	if c != null:
		var s = c.get("_ship")
		if s != null and s is Node3D:
			return s as Node3D
		return c.get_node_or_null("Ship") as Node3D
	return null

func _camera() -> Camera3D:
	var c := _controller
	if c != null:
		var cam = c.get("_camera")
		if cam != null and cam is Camera3D:
			return cam as Camera3D
		if c.has_method("meteor_camera"):
			var mc = c.call("meteor_camera")
			if mc != null and mc is Camera3D:
				return mc as Camera3D
	var ship := _ship()
	if ship != null:
		var found := ship.get_node_or_null("Camera3D")
		if found is Camera3D:
			return found as Camera3D
	return null

func _num(c: Node, key: String, def: float = 0.0) -> float:
	var v = c.get(key)
	if v == null:
		return def
	if v is bool or v is int or v is float:
		return float(v)
	return def

func _vec2(v: Variant) -> Array:
	if v is Vector2:
		return [snappedf(v.x, 0.001), snappedf(v.y, 0.001)]
	if v is Vector2i:
		return [v.x, v.y]
	return [0.0, 0.0]

func _vec2i(x: Variant, y: Variant) -> Array:
	return [int(float(x)) if x != null else 0, int(float(y)) if y != null else 0]

func _vec3(v: Variant) -> Array:
	if v is Vector3:
		return [snappedf(v.x, 0.001), snappedf(v.y, 0.001), snappedf(v.z, 0.001)]
	if v is Vector3i:
		return [v.x, v.y, v.z]
	return [0.0, 0.0, 0.0]
