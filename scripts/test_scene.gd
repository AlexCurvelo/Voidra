extends Node3D
## Cena de teste MINIMALISTA: nave + grade visual
## F6 no editor para testar. Mostra a nave se movendo sobre a grade.

const SHIP_SCENE := preload("res://scenes/player/ship.tscn")
const HUD_SCENE := preload("res://scenes/ui/hud_overlay.tscn")
const VEHICLE_SCRIPT := preload("res://scripts/vehicle/vehicle_controller.gd")
const MOVEMENT_SCRIPT := preload("res://scripts/gameplay/movement_system.gd")
const FLIGHT_CONTROL_SCRIPT := preload("res://scripts/gameplay/flight_control_system.gd")
const RUN_STATE_SCRIPT := preload("res://scripts/gameplay/run_state_system.gd")
const SCORE_SCRIPT := preload("res://scripts/gameplay/score_system.gd")

@export_group("Grade (Referência de Movimento)")
## Mostra grade 3D para sentir a nave se mover
@export var show_grid: bool = true
## Tamanho de cada célula (unidades). 18 = passo da faixa lateral.
@export var grid_cell_size: float = 18.0
## Quantas células para cada lado do centro
@export var grid_radius_cells: int = 10
## Altura da grade
@export var grid_y_position: float = -2.0
## Cor das linhas
@export var grid_color: Color = Color(0.2, 0.8, 1.0, 0.4)
## Espessura das linhas
@export var grid_line_width: float = 0.05

func _ready() -> void:
	# --- Pista mínima (Path3D + Follower com vehicle_controller) ---
	var track := Path3D.new()
	track.name = "Track"
	add_child(track)

	var follower := PathFollow3D.new()
	follower.name = "Follower"
	follower.set_script(VEHICLE_SCRIPT)

	# Sistemas que o vehicle_controller espera (nomes exatos)
	var run_state := Node.new()
	run_state.name = "RunStateSystem"
	run_state.set_script(RUN_STATE_SCRIPT)
	follower.add_child(run_state)

	var score := Node.new()
	score.name = "ScoreSystem"
	score.set_script(SCORE_SCRIPT)
	follower.add_child(score)

	var flight_ctrl := Node.new()
	flight_ctrl.name = "FlightControlSystem"
	flight_ctrl.set_script(FLIGHT_CONTROL_SCRIPT)
	follower.add_child(flight_ctrl)

	var movement := Node.new()
	movement.name = "MovementSystem"
	movement.set_script(MOVEMENT_SCRIPT)
	follower.add_child(movement)

	# HUD (evita erro do fallback automático)
	var hud := HUD_SCENE.instantiate()
	hud.name = "HUD"
	follower.add_child(hud)

	# Nave (com câmera)
	var ship := SHIP_SCENE.instantiate()
	ship.name = "Ship"
	follower.add_child(ship)

	# Adiciona follower à pista (dispara _ready do vehicle_controller)
	track.add_child(follower)

	# --- Grade visual ---
	if show_grid:
		_create_grid()

	# --- Luz mínima ---
	var sun := DirectionalLight3D.new()
	sun.name = "Sun"
	sun.light_color = Color(1.0, 0.95, 0.85, 1.0)
	sun.light_energy = 3.0
	sun.shadow_enabled = false
	add_child(sun)
	sun.rotation_degrees = Vector3(-50, 30, 0)

	# Ambiente (céu do projeto)
	var env := WorldEnvironment.new()
	var env_res = load("res://scenes/world/environment.tres")
	if env_res:
		env.environment = env_res
	add_child(env)

func _create_grid() -> void:
	var grid_node := Node3D.new()
	grid_node.name = "VisualGrid"
	add_child(grid_node)

	var half_extent := grid_cell_size * float(grid_radius_cells)
	var y_pos := grid_y_position

	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.albedo_color = grid_color
	mat.no_depth_test = false

	# Linhas no eixo X (verticais na grade, variam em Z)
	for i in range(-grid_radius_cells, grid_radius_cells + 1):
		var x := float(i) * grid_cell_size
		var is_center := (i == 0)
		var alpha := 0.7 if is_center else 0.3
		var line_mat := mat.duplicate(true) as StandardMaterial3D
		line_mat.albedo_color = Color(grid_color.r, grid_color.g, grid_color.b, alpha)
		_make_line(grid_node, Vector3(x, y_pos, -half_extent), Vector3(x, y_pos, half_extent), line_mat, grid_line_width)

	# Linhas no eixo Z (horizontais na grade, variam em X)
	for i in range(-grid_radius_cells, grid_radius_cells + 1):
		var z := float(i) * grid_cell_size
		var is_center := (i == 0)
		var alpha := 0.7 if is_center else 0.3
		var line_mat := mat.duplicate(true) as StandardMaterial3D
		line_mat.albedo_color = Color(grid_color.r, grid_color.g, grid_color.b, alpha)
		_make_line(grid_node, Vector3(-half_extent, y_pos, z), Vector3(half_extent, y_pos, z), line_mat, grid_line_width)

	# Marcador central
	var center := MeshInstance3D.new()
	var center_mesh := BoxMesh.new()
	center_mesh.size = Vector3(grid_line_width * 4.0, 0.4, grid_line_width * 4.0)
	center.mesh = center_mesh
	grid_node.add_child(center)
	center.global_position = Vector3(0, y_pos + 0.2, 0)
	var center_mat := mat.duplicate(true) as StandardMaterial3D
	center_mat.albedo_color = Color(1.0, 0.85, 0.2, 0.9)
	center.material_override = center_mat

func _make_line(parent: Node3D, from: Vector3, to: Vector3, mat: StandardMaterial3D, width: float) -> MeshInstance3D:
	var line := MeshInstance3D.new()
	var box := BoxMesh.new()
	var dir := (to - from).normalized()
	var length := from.distance_to(to)
	var mid := (from + to) * 0.5
	box.size = Vector3(width, width, length)
	line.mesh = box
	parent.add_child(line)
	line.global_position = mid
	if abs(dir.x) > 0.001 or abs(dir.z) > 0.001:
		var angle := atan2(dir.x, dir.z)
		line.rotation = Vector3(PI * 0.5, angle, 0.0)
	line.material_override = mat
	return line
