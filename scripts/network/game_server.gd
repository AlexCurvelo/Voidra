extends Node
## Fast game control server for Voidra.
## TCP server on port 7777. Newline-delimited JSON protocol.
## Designed for AI/automated testing with low latency (~1-10ms).
##
## Protocol:
##   Client sends: {"cmd": "state"}\n
##   Server responds: {"ship_x":0,"ship_y":0,"timer":25.3,"score":100,"progress":50.0,"alive":true,"obstacles":[{"x":2,"y":0,"z":10}]}\n
##   Client sends: {"cmd": "move_left"}\n
##   Server responds: {"ok":true}\n
##   Client sends: {"cmd": "play"}\n
##   Server responds: {"ok":true}\n

const PORT := 7777
const MAX_CLIENTS := 4

var _server: TCPServer
var _peers: Array[StreamPeerTCP] = []
var _buffers: Array[String] = []

func _ready() -> void:
	_server = TCPServer.new()
	var err := _server.listen(PORT)
	if err != OK:
		VoidraLog.error("NETWORK", "tcp_listen_failed", {"port": PORT, "error": err})
		return
	VoidraLog.info("NETWORK", "tcp_listening", {"port": PORT, "max_clients": MAX_CLIENTS})

func _process(_delta: float) -> void:
	# Accept new connections
	while _server.is_connection_available():
		var peer := _server.take_connection()
		if peer:
			_peers.append(peer)
			_buffers.append("")
			VoidraLog.info("NETWORK", "tcp_client_connected", {
				"peer_index": _peers.size() - 1, "total": _peers.size()
			})

	# Read data from each peer
	var to_remove: Array[int] = []
	for i in range(_peers.size()):
		var peer := _peers[i]
		if not peer:
			to_remove.append(i)
			continue
		peer.poll()
		var status := peer.get_status()
		if status == StreamPeerTCP.STATUS_ERROR or status == StreamPeerTCP.STATUS_NONE:
			to_remove.append(i)
			continue
		if status != StreamPeerTCP.STATUS_CONNECTED:
			continue
		var available := peer.get_available_bytes()
		if available > 0:
			var data := peer.get_utf8_string(available)
			_buffers[i] += data
			# Process complete lines
			while _buffers[i].find("\n") != -1:
				var idx := _buffers[i].find("\n")
				var line := _buffers[i].substr(0, idx).strip_edges()
				_buffers[i] = _buffers[i].substr(idx + 1)
				if line.length() > 0:
					VoidraLog.trace("NETWORK", "tcp_raw_input", {
						"peer": i, "bytes": line.length(), "line": line
					})
					_handle_command(i, line)

	# Remove disconnected peers (reverse order)
	to_remove.sort()
	to_remove.reverse()
	for i in to_remove:
		if i < _peers.size():
			var peer := _peers[i]
			if peer:
				peer.disconnect_from_host()
			_peers.remove_at(i)
			_buffers.remove_at(i)
			VoidraLog.info("NETWORK", "tcp_client_disconnected", {
				"peer_index": i, "remaining": _peers.size()
			})

func _handle_command(peer_idx: int, line: String) -> void:
	var json := JSON.new()
	var err := json.parse(line)
	if err != OK:
		VoidraLog.warn("NETWORK", "tcp_invalid_json", {"peer": peer_idx, "line": line})
		_send_response(peer_idx, {"error": "invalid json"})
		return

	var cmd: Dictionary = json.data if json.data is Dictionary else {}
	var action: String = cmd.get("cmd", "")
	VoidraLog.info("NETWORK", "tcp_command", {
		"peer": peer_idx, "cmd": action, "fields": cmd.keys()
	})

	match action:
		"state":
			_send_response(peer_idx, _get_state())
		"move_left":
			Input.action_press("move_left")
			_release_deferred("move_left")
			_send_response(peer_idx, {"ok": true})
		"move_right":
			Input.action_press("move_right")
			_release_deferred("move_right")
			_send_response(peer_idx, {"ok": true})
		"move_up":
			Input.action_press("move_up")
			_release_deferred("move_up")
			_send_response(peer_idx, {"ok": true})
		"move_down":
			Input.action_press("move_down")
			_release_deferred("move_down")
			_send_response(peer_idx, {"ok": true})
		"turbo":
			Input.action_press("turbo")
			_send_response(peer_idx, {"ok": true})
		"turbo_release":
			Input.action_release("turbo")
			_send_response(peer_idx, {"ok": true})
		"boost":
			Input.action_press("boost")
			# Desarma a deriva imediatamente (não espera o _process do ship_tumble).
			var ship := _get_ship()
			var hull := ship.get_node_or_null("Hull") if ship else null
			if hull and hull.has_method("disarm_drift"):
				hull.call("disarm_drift")
			_send_response(peer_idx, {"ok": true})
		"boost_release":
			Input.action_release("boost")
			_send_response(peer_idx, {"ok": true})
		"brake":
			Input.action_press("brake")
			_send_response(peer_idx, {"ok": true})
		"brake_release":
			Input.action_release("brake")
			_send_response(peer_idx, {"ok": true})
		"fire":
			var vc := _get_vehicle_controller()
			if vc and vc.has_method("fire_weapon"):
				vc.call("fire_weapon")
				_send_response(peer_idx, {"ok": true,
					"weapon": vc.call("weapon_state") if vc.has_method("weapon_state") else {}})
			else:
				_send_response(peer_idx, {"error": "vehicle controller not found"})
		"fire_charged":
			var vc := _get_vehicle_controller()
			if vc and vc.has_method("fire_charged_weapon"):
				vc.call("fire_charged_weapon")
				_send_response(peer_idx, {"ok": true,
					"weapon": vc.call("weapon_state") if vc.has_method("weapon_state") else {}})
			else:
				_send_response(peer_idx, {"error": "vehicle controller not found"})
		"spawn_monster":
			var vc := _get_vehicle_controller()
			if vc and vc.has_method("spawn_monster_ahead"):
				_send_response(peer_idx, {"ok": true,
					"monster": vc.call("spawn_monster_ahead", float(cmd.get("distance", 1200.0)))})
			else:
				_send_response(peer_idx, {"error": "vehicle controller not found"})
		"force_collision":
			var vc := _get_vehicle_controller()
			if vc and vc.has_method("force_collision_ahead"):
				_send_response(peer_idx, {"ok": true,
					"collision": vc.call("force_collision_ahead", float(cmd.get("distance", 80.0)))})
			else:
				_send_response(peer_idx, {"error": "vehicle controller not found"})
		"spawn_meteor":
			var vc := _get_vehicle_controller()
			if vc and vc.has_method("spawn_meteor_ahead"):
				_send_response(peer_idx, {"ok": true,
					"meteor": vc.call("spawn_meteor_ahead",
						float(cmd.get("distance", -1.0)), str(cmd.get("variant", "")))})
			else:
				_send_response(peer_idx, {"error": "vehicle controller not found"})
		"meteor_swarm":
			var vc := _get_vehicle_controller()
			if vc and vc.has_method("spawn_meteor_swarm"):
				_send_response(peer_idx, {"ok": true,
					"swarm": vc.call("spawn_meteor_swarm", int(cmd.get("count", 5)))})
			else:
				_send_response(peer_idx, {"error": "vehicle controller not found"})
		"force_meteor_collision":
			var vc := _get_vehicle_controller()
			if vc and vc.has_method("force_meteor_collision_ahead"):
				_send_response(peer_idx, {"ok": true,
					"collision": vc.call("force_meteor_collision_ahead",
						float(cmd.get("distance", 140.0)))})
			else:
				_send_response(peer_idx, {"error": "vehicle controller not found"})
		"meteor_state":
			var vc := _get_vehicle_controller()
			if vc and vc.has_method("meteor_state"):
				_send_response(peer_idx, {"ok": true, "meteors": vc.call("meteor_state")})
			else:
				_send_response(peer_idx, {"error": "vehicle controller not found"})
		"ai_toggle":
			var ai := _get_ai_controller()
			if ai:
				ai._enabled = not ai._enabled
				if not ai._enabled and ai.has_method("_release_all_actions"):
					ai.call("_release_all_actions")
				_send_response(peer_idx, {"ok": true, "ai_enabled": ai._enabled})
			else:
				_send_response(peer_idx, {"error": "AI controller not found"})
		"play":
			# Restart the game
			var vc := _get_vehicle_controller()
			if vc and vc.has_method("_restart"):
				vc._restart()
			_send_response(peer_idx, {"ok": true})
		"stop":
			_send_response(peer_idx, {"ok": true})
		"ping":
			_send_response(peer_idx, {"pong": true})
		"logs":
			# Live query: {"cmd":"logs","n":50,"level":"TRACE","category":"AI"}
			_send_response(peer_idx, {
				"ok": true,
				"logs": VoidraLog.recent(int(cmd.get("n", 50)),
					str(cmd.get("level", "")), str(cmd.get("category", ""))),
				"stats": VoidraLog.stats()
			})
		"log_config":
			# {"cmd":"log_config","level":"TRACE"|"filter":"AI,INPUT"|"trace":true|"console":false|"file":false}
			var changed := {}
			if cmd.has("level"):
				changed["level"] = VoidraLog.set_level(str(cmd.get("level", "INFO")))
			if cmd.has("filter"):
				VoidraLog.set_filter(str(cmd.get("filter", "")))
				changed["filter"] = true
			if cmd.has("trace"):
				var trace_on := bool(cmd.get("trace", false))
				VoidraLog.set_level("TRACE" if trace_on else "INFO")
				changed["trace"] = trace_on
			if cmd.has("console"):
				VoidraLog.set_console(bool(cmd.get("console", true)))
				changed["console"] = true
			if cmd.has("file"):
				VoidraLog.set_file(bool(cmd.get("file", true)))
				changed["file"] = true
			_send_response(peer_idx, {
				"ok": true, "changed": changed, "config": VoidraLog.config()
			})
		"log_stats":
			_send_response(peer_idx, {"ok": true, "stats": VoidraLog.stats()})
		"log_clear":
			VoidraLog.clear()
			_send_response(peer_idx, {"ok": true, "cleared": true})
		_:
			_send_response(peer_idx, {"error": "unknown command: " + action})

func _get_state() -> Dictionary:
	var state := {
		"alive": true,
		"ship_x": 0.0,
		"ship_y": 0.0,
		"ship_z": 0.0,
		"timer": 0.0,
		"score": 0,
		"progress": 0.0,
		"lane_x": 17,
		"lane_y": 17,
		"grid": [36, 36],
		"ai_enabled": false,
		"flight": {"speed": 0.0, "power": 1.0, "axes": [0.0, 0.0],
			"boost": false, "brake": false, "speed_ratio": 1.0, "target_power": 1.0,
			"accel_time": 0.3, "brake_time": 0.45, "boost_speed_ratio": 10.0},
		"physics": {"ship_body": {}, "last_impact": {}, "last_obstacle_collision": {}, "spawn_ranges": {}, "spawn_state": {}, "max_impact_jolt": 30.0, "ricochet_lateral_cap": 60.0, "collision_power": 0.0, "max_debris": 50},
		"weapon": {"shots": 0, "modules_per_shot": 10, "interval_s": 0.2,
			"range": 600.0, "aim_cone_deg": 45.0, "avg_frame_ms": 0.0, "last_shot": {}},
		"danger": {"level": 0.0, "level_max": 100.0, "percent": 0.0, "in_critical_zone": false},
		"collision": {"meter": 0.0, "meter_max": 100.0, "percent": 0.0},
		"run": {"run_id": "", "started_at_ms": 0, "elapsed_s": 0.0, "time_to_danger_100_s": null, "time_to_collision_max_s": null, "game_over_reason": null, "game_over_at_s": null},
		"obstacles": [],
		"debris_count": 0
	}

	# Find the vehicle controller
	var vc := _get_vehicle_controller()
	if vc:
		state["progress"] = vc._total_progress if "_total_progress" in vc else 0.0
		state["timer"] = 0.0  # timer removido do gameplay; campo mantido no protocolo
		state["score"] = vc._score if "_score" in vc else 0
		state["alive"] = vc._alive if "_alive" in vc else true
		state["lane_x"] = vc._lane_x if "_lane_x" in vc else 17
		state["lane_y"] = vc._lane_y if "_lane_y" in vc else 17
		if vc.has_method("get_grid_size"):
			var g = vc.call("get_grid_size")
			if g is Vector2i:
				state["grid"] = [g.x, g.y]
		var flight = vc._flight if "_flight" in vc else null  # dinâmico: fallback null não infere tipo
		if flight:
			var axes: Vector2 = flight.steer_axes()
			state["flight"] = {
				"speed": snappedf(vc._flight_speed if "_flight_speed" in vc else 0.0, 0.01),
				"power": snappedf(flight.power_value(), 0.01),
				"thrust": snappedf(flight.thrust_ratio(), 0.01),
				"axes": [snappedf(axes.x, 0.01), snappedf(axes.y, 0.01)],
				"boost": vc._boosting if "_boosting" in vc else false,
				"brake": vc._braking if "_braking" in vc else false,
				"turbo": vc._turbo_active if "_turbo_active" in vc else false,
				"turbo_multiplier": snappedf(vc.turbo_max_multiplier if "turbo_max_multiplier" in vc and (vc._turbo_active if "_turbo_active" in vc else false) else 1.0, 0.01),
				"turbo_cooldown": vc._turbo_on_cooldown if "_turbo_on_cooldown" in vc else false,
				"turbo_cooldown_timer": snappedf(vc._turbo_cooldown_timer if "_turbo_cooldown_timer" in vc else 0.0, 0.01),
				"speed_ratio": snappedf(vc._speed_ratio if "_speed_ratio" in vc else 1.0, 0.01),
				"target_power": snappedf(vc._target_power if "_target_power" in vc else 1.0, 0.01),
				"accel_time": snappedf(vc.accel_time if "accel_time" in vc else 0.3, 0.01),
				"brake_time": snappedf(vc.brake_time if "brake_time" in vc else 0.45, 0.01),
				"coast_time_per_ratio": snappedf(vc.coast_time_per_ratio if "coast_time_per_ratio" in vc else 0.3, 0.01),
				"coasting": vc._coasting if "_coasting" in vc else false,
				"boost_speed_ratio": snappedf(vc.boost_speed_ratio if "boost_speed_ratio" in vc else 10.0, 0.01)
			}
		var ship_body = vc.ship_body if "ship_body" in vc else null
		if ship_body and ship_body.has_method("to_dict"):
			state["physics"] = {
				"ship_body": ship_body.call("to_dict"),
				"max_impact_jolt": vc.max_impact_jolt if "max_impact_jolt" in vc else 30.0,
				"ricochet_lateral_cap": vc.ricochet_lateral_cap if "ricochet_lateral_cap" in vc else 60.0,
				"last_impact": vc._last_impact if "_last_impact" in vc else {},
				"last_obstacle_collision": vc._last_obstacle_collision if "_last_obstacle_collision" in vc else {},
				"collision_power": snappedf(vc.collision_power if "collision_power" in vc else 0.55, 0.01),
				"collision_speed_loss_ratio": snappedf(vc.collision_speed_loss_ratio if "collision_speed_loss_ratio" in vc else 0.85, 0.01),
				"spawn_ranges": vc.call("spawn_ranges") if vc.has_method("spawn_ranges") else {},
				"spawn_state": vc.call("spawn_state") if vc.has_method("spawn_state") else {},
				"max_debris": vc.max_debris if "max_debris" in vc else 50
			}
		if vc.has_method("weapon_state"):
			state["weapon"] = vc.call("weapon_state")
		if vc.has_method("telemetry_snapshot"):
			var snap = vc.call("telemetry_snapshot")
			if snap is Dictionary:
				state["danger"] = snap.get("danger", state["danger"])
				state["collision"] = snap.get("collision", state["collision"])
				state["run"] = snap.get("run", state["run"])

	# Find the ship
	var ship := _get_ship()
	if ship:
		state["ship_x"] = ship.position.x
		state["ship_y"] = ship.position.y
		state["ship_z"] = ship.position.z

	# Tumbling (rotação livre sem torque do casco visual).
	var hull := ship.get_node_or_null("Hull") if ship else null
	if hull and hull.has_method("get_tumble_state"):
		state["tumble"] = hull.call("get_tumble_state")

	# Find obstacles
	var obstacles := get_tree().get_nodes_in_group("obstacle")
	state["debris_count"] = get_tree().get_nodes_in_group("debris").size()
	state["impact_flash_count"] = get_tree().get_nodes_in_group("impact_flash").size()
	var vc_node := _get_vehicle_controller()
	if vc_node:
		if "_impact_system" in vc_node and vc_node._impact_system and vc_node._impact_system.has_method("pool_stats"):
			var ps: Dictionary = vc_node._impact_system.call("pool_stats")
			state["debris_pool"] = int(ps.get("debris_pool", 0))
			state["impact_flash_pool"] = int(ps.get("impact_flash_pool", 0))
		else:
			state["debris_pool"] = vc_node._debris_pool.size() if "_debris_pool" in vc_node else 0
			state["impact_flash_pool"] = vc_node._impact_flash_pool.size() if "_impact_flash_pool" in vc_node else 0
	var obs_list: Array = []
	for obs in obstacles:
		# Meteoros têm telemetria própria em state.meteors.
		if "kind" in obs and str(obs.get("kind")) == "meteor":
			continue
		var entry := {
			"x": obs.global_position.x,
			"y": obs.global_position.y,
			"z": obs.global_position.z,
			"lethal": obs.lethal if "lethal" in obs else true,
			"sector": obs.sector if "sector" in obs else 0,
			"hibernated": obs.hibernated if "hibernated" in obs else false,
			"lod_level": obs.lod_level if "lod_level" in obs else 1,
			"tier": str(obs.get("tier")) if "tier" in obs else "",
			"monster": bool(obs.get("monster")) if "monster" in obs else false,
			"parts": int(obs.get("body").parts) if "body" in obs and obs.get("body") else 0,
			"radius": snappedf(obs.radius if "radius" in obs else 0.6, 0.01),
			"emerging": bool(obs.get("emerging")) if "emerging" in obs else false
		}
		if vc and vc.has_method("asteroid_class_for_obstacle"):
			var astro: Dictionary = vc.call("asteroid_class_for_obstacle", obs)
			entry["diameter_m"] = astro.get("diameter_m", 0.0)
			entry["astro_class"] = astro.get("astro_class", "")
		if vc and vc.has_method("toroidal_lane"):
			var lane: Vector2i = vc.call("toroidal_lane", obs.global_position)
			entry["grid_lane"] = [lane.x, lane.y]
		var obs_body = obs.get("body") if "body" in obs else null
		if obs_body and obs_body.has_method("to_dict"):
			entry["body"] = obs_body.call("to_dict")
			entry["velocity"] = [
				snappedf(obs.velocity.x, 0.01), snappedf(obs.velocity.y, 0.01),
				snappedf(obs.velocity.z, 0.01)
			]
		if obs.tumble:
			entry["tumble"] = obs.tumble.state()
		obs_list.append(entry)
	state["obstacles"] = obs_list
	if vc and vc.has_method("meteor_state"):
		state["meteors"] = vc.call("meteor_state")
	if vc and vc.has_method("spawn_horizon"):
		var cam := _get_camera()
		state["spawn"] = {
			"horizon": snappedf(float(vc.call("spawn_horizon")), 0.01),
			"grid": vc.call("get_grid_size") if vc.has_method("get_grid_size") else [],
			"far": float(cam.far) if cam and "far" in cam else 0.0,
			"emerging": obs_list.filter(func(o): return bool(o.get("emerging", false))).size(),
			"spawners": ["asteroides", "meteoros"]
		}
	state["logs"] = {
		"level": VoidraLog.get_level_name(), "buffered": VoidraLog.entry_count(),
		"path": VoidraLog.log_file_path()
	}

	# AI state
	var ai := _get_ai_controller()
	if ai:
		state["ai_enabled"] = ai._enabled if "_enabled" in ai else false

	return state

func _send_response(peer_idx: int, data: Dictionary) -> void:
	if peer_idx >= _peers.size():
		return
	var peer := _peers[peer_idx]
	if not peer or peer.get_status() != StreamPeerTCP.STATUS_CONNECTED:
		return
	var json_str := JSON.stringify(data)
	peer.put_data((json_str + "\n").to_utf8_buffer())
	VoidraLog.debug("NETWORK", "tcp_response", {
		"peer": peer_idx, "bytes": json_str.length(), "keys": data.keys()
	})

func _scene_root() -> Node:
	var root := get_tree().current_scene
	if root:
		return root
	return get_node_or_null("/root/Main")

func _get_vehicle_controller() -> Node:
	var by_group := get_tree().get_first_node_in_group("vehicle_controller")
	if by_group:
		return by_group
	var root := _scene_root()
	if root:
		var follower := root.get_node_or_null("Track/Follower")
		if follower:
			return follower
	return get_node_or_null("/root/Main/Track/Follower")

func _get_ship() -> Node3D:
	var vc := _get_vehicle_controller()
	if vc:
		var ship := vc.get_node_or_null("Ship") as Node3D
		if ship:
			return ship
	var root := _scene_root()
	if root:
		var ship := root.get_node_or_null("Track/Follower/Ship") as Node3D
		if ship:
			return ship
	return null

func _get_ai_controller() -> Node:
	var by_group := get_tree().get_first_node_in_group("ai_controller")
	if by_group:
		return by_group
	var vc := _get_vehicle_controller()
	if vc:
		var ai := vc.get_node_or_null("AIController")
		if ai:
			return ai
	var root := _scene_root()
	if root:
		return root.get_node_or_null("Track/Follower/AIController")
	return null

func _get_camera() -> Camera3D:
	var vc := _get_vehicle_controller()
	if vc:
		var cam := vc.get_node_or_null("Ship/Camera3D") as Camera3D
		if cam:
			return cam
	var root := _scene_root()
	if root:
		return root.get_node_or_null("Track/Follower/Ship/Camera3D") as Camera3D
	return null

func _release_deferred(action: String) -> void:
	call_deferred("_do_release", action)

func _do_release(action: String) -> void:
	Input.action_release(action)

func _exit_tree() -> void:
	if _server:
		_server.stop()
	_peers.clear()
	_buffers.clear()
	VoidraLog.info("NETWORK", "tcp_server_stopped", {"port": PORT})
