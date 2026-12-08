extends Resource
class_name BodyProperties
## Propriedades físicas compartilhadas por nave, obstáculos e estilhaços.
## Massa derivada de escala e densidade: m = densidade * volume, volume ∝ escala³.
## Usada em colisão (momento/restituição), torque (braço de alavanca) e
## fragmentação (energia de impacto × rigidez).

## Raio de colisão do corpo de referência (escala 1). Serve de base para o
## tensor de inércia acompanhar o tamanho efetivo do corpo.
const INERTIA_REFERENCE_RADIUS := 0.6

## Escala linear do corpo (1 = referência).
## Escala do corpo (1 = tamanho base).
@export var scale: float = 1.0
## Densidade em kg por unidade de volume cúbica.
## Densidade do corpo (afeta a massa).
@export var density: float = 1.0
## Coeficiente de restituição (0 = gruda/amassa, 1 = elástico perfeito).
## Quão “quicante” é o impacto (0 gruda, 1 elástico).
@export var restitution: float = 0.55
## Rigidez: 0 = amassa fácil, 1 = praticamente indeformável.
## Rigidez do corpo (0 amassa fácil, 1 muito rígido).
@export var rigidity: float = 0.6
## Energia de impacto (J) acima da qual o corpo fragmenta.
## Energia necessária para quebrar o corpo.
@export var fragility: float = 3000.0
## Raio de colisão na escala 1.
## Raio de colisão base.
@export var radius: float = 0.6
## Número de módulos fundidos (núcleo + satélites).
## Quantidade de partes/módulos do corpo.
@export var parts: int = 1
## Tamanho linear de cada módulo (núcleo + satélites). É a fonte do volume:
## o corpo ocupa Σ tamanho³ (ver `part_volume_sum()`).
## Lista vazia = legado (todas as partes com tamanho 1,0).
## Tamanho de cada parte.
@export var part_sizes: Array[float] = []
## Modelo de cada módulo: 0..5 = `Aster_Small_1..6`.
## Lista vazia = legado (formas na ordem padrão dos modelos).
## Forma/modelo de cada parte.
@export var part_shapes: Array[int] = []

func volume() -> float:
	return pow(maxf(scale, 0.01), 3.0)

## Volume relativo das partes: Σ tamanho³ — é o que entra em massa, raio e
## inércia. Corpos sem `part_sizes` continuam com uma parte de volume 1 por
## módulo.
func part_volume_sum() -> float:
	if part_sizes.is_empty():
		return float(maxi(parts, 1))
	var total := 0.0
	for s in part_sizes:
		total += pow(maxf(s, 0.01), 3.0)
	return maxf(total, 0.001)

func part_size(index: int) -> float:
	if index >= 0 and index < part_sizes.size():
		return maxf(part_sizes[index], 0.01)
	return 1.0

## Modelo da parte física (índice em `AsteroidModel`).
func part_shape(index: int) -> int:
	if index >= 0 and index < part_shapes.size():
		return clampi(part_shapes[index], 0, AsteroidModel.MODEL_COUNT - 1)
	return 0

## Normaliza raio e densidade para o volume real das partes (Σ tamanho³), de
## modo que raio de colisão e massa continuem os mesmos do corpo de referência
## — um módulo de 1 u³ por peça. Chamar uma vez, depois de definir `part_sizes`.
func calibrate_part_volume(reference_radius: float = 0.0) -> void:
	var base_radius := reference_radius if reference_radius > 0.0 else radius
	var ratio := float(maxi(parts, 1)) / part_volume_sum()
	radius = maxf(base_radius, 0.01) * pow(ratio, 1.0 / 3.0)
	density *= ratio

## Sorteia a quantidade, o tamanho e a forma de cada parte do aglomerado.
## `rng` opcional permite gerar modelos determinísticos por setor/template.
func roll_parts(count: int, min_size: float = 0.55, max_size: float = 1.45,
		rng: RandomNumberGenerator = null) -> void:
	parts = maxi(count, 1)
	part_sizes.clear()
	part_shapes.clear()
	var lo := minf(min_size, max_size)
	var hi := maxf(min_size, max_size)
	for _i in range(parts):
		var size: float = rng.randf_range(lo, hi) if rng else randf_range(lo, hi)
		part_sizes.append(size)
		part_shapes.append(AsteroidModel.random_model(rng))

## Destaca a última parte (a mesma que `Obstacle.detach_module()` remove).
func remove_last_part() -> void:
	if not part_sizes.is_empty():
		part_sizes.pop_back()
	if not part_shapes.is_empty():
		part_shapes.pop_back()
	parts = maxi(1, parts - 1)

func mass() -> float:
	# Cada módulo tem volume próprio: a soma dos tamanhos³ entra na massa.
	return maxf(density, 0.01) * volume() * part_volume_sum()

func collision_radius() -> float:
	# Aglomerados ocupam mais espaço: raio ∝ (Σ volume das partes)^(1/3).
	return radius * maxf(scale, 0.01) * pow(part_volume_sum(), 1.0 / 3.0)

## Inércia principal (I1<I2<I3) ∝ massa × raio²: depende do raio de colisão
## efetivo (que o tier normaliza), não do volume cru das partes — módulos
## menores não fazem o corpo girar mais rápido.
func inertia_tensor() -> Vector3:
	var r := collision_radius() / INERTIA_REFERENCE_RADIUS
	return Vector3(1.0, 2.0, 3.5) * (r * r)

func kinetic_energy(velocity: Vector3) -> float:
	return 0.5 * mass() * velocity.length_squared()

## Restituição efetiva entre dois materiais: média geométrica (0..1).
func effective_restitution(other: BodyProperties) -> float:
	if not other:
		return restitution
	return sqrt(clampf(restitution, 0.0, 1.0) * clampf(other.restitution, 0.0, 1.0))

## Limiar de fragmentação ajustado pela rigidez.
func break_energy() -> float:
	return maxf(fragility * maxf(rigidity, 0.01), 1.0)

func to_dict() -> Dictionary:
	# Telemetria amostra no máximo 8 tamanhos/formas por corpo; contagem e
	# Σ tamanho³ vão inteiros.
	var sample_count := mini(part_sizes.size(), 8)
	var sizes: Array[float] = []
	var shapes: Array[String] = []
	for i in range(sample_count):
		sizes.append(snappedf(part_size(i), 0.01))
		shapes.append(AsteroidModel.model_name(part_shape(i)))
	return {
		"scale": snappedf(scale, 0.001), "density": snappedf(density, 0.001),
		"mass": snappedf(mass(), 0.001), "volume": snappedf(volume(), 0.001),
		"restitution": snappedf(restitution, 0.001),
		"rigidity": snappedf(rigidity, 0.001), "fragility": snappedf(fragility, 0.01),
		"radius": snappedf(collision_radius(), 0.001),
		"parts": maxi(parts, 1),
		"part_sizes_sample": sizes,
		"part_shapes_sample": shapes,
		"part_volume_sum": snappedf(part_volume_sum(), 0.001),
		"inertia": [snappedf(inertia_tensor().x, 0.001),
			snappedf(inertia_tensor().y, 0.001), snappedf(inertia_tensor().z, 0.001)]
	}
