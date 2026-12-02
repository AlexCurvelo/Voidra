extends PathFollow3D

const OBSTACLE_SCRIPT = preload("res://scripts/gameplay/obstacle.gd")
const DEBRIS_SCRIPT = preload("res://scripts/gameplay/debris.gd")
const IMPACT_FLASH_SCRIPT = preload("res://scripts/gameplay/impact_flash.gd")
const IMPACT_SYSTEM_SCRIPT = preload("res://scripts/gameplay/impact_system.gd")
const COLLISION_SYSTEM_SCRIPT = preload("res://scripts/gameplay/collision_system.gd")
const WEAPON_SYSTEM_SCRIPT = preload("res://scripts/gameplay/weapon_system.gd")
const RUN_STATE_SYSTEM_SCRIPT = preload("res://scripts/gameplay/run_state_system.gd")
const SCORE_SYSTEM_SCRIPT = preload("res://scripts/gameplay/score_system.gd")
const FLIGHT_CONTROL_SYSTEM_SCRIPT = preload("res://scripts/gameplay/flight_control_system.gd")
const MOVEMENT_SYSTEM_SCRIPT = preload("res://scripts/gameplay/movement_system.gd")
const DANGER_TIER_SYSTEM_SCRIPT = preload("res://scripts/gameplay/danger_tier_system.gd")
const WORLD_FLOW_SYSTEM_SCRIPT = preload("res://scripts/gameplay/world_flow_system.gd")
const SPAWN_TEMPLATE_SYSTEM_SCRIPT = preload("res://scripts/gameplay/spawn_template_system.gd")
const LETHAL_PERIMETER_SYSTEM_SCRIPT = preload("res://scripts/gameplay/lethal_perimeter_system.gd")
const HUD_SCRIPT = preload("res://scripts/ui/hud_overlay.gd")
const BELT_SCRIPT = preload("res://scripts/gameplay/asteroid_belt.gd")
const DEBRIS_POOL_CAPACITY := 50
const IMPACT_FLASH_POOL_CAPACITY := 24

# Vehicle controller for Voidra MVP 3D.
# Advances along a Path3D (spline); player switches across a 36x36 lane grid.
# Features: loop track, collision meter, checkpoint system. No void wall.
# Responsive: lane positions use relative units + clamp() for any screen size.
# Obstacles: spawned through camera rays across the whole viewport; freed as soon
# as they leave the camera frustum (no hysteresis / keep box).

@export var speed: float = 12.0
@export var cruise_power: float = 1.0  # potência ao soltar Shift/Ctrl
@export var brake_power: float = 0.0  # potência com Ctrl (0 → 0,35× cruzeiro)
@export var boost_speed_ratio: float = 10.0  # Shift → até 10× cruzeiro (120 u/s)

# --- Turbo (RT do controle) ---
@export var turbo_step_interval: float = 0.5   # segundos por degrau (1x, 2x, 3x...)
@export var turbo_min_duration: float = 3.0    # duração mínima da primeira ativação (3 s)
@export var turbo_max_multiplier: float = 40.0  # teto do multiplicador (40x a velocidade normal → 480 u/s)
@export var turbo_cooldown: float = 5.0        # tempo de recarga após o turbo terminar
@export var turbo_decay_duration: float = 4.0   # tempo de desaceleração gradual após o turbo (mais suave)
@export var speed_ratio_response: float = 2.0   # 1/s do lerp do speed_ratio (mais rapido para 480)
@export var power_response: float = 1.5         # 1/s do lerp do target_power
@export var accel_time: float = 0.80  # s até ~95% da velocidade alvo (Shift/recuperação)
@export var brake_time: float = 1.20  # s até ~95% da velocidade alvo (Ctrl/stun)
## Ao soltar o boost sem freiar: tempo extra de inércia por razão de excesso
## sobre o cruzeiro. 1,20 → 120 u/s leva ~11,25 s (em vez de 0,45 s) para assentar.
@export var coast_time_per_ratio: float = 0.50
## A repetição de faixa é derivada da propulsão: uma faixa por (passo / velocidade).
@export var grid_columns: int = 72
@export var grid_rows: int = 72
## Passo de faixa escalado: grade 72x72 com a mesma separação por faixa.
## Área navegável/letal dobra em cada eixo (bounds ±648/±432 em 1280x720).
@export var base_lane_spacing_x: float = 18.0
@export var base_lane_spacing_y: float = 12.0
@export var track_length: float = 100.0
@export var collision_radius: float = 1.0
@export var checkpoint_interval: float = 100.0
## Propriedades físicas compartilhadas (escala, densidade, restituição, rigidez).
## Nave de referência: escala 1, densidade 10 → massa 10 kg.
@export var ship_body: BodyProperties = null
## HUD (opcional): se atribuído na cena, o controller usa este nó; senão cria em runtime.
@export var hud: VoidraHUD = null
## Trilha (Path3D) que hospeda esta nave; declarada no editor, sem get_parent().
@export var track_path: NodePath = NodePath("..")
## Arcade: limita o tranco lateral para a nave nunca perder a mira/horizonte.
@export var max_impact_jolt: float = 30.0  # u/s (legado/usado se ricochet_lateral_cap=0)
## Teto do desvio real após o impacto: reflexão no normal sem virar a câmera.
@export var ricochet_lateral_cap: float = 60.0  # u/s
@export var shake_per_energy: float = 0.00002
@export var fragment_spawn_min: int = 3
@export var fragment_spawn_max: int = 7
## No impacto, cada estilhaço se divide em 1, 2 ou 3 pedaços menores.
@export var debris_split_min: int = 1
@export var debris_split_max: int = 3
@export var max_debris: int = 50  # limite de estilhaços vivos
## Arma: hitscan de 10 peças por tiro, no máximo 5 tiros/s.
@export var weapon_modules_per_shot: int = 10
@export var weapon_cooldown: float = 0.2
@export var weapon_range: float = 600.0
## Mira auxiliada: aceita alvos até este ângulo do centro da tela (arcoade).
@export var weapon_aim_angle_deg: float = 45.0
@export var ship_mass: float = 1.0  # legado: sobrescrito por ship_body.mass()
@export var restitution: float = 0.8  # legado: substituído por restituição efetiva
@export var stun_duration: float = 1.0  # segundos de perda de controle após colisão
@export var collision_recovery: float = 0.9  # damping da velocidade lateral por segundo
@export var obstacle_count: int = 144  # 3× a frequência original (48)
## Variação aleatória dos corpos spawnados (massa = densidade × escala³).
@export var obstacle_scale_min: float = 1.5  # piso: 1.5× a nave (asteroides 3×)
@export var obstacle_scale_max: float = 6.0  # teto: 6× a nave (asteroides 3×)
@export var obstacle_density_min: float = 7.0
@export var obstacle_density_max: float = 14.0
## Aglutinamento global: limites de segurança; as faixas reais vêm de SPAWN_TIERS.
@export var obstacle_parts_min: int = SPAWN_PARTS_MIN
@export var obstacle_parts_max: int = 16
## Módulos menores permitem até 120 partes sem inflar massa/inércia.
@export var obstacle_part_size_min: float = 0.30
@export var obstacle_part_size_max: float = 0.80
## Tamanho médio do módulo (u) e variação ± aplicada a cada peça sorteada.
@export var obstacle_part_size_mean: float = 0.55
@export var obstacle_part_size_spread: float = 0.25
## Deriva inicial leve (sem arrasto): dá movimento relativo às colisões entre spawns.
@export var obstacle_drift_speed: float = 1.5
## Fração dos spawns que nasce em grupo convergente (colisões entre obstáculos).
@export var cluster_chance: float = 0.90  # 3× o valor original (0,30)
@export var cluster_size_min: int = 2
@export var cluster_size_max: int = 3
@export var cluster_gap: float = 4.0
@export var cluster_closing_speed: float = 2.5
## Horizonte = distância fixa + (tempo de antecedência × velocidade).
## A 120 u/s: 1100 + 4 s × 120 = 1580 u; no cruzeiro (12 u/s): 1148 u.
## Tudo abaixo do far plane de 1800 u (câmera) para nascer na escuridão.
@export var obstacle_spawn_ahead: float = 1100.0
## Zona de segurança do horizonte distante (não se aplica à faixa visível).
@export var obstacle_spawn_min_ahead: float = 750.0
@export var spawn_horizon_seconds: float = 4.0
## Faixa visível: uma fração dos corpos nasce perto o bastante para ser vista
## e chegar em segundos no cruzeiro. Antes tudo nascia a ~1100 u, onde uma
## peça de 1,5 u de raio ocupava < 1 pixel e o asteroide parecia inexistir.
@export var obstacle_spawn_near: float = 110.0
@export var obstacle_near_fraction: float = 0.12
## Cota de corpos na faixa visível. Sem ela, os próximos chegam e são cullados
## em ~15 s enquanto os distantes levam ~90 s: o campo esvazia com o tempo.
@export var obstacle_near_target: int = 18
## Corpos visíveis são preferencialmente médio/grande: um micro de 1,5 u de
## raio a 110 u ocupa ~5 px; um médio ocupa dezenas de px. A distribuição
## original continua valendo no horizonte distante.
@export var obstacle_near_min_tier: int = 2
@export var obstacle_near_tier_bias: float = 0.70
## Faixa larga atrás do limiar: evita uma parede de obstáculos no mesmo Z.
@export var spawn_z_band: float = 120.0
## Tempo de surgimento suave (escala + alpha de 0 até o valor final).
@export var spawn_emerge_seconds: float = 3.5
## Setores determinísticos: a seed muda a cada distância percorrida.
@export var spawn_sector_size: float = 100.0
## Modelos pré-gerados: quantidade de corpos por tipo (normal/gigante).
@export var spawn_template_count: int = 8
## Além desta distância o corpo hiberna (tumble/deriva pausados; fluxo continua).
@export var hibernation_distance: float = 500.0
## Acima desta distância só o núcleo é desenhado (LOD; física/massa intactos).
@export var lod_distance: float = 700.0
## Estilhaços herdam esta fração da densidade do corpo de origem.
@export var debris_density_ratio: float = 0.5
@export var spawn_screen_margin: float = 0.03  # keep spawns just inside screen edges
@export var collision_meter_max: float = 100.0  # game over at reaching this
@export var collision_meter_damage: float = 10.0  # collision adds +10 of 100
@export var collision_recovery_amount: float = 2.0  # recover 2 of 100 every 3s no collision
@export var collision_recovery_interval: float = 3.0
@export var collision_damage_cooldown: float = 0.6  # por obstáculo: evita vários golpes na mesma colisão
@export var collision_min_approach_speed: float = 1.0  # ignora contatos com aproximação quase zero
## Impacto corta o motor: 0 = nave perde toda a aceleração durante o stun.
@export var collision_power: float = 0.0
## Recuo real no eixo da spline: a nave perde até esta fração da velocidade
## enquanto o obstáculo recebe o impulso oposto (ação-reação).
@export var collision_speed_loss_ratio: float = 0.85
## Obstáculos colidem entre si com a mesma cadeia (impulso/torque/quebra).
@export var obstacle_collision_enabled: bool = true

# --- Perímetro de letalidade 3D dinâmico ---
## Volume 3D: dentro = letal, fora = fake/visual. Nave encostada na parede
## traseira; maior parte do volume fica à frente.
@export var lethal_perimeter_enabled: bool = true
@export var lethal_radius: float = 220.0
@export var lethal_rear_margin: float = 6.0
## Histerese para evitar flicker na borda (sair exige R + hysteresis).
@export var lethal_hysteresis: float = 8.0

const EXP_SETTLE_FACTOR := 3.0  # 1-exp(-3) ≈ 95% da mudança de velocidade
## Limites absolutos das faixas (evita corpo microscópico ou gigante degenerado).
## Teto de escala = 6× a nave (nave de referência = 1,0), após escala 3× dos asteroides.
const SPAWN_SCALE_FLOOR := 0.6
const SPAWN_SHIP_SCALE_RATIO := 6.0
## Piso = 1.5× a nave; teto = 6× a nave.
const SPAWN_SHIP_SCALE_FLOOR_RATIO := 1.5
## Limites globais (usados nos clamps) e as 6 faixas contínuas de spawn.
## Peça individual permanece 0,30–0,80 u em todas; quem muda é a aglutinação
## (quantidade de módulos) e a escala global do conjunto. O monstro de verdade
## nasce de dezenas de milhares de peças, não de peças maiores.
const SPAWN_PARTS_MIN := 2
const SPAWN_PARTS_MAX := 16
## 8 tiers redistribuídos: partes crescem de 2 em 2 (micro=2 ... monstro=16).
## Divisão exponencial: ao quebrar, gera asteroides do tier imediatamente abaixo;
## micro se divide em no máximo 3 fragmentos e acaba.
const SPAWN_TIERS := [
	{"name": "micro",    "parts_min": 2,  "parts_max": 2,  "scale_min": 1.5, "scale_max": 2.0, "weight": 28, "astro_class": "medio",  "diameter_m": [372.0, 582.0],    "avg_interval_s": 2.0},
	{"name": "pequeno",  "parts_min": 4,  "parts_max": 4,  "scale_min": 2.0, "scale_max": 2.6, "weight": 22, "astro_class": "medio",  "diameter_m": [624.0, 1212.0],   "avg_interval_s": 3.0},
	{"name": "medio",    "parts_min": 6,  "parts_max": 6,  "scale_min": 2.6, "scale_max": 3.2, "weight": 18, "astro_class": "medio",  "diameter_m": [2292.0, 8256.0],  "avg_interval_s": 5.0},
	{"name": "grande",   "parts_min": 8,  "parts_max": 8,  "scale_min": 3.2, "scale_max": 4.0, "weight": 12, "astro_class": "grande", "diameter_m": [7860.0, 17121.0], "avg_interval_s": 8.0},
	{"name": "enorme",   "parts_min": 10, "parts_max": 10, "scale_min": 4.0, "scale_max": 4.8, "weight": 8,  "astro_class": "grande", "diameter_m": [12000.0, 22000.0],"avg_interval_s": 12.0},
	{"name": "gigante",  "parts_min": 12, "parts_max": 12, "scale_min": 4.8, "scale_max": 5.4, "weight": 6,  "astro_class": "grande", "diameter_m": [17466.0, 31644.0],"avg_interval_s": 20.0},
	{"name": "colossal", "parts_min": 14, "parts_max": 14, "scale_min": 5.4, "scale_max": 5.8, "weight": 4,  "astro_class": "grande", "diameter_m": [24000.0, 36000.0],"avg_interval_s": 32.0},
	{"name": "monstro",  "parts_min": 16, "parts_max": 16, "scale_min": 5.8, "scale_max": 6.0, "weight": 2,  "astro_class": "grande", "diameter_m": [30900.0, 39321.0],"avg_interval_s": 45.0}
]
const SPAWN_TIER_TOTAL_WEIGHT := 100
const SPAWN_DENSITY_LIMITS := Vector2(0.1, 100.0)
## Escala de mundo: o casco mede 2 u de comprimento = 130 m (1 u = 65 m).
const SHIP_LENGTH_M := 130.0
const METERS_PER_UNIT := SHIP_LENGTH_M / 2.0
## Faixas astronômicas de referência por diâmetro (GDD/TD). Limite aberto
## representado por 1e12 m para continuar serializável em JSON.
const ASTEROID_SIZE_CLASSES := [
	{"name": "meteoroide", "min_m": 0.0, "max_m": 1.0},
	{"name": "pequeno",    "min_m": 1.0, "max_m": 100.0},
	{"name": "medio",      "min_m": 100.0, "max_m": 10000.0},
	{"name": "grande",     "min_m": 10000.0, "max_m": 200000.0},
	{"name": "gigante",    "min_m": 200000.0, "max_m": 1.0e12}
]

var _flight_speed: float = 0.0  # velocidade real com inércia (propulsão do addon)
var _prev_ship_pos: Vector3 = Vector3.ZERO  # ponta inicial da varredura de colisão
var _boosting: bool = false
var _braking: bool = false
var _desired_speed_ratio: float = 1.0
var _desired_power: float = 1.0
var _turbo_active: bool = false
var _turbo_multiplier: float = 1.0
var _turbo_step_timer: float = 0.0
var _turbo_duration_timer: float = 0.0
var _turbo_cooldown_timer: float = 0.0
var _turbo_on_cooldown: bool = false
var _turbo_decay_active: bool = false
var _turbo_decay_timer: float = 0.0
var _turbo_peak_multiplier: float = 1.0
var _coasting: bool = false  # soltou o boost sem freiar: inércia proporcional
var _target_power: float = 1.0
var _speed_ratio: float = 1.0

var _lane_x: int = 17  # centro da grade 36x36 (0..35)
var _lane_y: int = 17
var _lane_center_x: float = 17.5
var _lane_center_y: float = 17.5
var _last_lethal_lane: Vector2i = Vector2i(-999, -999)
var _lethal_refresh_timer: float = 0.0
const LETHAL_REFRESH_INTERVAL := 0.2
var _target_offset: Vector3 = Vector3.ZERO
var _current_offset: Vector3 = Vector3.ZERO
var _alive: bool = true
var _restart_pending: bool = false
var _restart_timer: float = 0.0
var _score: int = 0
var _high_score: int = 0
var _last_emitted_score: int = -1
var _next_checkpoint: float = 100.0
var _multiplier: int = 1
var _total_progress: float = 0.0
## Danger 0-100: ajuste interno de dificuldade; exibido no HUD.
var danger_level: float = 0.0
@export var danger_ramp_per_100m: float = 1.5
var _danger_freq_mult: float = 1.0
var _danger_speed_mult: float = 1.0
var _lane_spacing_x: float = 5.0
var _lane_spacing_y: float = 3.0
var _vel_x: float = 0.0  # velocidade lateral (X) induzida por colisão
var _vel_y: float = 0.0  # velocidade vertical (Y) induzida por colisão
var _maneuver_speed: float = 0.0
var _stun_timer: float = 0.0  # > 0 = nave sem controle do jogador
var _repeat_x: float = 0.0  # contador de repetição ao segurar A/D
var _repeat_y: float = 0.0  # contador de repetição ao segurar W/S

@onready var _ship: Node3D = get_node_or_null("Ship")
@onready var _camera: Camera3D = null
@onready var _flight: VoidraFlightHub = get_node_or_null("FlightHub") as VoidraFlightHub

var _collision_meter: float = 0.0
var _collision_recovery_timer: float = 0.0
var _had_collision_this_frame: bool = false
var _collision_cooldowns: Dictionary = {}  # instance id -> segundos restantes
var _obstacle_pool: Array[Node3D] = []  # pool de obstáculos reutilizáveis
var _debris_pool: Array[MeshInstance3D] = []
var _impact_flash_pool: Array[CPUParticles3D] = []
var _impact_system: Node = null
var _collision_system: Node = null
var _weapon_system: Node = null
var _run_state_system: Node = null
var _score_system: Node = null
var _flight_control_system: Node = null
var _movement_system: Node = null
var _danger_tier_system: Node = null
var _world_flow_system: Node = null
var _spawn_template_system: Node = null
var _lethal_perimeter_system: Node = null
## Spawners oficiais: asteroides (6 tiers) e meteoros (categoria nova).
var _asteroid_spawner: Node = null
var _meteor_spawner: Node = null
var _last_impact: Dictionary = {}  # telemetria do último impacto (TCP)
var _last_obstacle_collision: Dictionary = {}  # última colisão entre obstáculos (TCP)
var _obstacle_pair_cooldowns: Dictionary = {}  # par de ids -> segundos restantes
# Telemetria de corrida (somente leitura/observação; não altera gameplay).
const DANGER_CRITICAL_ZONE: float = 80.0
static var _run_seq: int = 0
var _run_id: String = ""
var _run_start_ms: int = 0
var _time_to_danger_100_ms: int = -1
var _time_to_collision_max_ms: int = -1
var _game_over_reason: String = ""
var _game_over_at_ms: int = -1
var _danger_100_reached: bool = false
var _collision_max_reached: bool = false
var _game_over_emitted: bool = false
# Setores determinísticos: a seed depende da distância percorrida, não do frame.
var _travel_distance: float = 0.0
var _last_cluster_z: float = 0.0
var _sector_index: int = 0
var _sector_seed: int = 0
var _sector_rng := RandomNumberGenerator.new()
# Modelos pré-gerados (6 faixas × N): evita sortear tamanhos/formas a cada spawn.
var _spawn_templates: Array[BodyProperties] = []
## Malha fundida (núcleo + módulos) por template, gerada sob demanda:
## `{ damage_meshes: Array[Mesh], half_extent: float }`.
var _spawn_template_visuals: Array[Dictionary] = []
var _fragment_meshes: Array[Mesh] = []
var _templates_per_type: int = 0
var _weapon_cooldown_timer: float = 0.0
var _shots_fired: int = 0
var _spawn_tier_counts: Dictionary = {}
var _tier_last_spawn_s: Array[float] = []
var _perf_frame_count: int = 0
var _perf_frame_time_sum: float = 0.0
var _perf_avg_frame_ms: float = 0.0
var _perf_report_timer: float = 0.0
const PERF_REPORT_INTERVAL := 10.0
var _last_shot: Dictionary = {}
# Materiais compartilhados dos obstáculos (letal / detrito decorativo).
# A nave usa os materiais importados do próprio GLB; sem override de cor.
var _mat_lethal: StandardMaterial3D = null
var _mat_decor: StandardMaterial3D = null
## HUD único (CanvasLayer): criado em _ready, lê o estado por acessores.
var _hud = null
## Cinturão visual (MultiMesh): denso/profundo, curva só visual.
var _asteroid_belt = null

func _ready() -> void:
	loop = false
	_mat_lethal = _make_obstacle_material(true)
	_mat_decor = _make_obstacle_material(false)
	if ship_body == null:
		ship_body = BodyProperties.new()
		ship_body.scale = 1.0
		ship_body.density = 10.0  # massa 10 kg (volume 1)
		ship_body.restitution = 0.55
		ship_body.rigidity = 0.85
		ship_body.fragility = 1.0e9  # a nave não se fragmenta no MVP
	_clamp_spawn_ranges()  # o teto depende de ship_body.scale
	add_to_group("vehicle_controller")
	_ensure_sector_rng()
	_run_state_system = RUN_STATE_SYSTEM_SCRIPT.new()
	_run_state_system.name = "RunStateSystem"
	if _run_state_system.has_method("configure"):
		_run_state_system.call("configure", self)
	add_child(_run_state_system)
	_score_system = SCORE_SYSTEM_SCRIPT.new()
	_score_system.name = "ScoreSystem"
	if _score_system.has_method("configure"):
		_score_system.call("configure", self)
	add_child(_score_system)
	_flight_control_system = FLIGHT_CONTROL_SYSTEM_SCRIPT.new()
	_flight_control_system.name = "FlightControlSystem"
	if _flight_control_system.has_method("configure"):
		_flight_control_system.call("configure", self)
	add_child(_flight_control_system)
	_movement_system = MOVEMENT_SYSTEM_SCRIPT.new()
	_movement_system.name = "MovementSystem"
	if _movement_system.has_method("configure"):
		_movement_system.call("configure", self)
	add_child(_movement_system)
	_danger_tier_system = DANGER_TIER_SYSTEM_SCRIPT.new()
	_danger_tier_system.name = "DangerTierSystem"
	if _danger_tier_system.has_method("configure"):
		_danger_tier_system.call("configure", self)
	add_child(_danger_tier_system)
	_world_flow_system = WORLD_FLOW_SYSTEM_SCRIPT.new()
	_world_flow_system.name = "WorldFlowSystem"
	if _world_flow_system.has_method("configure"):
		_world_flow_system.call("configure", self)
	add_child(_world_flow_system)
	_spawn_template_system = SPAWN_TEMPLATE_SYSTEM_SCRIPT.new()
	_spawn_template_system.name = "SpawnTemplateSystem"
	if _spawn_template_system.has_method("configure"):
		_spawn_template_system.call("configure", self)
	add_child(_spawn_template_system)
	_lethal_perimeter_system = LETHAL_PERIMETER_SYSTEM_SCRIPT.new()
	_lethal_perimeter_system.name = "LethalPerimeterSystem"
	if _lethal_perimeter_system.has_method("configure"):
		_lethal_perimeter_system.call("configure", self)
	add_child(_lethal_perimeter_system)
	_load_high_score()
	_build_spawn_templates()
	_fragment_meshes.clear()
	for i in range(8):
		var fm := ProceduralAsteroid.build(Vector3(0.3, 0.25, 0.35), 9000 + i, 2)
		if fm:
			_fragment_meshes.append(fm)
	var root := get_tree().current_scene
	_asteroid_spawner = _find_scene_node("SpawnerAsteroides", root)
	_meteor_spawner = _find_scene_node("SpawnerMeteoros", root)
	if _asteroid_spawner and _asteroid_spawner.has_method("configure"):
		_asteroid_spawner.call("configure", self)
	if _meteor_spawner and _meteor_spawner.has_method("configure"):
		_meteor_spawner.call("configure", self)
	_impact_system = IMPACT_SYSTEM_SCRIPT.new()
	_impact_system.name = "ImpactSystem"
	if _impact_system.has_method("configure"):
		_impact_system.call("configure", self)
	add_child(_impact_system)
	_collision_system = COLLISION_SYSTEM_SCRIPT.new()
	_collision_system.name = "CollisionSystem"
	if _collision_system.has_method("configure"):
		_collision_system.call("configure", self)
	add_child(_collision_system)
	_weapon_system = WEAPON_SYSTEM_SCRIPT.new()
	_weapon_system.name = "WeaponSystem"
	if _weapon_system.has_method("configure"):
		_weapon_system.call("configure", self)
	add_child(_weapon_system)
	_update_lane_spacing()
	_lane_x = int(_lane_center_x)
	_lane_y = int(_lane_center_y)
	_last_lethal_lane = Vector2i(_lane_x, _lane_y)
	VoidraLog.info("VEHICLE", "vehicle_ready", {
		"speed": speed, "track_length": track_length,
		"cruise_power": cruise_power, "brake_power": brake_power,
		"boost_speed_ratio": boost_speed_ratio,
		"turbo_step_interval": turbo_step_interval,
		"turbo_min_duration": turbo_min_duration,
		"turbo_max_multiplier": turbo_max_multiplier,
		"accel_time": accel_time, "brake_time": brake_time,
		"coast_time_per_ratio": coast_time_per_ratio,
		"ship_body": ship_body.to_dict(),
		"max_impact_jolt": max_impact_jolt,
		"spawn_ranges": spawn_ranges(),
		"obstacle_count": obstacle_count, "spawn_ahead": obstacle_spawn_ahead,
		"spawn_min_ahead": obstacle_spawn_min_ahead,
		"spawn_horizon_s": spawn_horizon_seconds, "spawn_z_band": spawn_z_band,
		"spawn_margin": spawn_screen_margin, "collision_meter_max": collision_meter_max,
		"collision_power": collision_power,
		"lane_spacing": [_lane_spacing_x, _lane_spacing_y],
		"grid": [grid_columns, grid_rows], "lane_bounds": lane_bounds(),
		"damage_cooldown_s": collision_damage_cooldown,
		"min_approach_speed": collision_min_approach_speed,
		"flight_hub": _flight != null
	})
	# Trilha reta de referência do PathFollow3D: a nave fica fixa em progress=0 e o
	# fluxo do mundo é que se move, então a curva tem só os dois pontos da reta e
	# nunca sobrescreve uma curva autorada no editor.
	var track := get_node_or_null(track_path) as Path3D
	if track and track.curve == null:
		var curve := Curve3D.new()
		curve.add_point(Vector3.ZERO)
		curve.add_point(Vector3(0, 0, track_length))
		track.curve = curve
	_camera = _ship.get_node_or_null("Camera3D") if _ship else null
	_prev_ship_pos = _ship.global_position if _ship else Vector3.ZERO
	if not _flight:
		VoidraLog.warn("FLIGHT", "flight_hub_missing", {"fallback": "constant_speed"})
	_hud = hud if hud else get_node_or_null("HUD") as VoidraHUD
	if _hud == null:
		_hud = HUD_SCRIPT.new()
		_hud.name = "HUD"
		add_child(_hud)
	if _hud.has_method("configure"):
		_hud.call("configure", self)
	_configure_children()
	_setup_asteroid_belt()
	_begin_run_telemetry()
	# Deferred: avoid add_child() while parent is busy setting up children.
	call_deferred("_start_spawners")

## Call down: entrega a si mesmo (e o nó Ship) aos componentes filhos, para
## que nenhum script precise de get_parent() para achar a nave ou o pai.
func _configure_children() -> void:
	for child in get_children():
		if child.has_method("configure_from_vehicle"):
			child.call("configure_from_vehicle", self, _ship)
		if child == _ship and child is Node3D:
			for part in child.get_children():
				if part.has_method("configure_from_vehicle"):
					part.call("configure_from_vehicle", self, child)

## Inicia os dois spawners sem alterar a ordem de _ready do cenário.
func _start_spawners() -> void:
	if _asteroid_spawner and _asteroid_spawner.has_method("spawn_initial"):
		_asteroid_spawner.call("spawn_initial")
	else:
		_spawn_obstacles()

func _find_scene_node(node_name: String, root: Node = null) -> Node:
	var scene_root := root if root else get_tree().current_scene
	if scene_root:
		var found := scene_root.get_node_or_null(node_name)
		if found:
			return found
		if scene_root.name == node_name:
			return scene_root
	return get_node_or_null("/root/Main/" + node_name)

func _scene_root() -> Node:
	var root := get_tree().current_scene
	if root:
		return root
	return get_node_or_null("/root/Main")

## Cinturão visual denso/profundo: MultiMesh sem colisão, curva só no shader.
func _setup_asteroid_belt() -> void:
	if _lethal_perimeter_system and _lethal_perimeter_system.has_method("setup_asteroid_belt"):
		_lethal_perimeter_system.call("setup_asteroid_belt")
		return
	if _asteroid_belt != null and is_instance_valid(_asteroid_belt):
		return
	_asteroid_belt = BELT_SCRIPT.new()
	_asteroid_belt.name = "AsteroidBelt"
	if _asteroid_belt.has_method("configure"):
		_asteroid_belt.call("configure", _ship, self)
	var belt_parent := _scene_root()
	if belt_parent:
		belt_parent.call_deferred("add_child", _asteroid_belt)
	else:
		call_deferred("add_child", _asteroid_belt)

## Acessores usados pelo SpawnerMeteoros (sem expor variáveis privadas).
func ship_position() -> Vector3:
	return _ship.global_position if _ship else Vector3.ZERO

func cruise_speed() -> float:
	return speed

func meteor_camera() -> Camera3D:
	return _camera

# --- Acessores de estado para o HUD (sem expor variáveis privadas) -----------
func flight_speed() -> float:
	return _flight_speed

func total_progress() -> float:
	return _total_progress

func current_multiplier() -> int:
	return _multiplier

func collision_meter_value() -> float:
	return _collision_meter

func is_alive() -> bool:
	return _alive

## Distância restante até o próximo checkpoint (nunca negativa).
func next_checkpoint_distance() -> float:
	return maxf(_next_checkpoint - _total_progress, 0.0)

## Teto de escala dos spawns: 2× a escala da nave (referência 1 → 2,0).
func max_spawn_scale() -> float:
	var ship_scale := ship_body.scale if ship_body else 1.0
	return maxf(SPAWN_SCALE_FLOOR, SPAWN_SHIP_SCALE_RATIO * maxf(ship_scale, 0.01))

func min_spawn_scale() -> float:
	var ship_scale := ship_body.scale if ship_body else 1.0
	return maxf(SPAWN_SCALE_FLOOR, SPAWN_SHIP_SCALE_FLOOR_RATIO * maxf(ship_scale, 0.01))

## Garante min <= max e mantém todos os spawns dentro de limites seguros.
func _clamp_spawn_ranges() -> void:
	var scale_ceiling := max_spawn_scale()
	var scale_floor := min_spawn_scale()
	obstacle_scale_min = clampf(obstacle_scale_min, scale_floor, scale_ceiling)
	obstacle_scale_max = clampf(obstacle_scale_max, scale_floor, scale_ceiling)
	if obstacle_scale_max < obstacle_scale_min:
		var tmp := obstacle_scale_min
		obstacle_scale_min = obstacle_scale_max
		obstacle_scale_max = tmp
	obstacle_density_min = clampf(obstacle_density_min, SPAWN_DENSITY_LIMITS.x, SPAWN_DENSITY_LIMITS.y)
	obstacle_density_max = clampf(obstacle_density_max, SPAWN_DENSITY_LIMITS.x, SPAWN_DENSITY_LIMITS.y)
	if obstacle_density_max < obstacle_density_min:
		var tmp := obstacle_density_min
		obstacle_density_min = obstacle_density_max
		obstacle_density_max = tmp
	obstacle_parts_min = clampi(obstacle_parts_min, SPAWN_PARTS_MIN, SPAWN_PARTS_MAX)
	obstacle_parts_max = clampi(obstacle_parts_max, SPAWN_PARTS_MIN, SPAWN_PARTS_MAX)
	if obstacle_parts_max < obstacle_parts_min:
		var tmp := obstacle_parts_min
		obstacle_parts_min = obstacle_parts_max
		obstacle_parts_max = tmp
	obstacle_part_size_min = maxf(obstacle_part_size_min, 0.05)
	obstacle_part_size_max = maxf(obstacle_part_size_max, obstacle_part_size_min)

func spawn_ranges() -> Dictionary:
	return {
		"scale": [obstacle_scale_min, obstacle_scale_max],
		"scale_floor": snappedf(min_spawn_scale(), 0.001),
		"scale_ceiling": snappedf(max_spawn_scale(), 0.001),
		"density": [obstacle_density_min, obstacle_density_max],
		"tiers": SPAWN_TIERS,
		"parts": [obstacle_parts_min, obstacle_parts_max],
		"part_size": [obstacle_part_size_min, obstacle_part_size_max],
		"shapes": AsteroidModel.MODEL_NAMES,
		"debris_split": [debris_split_min, debris_split_max],
		"debris_density_ratio": debris_density_ratio,
		"max_debris": max_debris,
		"cluster_chance": cluster_chance,
		"cluster_size": [cluster_size_min, cluster_size_max],
		"cluster_closing_speed": cluster_closing_speed,
		"sector_size": spawn_sector_size,
		"templates": _spawn_templates.size(),
		"safe_distance": obstacle_spawn_min_ahead,
		"hibernation_distance": hibernation_distance,
		"lod_distance": lod_distance,
		"ship_length_m": SHIP_LENGTH_M,
		"meters_per_unit": METERS_PER_UNIT,
		"asteroid_classes": ASTEROID_SIZE_CLASSES
	}

## Classe astronômica aproximada de um diâmetro em metros (referência GDD/TD).
func asteroid_class_for_diameter_m(diameter_m: float) -> String:
	for entry in ASTEROID_SIZE_CLASSES:
		if diameter_m >= float(entry["min_m"]) and diameter_m < float(entry["max_m"]):
			return str(entry["name"])
	return "gigante"

## Classe astronômica de um obstáculo vivo, pelo diâmetro de colisão atual.
func asteroid_class_for_obstacle(obs: Node3D) -> Dictionary:
	var diameter_m := float(obs.get("radius")) * 2.0 * METERS_PER_UNIT
	return {
		"diameter_m": snappedf(diameter_m, 1.0),
		"astro_class": asteroid_class_for_diameter_m(diameter_m)
	}

## Estado do gerador procedural (setores/seed/pool) para telemetria TCP.
func spawn_state() -> Dictionary:
	return {
		"sector": _sector_index,
		"seed": _sector_seed,
		"seed_raw": hash("voidra_sector_%d" % _sector_index),
		"sector_size": spawn_sector_size,
		"travel_distance": snappedf(_travel_distance, 0.01),
		"templates": _spawn_templates.size(),
		"templates_per_type": _templates_per_type,
		"pooled": _obstacle_pool.size(),
		"tier_counts": _spawn_tier_counts.duplicate(true),
		"max_debris": max_debris,
		"spawners": ["asteroides", "meteoros"]
	}

# --- RNG por setor -----------------------------------------------------------
func _ensure_sector_rng() -> void:
	if _spawn_template_system and _spawn_template_system.has_method("ensure_sector_rng"):
		_spawn_template_system.call("ensure_sector_rng")
		return
	if _sector_seed == 0:
		_reseed_sector()

func _reseed_sector() -> void:
	if _spawn_template_system and _spawn_template_system.has_method("reseed_sector"):
		_spawn_template_system.call("reseed_sector")
		return
	_sector_seed = maxi(1, absi(hash("voidra_sector_%d" % _sector_index)))
	_sector_rng.seed = _sector_seed

func _srandf() -> float:
	if _spawn_template_system and _spawn_template_system.has_method("srandf"):
		return float(_spawn_template_system.call("srandf"))
	_ensure_sector_rng()
	return _sector_rng.randf()

func _srandf_range(a: float, b: float) -> float:
	if _spawn_template_system and _spawn_template_system.has_method("srandf_range"):
		return float(_spawn_template_system.call("srandf_range", a, b))
	_ensure_sector_rng()
	return _sector_rng.randf_range(a, b)

func _srandi_range(a: int, b: int) -> int:
	if _spawn_template_system and _spawn_template_system.has_method("srandi_range"):
		return int(_spawn_template_system.call("srandi_range", a, b))
	_ensure_sector_rng()
	return _sector_rng.randi_range(a, b)

func _update_sector() -> void:
	if _spawn_template_system and _spawn_template_system.has_method("update_sector"):
		_spawn_template_system.call("update_sector")
		return
	var idx := int(floor(_travel_distance / maxf(spawn_sector_size, 1.0)))
	if idx == _sector_index:
		return
	_sector_index = idx
	_reseed_sector()

# --- Modelos pré-gerados -----------------------------------------------------
## Pré-gera N corpos por faixa (6 × N). Só escala/densidade variam no spawn;
## quantidade/tamanho/forma das partes vem do template e nunca é sorteada.
func _build_spawn_templates() -> void:
	if _spawn_template_system and _spawn_template_system.has_method("build_spawn_templates"):
		_spawn_template_system.call("build_spawn_templates")
		return
	_spawn_templates.clear()
	_spawn_template_visuals.clear()
	_templates_per_type = maxi(1, spawn_template_count)
	_reset_tier_spawn_timers()

# --- Visual do aglomerado ----------------------------------------------------
## O GDD descreve cada obstáculo como núcleo + 2–16 módulos (0,30–0,80 u), e o
## volume do corpo é Σ tamanho³. Aqui as peças são assadas numa única malha por
## template (1 draw call por corpo): núcleo na origem, módulos encaixados nas 6
## faces e o conjunto escalado para que a meia-extensão radial da malha (maior
## eixo) seja o raio de colisão do tier na escala 1. Assim o que se vê é o que
## se acerta.

## Constrói as variantes de dano de um template: núcleo + módulos encaixados nas
## faces, fundidos numa malha e escalados para a meia-extensão radial da malha
## ser o raio de colisão do tier. Determinístico por template.
func _build_template_visual(tpl: BodyProperties, seed: int) -> Dictionary:
	if _spawn_template_system and _spawn_template_system.has_method("build_template_visual"):
		return _spawn_template_system.call("build_template_visual", tpl, seed)
	return {}

## Cache por template: a malha é montada no primeiro spawn daquele template.
func _template_visual_for(template_index: int) -> Dictionary:
	if _spawn_template_system and _spawn_template_system.has_method("template_visual_for"):
		return _spawn_template_system.call("template_visual_for", template_index)
	if template_index < 0 or template_index >= _spawn_templates.size():
		return {}
	return {}

func _reset_tier_spawn_timers() -> void:
	if _danger_tier_system and _danger_tier_system.has_method("reset_tier_spawn_timers"):
		_danger_tier_system.call("reset_tier_spawn_timers")
		return
	_tier_last_spawn_s.clear()
	for _i in range(SPAWN_TIERS.size()):
		_tier_last_spawn_s.append(-999999.0)

func _tier_spawn_ready(tier_index: int) -> bool:
	if _danger_tier_system and _danger_tier_system.has_method("tier_spawn_ready"):
		return bool(_danger_tier_system.call("tier_spawn_ready", tier_index))
	if tier_index < 0 or tier_index >= SPAWN_TIERS.size():
		return true
	if _tier_last_spawn_s.size() != SPAWN_TIERS.size():
		_reset_tier_spawn_timers()
	var interval := float(SPAWN_TIERS[tier_index].get("avg_interval_s", 0.0)) * _danger_freq_mult
	if interval <= 0.0:
		return true
	var now_s := float(Time.get_ticks_msec()) / 1000.0
	return (now_s - _tier_last_spawn_s[tier_index]) >= interval

func _mark_tier_spawned(tier_index: int) -> void:
	if _danger_tier_system and _danger_tier_system.has_method("mark_tier_spawned"):
		_danger_tier_system.call("mark_tier_spawned", tier_index)
		return
	if tier_index < 0 or tier_index >= SPAWN_TIERS.size():
		return
	if _tier_last_spawn_s.size() != SPAWN_TIERS.size():
		_reset_tier_spawn_timers()
	_tier_last_spawn_s[tier_index] = float(Time.get_ticks_msec()) / 1000.0

func _apply_danger_scaling() -> void:
	if _danger_tier_system and _danger_tier_system.has_method("apply_danger_scaling"):
		_danger_tier_system.call("apply_danger_scaling")
		return
	var df := clampf(danger_level / 100.0, 0.0, 1.0)
	_danger_freq_mult = lerpf(1.0, 0.55, df)
	_danger_speed_mult = lerpf(1.0, 1.35, df)

func danger_value() -> float:
	return danger_level

func lethal_proximity(world_pos: Vector3) -> float:
	if _lethal_perimeter_system and _lethal_perimeter_system.has_method("lethal_proximity"):
		return float(_lethal_perimeter_system.call("lethal_proximity", world_pos))
	if not lethal_perimeter_enabled:
		return 1.0
	var ship_pos := _ship.global_position if _ship else Vector3.ZERO
	var center := _lethal_center(ship_pos)
	var dist := world_pos.distance_to(center)
	var r := maxf(lethal_radius, 1.0)
	var edge := maxf(lethal_hysteresis + 30.0, 30.0)
	if dist <= r:
		return 1.0
	return clampf(1.0 - (dist - r) / edge, 0.0, 1.0)

func _danger_tier_weight(tier_index: int, base_weight: float) -> float:
	var df := clampf(danger_level / 100.0, 0.0, 1.0)
	if SPAWN_TIERS.size() <= 1:
		return base_weight
	var tier_norm := float(tier_index) / float(SPAWN_TIERS.size() - 1)
	# No perigo alto, tiers maiores ganham peso; menores perdem um pouco.
	var mult := lerpf(1.0 - 0.35 * df, 1.0 + 0.8 * df, tier_norm)
	return maxf(base_weight * mult, 0.1)

## Escolhe a faixa pela ponderação e depois um dos N templates daquela faixa.
## Respeita avg_interval_s por tier (tempo médio entre spawns do tipo).
func _pick_template_index(min_tier_index: int = 0) -> int:
	if _spawn_template_system and _spawn_template_system.has_method("pick_template_index"):
		return int(_spawn_template_system.call("pick_template_index", min_tier_index))
	if _spawn_templates.is_empty():
		return -1
	return 0

func _update_lane_spacing() -> void:
	_lane_center_x = float(maxi(1, grid_columns) - 1) * 0.5
	_lane_center_y = float(maxi(1, grid_rows) - 1) * 0.5
	var vp := get_viewport()
	if vp:
		var size := vp.get_visible_rect().size
		var scale_x: float = clamp(size.x / 1280.0, 0.5, 2.0)
		var scale_y: float = clamp(size.y / 720.0, 0.5, 2.0)
		var old := Vector2(_lane_spacing_x, _lane_spacing_y)
		_lane_spacing_x = base_lane_spacing_x * scale_x
		_lane_spacing_y = base_lane_spacing_y * scale_y
		if absf(old.x - _lane_spacing_x) > 0.001 or absf(old.y - _lane_spacing_y) > 0.001:
			VoidraLog.debug("VEHICLE", "lane_spacing_changed", {
				"viewport": size, "from": old, "to": [_lane_spacing_x, _lane_spacing_y]
			})

func get_grid_size() -> Vector2i:
	return Vector2i(maxi(1, grid_columns), maxi(1, grid_rows))

func get_lane_spacing() -> Vector2:
	return Vector2(_lane_spacing_x, _lane_spacing_y)

func get_lane() -> Vector2i:
	return Vector2i(_lane_x, _lane_y)

func lane_offset(lane_x: int, lane_y: int) -> Vector2:
	return Vector2(
		(float(lane_x) - _lane_center_x) * _lane_spacing_x,
		(float(lane_y) - _lane_center_y) * _lane_spacing_y
	)

func lane_bounds() -> Vector2:
	# Meia-extensão da grade inteira em torno do centro (área ampliada).
	return Vector2(
		(_lane_center_x + 0.5) * _lane_spacing_x,
		(_lane_center_y + 0.5) * _lane_spacing_y
	)

func _wrap_lane_coord(value: float, half_extent: float) -> float:
	# Equivale a fposmod(value + half_extent, 2*half_extent) - half_extent.
	# Usado só no spawn/telemetria: a nave continua clampada nas bordas.
	var span := maxf(half_extent * 2.0, 0.001)
	return fposmod(value + half_extent, span) - half_extent

func _lane_step_interval(axis: int) -> float:
	# Tempo para andar uma faixa na mesma velocidade do avanço (Z).
	var spacing := _lane_spacing_x if axis == 0 else _lane_spacing_y
	return maxf(spacing / maxf(_flight_speed, 0.001), 0.016)

func toroidal_lane(world_pos: Vector3) -> Vector2i:
	# Índice 0..35 da posição no toro X/Y, mesmo fora da grade navegável.
	var bounds := lane_bounds()
	var wx := _wrap_lane_coord(world_pos.x, bounds.x)
	var wy := _wrap_lane_coord(world_pos.y, bounds.y)
	var ix := int(floor(wx / maxf(_lane_spacing_x, 0.001) + _lane_center_x))
	var iy := int(floor(wy / maxf(_lane_spacing_y, 0.001) + _lane_center_y))
	return Vector2i(
		clampi(ix, 0, grid_columns - 1),
		clampi(iy, 0, grid_rows - 1)
	)

func _lethal_center(ship_pos: Vector3) -> Vector3:
	if _lethal_perimeter_system and _lethal_perimeter_system.has_method("lethal_center"):
		return _lethal_perimeter_system.call("lethal_center", ship_pos)
	return ship_pos + Vector3(0.0, 0.0, maxf(lethal_radius - lethal_rear_margin, 0.0))

func _is_obstacle_in_lethal_volume(obs_pos: Vector3, ship_pos: Vector3) -> bool:
	if _lethal_perimeter_system and _lethal_perimeter_system.has_method("is_obstacle_in_lethal_volume"):
		return bool(_lethal_perimeter_system.call("is_obstacle_in_lethal_volume", obs_pos, ship_pos))
	if not lethal_perimeter_enabled:
		var bounds := lane_bounds()
		return absf(obs_pos.x) <= bounds.x and absf(obs_pos.y) <= bounds.y
	var center := _lethal_center(ship_pos)
	return obs_pos.distance_to(center) <= maxf(lethal_radius, 1.0)

func _is_lethal_position(world_pos: Vector3) -> bool:
	if _lethal_perimeter_system and _lethal_perimeter_system.has_method("is_lethal_position"):
		return bool(_lethal_perimeter_system.call("is_lethal_position", world_pos))
	var ship_pos := _ship.global_position if _ship else Vector3.ZERO
	return _is_obstacle_in_lethal_volume(world_pos, ship_pos)

func _desired_obstacle_lethal(obs: Node3D, ship_pos: Vector3) -> bool:
	if _lethal_perimeter_system and _lethal_perimeter_system.has_method("desired_obstacle_lethal"):
		return bool(_lethal_perimeter_system.call("desired_obstacle_lethal", obs, ship_pos))
	if not _is_valid_obstacle(obs):
		return false
	if "kind" in obs and str(obs.get("kind")) == "meteor":
		return bool(obs.get("lethal"))
	var center := _lethal_center(ship_pos)
	var dist := obs.global_position.distance_to(center)
	var r := maxf(lethal_radius, 1.0)
	var currently_lethal := bool(obs.get("lethal"))
	if currently_lethal:
		return dist <= r + maxf(lethal_hysteresis, 0.0)
	return dist <= r

func _set_obstacle_lethal(obs: Node3D, lethal: bool) -> bool:
	if _lethal_perimeter_system and _lethal_perimeter_system.has_method("set_obstacle_lethal"):
		return bool(_lethal_perimeter_system.call("set_obstacle_lethal", obs, lethal))
	if not _is_valid_obstacle(obs):
		return false
	if "kind" in obs and str(obs.get("kind")) == "meteor":
		return false
	var current := bool(obs.get("lethal"))
	if current == lethal:
		return false
	obs.set("lethal", lethal)
	return true

func _refresh_obstacle_lethality(ship_pos: Vector3) -> Dictionary:
	if _lethal_perimeter_system and _lethal_perimeter_system.has_method("refresh_obstacle_lethality"):
		return _lethal_perimeter_system.call("refresh_obstacle_lethality", ship_pos)
	var changed := 0
	var lethal_count := 0
	var fake_count := 0
	for obs in get_tree().get_nodes_in_group("obstacle"):
		if not _is_valid_obstacle(obs):
			continue
		if "kind" in obs and str(obs.get("kind")) == "meteor":
			continue
		var desired := _desired_obstacle_lethal(obs, ship_pos)
		if _set_obstacle_lethal(obs, desired):
			changed += 1
		if bool(obs.get("lethal")):
			lethal_count += 1
		else:
			fake_count += 1
	return {"changed": changed, "lethal": lethal_count, "fake": fake_count}

func _refresh_lethal_on_lane_margin() -> void:
	if not lethal_perimeter_enabled:
		return
	var current_lane := Vector2i(_lane_x, _lane_y)
	if current_lane == _last_lethal_lane:
		return
	_last_lethal_lane = current_lane
	var ship_pos := _ship.global_position if _ship else Vector3.ZERO
	var stats := _refresh_obstacle_lethality(ship_pos)
	VoidraLog.debug("LETHAL", "perimeter_lane_refresh", {
		"lane": [current_lane.x, current_lane.y],
		"ship": ship_pos,
		"radius": lethal_radius,
		"rear_margin": lethal_rear_margin,
		"changed": stats.get("changed", 0),
		"lethal": stats.get("lethal", 0),
		"fake": stats.get("fake", 0),
	})

func _clear_obstacles() -> void:
	if _asteroid_spawner and _asteroid_spawner.has_method("clear_obstacles"):
		_asteroid_spawner.call("clear_obstacles")
		return
	var to_remove: Array = []
	for obs in get_tree().get_nodes_in_group("obstacle"):
		if is_instance_valid(obs) and not obs.is_queued_for_deletion():
			to_remove.append(obs)
	for obs in to_remove:
		obs.queue_free()
	_collision_cooldowns.clear()
	if not to_remove.is_empty():
		VoidraLog.info("SPAWN", "obstacles_cleared", {"count": to_remove.size()})

## Horizonte dinâmico: distância fixa + tempo de antecedência × velocidade.
## Fica abaixo do far plane da câmera para o frustum não cullar no nascer.
func spawn_horizon() -> float:
	if _asteroid_spawner and _asteroid_spawner.has_method("spawn_horizon"):
		return float(_asteroid_spawner.call("spawn_horizon"))
	var horizon := obstacle_spawn_ahead + maxf(_flight_speed, 0.0) * maxf(spawn_horizon_seconds, 0.0)
	var far := 600.0
	if _camera != null and is_instance_valid(_camera):
		far = _camera.far
	var ceiling := maxf(far - 20.0, obstacle_spawn_min_ahead + 1.0)
	return clampf(horizon, obstacle_spawn_min_ahead + 1.0, ceiling)

## Horizonte FIXO usado apenas na CONTAGEM de obstáculos "ahead".
## Não depende da velocidade: assim a região não encolhe ao frear e não
## dispara surgimento em massa. Spawn de novos continua usando spawn_horizon().
func _spawn_count_horizon() -> float:
	if _asteroid_spawner and _asteroid_spawner.has_method("spawn_count_horizon"):
		return float(_asteroid_spawner.call("spawn_count_horizon"))
	var far := 600.0
	if _camera != null and is_instance_valid(_camera):
		far = _camera.far
	var ceiling := maxf(far - 20.0, obstacle_spawn_min_ahead + 1.0)
	# Horizonte de boost (velocidade máxima) como piso fixo de contagem.
	var boost_horizon := obstacle_spawn_ahead + (boost_speed_ratio * speed) * maxf(spawn_horizon_seconds, 0.0)
	boost_horizon = clampf(boost_horizon, obstacle_spawn_min_ahead + 1.0, ceiling)
	return maxf(boost_horizon, obstacle_spawn_min_ahead + 1.0)

## Distribui spawns entre a faixa próxima e o horizonte. A fração "near"
## mantém densidade legível perto da nave; o restante preenche todo o alcance
## até o horizonte para evitar lacuna vazia no meio do radar.
func _spawn_z_offset(force_near: bool = false) -> float:
	if _asteroid_spawner and _asteroid_spawner.has_method("spawn_z_offset"):
		return float(_asteroid_spawner.call("spawn_z_offset", force_near))
	var horizon := spawn_horizon()
	var near_band := clampf(spawn_z_band, 0.0, 200.0)
	var nearest := maxf(obstacle_spawn_near, 40.0)
	var near_end := clampf(nearest + near_band, nearest, horizon)
	if force_near or _srandf() < clampf(obstacle_near_fraction, 0.0, 1.0):
		return _srandf_range(nearest, near_end)
	return _srandf_range(nearest, maxf(horizon, nearest + 1.0))

func _near_band_end() -> float:
	if _asteroid_spawner and _asteroid_spawner.has_method("near_band_end"):
		return float(_asteroid_spawner.call("near_band_end"))
	return maxf(obstacle_spawn_near, 40.0) + clampf(spawn_z_band, 0.0, 200.0)

## Corpos perto da nave precisam ter tamanho legível na tela; no horizonte
## distante a roleta original (34/29/20/12/4/1%) permanece intacta.
func _visible_template_index(z_offset: float) -> int:
	if _asteroid_spawner and _asteroid_spawner.has_method("visible_template_index"):
		return int(_asteroid_spawner.call("visible_template_index", z_offset))
	if z_offset <= _near_band_end() \
			and _srandf() < clampf(obstacle_near_tier_bias, 0.0, 1.0):
		return _pick_template_index(clampi(obstacle_near_min_tier, 0, SPAWN_TIERS.size() - 1))
	return -1

## Utilitário de teste (TCP `spawn_monster`): coloca um monstro virtual de
## 43–100 mil peças à frente da nave, sem depender da chance de 1% da roleta.
func spawn_monster_ahead(distance: float = 1200.0) -> Dictionary:
	if _spawn_templates.is_empty():
		_build_spawn_templates()
	_fragment_meshes.clear()
	for i in range(8):
		var fm := ProceduralAsteroid.build(Vector3(0.3, 0.25, 0.35), 9000 + i, 2)
		if fm:
			_fragment_meshes.append(fm)
	var idx := SPAWN_TIERS.size() - 1
	var ship_pos := _ship.global_position if _ship else Vector3.ZERO
	var pos := ship_pos + Vector3(0.0, 0.0, clampf(distance, 120.0, 1500.0))
	# `_create_obstacle` recebe índice de template, não de tier: sem esta
	# conversão o "monstro" saía como micro (tier 0) e o teste mentia.
	var per_type := maxi(_templates_per_type, 1)
	var template_index := idx * per_type + _srandi_range(0, per_type - 1)
	var obs := _create_obstacle(pos, Vector3.ZERO, template_index)
	if not obs:
		return {"error": "failed to spawn monster"}
	var mbody: BodyProperties = obs.get("body")
	var diameter_m := float(obs.get("radius")) * 2.0 * METERS_PER_UNIT
	return {
		"id": obs.get_instance_id(), "tier": str(obs.get("tier")),
		"monster": bool(obs.get("monster")), "parts": mbody.parts,
		"radius": snappedf(float(obs.get("radius")), 0.01),
		"diameter_m": snappedf(diameter_m, 1.0),
		"astro_class": asteroid_class_for_diameter_m(diameter_m),
		"position": [snappedf(pos.x, 0.01), snappedf(pos.y, 0.01), snappedf(pos.z, 0.01)]
	}

## Utilitário de teste (TCP `force_collision`): spawna um corpo pequeno bem à
## frente, com velocidade convergente, para provar colisão/estilhaços no playtest.
func force_collision_ahead(distance: float = 80.0) -> Dictionary:
	if _spawn_templates.is_empty():
		_build_spawn_templates()
	_fragment_meshes.clear()
	for i in range(8):
		var fm := ProceduralAsteroid.build(Vector3(0.3, 0.25, 0.35), 9000 + i, 2)
		if fm:
			_fragment_meshes.append(fm)
	var ship_pos := _ship.global_position if _ship else Vector3.ZERO
	var pos := ship_pos + Vector3(0.0, 0.0, clampf(distance, 50.0, 300.0))
	var obs := _create_obstacle(pos, Vector3(0.0, 0.0, -40.0), 0)
	if not obs:
		return {"error": "failed to spawn collision target"}
	# Teste visual: o corpo já nasce opaco para a colisão ser vista de imediato.
	if obs.has_method("update_emerge"):
		obs.call("update_emerge", 999.0)
	return {
		"id": obs.get_instance_id(), "position": [pos.x, pos.y, pos.z],
		"velocity": [-0.0, -0.0, -40.0], "tier": str(obs.get("tier")),
		"radius": snappedf(float(obs.get("radius")), 0.01)
	}

# --- Meteoros (spawner separado; os 6 tiers não são alterados) ---------------
func spawn_meteor_ahead(distance: float = -1.0, variant: String = "") -> Dictionary:
	if _meteor_spawner and _meteor_spawner.has_method("spawn_ahead"):
		return _meteor_spawner.call("spawn_ahead", distance, variant)
	return {"error": "meteor spawner not ready"}

func spawn_meteor_swarm(count: int = 5) -> Dictionary:
	if _meteor_spawner and _meteor_spawner.has_method("spawn_swarm"):
		return {"ok": true, "spawned": _meteor_spawner.call("spawn_swarm", count)}
	return {"error": "meteor spawner not ready"}

func force_meteor_collision_ahead(distance: float = 140.0) -> Dictionary:
	if _meteor_spawner and _meteor_spawner.has_method("force_collision_ahead"):
		return _meteor_spawner.call("force_collision_ahead", distance)
	return {"error": "meteor spawner not ready"}

func meteor_state() -> Dictionary:
	if _meteor_spawner and _meteor_spawner.has_method("meteor_state"):
		return _meteor_spawner.call("meteor_state")
	return {"enabled": false, "active": 0, "error": "meteor spawner not ready"}

func _spawn_obstacles() -> void:
	if _asteroid_spawner and _asteroid_spawner.has_method("spawn_obstacles"):
		_asteroid_spawner.call("spawn_obstacles")
		return
	# Fallback legado (não esperado com SpawnerAsteroides configurado).
	_clear_obstacles()
	var spawned := 0
	while spawned < obstacle_count:
		var z_offset := _spawn_z_offset()
		if z_offset <= _near_band_end() and absf(z_offset - _last_cluster_z) < 60.0:
			z_offset = _last_cluster_z + 60.0
		_last_cluster_z = z_offset
		var tpl := _visible_template_index(z_offset)
		if _srandf() < cluster_chance and obstacle_count - spawned >= cluster_size_min:
			spawned += _spawn_cluster(z_offset, tpl)
		else:
			_create_obstacle(_random_spawn_position(z_offset), null, tpl)
			spawned += 1
	var ship_pos := _ship.global_position if _ship else Vector3.ZERO
	var lethal_stats := _refresh_obstacle_lethality(ship_pos)
	VoidraLog.info("SPAWN", "obstacles_spawned", {
		"requested": obstacle_count, "progress": progress, "alive": _alive,
		"lethal": lethal_stats.get("lethal", 0), "fake": lethal_stats.get("fake", 0)
	})

## Grupo convergente: corpos próximos com velocidades que se aproximam.
func _spawn_cluster(z_offset: float, template_index: int = -1) -> int:
	if _asteroid_spawner and _asteroid_spawner.has_method("spawn_cluster"):
		return int(_asteroid_spawner.call("spawn_cluster", z_offset, template_index))
	var center := _random_spawn_position(z_offset)
	if template_index < 0:
		template_index = _pick_template_index()
	var tier_index: int = clampi(template_index / maxi(_templates_per_type, 1), 0, SPAWN_TIERS.size() - 1)
	var axis := Vector3(_srandf_range(-1.0, 1.0), _srandf_range(-1.0, 1.0), _srandf_range(-0.2, 0.2)).normalized()
	var body_ref: BodyProperties = _spawn_templates[template_index] if template_index >= 0 and template_index < _spawn_templates.size() else null
	var body_radius: float = body_ref.collision_radius() if body_ref else 1.0
	var closing: float = cluster_closing_speed
	if tier_index >= 3:
		closing = 0.0
	elif tier_index == 2:
		closing *= 0.35
	var spacing := maxf(cluster_gap, body_radius * 2.6)
	var origin_jitter := _srandf_range(0.0, spacing * 0.4)
	_create_obstacle(center, axis * closing * 0.35, template_index)
	var count := _srandi_range(cluster_size_min, cluster_size_max)
	var per_side := [0, 0]
	for i in range(count):
		var side_index: int = i % 2
		var side := 1.0 if side_index == 0 else -1.0
		var slot: int = int(per_side[side_index]) + 1
		per_side[side_index] = slot
		var gap := spacing * float(slot) + origin_jitter
		_create_obstacle(center + axis * side * gap, -axis * side * closing, template_index)
	return count + 1

func _update_collision_recovery(delta: float) -> void:
	if _collision_system and _collision_system.has_method("update_collision_recovery"):
		_collision_system.call("update_collision_recovery", delta)
		return
	if _had_collision_this_frame:
		_collision_recovery_timer = 0.0
		return
	_collision_recovery_timer += delta
	while _collision_recovery_timer >= collision_recovery_interval:
		_collision_recovery_timer -= collision_recovery_interval
		if _collision_meter > 0.0:
			_collision_meter = max(0.0, _collision_meter - collision_recovery_amount)

func _random_spawn_position(z_offset: float) -> Vector3:
	if _asteroid_spawner and _asteroid_spawner.has_method("random_spawn_position"):
		return _asteroid_spawner.call("random_spawn_position", z_offset)
	var ship_z := _ship.global_position.z if _ship else 0.0
	var target_z := ship_z + z_offset
	var viewport := get_viewport()
	if _camera != null and is_instance_valid(_camera) and viewport:
		var size := viewport.get_visible_rect().size
		if size.x > 0.0 and size.y > 0.0:
			var m := clampf(spawn_screen_margin, 0.0, 0.45)
			var screen_pos := Vector2(_srandf_range(size.x * m, size.x * (1.0 - m)), _srandf_range(size.y * m, size.y * (1.0 - m)))
			var origin := _camera.project_ray_origin(screen_pos)
			var dir := _camera.project_ray_normal(screen_pos)
			if absf(dir.z) > 0.0001:
				var t := (target_z - origin.z) / dir.z
				if t > 0.0:
					var hit := origin + dir * t
					if not _is_lethal_position(hit) and _srandf() < 0.5:
						var ship_p: Vector3 = _ship.global_position if _ship else Vector3.ZERO
						var pull_r := maxf(lethal_radius * 0.45, 30.0)
						hit.x = ship_p.x + _srandf_range(-pull_r, pull_r)
						hit.y = ship_p.y + _srandf_range(-pull_r * 0.65, pull_r * 0.65)
					return hit
	VoidraLog.warn("SPAWN", "spawn_ray_fallback", {"target_z": target_z})
	var bounds := lane_bounds()
	return Vector3(_srandf_range(-bounds.x, bounds.x), _srandf_range(-bounds.y, bounds.y), target_z)

func _make_obstacle_material(lethal: bool) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	if lethal:
		mat.albedo_color = Color(0.72, 0.74, 0.78, 1.0)
		mat.roughness = 0.85
		mat.emission_enabled = true
		mat.emission = Color(0.35, 0.40, 0.55)
		mat.emission_energy_multiplier = 0.25
	else:
		# Fake/visual: mais escuro e azulado, claramente não-ameaça.
		mat.albedo_color = Color(0.25, 0.28, 0.35, 0.55)
		mat.roughness = 0.95
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		mat.emission_enabled = true
		mat.emission = Color(0.10, 0.14, 0.22)
		mat.emission_energy_multiplier = 0.08
	return mat

func _create_obstacle(pos: Vector3, forced_velocity = null,
		forced_template_index: int = -1, is_split: bool = false) -> Node3D:
	if _asteroid_spawner and _asteroid_spawner.has_method("create_obstacle"):
		return _asteroid_spawner.call("create_obstacle", pos, forced_velocity, forced_template_index, is_split)
	return null

func _despawn_old_obstacles(delta: float, obstacles: Array = []) -> void:
	if _asteroid_spawner and _asteroid_spawner.has_method("despawn_old_obstacles"):
		_asteroid_spawner.call("despawn_old_obstacles", delta, obstacles)
		return
	# Fallback legado (não esperado com SpawnerAsteroides configurado).
	var to_remove: Array = []
	var ship_z := _ship.global_position.z if _ship else 0.0
	var keep_ahead_z := ship_z + _spawn_count_horizon() + 30.0
	for obs in obstacles:
		if "kind" in obs and str(obs.get("kind")) == "meteor":
			continue
		if not _is_valid_obstacle(obs):
			to_remove.append(obs)
			continue
		if _is_in_view(obs):
			continue
		var oz: float = obs.global_position.z
		if oz >= ship_z and oz <= keep_ahead_z:
			continue
		to_remove.append(obs)
	for obs in to_remove:
		if _is_valid_obstacle(obs):
			_collision_cooldowns.erase(obs.get_instance_id())
			obs.visible = false
			obs.set_process(false)
			obs.set_physics_process(false)
			obs.remove_from_group("obstacle")
			_obstacle_pool.append(obs)

func _is_valid_obstacle(obs) -> bool:
	return is_instance_valid(obs) and obs is Node3D and not obs.is_queued_for_deletion()

func _obstacle_radius(obs: Node3D) -> float:
	if "radius" in obs:
		return obs.radius
	return 0.6

func _is_in_view(obs: Node3D) -> bool:
	if _camera == null or not is_instance_valid(_camera):
		return true  # no camera: never cull blindly
	# Frustum only (no occlusion test). Keep the sphere until fully outside.
	var center := obs.global_position
	if _camera.is_position_in_frustum(center):
		return true
	var radius := _obstacle_radius(obs)
	for offset in [Vector3(radius, 0, 0), Vector3(-radius, 0, 0),
			Vector3(0, radius, 0), Vector3(0, -radius, 0),
			Vector3(0, 0, radius), Vector3(0, 0, -radius)]:
		if _camera.is_position_in_frustum(center + offset):
			return true
	return false

func _maintain_obstacle_count(obstacles: Array = []) -> void:
	if _asteroid_spawner and _asteroid_spawner.has_method("maintain_obstacle_count"):
		_asteroid_spawner.call("maintain_obstacle_count", obstacles)
		return
	# Fallback legado (não esperado com SpawnerAsteroides configurado).
	var ship_z := _ship.global_position.z if _ship else 0.0
	var count_horizon := _spawn_count_horizon()
	var ahead_count := 0
	var near_count := 0
	var near_end := ship_z + _near_band_end()
	for obs in obstacles:
		if not _is_valid_obstacle(obs):
			continue
		if "kind" in obs and str(obs.get("kind")) == "meteor":
			continue
		var p: Vector3 = obs.global_position
		if p.z > ship_z and p.z <= ship_z + count_horizon:
			ahead_count += 1
		if p.z > ship_z and p.z <= near_end:
			near_count += 1
	const MAX_SPAWN_PER_FRAME := 2
	var replenished := 0
	while (ahead_count < obstacle_count or near_count < obstacle_near_target) \
			and replenished < MAX_SPAWN_PER_FRAME:
		var force_near := near_count < obstacle_near_target
		var z_offset := _spawn_z_offset(force_near)
		var tpl := _visible_template_index(z_offset)
		if force_near:
			near_count += 1
		if _srandf() < cluster_chance and obstacle_count - ahead_count >= cluster_size_min:
			var added := _spawn_cluster(z_offset, tpl)
			ahead_count += added
			replenished += added
		else:
			_create_obstacle(_random_spawn_position(z_offset), null, tpl)
			ahead_count += 1
			replenished += 1
	if replenished > 0:
		VoidraLog.debug("SPAWN", "obstacles_replenished", {
			"added": replenished, "ahead_total": ahead_count, "target": obstacle_count,
			"near": near_count, "near_target": obstacle_near_target,
			"ship_z": ship_z, "count_horizon": snappedf(count_horizon, 0.01),
			"spawn_horizon": snappedf(spawn_horizon(), 0.01)
		})

# --- Arma (hitscan) -----------------------------------------------------------
## Um tiro remove até `weapon_modules_per_shot` peças do alvo mais próximo.
## Não aloca projétil nem nó: testa só a lista de obstáculos já existente.
## `charged` é opcional para não alterar o tiro comum (asteroide intacto).
func fire_weapon(charged: bool = false) -> void:
	if _weapon_system and _weapon_system.has_method("fire_weapon"):
		_weapon_system.call("fire_weapon", charged)
		return
	# Fallback mínimo
	if not _alive or _weapon_cooldown_timer > 0.0:
		return
	_weapon_cooldown_timer = weapon_cooldown
	_shots_fired += 1

## Carga/míssil: derruba o meteoro num tiro; no asteroide não muda nada.
func fire_charged_weapon() -> void:
	if _weapon_system and _weapon_system.has_method("fire_charged_weapon"):
		_weapon_system.call("fire_charged_weapon")
		return
	fire_weapon(true)


func weapon_state() -> Dictionary:
	if _weapon_system and _weapon_system.has_method("weapon_state"):
		return _weapon_system.call("weapon_state")
	return {
		"shots": _shots_fired,
		"cooldown": snappedf(_weapon_cooldown_timer, 0.01),
		"modules_per_shot": weapon_modules_per_shot,
		"interval_s": weapon_cooldown,
		"range": weapon_range,
		"aim_cone_deg": weapon_aim_angle_deg,
		"avg_frame_ms": snappedf(_perf_avg_frame_ms, 0.01),
		"last_shot": _last_shot
	}

func _process(delta: float) -> void:
	if _restart_pending:
		_restart_timer -= delta
		if _restart_timer <= 0.0:
			_restart_pending = false
			_restart()
		return
	if not _alive:
		return
	_had_collision_this_frame = false
	if _collision_system and _collision_system.has_method("tick_cooldowns"):
		_collision_system.call("tick_cooldowns", delta)
	else:
		for id in _collision_cooldowns.keys():
			_collision_cooldowns[id] -= delta
			if _collision_cooldowns[id] <= 0.0:
				_collision_cooldowns.erase(id)
		for id in _obstacle_pair_cooldowns.keys():
			_obstacle_pair_cooldowns[id] -= delta
			if _obstacle_pair_cooldowns[id] <= 0.0:
				_obstacle_pair_cooldowns.erase(id)
	_update_lane_spacing()

	# Arma: disparo contínuo, limitado pelo cooldown (5 tiros/s por padrão).
	if _weapon_system and _weapon_system.has_method("tick"):
		_weapon_system.call("tick", delta)
	else:
		_weapon_cooldown_timer = maxf(_weapon_cooldown_timer - delta, 0.0)
		if Input.is_action_pressed("fire"):
			fire_weapon()
	# Estatísticas de custo por frame (janela deslizante de 2 s) — sem arestas.
	_perf_frame_count += 1
	_perf_frame_time_sum += delta
	if _perf_frame_time_sum >= 2.0:
		_perf_avg_frame_ms = 1000.0 * _perf_frame_time_sum / float(_perf_frame_count)
		_perf_frame_count = 0
		_perf_frame_time_sum = 0.0
	_perf_report_timer += delta
	if _perf_report_timer >= PERF_REPORT_INTERVAL:
		_perf_report_timer = 0.0
		var obs_count := get_tree().get_nodes_in_group("obstacle").size()
		var debris_count := get_tree().get_nodes_in_group("debris").size()
		var flash_count := get_tree().get_nodes_in_group("impact_flash").size()
		var meteor_count := 0
		if _meteor_spawner and _meteor_spawner.has_method("get_active_count"):
			meteor_count = int(_meteor_spawner.call("get_active_count"))
		elif _meteor_spawner and "_active" in _meteor_spawner:
			meteor_count = (_meteor_spawner.get("_active") as Array).size()
		var lethal_count := 0
		var fake_count := 0
		for obs in get_tree().get_nodes_in_group("obstacle"):
			if not is_instance_valid(obs):
				continue
			if "kind" in obs and str(obs.get("kind")) == "meteor":
				continue
			if bool(obs.get("lethal")):
				lethal_count += 1
			else:
				fake_count += 1
		var fps_est := 1000.0 / maxf(_perf_avg_frame_ms, 0.001)
		VoidraLog.info("PERF", "performance_report", {
			"avg_frame_ms": snappedf(_perf_avg_frame_ms, 0.01),
			"fps_est": snappedf(fps_est, 0.1),
			"obstacles": obs_count,
			"obstacles_lethal": lethal_count,
			"obstacles_fake": fake_count,
			"meteors": meteor_count,
			"debris_active": debris_count,
			"debris_pool": _impact_system.call("pool_stats").get("debris_pool", 0) if _impact_system and _impact_system.has_method("pool_stats") else _debris_pool.size(),
			"impact_flash_active": flash_count,
			"impact_flash_pool": _impact_system.call("pool_stats").get("impact_flash_pool", 0) if _impact_system and _impact_system.has_method("pool_stats") else _impact_flash_pool.size(),
			"obstacle_pool": _obstacle_pool.size(),
			"speed": snappedf(_flight_speed, 0.01),
			"alive": _alive
		})

	# Controle de velocidade: boost/freio/turbo/coast/lerp.
	if _flight_control_system and _flight_control_system.has_method("tick"):
		_flight_control_system.call("tick", delta)
	else:
		_desired_power = cruise_power
		_desired_speed_ratio = 1.0
		if _stun_timer > 0.0:
			_desired_power = collision_power
		else:
			_boosting = Input.is_action_pressed("boost")
			_braking = Input.is_action_pressed("brake")
			if _braking:
				_desired_power = brake_power
			elif _boosting:
				_desired_power = 1.0
				_desired_speed_ratio = boost_speed_ratio
		_speed_ratio = lerpf(_speed_ratio, _desired_speed_ratio, 1.0 - exp(-speed_ratio_response * delta))
		_target_power = lerpf(_target_power, _desired_power, 1.0 - exp(-power_response * delta))
		if _flight:
			_flight.set_power(_target_power)
		var min_ratio: float = _flight.min_speed_ratio if _flight else 0.35
		var target_speed: float = speed * (min_ratio + (_speed_ratio - min_ratio) * _target_power) * _danger_speed_mult
		var lag_time: float = accel_time if target_speed >= _flight_speed else brake_time
		var rate: float = EXP_SETTLE_FACTOR / maxf(lag_time, 0.001)
		_flight_speed += (target_speed - _flight_speed) * (1.0 - exp(-rate * delta))

	# Deriva/tumble é só visual e de controle (autoridade reduzida no Hull).
	# ANTES este bloco cortava `_desired_power = 0` quando drift_armed, então
	# no cruzeiro (12 u/s < 120 u/s de referência) a nave parava e o fluxo de
	# asteroides parava junto — nada chegava à tela. Potência agora permanece
	# a do cruzeiro/freio/boost; somente o stun por colisão pode cortá-la.

	# Nave fixa no limiar próximo: o PathFollow3D não avança (progress = 0).
	# O fluxo é que desce na direção da nave, na velocidade real de voo.
	# A distância percorrida continua apenas em _total_progress (score/checkpoint).
	_total_progress += _flight_speed * delta
	_travel_distance = _total_progress
	danger_level = clampf(_total_progress * danger_ramp_per_100m / 100.0, 0.0, 100.0)
	_mark_danger_100_reached()
	_apply_danger_scaling()
	_update_sector()
	var flow_step := _flight_speed * delta
	var flow_ship_z := _ship.global_position.z if _ship else 0.0
	if _world_flow_system and _world_flow_system.has_method("tick"):
		_world_flow_system.call("tick", delta, flow_step, flow_ship_z)
	else:
		for obs in get_tree().get_nodes_in_group("obstacle"):
			if not _is_valid_obstacle(obs):
				continue
			if "kind" in obs and str(obs.get("kind")) == "meteor":
				continue
			obs.global_position.z -= flow_step
			if obs.has_method("update_emerge"):
				obs.call("update_emerge", delta)
			var dz := absf(obs.global_position.z - flow_ship_z)
			var dormant := dz > hibernation_distance
			if bool(obs.get("hibernated")) != dormant:
				obs.set("hibernated", dormant)
				obs.set_process(not dormant)
			if obs.has_method("update_lod"):
				obs.call("update_lod", dz)

	if _score_system and _score_system.has_method("tick"):
		_score_system.call("tick", delta)
	else:
		_score = int(_total_progress) * _multiplier
		Globals.score = _score
		if _score != _last_emitted_score:
			_last_emitted_score = _score
			Globals.score_changed.emit(_score)
		if _total_progress >= _next_checkpoint:
			_multiplier = mini(_multiplier + 1, 5)
			_next_checkpoint += checkpoint_interval
			Globals.checkpoint_reached.emit()

	# Collision detection com varredura de segmento (swept sphere).
	if _world_flow_system and _world_flow_system.has_method("sweep_ship_collisions"):
		_world_flow_system.call("sweep_ship_collisions", delta, flow_step)
	else:
		var ship_pos := _ship.global_position if _ship else Vector3.ZERO
		_lethal_refresh_timer += delta
		if lethal_perimeter_enabled and _lethal_refresh_timer >= LETHAL_REFRESH_INTERVAL:
			_lethal_refresh_timer = 0.0
			_refresh_obstacle_lethality(ship_pos)
		var prev_pos := _prev_ship_pos - Vector3(0.0, 0.0, flow_step)
		var obstacles_s := get_tree().get_nodes_in_group("obstacle")
		for obs in obstacles_s:
			if not _is_valid_obstacle(obs):
				continue
			if "lethal" in obs and not obs.lethal:
				continue
			var obs_radius: float = obs.radius if "radius" in obs else 0.6
			var obs_pos: Vector3 = obs.global_position
			var reach := collision_radius + obs_radius
			if absf(obs_pos.z - ship_pos.z) > reach + absf(ship_pos.z - prev_pos.z):
				continue
			if absf(obs_pos.x - ship_pos.x) > reach or absf(obs_pos.y - ship_pos.y) > reach:
				continue
			var sweep := _sweep_sphere(prev_pos, ship_pos, obs_pos, reach)
			if sweep.get("hit", false):
				_handle_collision(sweep["point"], obs_pos, obs, obs_radius)
				break
	if not _alive:
		return
	var obstacles := get_tree().get_nodes_in_group("obstacle")

	# Recovery: every 3s without collision recover 2 of collision meter.
	_update_collision_recovery(delta)

	# Despawn safe_to_free; run before maintain; filter queued.
	if _asteroid_spawner and _asteroid_spawner.has_method("despawn"):
		_asteroid_spawner.call("despawn", delta, obstacles)
	else:
		_despawn_old_obstacles(delta, obstacles)

	# Maintain obstacle count ahead
	if _asteroid_spawner and _asteroid_spawner.has_method("maintain"):
		_asteroid_spawner.call("maintain", obstacles)
	else:
		_maintain_obstacle_count(obstacles)

	# Spawner de meteoros: cadência, cull por raio, HUD e áudio.
	if _meteor_spawner and _meteor_spawner.has_method("update"):
		_meteor_spawner.call("update", delta)

	# Obstáculos também colidem entre si pela mesma cadeia de regras.
	if obstacle_collision_enabled:
		_resolve_obstacle_collisions(obstacles)

	# Movimento lateral/vertical: input de faixa, stun, mola e offset.
	if _movement_system and _movement_system.has_method("tick"):
		_movement_system.call("tick", delta)
	else:
		if _stun_timer > 0.0:
			_stun_timer -= delta
		var bounds := lane_bounds()
		_current_offset.x = clampf(_target_offset.x, -bounds.x, bounds.x)
		_current_offset.y = clampf(_target_offset.y, -bounds.y, bounds.y)
		if _ship:
			_ship.position = _current_offset
			_prev_ship_pos = _ship.global_position
		_maneuver_speed = maxf(_flight_speed, 0.0)

	if VoidraLog.is_enabled(VoidraLog.LEVEL_TRACE, "VEHICLE"):
		VoidraLog.trace("VEHICLE", "vehicle_frame", {
			"progress": snappedf(progress, 0.01), "total": snappedf(_total_progress, 0.01),
			"score": _score, "lane": [_lane_x, _lane_y],
			"offset": _ship.position if _ship else Vector3.ZERO,
			"velocity": [_vel_x, _vel_y],
			"stun": snappedf(_stun_timer, 0.01), "meter": _collision_meter,
			"grid": [grid_columns, grid_rows], "flight_speed": snappedf(_flight_speed, 0.01),
			"maneuver_speed": snappedf(_maneuver_speed, 0.01),
			"lane_step_s": [snappedf(_lane_step_interval(0), 0.01), snappedf(_lane_step_interval(1), 0.01)],
			"engine_power": snappedf(_flight.power_value() if _flight else 1.0, 0.01),
			"boost": _boosting, "brake": _braking,
			"target_power": snappedf(_target_power, 0.01),
			"speed_ratio": snappedf(_speed_ratio, 0.01),
			"steer": Vector2(_flight.steer_axes().x, _flight.steer_axes().y) if _flight else Vector2.ZERO,
			"multiplier": _multiplier, "obstacles": obstacles.size()
		})

func _log_lane_input(action: String) -> void:
	VoidraLog.debug("INPUT", "lane_input", {
		"action": action, "lane": [_lane_x, _lane_y],
		"lane_spacing": [_lane_spacing_x, _lane_spacing_y], "source": "player"
	})

func _sweep_sphere(from: Vector3, to: Vector3, center: Vector3, radius: float) -> Dictionary:
	## Primeiro contato do segmento from→to com a esfera center/radius.
	## Sem contato no intervalo, retorna hit=false com point=to.
	var d: Vector3 = to - from
	var a: float = d.dot(d)
	var f: Vector3 = from - center
	var c: float = f.dot(f) - radius * radius
	if a < 0.000001:
		return {"hit": c <= 0.0, "t": 0.0, "point": from}
	var b: float = 2.0 * f.dot(d)
	var disc: float = b * b - 4.0 * a * c
	if disc < 0.0:
		return {"hit": false, "t": 1.0, "point": to}
	var sq: float = sqrt(disc)
	var t1: float = (-b - sq) / (2.0 * a)
	var t2: float = (-b + sq) / (2.0 * a)
	var t: float = -1.0
	if t1 >= 0.0 and t1 <= 1.0:
		t = t1
	elif c <= 0.0 and t2 >= 0.0:  # já começou dentro da esfera
		t = 0.0
	elif t2 >= 0.0 and t2 <= 1.0:
		t = t2
	if t < 0.0:
		return {"hit": false, "t": 1.0, "point": to}
	return {"hit": true, "t": t, "point": from + d * t}

func _handle_collision(ship_pos: Vector3, obs_pos: Vector3, obs: Node3D, obs_radius: float) -> void:
	if _collision_system and _collision_system.has_method("handle_collision"):
		_collision_system.call("handle_collision", ship_pos, obs_pos, obs, obs_radius)

## Cadeia de quebra compartilhada: cada impacto arranca 1–6 partes reais do
## aglomerado, gera estilhaços e encolhe o que sobrou. Só quando não há mais
## partes para arrancar é que a energia vira fragmentação provisória.
func _resolve_obstacle_break(obs: Node3D, obs_body: BodyProperties, obs_pos: Vector3,
		normal: Vector3, impact_energy: float, approach_speed: float,
		inherited: Vector3) -> Dictionary:
	if _collision_system and _collision_system.has_method("resolve_obstacle_break"):
		return _collision_system.call("resolve_obstacle_break", obs, obs_body, obs_pos, normal, impact_energy, approach_speed, inherited)
	return {"detached": 0, "fragments": 0}

## Cada corpo sai com a nova velocidade e pode bater no próximo (cadeia).
func _resolve_obstacle_collisions(obstacles: Array = []) -> void:
	if _collision_system and _collision_system.has_method("resolve_obstacle_collisions"):
		_collision_system.call("resolve_obstacle_collisions", obstacles)
		return

## Faíscas curtas, visíveis mesmo quando a colisão não fragmenta o corpo.
func _spawn_impact_flash(at: Vector3, dir: Vector3, tint: Color, count: int) -> void:
	if _impact_system and _impact_system.has_method("spawn_impact_flash"):
		_impact_system.call("spawn_impact_flash", at, dir, tint, count)

func _recycle_impact_flash(node: CPUParticles3D) -> void:
	if _impact_system and _impact_system.has_method("_recycle_impact_flash"):
		_impact_system.call("_recycle_impact_flash", node)

func _recycle_debris(node: MeshInstance3D) -> void:
	if _impact_system and _impact_system.has_method("_recycle_debris"):
		_impact_system.call("_recycle_debris", node)

func _clear_transients() -> void:
	if _impact_system and _impact_system.has_method("clear_transients"):
		_impact_system.call("clear_transients")
		return
	for node in get_tree().get_nodes_in_group("debris"):
		if is_instance_valid(node) and node.has_method("return_to_pool"):
			node.call("return_to_pool")
	for node in get_tree().get_nodes_in_group("impact_flash"):
		if is_instance_valid(node) and node.has_method("return_to_pool"):
			node.call("return_to_pool")

## No impacto o estilhaço se divide em 1–3 pedaços menores (sem recursão).
## Cada pedaço herda a forma e encolhe gradualmente até sumir.
func _spawn_debris(body: BodyProperties, at: Vector3, vel: Vector3, omega: Vector3) -> void:
	if _impact_system and _impact_system.has_method("spawn_debris"):
		_impact_system.call("spawn_debris", body, at, vel, omega)

## Velocidade inicial de um estilhaço: direção e magnitude totalmente aleatórias.
func _random_debris_velocity(p_max_speed: float) -> Vector3:
	if _impact_system and _impact_system.has_method("random_debris_velocity"):
		return _impact_system.call("random_debris_velocity", p_max_speed)
	var dir := Vector3(randf_range(-1.0, 1.0), randf_range(-1.0, 1.0), randf_range(-1.0, 1.0)).normalized()
	return dir * randf_range(0.0, maxf(p_max_speed, 0.001))

## Fragmentação: estilhaços fora do grupo "obstacle" (não causam dano).
func _spawn_fragments(body: BodyProperties, center: Vector3, normal: Vector3,
		approach_speed: float, energy: float) -> int:
	if _impact_system and _impact_system.has_method("spawn_fragments"):
		return int(_impact_system.call("spawn_fragments", body, center, normal, approach_speed, energy))
	return 0

func _load_high_score() -> void:
	if _run_state_system and _run_state_system.has_method("load_high_score"):
		_run_state_system.call("load_high_score")
		return
	var cfg := ConfigFile.new()
	if cfg.load("user://voidra_highscore.cfg") == OK:
		_high_score = int(cfg.get_value("score", "best", 0))

func _run_elapsed_s(now_ms: int = -1) -> float:
	if _run_state_system and _run_state_system.has_method("run_elapsed_s"):
		return float(_run_state_system.call("run_elapsed_s", now_ms))
	if _run_start_ms <= 0:
		return 0.0
	var ms := Time.get_ticks_msec() if now_ms < 0 else now_ms
	return maxf(float(ms - _run_start_ms) / 1000.0, 0.0)

func _begin_run_telemetry() -> void:
	if _run_state_system and _run_state_system.has_method("begin_run_telemetry"):
		_run_state_system.call("begin_run_telemetry")
		return
	_run_seq += 1
	_run_start_ms = Time.get_ticks_msec()
	_run_id = "run_%d_%d" % [_run_start_ms, _run_seq]
	_time_to_danger_100_ms = -1
	_time_to_collision_max_ms = -1
	_game_over_reason = ""
	_game_over_at_ms = -1
	_danger_100_reached = false
	_collision_max_reached = false
	_game_over_emitted = false

func telemetry_snapshot() -> Dictionary:
	if _run_state_system and _run_state_system.has_method("telemetry_snapshot"):
		return _run_state_system.call("telemetry_snapshot")
	var now_ms := Time.get_ticks_msec()
	var elapsed := _run_elapsed_s(now_ms)
	var danger_meter := clampf(danger_level, 0.0, 100.0)
	var collision_meter := clampf(_collision_meter, 0.0, collision_meter_max)
	var collision_max := maxf(collision_meter_max, 0.001)
	return {
		"danger": {"level": snappedf(danger_meter, 0.01), "level_max": 100.0, "percent": snappedf(danger_meter, 0.01), "in_critical_zone": danger_meter >= DANGER_CRITICAL_ZONE},
		"collision": {"meter": snappedf(collision_meter, 0.01), "meter_max": snappedf(collision_meter_max, 0.01), "percent": snappedf((collision_meter / collision_max) * 100.0, 0.01)},
		"run": {"run_id": _run_id, "started_at_ms": _run_start_ms, "elapsed_s": snappedf(elapsed, 0.001)}
	}

func _mark_danger_100_reached() -> void:
	if _run_state_system and _run_state_system.has_method("mark_danger_100_reached"):
		_run_state_system.call("mark_danger_100_reached")
		return
	if _danger_100_reached or danger_level < 100.0:
		return
	_danger_100_reached = true
	_time_to_danger_100_ms = Time.get_ticks_msec()

func _mark_collision_max_reached() -> void:
	if _run_state_system and _run_state_system.has_method("mark_collision_max_reached"):
		_run_state_system.call("mark_collision_max_reached")
		return
	if _collision_max_reached or _collision_meter < collision_meter_max:
		return
	_collision_max_reached = true
	_time_to_collision_max_ms = Time.get_ticks_msec()

func _update_high_score() -> void:
	if _run_state_system and _run_state_system.has_method("update_high_score"):
		_run_state_system.call("update_high_score")
		return
	if _score > _high_score:
		_high_score = _score
		var cfg := ConfigFile.new()
		cfg.set_value("score", "best", _high_score)
		cfg.save("user://voidra_highscore.cfg")
	Globals.high_score = _high_score

func _die(cause: String) -> void:
	if _game_over_emitted:
		return
	_alive = false
	_game_over_emitted = true
	_game_over_reason = cause
	_game_over_at_ms = Time.get_ticks_msec()
	if cause == "collision_meter":
		_mark_collision_max_reached()
	VoidraLog.warn("VEHICLE", "ship_died", {
		"cause": cause, "score": _score, "progress": snappedf(_total_progress, 0.1),
		"meter": _collision_meter, "multiplier": _multiplier,
		"run_id": _run_id
	})
	VoidraLog.info("RUN", "game_over", {
		"run_id": _run_id,
		"reason": cause,
		"elapsed_s": snappedf(_run_elapsed_s(_game_over_at_ms), 0.001),
		"time_to_danger_100_s": null if _time_to_danger_100_ms < 0 else snappedf(float(_time_to_danger_100_ms - _run_start_ms) / 1000.0, 0.001),
		"time_to_collision_max_s": null if _time_to_collision_max_ms < 0 else snappedf(float(_time_to_collision_max_ms - _run_start_ms) / 1000.0, 0.001),
		"score": _score,
		"progress": snappedf(_total_progress, 0.01),
		"collision_meter": snappedf(_collision_meter, 0.01),
		"collision_meter_max": snappedf(collision_meter_max, 0.01),
		"danger_level": snappedf(danger_level, 0.01)
	})
	_update_high_score()
	Globals.player_died.emit()
	# Reinício assíncrono removido: consome ação pendente no _process.
	_restart_pending = true
	_restart_timer = 1.0

func _restart() -> void:
	_clear_transients()
	# Sem wrap: a nave já está no limiar próximo. O fluxo é renovado no limiar
	# distante para a nova partida começar sem obstáculos colados na nave.
	progress = 0.0
	_last_cluster_z = 0.0
	_lane_x = int(_lane_center_x)
	_lane_y = int(_lane_center_y)
	_last_lethal_lane = Vector2i(_lane_x, _lane_y)
	_lethal_refresh_timer = 0.0
	_current_offset = Vector3.ZERO
	_target_offset = Vector3.ZERO
	if _score_system and _score_system.has_method("reset"):
		_score_system.call("reset")
	else:
		_multiplier = 1
		_next_checkpoint = checkpoint_interval
		_total_progress = 0.0
		_score = 0
		_last_emitted_score = -1
		Globals.score = 0
	if _ship:
		_ship.position = Vector3.ZERO
	_prev_ship_pos = Vector3.ZERO
	_vel_x = 0.0
	_vel_y = 0.0
	_flight_speed = 0.0
	if _flight:
		_flight.set_power(cruise_power)
		_flight.set_steer(0.0, 0.0)
	_stun_timer = 0.0
	_repeat_x = 0.0
	_repeat_y = 0.0
	_boosting = false
	_braking = false
	_target_power = cruise_power
	_speed_ratio = 1.0
	_collision_meter = 0.0
	_collision_recovery_timer = 0.0
	_had_collision_this_frame = false
	_collision_cooldowns.clear()
	_weapon_cooldown_timer = 0.0
	_shots_fired = 0
	_last_shot = {}
	_spawn_tier_counts.clear()
	_reset_tier_spawn_timers()
	# Setores recomeçam do zero: a partida é reproduzível pela mesma seed.
	_travel_distance = 0.0
	_sector_index = 0
	_reseed_sector()
	_alive = true
	Globals.score = 0
	Globals.high_score = _high_score
	if _hud:
		_hud.reset()
	if _meteor_spawner and _meteor_spawner.has_method("reset"):
		_meteor_spawner.call("reset")
	_begin_run_telemetry()
	_start_spawners()
	VoidraLog.info("VEHICLE", "game_restarted", {
		"spawn_flow": "respawned_at_horizon", "lane": [_lane_x, _lane_y],
		"flight_speed": _flight_speed, "alive": _alive
	})
