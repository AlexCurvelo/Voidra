extends Node
## Voidra central structured logger.
##
## Every gameplay element reports here: inputs, outputs, state changes, physics,
## spawns/culls, AI decisions and TCP traffic. Events go to the console, to a
## rotating file under user://voidra/logs/ and to an in-memory ring buffer that
## can be queried live over TCP (commands: logs, log_config, log_clear, log_stats).
##
## Discrete events are always on. High-volume TRACE events are off by default and
## can be enabled with `log_config {"level":"TRACE"}` over TCP.

const LEVEL_TRACE := 0
const LEVEL_DEBUG := 1
const LEVEL_INFO := 2
const LEVEL_WARN := 3
const LEVEL_ERROR := 4
const LEVEL_NAMES := ["TRACE", "DEBUG", "INFO", "WARN", "ERROR"]

const LOG_DIR := "user://voidra/logs"
const FLUSH_EVERY := 64  # flush no fim da sessão continua garantido

var min_level: int = LEVEL_INFO
var console_enabled: bool = true
var file_enabled: bool = true
var max_entries: int = 1500

var _entries: Array[Dictionary] = []
var _counters: Dictionary = {}
var _category_filter: PackedStringArray = PackedStringArray()
var _pending: PackedStringArray = PackedStringArray()
var _file: FileAccess = null
var _log_path: String = ""
var _session_id: String = ""
var _start_ms: int = 0
var _total_lines: int = 0
var _closed: bool = false

func _ready() -> void:
	_start_ms = Time.get_ticks_msec()
	_session_id = Time.get_datetime_string_from_system(false, true).replace(":", "-").replace(" ", "_")
	if file_enabled:
		_open_file()
	log_event(LEVEL_INFO, "LOGGER", "logger_ready", {
		"level": get_level_name(), "file": _log_path, "ring": max_entries
	})

func _open_file() -> void:
	var abs_dir := ProjectSettings.globalize_path(LOG_DIR)
	DirAccess.make_dir_recursive_absolute(abs_dir)
	var rel_path := LOG_DIR + "/voidra-" + _session_id + ".log"
	_file = FileAccess.open(rel_path, FileAccess.WRITE)
	if _file:
		_log_path = ProjectSettings.globalize_path(rel_path)
		_file.store_line("### Voidra log session=%s started=%s" % [
			_session_id, Time.get_datetime_string_from_system(false, true)
		])
	else:
		_log_path = ""
		push_warning("Logger: could not open log file at " + rel_path)

## Core entry point. Data is normalized before JSON so Vector3/Node values are safe.
## Permite evitar a construção dos argumentos do log quando o nível está desligado.
## Os dicionários são montados no call site, antes de `log_event()` ser chamado.
func is_enabled(level: int, category: String = "") -> bool:
	if level < min_level:
		return false
	if _category_filter.is_empty():
		return true
	return category.is_empty() or _category_filter.has(category.to_upper())

func log_event(level: int, category: String, event: String, data: Dictionary = {}) -> void:
	if level < min_level:
		return
	var cat := category.to_upper()
	if not _category_filter.is_empty() and not _category_filter.has(cat):
		return
	var entry := {
		"t": snappedf((Time.get_ticks_msec() - _start_ms) / 1000.0, 0.001),
		"frame": Engine.get_process_frames(),
		"level": LEVEL_NAMES[clampi(level, 0, LEVEL_NAMES.size() - 1)],
		"category": cat,
		"event": event,
		"data": _normalize(data)
	}
	_entries.append(entry)
	if _entries.size() > max_entries:
		_entries.pop_front()
	var key := cat + "." + event
	_counters[key] = int(_counters.get(key, 0)) + 1

	var line := _format_line(entry)
	_total_lines += 1
	if console_enabled:
		match level:
			LEVEL_WARN: push_warning(line)
			LEVEL_ERROR: push_error(line)
			_: print(line)
	if file_enabled and _file:
		_pending.append(line)
		if _pending.size() >= FLUSH_EVERY:
			_flush()

func trace(category: String, event: String, data: Dictionary = {}) -> void:
	log_event(LEVEL_TRACE, category, event, data)

func debug(category: String, event: String, data: Dictionary = {}) -> void:
	log_event(LEVEL_DEBUG, category, event, data)

func info(category: String, event: String, data: Dictionary = {}) -> void:
	log_event(LEVEL_INFO, category, event, data)

func warn(category: String, event: String, data: Dictionary = {}) -> void:
	log_event(LEVEL_WARN, category, event, data)

func error(category: String, event: String, data: Dictionary = {}) -> void:
	log_event(LEVEL_ERROR, category, event, data)

func _format_line(entry: Dictionary) -> String:
	return "[%8.3fs] [%-5s] [%s] %s %s" % [
		entry.t, entry.level, entry.category, entry.event, JSON.stringify(entry.data)
	]

func _normalize(value: Variant) -> Variant:
	var t := typeof(value)
	match t:
		TYPE_NIL:
			return null
		TYPE_VECTOR2:
			return [value.x, value.y]
		TYPE_VECTOR3:
			return [value.x, value.y, value.z]
		TYPE_VECTOR4:
			return [value.x, value.y, value.z, value.w]
		TYPE_COLOR:
			return [value.r, value.g, value.b, value.a]
		TYPE_DICTIONARY:
			var out := {}
			for k in value.keys():
				out[str(k)] = _normalize(value[k])
			return out
		TYPE_ARRAY, TYPE_PACKED_STRING_ARRAY, TYPE_PACKED_VECTOR3_ARRAY:
			var out: Array = []
			for v in value:
				out.append(_normalize(v))
			return out
		TYPE_OBJECT:
			if value is Node:
				return value.get_path() if is_instance_valid(value) else "<freed>"
			return str(value)
		_:
			return value

func _flush() -> void:
	if _file == null or _pending.is_empty():
		return
	for line in _pending:
		_file.store_line(line)
	_pending.clear()
	_file.flush()

## Last `n` entries, optionally filtered by exact level/category (empty = all).
func recent(n: int = 50, level: String = "", category: String = "") -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var want_level := level.strip_edges().to_upper()
	var want_cat := category.strip_edges().to_upper()
	for entry in _entries:
		if want_level != "" and entry.level != want_level:
			continue
		if want_cat != "" and entry.category != want_cat:
			continue
		out.append(entry)
		if out.size() >= maxi(n, 1):
			break
	return out

func stats() -> Dictionary:
	return {
		"buffered": _entries.size(),
		"total_lines": _total_lines,
		"counters": _counters.duplicate(true),
		"level": get_level_name(),
		"filter": get_filter(),
		"console": console_enabled,
		"file": file_enabled,
		"path": _log_path,
		"elapsed_s": snappedf((Time.get_ticks_msec() - _start_ms) / 1000.0, 0.001)
	}

func config() -> Dictionary:
	var s := stats()
	s.erase("counters")
	return s

func clear() -> void:
	_entries.clear()
	_counters.clear()

func entry_count() -> int:
	return _entries.size()

func log_file_path() -> String:
	return _log_path

func get_level_name() -> String:
	return LEVEL_NAMES[clampi(min_level, 0, LEVEL_NAMES.size() - 1)]

func set_level(level_name: String) -> bool:
	match level_name.strip_edges().to_upper():
		"TRACE", "ALL": min_level = LEVEL_TRACE
		"DEBUG": min_level = LEVEL_DEBUG
		"INFO": min_level = LEVEL_INFO
		"WARN", "WARNING": min_level = LEVEL_WARN
		"ERROR": min_level = LEVEL_ERROR
		_: return false
	return true

func get_filter() -> String:
	var parts: Array[String] = []
	for c in _category_filter:
		parts.append(c)
	return ",".join(parts)

func set_filter(csv: String) -> void:
	_category_filter = PackedStringArray()
	for raw in csv.split(","):
		var c := raw.strip_edges().to_upper()
		if c != "" and c != "ALL":
			_category_filter.append(c)

func set_console(enabled: bool) -> void:
	console_enabled = enabled

func set_file(enabled: bool) -> void:
	file_enabled = enabled
	if enabled and _file == null and not _closed:
		_open_file()

func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_CLOSE_REQUEST or what == NOTIFICATION_EXIT_TREE:
		if _closed:
			return
		_closed = true
		if _file:
			_file.store_line("### end total_lines=%d elapsed_s=%s" % [
				_total_lines, snappedf((Time.get_ticks_msec() - _start_ms) / 1000.0, 0.001)
			])
		_flush()
		if _file:
			_file.flush()
			_file = null
