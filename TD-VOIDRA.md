# TD — Voidra

**Data:** 2026-11-28  
**Projeto:** `/home/korwoo/projetos/demo`  
**Engine:** Godot 4.7.2, GDScript  
**Cena principal:** `res://scenes/main.tscn`  
**Status:** MVP 3D em progresso; **void removido**; grade **96×96 aplicada**; spawns distantes com emergência suave; aglomerados irregulares e partículas de impacto

---

## Estado atual (alinhado ao código, 2026-11-30)

- **Grade/spawn:** `grid_columns=grid_rows=72`, passo 18×12 u (`bounds ±864/±576`), `obstacle_count=144`. Horizonte `1100 u + 4 s × v` (1148 u no cruzeiro, 1580 u no boost), `spawn_z_band=120 u`, piso `obstacle_spawn_min_ahead=750 u`, `camera_far=1800`.
- **Faixa visível:** `obstacle_spawn_near=110`, `obstacle_near_fraction=0.12`, `obstacle_near_target=18`, `obstacle_near_min_tier=2`, `obstacle_near_tier_bias=0.70`.
- **Asteroides:** 6 tiers (`micro/pequeno/medio/grande/gigante/monstro`), **2–6 partes** por tier, escala 0,5–2× nave, densidade 7–14, `spawn_template_count=8` por tier (48 templates), com `avg_interval_s` por tier (micro 2s, pequeno 3s, médio 5s, grande 8s, gigante 20s, monstro 45s). Tamanho vem de escala/diâmetro alvo/núcleo, não de peças grandes.
- **Emergência/LOD/hibernação:** `spawn_emerge_seconds=3.5`, `hibernation_distance=500`, `lod_distance=700`. Fog exponencial (`fog_density=0.0018`).
- **Meteoros:** categoria separada (`SpawnerMeteoros`/`meteor.gd`/`MeteorAlert`), intervalo 2.33–4.67 s, `max_active=18`, velocidade 2–4× cruzeiro, variantes errante/chuva/mineral, spawn fora da visão mirando rota futura.
- **Telemetria:** `state.spawn`/obstáculos; meteoros reportam estado próprio (`state.meteors`/comandos TCP, conforme TD/GDD).
- **Refatoração 2026-12-02:** 12 sistemas extraídos do `VehicleController` (2738→1817 linhas), delegando por composição/fallback. Bridge `godot-editor-mcp` ativo em `127.0.0.1:9080`, mas as ferramentas MCP Godot não estavam expostas no catálogo Code Mode desta sessão; extração `.tscn` (player/HUD/composição/sinais visuais) permanece bloqueada por Contrato de Paragem. Ver checklist no relatório da sessão.

---

## 1. Escopo

Voidra: corredor espacial 3D em spline, grade 96×96 de lanes, obstáculos, checkpoint (só multiplicador) e **collision meter**.
**Sem void wall e sem timer.** Única morte/restart = `_collision_meter >= 100`.

- `_collision_meter`
- `_total_progress` / `_score`
- `_next_checkpoint`
- `_stun_timer`
- `_restart`

---

## 2. Cena

`scenes/main.tscn`:

```
Main
├─ Track (Path3D)
│  └─ Follower (PathFollow3D) script=vehicle_controller.gd
│     ├─ Ship (MeshInstance3D BoxMesh)
│     │  ├─ ShipLight
│     │  └─ Camera3D script=camera_follow.gd current=true
│     └─ AIController
├─ Sun
├─ FillLight
└─ WorldEnvironment (background_mode=2 / BG_SKY, Sky + ShaderMaterial space_sky, ambient, glow)
```

**Removido:** `VoidWall`, `BoxMesh_void`, `StandardMaterial3D_void`.

**Obstáculos** `MeshInstance3D`, `class_name Obstacle` em `scripts/gameplay/obstacle.gd`, grupo `obstacle`, parent `/root/Main`.  
**Câmera:** `camera_follow.gd` (refeita em 2026-12-07), `follow_distance=11`, `follow_height=3.2`, `ship_screen_offset_deg=6`, frente fixa `TRACK_FORWARD=+Z`. Posição: `ship_pos - forward*(follow_distance + _z_lag) + (0, follow_height, 0)` com X/Z **exatos** e só Y suavizado; `back` é clampado em `[min_follow_distance, follow_distance + max_boost_lag]`. Orientação: `view_pitch = atan2(dy, back) - deg(ship_screen_offset_deg)` e `look_at(cam + Vector3(0,-sin,cos))` — a nave fica sempre no mesmo ponto da tela, sem depender de `look_ahead` (removido).
**Sensação de velocidade:** `base_fov=75`, `boost_fov_delta=+8`, `brake_fov_delta=-5`, `boost_z_lag=1.5`, `brake_z_lag=0.5`, `fov_response=4`, `position_response=6`. O alvo de lag/FOV vem de `_boosting`, `_braking` ou `_stun_timer>0` do `Follower`; X/Y seguem a nave sem atraso e o avanço em Z permanece intacto.

**Fundo:** `WorldEnvironment` + `background_mode=2` (`BG_SKY`), `Sky` com `ShaderMaterial` apontando para `res://shaders/space_sky.gdshader`; sem texturas. Controles no Inspetor: `sky_color`, `star_density`, `star_brightness`, `star_threshold`, `star_size`, `speed_lines`, `speed_line_stretch`. `R_bg` não criado; fundo atual cobre render, culling separado.

---

## 3. `VehicleController`

`scripts/vehicle/vehicle_controller.gd`, `extends PathFollow3D`.

### Parâmetros

```
speed=12.0  # cruzeiro (referência do speed_ratio)
cruise_power=1.0
brake_power=0.0
boost_speed_ratio=10.0  # RB -> 120 u/s
accel_time=0.80
brake_time=1.20
power_response=1.5       # lerp da potência (toda variação tem lerp)
speed_ratio_response=2.0 # lerp do multiplicador de velocidade
turbo_max_multiplier=40.0  # RB + RT -> 480 u/s, sem escada
turbo_min_duration=3.0
turbo_decay_duration=4.0
turbo_cooldown=5.0
collision_power=0.0  # impacto corta a aceleracao no stun
collision_speed_loss_ratio=0.85  # recuo maximo no eixo Z
obstacle_collision_enabled=true
# Perímetro de letalidade 3D dinâmico
lethal_perimeter_enabled=true
lethal_radius=220.0
lethal_rear_margin=6.0
lethal_hysteresis=8.0
obstacle_drift_speed=1.5  # deriva inicial sem arrasto
restitution=0.8  # legado: efetiva = √(nave × obstáculo)
ship_body.scale=1.0
ship_body.density=10.0  # massa 10 kg
ship_body.restitution=0.55
ship_body.rigidity=0.85
max_impact_jolt=30.0  # arcade: limita o tranco lateral (X/Y)
shake_per_energy=0.00002
fragment_spawn_min=3
fragment_spawn_max=7
max_debris=50
# Grade / pista
grid_columns=72
grid_rows=72
base_lane_spacing_x=18.0
base_lane_spacing_y=12.0
track_length=100.0
checkpoint_interval=100.0

# Asteroides / spawn
obstacle_count=144
obstacle_scale_min=0.5   # piso: metade da nave
obstacle_scale_max=2.0   # teto: 2x a nave
obstacle_density_min=7.0
obstacle_density_max=14.0
obstacle_parts_min=2     # limites globais; tiers reais em SPAWN_TIERS
obstacle_parts_max=6
obstacle_part_size_min=0.30
obstacle_part_size_max=0.80
obstacle_drift_speed=1.5
cluster_chance=0.90
cluster_size_min=2
cluster_size_max=3
obstacle_spawn_ahead=1100.0
obstacle_spawn_min_ahead=750.0
spawn_horizon_seconds=4.0
obstacle_spawn_near=110.0
obstacle_near_fraction=0.12
obstacle_near_target=18
obstacle_near_min_tier=2
obstacle_near_tier_bias=0.70
spawn_z_band=120.0
spawn_emerge_seconds=3.5
spawn_sector_size=100.0
spawn_template_count=8   # por tier; 6 tiers = 48 templates
hibernation_distance=500.0
lod_distance=700.0
debris_density_ratio=0.5
max_debris=50

# Colisão / dano
collision_meter_max=100.0
collision_meter_damage=10.0
collision_recovery_amount=2.0
collision_recovery_interval=3.0
collision_damage_cooldown=0.6
collision_min_approach_speed=1.0
collision_power=0.0
collision_speed_loss_ratio=0.85
stun_duration=1.0

# Meteoros (SpawnerMeteoros)
spawn_interval_min=2.33
spawn_interval_max=4.67
max_active=18
speed_multiplier_min=2.0
speed_multiplier_max=4.0
spawn_distance=1000.0
despawn_radius=1500.0
despawn_behind=180.0
```

### Lanes / área

- **96×96**: `_lane_x/_lane_y`, `0..71`, centro entre 35 e 36 (`_lane_center=35.5`); início na faixa `(47,47)`.
- `_update_lane_spacing`: `scale_x=clamp(viewport.x/1280,0.5,2)`, `scale_y=clamp(viewport.y/720,0.5,2)`.
- `_lane_spacing_x=18*scale_x`, `_lane_spacing_y=12*scale_y` (grade 96×96 mantendo o passo 18/12; antes 6/4).
- `_target_offset=(lane-center)*spacing` (float).
- `lane_bounds() = ±36*spacing_x`, `±36*spacing_y` → **±648 / ±432** em 1280x720 (área navegável e região letal ampliadas; antes ±324/±216).
- Mola/amortecedor (`lane_spring=180`, `lane_damping=16`, ganho `0.5+0.5*|axis|`) substituiu o `lerp` rígido. O ganho maior faz a velocidade lateral alcançar o teto mesmo no boost.
- Velocidade de manobra = velocidade de propulsão: `_vel_x/_vel_y` são clampados em `±_flight_speed` e a repetição de faixa usa `_lane_step_interval() = spacing / _flight_speed` (X: 1,50 s no cruzeiro e 0,15 s no boost; Y: 1,00 s / 0,10 s). Timers zerados no stun e no restart; IA e TCP usam press+release de 1 frame (1 faixa por comando).
- `_stun_timer` bloqueia input por 1 s; `_current_offset += _vel_x/_vel_y*delta`; `_vel_x/_vel_y *= pow(collision_recovery, delta)`.
- clamp `ship.x/y = ±lane_bounds`, `z=0`; a câmera acompanha a nave em X/Y, então nada sai da tela.
- Helpers públicos: `get_grid_size()`, `get_lane_spacing()`, `get_lane()`, `lane_offset()`, `lane_bounds()`, `toroidal_lane()` — usados pela IA, pelo spawn e pelo `state` do TCP.
- Fallback de spawn usa `lane_bounds()`; culling continua **só frustum**.

### Modos de drag/linear damping (planejado para Fase 2 — fora do MVP)

- Dois perfis: **Simulação/Realista** (`0,0–0,2`, desliza quase sem parar, exige ré) e **Arcade Clássico** (`0,5–1,5`, derrapa e para em 1–2 s). Aplicam-se apenas a X/Y e ao futuro Barrel Roll; o avanço em Z na spline continua constante.
- Hoje: sem Barrel Roll; X/Y com atribuição direta e mola lateral `lane_spring=90`/`lane_damping=16` (modo de controle preciso do MVP). A câmera já usa interpolação exponencial suave **só em Z/FOV**; nenhum modo de damping lateral foi implementado.
- Fase 2.1: X/Y com damping `3,0–5,0` ou `move_toward`; câmera com `smooth_damp`/`lerp` leve seguindo só X/Y em `_physics_process`.
- Fase 2.1/2.3: drift — damping `0,1` durante esquiva/Barrel Roll, volta a `4,0` ao soltar; impulso lateral mantém a nave escorregando.
- Fase 2.2: dano reduz o damping lateral por 1 s + `apply_central_impulse`; Fase 2.3/2.4: Overdrive/zonas iônicas alteram o damping.

### Spline

`_ready` **sobrescreve** `track.curve` com `Curve3D` `(0,0,0) -> (0,0,track_length)`.  
`progress += _flight_speed*delta`, `_total_progress += _flight_speed*delta`, `progress` loop `track_length`, `_total_progress` contínuo.  
`_score=int(_total_progress)`, `Globals.score`, `Globals.score_changed.emit`.  
**`_loops` removido.** A spline é 1D (`Curve3D`); a grade 96×96 é de **faixas**, não de loops da spline.

---

## 4. Colisão

`_process` colisão contra grupo `obstacle`, filtra `_is_valid_obstacle`, `_handle_collision`, `break` 1/frame.  
Colisão comum **não reinicia**.  
Desde o teto de 120 u/s a checagem é **swept sphere**: `_sweep_sphere(prev, atual, centro, raio)` resolve a primeira raiz do segmento com a esfera e passa o ponto de contato ao `_handle_collision`. Sem isso, um avanço de ~2 u/frame atravessaria obstáculos de raio 0,6 sem dano.

`_handle_collision`:

```
total_radius=collision_radius+obs_radius
normal=(ship_pos-obs_pos).normalized()
penetration=total_radius-distance
separate ship + obstacle
m1=ship_body.mass()  // densidade * escala^3
m2=obs.body.mass()   // ou obs.mass no fallback
e=sqrt(ship_body.restitution * obs.body.restitution)
v_rel=ship_vel-obs_vel
v_rel_n=v_rel.dot(normal)
J=-(1+e)*v_rel_n / (1/m1+1/m2)
impulse=J*normal
impact_energy=0.5 * (m1*m2/(m1+m2)) * v_rel_n^2
ship._vel_x += clamp(impulse.x/m1, -max_impact_jolt, +max_impact_jolt)
ship._vel_y += clamp(impulse.y/m1, -max_impact_jolt, +max_impact_jolt)
contact_point = obs_pos + normal*obs_radius + offset_tangencial
obs.apply_impulse(-impulse, contact_point)  // 3ª Lei + torque
hull.apply_impact_torque(impulse, contact_point, m1)  // visual
_stun_timer=stun_duration
```

**Conservação do momento linear:** `m1*v1+m2*v2 = m1*v1'+m2*v2'`.  
**3ª Lei Newton:** `F12=-F21`, `J_ship=-J_obstacle`.  
`_stun_timer=1`, `_vel_x/_vel_y` amortecido.  
`_die("collision")` **não** usado.

### 4.1 Perímetro de letalidade 3D dinâmico

Volume esférico 3D que acompanha a nave: nave encostada na parede traseira, maior parte à frente.

- `C = ship_pos + Vector3(0, 0, lethal_radius - lethal_rear_margin)`
- `lethal = distance(obs_pos, C) <= lethal_radius` (com `lethal_hysteresis` para sair)
- Refresh no cruzamento de margem da faixa (`_lane_x/_lane_y` mudou) e refresh periódico leve (`LETHAL_REFRESH_INTERVAL=0.2s`) para entrada por fluxo Z.
- `_set_obstacle_lethal` usa `Obstacle.set_lethal_state()` para preservar emerge/fade.
- Meteoros (`kind=="meteor"`) excluídos.
- Economia: `_resolve_obstacle_collisions` aplica separação/impulso a todos os pares, mas só quebra (`_resolve_obstacle_break`) e gera flash quando os dois corpos são letais e já terminaram o emerge (`can_shatter`). Antes, pares fake eram pulados: os corpos chegavam ao perímetro pressionados e explodiam em massa ao virar letais.
- Spawn/remap usa o volume 3D; objetos fora viram fake/visuais.

### `Obstacle`

`extends MeshInstance3D`, `class_name Obstacle`, `mass`, `radius`, `velocity`, `body: BodyProperties`, `fragmented`, `sector`, `hibernated`, `lod_level`.
`_process` move por velocity **sem arrasto** (`drag_per_second=0`); `apply_impulse(impulse, point)` aplica `Δv=J/m` e torque em `TumbleIntegrator`. `rebuild_tumble()` recalcula inércia/omega também no reuso do pool (`_enter_tree()` só roda uma vez).
`_create_obstacle` clona um dos **48 templates pré-gerados** (6 tiers × `spawn_template_count=8`), com variação controlada por seed de template; quantidade/tamanho/forma das partes vêm do tier/template. `max_spawn_scale() = 2 × ship_body.scale` é o teto das faixas (nave 1,0 → 2,0) e fica exposto como `spawn_ranges.scale_ceiling`. Densidade base 7–14; monstro usa rigidez/restituição altas e `fragility=1e9`. O volume do corpo é de verdade **Σ tamanho³** das partes. Como os módulos são menores que 1 u³, `calibrate_part_volume()` normaliza **raio e densidade** por template (`radius = 0,6 × ∛(peças/Σtamanho³)`, `density ×= peças/Σtamanho³`), então raio de colisão, massa e inércia continuam os mesmos de antes (sonda: erro relativo 0 em 64 templates) — a densidade passa a ser a densidade efetiva do corpo (42–77 kg/u³), não a densidade do material (7–14). Corpos com **2–16 módulos** de 0,30–0,80 u.
- **Visual do aglomerado:** `_build_template_visual()` assa núcleo (`Aster_Small_1..6`) + módulos numa **única malha por template** (`_fuse_mesh`, `SurfaceTool`), com 4 estágios de dano (menos módulos; estágio repetido reusa a malha). As peças são pedidas em volume 1 e recebem `part_size` na transformação (o cache de `AsteroidModel` é reaproveitado); cada peça é **centrada pelo próprio AABB** (`_mesh_center`), porque os GLB não vêm centrados na origem. O aglomerado é então **centrado** e escalado para que a meia-extensão radial (maior eixo) seja o raio de colisão do tier na escala 1, então o desenho coincide com a hitbox. Tamanho de cada módulo = `obstacle_part_size_mean` (0,55 u) ± `obstacle_part_size_spread` (25%), clampado em 0,30–0,80, com forma sorteada por módulo; determinístico por template, cache `_spawn_template_visuals` (~0,12 s para as 64 primeiras malhas).
LOD visual: acima de `lod_distance=700 u` o nível muda, mas a malha não é trocada (massa/colisão intactas). Hibernação acima de `hibernation_distance=500 u`: tumble/deriva pausados, mas o fluxo em Z continua no controller. Corpos nascem com `begin_emerge()` (escala 0,12×→escala do corpo, alpha/emissão 0→1 em 3,5 s), atualizado pelo controller mesmo com `process` suspenso; a escala-base é capturada **antes** de `_finish_emerge()`, senão o corpo ficava em escala 1 (desenhado 3–6× menor que a hitbox).
`Debris` (3–7 por quebra, máximo 50 vivos): `BodyProperties` com `density × 0,5` da origem, velocidade reta e `TumbleIntegrator` sem damping; grupo `debris` (não `obstacle`), lifetime 8 s com fade alpha encolhendo nos últimos 1,5 s.

---

## 5. Collision meter

`_collision_meter` **0..100**, start 0.

- colisão **válida**: **+10**, clamp 100.
- Só válida se `v_rel·n < -collision_min_approach_speed` (default `1.0`) **e** o obstáculo não estiver em cooldown.
- `collision_damage_cooldown = 0.6 s` **por obstáculo** (`_collision_cooldowns[id]`). Contatos seguintes geram `COLLISION.contact_ignored` (TRACE, `reason=cooldown|separating`) sem dano, stun nem impulso — apenas separação geométrica.
- Sem aproximação real (nave já se afastando, `impulse=0`) não soma: era isso que transformava uma colisão em 10 golpes em ~0,17 s.
- Cooldowns decrescem em `_process`, são removidos no cull e limpos no `_restart`/`_clear_obstacles`.
- `_had_collision_this_frame=true`, `_collision_recovery_timer=0`, `_update_collision_recovery(delta)`.
- **sem colisão +3s:** `-2`, clamp 0.
- `_had_collision_this_frame` reset no `_process`.
- `_stun_timer` não bloqueia recovery.
- **`_die("collision_meter")` ao `>=100`** → único restart automático.
- `_restart` reseta `_collision_meter=0`, `_collision_recovery_timer=0`, `_had_collision_this_frame=false`, `_collision_cooldowns.clear()`.

---

## 6. Checkpoint (sem timer)

`_next_checkpoint=checkpoint_interval=100`. Não há countdown nem morte por timeout.

```
if _total_progress >= _next_checkpoint:
    _multiplier=min(_multiplier+1,5)
    _next_checkpoint += checkpoint_interval
    print("Checkpoint! multiplier x", _multiplier)
```

`GameServer` mantém `state.timer=0.0` apenas por compatibilidade de protocolo.

---

## 7. `_die` / `_restart`

```
func _die(cause):
    _alive=false
    print("Died: ", cause)
    Globals.player_died.emit()
    await create_timer(1.0).timeout
    _restart()
```

Causa atual: **`collision_meter`** (`void` e `timeout` removidos).  
`_process` returns if `!_alive`.  
`_restart` reseta `progress=0` (nave fixa), `_lane`, `_current/_target`, `_multiplier`, `_next_checkpoint`, `_total_progress`, ship, `_vel`, `_stun`, `_collision_meter`, `_collision_cooldowns`, `_alive`, `Globals.score`, além de zerar `_travel_distance`, voltar ao setor 0 com a mesma seed e renovar o fluxo no horizonte (`respawned_at_horizon`).
Sem wrap 0→100 e sem deslocamento relativo: os obstáculos antigos são dispensados e o fluxo recomeça no limiar distante, então a partida recomeça sem corpos colados na nave.

---

## 8. Spawn / culling por câmera

Obstáculos nascem por **raio da câmera** (`project_ray_origin` + `project_ray_normal`) cruzado com o plano `z = ship_z + offset` (a nave está fixa em `z=0`), cobrindo a tela toda (`spawn_screen_margin=0.03`). Todo corpo nasce no limiar do horizonte `spawn_horizon() = 1100 u + 4 s × velocidade`, com faixa de 120 u em Z; piso de segurança 750 u e teto no `far plane - 20 u` (1800−20).
**`is_position_in_frustum` não prova oclusão**; raycast não implementado.

### `_spawn_obstacles`

`_ready` `call_deferred("_spawn_obstacles")`; `_restart` **renova o fluxo no horizonte** (`respawned_at_horizon`).
`_clear_obstacles` filtra `is_instance_valid` e `not is_queued_for_deletion`.  
`_create_obstacle(pos)` clona um template, remonta módulos/massa/inércia, marca `lethal`, `grid_lane`, `sector`, LOD/hibernação e reaproveita o pool com `reset_for_pool()`. O nó do pool pode continuar filho de `Main` (escondido): `add_child()` só é chamado se ainda não houver pai, o que eliminou o erro `already has a parent` no jogo real.
`call_deferred` evita `add_child()` durante `_ready` busy.

### `_random_spawn_position(z_offset)`

Ponto aleatório na viewport (RNG do setor) → raio da câmera → interseção com `z = ship_z + offset`. O hit **não é clampado** em `lane_bounds()`: isso era o que achatava o spawn para o centro/fim da grade. Toro só no spawn: se o hit cai fora da grade, `_srandf()<0.5` remapeia X/Y com `_wrap_lane_coord()` (`fposmod(v+half, 2*half)-half`) e mantém o obstáculo letal; o resto fica no ponto do ray como `lethal=false`.
Fallback (sem câmera/viewport): caixa antiga em `lane_bounds()`, sempre letal.

### `_is_in_view(obs)`

**Única regra de remoção:** saiu do frustum → cull imediato. Sem hysteresis, sem keep box, sem regras de Z. Corpos culled entram em `_obstacle_pool` (escondidos, fora do grupo) em vez de `queue_free()`.
Considera o raio da esfera (6 offsets) para não sumir enquanto ainda está parcialmente visível.

`camera_follow.gd` define `far = view_distance = 600.0`: cobre o horizonte de spawn de até 580 u mais margem (o default do Godot é 4000, que nunca cullaria).

### Speed lines (estrelas esticadas)

`shaders/space_sky.gdshader` recebe `speed_lines` e `speed_line_stretch` (0..1) via `camera_follow.gd` a cada frame. O shader estica levemente o campo de estrelas na direção da velocidade. Controles ficam no Inspetor (material do céu).

## 8.1 Tombamento livre sem torque (Dzhanibekov)

`scripts/physics/tumble_integrator.gd` (RefCounted) integra as **equações de Euler** de um corpo rígido assimétrico com `inertia=(1, 2, 3,5)` via **RK4 com subpassos de 4 ms** (energia preservada). Sem torque externo e com **amortecimento angular zero**, `omega` gira nos três eixos indefinidamente. Como `I2` é o eixo intermediário, ele é instável: a inversão periódica de `sign(omega.y)` dispara `dzhanibekov_flip` (2 inversões em ~6 s no casco da nave).

- **Nave**: `Hull` (MeshInstance3D filho de `Ship`) recebe `ship_tumble.gd`. O nó `Ship`, a câmera e o controle **não giram** — `camera_follow.gd` continua usando `-Ship.basis.z`. A rotação é interpolada por `drift_factor` (ver seção "Transição de estabilização" abaixo), não mais por attitude hold binário.
- **Obstáculos**: `obstacle.gd` cria um `TumbleIntegrator` com `omega` aleatório dominante no eixo Y; a mesh virou `BoxMesh` assimétrica (`2,4 × 1,1 × 1,7 × radius`) para o giro ser visível. Colisão continua esférica (`radius`).
- Telemetria: `state.tumble` com `omega`, `omega_deg`, `flips` e `inertia`; cada obstáculo expõe `tumble` em `state.obstacles[]`. Canais `TUMBLE` no `VoidraLog`.

### Transição de estabilização (drift_factor)

`ship_tumble.gd` substituiu o attitude hold binário por uma interpolação contínua ancorada em `min_stable_speed` (0 = `speed * boost_speed_ratio` = **120 u/s**). A deriva **só é armada quando todo o controle ativo termina**: `rcs_active = boost OR input X/Y OR |vel_x/vel_y| > xy_motion_threshold=0,5 u/s`. Assim, a nave não tomba no cruzeiro inicial nem **enquanto se move em X/Y** — manobrar religa o RCS e desarma a deriva (`drift_disarmed` com `reason=xy_maneuver`). Para evitar flicker da mola, a rearmada exige `xy_settle_delay=0,25 s` parado. Logs `drift_armed`/`drift_disarmed` marcam o gatilho.

- `target_drift = 0` se não armado; armado, `max(clamp(1 - flight_speed / reference, 0, 1), release_drift_floor=0,05)` — o piso garante tremor imediato no instante em que o acelerador é solto. Suavizado com `drift_response=3,0` (recuperação mais rápida que a queda).
- **Estágio 1** (`drift<0,6`, >48 u/s): `damping≈4`, giro aleatório zero.
- **Estágio 2** (`0,6..0,88`, 48→12 u/s): eixo aleatório sorteado, `damping` cai para ~0,5, `omega` sobe para ~44°/s, `authority=1-drift` still ~0,1–0,4 — o jogador ainda aplica contra-torque com `control_torque` (controle pesado/escorregadio).
- **Estágio 3** (`drift≥0,88` ou `speed≤12`): `damping≈0`, `authority≈0` — tombamento livre sem torque, sem controle até acelerar.
- Ao acelerar: `damping` sobe para 3,9 em ~1,25 s, `omega` cai de ~55 para ~1,5°/s e `quaternion` volta à identidade (`slerp` com `straighten_response=3`) — endireitamento suave para o horizonte.
- `stabilizer_stage` loga cada mudança de estágio (só quando armado); `state.tumble` expõe `drift`, `damping`, `authority`, `stage`, `axis`, `reference_speed`, `drift_armed`, `rcs_active` e `lean_deg`.

### Inclinação visual para a direção de movimento

O casco (`Hull`) mantém o tombamento em um `Node3D` pivô separado, fora da árvore, e compõe `quaternion = lean_quat * tumble_pivot.quaternion` — a câmera, o `Ship` e a grade não são afetados. Com `_vel_x/_vel_y` vindos da propulsão de faixas:

- `yaw = clamp(-atan2(vx, flight_speed), ±max_lean_angle=0,35 rad)` → nariz (−Z local) aponta para +X quando a nave se move à direita.
- `pitch = clamp(atan2(vy, flight_speed), ±0,35 rad)` → nariz aponta para +Y quando a nave sobe.
- Ambos são multiplicados por `authority²` (some suavemente à deriva) e suavizados com `lean_response=6/s`. Medido: RIGHT → yaw −13,2°, UP → pitch +19,3°, câmera fixa em `(0,-0,18,0,98)`.
`_despawn_old_obstacles(_delta)` roda antes de `_maintain_obstacle_count`: `visible=false`, `set_process(false)`, `set_physics_process(false)`, `queue_free`.

### `_maintain_obstacle_count`

Conta válidos com `ship_z < p.z <= ship_z + obstacle_spawn_ahead`, onde `ship_z = progress` (wrapped).  
Reposição até `obstacle_count` via `_random_spawn_position`. A 120 u/s o horizonte é 240 u; com o toro parcial, ~50–60% dos 32 obstáculos são letais e o resto preenche a tela como decor. `toroidal_lane(pos)` converte qualquer posição em índice `0..35` de X/Y para telemetria; decor é ignorado em `_sweep_sphere`. Smoke test headless com a nave na borda: 32 à frente, `x` de ~−340 a ~+190, NDC cobrindo quase toda a viewport, 15–18 letais, estável após wraps.

### Wrap do path (sem reset visual)

`progress` é wrapped em `track_length` (100); a origem da varredura `_prev_ship_pos` também é deslocada em 100 u para não criar um segmento falso no wrap. Antes, só `progress` voltava a 0: câmera/nave em `z≈0`, obstáculos em `z≈100..160`, fora do `far` → todos cullados e renascidos de uma vez ("piscada" a cada volta).

Agora o wrap desloca cada obstáculo válido em `obs.global_position.z -= track_length` — **o mesmo delta subtraído de `progress`** — preservando distâncias relativas à nave/câmera. Log INFO `SPAWN.track_wrapped` com `wrapped`, `progress`, `obstacles_shifted`, `flow:"preserved"`. Não há `obstacles_cleared`/`obstacles_spawned` no wrap; apenas culls individuais quando cada obstáculo realmente sai do frustum.

Validação headless: `track_wrapped {"obstacles_shifted":9}` em 8,185 s; nenhum clear/respawn em massa depois.

---

## 9. Input / IA

`input_manager.gd` autoload. `move_left/right/up/down`, `_lane`. **Tab `ai_toggle`.** IA dentro do jogo verde; jogador vermelho.  
`scripts/ai/ai_controller.gd`.  
**GameServer TCP `127.0.0.1:7777`, JSON newline:** `state`, `move_*`, `play`, `stop`, `ping`, `ai_toggle`, `logs`, `log_config`, `log_stats`, `log_clear`.  
`play` restart (preserva o fluxo de obstáculos).  
**`_collision_meter` não está no `state` TCP**; `state.logs` traz `level`, `buffered`, `path`.  
Logs estruturados centralizados — ver §12.

---

## 10. Runtime

`Globals` autoload `res://globals.gd`: `score`, `time_left`, `score_changed`, `player_died`.  
`GameServer`. `_process`.  
Godot `--headless`, `--quit`, `--check-only`, `--script`, `DISPLAY=:0`.  
**Não usar `--script` para `VehicleController` sem carregar autoload `Globals`.**  
`Parent node is busy...` mitigado `call_deferred` + filtros.  
RID leaks headless não tratados.

---

## 11. Testes / status

- `call_deferred`, `safe_to_free`, frustum, `queue_free`, `_maintain` aplicados.
- Anterior full headless + 3min sem `SCRIPT ERROR`/`add_child`, **com void**.
- `_collision_meter` 0..100 observado +10 →100.
- **Recuperação -2/3s não verificada em runtime**; teste `--script` targeted falhou `Globals` autoload.
- **Remoção void aplicada, não testada.**
- **Sem checkpoint observado** no teste anterior.
- Visual check feito via captura da sessão GUI (ver §16).
- Grade **36x36 aplicada** e validada (ver abaixo; 24x24 e 12x12 ficaram como histórico).
- Testes documentados nas seções abaixo.

### Validação do modo híbrido (2026-11-28)

- `--editor --quit` limpo: classes globais `VoidraFlightHub`, `AircraftModule`,
  `AircraftModuleSpatial`, `AircraftModule_Engine` e `AircraftModule_Steering`
  registradas; nenhum autoload falhou.
- Headless em `main.tscn`: `flight_hub_ready`, `vehicle_ready flight_hub=true`,
  8 obstáculos iniciais, zero `SCRIPT ERROR`/`ERROR:`.
- Harness temporário (removido após o teste):
  `TEST_RESULT first=10.0 repeat=10.0 separating=10.0` → `TEST_PASS`;
  `WRAP_RESULT shifted=3 of=3` → `WRAP_PASS`. O log de colisão mostrou
  `velocities=[[0,0,12],[-10,0,0]]` e `engine_power=0.55`, confirmando que o
  cálculo usa `_flight_speed` e que o stun corta a potência.
- TCP 7777 `state` → `flight={"axes":[0,0],"power":1.0,"speed":12.0,"thrust":1.0}`;
  burst de `move_left` mudou `lane_x` 1→0 sem erros.
- Sessão contínua headless ~22 s com IA: 2 `track_wrapped` com
  `obstacles_shifted` 9 e 8, 1 `obstacles_spawned` inicial, zero erros. O culling
  por frustum segue ativo (eventos em nível DEBUG, ocultos no default INFO).

### Validação da grade 12x12 (histórico, 2026-11-28)

- `--editor --quit` limpo após as edições; `vehicle_ready` reporta
  `grid=[12,12]`, `lane_bounds=[36,24]`, `lane_spacing=[6,4]`.
- TCP 7777: `state` expõe `grid=[12,12]`; `play` reinicia na faixa `(5,5)` e
  um `move_left` leva a faixa a `(4,5)`, com `ship.x` convergindo para -9.
- Harness temporário (removido): tecla `move_left` pressionada por 1 s levou
  `(5,5)` → `(0,5)` (limite) com `ship.x=-24.95`, confirmando a repetição
  de ~10 faixas/s; após soltar, a nave estabilizou em `x≈-32` (alvo -33).
- IA em TRACE: `ai_frame` com `grid=[12,12]`, `current=(5,5)`, `best=(5,5)` e
  `candidates=144` — todas as faixas são avaliadas. A sessão GUI anterior
  registrou colisão real em `x≈-27` com `engine_power=0.55`, 4 `track_wrapped`
  preservando 8 obstáculos e zero `SCRIPT ERROR`.
- Headless contínuo ~24 s: 2 wraps (8 obstáculos deslocados), 1 spawn inicial,
  nenhum `SCRIPT ERROR`/`ERROR:`; os temporários `.test_repeat.*` foram removidos.

### Validação histórica da grade 24x24 (2026-11-28)

- `--editor --quit` limpo; `vehicle_ready` com `grid=[24,24]`,
  `lane_bounds=[72,48]`, `lane_spacing=[6,4]`.
- TCP 7777: `state` → `grid=[24,24]`, faixa inicial `(11,11)`; `play` reinicia
  em `(11,11)`; um `move_left` leva a `(10,11)` com `ship.x → -9,0`.
- Harness temporário (removido): `move_left` pressionado por 2,5 s levou
  `(11,11)` → `(0,11)` com `ship.x=-68,12` (alvo -69), confirmando a travessia
  completa da grade mantendo a tecla.
- IA em TRACE: `ai_frame` com `grid=[24,24]`, `candidates=576` e decisão de
  voltar à faixa central após o `move_left` manual.
- Headless contínuo ~24 s: 2 `track_wrapped` (8 obstáculos deslocados cada),
  1 spawn inicial, zero `SCRIPT ERROR`/`ERROR:`.
- IA esparsa: `ai_frame` com `evaluation="sparse"` e `candidate_count=20` na
  grade 24x24; override temporário para 96x96 (9216 faixas) manteve
  `candidate_count=8` com 16 obstáculos. Harness removido.

### Validação histórica da grade 36x36 (2026-11-28)

- `--editor --quit` limpo. `vehicle_ready` e `state` reportam `grid=[36,36]`,
  `lane=(17,17)`, `lane_bounds=[108,72]`, `spacing=[6,4]`.
- Harness temporário (removido): `get_grid_size()=(36,36)`; IA sincronizada com
  `grid=(36,36)` e `center=(17.5,17.5)`; um `move_left` leva `(17,17)→(16,17)`
  com `ship.x=-9,0`.
- Spawn por frustum preservado: 32 obstáculos, `grid_lane.x` dentro de `0..35`,
  `x` de ~−246 a ~+226. Como a área navegável cresceu (±108/±72), mais rays
  caem dentro dela: 26–29 obstáculos letais por run (antes 15–18 com ±72/±48).
- Defaults do TCP (`lane_x/lane_y=17`, `grid=[36,36]`) e fallbacks da IA
  atualizados para não divergirem antes da primeira sincronização.

### Validação da área navegável ×3 (2026-11-28)

- Espaçamento base 6×4 → **18×12**, mantendo a grade 36×36: `lane_bounds` passou
  de `±108/±72` para **±324/±216** (cada eixo ×3; área ×9). A navegação em X/Y
  e a região letal do spawn (`_is_lethal_position`) usam os mesmos bounds.
- Harness temporário (removido): `spacing=(18,12)`, `step_s=1,50` (X) e `1,00`
  (Y) no cruzeiro; IA sincronizada com `spacing=(18,12)`; um `move_left` leva
  `(17,17)→(16,17)` com `ship.x≈−22,3` em assentamento; 17 s de repetição chegam
  à faixa 4 (`x≈−238`) sem sair do clamp.
- **Spawn:** 32/32 obstáculos letais em ambos os runs (`grid_lane.x` 3..28 e
  9..26). Com bounds ±324/±216 o frustum de spawn inteiro cai dentro da região
  letal, então o decor amarelo não aparece mais nessa configuração.
- `--editor --quit` limpo; harness removido.

### Validação da física de impacto arcade (2026-11-28)

- `--editor --quit` limpo; harness temporário (removido) com obstáculo forçado
  a 4 u à frente da nave a ~120 u/s.
- Corpo comum (m=10 kg, `fragility=1000`): `approach=-119,79`, `e=0,52`,
  `impact_energy=35875`, 4–6 estilhaços, `shake=0,72`, obstáculo fragmentado.
- Asteroide gigante (m=1408 kg, rigidez 0,98): `impact_energy=71196`,
  `break_energy=9,8e8`, **0 fragmentos**, `velocity_after=+1,29 u/s` (contra
  ~120 u/s da nave). Correção aplicada: impulso só no golpe válido — antes o
  contato repetido no cooldown acumulava ~20 u/s no gigante.
- Jolt lateral da nave limitado a `max_impact_jolt=30`; câmera com shake
  posicional e rotação inalterada (`yaw=-3,141593` antes/depois), horizonte firme.
- TCP `state.physics` expõe `ship_body`, `max_impact_jolt`, `last_impact` e
  `spawn_ranges`; cada obstáculo expõe `body`, `velocity` e `tumble`.
  `state.grid=[36,36]`.

### Validação das faixas de spawn (2026-11-28)

- Harness temporário (removido): 200 spawns com os defaults deram escala
  0,70–3,92, densidade 7,01–22,0, massa 2,84–1323 kg e ~7–8% de gigantes.
- Com `scale=[2,2,5]`, `density=[30,40]` e `giant_chance=0`, 50 spawns
  ficaram em escala 2,00–2,49 e densidade 30,15–39,93 — nenhum valor fora
  das faixas configuradas.
- Teste de clamp: min/max invertidos e fora do limite viraram
  `scale=[0,2,6]`, `density=[0,1,100]`, `giant_chance=1`.
- `--editor --quit` limpo; TCP `state.physics.spawn_ranges` confere com os
  defaults; 32 obstáculos spawnados normalmente.
- Aceleração/frenagem (harness removido): com curva exponencial por tempo,
  `boost` leva 12 → 81,89 u/s em 0,10 s, 114,91 em 0,30 s, 119,76 em 0,60 s
  e 120,00 em 1,00 s. TCP `state.flight` expõe `accel_time`/`brake_time` e
  `boost_speed_ratio=10.0`; headless com boost contínuo e 3 wraps, zero erros.
- Câmera com lag/FOV (harness removido): boost 75,00 → 77,70 / 80,68 /
  82,31 / 82,86° em 0,1 / 0,3 / 0,6 / 1,0 s (lag Z 0,69 / 1,27 / 1,46 /
  1,50 m); soltar volta a 75,69° com lag 0,04 m em 0,6 s; freio chega a
  70,50° e −0,49 m em 0,6 s; stun de 1 s reproduz a curva de freio. FOV nunca
  passa de 83°/70° e o deslocamento é clampado em 1,5/0,5 m.
- Manobra = propulsão (harness removido): cruzeiro `12,00 / 12,00 u/s`
  (propulsão/lateral); boost `119,96 / 120,00 u/s`. Após soltar no boost, a
  nave estabilizou em `x=45,15` com alvo `45,00` e vel residual `−1,16 u/s`
  em 0,5 s. `lane_switch_speed`, `lane_repeat_delay` e `lane_repeat_interval`
  foram removidos: tudo deriva de `_flight_speed`.

---

## 12. Sistema de logs (VoidraLog)

Autoload **`VoidraLog`** = `res://scripts/debug/voidra_logger.gd` (carregado **antes** de `Globals`, `InputManager` e `GameServer`).  
Nome não pode ser `Logger`: é classe nativa do Godot 4.7 e o autoload é ignorado.

### Canais

- **Console:** `print` / `push_warning` / `push_error` conforme nível.
- **Arquivo:** `user://voidra/logs/voidra-<timestamp>.log`, uma sessão por execução; flush a cada 16 linhas e no fechamento. Caminho absoluto em `state.logs.path` / `log_stats`.
- **Ring buffer:** 1500 entradas (configurável via `max_entries`), consultável por TCP sem reiniciar.

### Níveis e filtro

`TRACE < DEBUG < INFO < WARN < ERROR`. Default `INFO`: eventos discretos sempre visíveis.  
TRACE (frame a frame: posição, velocidade, raios de spawn, frustum, `InputEvent` bruto, decisões da IA, tráfego TCP bruto) é **desligado por default** e ligado sob demanda.  
Filtro por categoria (exact match, CSV) é aplicado **na gravação**, não na consulta. `logs` também filtra na consulta.

Categorias: `LOGGER`, `GLOBALS`, `INPUT`, `VEHICLE`, `SPAWN`, `OBSTACLE`, `COLLISION`, `CHECKPOINT`, `AI`, `CAMERA`, `NETWORK`.

### API GDScript

```
VoidraLog.trace/debug/info/warn/error(category, event, data := {})
VoidraLog.log_event(level, category, event, data := {})
VoidraLog.recent(n, level := "", category := "")
VoidraLog.stats() / config() / clear() / entry_count()
VoidraLog.set_level("TRACE"|"DEBUG"|"INFO"|"WARN"|"ERROR")
VoidraLog.set_filter("AI,INPUT")  # "" ou ALL limpa
VoidraLog.set_console(bool) / set_file(bool)
```

Dados são normalizados antes do JSON (`Vector2/3/4`, `Color`, `Node` → path, arrays/dicts recursivos).

### Comandos TCP

```
{"cmd":"logs","n":50,"level":"TRACE","category":"AI"}  -> {ok, logs:[...], stats:{...}}
{"cmd":"log_config","level":"TRACE"}                   -> {ok, changed, config}
{"cmd":"log_config","trace":true}                      -> liga TRACE (false volta a INFO)
{"cmd":"log_config","filter":"AI,INPUT"}               -> filtra categorias na gravação
{"cmd":"log_config","console":false,"file":true}       -> ajusta destinos
{"cmd":"log_stats"}                                    -> {ok, stats}  # contadores por categoria.evento
{"cmd":"log_clear"}                                    -> limpa ring e contadores
```

`state` também reporta `logs.level`, `logs.buffered`, `logs.path`.

### Cobertura instrumentada

- `globals.gd`: sinais `score_changed` (TRACE), `player_died` (WARN), `checkpoint_reached` (INFO).
- `input_manager.gd`: ações registradas e bindings, todo `InputEvent` (TRACE), quadrante mouse/toque e liberação de ações.
- `vehicle_controller.gd`: ready, spacing, spawn/cull/replenish de obstáculos, wrap do path com deslocamento dos obstáculos, frame, input de faixa, checkpoint, colisão com momento/impulso/massa/velocidades, `contact_ignored`/cooldowns, recuperação do meter, morte e restart.
- `ai_controller.gd`: ready/toggle, decisão com scores esparsos (TRACE), mudança de decisão, ações simuladas, cor da nave.
- `camera_follow.gd`: ready e frame (posição/forward/far, `fov`, `z_lag` e flags `boost`/`brake`/`stun`).
- `obstacle.gd`: `enter_tree`/`exit_tree` (ciclo de vida), movimento por velocidade, impulso recebido.
- `game_server.gd`: listen, conexão/desconexão, JSON bruto, comando, resposta (bytes), shutdown.
- `obstacle_spawner.gd`: ready e criação de cada obstáculo (elemento legado, fora da cena principal).

### Validação

Headless 30s sem `SCRIPT ERROR`. Via TCP: `log_config TRACE` gerou `vehicle_frame`/`camera_frame`/`signal_score_changed`; filtro `AI,INPUT` e `log_clear` funcionaram; arquivo de sessão com 75 KB e linhas íntegras.

Regressão pós-correção: `track_wrapped` com 9 obstáculos deslocados e zero `obstacles_cleared`/`obstacles_spawned` no wrap; teste headless de colisão (cena `main.tscn`, `vehicle.set_process(false)`) produziu `first=10 repeat=10 separating=10`, com `contact_ignored` `reason=cooldown` e `reason=separating`.

---

## 13. Voo híbrido (Simplified Flight Simulation)

Adotado em 2026-11-28: **propulsão/inércia via subset do addon MIT**, sem
substituir `PathFollow3D`, a grade 24×24, o spawn por frustum nem o collision
meter já validado.

- `addons/simplified_flightsim/`: subset vendido de v1.0.1 — `base_module.gd`,
  `base_module_spatial.gd`, `Engine.gd`, `Steering.gd`, `LICENSE` e `NOTICE.md`.
  O nó `Aircraft` original **não** foi copiado; `Engine.gd` só ganhou proteção
  contra `AudioStream` nulo (o Voidra não usa áudio de motor).
- `scripts/flight/voidra_flight_hub.gd`: `Node3D` filho de `Track/Follower`,
  com `rotation.y = PI` para converter o `-Z` do addon no `+Z` da pista.
  Os módulos `FlightEngine`/`FlightSteering` são **nós da `scenes/main.tscn`**
  (o hub só os referencia por `%FlightEngine`/`%FlightSteering`; não há
  `preload`+`new()`). O hub cobre o contrato do addon (`setup(self)`,
  `is_engine_working`, `engine_set_power`), chama `process_physic_frame` na ordem
  exigida e converte a força do motor em `thrust_ratio()` (0..1).
- `Engine.FuelRate=0` e `Steering.SteeringType=1` (`THRUSTED`), ambos no
  Inspector. `UsesEnergy` fica **true**: o `_ready()` do `Engine.gd` do addon
  reatribui `UsesEnergy = true`/`EnergyType = "fuel"` sempre, então o valor do
  `.tscn` é redundante e um `false` no Inspector seria sobrescrito. O consumo é
  neutralizado por `FuelRate=0` e por `request_energy()` do hub, que devolve
  sempre `true` (propulsão ilimitada).
- `VehicleController` usa `_flight_speed` com curva exponencial por tempo;
  `ship_vel` no cálculo de colisão usa `_flight_speed`, não `speed`.
- Speed alvo: `speed * (min_ratio + (speed_ratio - min_ratio) * power)`; `speed_ratio=1` no cruzeiro/freio e `10.0` com Shift (até 120 u/s). Potência alvo: `cruise_power=1`, `brake_power=0` com Ctrl (mínimo 4,2 u/s); potência é aplicada direto e a velocidade segue **curva exponencial única** `v += (alvo - v) * (1 - exp(-3*delta/T))`, com `T=accel_time=0,30 s` na subida e `T=brake_time=0,45 s` na descida (~95% da mudança em T). O antigo `thrust_response=3/s` foi removido do host do addon para não haver lag duplo.
- **Inércia ao soltar (sem freio):** `coasting = not boost and not brake and stun<=0 and v>speed`; `T = brake_time + ((v-speed)/speed) * coast_time_per_ratio`. Com `coast_time_per_ratio=1,20`, 120 u/s leva ~5 s para assentar em 12 u/s (era ~2 s com 0,30); Ctrl/freio mantém `T=0,45 s` fixo. Medido: 120→91→63→37→15→12 u/s em 5 s.
- A/D/W/S continuam escolhendo faixa; enquanto pressionados alimentam
  `Steering.set_y()`/`set_x()`. A transição deixou de ser `lerp` rígido e passou
  a mola/amortecedor (`lane_spring=90`, `lane_damping=16`) com ganho
  `0.5 + 0.5*|axis|`: há inércia lateral/vertical sem abandonar a grade 24×24.
- Colisão válida reduz a potência para `0.55` durante o stun e recupera para
  `1.0`; `engine_power` aparece no log `COLLISION.ship_obstacle_collision`. Com
  boost a 120 u/s, um impacto registrado teve `approach_speed=-118,16` e o
  `_flight_speed` caiu para ~19,7 u/s em 0,35 s de stun.
- `state.flight` no TCP expõe `speed`, `power`, `thrust`, `axes`, `accel_time`,
  `brake_time` e `boost_speed_ratio`;
  `VEHICLE.vehicle_frame` (TRACE) inclui os mesmos campos.
- IA e `InputManager` intactos: `Input.action_press` da IA alimenta os eixos
  do módulo Steering da mesma forma que o teclado.
- Culling por frustum, wrap com deslocamento dos obstáculos, cooldown de dano e
  limiar de aproximação **permanecem inalterados**.

---

## 14. Escalabilidade da grade

A grade atual é **96×96** (9216 faixas), mas o custo por frame **não depende dela**:

- `grid_columns`/`grid_rows` são `@export` em `vehicle_controller.gd`; centro, offsets e
  `lane_bounds()` são derivados deles, sem constantes espalhadas.
- A IA percorria `grid.x * grid.y` faixas por frame. Agora usa avaliação **esparsa**:
  centros (até 4), faixa atual, 4 rotas de escape e a vizinhança (`lane_neighborhood=2`)
  de cada obstáculo próximo. O Dictionary `_scores` é reaproveitado com `.clear()`.
- Complexidade por frame: **O(obstáculos × 25 + candidatos)**, com candidatos
  tipicamente ~20 — antes O(faixas × obstáculos) e com alocação de centenas de entradas.
- Nenhum outro sistema itera a grade: spawn/cull/colisão/wrap percorrem só obstáculos,
  e `state`/logs reportam a grade de forma constant-time.
- Validação: com override temporário para **96x96** (9216 faixas) e 16 obstáculos,
  `ai_frame` reportou `candidate_count=8`, `evaluation=sparse`, zero erros.

Para expandir depois: alterar os `@export grid_columns`/`grid_rows` (ou o valor no
`main.tscn`) e, se desejar, `lane_neighborhood` da IA. Não é necessário tocar na
lógica de decisão, spawn, colisão ou culling.

---

## 16. Céu procedural (space_sky)

- Shader ativo: `res://shaders/space_sky.gdshader` (`shader_type sky`), sem texturas, custo GPU baixo.
- Aplicado em `res://scenes/world/environment.tres` como `Sky` + `ShaderMaterial` (usado pelo `WorldEnvironment` da `main.tscn`), `background_mode=2`.
- Controles na engine (Inspetor): `sky_color`, `star_density`, `star_brightness`, `star_threshold`, `star_size`, `speed_lines`, `speed_line_stretch`.
- `camera_follow.gd` atualiza `speed_lines`/`speed_line_stretch` conforme velocidade (efeito de velocidade no céu).
- Observação: referências antigas ao `SkyStar.gdshader`/`assets/sky/` são histórico; o shader atual é o `space_sky.gdshader`.

---

## 17. Arquivos

- `scripts/vehicle/vehicle_controller.gd`
- `scripts/flight/voidra_flight_hub.gd`
- `addons/simplified_flightsim/` (subset MIT, ver `NOTICE.md`)
- `assets/sky/` (shader de céu CC0, ver `NOTICE.md`)
- `scripts/gameplay/obstacle.gd`
- `scripts/camera/camera_follow.gd`
- `scripts/ai/ai_controller.gd`
- `scripts/input/input_manager.gd`
- `scripts/network/game_server.gd`
- `scenes/main.tscn`
- `globals.gd`
- `GDD-VOIDRA.md`
- `MEMORIA-PROJETO.md`

---

## 17. Spawns e aglutinamento procedural (v1 / v2)

Conceito do usuário integrado no GDD com adaptações ao projeto (grade real 96×96,
checkpoint sem portal; combate à distância já existe na v2). Resumo técnico:

- **v1 (implementado):** escala/densidade aleatórias em faixas `@export min/max`
  (`_clamp_spawn_ranges()`), 8% de gigantes; `velocity` sem arrasto +
  `TumbleIntegrator` sem damping; estilhaços com lifetime 8 s; spawn mínimo
  40 u à frente.
- **Aglutinamento 1–7 (implementado):** `BodyProperties.parts` entra em
  `mass() = densidade × escala³ × partes`, `collision_radius() = 0,6 × escala ×
  partes^(1/3)` e `inertia_tensor() = (1,2,3,5) × escala² × partes^(2/3)`.
  `obstacle.gd` acopla `parts-1` satélites (`add_module()`, `BoxMesh` menor com
  sobreposição) e divide o `omega` inicial pela inércia — um megabloco de 7
  partes gira ~3,7× mais devagar. `giant_parts=1..3`, `parts=1..7`; todos os
  valores em `state.physics.spawn_ranges` e `body.parts`/`body.inertia` por
  obstáculo.
- **Desmembramento (implementado):** impacto com energia > 20% do
  `break_energy()` arranca um módulo (`detach_module()`): `parts--`, massa/raio
  recalculados e o satélite vira detrito com `setup(body, vel, omega)` herdando
  a velocidade do corpo. `last_impact` expõe `detached`; `obstacle_id` e o
  cooldown preservados. Fragmentação total continua em `break_energy()`.
- **v2 (implementada em 2026-11-29):** desmembramento por tiro ainda depende de
  combate; geração por setor com seed estável (`spawn_sector_size=100 u`),
  48 templates pré-gerados (6 tiers × 8), ativação por vizinhança com hibernação (>500 u),
  LOD visual (>700 u), zona de segurança de 750 u e fade alpha dos estilhaços.
- Não há mais wrap da spline (`progress -= 100`): a nave fica fixa em `z=0` e o
  fluxo de obstáculos desce em Z. O toro X/Y serve só ao spawn e à telemetria
  (`toroidal_lane`), nunca à nave, que permanece clampada.

### Validação do aglutinamento (2026-11-29)

- Harness temporário (removido): 100 spawns com os defaults → `parts=1..7`,
  nenhum corpo com contagem de módulos divergente, massa 7,9–352,1 kg
  (1 parte ≈ 8 kg vs. 7 partes ≈ 352 kg).
- Impacto em corpo de 5 módulos com `fragility=20000` (rigidez alta evita
  fragmentação total): `approach_speed=-119,79`, `impact_energy=59789`,
  `detached=1`, `fragments=0`; antes `parts=5/modules=4/mass=50`,
  depois `parts=4/modules=3/mass=40` e 1 detrito criado.
- TCP: `spawn_ranges.parts=[1,7]`, `giant_parts=[1,3]`, 32 obstáculos com
  `parts` 1..7 e `inertia` presente por corpo. `--editor --quit` limpo.

### Teto de escala dos spawns (2026-11-29, revisado no pacote final)

- Faixa normal **0,5–2,0** e gigantes **2,0–2,0**: nenhum corpo passa de
  **2× a escala da nave** (o teto 3× desta seção foi revertido a pedido).
- `max_spawn_scale()` deriva o teto de `ship_body.scale` (1,0 → 2,0;
  nave com escala 2 → 4,0) e `_clamp_spawn_ranges()` aplica o teto às duas
  faixas. `spawn_ranges.scale_ceiling` vai no TCP para o futuro radar.
- Os 16 templates respeitam o teto; a validação final no jogo real confirmou
  `scale=[0.5,2.0]`, `scale_ceiling=2.0`, `giant_scale=[2.0,2.0]` e scan limpo.

---

## 18. Repulsão recíproca e colisão entre spawns (2026-11-29)

- `collision_power` 0,55 → **0,0**: durante o `stun_duration` o motor é
  cortado, o acelerador é ignorado e a velocidade tende ao piso
  `min_speed_ratio × speed = 4,2 u/s` (não há aceleração). Ao fim do stun
  a potência volta ao comando do jogador.
- Recuo no eixo da spline: `forward_recoil = clamp(J.z/m1,
  -_flight_speed × collision_speed_loss_ratio, 0)` e
  `_flight_speed = max(0, _flight_speed + forward_recoil)`. O obstáculo
  recebe `-J`, então nave e colisor se repelem em sentidos opostos. O recuo
  é só velocidade — câmera/horizonte continuam fixos.
- `_resolve_obstacle_collisions()` roda por par (32² / 2 pares por frame),
  com normal `b→a`, restituição efetiva de `BodyProperties`, impulso
  `J = -(1+e)·vn/(1/ma+1/mb)`, torque no ponto de contato, separação
  ponderada pela massa e cooldown por par (`collision_damage_cooldown`).
  Depois usa `_resolve_obstacle_break()` — a **mesma** cadeia de
  desmembramento/fragmentação da colisão nave↔obstáculo. A cadeia emerge
  porque cada corpo sai com nova velocidade e pode atingir o próximo.
- `obstacle_drift_speed=1,5`: todo spawn nasce com deriva leve sem arrasto
  (antes `velocity=0`), dando movimento relativo para as colisões.
- Telemetria: `last_impact.forward_recoil/speed_after/engine_power` e
  `state.physics.last_obstacle_collision` (ids, massas, restituição,
  energia, impulso, destacados/fragmentos).

### Validação (harness temporário removido)

- Nave a **119,74 u/s** bate em corpo de 10 kg: `forward_recoil=-93,26`,
  `speed_after=26,53` (medido 9,05 u/s no frame seguinte), obstáculo
  `velocity.z=+93,27`; `engine_power=0` no stun e `1,0` depois;
  `cam.rotation.y=0` antes e depois.
- Par 2 kg × 8 kg, `vn=-5`, `e=0,5`: `J=12`, velocidades finais
  `a.x=-1` e `b.x=+1,5` (impulsos iguais e opostos, proporcionais a 1/m).
  Segundo contato no mesmo par não acumula impulso (cooldown).
- Cadeia A→B→C (10 u/s em A): velocidades finais `2,5 / 1,875 / 5,625`;
  C foi atingido sem contato direto com A.
- Desmembramento: dois corpos de 3 módulos → ambos `parts 3→2`,
  `modules 2→1`, 2 detritos, `detached=2`, `fragments=0`.
- Caminho automático (sem chamar o resolvedor na mão): nave empurra um
  obstáculo contra o outro e `last_obstacle_collision` registra
  `approach_speed=-2,6`, `energy=32,79`, `impulse=37,71`.
- TCP com 32 obstáculos: 32/32 com deriva, `collision_power=0`, sem erros;
  `--editor --quit` limpo.

---

## 19. Spawns convergentes e validação no jogo real (2026-11-29)

Harness headless com piloto scriptado não produziu colisões em 42 s: com
32 corpos espalhados por ±324/±216 e deriva de 1,5 u/s, o espaço entre spawns
é grande demais. A cadeia existia no código, mas quase nunca era acionada.

- `_spawn_cluster(z_offset)` nasce em `cluster_chance=0,30` dos spawns
  (iniciais e reposições): uma âncora segue o eixo a
  `cluster_closing_speed × 0,35` e 1–2 satélites vêm em sentido oposto a
  `cluster_closing_speed=2,5 u/s`, separados por `cluster_gap=4..8 u`.
- `_create_obstacle(pos, forced_velocity)` recebe a velocidade do cluster;
  os demais continuam com deriva aleatória sem arrasto. A contagem de 32
  obstáculos é preservada (cluster conta como 2–3 corpos).
- Telemetria: `SPAWN.cluster_spawned` (DEBUG) e
  `physics.spawn_ranges.cluster_chance/size/closing_speed`.

### Validação jogando a cena real (janela Godot + teclas X11, TCP 7777)

- 42 s com Shift segurado na direção dos spawns: **174 colisões entre
  obstáculos** e **2 impactos da nave**, sem `SCRIPT ERROR`/`ERROR`.
- Impacto 1: 88,3 u/s → `engine_power=0`, `forward_recoil=-31,7`,
  `speed_after=88,3`, obstáculo a +31,7 u/s no sentido oposto.
  Impacto 2: 120 u/s → `speed_after=18,0`, `forward_recoil=-102,0`,
  `engine_power=0` no stun e `1,0` quando o controle volta.
- Cadeia entre spawns observada em pares distintos rebatendo no mesmo corpo
  (ex.: `ids [96385108089, 96687097708]` em 4 momentos; em seguida
  `96687097708` bate em `97056196707`), com `detached` e `fragments` na
  telemetria — o mesmo `_resolve_obstacle_break()` da colisão com a nave.
- Contadores do `VoidraLog` da sessão: `SPAWN.cluster_spawned=566`,
  `COLLISION.obstacle_obstacle_collision=484`,
  `OBSTACLE.obstacle_impulse=970`, `COLLISION.fragmentation=102`,
  `COLLISION.ship_obstacle_collision=2`.

---

## 20. Ricochete reforçado e estabilidade do giro (2026-11-29)

- Novo parâmetro `ricochet_lateral_cap=60 u/s` (antes o teto lateral era
  `max_impact_jolt=30`). `max_impact_jolt` continua como legado/fallback se o
  novo valor for 0.
- O impulso normal é convertido em `ideal_delta = J / m1` (reflexão
  `v' = v - (1+e)·(v_rel·n)·n·m2/(m1+m2)`). Os componentes X/Y são mantidos
  até `ricochet_lateral_cap`; em Z a nave **nunca** accelera com o impacto
  (`forward_recoil <= 0`, teto de 85% da velocidade). `Ship`/câmera não giram.
- Telemetria nova em `last_impact`: `ricochet_ideal`, `ricochet_applied`,
  `ricochet_lateral_speed`, `ricochet_lateral_cap`; o mesmo no evento
  `COLLISION.ship_obstacle_collision`. TCP expõe
  `physics.ricochet_lateral_cap`.
- `TumbleIntegrator.max_angular_speed=30 rad/s` limita `omega` após o RK4 e
  `rotate_by_omega()` descarta eixos não finitos — clusters com impulso ~3000
  N·s chegavam a `omega≈835 rad/s` e o Godot reclamava de eixo zero
  (`Basis.set_axis_angle`).

### Validação jogando a cena real

- Sessão 1 (55 s, teclas reais): impacto com `e=0,48`,
  `ricochet_ideal=[27,3, -85,7, -20,1]`,
  `ricochet_applied=[-39,0, -60,0, -102,0]` — desvio lateral **71,6 u/s**
  com teto 60 por eixo, motor 0 no stun; segundo impacto com
  `ricochet_lateral=69,5 u/s`.
- Sessão 2 (integrador corrigido): impacto com `ricochet_lateral=19,5 u/s`,
  `forward=0` (contato pela traseira, `ideal.z` positivo não é aplicado),
  **0 erros** no log da partida.
- `--headless --editor --quit` limpo após cada alteração.

---

## 21. Giro de repouso na deriva (2026-11-29)

- Novos parâmetros em `Ship/Hull` (`ship_tumble.gd`):
  `idle_spin_speed=0,35 rad/s`, `idle_spin_speed_threshold=6,0 u/s`
  (piso do freio ~4,2) e `idle_spin_speed_ratio=0,11` da velocidade de
  referência (120 × 0,11 = 13,2 u/s). O limite efetivo é o maior dos dois:
  a nave também gira no cruzeiro de 12 u/s, não só no piso do freio.
- Quando `drift_armed` e a velocidade cai abaixo do limiar, o eixo aleatório
  do tombamento é trocado pelo eixo longitudinal do casco e `omega` converge
  suavemente (`tumble_response=1,5 1/s`) para `0,35 rad/s`: a nave **roda
  sobre si mesma** levemente, sem wobble, enquanto está quase parada.
- O giro é só no `Hull`; `Ship`, câmera, horizonte e mira continuam fixos.
  Ao acelerar/manobrar ou subir de velocidade, o eixo aleatório volta e o RCS
  realinha o casco normalmente.
- Telemetria: evento `TUMBLE.idle_spin_toggled` (`active`, `speed`, `limit`,
  `spin_rad_s`, `axis`), campo `idle_spin` em `ship_tumble_frame` e em
  `state.tumble` do TCP (`idle_spin_speed`, `idle_spin_limit`).

### Validação jogando a cena real

- Shift 5 s → soltar → Ctrl até frear: `idle_spin_toggled` com
  `{"active":true,"axis":[0,0,1],"speed":5,9,"spin_rad_s":0,35}`;
  `state.tumble.idle_spin=true`, `omega≈[0,0,0,32]` no piso de 4,2 u/s.
- Ao liberar o freio e voltar a 12 u/s: `idle_spin_toggled` com
  `active:false` e `omega` voltando ao eixo aleatório. **0 erros** no log.

### Ajuste após o jogo real (nave ainda parecia parada no cruzeiro)

- Com o limite fixo de 6 u/s, soltar o Shift estabilizava em 12 u/s e o giro
  não ligava (`idle_spin=false`, `omega` no eixo aleatório). O limite passou a
  ser `max(6, 120×0,11)=13,2 u/s`, cobrindo o cruzeiro.
- Sessão real: 5 s de Shift → soltar → `idle_spin_toggled` em 12 u/s com
  `limit=13,2`, `spin_rad_s=0,35`; `state.tumble.idle_spin=true` e
  `omega≈[0,0,0,28]` sustentado por 11 s a 12 u/s. Sem aceleração/manobra,
  câmera e mira continuam fixas; ao acelerar, o giro desarma.
- `--headless --editor --quit` limpo, **0 erros** na partida.

---

## 22. Aglomerados 2–20 com partes menores (2026-11-29, revisado no pacote final)

- Todo spawn é um composto de `SPAWN_PARTS_MIN=2` a `SPAWN_PARTS_MAX=20`
  módulos (gigantes também 2–20). `obstacle_part_size_min/max = 0,30/0,80`
  define o tamanho dos módulos; `calibrate_part_volume()` normaliza raio e
  densidade para o volume real (Σ tamanho³) manter massa/raio/inércia.
- `BodyProperties.roll_parts(count, min, max, rng)` aceita um RNG opcional e
  é usado na geração dos templates; `part_volume_sum() = Σ tamanho³`
  continua entrando em massa, raio e tensor de inércia. `remove_last_part()`
  e `part_size()` mantêm o desmembramento coerente.
- Escala global do corpo: `min_spawn_scale() = 0,5 × ship_body.scale` e
  `max_spawn_scale() = 2 × ship_body.scale`. Nave 1,0 → spawns 0,5–2,0.
  `spawn_ranges` expõe `parts`, `giant_parts`, `part_size`, `scale_floor`,
  `scale_ceiling`, setores/templates/LOD/hibernação e `max_debris`.
- Visual: núcleo + satélites presos às 6 faces, com `local_rot=0`, avanço de
  10–25% da metade além da face e segunda camada na mesma face. Raio usa o
  `extent` real para a nave não atravessar as pontas visuais.
- Corpos com menos de 3 partes (já desmembrados) encolhem e saem do grupo;
  spawns vivos começam em 2, mas não sobrevivem abaixo de 3.

### Validação jogando a cena real (pacote final, 2026-11-29)

- `spawn_ranges`: `parts=[2,20]`, `giant_parts=[2,20]`,
  `part_size=[0.3,0.8]`, `scale=[0.5,2.0]`, `scale_ceiling=2.0`.
- 40 s de boost + turbo em janela real: **2–20 partes** em todas as
  amostras, setores 0→81, seed determinística, `lod0` de 16–29 corpos,
  hibernação de 0–14 corpos, pool de 0–10 nodes reaproveitados.
- `--headless --editor --quit` limpo e **0 erros** na janela real.

### Ajustes de geometria e ciclo de vida (2026-11-29)

- As partes são acopladas às **faces do núcleo** nas 6 direções, todas com
  `local_rot = Vector3.ZERO` (mesmo eixo central/orientação). Cada módulo
  avança só 10–25% da própria metade além da face; uma segunda camada na
  mesma face é levemente afastada. Isso evita tanto o empilhamento no centro
  quanto a cadeia comprida do tentativa anterior.
- O raio de colisão é derivado do `extent` real do aglomerado, então a nave
  não atravessa as pontas visuais.
- `Obstacle.begin_shrink_and_despawn()`: ao cair para **menos de 3 partes**
  após um `detach_module()`, o corpo sai do grupo `obstacle`, fica não letal
  e encolhe em 0,35 s até `queue_free()`. Spawns podem nascer com 2 partes,
  mas não sobrevivem a um desmembramento.
- `Debris.shrink_time=1.5 s` dentro do `lifetime=8 s`: o estilhaço encolhe
  e faz fade alpha suavemente até sumir, sem corte seco.
- Jogo real do pacote final: `min_spawn_parts=2` (faixa 2–20), 134 eventos
  `debris_shrinking`, 82 `debris_split`, 1707 mudanças de hibernação e 1547
  de LOD em ~40 s, **0 erros**. Scan limpo.

---

## 23. Formas regulares sorteadas (2026-11-29)

- Novo `scripts/gameplay/polyhedron_mesh.gd` (`class_name PolyhedronMesh`):
  `TETRAHEDRON=0` (4 faces triangulares equiláteras), `HEXAHEDRON=1`
  (6 quadrados) e `OCTAHEDRON=2` (8 triângulos equiláteros).
  `build(shape, size)` cria sólidos **regulares** com volume equivalente à
  caixa pedida; `random_shape()` sorteia com chance uniforme. Malhas
  triangulares são montadas via `SurfaceTool.generate_normals()` —
  `ArrayMesh.generate_normals()` não existe e `ARRAY_VERTEX` exige
  `PackedVector3Array` (isso gerou 62 mil erros no primeiro teste, corrigido).
- `BodyProperties.part_shapes` acompanha `part_sizes` por módulo.
  `roll_parts()` sortea tamanho **e** forma; `part_shape()`,
  `remove_last_part()` e `to_dict()` mantêm a lista sincronizada. Corpos
  legados sem a lista caem para hexaedro.
- Spawn: núcleo e satélites usam `PolyhedronMesh.build()`; o deslocamento
  pelas faces usa a meia-caixa **real da malha** (`_mesh_half_extent()`),
  então as três formas encostam da mesma maneira. `spawn_ranges.shapes`
  e o log `SPAWN.obstacle_created.part_shapes` expõem as formas.
- Detritos e estilhaços herdam a forma exata da parte arrancada
  (`Obstacle.detach_module()` → `Debris.setup()`).

### Validação jogando a cena real (55 s, nave verde — config histórica 3–12)

- `spawn_ranges.shapes = [tetrahedron, hexahedron, octahedron]`; amostra
  de 1354 partes: tetra 446 / hexa 477 / octa 431 (distribuição uniforme).
- Corpos amostrados com 3–12 partes em 10 contagens diferentes;
  `min_parts=3` durante toda a sessão.
- 8 impactos da nave, 1126 colisões entre spawns, 534 fragmentações,
  119 encolhimentos, **0 erros**. Scan `--headless --editor --quit` limpo.

---

## 24. Estilhaços se dividem no impacto (2026-11-29)

- Corrigido o entendimento anterior: os estilhaços **não crescem**
  (1×→2×→3×). No impacto eles **se dividem em 1, 2 ou 3 pedaços**
  (`debris_split_min/max = 1/3`, exposto em `spawn_ranges.debris_split`).
- `_spawn_debris()` sortea `pieces`, aplica `piece_scale = (1/pieces)^0.5`
  (1,0 / 0,707 / 0,577) em uma cópia do `BodyProperties`, aplica
  `density = origem × debris_density_ratio (0,5)` e espalha cada pedaço com
  velocidade/rotação próprias. **Sem recursão**: os filhos não voltam a se dividir.
- Cada pedaço mantém a forma da parte de origem, viaja em linha reta e
  **encolhe + faz fade alpha** de 1× a 0 nos últimos `shrink_time = 1,5 s`
  de um `lifetime = 8 s`. O material compartilhado é duplicado uma única vez
  por estilhaço ao entrar no fade. Limite rígido de `max_debris = 50` vivos.
  Log `DEBRIS.debris_split` e `DEBRIS.debris_shrinking`.
- Atenção: `floor()` retorna `Variant` nesta versão do Godot; variáveis
  inferidas com `:=` a partir dele geram erro de parse em scripts carregados
  por `load()` (o scan do editor não pega). Usar tipo explícito `float`.

### Validação jogando a cena real (pacote final, 40 s de boost/turbo)

- 82 divisões e 134 `debris_shrinking` confirmados no log; pico de
  **50/50 estilhaços vivos** (sem estouro do limite após sair do grupo no
  `queue_free`).
- `debris_density_ratio=0,5` exposto em `spawn_ranges` e no log de split.
- **0 erros** na janela real e scan headless limpo.

---

## 25. Otimização de desempenho sem mudar a mecânica (2026-11-29)

Diagnóstico com jogo real aberto: logo desligar console/arquivo não mudava o
CPU (70,0% → 70,7%), então o gargalo não era serialização de log. Os custos
reais eram pares O(n²) de obstáculos, estilhaços sem cull e churn de malhas.

### Mudanças aplicadas

- **Broad phase de colisões** (`vehicle_controller.gd`): uma única snapshot de
  `get_nodes_in_group("obstacle")` por frame é passada para cull, reposição e
  resolução de pares. Os 32 obstáculos são ordenados por Z e o laço interno
  quebra quando `dz > 2×raio`, em vez de testar 496 pares/frame.
- **Early-out na varredura nave↔obstáculo**: checagem de Z/X/Y antes de
  `_sweep_sphere()`, evitando a criação de ~1.900 Dictionary/s.
- **Culling de estilhaços** (`debris.gd`): fora da frustum `visible=false` e
  sem integração RK4; idade/posição continuam avançando, então o ciclo de vida
  e a divisão 1–3 permanecem idênticos. Escala só é reatribuída no encolhimento.
- **Cache de malhas** (`polyhedron_mesh.gd`): `_mesh_cache` por forma + tamanho
  quantizado em 0,02. Mesh é Resource compartilhável — dezenas de partes iguais
  reaproveitam a mesma malha em vez de recriar `SurfaceTool`/`BoxMesh`.
- **Materiais compartilhados**: duas variantes de obstáculo (letal/decor) e uma
  de estilhaço, criadas uma vez. Antes era 1 `StandardMaterial3D` por objeto.
- **Guardas de TRACE**: `VoidraLog.is_enabled()` evita montar dicionários de
  log (inclusive `get_shader_parameter()` e `get_nodes_in_group().size()`)
  quando o nível está desligado. Com TRACE ligado o log é idêntico.
- **Menos alocação por frame**: coeficientes de Euler cached no
  `TumbleIntegrator`, `preload` dos scripts, `score_changed` emitido só quando
  o score muda, `FLUSH_EVERY` de 16 → 64 linhas e o dicionário de candidatos
  da AI construído somente dentro do guard de TRACE.

### Medição controlada (mesmo cenário, 75 s de jogo ativo + 20 s de repouso)

| Versão | CPU em repouso | CPU durante jogo |
|---|---|---|
| Baseline (HEAD `5424f22`) | 73,8% | 114–118% |
| Otimizada | **58,6%** | 113–131% (pico com mais estilhaços vivos) |

Redução de ~21% no custo contínuo. Validação no real: 32 obstáculos,
`min_parts=3`, `debris_split=[1,3]`, formas tetra/hexa/octa, 0 erros.

### 26. Velocidade aleatória dos fragmentos no impacto (2026-11-29)

- Corrigido: os fragmentos usavam impulso concentrado (`-normal * approach * 0.35 + spread * kick`),
  herdando perfil de direção similar entre si.
- Agora `_spawn_fragments()` chama `_random_debris_velocity(kick)` → direção
  (`Vector3(randf, randf, randf)` normalizado) × magnitude (`randf_range(0, kick)`)
  totalmente aleatória por pedaço. Cada estilhaço nasce com rumo/velocidade próprios.
- Spawns iniciais mantêm drift aleatório por corpo (`randf` × `randf_range` → normalized).
- Validação no real (40 s): 106 splits, 36/37/33 (1/2/3 pedaços), 0 erros.

### 27. Spawns (aglomerados) com trajetória e velocidade aleatórias (2026-11-29)

- Corrigido: spawns e estilhaços agora nascem com velocidade aleatória independente
  (direção + magnitude próprias) via `_random_debris_velocity()`, via de `PolyhedronMesh`.
  Antes o drift de obstáculo usava cálculo inline e fragmentos usavam impulso concentrado.
- Cluster (`_spawn_cluster`) mantém eixo/convergência aleatórios; satélites com
  velocidade oposta ao eixo (colisão controlada).
- Spawns não se movem na mesma direção com a mesma velocidade: cada corpo/pedaço tem
  direção e magnitude próprias.
- Validação no real (40 s): 86 splits, min_parts=3, formas OK, 0 erros.

### 28. Velocidades/direções aleatórias completas + dispersão/desaparecimento (2026-11-29)

- Fragmentos e spawns agora nascem com direção e velocidade totalmente aleatórias
  (horizontal, diagonal, vertical, positiva/negativa) via `_random_debris_velocity()`.
- Dispersão aumentada: fator de kick do fragmento 0,25 → 0,5.
- Desaparecimento (encolhimento 1× → 0) reduzido: `shrink_time` 3,0 → 1,5 s.
- Validação no real (40 s): 110 splits, 0 erros.

### 29. Horizonte de spawn por distância + tempo e nascimento no limiar (2026-11-29)

- Antes o fluxo era só por distância: `progress += speed·delta` com `obstacle_spawn_ahead=240`
  e nascimento sorteado entre 40 e 240 u. A 120 u/s a janela era cruzada em 2 s,
  o que multiplicava spawns/colisões por segundo e saturava a tela de estilhaços.
- Agora `spawn_horizon() = obstacle_spawn_ahead (320 u fixas) + spawn_horizon_seconds (2 s) × velocidade`,
  com piso `obstacle_spawn_min_ahead=120 u` e teto no `far plane - 20 u`.
  Valores: 344 u no cruzeiro (12 u/s) e 560 u no boost (120 u/s).
- Todo obstáculo/cluster nasce **no limiar do horizonte** (`_spawn_z_offset()`), com faixa
  fina de 8 u para não formar uma parede no mesmo Z; X/Y continuam sorteados por raio da câmera.
- `camera_follow.gd:view_distance` 280 → 600 u para o frustum não cullar o spawn no nascer;
  a telemetria `vehicle_ready` expõe `spawn_min_ahead`, `spawn_horizon_s`, `spawn_z_band`
  e `SPAWN.obstacles_replenished` traz `horizon`.
- Scan headless limpo. Validação em janela real: 179 s sem erros de script,
  `spawn_horizon_s=2.0` e `spawn_min_ahead=120.0` confirmados no log; encerramento limpo.
- **Estado atual (§35):** os números acima são históricos; hoje são
  `1100 u + 4 s × v`, piso 750 u, faixa Z de 120 u, `camera_far=1800` e
  emergência suave de 3,5 s.

### 30. Nave fixa no limiar próximo; fluxo de obstáculos móvel (2026-11-29)

- A nave agora fica em **uma posição**: `progress` do `PathFollow3D` congela em 0,
  então o casco/câmera nunca percorrem o ciclo 0→100 nem sofrem wrap.
- O avanço passou para o **fluxo**: todo obstáculo do grupo `obstacle` tem
  `global_position.z -= flight_speed · delta` a cada frame; os spawns continuam
  nascendo no limiar distante (`spawn_horizon()`).
- Detecção de colisão mantém a varredura de segmento no referencial da nave:
  origem = `_prev_ship_pos - (0,0,flight_speed·delta)`, fim = posição atual da nave.
  Equivale ao antigo avanço da nave e preserva `v_rel` (ship_vel.z = flight_speed).
- `_maintain_obstacle_count` usa `Z` real da nave (0) em vez de `progress`.
- Fim do evento `SPAWN.track_wrapped` e do deslocamento de obstáculos no wrap.
  `_restart()` agora limpa e respawna o fluxo no horizonte (`respawned_at_horizon`).
- Scan headless limpo. Validação em janela real: ~123 s sem erros de script;
  `progress=0` e `ship_z=0` confirmados no estado ao vivo, 32 obstáculos fluindo
  entre 135 e 550 u e nenhuma colisão com a nave no trecho. Encerramento limpo.

### 32. Turbo final — RB + RT (2026-11-29)

- Só ativa com **boost + turbo** (RB + RT; T/botão direito como alternativa de teclado/mouse);
  sem escada: `_desired_speed_ratio` vai direto a `turbo_max_multiplier=40`
  e o lerp (`speed_ratio_response=2,0`) leva 3 s até ~480 u/s.
- Duração `turbo_min_duration=3,0 s`, decaimento gradual de `turbo_decay_duration=4,0 s`
  até a aceleração normal e cooldown de `turbo_cooldown=5,0 s`.
- **Toda variação de velocidade tem lerp** (`power_response=1,5`,
  `speed_ratio_response=2,0`, coasting quadrático com cap 8 s); ricochetes são diretos.
- Câmera: lag suave por estado (`_desired_z_lag` intermediário) — boost +3,0 m,
  freio +1,0 m, turbo proporcional à velocidade real até +6,0 m; FOV com `fov_response=1,0`.
- Deriva decai velocidade/direção até 0 (`target_speed=0`) e é desarmada por boost.
- Cor da nave: azul nos demais estados e **#9ACD32** no turbo/decay, aplicada no `Hull`
  com dois materiais cacheados (antes um `StandardMaterial3D` por frame).
- TCP `state.flight` expõe `turbo`, `turbo_multiplier`, `turbo_cooldown` e
  `turbo_cooldown_timer`. Jogo real: 107→434 u/s sem degraus e 0 erros. Sem push.

### 31. Horizonte de contagem fixo (anti-massa ao frear) (2026-11-29)

- Problema: `_maintain_obstacle_count` usava `spawn_horizon()` (dinâmico, ∝ velocidade)
  na contagem de `ahead_count`. Ao frear, o horizonte encolhia, a contagem caía
  e o `while` spawnava até 32 de uma vez ("surgimento em massa").
- Correção: contagem usa `_spawn_count_horizon()` (fixo = horizonte de boost, ~580 u),
  que não encolhe com a velocidade. Spawn de novos continua usando `spawn_horizon()`
  (dinâmico). Limite de 2 spawns por frame (`MAX_SPAWN_PER_FRAME`) como segurança.
- `_random_spawn_position` passou a usar `ship_z + z_offset` em vez de `progress + z_offset`.
- Scan headless limpo. Sem push.

---

## 33. Pacote de otimização de spawns (2026-11-29)

Aplicado sobre o HEAD (`aa7de92`), preservando pool, cache de malhas e limite
de 50 estilhaços. Objetivo: menos alocação e menos trabalho por frame sem
mudar a jogabilidade.

- **Aglomerados 2–20, partes menores:** `SPAWN_PARTS_MIN/MAX=2/20` e
  `part_size=0,30–0,80`. Massa/inércia acompanham `Σ tamanho³`; a escala
  global continua limitada a 2× a nave.
- **Templates pré-gerados:** `_build_spawn_templates()` cria 8 corpos normais
  + 8 gigantes com `RandomNumberGenerator` próprio (seed por hash do índice).
  Cada spawn é `duplicate(true)` com variação pequena de escala/densidade;
  quantidade/tamanho/forma não são sorteados por frame.
- **RNG determinístico por setor:** `_travel_distance / spawn_sector_size`
  define `_sector_index`; `_sector_seed` fica guardado à parte porque
  `RandomNumberGenerator.seed` reflete o estado corrente após `randf()`.
  Todo sorteio de spawn usa `_srandf/_srandf_range/_srandi_range`.
- **Pool correto:** corpos culled saem do grupo e ficam escondidos em
  `_obstacle_pool`. `Obstacle.reset_for_pool()` limpa módulos, shrink,
  escala, tumble, setor/LOD/hibernação; `rebuild_tumble()` recalcula inércia.
  `add_child()` agora só roda se o nó ainda não tiver pai — corrigiu o erro
  `already has a parent 'Main'` observado na janela real.
- **Hibernação por vizinhança:** acima de 500 u o tumble/deriva param, mas o
  fluxo em Z continua no controller (senão o corpo nunca chegaria ao alcance).
- **LOD visual:** acima de 300 u (depois 700 u, ver §35) só o núcleo é desenhado; massa, raio e
  colisão permanecem completos.
- **Zona de segurança:** `obstacle_spawn_min_ahead=200 u` (depois 750 u, ver §35); nenhum spawn nasce
  mais perto da nave, mesmo ao frear.
- **Estilhaços leves e com fade:** `debris_density_ratio=0,5` e alpha animado
  com material clonado uma vez por estilhaço no início do shrink. Ao estourar
  50 vivos, os antigos saem do grupo `debris` antes do `queue_free()`, então
  a telemetria nunca mostra 51.
- **Telemetria:** `spawn_ranges` ganha `debris_density_ratio`, `max_debris`,
  `sector_size`, `templates`, `safe_distance`, `hibernation_distance`,
  `lod_distance`; `physics.spawn_state` expõe setor/seed/pool/templates;
  `state.obstacles[]` traz `sector`, `hibernated`, `lod_level` e o TCP expõe
  `state.debris_count`.

### Validação no jogo real (`Voidra (DEBUG)`)

- Scan `--headless --editor --quit` limpo; janela real aberta com TRACE em arquivo.
- 48 s de boost a 120 u/s + turbo intermitente até ~452 u/s: setores 0→81,
  seed estável (`3474653992` no setor 0 em sessões diferentes), partes 2–20,
  LOD ativo (16–29 corpos simplificados), hibernação de até 14 corpos, pool
  reaproveitando até 10 nós e estilhaços travados em 50/50.
- `templates_built=1`, `sector_changed=83`, `hibernation_toggled=1707`,
  `obstacle_lod_changed=1547`, `debris_shrinking=134`, `debris_split=82`.
- **0 erros** em `stderr` e `0` mensagens `ERROR:` no log do jogo. Sem push.

## 34. Escala física, classes astronômicas e monstro de verdade (2026-11-29)

- **Escala adotada:** casco = 2 u = **130 m** ⇒ `SHIP_LENGTH_M=130.0`,
  `METERS_PER_UNIT=65.0`, raio da nave 0,6 u ≈ 39 m.
- **Classes astronômicas:** `ASTEROID_SIZE_CLASSES` = meteoroide < 1 m,
  pequeno 1–100 m, médio 100 m–10 km, grande 10–200 km, gigante > 200 km
  (`1e12` m como sentinela JSON). Helper `asteroid_class_for_diameter_m()` e
  `asteroid_class_for_obstacle()` (por corpo vivo) no controller.
- **Correção proporcional da tabela antiga:** sem mexer no tamanho da peça
  (0,30–0,80 u) nem no teto de escala (2×), a aglutinação sobe de 110–120 para
  **43.000–100.000 peças** no monstro (gigante começa em 6.200); frequências
  34/29/20/12/4/1%.

  | Tier | Partes | Escala | Diâmetro medido (u) | Diâmetro (m) | Classe |
  |---|---:|---:|---:|---:|---|
  | micro | 2–3 | 0,5–0,7 | 0,95–1,49 | 62–97 | pequeno |
  | pequeno | 4–15 | 0,7–1,0 | 1,60–3,11 | 104–202 | medio |
  | medio | 8–200 | 1,0–1,4 | 5,88–21,17 | 382–1376 | medio |
  | grande | 70–8700 | 1,4–2,0 | 40,31–87,79 | 2620–5707 | medio |
  | gigante | 6200–49000 | 1,8–2,0 | 89,57–162,27 | 5822–10548 | medio/grande |
  | monstro | 43000–100000 | 2,0 | 158,47–201,64 | 10300–13107 | grande |

- **Simplificação (2026-11-30):** todos os tiers passaram a 2–6 peças com os 6
  GLBs `Aster_Small_*`; o diâmetro da tabela acima é preservado espalhando as
  peças (`SPAWN_TIERS[].diameter_m` + `spread` em `_build_template_visual`) e
  gerando um núcleo rochoso (`shell_core`) quando o afastamento passa de 1,5×.
  A escala global continua limitada a 2× e o tamanho da peça a 0,30–0,80 u.
  `AsteroidModel`, `debris.gd` e `vehicle_controller.gd` usam só esses modelos.
- **Estado (2026-12-01):** a aglutinação de 43–100 mil peças descrita abaixo foi
  substituída pelo esquema atual (2–16 módulos reais por tier);
  `configure_virtual_parts()`, `virtual_volume_sum`, `parts_per_module` e
  `VISUAL_MODULE_CAP` foram removidos do código. O texto fica como histórico.
- **Geometria/performance:** até 120 peças, cadeia pelas faces original.
  Acima disso, casca esférica (espiral de Fibonacci) com raio
  `max(ancora_120 × (n/120)^0,258 ; 1,1 × n^(1/3))`; o raio de colisão usa o
  raio radial (não a meia-diagonal da caixa, que cresce √3). `VISUAL_MODULE_CAP=512`
  limita módulos desenhados; `BodyProperties.configure_virtual_parts()`
  guarda só `virtual_volume_sum` (volume agregado) e deriva tamanho/forma por
  hash determinístico. `parts_per_module=ceil(n/512)` no monstro (84–196, ~86
  no representativo). A malha fundida completa tem ~4.900 triângulos; para não
  parecer oca, um núcleo de 320 triângulos (icosfera subdividida 2×, jitter por
  seed) é anexado como `ShellCore` (2º `MeshInstance3D` por corpo grande, malha
  compartilhada pelo template). `core_radius=min(shell_radius, 0,99 × raio_de_colisão_local)`
  mantém o diâmetro validado; `Obstacle.set_shell_core()` usa o mesmo material
  e limpa o nó no reset do pool; tiros/LOD não removem o núcleo.
- **Arma:** `weapon_modules_per_shot=10` agora conta **módulos visíveis**;
  `Obstacle.detach_module()` converte para `removed = 10 × parts_per_module`
  peças físicas, gera 1 estilhaço e troca a variante fundida. Monstro
  representativo (43.902 peças, raio 79 u, diâmetro 10,3 km, massa 4,2e5 kg)
  cai em **51 tiros (~10 s a 5 tiros/s)**. `fragility=1e9` mantém collision
  incapaz de destruí-lo; `fragility` dos demais tiers escala com `parts/20`
  para spawns gigantes não se fragmentarem só por nascerem próximos.
- **Telemetria:** `spawn_ranges()` inclui `parts=[2,100000]`,
  `visual_module_cap`, `ship_length_m`, `meters_per_unit`, `asteroid_classes`
  e `tiers[].astro_class`. Cada obstáculo em `state.physics.obstacles[]` expõe
  `diameter_m`, `astro_class`, `parts` e `parts_per_module`; `weapon_state()`
  inclui `modules_per_shot`, `visual_module_cap` e `last_shot.damage` em peças
  físicas removidas.
- **Validação:** scan `--headless --editor --quit` limpo; harness de templates
  (48 em ~2,0 s headless) e harness de tiro (51 tiros, 43.902 → 42 peças) OK.
  Janela real com IA e log TCP validados sem erros de script. Sem push.

---

## 35. Horizonte distante, emergência suave e impacto visível (2026-11-29)

Feito a pedido do usuário ("surgem muito próximo", "formato muito regular",
"não vi colisões e partículas"). Física, diâmetro, massa, quantidade de peças e
arma permanecem intactos; só spawn e apresentação mudaram.

- **Grade e horizonte:** `grid_columns=grid_rows=72` (passo 18×12 u,
  `bounds ±864/±576`), `obstacle_count=144` (valor atual; 48 no rollout inicial), spawn a
  `1100 u + 4 s × v` (1148 u no cruzeiro, 1580 u turbo), `spawn_z_band=120 u`,
  piso `obstacle_spawn_min_ahead=750 u`, `camera_far=1800`, `lod_distance=700 u`.
  `spawn_monster` nasce a 1200 u (clamp 120–1500).
- **Surgimento:** `Obstacle.begin_emerge()` sobe escala `0,12→1` e alpha/emissão
  `0→1` em `spawn_emerge_seconds=3,5`; `update_emerge()` é chamado pelo
  controller mesmo com `process` suspenso (fibernação/LOD não congelam o fade).
  `WorldEnvironment` ganhou fog exponencial (`density=0,0018`) para o corpo
  aparecer da escuridão.
- **Forma irregular:** `_make_shell_lobes()` gera 5 lobos por seed e
  `_shell_deform()` os aplica à casca de Fibonacci **e** ao núcleo rochoso. O
  raio de colisão continua com o jitter legado 0,86–1,00, então os diâmetros
  medidos não mudaram. Harness headless: 26/26 núcleos >120 peças, 320
  triângulos, `core_overflow=0,000`; faixas inalteradas (micro 0,95–1,49 u …
  monstro 158,47–201,64 u).
- **Partículas:** `scripts/gameplay/impact_flash.gd` (novo, `CPUParticles3D`)
  gera 14–22 faíscas emissivas por impacto (colisão nave↔obstáculo,
  obstáculo↔obstáculo e tiro), sem física e com `queue_free()` após
  `lifetime+0,35 s`. Corrigido o parse inicial: a propriedade válida em Godot
  4.7 é `scale_amount_min/max` (não `scale_min/max`).
- **Validação forçada:** comando TCP `force_collision` cria um corpo convergente
  a 75 u para provar colisão/partículas no playtest. Sessão real de 120 s:
  monstro a 1200 u (79.295 peças, raio 100,82 u), `far=1800`, horizonte
  1138–1193 u, `emerging` de 1 a 48, 5 colisões forçadas, estilhaços até 17,
  `avg_frame_ms=16,67`, `cmd_errors=0`, 12 `COLLISION.ship_obstacle_collision`,
  3 `COLLISION.fragmentation`, 56 `WEAPON.weapon_hit`, log
  `voidra-2026-11-29_22-03-30.log` (3202 linhas), reinício natural por
  `collision_meter` por volta de 105 s. Scan `--headless --editor --quit` limpo.
- **Telemetria:** `state.spawn = {horizon, grid, far, emerging}` e
  `obstacles[].emerging`. Relatório completo em
  `memoria/relatorios/2026-11-29-validacao-spawns.md`.
- **Ajuste final:** `vehicle_controller.gd` também passou a aplicar
  `lod_distance=700 u` e a permitir a faixa Z completa de 120 u (clamp de
  `_spawn_z_offset()` 20→200 u). Smoke real de 45 s confirmou `LOD=700`,
  horizonte 1360,62 u, 16 corpos emergindo, 3 colisões forçadas e 0 erros
  (`voidra-2026-11-29_22-12-43.log`). Janela deixada aberta. Sem push.

---

## 36. Assets da Asset Store avaliados (2026-11-29)

Relatório detalhado: `memoria/relatorios/2026-11-29-avaliacao-assets.md`. Resumo:

- **Adotar primeiro:** GDScript Refactoring Plugin (MIT, V1.0.14, 4.7 OK) —
  rename/ref find com escopo e nomes em string, essencial para os comandos TCP
  dinâmicos; zero custo em runtime.
- **Snippets:** GDGist Community (2610.2) habilitado; Templates (v1.7.1)
  instalado, mas desligado para não duplicar atalhos. `.gdgist/` já traz
  `vlog`, `tcpcmd`, `vbody`, `emerge`, `flash`, `tier` (6/6 lidos em headless).
- **Não adotar:** Godot Advanced Logger (exige C#/.NET e repete `VoidraLog`),
  Rokojori Action Library (C#, 20 MB, licença própria) e Starter Kit Match-3
  (2D/outro gênero).
- **Instalação (29/11):** os três plugins MIT foram copiados para `addons/`,
  Refactoring + GDGist habilitados em `project.godot`; scan
  `--headless --editor --quit` limpo, zero mudança em runtime. O scanner de
  strings do Refactoring achou 2 referências dinâmicas de
  `force_collision_ahead`, 2 de `spawn_horizon` e 2 de `begin_emerge` — o caso
  que um replace manual deixaria quebrado. Todos os seis links da loja estão
  marcados como instáveis; nenhum foi commitado ou enviado.

---

## 37. Meteoros como categoria separada + dois spawners (2026-11-29)

Decisão fechada com o usuário: os 6 tiers continuam sendo **asteroides**
(obstáculos de navegação em deriva lenta) e meteoros são uma **categoria nova**
de ameaça balística. Nenhum sétimo tier entrou em `SPAWN_TIERS`; massa,
diâmetro, peças, casca/núcleo e arma dos asteroides não foram alterados.

- **Nós na cena ativa:** `Main/SpawnerAsteroides` (ponte explícita para
  `_spawn_obstacles`/`_despawn_old_obstacles`/`_maintain_obstacle_count`) e
  `Main/SpawnerMeteoros` (ciclo próprio). `vehicle_controller.gd` configura
  ambos no `_ready` e passou a iniciar os spawns por `_start_spawners()`.
- **Entidade:** `scripts/gameplay/meteor.gd` estende `Obstacle`, com
  `kind="meteor"`, `variant`, `speed_multiplier`, `meteor_armor=3` e rastro
  elipsoidal de plasma. Corpo de 1–3 peças compactas/alongadas via
  `BodyProperties.roll_parts()`, densidade 9–16, rigidez 0,98, arrasto zero.
- **Spawn e ciclo:** origem fora da visão (até 1000 u) com vetor que intercepta
  a rota futura da nave; velocidade 2–4× o cruzeiro; ignoram `flow_step`,
  emerge e contagem de reposição dos asteroides; descarte por raio (1500 u) e
  por ficar 180 u atrás. Variantes errante (60%), chuva (28%) e mineral (12%).
- **Aviso:** `scripts/ui/meteor_alert.gd` (CanvasLayer sem HUD legado) mostra
  seta/ETA na borda por `unproject_position`; `scripts/audio/meteor_audio.gd`
  faz whoosh grave procedural (seno 55 Hz + ruído, `AudioStreamGenerator`,
  sem asset externo). Ambos protegidos contra stream/viewport nulos.
- **Interação:** tiros comuns lascam (3 lascas expõem o núcleo dourado);
  `fire_charged_weapon()` (TCP `fire_charged`) derruba num tiro; explosão
  gera 4 fragmentos em cone. Meteoro permanece no grupo `obstacle`, então
  usa as mesmas varreduras nave↔corpo e corpo↔corpo (cadeia com asteroide).
- **Telemetria/TCP:** `spawn_meteor`, `meteor_swarm`,
  `force_meteor_collision`, `meteor_state` e `fire_charged`;
  `state.meteors` separado de `state.obstacles`; `spawn_state()` e
  `SpawnerAsteroides.state()` reportam `spawners=[asteroides, meteoros]`.
- **Ferramentas:** snippet `.gdgist/meteor.gdgist` (7/7 snippets lidos);
  Refactoring/GDGist seguem ligados, Templates desligado.
- **Validação:** scan `--editor --quit` limpo; harness da cena real com
  `DONE_METEOR_VALIDATE` (tiers/pesos intactos, 3,32× o cruzeiro, 3 lascas →
  explosão); smoke TCP com os 5 comandos novos e `state.meteors` separado;
  regressão dos 26 núcleos/casca com diâmetros inalterados. Spawners corrigidos
  de `Node3D` para `Node` (o `main.tscn` os declara como `Node`) e posicionamento
  do meteoro movido para depois de entrar na árvore. Detalhes em
  `memoria/relatorios/2026-11-29-meteoros.md`.

## 38. Asteroides visíveis de novo: eixo, cruzeiro e núcleo preenchedor (2026-11-30)

- **Sintoma:** o TCP reportava 144 corpos vivos, mas o F6/debug não mostrava asteroide algum. Quatro causas independentes se somavam; corrigir só uma não bastava.
- **1. Eixo da câmera:** spawn/fluxo/arma/IA usam **+Z como frente**; `camera_follow.gd` derivava a frente de `-Ship.basis.z` (−Z). Agora `TRACK_FORWARD = Vector3(0,0,1)` é explícito e o nó `Ship` foi girado 180° em Y na cena (modelo `fighter03` continua apontando adiante).
- **2. Propulsão cortada pela deriva:** em três pontos (`_target_power = 0`, `target_speed = 0`, `_desired_power = 0`) a deriva/tumble zerava o motor. Como o cruzeiro é 12 u/s e a referência de estabilidade é 120 u/s (`min_stable_speed`), `drift_armed` ligava quase sempre e o fluxo de obstáculos parava. Os três blocos foram removidos: drift agora afeta apenas o giro visual e a autoridade de controle no `ship_tumble.gd`; stun por colisão continua cortando potência.
- **3. Horizonte subpixel:** spawn a `1100 + 4 s × v` (~1100 u no cruzeiro) dava <1 px por peça de 1,5 u de raio. Novos parâmetros em `vehicle_controller.gd`: `obstacle_spawn_near = 110`, `obstacle_near_fraction = 0.12`, `obstacle_near_target = 18`, `obstacle_near_min_tier = 2`, `obstacle_near_tier_bias = 0.70`. `_spawn_z_offset(force_near)` coloca 12% dos spawns e toda a reposição da cota em 110–230 u; `_maintain_obstacle_count()` dá prioridade à cota visível. O horizonte distante mantém a roleta original (34/29/20/12/4/1%) para tempo de reação no boost/turbo.
- **4. Preenchedor ausente (causa visual decisiva):** `_build_template_visual()` calculava `core_radius = chain_half * 0.92` quando `spread > 1.5`, mas só chamava `_build_shell_core()` sob `if shell` (`parts > LAYOUT_CHAIN_MAX_PARTS = 120`). Com 2–6 peças, `shell_core` era sempre `null`: restavam poucos módulos pequenos e espaçados. A condição passou a `if core_radius > 0.0`, criando um núcleo icosaédrico subdividido (320 triângulos, deformado pelos mesmos lobes) por trás dos módulos. Diâmetros/massa/raio de colisão não mudaram.
- **Validação:** parse limpo nos 3 scripts; rescan + reload + play; TCP com 144 corpos, 17–25 na faixa visível, `speed = 12 u/s`, `target_power = 1.0`, `zmin` 35–68 u e nave viva; captura da cena com 29.587 px mudando ao ocultar os obstáculos (3,2% da tela; antes 5.966 px / 0,6%, apenas estrelas); nenhum erro de script na sessão. Avisos `spawn_ray_fallback` no horizonte são preexistentes e inofensivos.
- **Operação:** a correção exige reiniciar a sessão F6 (ou o editor) — scripts e cena recarregados por `reload` no editor de desenvolvimento já estão válidos. Sem commit e sem push.

## Atualização 2026-12-03

**Movimento/câmera:**
- `movement_system.gd`: suave, `recenter_on_release=false`, `ship_position_smooth`, `control_recovery_time` + decay de velocidade no stun.
- `camera_follow.gd`: opção C (`_cam_pos` + sway oposto ao input).
- `ship_tumble.gd`: `straighten_response` mais suave.

**Grade/perigo:**
- `vehicle_controller.gd`: `grid_columns=grid_rows=96`.
- Perigo extremo após 100: `danger_extreme_enabled`, `danger_extreme_base`; cálculo exponencial em `vehicle_controller.gd` e escala em `danger_tier_system.gd`.

**Asteroides (cena):**
- `scenes/gameplay/asteroid.tscn` + `asteroid_t1/t2/t3.tscn`; script `scripts/gameplay/asteroid.gd` (distorção segura, `next_tier_scene`, `min_split_scale`).
- `spawner_asteroides.gd`: `@export asteroid_scene`; instancia cena quando definido.
- `collision_system.gd`: split prefere `next_tier_scene`; define `tier_index/tier/monster` nos filhos; `min_split_size`.
- `main.tscn`: `SpawnerAsteroides.asteroid_scene = res://scenes/gameplay/asteroid.tscn`.

**Logs/validação:**
- `GameplayRecorder.recording=false`. `PERF` ativo.
- Validado: scan `SCRIPT ERROR=0`, smoke 40s, perigo >100, split em cena isolada (`scene_split:true`, 2 pedaços).
- Não validado: visual em tela e split em gameplay normal.
