extends Node
## Controlador de IA do Voidra.
## Assume a troca de faixas quando ligado (tecla Tab).
## Roda dentro do jogo — sem atraso de rede.
## Lê grade, espaçamento e faixa atual do VehicleController (padrão 96x96).

## Distância à frente para detectar perigo.
@export var check_distance: float = 30.0
## Quantas faixas ao redor do obstáculo a IA considera ao desviar.
@export var lane_neighborhood: int = 2

var _enabled: bool = false
var _ship: Node3D = null
var _vehicle: Node = null
## Espaçamento horizontal de faixa (reserva, se não vier do veículo).
@export var spacing_fallback_x: float = 18.0
## Espaçamento vertical de faixa (reserva, se não vier do veículo).
@export var spacing_fallback_y: float = 12.0

var _spacing: Vector2 = Vector2(18.0, 12.0)
var _grid: Vector2i = Vector2i(96, 96)
var _center: Vector2 = Vector2(17.5, 17.5)
var _current_lane_x: int = 17
var _current_lane_y: int = 17
var _last_best_lane: Vector2i = Vector2i(17, 17)
var _scores: Dictionary = {}  # reaproveitado a cada frame (evita alocar centenas de entradas)
var _held_actions: Dictionary = {}  # ações realmente pressionadas pela IA (hold até não serem mais desejadas)

func _ready() -> void:
	add_to_group("ai_controller")
	if not InputMap.has_action("ai_toggle"):
		InputMap.add_action("ai_toggle")
		var ev := InputEventKey.new()
		ev.physical_keycode = KEY_TAB
		InputMap.action_add_event("ai_toggle", ev)
	# O controlador da nave ainda pode estar em _ready; sincroniza no próximo frame.
	_spacing = Vector2(spacing_fallback_x, spacing_fallback_y)
	call_deferred("_sync_lane_geometry")
	_last_best_lane = Vector2i(int(_center.x), int(_center.y))

## Call down: o controlador da nave entrega as referências (sem get_parent()).
func configure_from_vehicle(vehicle: Node, ship: Node3D = null) -> void:
	_vehicle = vehicle
	_ship = ship
	VoidraLog.info("AI", "ai_ready", {
		"enabled": _enabled, "ship_found": _ship != null,
		"check_distance": check_distance, "grid": [_grid.x, _grid.y],
		"lane_spacing": [_spacing.x, _spacing.y], "center": [_center.x, _center.y]
	})

func _sync_lane_geometry() -> void:
	if _vehicle and _vehicle.has_method("get_grid_size"):
		var g = _vehicle.call("get_grid_size")
		if g is Vector2i:
			_grid = g
	if _vehicle and _vehicle.has_method("get_lane_spacing"):
		var s = _vehicle.call("get_lane_spacing")
		if s is Vector2:
			_spacing = s
	_center = Vector2(float(_grid.x - 1) * 0.5, float(_grid.y - 1) * 0.5)

func _process(_delta: float) -> void:
	if Input.is_action_just_pressed("ai_toggle"):
		_enabled = not _enabled
		if not _enabled:
			_release_all_actions()
		VoidraLog.info("AI", "ai_toggled", {
			"enabled": _enabled, "source": "keyboard", "score": Globals.score
		})

	if not _enabled:
		if not _held_actions.is_empty():
			_release_all_actions()  # desligou via TCP: solta tudo no próximo frame
		return

	_sync_lane_geometry()

	# Faixa atual: melhor ler o controlador do que inferir da posição.
	if _vehicle and _vehicle.has_method("get_lane"):
		var lane = _vehicle.call("get_lane")
		if lane is Vector2i:
			_current_lane_x = lane.x
			_current_lane_y = lane.y
	elif _ship:
		_current_lane_x = clampi(int(round(_ship.position.x / maxf(_spacing.x, 0.001) + _center.x)), 0, _grid.x - 1)
		_current_lane_y = clampi(int(round(_ship.position.y / maxf(_spacing.y, 0.001) + _center.y)), 0, _grid.y - 1)

	# Avaliação esparsa: custo O(obstáculos × vizinhança), NÃO O(faixas).
	# Só entram no cálculo as faixas centrais, a faixa atual e as vizinhanças
	# dos obstáculos próximos. A grade pode crescer sem aumentar o custo/frame.
	_scores.clear()
	var obstacles := get_tree().get_nodes_in_group("obstacle")
	var ship_pos: Vector3 = _ship.global_position if _ship else Vector3.ZERO
	var reach_x: float = _spacing.x * 0.5 + 1.0
	var reach_y: float = _spacing.y * 0.5 + 1.0
	var center_lo_x: int = int(floor(_center.x))
	var center_lo_y: int = int(floor(_center.y))
	var center_hi_x: int = mini(center_lo_x + 1, _grid.x - 1)
	var center_hi_y: int = mini(center_lo_y + 1, _grid.y - 1)
	var center_xs: Array[int] = [center_lo_x]
	var center_ys: Array[int] = [center_lo_y]
	if center_hi_x != center_lo_x:
		center_xs.append(center_hi_x)
	if center_hi_y != center_lo_y:
		center_ys.append(center_hi_y)
	for cx in center_xs:
		for cy in center_ys:
			_add_score(cx, cy, 4.0)  # viés central (2 em X + 2 em Y do algoritmo anterior)
	_add_score(_current_lane_x, _current_lane_y, 0.0)  # a faixa atual sempre compete
	# Rotas de escape a curta distância: garantem opção segura mesmo quando a
	# faixa atual e a central estão ameaçadas (custo fixo de 4 candidatos).
	var escape: int = maxi(1, lane_neighborhood) + 1
	for dx in [-escape, escape]:
		for dy in [-escape, escape]:
			_add_score(_current_lane_x + dx, _current_lane_y + dy, 0.0)

	for obs in obstacles:
		if not is_instance_valid(obs):
			continue
		var obs_pos: Vector3 = obs.global_position
		var dist: float = obs_pos.z - ship_pos.z
		if dist <= 0.0 or dist >= check_distance:
			continue
		var penalty := -20.0 / maxf(dist, 1.0)
		var sx: float = maxf(_spacing.x, 0.001)
		var sy: float = maxf(_spacing.y, 0.001)
		var ox: int = clampi(int(round(obs_pos.x / sx + _center.x)), 0, _grid.x - 1)
		var oy: int = clampi(int(round(obs_pos.y / sy + _center.y)), 0, _grid.y - 1)
		var radius: int = maxi(1, lane_neighborhood)
		for lx in range(maxi(0, ox - radius), mini(_grid.x - 1, ox + radius) + 1):
			var lane_x: float = (float(lx) - _center.x) * _spacing.x
			if absf(obs_pos.x - lane_x) >= reach_x:
				continue
			for ly in range(maxi(0, oy - radius), mini(_grid.y - 1, oy + radius) + 1):
				var lane_y: float = (float(ly) - _center.y) * _spacing.y
				if absf(obs_pos.y - lane_y) >= reach_y:
					continue
				_add_score(lx, ly, penalty)

	var best_x: int = center_lo_x
	var best_y: int = center_lo_y
	var best_score: float = -9999.0
	for key in _scores.keys():
		var lx: int = key / _grid.y
		var ly: int = key % _grid.y
		if _scores[key] > best_score:
			best_score = _scores[key]
			best_x = lx
			best_y = ly

	if VoidraLog.is_enabled(VoidraLog.LEVEL_TRACE, "AI"):
		var candidates: Dictionary = {}
		for key in _scores.keys():
			candidates["%d_%d" % [key / _grid.y, key % _grid.y]] = snappedf(_scores[key], 0.01)
		VoidraLog.trace("AI", "ai_frame", {
			"grid": [_grid.x, _grid.y],
			"current_lane": [_current_lane_x, _current_lane_y],
			"best_lane": [best_x, best_y], "best_score": snappedf(best_score, 0.01),
			"candidates": candidates, "candidate_count": candidates.size(),
			"obstacles": obstacles.size(), "evaluation": "sparse"
		})
	var best_lane := Vector2i(best_x, best_y)
	if best_lane != _last_best_lane:
		VoidraLog.debug("AI", "ai_decision_changed", {
			"from": _last_best_lane, "to": best_lane,
			"grid": [_grid.x, _grid.y], "score": snappedf(best_score, 0.01),
			"current": [_current_lane_x, _current_lane_y]
		})
		_last_best_lane = best_lane

	# Simula input mantendo a ação pressionada até ela deixar de ser desejada.
	# Antes cada ação era pressionada e solta no mesmo frame (call_deferred), então
	# o controlador da nave nunca chegava a ler o Input.action_press.
	var desired: Dictionary = {}
	if best_x < _current_lane_x:
		desired["move_left"] = true
	elif best_x > _current_lane_x:
		desired["move_right"] = true
	if best_y > _current_lane_y:
		desired["move_up"] = true
	elif best_y < _current_lane_y:
		desired["move_down"] = true

	# Turbo: quando a melhor faixa está livre e a velocidade está abaixo do cruzeiro,
	# a IA segura boost + turbo (RB + RT) até a nave acelerar.
	var speed: float = float(_vehicle.get("_flight_speed")) if _vehicle else 0.0
	var cruise: float = float(_vehicle.get("speed")) if _vehicle else 12.0
	if best_score >= 0.0 and speed < cruise * 0.9:
		desired["boost"] = true
		desired["turbo"] = true

	_apply_actions(desired)

func _add_score(lane_x: int, lane_y: int, delta: float) -> void:
	# Chave inteira packed: evita alocar strings por faixa e mantém o Dictionary pequeno.
	var key: int = clampi(lane_x, 0, _grid.x - 1) * _grid.y + clampi(lane_y, 0, _grid.y - 1)
	_scores[key] = _scores.get(key, 0.0) + delta

func _log_ai_action(action: String) -> void:
	VoidraLog.debug("AI", "ai_action", {
		"action": action, "from_lane": [_current_lane_x, _current_lane_y],
		"grid": [_grid.x, _grid.y], "source": "ai", "enabled": _enabled
	})

func _apply_actions(desired: Dictionary) -> void:
	# Solta só o que saiu do conjunto desejado; mantém o resto pressionado entre frames.
	for action in _held_actions.keys():
		if not desired.has(action):
			Input.action_release(action)
			VoidraLog.trace("AI", "ai_action_released", {"action": action})
			_held_actions.erase(action)
	for action in desired.keys():
		if not _held_actions.has(action):
			Input.action_press(action)
			_log_ai_action(action)
			_held_actions[action] = true

func _release_all_actions() -> void:
	_apply_actions({})

# A nave não recebe override de cor: usa os materiais do GLB fighter03.
