extends Node
class_name ShaderPresetManager
## Salva e carrega presets de parâmetros dos shaders (materiais .tres).
## - Default: res://shader_presets/default.json (versionado)
## - Saves do usuário: user://shader_presets/ (data + comentário)

const DEFAULT_PRESET_PATH: String = "res://shader_presets/default.json"
const USER_PRESETS_DIR: String = "user://shader_presets"

## Materiais gerenciados (adicionar aqui se criar shader novo).
const MATERIAL_PATHS: Array[String] = [
	"res://materials/asteroid_material.tres",
	"res://materials/asteroid_decor_material.tres",
	"res://materials/belt_asteroid_material.tres",
	"res://materials/debris_material.tres",
	"res://materials/impact_flash_material.tres",
	"res://materials/meteor_material.tres",
	"res://materials/meteor_mineral_material.tres",
	"res://materials/radial_motion_blur_material.tres",
	"res://materials/ship_material.tres",
	"res://materials/space_sky_material.tres",
]


func ensure_user_dir() -> void:
	if not DirAccess.dir_exists_absolute(USER_PRESETS_DIR):
		DirAccess.make_dir_recursive_absolute(USER_PRESETS_DIR)


func list_presets() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	# default primeiro
	if FileAccess.file_exists(DEFAULT_PRESET_PATH):
		out.append({"path": DEFAULT_PRESET_PATH, "name": "default", "source": "project"})
	ensure_user_dir()
	var files: PackedStringArray = DirAccess.get_files_at(USER_PRESETS_DIR)
	var names: Array[String] = []
	for f in files:
		if f.ends_with(".json"):
			names.append(f)
	names.sort()
	for f in names:
		var p: String = USER_PRESETS_DIR + "/" + f
		var meta: Dictionary = _read_meta(p)
		meta["path"] = p
		meta["source"] = "user"
		out.append(meta)
	return out


func save_preset(comment: String, preset_name: String = "") -> String:
	## Salva os valores atuais dos materiais. Retorna o caminho salvo.
	ensure_user_dir()
	var dt: Dictionary = Time.get_datetime_dict_from_system()
	var stamp: String = "%04d-%02d-%02d_%02d%02d%02d" % [
		dt.get("year", 0), dt.get("month", 0), dt.get("day", 0),
		dt.get("hour", 0), dt.get("minute", 0), dt.get("second", 0)
	]
	var date_only: String = "%04d-%02d-%02d" % [dt.get("year", 0), dt.get("month", 0), dt.get("day", 0)]
	var safe_name: String = _sanitize_name(preset_name)
	var file_name: String = stamp + ("_" + safe_name if safe_name != "" else "") + ".json"
	var path: String = USER_PRESETS_DIR + "/" + file_name

	var items: Array[Dictionary] = []
	for mat_path in MATERIAL_PATHS:
		if not ResourceLoader.exists(mat_path):
			continue
		var mat: Material = load(mat_path) as Material
		if mat == null:
			continue
		items.append(_capture_material(mat_path, mat))

	var preset: Dictionary = {
		"version": 1,
		"name": preset_name if preset_name != "" else stamp,
		"date": date_only,
		"datetime": stamp,
		"comment": comment,
		"items": items,
	}
	var json_text: String = JSON.stringify(preset, "  ") + "\n"
	var f: FileAccess = FileAccess.open(path, FileAccess.WRITE)
	if f == null:
		push_error("ShaderPresetManager: não foi possível salvar em " + path)
		return ""
	f.store_string(json_text)
	f.close()
	return path


func load_preset(path: String) -> bool:
	## Aplica um preset (default ou salvo). Retorna true se ok.
	var preset: Dictionary = _read_preset(path)
	if preset.is_empty():
		return false
	var items: Array = preset.get("items", [])
	for entry in items:
		if typeof(entry) != TYPE_DICTIONARY:
			continue
		var e: Dictionary = entry as Dictionary
		var mat_path: String = str(e.get("material", ""))
		if mat_path == "" or not ResourceLoader.exists(mat_path):
			continue
		var mat: Material = load(mat_path) as Material
		if mat == null:
			continue
		var params: Dictionary = e.get("params", {})
		_apply_params(mat, params)
	return true


func _capture_material(mat_path: String, mat: Material) -> Dictionary:
	var shader_path: String = ""
	if mat is ShaderMaterial:
		var sm: ShaderMaterial = mat as ShaderMaterial
		if sm.shader != null:
			shader_path = sm.shader.resource_path
	var params: Dictionary = {}
	if mat is ShaderMaterial:
		var sm2: ShaderMaterial = mat as ShaderMaterial
		if sm2.shader != null:
			# captura por lista conhecida do preset default? melhor: ler uniforms via get_property_list não expõe.
			# então capturamos os params que existem no default/padrão conhecido.
			pass
	# fallback: capturar via inspeção dos parâmetros definidos no default
	# (para ShaderMaterial, get_shader_parameter funciona se soubermos o nome)
	# vamos carregar o default para saber os nomes
	params = _capture_known_params(mat)
	return {"material": mat_path, "shader": shader_path, "params": params}


func _capture_known_params(mat: Material) -> Dictionary:
	var out: Dictionary = {}
	if not (mat is ShaderMaterial):
		return out
	var sm: ShaderMaterial = mat as ShaderMaterial
	# nomes de parâmetros conhecidos (união de todos os shaders do projeto)
	var names: Array[String] = [
		"base_color", "emission_color", "emission_strength", "metallic", "roughness",
		"rim_power", "rim_strength", "danger_tint", "danger_color",
		"albedo", "use_texture", "rim_color", "enable_tumble", "tumble_strength",
		"fade_end", "fade_near", "fade_band", "fade_far_band", "fade_color", "detail_distance",
		"lens_enabled", "lens_center_y", "lens_r_min", "lens_r_full",
		"lens_d_ratio_far", "lens_d_ratio_near", "lens_soft",
		"glow_color", "glow_strength", "fade",
		"flash_color", "intensity",
		"heat_color", "heat_strength", "fresnel_power", "pulse_speed", "pulse_amount",
		"sky_color", "star_density", "star_brightness", "star_threshold", "star_size",
		"speed_lines", "speed_line_stretch",
		"center", "strength", "samples", "sharp_radius",
		"fresnel_strength",
	]
	for n in names:
		var v: Variant = sm.get_shader_parameter(n)
		if v != null:
			out[n] = _serialize_value(v)
	return out


func _apply_params(mat: Material, params: Dictionary) -> void:
	if not (mat is ShaderMaterial):
		return
	var sm: ShaderMaterial = mat as ShaderMaterial
	for k in params.keys():
		var key: String = str(k)
		var val: Variant = _deserialize_value(params[k])
		sm.set_shader_parameter(key, val)


func _serialize_value(v: Variant) -> Variant:
	if v is Color:
		var c: Color = v as Color
		return {"type": "Color", "value": [c.r, c.g, c.b, c.a]}
	if v is Vector2:
		var v2: Vector2 = v as Vector2
		return {"type": "Vector2", "value": [v2.x, v2.y]}
	if v is Vector3:
		var v3: Vector3 = v as Vector3
		return {"type": "Vector3", "value": [v3.x, v3.y, v3.z]}
	if v is bool or v is int or v is float:
		return v
	return str(v)


func _deserialize_value(v: Variant) -> Variant:
	if typeof(v) == TYPE_DICTIONARY:
		var d: Dictionary = v as Dictionary
		var t: String = str(d.get("type", ""))
		var val: Variant = d.get("value", null)
		if t == "Color" and typeof(val) == TYPE_ARRAY:
			var a: Array = val as Array
			return Color(float(a[0]), float(a[1]), float(a[2]), float(a[3]) if a.size() > 3 else 1.0)
		if t == "Vector2" and typeof(val) == TYPE_ARRAY:
			var a2: Array = val as Array
			return Vector2(float(a2[0]), float(a2[1]))
		if t == "Vector3" and typeof(val) == TYPE_ARRAY:
			var a3: Array = val as Array
			return Vector3(float(a3[0]), float(a3[1]), float(a3[2]))
		if t == "raw":
			return val
		return v
	return v


func _read_preset(path: String) -> Dictionary:
	if not FileAccess.file_exists(path):
		push_warning("ShaderPresetManager: preset não encontrado: " + path)
		return {}
	var f: FileAccess = FileAccess.open(path, FileAccess.READ)
	if f == null:
		return {}
	var text: String = f.get_as_text()
	f.close()
	var parsed: Variant = JSON.parse_string(text)
	if typeof(parsed) != TYPE_DICTIONARY:
		push_warning("ShaderPresetManager: JSON inválido: " + path)
		return {}
	return parsed as Dictionary


func _read_meta(path: String) -> Dictionary:
	var p: Dictionary = _read_preset(path)
	return {
		"name": str(p.get("name", "")),
		"date": str(p.get("date", "")),
		"comment": str(p.get("comment", "")),
	}


func _sanitize_name(s: String) -> String:
	var out: String = ""
	for i in range(s.length()):
		var c: String = s.substr(i, 1)
		var ok: bool = (c >= "a" and c <= "z") or (c >= "A" and c <= "Z") or (c >= "0" and c <= "9") or c == "-" or c == "_"
		out += c.to_lower() if ok else "_"
	# trim underscores
	while out.begins_with("_"):
		out = out.substr(1)
	while out.ends_with("_"):
		out = out.substr(0, out.length() - 1)
	return out
