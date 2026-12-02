extends PathFollow3D

const OBSTACLE_SCRIPT = preload("res://scripts/gameplay/obstacle.gd")
const DEBRIS_SCRIPT = preload("res://scripts/gameplay/debris.gd")
const IMPACT_FLASH_SCRIPT = preload("res://scripts/gameplay/impact_flash.gd")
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
	_ensure_sector_rng()
	_load_high_score()
	_build_spawn_templates()
	_fragment_meshes.clear()
	for i in range(8):
		var fm := ProceduralAsteroid.build(Vector3(0.3, 0.25, 0.35), 9000 + i, 2)
		if fm:
			_fragment_meshes.append(fm)
	_asteroid_spawner = get_node_or_null("/root/Main/SpawnerAsteroides")
	_meteor_spawner = get_node_or_null("/root/Main/SpawnerMeteoros")
	if _asteroid_spawner and _asteroid_spawner.has_method("configure"):
		_asteroid_spawner.call("configure", self)
	if _meteor_spawner and _meteor_spawner.has_method("configure"):
		_meteor_spawner.call("configure", self)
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
	var track := get_parent() as Path3D
	if track:
		var curve := Curve3D.new()
		curve.add_point(Vector3.ZERO)
		curve.add_point(Vector3(0, 0, track_length))
		track.curve = curve
	_camera = _ship.get_node_or_null("Camera3D") if _ship else null
	_prev_ship_pos = _ship.global_position if _ship else Vector3.ZERO
	if not _flight:
		VoidraLog.warn("FLIGHT", "flight_hub_missing", {"fallback": "constant_speed"})
	_hud = HUD_SCRIPT.new()
	_hud.name = "HUD"
	_hud.configure(self)
	add_child(_hud)
	_setup_asteroid_belt()
	_begin_run_telemetry()
	# Deferred: avoid add_child() while parent is busy setting up children.
	call_deferred("_start_spawners")

## Inicia os dois spawners sem alterar a ordem de _ready do cenário.
func _start_spawners() -> void:
	if _asteroid_spawner and _asteroid_spawner.has_method("spawn_initial"):
		_asteroid_spawner.call("spawn_initial")
	else:
		_spawn_obstacles()

## Cinturão visual denso/profundo: MultiMesh sem colisão, curva só no shader.
func _setup_asteroid_belt() -> void:
	if _asteroid_belt != null and is_instance_valid(_asteroid_belt):
		return
	_asteroid_belt = BELT_SCRIPT.new()
	_asteroid_belt.name = "AsteroidBelt"
	if _asteroid_belt.has_method("configure"):
		_asteroid_belt.call("configure", _ship, self)
	var belt_parent = get_node_or_null("/root/Main")
	if belt_parent:
		belt_parent.call_deferred("add_child", _asteroid_belt)
	else:
		call_deferred("add_child", _asteroid_belt)
	VoidraLog.info("BELT", "belt_attached", {
		"parent": str(belt_parent.get_path()) if belt_parent else str(get_path())
	})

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
	if _sector_seed == 0:
		_reseed_sector()

func _reseed_sector() -> void:
	# Guardamos a seed à parte: `RandomNumberGenerator.seed` reflete o estado
	# corrente após randf(), então não serve como identificador determinístico.
	_sector_seed = maxi(1, absi(hash("voidra_sector_%d" % _sector_index)))
	_sector_rng.seed = _sector_seed

func _srandf() -> float:
	_ensure_sector_rng()
	return _sector_rng.randf()

func _srandf_range(a: float, b: float) -> float:
	_ensure_sector_rng()
	return _sector_rng.randf_range(a, b)

func _srandi_range(a: int, b: int) -> int:
	_ensure_sector_rng()
	return _sector_rng.randi_range(a, b)

func _update_sector() -> void:
	var idx := int(floor(_travel_distance / maxf(spawn_sector_size, 1.0)))
	if idx == _sector_index:
		return
	_sector_index = idx
	_reseed_sector()
	VoidraLog.debug("SPAWN", "sector_changed", {
		"sector": _sector_index, "seed": _sector_seed,
		"travel_distance": snappedf(_travel_distance, 0.1)
	})

# --- Modelos pré-gerados -----------------------------------------------------
## Pré-gera N corpos por faixa (6 × N). Só escala/densidade variam no spawn;
## quantidade/tamanho/forma das partes vem do template e nunca é sorteada.
func _build_spawn_templates() -> void:
	_spawn_templates.clear()
	_spawn_template_visuals.clear()
	_templates_per_type = maxi(1, spawn_template_count)
	for tier in SPAWN_TIERS:
		for v in range(_templates_per_type):
			var tpl := BodyProperties.new()
			var rng := RandomNumberGenerator.new()
			var seed: int = maxi(1, absi(hash("voidra_tpl_%s_v%d" % [tier["name"], v])))
			rng.seed = seed
			tpl.scale = rng.randf_range(float(tier["scale_min"]), float(tier["scale_max"]))
			tpl.density = rng.randf_range(obstacle_density_min, obstacle_density_max)
			var top: bool = str(tier["name"]) == "monstro"
			tpl.restitution = 0.98 if top else rng.randf_range(0.40, 0.70)
			tpl.rigidity = 0.98 if top else rng.randf_range(0.35, 0.85)
			tpl.fragility = 1.0e9 if top else rng.randf_range(8000.0, 30000.0)
			tpl.radius = 0.6
			tpl.parts = int(tier.get("parts_max", 2))
			tpl.part_sizes.clear()
			tpl.part_shapes.clear()
			# Peças em torno de um tamanho médio, variando ±spread (determinístico
			# por template): evita aglomerado com módulos todos idênticos.
			var size_mean := clampf(obstacle_part_size_mean,
				obstacle_part_size_min, obstacle_part_size_max)
			var size_spread := clampf(obstacle_part_size_spread, 0.0, 1.0)
			for _p in range(tpl.parts):
				tpl.part_sizes.append(clampf(
					size_mean * rng.randf_range(1.0 - size_spread, 1.0 + size_spread),
					obstacle_part_size_min, obstacle_part_size_max))
				tpl.part_shapes.append(AsteroidModel.random_model(rng))
			# Volume real = Σ tamanho³; raio e densidade absorvem os módulos
			# menores para o raio de colisão e a massa do tier não mudarem.
			tpl.calibrate_part_volume()
			_spawn_templates.append(tpl)
	_reset_tier_spawn_timers()
	VoidraLog.info("SPAWN", "templates_built", {
		"total": _spawn_templates.size(), "tiers": SPAWN_TIERS.size(),
		"templates_per_type": _templates_per_type
	})

# --- Visual do aglomerado ----------------------------------------------------
## O GDD descreve cada obstáculo como núcleo + 2–16 módulos (0,30–0,80 u), e o
## volume do corpo é Σ tamanho³. Aqui as peças são assadas numa única malha por
## template (1 draw call por corpo): núcleo na origem, módulos encaixados nas 6
## faces e o conjunto escalado para que a meia-extensão radial da malha (maior
## eixo) seja o raio de colisão do tier na escala 1. Assim o que se vê é o que
## se acerta.
const VISUAL_LAYOUT_LAYER := 0.38  # afastamento das camadas extras de módulos
const VISUAL_MODULE_OVERLAP := 0.28  # fração encaixada na face do núcleo
const VISUAL_MODULE_JITTER := 0.45  # deslocamento lateral por módulo (× tamanho)

func _part_base_size() -> Vector3:
	# Peça em volume 1: o tamanho final vem de part_size() na transformação.
	return Vector3.ONE

## Malhas das 6 peças em volume 1 (o cache de AsteroidModel é reaproveitado).
func _unit_meshes() -> Array[Mesh]:
	var meshes: Array[Mesh] = []
	for shape in range(AsteroidModel.MODEL_COUNT):
		var m := AsteroidModel.build(shape, _part_base_size())
		if m == null:
			return []
		meshes.append(m)
	return meshes

## Metade da caixa envolvente da peça — usada para encostar os módulos nas faces.
func _mesh_half_extent(mesh: Mesh) -> Vector3:
	if not mesh:
		return Vector3.ONE * 0.5
	return mesh.get_aabb().size * 0.5

## Os GLB não são centrados na origem: descontar o centro faz cada peça girar em
## torno de si mesma e a meia-extensão calculada bater com a malha final.
func _mesh_center(mesh: Mesh) -> Vector3:
	if not mesh:
		return Vector3.ZERO
	return mesh.get_aabb().get_center()

## Funde as `keep` primeiras peças (núcleo + módulos) numa malha só.
func _fuse_mesh(pieces: Array[Dictionary], keep: int) -> Mesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in range(clampi(keep, 0, pieces.size())):
		var piece: Dictionary = pieces[i]
		st.append_from(piece["mesh"] as Mesh, 0, piece["xform"] as Transform3D)
	return st.commit()

## Constrói as variantes de dano de um template: núcleo + módulos encaixados nas
## faces, fundidos numa malha e escalados para a meia-extensão radial da malha
## ser o raio de colisão do tier. Determinístico por template.
func _build_template_visual(tpl: BodyProperties, seed: int) -> Dictionary:
	var rng := RandomNumberGenerator.new()
	rng.seed = maxi(seed, 1)
	var parts: int = maxi(tpl.parts, 1)
	var unit_meshes: Array[Mesh] = _unit_meshes()
	if unit_meshes.is_empty():
		return {}
	var faces := [Vector3.RIGHT, Vector3.LEFT, Vector3.UP,
			Vector3.DOWN, Vector3.FORWARD, Vector3.BACK]
	# Núcleo na origem; módulos encaixados nas 6 faces (camadas extras a partir
	# do sétimo) com jitter determinístico para não formar uma cruz simétrica.
	var core_mesh: Mesh = unit_meshes[tpl.part_shape(0)]
	var core_size: float = tpl.part_size(0)
	var core_half: Vector3 = _mesh_half_extent(core_mesh) * core_size
	var lo := -core_half
	var hi := core_half
	var pieces: Array[Dictionary] = [{
		"mesh": core_mesh,
		"xform": Transform3D(Basis().scaled(Vector3.ONE * core_size),
			-_mesh_center(core_mesh) * core_size),
	}]
	for i in range(1, parts):
		var size: float = tpl.part_size(i)
		var mesh: Mesh = unit_meshes[tpl.part_shape(i)]
		var half: Vector3 = _mesh_half_extent(mesh) * size
		var face_index: int = (i - 1) % faces.size()
		var axis: int = face_index / 2
		var overlap := VISUAL_MODULE_OVERLAP * minf(core_half[axis], half[axis])
		var layer: int = (i - 1) / faces.size()
		var offset := core_half[axis] + half[axis] - overlap \
			+ float(layer) * half[axis] * VISUAL_LAYOUT_LAYER
		var pos: Vector3 = faces[face_index] * offset + Vector3(
			rng.randf_range(-1.0, 1.0), rng.randf_range(-1.0, 1.0),
			rng.randf_range(-1.0, 1.0)) * half * VISUAL_MODULE_JITTER \
			- _mesh_center(mesh) * size
		lo = Vector3(minf(lo.x, pos.x - half.x), minf(lo.y, pos.y - half.y),
			minf(lo.z, pos.z - half.z))
		hi = Vector3(maxf(hi.x, pos.x + half.x), maxf(hi.y, pos.y + half.y),
			maxf(hi.z, pos.z + half.z))
		pieces.append({
			"mesh": mesh,
			"xform": Transform3D(Basis().scaled(Vector3.ONE * size), pos),
		})
	# Meia-extensão radial (maior eixo) == raio de colisão do tier na escala 1, e
	# o aglomerado fica centrado na posição do corpo (o mesmo centro da colisão).
	var target := maxf(tpl.radius, 0.01) * pow(tpl.part_volume_sum(), 1.0 / 3.0)
	var span := hi - lo
	var k := target / maxf(maxf(span.x, maxf(span.y, span.z)) * 0.5, 0.001)
	var center := (lo + hi) * 0.5 * k
	for i in range(pieces.size()):
		var piece: Dictionary = pieces[i]
		var xform: Transform3D = piece["xform"]
		piece["xform"] = Transform3D(
			xform.basis.scaled(Vector3.ONE * k), xform.origin * k - center)
	# 4 estágios de dano (menos módulos); estágio repetido reusa a malha anterior.
	var damage_meshes: Array[Mesh] = []
	var last_keep := -1
	var last_mesh: Mesh = null
	for frac in [1.0, 0.72, 0.5, 0.28]:
		var keep := maxi(1, int(ceil(float(parts) * frac)))
		if keep != last_keep:
			last_mesh = _fuse_mesh(pieces, keep)
			last_keep = keep
		damage_meshes.append(last_mesh)
	return {
		"damage_meshes": damage_meshes,
		"half_extent": target,
		"parts": parts,
	}

## Cache por template: a malha é montada no primeiro spawn daquele template.
func _template_visual_for(template_index: int) -> Dictionary:
	if template_index < 0 or template_index >= _spawn_templates.size():
		return {}
	if _spawn_template_visuals.size() != _spawn_templates.size():
		_spawn_template_visuals.resize(_spawn_templates.size())
	var cached: Dictionary = _spawn_template_visuals[template_index]
	if not cached.is_empty():
		return cached
	var tpl: BodyProperties = _spawn_templates[template_index]
	var seed: int = absi(hash("voidra_vis_%d" % template_index))
	var visual := _build_template_visual(tpl, seed)
	if visual.is_empty():
		return {}
	_spawn_template_visuals[template_index] = visual
	VoidraLog.debug("SPAWN", "template_visual_built", {
		"template": template_index, "parts": int(visual.get("parts", 0)),
		"half_extent": snappedf(float(visual.get("half_extent", 0.0)), 0.001)
	})
	return visual

func _reset_tier_spawn_timers() -> void:
	_tier_last_spawn_s.clear()
	for _i in range(SPAWN_TIERS.size()):
		_tier_last_spawn_s.append(-999999.0)

func _tier_spawn_ready(tier_index: int) -> bool:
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
	if tier_index < 0 or tier_index >= SPAWN_TIERS.size():
		return
	if _tier_last_spawn_s.size() != SPAWN_TIERS.size():
		_reset_tier_spawn_timers()
	_tier_last_spawn_s[tier_index] = float(Time.get_ticks_msec()) / 1000.0

func _apply_danger_scaling() -> void:
	var df := clampf(danger_level / 100.0, 0.0, 1.0)
	# Maior perigo: spawns mais frequentes e um pouco mais rápidos.
	_danger_freq_mult = lerpf(1.0, 0.55, df)
	_danger_speed_mult = lerpf(1.0, 1.35, df)

func danger_value() -> float:
	return danger_level

func lethal_proximity(world_pos: Vector3) -> float:
	if not lethal_perimeter_enabled:
		return 1.0
	var ship_pos := _ship.global_position if _ship else Vector3.ZERO
	var center := _lethal_center(ship_pos)
	var dist := world_pos.distance_to(center)
	var r := maxf(lethal_radius, 1.0)
	var edge := maxf(lethal_hysteresis + 30.0, 30.0)
	# 1 = letal, 0 = fake distante; gradiente perto da borda.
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
	if _spawn_templates.is_empty():
		_build_spawn_templates()
	if _spawn_templates.is_empty():
		return -1
	var min_tier := clampi(min_tier_index, 0, SPAWN_TIERS.size() - 1)
	var eligible: Array[int] = []
	var eligible_weight := 0.0
	for i in range(min_tier, SPAWN_TIERS.size()):
		if _tier_spawn_ready(i):
			eligible.append(i)
			eligible_weight += _danger_tier_weight(i, float(SPAWN_TIERS[i]["weight"]))
	if eligible.is_empty():
		for i in range(min_tier, SPAWN_TIERS.size()):
			eligible.append(i)
			eligible_weight += _danger_tier_weight(i, float(SPAWN_TIERS[i]["weight"]))
	var tier_index := min_tier
	var roll := _srandf() * maxf(eligible_weight, 0.001)
	var cumulative := 0.0
	for i in eligible:
		cumulative += _danger_tier_weight(i, float(SPAWN_TIERS[i]["weight"]))
		if roll < cumulative:
			tier_index = i
			break
	var offset: int = tier_index * _templates_per_type
	var idx := offset + _srandi_range(0, _templates_per_type - 1)
	return clampi(idx, 0, _spawn_templates.size() - 1)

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
	return ship_pos + Vector3(0.0, 0.0, maxf(lethal_radius - lethal_rear_margin, 0.0))

func _is_obstacle_in_lethal_volume(obs_pos: Vector3, ship_pos: Vector3) -> bool:
	if not lethal_perimeter_enabled:
		var bounds := lane_bounds()
		return absf(obs_pos.x) <= bounds.x and absf(obs_pos.y) <= bounds.y
	var center := _lethal_center(ship_pos)
	return obs_pos.distance_to(center) <= maxf(lethal_radius, 1.0)

func _is_lethal_position(world_pos: Vector3) -> bool:
	var ship_pos := _ship.global_position if _ship else Vector3.ZERO
	return _is_obstacle_in_lethal_volume(world_pos, ship_pos)

func _desired_obstacle_lethal(obs: Node3D, ship_pos: Vector3) -> bool:
	if not _is_valid_obstacle(obs):
		return false
	if "kind" in obs and str(obs.get("kind")) == "meteor":
		return bool(obs.get("lethal"))
	if not lethal_perimeter_enabled:
		return _is_obstacle_in_lethal_volume(obs.global_position, ship_pos)
	var center := _lethal_center(ship_pos)
	var dist := obs.global_position.distance_to(center)
	var r := maxf(lethal_radius, 1.0)
	var currently_lethal := bool(obs.get("lethal"))
	if currently_lethal:
		return dist <= r + maxf(lethal_hysteresis, 0.0)
	return dist <= r

func _set_obstacle_lethal(obs: Node3D, lethal: bool) -> bool:
	if not _is_valid_obstacle(obs):
		return false
	if "kind" in obs and str(obs.get("kind")) == "meteor":
		return false
	var current := bool(obs.get("lethal"))
	if current == lethal:
		return false
	if obs.has_method("set_lethal_state"):
		obs.call("set_lethal_state", lethal, _mat_lethal, _mat_decor)
	else:
		obs.set("lethal", lethal)
		if obs is MeshInstance3D:
			var mi := obs as MeshInstance3D
			mi.material_override = _mat_lethal if lethal else _mat_decor
	return true

func _refresh_obstacle_lethality(ship_pos: Vector3) -> Dictionary:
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
	var horizon := spawn_horizon()
	var near_band := clampf(spawn_z_band, 0.0, 200.0)
	var nearest := maxf(obstacle_spawn_near, 40.0)
	var near_end := clampf(nearest + near_band, nearest, horizon)
	if force_near or _srandf() < clampf(obstacle_near_fraction, 0.0, 1.0):
		return _srandf_range(nearest, near_end)
	return _srandf_range(nearest, maxf(horizon, nearest + 1.0))

func _near_band_end() -> float:
	return maxf(obstacle_spawn_near, 40.0) + clampf(spawn_z_band, 0.0, 200.0)

## Corpos perto da nave precisam ter tamanho legível na tela; no horizonte
## distante a roleta original (34/29/20/12/4/1%) permanece intacta.
func _visible_template_index(z_offset: float) -> int:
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
	# Remove old obstacles safely; filter is_queued_for_deletion() before respawn.
	_clear_obstacles()
	# Spread new obstacles across the whole viewport at the far threshold.
	var spawned := 0
	while spawned < obstacle_count:
		var z_offset := _spawn_z_offset()
		# Cursor de spawn: tempo mínimo de reação entre grupos no near band.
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
## Eles se alcançam sem precisar da nave e disparam a mesma cadeia de regras
## (impulso/torque/desmembramento/fragmentação) do resolvedor de pares.
func _spawn_cluster(z_offset: float, template_index: int = -1) -> int:
	var center := _random_spawn_position(z_offset)
	# Um template por grupo: sem isso cada satélite sortearia um tier e um
	# corpo enorme podia nascer dentro de um pequeno (split instantâneo).
	if template_index < 0:
		template_index = _pick_template_index()
	var tier_index: int = clampi(template_index / maxi(_templates_per_type, 1), 0, SPAWN_TIERS.size() - 1)
	var axis := Vector3(
		_srandf_range(-1.0, 1.0), _srandf_range(-1.0, 1.0), _srandf_range(-0.2, 0.2)
	).normalized()
	# Folga mínima = soma dos raios (+ margem para o jitter de escala de cada
	# instância): o grupo nasce separado e só converge depois.
	var body_ref: BodyProperties = _spawn_templates[template_index] \
		if template_index >= 0 and template_index < _spawn_templates.size() else null
	var body_radius: float = body_ref.collision_radius() if body_ref else 1.0
	# Tiers grandes (grande+) não convergem: corpos pesados interpenetrando no
	# horizonte geravam splits antes de o jogador ver. Mantém agrupamento visual,
	# sem velocidade relativa de fechamento.
	var closing: float = cluster_closing_speed
	if tier_index >= 3:
		closing = 0.0
	elif tier_index == 2:
		closing *= 0.35
	var spacing := maxf(cluster_gap, body_radius * 2.6)
	# Corpos do mesmo lado ocupam múltiplos exatos dessa folga; o deslocamento
	# sorteado é do grupo inteiro, então deixa o conjunto irregular sem encurtar
	# a distância entre vizinhos (era o que causava split logo após o spawn).
	var origin_jitter := _srandf_range(0.0, spacing * 0.4)
	# Âncora deriva devagar no sentido do eixo; os satélites vêm ao encontro dela.
	_create_obstacle(center, axis * closing * 0.35, template_index)
	var count := _srandi_range(cluster_size_min, cluster_size_max)
	var per_side := [0, 0]
	for i in range(count):
		var side_index: int = i % 2
		var side := 1.0 if side_index == 0 else -1.0
		var slot: int = int(per_side[side_index]) + 1
		per_side[side_index] = slot
		var gap := spacing * float(slot) + origin_jitter
		_create_obstacle(
			center + axis * side * gap, -axis * side * closing,
			template_index
		)
	VoidraLog.debug("SPAWN", "cluster_spawned", {
		"center": center, "axis": axis, "bodies": count + 1,
		"tier_index": tier_index, "closing_speed": closing, "progress": progress
	})
	return count + 1

func _update_collision_recovery(delta: float) -> void:
	if _had_collision_this_frame:
		_collision_recovery_timer = 0.0
		return
	_collision_recovery_timer += delta
	while _collision_recovery_timer >= collision_recovery_interval:
		_collision_recovery_timer -= collision_recovery_interval
		if _collision_meter > 0.0:
			var before := _collision_meter
			_collision_meter = max(0.0, _collision_meter - collision_recovery_amount)
			VoidraLog.debug("COLLISION", "meter_recovered", {
				"from": before, "to": _collision_meter,
				"amount": collision_recovery_amount, "interval_s": collision_recovery_interval
			})

func _random_spawn_position(z_offset: float) -> Vector3:
	# Pick a random screen point and intersect its camera ray with the target Z plane.
	# This fills the whole background instead of a small lane box.
	var ship_z := _ship.global_position.z if _ship else 0.0
	var target_z := ship_z + z_offset  # nave fixa no limiar próximo; spawn no limiar distante
	VoidraLog.trace("SPAWN", "spawn_target_plane", {"z_offset": z_offset, "target_z": target_z})
	var viewport := get_viewport()
	if _camera != null and is_instance_valid(_camera) and viewport:
		var size := viewport.get_visible_rect().size
		if size.x > 0.0 and size.y > 0.0:
			var m := clampf(spawn_screen_margin, 0.0, 0.45)
			var screen_pos := Vector2(
				_srandf_range(size.x * m, size.x * (1.0 - m)),
				_srandf_range(size.y * m, size.y * (1.0 - m))
			)
			var origin := _camera.project_ray_origin(screen_pos)
			var dir := _camera.project_ray_normal(screen_pos)
			if absf(dir.z) > 0.0001:
				var t := (target_z - origin.z) / dir.z
				if t > 0.0:
					var hit := origin + dir * t
					# Perímetro 3D: metade dos hits fora do volume é puxada para perto
					# da nave para manter densidade letal; o resto fica visual/fake.
					var outside := not _is_lethal_position(hit)
					var remapped := false
					if outside and _srandf() < 0.5:
						var ship_p := _ship.global_position if _ship else Vector3.ZERO
						var pull_r := maxf(lethal_radius * 0.45, 30.0)
						hit.x = ship_p.x + _srandf_range(-pull_r, pull_r)
						hit.y = ship_p.y + _srandf_range(-pull_r * 0.65, pull_r * 0.65)
						remapped = true
					var lane := toroidal_lane(hit)
					# Distribuição livre na área visível (sem snap 3x3) para espalhar.
					VoidraLog.trace("SPAWN", "spawn_ray", {
						"screen": screen_pos, "origin": origin, "dir": dir,
						"t": snappedf(t, 0.01), "hit": hit,
						"grid_lane": [lane.x, lane.y],
						"lethal": _is_lethal_position(hit),
						"remapped": remapped
					})
					return hit
	# Fallback when there is no usable camera/viewport.
	VoidraLog.warn("SPAWN", "spawn_ray_fallback", {"target_z": target_z})
	var bounds := lane_bounds()
	return Vector3(
		_srandf_range(-bounds.x, bounds.x),
		_srandf_range(-bounds.y, bounds.y),
		target_z
	)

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
	var obs: Node3D = null
	if not _obstacle_pool.is_empty():
		obs = _obstacle_pool.pop_front()
		if obs.has_method("reset_for_pool"):
			obs.call("reset_for_pool")
	# Tier: usa forced_template_index se válido, senão sorteia pela roleta.
	var template_index: int = forced_template_index if forced_template_index >= 0 \
		else _pick_template_index()
	template_index = clampi(template_index, 0, _spawn_templates.size() - 1)
	var tier_index: int = clampi(template_index / maxi(_templates_per_type, 1), 0, SPAWN_TIERS.size() - 1)
	var tier: Dictionary = SPAWN_TIERS[tier_index]
	# Filhos de split não são spawns do spawner: não devem consumir/atrasar
	# a janela avg_interval_s do tier de destino.
	if not is_split:
		_mark_tier_spawned(tier_index)
	var body: BodyProperties = _spawn_templates[template_index].duplicate(true) as BodyProperties
	var s_min := float(tier["scale_min"])
	var s_max := float(tier["scale_max"])
	body.scale = clampf(body.scale * _srandf_range(0.94, 1.06), s_min, s_max)
	# Densidade do template já vem calibrada pelo volume real das partes (pode
	# passar da faixa do material, 7–14); prender à faixa antiga mudaria a massa.
	body.density = maxf(body.density * _srandf_range(0.94, 1.06), 0.01)
	body.parts = int(tier.get("parts_max", 2))

	if obs == null:
		obs = MeshInstance3D.new()
		obs.set_script(OBSTACLE_SCRIPT)
	# Visual do aglomerado (núcleo + módulos fundidos) com 4 estados de dano.
	var damage_meshes: Array[Mesh] = []
	var visual := _template_visual_for(template_index)
	for m in visual.get("damage_meshes", []):
		damage_meshes.append(m)
	if damage_meshes.is_empty():
		# Fallback: malha procedural única (assets de asteroide indisponíveis).
		var mesh_seed: int = absi(hash("voidra_obs_%d_%d" % [template_index, _sector_seed]))
		var base_size := Vector3(1.2, 0.9, 1.1) * 0.6
		for d in range(4):
			var m := ProceduralAsteroid.build(base_size, mesh_seed, d)
			if m:
				damage_meshes.append(m)
		if damage_meshes.is_empty():
			damage_meshes.append(ProceduralAsteroid.build(Vector3(0.6, 0.6, 0.6), 1, 0))
	obs.mesh = damage_meshes[0] if damage_meshes.size() > 0 else null
	obs.set("damage_meshes", damage_meshes)
	obs.set("damage_level", 0)
	obs.scale = Vector3(body.scale, body.scale, body.scale)
	obs.body = body
	obs.mass = body.mass()
	obs.radius = body.collision_radius()
	if obs.has_method("rebuild_tumble"):
		obs.call("rebuild_tumble")
	if forced_velocity is Vector3:
		obs.velocity = forced_velocity
	else:
		obs.velocity = _random_debris_velocity(obstacle_drift_speed * _srandf_range(0.2, 1.0))
	obs.position = pos
	obs.add_to_group("obstacle")
	obs.lethal = _is_lethal_position(pos)
	obs.grid_lane = toroidal_lane(pos)
	obs.set("sector", _sector_index)
	obs.set("hibernated", false)
	obs.set("lod_distance", lod_distance)
	obs.set("lod_level", 1)
	var mat: StandardMaterial3D = _mat_lethal if obs.lethal else _mat_decor
	obs.material_override = mat
	# Split nasce já no tamanho final: emerge de 3,5 s faria o fragmento
	# parecer invisível justo no momento em que deveria ser legível.
	if not is_split and obs.has_method("begin_emerge"):
		obs.call("begin_emerge", mat, spawn_emerge_seconds)
	obs.set("template_index", template_index)
	obs.set("tier", str(tier["name"]))
	obs.set("tier_index", tier_index)
	obs.set("monster", tier["name"] == "monstro")
	var tier_name: String = str(tier["name"])
	if not is_split:
		_spawn_tier_counts[tier_name] = int(_spawn_tier_counts.get(tier_name, 0)) + 1
	obs.radius = body.collision_radius()
	var main_node := get_node_or_null("/root/Main")
	if main_node:
		if obs.get_parent() != main_node:
			if obs.get_parent():
				obs.get_parent().remove_child(obs)
			main_node.add_child(obs)
	elif obs.get_parent() != self:
		if obs.get_parent():
			obs.get_parent().remove_child(obs)
		add_child(obs)
	VoidraLog.debug("SPAWN", "obstacle_created", {
		"id": obs.get_instance_id(), "position": pos, "radius": obs.radius,
		"progress": progress, "sector": _sector_index, "seed": _sector_seed,
		"lethal": obs.lethal, "grid_lane": [obs.grid_lane.x, obs.grid_lane.y],
		"body": body.to_dict(), "tier": str(tier["name"])
	})
	return obs

func _despawn_old_obstacles(_delta: float, obstacles: Array = []) -> void:
	# Frustum exit remove obstáculos que já passaram ou saíram claramente.
	# Obstáculos à frente dentro do horizonte de contagem ganham margem para
	# não sumirem no limite lateral/frontal (radar/frustum).
	var to_remove: Array = []
	var ship_z := _ship.global_position.z if _ship else 0.0
	var keep_ahead_z := ship_z + _spawn_count_horizon() + 30.0
	for obs in obstacles:
		# Meteoros têm ciclo de vida próprio no SpawnerMeteoros.
		if "kind" in obs and str(obs.get("kind")) == "meteor":
			continue
		if not _is_valid_obstacle(obs):
			to_remove.append(obs)
			continue
		if _is_in_view(obs):
			continue
		var oz: float = obs.global_position.z
		# À frente e dentro do horizonte: mantém (evita pop no limite do radar/frustum).
		if oz >= ship_z and oz <= keep_ahead_z:
			continue
		to_remove.append(obs)
	for obs in to_remove:
		if _is_valid_obstacle(obs):
			VoidraLog.debug("SPAWN", "obstacle_culled", {
				"id": obs.get_instance_id(), "position": obs.global_position,
				"reason": "frustum_exit", "progress": progress
			})
			_collision_cooldowns.erase(obs.get_instance_id())
			# Pool: desativa e reutiliza em vez de destruir.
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
	# Contagem usa um horizonte FIXO (máximo, não dinâmico): assim a região
	# "ahead" não encolhe quando o jogador freia, evitando surgimento em massa
	# de spawns. O spawn de novos continua usando spawn_horizon() (dinâmico).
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
	# Spawn gradual: no máximo MAX_SPAWN_PER_FRAME por chamada, para nunca
	# haver "parede" de spawns mesmo em edge cases. A cota visível tem
	# prioridade: sem ela o campo parece vazio depois de alguns segundos.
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
	if not _alive or _weapon_cooldown_timer > 0.0:
		return
	_weapon_cooldown_timer = weapon_cooldown
	_shots_fired += 1
	var origin := _ship.global_position if _ship else Vector3.ZERO
	var dir := Vector3(0.0, 0.0, 1.0)
	if _camera != null and is_instance_valid(_camera):
		var vp := get_viewport()
		if vp:
			var center := vp.get_visible_rect().size * 0.5
			origin = _camera.project_ray_origin(center)
			dir = _camera.project_ray_normal(center)
	dir = dir.normalized()
	var target: Node3D = null
	var best_t := weapon_range
	var best_score := INF
	var cone_tan: float = tan(deg_to_rad(clampf(weapon_aim_angle_deg, 0.0, 30.0)))
	for obs in get_tree().get_nodes_in_group("obstacle"):
		if not _is_valid_obstacle(obs):
			continue
		var to_center: Vector3 = obs.global_position - origin
		var t := to_center.dot(dir)
		if t < 0.0 or t > weapon_range:
			continue
		var r := _obstacle_radius(obs)
		var lateral: float = sqrt(maxf(to_center.length_squared() - t * t, 0.0))
		if lateral > r + t * cone_tan:
			continue
		# Acerto direto tem prioridade; depois, o mais próximo do centro da mira.
		var score: float = lateral / maxf(t, 1.0)
		if lateral <= r:
			score -= 10.0
		if score < best_score or (is_equal_approx(score, best_score) and t < best_t):
			best_score = score
			best_t = t
			target = obs
	_last_shot = {
		"shot": _shots_fired, "hit": target != null,
		"distance": snappedf(best_t, 0.01) if target else -1.0,
		"damage": weapon_modules_per_shot if target else 0,
		"charged": charged
	}
	if target == null:
		VoidraLog.debug("WEAPON", "weapon_miss", _last_shot)
		return
	# Meteoro: tiro comum lasca; núcleo/carga explode em cone. O asteroide
	# continua com detach_module() exatamente como antes.
	if "kind" in target and str(target.get("kind")) == "meteor" and _meteor_spawner \
			and _meteor_spawner.has_method("apply_weapon_hit"):
		var mh: Dictionary = _meteor_spawner.call("apply_weapon_hit", target, charged)
		_last_shot["damage"] = 1
		_last_shot["mode"] = str(mh.get("mode", ""))
		_last_shot["armor_left"] = int(mh.get("armor_left", 0))
		_last_shot["kind"] = "meteor"
		_last_shot["charged"] = charged
		VoidraLog.info("WEAPON", "weapon_hit", _last_shot)
		return
	var destroyed := false
	if target.has_method("apply_damage"):
		destroyed = bool(target.call("apply_damage", charged))
	var base_vel: Vector3 = target.get("velocity") if "velocity" in target else Vector3.ZERO
	var dpos: Vector3 = target.global_position
	var dbody := BodyProperties.new()
	if target.get("body"):
		var tb = target.get("body")
		dbody.scale = tb.scale * 0.4
		dbody.density = tb.density
		dbody.restitution = tb.restitution
		dbody.rigidity = tb.rigidity
		dbody.fragility = tb.fragility
		dbody.radius = tb.radius
	dbody.parts = 1
	var dvel: Vector3 = base_vel + Vector3(
		randf_range(-3.0, 3.0), randf_range(-3.0, 3.0), randf_range(-3.0, 3.0))
	_spawn_debris(dbody, dpos, dvel, Vector3(
		randf_range(-4.0, 4.0), randf_range(-4.0, 4.0), randf_range(-4.0, 4.0)))
	_spawn_impact_flash(dpos, -dir, Color(0.55, 0.85, 1.0), 14)
	if destroyed and target.has_method("begin_shrink_and_despawn"):
		target.call("begin_shrink_and_despawn")
	_last_shot["removed"] = 1 if destroyed else 0
	_last_shot["finished"] = destroyed
	_last_shot["obstacle_id"] = target.get_instance_id()
	_last_shot["tier"] = str(target.get("tier"))
	_last_shot["monster"] = bool(target.get("monster"))
	VoidraLog.info("WEAPON", "weapon_hit", _last_shot)

## Carga/míssil: derruba o meteoro num tiro; no asteroide não muda nada.
func fire_charged_weapon() -> void:
	fire_weapon(true)


func weapon_state() -> Dictionary:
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
			"debris_pool": _debris_pool.size(),
			"impact_flash_active": flash_count,
			"impact_flash_pool": _impact_flash_pool.size(),
			"obstacle_pool": _obstacle_pool.size(),
			"speed": snappedf(_flight_speed, 0.01),
			"alive": _alive
		})

	# Aceleração (Shift) e frenagem (Ctrl) manuais; soltar volta ao cruzeiro.
	# A velocidade segue uma curva exponencial única (sem lag duplo): o tempo
	# configurado é o necessário para cobrir ~95% da mudança (1-exp(-3)).
	_desired_power = cruise_power
	_desired_speed_ratio = 1.0
	if _stun_timer > 0.0:
		_desired_power = collision_power  # stun ignora o acelerador
	else:
		_boosting = Input.is_action_pressed("boost")
		_braking = Input.is_action_pressed("brake")
		if _braking:
			_desired_power = brake_power  # prioridade do freio sobre o boost
		elif _boosting:
			_desired_power = 1.0
			_desired_speed_ratio = boost_speed_ratio
			# Desarma a deriva quando boost é pressionado.
			var hull := _ship.get_node_or_null("Hull") if _ship else null
			if hull and hull.has_method("disarm_drift"):
				hull.call("disarm_drift")

	# Turbo (RT do controle): a cada 0,5s multiplica a velocidade (1x, 2x, 3x...).
	# Duração mínima turbo_min_duration; ao terminar, cooldown de turbo_cooldown (5s).
	# Atualiza cooldown.
	if _turbo_on_cooldown:
		_turbo_cooldown_timer -= delta
		if _turbo_cooldown_timer <= 0.0:
			_turbo_on_cooldown = false
			_turbo_cooldown_timer = 0.0
			VoidraLog.info("TURBO", "turbo_cooldown_ended", {})

	var turbo_input := Input.get_action_strength("turbo")
	# Incrementa timer ANTES da verificação de encerramento.
	if _turbo_active:
		_turbo_duration_timer += delta

	# Encerra automaticamente ao atingir a duração mínima (mesmo se RT ainda pressionado).
	if _turbo_active and _turbo_duration_timer >= turbo_min_duration:
		var dur := _turbo_duration_timer
		# Pico real = ratio atual da velocidade, para o decaimento começar suave.
		_turbo_peak_multiplier = maxf(_flight_speed / maxf(speed, 0.001), 1.0)
		_turbo_active = false
		_turbo_duration_timer = 0.0
		_turbo_decay_active = true
		_turbo_decay_timer = 0.0
		VoidraLog.info("TURBO", "turbo_ended", {"duration": snappedf(dur, 0.01), "decay": turbo_decay_duration, "peak_ratio": snappedf(_turbo_peak_multiplier, 0.01)})

	# Atualiza decaimento gradual (3s) até a aceleração normal.
	if _turbo_decay_active:
		_turbo_decay_timer += delta
		var progress := clampf(_turbo_decay_timer / maxf(turbo_decay_duration, 0.001), 0.0, 1.0)
		var decay_mult := lerpf(_turbo_peak_multiplier, 1.0, progress)
		_desired_speed_ratio = maxf(_desired_speed_ratio, decay_mult)
		_desired_power = 1.0
		if progress >= 1.0:
			_turbo_decay_active = false
			_turbo_decay_timer = 0.0
			_turbo_peak_multiplier = 1.0
			_turbo_on_cooldown = true
			_turbo_cooldown_timer = turbo_cooldown
			VoidraLog.info("TURBO", "turbo_decay_ended", {"cooldown": turbo_cooldown})

	if _stun_timer <= 0.0 and turbo_input > 0.5 and _boosting and not _turbo_on_cooldown and not _turbo_active and not _turbo_decay_active:
		_turbo_active = true
		_turbo_duration_timer = 0.0
		VoidraLog.info("TURBO", "turbo_started", {"input": snappedf(turbo_input, 0.01)})

	if _turbo_active:
		_desired_power = 1.0
		_desired_speed_ratio = maxf(_desired_speed_ratio, turbo_max_multiplier)
	# Lerp suave de speed_ratio e target_power (toda variação de velocidade é suave).
	# Deriva/tumble é apenas visual e de autoridade de controle (no Hull).
	# ANTES forçava `_target_power = 0` e `target_speed = 0`, então a nave
	# parava no cruzeiro e o fluxo de asteroides congelava. Cruzeiro mantido.
	_speed_ratio = lerpf(_speed_ratio, _desired_speed_ratio, 1.0 - exp(-speed_ratio_response * delta))
	_target_power = lerpf(_target_power, _desired_power, 1.0 - exp(-power_response * delta))
	if _flight:
		_flight.set_power(_target_power)

	var min_ratio: float = _flight.min_speed_ratio if _flight else 0.35
	var target_speed: float = speed * (min_ratio + (_speed_ratio - min_ratio) * _target_power) * _danger_speed_mult
	# Inércia ao soltar: sem freio ativo, quanto maior a velocidade atual,
	# mais longa a desaceleração. O freio manual (Ctrl) continua rápido/fixo.
	_coasting = not _boosting and not _braking and _stun_timer <= 0.0 and _flight_speed > speed
	var lag_time: float = accel_time if target_speed >= _flight_speed else brake_time
	if _turbo_active:
		lag_time = maxf(lag_time, 1.8)  # suaviza a aceleração do turbo
	if _turbo_decay_active:
		lag_time = maxf(lag_time, 3.0)  # desaceleração mais suave
	if _coasting:
		var excess_ratio := (_flight_speed - speed) / maxf(speed, 0.001)
		# Quanto maior a velocidade, mais longa a desaceleração (curva quadrática).
		lag_time = brake_time + excess_ratio * coast_time_per_ratio * (1.0 + excess_ratio * 0.15)
		lag_time = minf(lag_time, 8.0)  # cap de 8 s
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
	for obs in get_tree().get_nodes_in_group("obstacle"):
		if not _is_valid_obstacle(obs):
			continue
		# Meteoros não sofrem o fluxo da nave: já têm velocidade balística própria.
		if "kind" in obs and str(obs.get("kind")) == "meteor":
			continue
		obs.global_position.z -= flow_step
		# O surgimento roda mesmo com `process` suspenso no horizonte.
		if obs.has_method("update_emerge"):
			obs.call("update_emerge", delta)
		# Hibernação por vizinhança: pausa tumble/deriva, mas o fluxo em Z
		# continua (senão o corpo nunca chegaria à região ativa).
		var dz := absf(obs.global_position.z - flow_ship_z)
		var dormant := dz > hibernation_distance
		if bool(obs.get("hibernated")) != dormant:
			obs.set("hibernated", dormant)
			obs.set_process(not dormant)
			if VoidraLog.is_enabled(VoidraLog.LEVEL_TRACE, "SPAWN"):
				VoidraLog.trace("SPAWN", "hibernation_toggled", {
					"id": obs.get_instance_id(), "distance": snappedf(dz, 0.01),
					"hibernated": dormant, "sector": _sector_index
				})
		# LOD visual: só o núcleo é desenhado quando distante. Massa/colisão
		# continuam completas para a física não mudar.
		if obs.has_method("update_lod"):
			obs.call("update_lod", dz)

	_score = int(_total_progress) * _multiplier
	Globals.score = _score

	if _score != _last_emitted_score:
		_last_emitted_score = _score
		Globals.score_changed.emit(_score)

	# Checkpoint system (score multiplier only; no timer)
	if _total_progress >= _next_checkpoint:
		_multiplier = min(_multiplier + 1, 5)
		_next_checkpoint += checkpoint_interval
		VoidraLog.info("CHECKPOINT", "checkpoint_reached", {
			"multiplier": _multiplier, "total_progress": snappedf(_total_progress, 0.1),
			"next": _next_checkpoint, "score": _score
		})
		Globals.checkpoint_reached.emit()

	# Collision detection com varredura de segmento (swept sphere).
	# A nave está parada no mundo e o obstáculo vem até ela: no referencial da
	# nave a varredura começa um passo de fluxo atrás e termina na nave, o que
	# equivale ao antigo avanço em Z e evita tunelamento a 120 u/s (~2 u/frame).
	var ship_pos := _ship.global_position if _ship else Vector3.ZERO
	_lethal_refresh_timer += delta
	if lethal_perimeter_enabled and _lethal_refresh_timer >= LETHAL_REFRESH_INTERVAL:
		_lethal_refresh_timer = 0.0
		_refresh_obstacle_lethality(ship_pos)
	var prev_pos := _prev_ship_pos - Vector3(0.0, 0.0, flow_step)
	var sweep_end := ship_pos
	var obstacles := get_tree().get_nodes_in_group("obstacle")
	for obs in obstacles:
		if not _is_valid_obstacle(obs):
			continue
		if "lethal" in obs and not obs.lethal:
			continue  # detrito decorativo fora da grade navegável
		var obs_radius: float = obs.radius if "radius" in obs else 0.6
		var obs_pos: Vector3 = obs.global_position
		# Broad phase barato antes da varredura (evita ~1900 Dictionary/frame).
		var reach := collision_radius + obs_radius
		if absf(obs_pos.z - ship_pos.z) > reach + absf(ship_pos.z - prev_pos.z):
			continue
		if absf(obs_pos.x - ship_pos.x) > reach or absf(obs_pos.y - ship_pos.y) > reach:
			continue
		var sweep := _sweep_sphere(prev_pos, sweep_end, obs_pos, reach)
		if sweep.get("hit", false):
			_handle_collision(sweep["point"], obs_pos, obs, obs_radius)
			break  # processa uma colisão por frame
	if not _alive:
		return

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

	# Stun: player loses control temporarily after collision
	var lateral_input := 0.0
	var vertical_input := 0.0
	if _stun_timer > 0.0:
		_stun_timer -= delta
		_repeat_x = 0.0
		_repeat_y = 0.0
	else:
		# Um toque = uma faixa; segurar = atravessa a grade (12x12) sem exigir 11 toques.
		var step_x := 0
		var step_y := 0
		if Input.is_action_just_pressed("move_left"):
			step_x = -1
			_repeat_x = _lane_step_interval(0)
		elif Input.is_action_just_pressed("move_right"):
			step_x = 1
			_repeat_x = _lane_step_interval(0)
		elif Input.is_action_pressed("move_left") or Input.is_action_pressed("move_right"):
			_repeat_x -= delta
			if _repeat_x <= 0.0:
				step_x = -1 if Input.is_action_pressed("move_left") else 1
				_repeat_x = _lane_step_interval(0)
		else:
			_repeat_x = 0.0

		if Input.is_action_just_pressed("move_up"):
			step_y = 1
			_repeat_y = _lane_step_interval(1)
		elif Input.is_action_just_pressed("move_down"):
			step_y = -1
			_repeat_y = _lane_step_interval(1)
		elif Input.is_action_pressed("move_up") or Input.is_action_pressed("move_down"):
			_repeat_y -= delta
			if _repeat_y <= 0.0:
				step_y = 1 if Input.is_action_pressed("move_up") else -1
				_repeat_y = _lane_step_interval(1)
		else:
			_repeat_y = 0.0

		var lane_changed := false
		if step_x != 0:
			_lane_x = clampi(_lane_x + step_x, 0, grid_columns - 1)
			_log_lane_input("move_left" if step_x < 0 else "move_right")
			lane_changed = true
		if step_y != 0:
			_lane_y = clampi(_lane_y + step_y, 0, grid_rows - 1)
			_log_lane_input("move_up" if step_y > 0 else "move_down")
			lane_changed = true
		if lane_changed:
			_refresh_lethal_on_lane_margin()
		# Eixos contínuos do módulo Steering enquanto a tecla está pressionada.
		if Input.is_action_pressed("move_left"):
			lateral_input = -1.0
		elif Input.is_action_pressed("move_right"):
			lateral_input = 1.0
		if Input.is_action_pressed("move_up"):
			vertical_input = 1.0
		elif Input.is_action_pressed("move_down"):
			vertical_input = -1.0
	if _flight:
		_flight.set_steer(lateral_input, vertical_input)

	# Target offset with clamp for the expanded grid area
	var bounds := lane_bounds()
	var target := lane_offset(_lane_x, _lane_y)
	_target_offset.x = clampf(target.x, -bounds.x, bounds.x)
	_target_offset.y = clampf(target.y, -bounds.y, bounds.y)

	# Inércia: mola/amortecedor em vez de lerp rígido. Os eixos do módulo
	# Steering aumentam a resposta enquanto há input; sem input a mola
	# continua levando a nave até a faixa escolhida.
	# Manobra (X/Y) tem o mesmo teto da propulsão (Z): cruzeiro 12 u/s,
	# boost 120 u/s, freio ~4 u/s. Antes era fixo em 30 u/s e não acompanhava o boost.
	var maneuver_speed := maxf(_flight_speed, 0.0)
	if _stun_timer <= 0.0:
		var axes := _flight.steer_axes() if _flight else Vector2(1.0, 1.0)
		var gain_x := 0.5 + 0.5 * absf(axes.x)
		var gain_y := 0.5 + 0.5 * absf(axes.y)
		var spring := _flight.lane_spring if _flight else 90.0
		var damping_rate := _flight.lane_damping if _flight else 16.0
		var ax := (_target_offset.x - _current_offset.x) * spring * gain_x - _vel_x * damping_rate
		var ay := (_target_offset.y - _current_offset.y) * spring * gain_y - _vel_y * damping_rate
		_vel_x = clampf(_vel_x + ax * delta, -maneuver_speed, maneuver_speed)
		_vel_y = clampf(_vel_y + ay * delta, -maneuver_speed, maneuver_speed)
	_current_offset.x += _vel_x * delta
	_current_offset.y += _vel_y * delta

	# Apply offset to the ship (clamped to safe bounds)
	if _ship:
		_ship.position.x = clampf(_current_offset.x, -bounds.x, bounds.x)
		_ship.position.y = clampf(_current_offset.y, -bounds.y, bounds.y)
		_ship.position.z = 0.0
		# Posição final do frame: origem da varredura no próximo frame.
		_prev_ship_pos = _ship.global_position

	if VoidraLog.is_enabled(VoidraLog.LEVEL_TRACE, "VEHICLE"):
		VoidraLog.trace("VEHICLE", "vehicle_frame", {
			"progress": snappedf(progress, 0.01), "total": snappedf(_total_progress, 0.01),
			"score": _score, "lane": [_lane_x, _lane_y],
			"offset": _ship.position if _ship else Vector3.ZERO,
			"velocity": [_vel_x, _vel_y],
			"stun": snappedf(_stun_timer, 0.01), "meter": _collision_meter,
			"grid": [grid_columns, grid_rows], "flight_speed": snappedf(_flight_speed, 0.01),
			"maneuver_speed": snappedf(maneuver_speed, 0.01),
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
	## Colisão entre dois corpos: Conservação do Momento Linear + 3ª Lei de Newton.
	##
	## p_total_inicial = p_total_final
	## m1*v1 + m2*v2 = m1*v1' + m2*v2'
	##
	## 3ª Lei de Newton (Ação-Reação): F_12 = -F_21
	## Impulso J aplicado na nave = -J aplicado no obstáculo.
	##
	## Impulso normal elástico:
	##   J = -(1 + e) * v_rel·n / (1/m1 + 1/m2)
	## onde e = restitution, n = normal da colisão, v_rel = v1 - v2.

	# Normal da colisão (do obstáculo para a nave)
	var normal := (ship_pos - obs_pos)
	var total_radius := collision_radius + obs_radius
	if normal.length() < 0.001:
		normal = Vector3.LEFT  # fallback
	else:
		normal = normal.normalized()

	# Penetração → separar os corpos (evita colisão repetida no mesmo frame)
	var penetration := total_radius - ship_pos.distance_to(obs_pos)
	if penetration > 0.0:
		_current_offset += normal * penetration
		if _ship:
			_ship.position += normal * penetration
		obs.position -= normal * penetration * 0.5

	# Massas derivadas de escala³ × densidade (propriedades compartilhadas).
	var m1: float = ship_body.mass() if ship_body else ship_mass
	var obs_body: BodyProperties = obs.get("body") if "body" in obs else null
	var m2: float = obs_body.mass() if obs_body else (
		float(obs.get("mass")) if "mass" in obs else 1.0
	)
	var e: float = ship_body.effective_restitution(obs_body) if ship_body else restitution
	var reduced_mass := (m1 * m2) / maxf(m1 + m2, 0.001)

	# Velocidade da nave (lateral/vertical + forward no eixo Z)
	var ship_vel := Vector3(_vel_x, _vel_y, _flight_speed)
	# Velocidade do obstáculo (pode já estar em movimento por reação anterior)
	var obs_vel: Vector3 = obs.velocity if "velocity" in obs else Vector3.ZERO

	# Velocidade relativa
	var v_rel := ship_vel - obs_vel
	var v_rel_n := v_rel.dot(normal)
	# Ponto de contato fora do centro de massa: a componente tangencial da
	# velocidade relativa mede o "de raspão" e define o torque transferido.
	var tangent := v_rel - normal * v_rel_n
	var tangent_len := tangent.length()
	if tangent_len < 0.01:
		tangent = normal.cross(Vector3.UP)
		tangent_len = tangent.length()
	if tangent_len < 0.01:
		tangent = normal.cross(Vector3.RIGHT)
		tangent_len = tangent.length()
	tangent = tangent.normalized()
	var glancing := clampf(tangent_len / maxf(v_rel.length(), 0.001), 0.0, 1.0)
	var contact_offset := tangent * minf(obs_radius, collision_radius) * (
		0.15 + 0.55 * glancing
	) * (1.0 if randf() < 0.5 else -1.0)
	var contact_point := obs_pos + normal * obs_radius + contact_offset
	var obstacle_id := obs.get_instance_id()
	var cooldown_left: float = _collision_cooldowns.get(obstacle_id, 0.0)
	var approaching: bool = v_rel_n < -collision_min_approach_speed
	var can_damage: bool = approaching and cooldown_left <= 0.0

	# Impulso/dano apenas no golpe válido: se o contato se repete dentro do
	# cooldown, apenas separa os corpos (sem acumular impulso frame a frame).
	var impulse := Vector3.ZERO
	var impact_energy := 0.0
	var forward_recoil := 0.0
	var ricochet_ideal := Vector3.ZERO
	var ricochet_applied := Vector3.ZERO
	var lateral_delta := Vector2.ZERO
	var cap := 0.0
	if can_damage:
		# Impulso normal com restituição efetiva dos dois materiais.
		var impulse_mag := -(1.0 + e) * v_rel_n / (1.0 / m1 + 1.0 / m2)
		impulse = impulse_mag * normal
		# Energia no referencial do centro de massa: vira movimento, deformação
		# e rotação (sem gravidade/arrasto no espaço).
		impact_energy = 0.5 * reduced_mass * v_rel_n * v_rel_n

		# 3ª Lei de Newton: impulso na nave = -impulso no obstáculo.
		# Reflexão no normal: v' = v - (1+e)·(v_rel·n)·n·(m2/(m1+m2)).
		# A componente lateral é mantida (teto maior) para o rebate ser visível;
		# a câmera/nó Ship não giram, então a mira/horizonte ficam intactos.
		var ideal_delta: Vector3 = impulse / m1
		cap = ricochet_lateral_cap if ricochet_lateral_cap > 0.0 else max_impact_jolt
		lateral_delta = Vector2(
			clampf(ideal_delta.x, -cap, cap),
			clampf(ideal_delta.y, -cap, cap)
		)
		_vel_x += lateral_delta.x
		_vel_y += lateral_delta.y
		# Eixo Z: o obstáculo vai para frente com +J; a nave recua com -J.
		# Sem virar a câmera: o recuo é perda de velocidade na spline.
		forward_recoil = clampf(
			ideal_delta.z, -_flight_speed * collision_speed_loss_ratio, 0.0
		)
		_flight_speed = maxf(0.0, _flight_speed + forward_recoil)
		ricochet_ideal = ship_vel + ideal_delta
		ricochet_applied = Vector3(lateral_delta.x, lateral_delta.y, forward_recoil)

		# Reação no obstáculo: impulso oposto, conserva momento total. O ponto
		# de contato fora do centro gera torque (tumbling) no detrito.
		if obs.has_method("apply_impulse"):
			obs.call("apply_impulse", -impulse, contact_point)
		else:
			obs.set("velocity", Vector3(obs.get("velocity")) - impulse / m2)

	# Contato por sobreposição (já se afastando) ou repetido no cooldown:
	# separa os corpos, mas não conta como novo golpe.
	if not can_damage:
		VoidraLog.trace("COLLISION", "contact_ignored", {
			"obstacle_id": obstacle_id, "approach_speed": snappedf(v_rel_n, 0.01),
			"reason": "separating" if not approaching else "cooldown",
			"cooldown_left": snappedf(cooldown_left, 0.01),
			"meter": _collision_meter
		})
		return

	_collision_cooldowns[obstacle_id] = collision_damage_cooldown

	# Nave perde controle por um tempo (stun) e o motor perde potência.
	_stun_timer = stun_duration
	_repeat_x = 0.0
	_repeat_y = 0.0
	_boosting = false
	_braking = false
	if _flight:
		_flight.set_power(collision_power)

	# Colisão não reinicia; +10 no meter 0..100 no máximo uma vez por obstáculo a
	# cada cooldown; recupera 2 a cada 3s sem colisão.
	_had_collision_this_frame = true
	_collision_recovery_timer = 0.0
	_collision_meter = min(_collision_meter + collision_meter_damage, collision_meter_max)
	_mark_collision_max_reached()

	# Arcade: tranco de câmera e um leve tranco VISUAL no casco. A mira, o nó
	# Ship e o horizonte continuam firmes — a nave não perde a direção.
	var shake := 0.0
	if _camera and _camera.has_method("add_shake"):
		shake = clampf(impact_energy * shake_per_energy, 0.0, 0.8)
		_camera.call("add_shake", shake)
	var hull := _ship.get_node_or_null("Hull") if _ship else null
	if hull and hull.has_method("apply_impact_torque"):
		hull.call("apply_impact_torque", impulse, contact_point, m1)
	# Burst visível no ponto de contato, mesmo sem fragmentação.
	_spawn_impact_flash(contact_point, normal, Color(1.0, 0.52, 0.16), 22)

	# Mesma cadeia de regras usada nas colisões entre obstáculos.
	var breaks := _resolve_obstacle_break(
		obs, obs_body, obs_pos, normal, impact_energy, v_rel_n,
		Vector3(obs.get("velocity")) if "velocity" in obs else Vector3.ZERO
	)
	var detached: int = breaks.get("detached", 0)
	var fragments: int = breaks.get("fragments", 0)
	var obs_velocity_after: Vector3 = Vector3(obs.get("velocity")) if "velocity" in obs else Vector3.ZERO

	_last_impact = {
		"obstacle_id": obstacle_id,
		"masses": [snappedf(m1, 0.01), snappedf(m2, 0.01)],
		"restitution": snappedf(e, 0.01),
		"approach_speed": snappedf(v_rel_n, 0.01),
		"impact_energy": snappedf(impact_energy, 0.01),
		"break_energy": snappedf(obs_body.break_energy(), 0.01) if obs_body else -1.0,
		"fragments": fragments, "detached": detached,
		"shake": snappedf(shake, 0.01),
		"forward_recoil": snappedf(forward_recoil, 0.01),
		"speed_after": snappedf(_flight_speed, 0.01),
		"engine_power": snappedf(_flight.power_value() if _flight else 1.0, 0.01),
		"impulse": [snappedf(impulse.x, 0.01), snappedf(impulse.y, 0.01), snappedf(impulse.z, 0.01)],
		"ricochet_ideal": [snappedf(ricochet_ideal.x, 0.01), snappedf(ricochet_ideal.y, 0.01), snappedf(ricochet_ideal.z, 0.01)],
		"ricochet_applied": [snappedf(ricochet_applied.x, 0.01), snappedf(ricochet_applied.y, 0.01), snappedf(ricochet_applied.z, 0.01)],
		"ricochet_lateral_speed": snappedf(lateral_delta.length(), 0.01),
		"ricochet_lateral_cap": cap,
		"contact_offset": snappedf(contact_offset.length(), 0.01)
	}
	VoidraLog.info("COLLISION", "ship_obstacle_collision", {
		"obstacle_id": obstacle_id, "obstacle_pos": obs_pos,
		"ship_pos": ship_pos, "normal": normal,
		"penetration": snappedf(penetration, 0.001),
		"masses": [m1, m2], "velocities": [ship_vel, obs_vel],
		"approach_speed": snappedf(v_rel_n, 0.01), "impulse": impulse,
		"restitution": snappedf(e, 0.01),
		"impact_energy": snappedf(impact_energy, 0.01),
		"break_energy": snappedf(obs_body.break_energy(), 0.01) if obs_body else -1.0,
		"contact_offset": snappedf(contact_offset.length(), 0.01),
		"fragments": fragments, "detached": detached,
		"shake": snappedf(shake, 0.01),
		"ship_velocity_after": [_vel_x, _vel_y],
		"ricochet_ideal": ricochet_ideal,
		"ricochet_applied": ricochet_applied,
		"ricochet_lateral_speed": lateral_delta.length(),
		"obstacle_velocity_after": obs_velocity_after,
		"stun_s": stun_duration, "cooldown_s": collision_damage_cooldown,
		"engine_power": _flight.power_value() if _flight else 1.0,
		"meter": _collision_meter, "meter_max": collision_meter_max
	})
	if _collision_meter >= collision_meter_max:
		_die("collision_meter")  # game over ao alcançar 100

## Cadeia de quebra compartilhada: cada impacto arranca 1–6 partes reais do
## aglomerado, gera estilhaços e encolhe o que sobrou. Só quando não há mais
## partes para arrancar é que a energia vira fragmentação provisória.
func _resolve_obstacle_break(obs: Node3D, obs_body: BodyProperties, obs_pos: Vector3,
		normal: Vector3, impact_energy: float, approach_speed: float,
		inherited: Vector3) -> Dictionary:
	var detached := 0
	var fragments := 0
	var break_energy := obs_body.break_energy() if obs_body else 1.0
	if not obs_body:
		return {"detached": 0, "fragments": 0}
	# Corpo já fatal (encolhendo): não divide nem fragmenta de novo.
	if bool(obs.get("fragmented")):
		return {"detached": 0, "fragments": 0}
	if "kind" in obs and str(obs.get("kind")) == "meteor":
		# Meteoros mantêm comportamento próprio
		if impact_energy > break_energy and obs_body.rigidity < 0.95:
			fragments = _spawn_fragments(obs_body, obs_pos, normal, approach_speed, impact_energy)
		return {"detached": 0, "fragments": fragments}
	var ti: int = int(obs.get("tier_index")) if "tier_index" in obs else -1
	# Divisão exponencial: se impacto forte, quebra em tier abaixo.
	if impact_energy >= break_energy:
		if ti <= 0:
			# Micro (ou sem tier): vira até 3 debris e acaba
			# Micro: vira até 3 debris e acaba
			var dbody := BodyProperties.new()
			dbody.scale = obs_body.scale * 0.6
			dbody.density = obs_body.density
			dbody.restitution = obs_body.restitution
			dbody.rigidity = obs_body.rigidity
			dbody.fragility = obs_body.fragility
			dbody.radius = obs_body.radius
			dbody.parts = 1
			var dvel := inherited - normal * approach_speed * 0.30 + Vector3(
				randf_range(-1.0, 1.0), randf_range(-1.0, 1.0), randf_range(-1.0, 1.0)
			) * 2.0
			_spawn_debris(dbody, obs_pos, dvel, Vector3(
				randf_range(-2.0, 2.0), randf_range(-3.0, 3.0), randf_range(-2.0, 2.0)
			))
			if obs.has_method("begin_shrink_and_despawn"):
				obs.call("begin_shrink_and_despawn")
			detached = 1
			VoidraLog.info("COLLISION", "obstacle_micro_broken", {"id": obs.get_instance_id()})
		elif ti > 0 and _templates_per_type > 0:
			var obs_count_now := get_tree().get_nodes_in_group("obstacle").size()
			if obs_count_now > obstacle_count + 40:
				# Segurança: evita explosão de nós
				_spawn_fragments(obs_body, obs_pos, normal, approach_speed, impact_energy * 0.5)
				if obs.has_method("begin_shrink_and_despawn"):
					obs.call("begin_shrink_and_despawn")
				return {"detached": 1, "fragments": 1}
			# Divide em 2 do tier abaixo
			var child_tier := ti - 1
			for _k in 2:
				var offset := child_tier * _templates_per_type
				var fidx := offset + _srandi_range(0, _templates_per_type - 1)
				fidx = clampi(fidx, 0, _spawn_templates.size() - 1)
				var spread := Vector3(
					randf_range(-1.0, 1.0), randf_range(-1.0, 1.0), randf_range(-1.0, 1.0)
				).normalized()
				var cvel := inherited + spread * maxf(approach_speed, 2.0) * 0.4
				_create_obstacle(obs_pos + spread * (obs_body.collision_radius() * 0.6), cvel, fidx, true)
			if obs.has_method("begin_shrink_and_despawn"):
				obs.call("begin_shrink_and_despawn")
			detached = 2
			VoidraLog.info("COLLISION", "obstacle_split", {
				"id": obs.get_instance_id(), "from_tier": ti, "to_tier": child_tier, "count": 2
			})
		return {"detached": detached, "fragments": fragments}
	# Dano parcial leve
	elif impact_energy > break_energy * 0.2:
		if obs.has_method("apply_damage"):
			obs.call("apply_damage", false)
	return {"detached": detached, "fragments": fragments}

## Colisão entre obstáculos: impulso igual e oposto, o mais leve sai mais.
## Cada corpo sai com a nova velocidade e pode bater no próximo (cadeia).
func _resolve_obstacle_collisions(obstacles: Array = []) -> void:
	var valid: Array[Node3D] = []
	var max_radius := 0.0
	for obs in obstacles:
		if not _is_valid_obstacle(obs):
			continue
		if bool(obs.get("fragmented")):
			continue  # já quebrou: permanece no snapshot até sair do grupo
		valid.append(obs)
		max_radius = maxf(max_radius, _obstacle_radius(obs))
	# Broad phase em Z: o fluxo corre ao longo do caminho, então pares separados
	# por mais que 2× o maior raio nunca podem se tocar. Ordenado, o laço interno
	# quebra cedo em vez de testar todos os pares (era O(n²) por frame).
	valid.sort_custom(func(a, b): return a.global_position.z < b.global_position.z)
	var max_gap := max_radius * 2.0
	for i in range(valid.size()):
		var a: Node3D = valid[i]
		if not _is_valid_obstacle(a):
			continue
		var pa := a.global_position
		for j in range(i + 1, valid.size()):
			var b: Node3D = valid[j]
			if not _is_valid_obstacle(b):
				continue
			var pb := b.global_position
			if pb.z - pa.z > max_gap:
				break
			var ra := _obstacle_radius(a)
			var rb := _obstacle_radius(b)
			var total := ra + rb
			# Normal de b para a (mesma convenção da colisão nave↔obstáculo):
			# aproximação tem vn < 0 e o impulso empurra cada corpo para longe.
			var delta := pa - pb
			var dist := delta.length()
			if dist >= total:
				continue
			var n := delta / dist if dist > 0.0001 else Vector3.RIGHT
			var ma := float(a.mass) if "mass" in a else 1.0
			var mb := float(b.mass) if "mass" in b else 1.0
			var denom := maxf(ma + mb, 0.001)
			# Separação ponderada pela massa: o corpo leve é empurrado mais.
			var overlap := total - dist
			a.position += n * overlap * (mb / denom)
			b.position -= n * overlap * (ma / denom)
			# Corpos fora do perímetro letal também trocam impulso: separados só
			# por posição, eles chegavam ao perímetro pressionados uns contra os
			# outros e explodiam em massa ao virar letais. O que fica restrito ao
			# perímetro é a quebra (e o flash), não a física.
			var both_lethal := bool(a.get("lethal")) and bool(b.get("lethal"))
			var id_a := a.get_instance_id()
			var id_b := b.get_instance_id()
			var key := str(mini(id_a, id_b)) + ":" + str(maxi(id_a, id_b))
			if _obstacle_pair_cooldowns.has(key):
				continue
			var va: Vector3 = a.velocity if "velocity" in a else Vector3.ZERO
			var vb: Vector3 = b.velocity if "velocity" in b else Vector3.ZERO
			var v_rel := va - vb
			var vn := v_rel.dot(n)
			if vn > -collision_min_approach_speed:
				continue  # já se afastando ou contato quase estático
			var ba: BodyProperties = a.body if "body" in a else null
			var bb: BodyProperties = b.body if "body" in b else null
			var e := ba.effective_restitution(bb) if ba else 0.5
			var impulse_mag := -(1.0 + e) * vn / (1.0 / ma + 1.0 / mb)
			var tangent := v_rel - n * vn
			if tangent.length_squared() < 0.0001:
				tangent = n.cross(Vector3.UP)
			if tangent.length_squared() < 0.0001:
				tangent = n.cross(Vector3.RIGHT)
			var off := tangent.normalized() * minf(ra, rb) * 0.25
			# Ação-reação: -J em a, +J em b, com torque no ponto de contato.
			if a.has_method("apply_impulse"):
				a.call("apply_impulse", impulse_mag * n, pa - n * ra + off)
			else:
				a.set("velocity", va + impulse_mag * n / ma)
			if b.has_method("apply_impulse"):
				b.call("apply_impulse", -impulse_mag * n, pb + n * rb - off)
			else:
				b.set("velocity", vb - impulse_mag * n / mb)
			if both_lethal:
				_spawn_impact_flash(pa - n * ra + off, n, Color(1.0, 0.75, 0.25), 16)
			var reduced := (ma * mb) / denom
			var energy := 0.5 * reduced * vn * vn
			var va_after: Vector3 = a.velocity if "velocity" in a else va
			var vb_after: Vector3 = b.velocity if "velocity" in b else vb
			# Só estilhaça dentro do perímetro letal e depois de o corpo terminar
			# de surgir: no horizonte isso separava tudo em micro longe do
			# jogador (e em avalanche ao cruzar o perímetro).
			var a_breaks := {"detached": 0, "fragments": 0}
			var b_breaks := {"detached": 0, "fragments": 0}
			var can_shatter := both_lethal \
				and not bool(a.get("emerging")) and not bool(b.get("emerging"))
			if can_shatter:
				a_breaks = _resolve_obstacle_break(a, ba, pa, -n, energy, vn, va_after)
				b_breaks = _resolve_obstacle_break(b, bb, pb, n, energy, vn, vb_after)
			_obstacle_pair_cooldowns[key] = collision_damage_cooldown
			_last_obstacle_collision = {
				"ids": [id_a, id_b],
				"masses": [snappedf(ma, 0.01), snappedf(mb, 0.01)],
				"restitution": snappedf(e, 0.01),
				"approach_speed": snappedf(vn, 0.01),
				"impact_energy": snappedf(energy, 0.01),
				"impulse": snappedf(impulse_mag, 0.01),
				"detached": int(a_breaks.get("detached", 0)) + int(b_breaks.get("detached", 0)),
				"fragments": int(a_breaks.get("fragments", 0)) + int(b_breaks.get("fragments", 0))
			}
			VoidraLog.debug("COLLISION", "obstacle_obstacle_collision", _last_obstacle_collision)

## Faíscas curtas, visíveis mesmo quando a colisão não fragmenta o corpo.
func _spawn_impact_flash(at: Vector3, dir: Vector3, tint: Color, count: int) -> void:
	var main := get_node_or_null("/root/Main")
	if main == null:
		return
	var flash: CPUParticles3D
	var flash_reused := false
	if not _impact_flash_pool.is_empty():
		flash = _impact_flash_pool.pop_back()
		flash_reused = true
	else:
		flash = CPUParticles3D.new()
		flash.set_script(IMPACT_FLASH_SCRIPT)
	if flash_reused:
		VoidraLog.debug("POOL", "impact_flash_reused", {
			"pool": _impact_flash_pool.size(), "cap": IMPACT_FLASH_POOL_CAPACITY
		})
	if flash.get_parent() == null:
		main.add_child(flash)
	flash.call("setup", at, dir, tint, count, 14.0, Callable(self, "_recycle_impact_flash"))

func _recycle_impact_flash(node: CPUParticles3D) -> void:
	if not is_instance_valid(node) or node.is_queued_for_deletion():
		return
	if _impact_flash_pool.has(node):
		return
	if _impact_flash_pool.size() >= IMPACT_FLASH_POOL_CAPACITY:
		node.queue_free()
		return
	_impact_flash_pool.append(node)
	VoidraLog.debug("POOL", "impact_flash_recycled", {
		"pool": _impact_flash_pool.size(), "cap": IMPACT_FLASH_POOL_CAPACITY
	})

func _recycle_debris(node: MeshInstance3D) -> void:
	if not is_instance_valid(node) or node.is_queued_for_deletion():
		return
	if _debris_pool.has(node):
		return
	if _debris_pool.size() >= DEBRIS_POOL_CAPACITY:
		node.queue_free()
		return
	_debris_pool.append(node)
	VoidraLog.debug("POOL", "debris_recycled", {
		"pool": _debris_pool.size(), "cap": DEBRIS_POOL_CAPACITY,
		"active": get_tree().get_nodes_in_group("debris").size()
	})

func _clear_transients() -> void:
	for node in get_tree().get_nodes_in_group("debris"):
		if is_instance_valid(node) and node.has_method("return_to_pool"):
			node.call("return_to_pool")
	for node in get_tree().get_nodes_in_group("impact_flash"):
		if is_instance_valid(node) and node.has_method("return_to_pool"):
			node.call("return_to_pool")

## No impacto o estilhaço se divide em 1–3 pedaços menores (sem recursão).
## Cada pedaço herda a forma e encolhe gradualmente até sumir.
func _spawn_debris(body: BodyProperties, at: Vector3, vel: Vector3, omega: Vector3) -> void:
	if max_debris <= 0:
		for node in get_tree().get_nodes_in_group("debris"):
			if is_instance_valid(node) and node.has_method("return_to_pool"):
				node.call("return_to_pool")
		return
	# Limite de estilhaços vivos: remove os mais antigos se exceder.
	var debris_list := get_tree().get_nodes_in_group("debris")
	if debris_list.size() >= max_debris:
		var max_piece_count := maxi(maxi(debris_split_min, 1), debris_split_max)
		var room_for_split := mini(max_debris, max_piece_count)
		var to_remove := debris_list.size() - max_debris + room_for_split
		for i in range(mini(to_remove, debris_list.size())):
			if is_instance_valid(debris_list[i]):
				debris_list[i].call("return_to_pool")
	var main_node := get_node_or_null("/root/Main")
	if not main_node:
		return
	var requested_pieces := randi_range(
		maxi(debris_split_min, 1), maxi(maxi(debris_split_min, 1), debris_split_max)
	)
	var available_slots := max_debris - get_tree().get_nodes_in_group("debris").size()
	var pieces := mini(requested_pieces, available_slots)
	if pieces <= 0:
		return
	# Volume aproximadamente preservado, mas cada parte visivelmente menor.
	var piece_scale := pow(1.0 / float(pieces), 0.5)
	for _i in pieces:
		var child_body := body.duplicate() as BodyProperties
		if child_body == null:
			child_body = body
		child_body.scale = body.scale * piece_scale
		# Estilhaço mais leve que o corpo: o mesmo impulso arremessa mais longe.
		child_body.density = maxf(body.density * debris_density_ratio, 0.01)
		var spread := Vector3(
			randf_range(-1.0, 1.0), randf_range(-1.0, 1.0), randf_range(-1.0, 1.0)
		).normalized()
		var debris: MeshInstance3D
		var reused := false
		if not _debris_pool.is_empty():
			debris = _debris_pool.pop_back()
			reused = true
		else:
			debris = MeshInstance3D.new()
			debris.set_script(DEBRIS_SCRIPT)
		if reused:
			VoidraLog.debug("POOL", "debris_reused", {
				"pool": _debris_pool.size(), "cap": DEBRIS_POOL_CAPACITY,
				"active": get_tree().get_nodes_in_group("debris").size()
			})
		if debris.get_parent() == null:
			main_node.add_child(debris)
		debris.global_position = at + spread * body.collision_radius() * 0.35
		var debris_mesh: Mesh = _fragment_meshes[randi() % _fragment_meshes.size()] \
			if not _fragment_meshes.is_empty() else null
		debris.call("setup", child_body,
			vel + spread * randf_range(1.0, 4.0),
			omega + Vector3(
				randf_range(-1.0, 1.0), randf_range(-1.0, 1.0), randf_range(-1.0, 1.0)
			), Callable(self, "_recycle_debris"), debris_mesh)
	VoidraLog.debug("DEBRIS", "debris_split", {
		"pieces": pieces, "piece_scale": snappedf(piece_scale, 0.001),
		"density_ratio": debris_density_ratio,
		"position": at, "source_mass": snappedf(body.mass(), 0.001),
		"velocity": [snappedf(vel.x, 0.01), snappedf(vel.y, 0.01), snappedf(vel.z, 0.01)]
	})

## Fragmentação: estilhaços fora do grupo "obstacle" (não causam dano),
## cada um em linha reta e girando sem torque — Síndrome de Kessler.
## Velocidade inicial de um estilhaço: direção e magnitude totalmente aleatórias,
## para que cada pedaço nasça com rumo/velocidade próprios (não herdam o mesmo
## impulso concentrado do impacto). Sem reciclagem do mesmo vetor.
func _random_debris_velocity(p_max_speed: float) -> Vector3:
	var dir := Vector3(
		randf_range(-1.0, 1.0), randf_range(-1.0, 1.0), randf_range(-1.0, 1.0)
	).normalized()
	return dir * randf_range(0.0, maxf(p_max_speed, 0.001))

func _spawn_fragments(body: BodyProperties, center: Vector3, normal: Vector3,
		approach_speed: float, energy: float) -> int:
	var main_node := get_node_or_null("/root/Main")
	if not main_node:
		return 0
	var count := randi_range(fragment_spawn_min, fragment_spawn_max)
	for _i in count:
		var frag_body := BodyProperties.new()
		frag_body.scale = body.scale * randf_range(0.14, 0.28)
		frag_body.density = body.density
		frag_body.restitution = body.restitution
		frag_body.rigidity = body.rigidity
		frag_body.fragility = body.fragility
		frag_body.radius = body.radius
		# Momento do impacto (sentido do voo) + explosão isotrópica; sem arrasto.
		var spread := Vector3(
			randf_range(-1.0, 1.0), randf_range(-1.0, 1.0), randf_range(-1.0, 1.0)
		).normalized()
		var kick := sqrt(maxf(energy, 0.0) / maxf(frag_body.mass(), 0.001)) * 0.5
		var vel := _random_debris_velocity(kick)
		var omega := Vector3(
			randf_range(-2.0, 2.0), randf_range(-3.0, 3.0), randf_range(-2.0, 2.0)
		)
		_spawn_debris(frag_body, center + spread * body.collision_radius() * 0.5, vel, omega)
	VoidraLog.info("COLLISION", "fragmentation", {
		"count": count, "impact_energy": snappedf(energy, 0.01),
		"break_energy": snappedf(body.break_energy(), 0.01),
		"source_mass": snappedf(body.mass(), 0.01)
	})
	return count

func _load_high_score() -> void:
	var cfg := ConfigFile.new()
	if cfg.load("user://voidra_highscore.cfg") == OK:
		_high_score = int(cfg.get_value("score", "best", 0))

func _run_elapsed_s(now_ms: int = -1) -> float:
	if _run_start_ms <= 0:
		return 0.0
	var ms := Time.get_ticks_msec() if now_ms < 0 else now_ms
	return maxf(float(ms - _run_start_ms) / 1000.0, 0.0)

func _begin_run_telemetry() -> void:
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
	VoidraLog.info("RUN", "run_started", {
		"run_id": _run_id,
		"started_at_ms": _run_start_ms,
		"config": {
			"danger_ramp_per_100m": danger_ramp_per_100m,
			"collision_meter_max": collision_meter_max,
			"collision_meter_damage": collision_meter_damage,
			"collision_recovery_amount": collision_recovery_amount,
			"collision_recovery_interval": collision_recovery_interval
		}
	})

func telemetry_snapshot() -> Dictionary:
	var now_ms := Time.get_ticks_msec()
	var elapsed := _run_elapsed_s(now_ms)
	var danger_meter := clampf(danger_level, 0.0, 100.0)
	var collision_meter := clampf(_collision_meter, 0.0, collision_meter_max)
	var collision_max := maxf(collision_meter_max, 0.001)
	return {
		"danger": {
			"level": snappedf(danger_meter, 0.01),
			"level_max": 100.0,
			"percent": snappedf(danger_meter, 0.01),
			"in_critical_zone": danger_meter >= DANGER_CRITICAL_ZONE
		},
		"collision": {
			"meter": snappedf(collision_meter, 0.01),
			"meter_max": snappedf(collision_meter_max, 0.01),
			"percent": snappedf((collision_meter / collision_max) * 100.0, 0.01)
		},
		"run": {
			"run_id": _run_id,
			"started_at_ms": _run_start_ms,
			"elapsed_s": snappedf(elapsed, 0.001),
			"time_to_danger_100_s": null if _time_to_danger_100_ms < 0 else snappedf(float(_time_to_danger_100_ms - _run_start_ms) / 1000.0, 0.001),
			"time_to_collision_max_s": null if _time_to_collision_max_ms < 0 else snappedf(float(_time_to_collision_max_ms - _run_start_ms) / 1000.0, 0.001),
			"game_over_reason": _game_over_reason if _game_over_reason != "" else null,
			"game_over_at_s": null if _game_over_at_ms < 0 else snappedf(float(_game_over_at_ms - _run_start_ms) / 1000.0, 0.001)
		}
	}

func _mark_danger_100_reached() -> void:
	if _danger_100_reached or danger_level < 100.0:
		return
	_danger_100_reached = true
	_time_to_danger_100_ms = Time.get_ticks_msec()
	VoidraLog.info("RUN", "danger_100_reached", {
		"run_id": _run_id,
		"elapsed_s": snappedf(_run_elapsed_s(_time_to_danger_100_ms), 0.001),
		"score": _score,
		"progress": snappedf(_total_progress, 0.01),
		"danger_level": snappedf(danger_level, 0.01)
	})

func _mark_collision_max_reached() -> void:
	if _collision_max_reached or _collision_meter < collision_meter_max:
		return
	_collision_max_reached = true
	_time_to_collision_max_ms = Time.get_ticks_msec()
	VoidraLog.info("RUN", "collision_meter_max_reached", {
		"run_id": _run_id,
		"elapsed_s": snappedf(_run_elapsed_s(_time_to_collision_max_ms), 0.001),
		"score": _score,
		"progress": snappedf(_total_progress, 0.01),
		"meter": snappedf(_collision_meter, 0.01),
		"meter_max": snappedf(collision_meter_max, 0.01)
	})

func _update_high_score() -> void:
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
	_multiplier = 1
	_next_checkpoint = checkpoint_interval
	_total_progress = 0.0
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
