extends Node3D
class_name AsteroidBelt
## Cinturão visual de asteroides: denso e profundo (Y+Z), com curvatura
## horizontal apenas visual (shader). A física/jogabilidade continua reta em Z.
## Usa MultiMeshInstance3D para renderizar muitos asteroides com baixo custo.

@export var enabled_belt: bool = true
@export var ship_path: NodePath
@export var controller_path: NodePath

# Curvatura visual (global shader uniform). 0 = reto.
@export_range(-0.0006, 0.0006, 0.00001) var curve_x: float = 0.00018
@export var curve_start: float = 40.0

# Camadas visuais: sem colisão. Corredor central amplo para não poluir
# a área jogável (grade 72x72, bounds ~±648x±432).
const BANDS := [
	{
		"name": "near",
		"count": 160,
		"z_near": 50.0,
		"z_far": 280.0,
		"x_spread": 980.0,
		"y_spread": 680.0,
		"scale_min": 1.2,
		"scale_max": 3.4,
		"corridor_x": 700.0,
		"corridor_y": 480.0,
		"albedo": Color(0.44, 0.44, 0.46, 1.0),
		"rim": 0.22,
		"tumble": 0.8,
		"fade_end": 360.0,
	},
	{
		"name": "mid",
		"count": 240,
		"z_near": 120.0,
		"z_far": 420.0,
		"x_spread": 1180.0,
		"y_spread": 820.0,
		"scale_min": 1.8,
		"scale_max": 5.5,
		"corridor_x": 760.0,
		"corridor_y": 520.0,
		"albedo": Color(0.36, 0.37, 0.40, 1.0),
		"rim": 0.14,
		"tumble": 0.55,
		"fade_end": 470.0,
	},
	{
		"name": "far",
		"count": 320,
		"z_near": 220.0,
		"z_far": 560.0,
		"x_spread": 1400.0,
		"y_spread": 980.0,
		"scale_min": 2.5,
		"scale_max": 9.0,
		"corridor_x": 820.0,
		"corridor_y": 560.0,
		"albedo": Color(0.28, 0.30, 0.34, 1.0),
		"rim": 0.08,
		"tumble": 0.35,
		"fade_end": 620.0,
	},
]

const BELT_SHADER = preload("res://shaders/belt_asteroid.gdshader")

var _ship: Node3D
var _controller: Node
var _rng := RandomNumberGenerator.new()
var _bands: Array[Dictionary] = []
var _flow_speed: float = 0.0

func _ready() -> void:
	_rng.seed = 1337
	_resolve_refs()
	_sync_to_ship()
	_apply_curve_globals()
	if not enabled_belt:
		visible = false
		set_process(false)
		return
	_build_bands()
	VoidraLog.info("BELT", "belt_ready", {
		"enabled": enabled_belt,
		"bands": BANDS.size(),
		"total_instances": _total_instances(),
		"curve_x": curve_x,
	})

func _total_instances() -> int:
	var t := 0
	for b in BANDS:
		t += int(b["count"])
	return t

func configure(ship: Node3D, controller: Node) -> void:
	_ship = ship
	_controller = controller

func _resolve_refs() -> void:
	if _ship == null and ship_path != NodePath():
		_ship = get_node_or_null(ship_path) as Node3D
	if _ship == null:
		_ship = get_tree().get_first_node_in_group("ship") as Node3D
	if _controller == null and controller_path != NodePath():
		_controller = get_node_or_null(controller_path)
	if _controller == null:
		_controller = get_tree().get_first_node_in_group("vehicle_controller")

func _sync_to_ship() -> void:
	if _ship and is_instance_valid(_ship):
		# Nó acompanha a nave; instâncias ficam em espaço local (Z relativo).
		global_position = Vector3(0.0, 0.0, _ship.global_position.z)

func _apply_curve_globals() -> void:
	RenderingServer.global_shader_parameter_set("belt_curve_x", curve_x)
	RenderingServer.global_shader_parameter_set("belt_curve_start", curve_start)

func _build_bands() -> void:
	for i in range(BANDS.size()):
		var cfg: Dictionary = BANDS[i]
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.use_custom_data = true
		mm.instance_count = int(cfg["count"])
		mm.mesh = _make_mesh(i)

		var mi := MultiMeshInstance3D.new()
		mi.name = "Belt_%s" % str(cfg["name"])
		mi.multimesh = mm
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.material_override = _make_material(cfg)
		# AABB grande: shader curva vértices e instâncias ficam à frente.
		var sx: float = float(cfg["x_spread"]) + 180.0
		var sy: float = float(cfg["y_spread"]) + 180.0
		var sz: float = float(cfg["z_far"]) + 80.0
		mi.custom_aabb = AABB(Vector3(-sx, -sy, -80.0), Vector3(sx * 2.0, sy * 2.0, sz + 160.0))
		add_child(mi)

		var band := {
			"cfg": cfg,
			"mi": mi,
			"mm": mm,
			"transforms": [],
			"custom": [],
		}
		_init_band_instances(band)
		_bands.append(band)

func _make_mesh(band_index: int) -> Mesh:
	var m := SphereMesh.new()
	m.radius = 0.5
	m.height = 1.0
	# Baixa poligonal para custo baixo em GL Compatibility.
	m.radial_segments = 6 if band_index < 2 else 5
	m.rings = 4 if band_index < 2 else 3
	return m

func _make_material(cfg: Dictionary) -> ShaderMaterial:
	var mat := ShaderMaterial.new()
	mat.shader = BELT_SHADER
	mat.set_shader_parameter("albedo", cfg["albedo"])
	mat.set_shader_parameter("roughness", 0.92)
	mat.set_shader_parameter("metallic", 0.0)
	mat.set_shader_parameter("rim_strength", float(cfg["rim"]))
	mat.set_shader_parameter("rim_color", Color(0.55, 0.66, 0.85, 1.0))
	mat.set_shader_parameter("emission_strength", 0.0)
	mat.set_shader_parameter("enable_tumble", true)
	mat.set_shader_parameter("tumble_strength", float(cfg["tumble"]))
	mat.set_shader_parameter("fade_end", float(cfg["fade_end"]))
	return mat

func _init_band_instances(band: Dictionary) -> void:
	var cfg: Dictionary = band["cfg"]
	var mm: MultiMesh = band["mm"]
	var count: int = int(cfg["count"])
	var transforms: Array = []
	var custom: Array = []
	transforms.resize(count)
	custom.resize(count)
	for i in range(count):
		var t := _random_instance_transform(cfg, true)
		transforms[i] = t
		custom[i] = _random_custom()
		mm.set_instance_transform(i, t)
		mm.set_instance_custom_data(i, custom[i])
	band["transforms"] = transforms
	band["custom"] = custom

func _random_custom() -> Color:
	# INSTANCE_CUSTOM: x=phase, y=rotX, z=rotY, w=rotZ
	return Color(
		_rng.randf_range(0.0, TAU),
		_rng.randf_range(-0.6, 0.6),
		_rng.randf_range(-0.8, 0.8),
		_rng.randf_range(-0.5, 0.5)
	)

func _random_instance_transform(cfg: Dictionary, initial: bool) -> Transform3D:
	var z_near := float(cfg["z_near"])
	var z_far := float(cfg["z_far"])
	var z := _rng.randf_range(z_near, z_far)
	if not initial:
		z = z_far - _rng.randf_range(0.0, minf(30.0, z_far - z_near))

	var x_spread := float(cfg["x_spread"])
	var y_spread := float(cfg["y_spread"])
	var corridor_x := float(cfg["corridor_x"])
	var corridor_y := float(cfg["corridor_y"])

	var x := _pick_side_coord(x_spread, corridor_x)
	var y := _pick_side_coord(y_spread, corridor_y * 0.5)
	# Volume vertical: mais variação para profundidade em Y.
	y += _rng.randf_range(-y_spread * 0.15, y_spread * 0.15)

	var s := _rng.randf_range(float(cfg["scale_min"]), float(cfg["scale_max"]))
	var basis := Basis.from_euler(Vector3(
		_rng.randf_range(0.0, TAU),
		_rng.randf_range(0.0, TAU),
		_rng.randf_range(0.0, TAU)
	)).scaled(Vector3.ONE * s)
	return Transform3D(basis, Vector3(x, y, z))

func _pick_side_coord(spread: float, corridor: float) -> float:
	# Mantém corredor central mais legível; densidade nas laterais.
	var side := -1.0 if _rng.randf() < 0.5 else 1.0
	if _rng.randf() < 0.15:
		return side * _rng.randf_range(corridor * 0.7, corridor)
	return side * _rng.randf_range(corridor, spread)

func set_flow_speed(speed: float) -> void:
	_flow_speed = maxf(speed, 0.0)

func set_curve(value: float) -> void:
	curve_x = value
	_apply_curve_globals()

func _process(delta: float) -> void:
	if not enabled_belt or _bands.is_empty():
		return
	if _ship == null or not is_instance_valid(_ship):
		_resolve_refs()
		if _ship == null:
			return

	_sync_to_ship()

	if _controller and is_instance_valid(_controller):
		var v = _controller.get("_flight_speed")
		if v != null:
			_flow_speed = float(v)

	var flow_step := _flow_speed * delta
	if flow_step <= 0.0:
		return
	for band in _bands:
		_update_band(band, flow_step)

func _update_band(band: Dictionary, flow_step: float) -> void:
	var cfg: Dictionary = band["cfg"]
	var mm: MultiMesh = band["mm"]
	var transforms: Array = band["transforms"]
	var count: int = transforms.size()
	var z_near := float(cfg["z_near"])
	var z_far := float(cfg["z_far"])
	var recycle_behind := -40.0
	var front_z := z_far

	for i in range(count):
		var t: Transform3D = transforms[i]
		var origin := t.origin
		origin.z -= flow_step
		if origin.z < recycle_behind:
			t = _random_instance_transform(cfg, false)
			origin = t.origin
			origin.z = front_z - _rng.randf_range(0.0, z_far - z_near)
			t.origin = origin
			var c := _random_custom()
			band["custom"][i] = c
			mm.set_instance_custom_data(i, c)
		else:
			t.origin = origin
		transforms[i] = t
		mm.set_instance_transform(i, t)
	band["transforms"] = transforms
