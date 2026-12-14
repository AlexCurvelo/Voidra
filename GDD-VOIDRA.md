# VOIDRA — one-page (GDD, MVP 3D)

> Título oficial: **Voidra** (codinome `voidrun`).
> ⚠️ O nome "Voidrun" está ocupado na Steam/itch.io — ver decisão na memória.
> Fase 2 (protótipo jogável) do `CHECKLIST-JOGO.md`; **G1 fechado**. Objetivo: fechar o **G2** (2 min de diversão).
> **Escopo: MVP 3D.** A visão completa (3D checkpoint racer + rail shooter) fica para depois.

## Pitch (1 frase)

Um corredor espacial 3D onde você desvia de obstáculos numa pista de spline e sobrevive mantendo o `collision_meter` abaixo de 100; cada checkpoint aumenta o multiplicador.

## Gênero e formato

| Campo | Valor |
|---|---|
| Gênero | arcade runner 3D / score attack |
| Câmera | 3D, terceira pessoa atrás da nave, horizonte estável |
| Sessão | 30 s a 3 min |
| Plataforma | Linux e Windows (itch.io) |
| Controle | teclado: A/D + ←/→ (lateral), W/S + ↑/↓ (vertical), Shift (acelerar), Ctrl (frear); gamepad Xbox 360: LS/D-pad (movimento), RB (boost), LB (freio), RT (turbo), RB+RT (overdrive), Start (pausa), Back (restart) |
| Motor | Godot 4.3+, GDScript, GL Compatibility, Jolt Physics |

## O diferencial (o que não é genérico)

**Fluxo contínuo, sem void nem timer.** Obstáculos entram e saem pelo frustum da câmera; o desafio é desviar sem deixar o `_collision_meter` chegar a 100.

## Loop principal (3 passos)

1. **Desvie** — obstáculos vêm na spline; você move a nave lateral/verticalmente.
2. **Chegue** — atravesse os checkpoints; cada um aumenta o multiplicador.
3. **Sobreviva** — controle o `_collision_meter` (0..100): cada colisão válida soma +10 e 3 s sem colisão recuperam 2.

**Pontuação:** distância × checkpoints cruzados.  
**Punição:** `_collision_meter >= 100` = game over e restart automático renovando o fluxo no limiar distante.

## Fantasia

Você é o último piloto acordado, fugindo do fim do universo numa pista que se desfaz atrás de você.

## Pilares (o que não pode dar errado)

| # | Pilar | Teste |
|---|---|---|
| 1 | **Leitura em 0,5 s** | perigo e caminho livre se distinguem num relance |
| 2 | **Risco à vista** | o jogador sabe por que morreu e o que ganharia arriscando |
| 3 | **Morte justa** | nunca um obstáculo invisível ou impossível de desviar |

---

## Estado Atual (Fonte da Verdade) — **valores reais do código**

Esta seção reflete **exatamente** o que está implementado. Se o código mudar, esta seção muda junto.

### Grade e movimento (180×180)

| Parâmetro | Valor real | Onde mexer (Inspector) |
|---|---|---|
| `grid_columns` / `grid_rows` | **180 / 180** (total 32.400 faixas, índices 0..179) | `main.tscn` → `Track/Follower` |
| Passo lateral (X) | **18.0 u** | `VehicleController` → Grade → `base_lane_spacing_x` |
| Passo vertical (Y) | **12.0 u** | `VehicleController` → Grade → `base_lane_spacing_y` |
| Área navegável X | **±1620 u** (180 × 18 / 2) | derivado |
| Área navegável Y | **±1080 u** (180 × 12 / 2) | derivado |
| Faixa inicial da nave | ~centro (89, 89) | `MovementSystem` → `_lane_x/_lane_y` |

> **Aviso:** este bloco listava 96×96 / ±864 / ±576. O `main.tscn` declara 180×180
> desde 2026-12-07. A fonte de verdade é o nó `Track/Follower` na cena.

**Resposta X/Y:** imediata — a nave vai direto à faixa alvo (sem mola/lerp). Durante stun há desaceleração suave do deslocamento residual.  
**Repetição ao segurar:** uma faixa a cada `passo / velocidade`, igualando manobra ao avanço em Z.

### Propulsão (eixo Z) — curva exponencial única por tempo

| Modo | Input | Ratio real | Configuração real | Tempo p/ 95% |
|---|---|---|---|---|
| **Freio** | Ctrl / LB | mínimo `min_speed_ratio` | `brake_power = 0.0` | `brake_time = 1.20 s` |
| **Cruzeiro** | (nenhum) | `1.0×` | `speed = 20`, `cruise_power = 2.0` | — |
| **Boost** | Shift / RB | `boost_speed_ratio = 30` | `accel_time = 1.0 s` | `accel_time = 1.0 s` |
| **Turbo (overdrive)** | RB + RT (combo) | `turbo_max_multiplier = 60` | `turbo_cooldown = 3.0 s` | rampa por tempo |

> **Aviso:** o bloco acima listava 12 / 120 / 480 u/s. Os overrides reais estão no nó
> `Track/Follower` de `main.tscn` (`speed=20`, `cruise_power=2.0`, ratio 30 e 60).
> A velocidade final é `speed × (min_ratio + (ratio − min_ratio) × potência)`; por isso
> mexer em `cruise_power` muda o cruzeiro sem mudar `speed`.

- **Curva:** `1 - exp(-3 * t / T)` — parâmetro de entrada é **tempo**, não taxa. Sem lag duplo entre potência e velocidade.
- **Freio tem prioridade** se ambos pressionados.
- **Durante stun (1 s):** motor cortado (`collision_power=0`), acelerador ignorado; velocidade volta a subir quando o controle retorna.
- **Inércia ao soltar boost sem freiar:** `coast_time_per_ratio = 0.50 s` por razão de excesso sobre o cruzeiro (ex.: 120 u/s → ~11 s para assentar).
- **Horizonte de spawn:** `1100 u fixas + 4 s × velocidade` (1148 u no cruzeiro, 1580 u no boost).
- **Obstáculos ativos:** `obstacle_count = 144` + **16 perigos** do cinturão (`CinturaoFundo` → `hazard_count`).
- **Far plane da câmera:** `view_distance = 1800.0`.

> Configuráveis no Inspector do `VehicleController` (grupos **Modo Cruzeiro**, **Modo Boost**, **Modo Turbo**, **Modo Freio**, **Modo Inércia**, **Grade**).

### Movimento lateral/vertical (X/Y) — `MovementSystem`

| Parâmetro | Valor |
|---|---|
| **Deadzone interna** | 10% (`inner_deadzone = 0.10`) |
| **Deadzone externa** | 5% (`outer_deadzone = 0.05`) |
| **Deadzone axial** | 5% (`axial_deadzone = 0.05`) |
| **ship_position_smooth** | **7.0** (1/s; maior = responde mais rápido) |
| **control_recovery_time** | **0.4 s** |
| **recovery_input_scale_min** | **0.45** |
| **maneuver_speed_min_ratio** | **0.5** (manobra nunca abaixo de 0,5× o cruzeiro) |
| **maneuver_speed_max_ratio** | **2.0** (manobra nunca acima de 2× o cruzeiro) |

> **Correção 2026-12-13:** `lateral_friction_*`, `friction_damping_share`,
> `steer_gain_*` e `recovery_spring_scale_min` apareciam aqui mas **nunca eram
> lidos no código** (não faziam nada). Foram removidos do script e desta tabela.
> `maneuver_speed_min/max_ratio` passaram a ser aplicados de verdade.

### Rotação da Nave (Eixo +Z aponta pro controle) — `MovementSystem`

A nave rotaciona visualmente para a direção do controle (yaw para esquerda/direita, pitch para cima/baixo). A ponta (+Z/frente) aponta para onde o jogador está se movendo.

| Parâmetro | Valor | O que faz |
|---|---|---|
| `steer_yaw_deg` | **50.0** (override em `main.tscn`) | Rotação máxima em graus para os lados (eixo Y) ao mover esquerda/direita |
| `steer_pitch_deg` | **50.0** (override em `main.tscn`) | Rotação máxima em graus para cima/baixo (eixo X) ao mover para cima/baixo |
| `ship_rotation_offset_y` | **180.0** | Offset inicial da rotação Y. Use 180 se a nave estiver virada de costas (turbinas para a câmera) |
| `steer_rotation_smooth` | **8.0** | Suavidade da rotação (1/s; maior = responde mais rápido) |

**Sentido:** mover para a direita vira a ponta da nave para a direita; subir/descer inclina no sentido oposto (eixo Y invertido). Ao soltar os controles, a nave volta à posição reta suavemente.

### Câmera (terceira pessoa, estável) — `CameraFollow`

**Princípio:** a nave fica **sempre no mesmo ponto da tela**, em qualquer velocidade. X e Z acompanham a nave **sem suavização** (nada de lerp acumulado); só a altura (Y) é suavizada para conforto. O enquadramento vem do **ângulo de tela** (`ship_screen_offset_deg`), não de um ponto solto à frente — por isso não muda quando a câmera recua no boost/turbo.

| Parâmetro (export no `Camera3D`) | Valor padrão | O que faz |
|---|---|---|
| `follow_x` | **true** | Acompanha a nave em X (deixe ligado: a nave anda até ±864 u) |
| `follow_y` | **true** | Acompanha a altura da nave |
| `follow_z` | **true** | Acompanha o avanço (mantém a nave atrás da câmera) |
| `follow_distance` | **5.0** (padrão do script; confira o override em `ship.tscn`) | Distância base atrás da nave |
| `follow_height` | **0.0** | Altura acima da nave |
| **`ship_screen_offset_deg`** | **6.0** | **Controle de centralização**: graus da nave abaixo do centro da tela (0 = morto no centro) |
| `boost_z_lag` | 1.5 | Recuo no boost |
| `turbo_z_lag` | 2.5 | Recuo no turbo |
| `brake_z_lag` | 1.0 | Aproximação no freio/stun |
| **`max_boost_lag`** | **3.0** | **Teto inviolável do recuo** — 0 = nunca recua; total máx = 5 + 3 = 8 u |
| `min_follow_distance` | **3.0** | Distância mínima câmera↔nave (trava de segurança) |
| `lag_response` | 6.0 | Rapidez do recuo (1/s) |
| `drift_extra_lag` | 0.5 | Recuo extra durante a deriva do casco |
| `camera_follow_smooth` | **10.0** | Suavidade da altura (1/s; maior = segue mais rápido) |
| `camera_y_exact` | **true** | **Y exato**: câmera alinhada com a nave na altura (sem atraso/lerp). Se false, usa `camera_follow_smooth` |
| `sway_return` | 3.0 | Volta ao centro do balanço lateral |
| `opposite_input_sway` | **0.0** | **MVP: desligado** — deslocamento lateral oposto ao movimento (0 = horizonte estável para leitura em 0.5s) |
| `base_fov` | 75.0° | FOV normal |
| `boost_fov_delta` | +15.0° | FOV no boost (warp visual) → **90°** |
| `turbo_fov` | 100.0° | FOV no turbo extremo (visão de túnel NFS) |
| `brake_fov_delta` | -5.0° | FOV no freio → **70°** |
| `fov_response` | 1.0 | Velocidade da interpolação do FOV |
| `view_distance` | **1800.0** | Far plane (cobre horizonte máximo) |
| `speed_line_stretch_base` | **6.0** | **MVP: reduzido** — alongamento base das speed lines (teto 18.0 no turbo para não competir com leitura) |
| `shake_decay` | 6.0 | Quão rápido o shake de impacto some |
| `shake_damage_magnitude` | 1.0 | Intensidade do shake ao receber dano |
| `nfs_banking_intensity` | **0.12** | **Ligado** — intensidade do banking inercial (roll/pitch); 0 = desligado, 0.05 = leve, 0.1 = forte |
| `max_banking_roll_deg` | **6.0** | Roll máximo em graus nas trocas de faixa |
| `brake_pitch_deg` | **1.5** | Pitch no freio (graus, mergulho) |
| `turbo_pitch_deg` | **2.0** | Pitch no turbo (graus, levanta) |
| `banking_smooth` | **3.0** | Suavização do banking (maior = mais rápido) |

**Comportamento por estado** (distância atrás = `follow_distance` + recuo):
- **Cruzeiro**: 5,0 u atrás; FOV 75°.
- **Boost**: recua 1,5 u → 6,5 u; FOV até 90°.
- **Turbo**: recua 2,5 u → 7,5 u (teto de 8,0 u = 5 + `max_boost_lag`); FOV até 100°; speed lines esticam.
- **Freio/Stun**: aproxima 1,0 u → 4,0 u (nunca abaixo de `min_follow_distance` = 3); FOV 70°.
- **Deriva (drift)**: adiciona até 0,5 u de recuo extra (dentro do teto).

**Limites (o que impede a nave de "escapar"):**
- X e Z são **exatos** a cada frame — a câmera nunca fica para trás, mesmo a 480 u/s.
- `max_boost_lag` trava o recuo em 8,0 u de distância total; a nave nunca chega perto da lente.
- A mira é recalculada por ângulo todo frame, então a nave não sobe/desce na tela quando o recuo muda.

**Ajuste rápido no jogo:** abra `scenes/player/ship.tscn`, selecione `Camera3D` e mexa em:
- **`ship_screen_offset_deg`** → onde a nave fica na altura da tela (0 = centro; 6 = padrão; 10 = bem baixo).
- **`max_boost_lag`** → 0 = câmera colada (sem recuo); 2–3 = recuo leve; 5+ = "speed warp".
- **`follow_distance` / `follow_height`** → tamanho da nave e inclinação do olhar.
- **`camera_follow_smooth`** → subida/descida mais lenta (menor) ou mais rápida (maior).

**Medição (headless, 2026-12-07):** com 6° de offset a nave ficou em **0,568** da altura da tela no cruzeiro, **0,551** no boost, **0,536** no turbo e **0,573** no freio — sempre no mesmo lugar; desvio lateral `dx ≈ 0,15` (balanço) e **`dz = 0`** (Z exato).

---

### Comportamento Dinâmico da Câmera (Estilo NFS Arcade) — valores do código (MVP: banking desligado)

| Estado de Propulsão | Velocidade (u/s) | Target FOV | Z Lag (u) | Rotação Pitch/Roll Inercial | Sentimento Visual (NFS Feeling) |
|---|---|---|---|---|---|
| Freio de Emergência | 4.2 | 70° | -1.0 (Aproxima) | Pitch +1.5° (Mergulho) | Suspensão pesada, freio mecânico instantâneo |
| Cruzeiro / Padrão | 12.0 | 75° | 0.0 (Base) | Neutro (0°) | Leitura nítida dos obstáculos na grade 96×96 |
| Boost Normal | 120.0 | 90° | +1.5 (Recuo) | **MVP: 0° (banking desligado)** | Estabilidade acelerada |
| Turbo Extremo | 480.0 | 100° | +2.5 (Limitado por `max_boost_lag=3.0`) | Pitch -2° | Sensação de repuxo e velocidade crítica contida |

**Notas:**
- **Roll inercial (MVP: desligado):** `nfs_banking_intensity = 0.0`. Para ativar pós-G2: 0.05 = leve, 0.1 = forte. Aplica-se na direção oposta ao movimento lateral (X): ao virar para a esquerda, a câmera inclina levemente para a direita (força G).
- **Pitch** reage ao estado de propulsão: freio mergulha (+1.5°), turbo levanta (-2.0°).
- A rotação é aplicada **após** o `look_at` — a mira/horizonte permanece centralizada na nave; só a imagem inclina (efeito "força G" visual, não afeta gameplay).
- O recuo em Z continua **travado pelo teto `max_boost_lag`** (padrão 3.0): mesmo no turbo a nave não ultrapassa a margem do horizonte.
- **Speed lines** limitadas: `speed_line_stretch_base = 6.0` com teto 18.0 no turbo para não competir com leitura de obstáculos (Pilar 1).
- **Nudge do RS (MVP: sutil):** `camera_look_max_yaw_deg = 6.0`, `camera_look_max_pitch_deg = 4.0` para não atrapalhar enquadramento.

### Shader da Câmera (Pós-processamento) — `Camera3D` + `shaders/camera_post.gdshader`

A câmera aplica um shader de pós-processamento (CompositorEffect) para estilo arcade espacial. Todos os parâmetros são `@export` no Inspector da Camera3D.

| Parâmetro | Valor padrão | O que faz |
|---|---|---|
| `use_camera_shader` | **true** | Liga/desliga o shader de pós-processamento |
| `vignette_strength` | **0.4** | Escurece as bordas da tela (foco no centro) |
| `vignette_size` | **0.6** | Tamanho da área central limpa |
| `vignette_smoothness` | **0.4** | Suavidade da transição da vignette |
| `chromatic_aberration` | **0.015** | Separação RGB nas bordas (sensação de velocidade) |
| `chromatic_center` | **0.5** | Centro da aberração cromática |
| `film_grain_strength` | **0.08** | Intensidade do ruído de filme |
| `film_grain_size` | **3.0** | Tamanho do grão |
| `motion_blur_strength` | **0.0** | Força do motion blur (desligado no MVP; o céu já faz speed lines) |
| `motion_blur_samples` | **16.0** | Número de amostras do motion blur |
| `contrast` | **1.05** | Contraste da imagem |
| `saturation` | **1.1** | Saturação das cores |
| `lift` | `Color(0,0,0,1)` | Sombras (color grading) |
| `gamma` | `Color(1,1,1,1)` | Meios-tons (color grading) |
| `gain` | `Color(1,1,1,1)` | Luzes (color grading) |

**Arquivo:** `res://shaders/camera_post.gdshader`  
**Nota:** headless (renderer dummy) pula o shader automaticamente. Funciona apenas com renderer real (janela/editor).

---

### Entrada (Input) — modular

| Dispositivo | Mapeamento | Detalhe |
|---|---|---|
| **Teclado** | A/D, ←/→ (lateral); W/S, ↑/↓ (vertical); Shift (acelerar), Ctrl (frear); T + Shift (turbo); Espaço/Enter/R (restart) | nativo via InputMap |
| **Xbox 360 (PC)** | D-pad + analógico esquerdo (lateral/vertical); LB (frear), RB (boost), **RT (turbo)**, **RB + RT (overdrive)**; Start (pausa), Back (restart) | Godot detecta automaticamente |
| **Mouse** | clique nas 4 zonas da tela (cima-baixo × esq-dir); botão direito + Shift (turbo) | convertido em ações via `_input` |
| **Touch (mobile)** | toque nas 4 zonas da tela | `emulate_mouse_from_touch = true` + handler explícito |

**Ações registradas** (`scripts/input/input_manager.gd`): `move_left`, `move_right`, `move_up`, `move_down`, `boost`, `brake`, `turbo`, `restart`, `pause`, `camera_look_x`, `camera_look_y`, `camera_recenter`, `aim_mode`, `special_weapon`, `weapon_next`, `stabilize`, `lock_target`.  

**Turbo:** **RB + RT** (combo) = turbo / overdrive (`turbo_max_multiplier = 60` no `main.tscn`; o padrão do script é 40). RT sozinho não dispara turbo. A nave fica verde-amarelada `#9ACD32` no turbo; a câmera afasta até +6 m proporcionalmente à velocidade real (travada por `max_boost_lag`). Curva do gatilho turbo: `trigger_curve_turbo = 1.8`; limiar de ativação: `0.3`.  

**RS (analógico direito):** nudge de câmera no modo voo; mira (retículo) no modo arma (`aim_mode` export). Soltar = volta ao centro. **R3 / C** = recentraliza imediato.  

**Arma especial:** A / E = tiro carregado (já implementado).  
**Estabilizar:** L3 / Z = chama `disarm_drift()` no casco.  
**Pausa:** Start / Esc = HUD pausa.  

---

#### Checklist (ordem de prioridade — estado atual)

- **P0 — Base:** ✅ InputMap limpo | ✅ Turbo combo RB+RT (RT sozinho não dispara) | ✅ Deadzones (stick 0.10, gatilho 0.05) | ✅ Boost/turbo proporcionais
- **P1 — Câmera/Fluxo:** ✅ Ações `camera_look_*` (RS) | ✅ Nudge sutil (yaw 6°/pitch 4°) + retorno ao centro | ✅ Recentralizar R3/C | ✅ Pausa Start/Esc | [ ] **P1.5 testar mover+olhar sem perder a nave (manual)**
- **P2 — Combate/Mira:** ✅ `aim_mode` por contexto (câmera pronta) | [ ] Lock-on Y/Tab (ação preparada) | ✅ Arma especial A/E (tiro carregado) | ✅ Freio analógico LT | ✅ Contexto RS câmera/mira (base pronta, retículo no HUD pronto para uso) | ✅ **Armas desligadas por padrão** (`enable_weapons=false`)
- **P3 — Polimento:** [ ] Trocar arma B/Q (ação preparada) | ✅ Estabilizar L3/Z → `disarm_drift` | ✅ Sensibilidade por modo (MovementSystem) | ✅ Preferências `user://settings.cfg` (Globals + câmera aplica) | [ ] **Recorde local + menu mínimo + 1 loop + 3 SFX** (restart já ligado)

---

### Resumo dos valores de balanceamento (onde mexer)

| Sistema | Arquivo | Grupo no Inspetor | Parâmetros-chave |
|---|---|---|---|
| **Propulsão** | `vehicle_controller.gd` | Modo Cruzeiro / Boost / Turbo / Freio / Inércia / Grade | `speed`, `boost_speed_ratio`, `turbo_max_multiplier`, `accel_time`, `brake_time`, `coast_time_per_ratio`, `grid_columns`, `grid_rows` |
| **Movimento X/Y** | `movement_system.gd` | Atrito lateral por modo / Zona Morta / Controle de direção / Recuperação | `lateral_friction_*`, `friction_damping_share`, `inner_deadzone`, `outer_deadzone`, `axial_deadzone`, `steer_gain_*`, `maneuver_speed_min/max_ratio`, `ship_position_smooth`, `control_recovery_time`, `recovery_input_scale_min` |
| **Câmera** | `camera_follow.gd` | Eixos / Enquadramento / Recuo por Estado / Balanço / FOV / Estilo NFS / Impacto | `ship_screen_offset_deg`, `follow_distance`, `follow_height`, `max_boost_lag`, `min_follow_distance`, `boost_z_lag`, `turbo_z_lag`, `lag_response`, `camera_follow_smooth`, `base_fov`, `boost_fov_delta`, `turbo_fov`, `nfs_banking_intensity`, `banking_smooth` |

> **Regra do projeto:** tudo que o designer precisa ajustar fica como `@export` com descrição `##` em português no script. Não há valores hardcoded de balanceamento.

---

## MVP — o que entra na v1 (estado atual ✅ = feito, 🟡 = base pronta falta ajuste, ❌ = pendente)

- ✅ Nave fixa no limiar próximo; fluxo de obstáculos avança em Z na velocidade de voo (antes: `Path3D` + wrap contínuo)
- ✅ Aceleração (Shift/RB) e frenagem (Ctrl/LB) com curva exponencial por tempo (até 120 u/s)
- ✅ Controle lateral e vertical preciso, com velocidade de manobra igual à de propulsão (sem rotação 360° *ativada pelo jogador*, sem Barrel Roll na v1)
- ✅ Estrelas esticadas (speed lines) proporcionais à velocidade: pontos viram riscos radiais no boost, com brilho compensado e sem deriva azimutal (o céu não gira em torno da nave)
- ✅ Speed lines não giram: ponto de fuga fixo na direção da spline (+Z), sem seguir a inclinação da câmera
- ✅ Perda de estabilização (RCS) por velocidade em 3 estágios, armada **quando o controle ativo termina** (Shift solto e movimento em X/Y parado) e desarmada ao acelerar ou manobrar de novo: firme (>40%), tremor com controle pesado (40–10%), deriva total com controle perdido até acelerar/manobrar (<10%); damping angular 4→0, giro aleatório proporcional e alinhamento suave ao horizonte ao recuperar. Enquanto a nave se move em X/Y, **não há deriva**
- ✅ Giro leve sobre si mesma na deriva profunda (cruzeiro 12 u/s ou piso do freio 4,2 u/s): eixo longitudinal do casco, 0,35 rad/s, câmera/mira fixas
- ✅ Nariz do casco aponta (yaw/pitch visual) para a direção do movimento em X/Y, composto com o tombamento sem girar a câmera
- ✅ Entrada modular: teclado, Xbox 360, mouse e touch
- ✅ 9216 faixas (grade 96×96) com resposta imediata e área ampliada (±864/±576)
- ✅ Controlador de IA (Tab para alternar) — avaliação esparsa, zero latência
- ✅ Obstáculos por raio da câmera; cull apenas por frustum; spawn no limiar do horizonte (1100 u + 4 s × v) com zona de segurança de 750 u e surgimento suave de 3,5 s
- ✅ Corpos sorteados entre **6 tiers** (micro 34%, pequeno 29%, médio 20%, grande 12%, gigante 4%, monstro 1%) a partir de templates pré-gerados e pool
- ✅ Todo spawn é um aglomerado de **2–6 partes** (0,30–0,80) com escala de 0,5× a 2× a nave; as peças são espalhadas por tier para preservar os diâmetros planejados (62 m a 13 km) e um núcleo rochoso preenche o interior; cada colisão arranca 1–6 partes e gera estilhaços
- ✅ Classificação astronômica com nave de 130 m (1 u = 65 m): tiers vão de 62 m (micro/pequeno) a 10–13 km (monstro/**grande**); `tiers[].astro_class`, `obstacles[].diameter_m/astro_class` e `asteroid_classes` na telemetria
- ✅ Ao desmembrar abaixo de 3 partes o corpo encolhe e sai do grupo; estilhaços encolhem e fazem fade alpha antes de sumir
- ✅ Forma geométrica de cada parte sorteada entre tetraedro (4 triângulos equiláteros), hexaedro (6 quadrados) e octaedro (8 triângulos equiláteros)
- ✅ No impacto cada estilhaço se divide em 1, 2 ou 3 pedaços menores (escala 1,0 / 0,707 / 0,577), com densidade ×0,5 e limite rígido de 50 vivos
- ✅ Escala de impacto por tier (8 tiers): resultado de um único impacto nave↔asteroide baseado em massa × velocidade²
  - Tiers 1–3 (micro, pequeno, medio): fragmentam no 1º impacto (lasca 1–3 níveis)
  - Tiers 4–8 (grande, enorme, gigante, colossal, monstro): resistem ao 1º impacto; nave sofre dano proporcional à energia
  - Monstro requer tiro carregado (charged) para sofrer dano; impacto comum não lasca
  - Documento completo: `memoria/relatorios/escala-impacto-8-tiers.md`
- ✅ Turbo RB+RT: até `turbo_max_multiplier` (60 no `main.tscn`, 40 por padrão) em rampa, decay 4 s, `turbo_cooldown` (3 s na cena), cor `#9ACD32` e câmera até +6 m (travada por `max_boost_lag`)
- ✅ Deriva e rotação perpétuas sem arrasto; estilhaços com lifetime de 8 s (v1)
- ✅ Colisão com varredura de segmento (sem tunelamento a 120 u/s)
- ✅ Corte de motor + recuo real no eixo Z: nave e obstáculo se repelem em sentidos opostos
- ✅ Ricochete reforçado: reflexão no normal com desvio lateral até 60 u/s, câmera/mira fixas
- ✅ Colisão entre spawns com a mesma cadeia de regras (impulso, torque, desmembramento, fragmentação)
- ❌ Spawns em grupos convergentes: **recurso removido do código** (2026-12-13). Cada spawn é um corpo procedural único; os exports `cluster_*` e `obstacle_near_*` foram apagados.
- ✅ Checkpoint com multiplicador (sem timer)
- ✅ Timer removido: morte só por `collision_meter`
- ✅ Morte + reinício automático em 1 s renovando o fluxo no limiar distante
- ✅ Câmera 3D estável (sem rotação com a nave; X/Y rígido, com lag/FOV sutil só em Z)
- ✅ NFS camera: FOV tiers (75/70/90/100°), **MVP: roll inercial desligado** (ativar pós-G2), pitch freio +1.5°/turbo -2°, aplicado após `look_at`
- ✅ RS nudge (voo) / retículo (mira) com `aim_mode`; recentraliza R3/C
- ✅ Pausa (Start/Esc), arma especial (A/E carregado), estabilizar (L3/Z → disarm_drift)
- ✅ Banking visual no casco (`ship_tumble`): roll do input direto, `max_bank_angle` export
- ✅ Movimento imediato (sem spring/lerp) — fixou "travado/engasgado"; stun só decai velocidade residual
- ✅ Preferências salvas em `user://settings.cfg` via `Globals`; câmera aplica no `_ready`
- 🟡 Pontuação (distância × multiplicador); **recorde local pendente**
- ❌ **1 loop de música + 3 efeitos** (checkpoint, colisão, morte)
- ❌ **Menu mínimo: jogar / recorde**
- ✅ **Tecla `restart` ligada ao `_restart()`** (R / Enter / Back no gamepad — já no InputMap e vehicle_controller.gd:1078)
- ✅ **Armas desligadas por padrão** (`enable_weapons = false` no `VehicleController`; hitscan/tiro carregado são ferramentas de debug)
- ✅ Aglutinamento por tiers de 2–6 partes (0,30–0,80), escala 0,5–2×, massa/inércia proporcionais
- ✅ Setores com seed estável, templates pré-gerados, ativação por vizinhança, hibernação (>500 u) e LOD visual (>700 u)
- ✅ Desmembramento por colisão: arranca um módulo periférico antes do núcleo
- ✅ Zona de segurança de 750 u e fade alpha dos estilhaços (v2)

---

## Modo IA (AI play mode)

- **Toggle:** Tab (registrado no `input_manager.gd`).
- **Comportamento:** a IA lê os obstáculos próximos (grupo `"obstacle"`) e avalia apenas as faixas candidatas (centro, atual, arredores dos obstáculos e rotas de escape), não toda a grade. Simula input via `Input.action_press()` — reusa a lógica do `vehicle_controller`.
- **Escalabilidade:** o custo por frame cresce com o número de obstáculos, não com o tamanho da grade; `grid_columns`/`grid_rows` são exportados para expansão futura sem reescrita.
- **Indicador visual:** nave verde = IA ativa, vermelha = jogador.
- **Latência:** zero (roda dentro do `_process`).
- **Limitação:** heurística simples. Não aprende. Para ML de verdade, seria necessário exportar o modelo e rodar via GDExtension (fora do escopo do MVP).

---

## Colisão (física, não morte instantânea)

A colisão **não mata**. Aplica física entre dois corpos:

| Princípio | Aplicação |
|---|---|
| **Conservação do Momento Linear** | `m1·v1 + m2·v2 = m1·v1' + m2·v2'` |
| **3ª Lei de Newton (Ação-Reação)** | impulso na nave = -impulso no obstáculo |
| **Impulso elástico** | `J = -(1+e) · v_rel·n / (1/m1 + 1/m2)` |
| **Restituição efetiva** | `e = √(e_nave · e_obstáculo)`, 0 = amassa/gruda, 1 = elástico |
| **Massa compartilhada** | `m = densidade × escala³ × Σ tamanho_parte³` (`BodyProperties`, usado por nave, obstáculo e estilhaço) |
| **Corte de motor** | o impacto zera a potência (`collision_power=0`) durante o stun de 1 s |
| **Recuo no eixo Z** | a nave perde até 85% da velocidade com o mesmo `J`; o obstáculo é empurrado em sentido oposto |
| **Colisão entre spawns** | pares de obstáculos usam a mesma cadeia; a velocidade recém-adquirida propaga o impacto em cadeia |
| **Transferência de torque** | contato fora do centro (`de raspão`) vira tumbling nos dois corpos |
| **Fragmentação** | energia no centro de massa acima do limite do material gera estilhaços à deriva |
| **Separação** | penetração empurra os corpos apart; sem impulso repetido no cooldown |

**Decisão de gameplay: arcade com física real por trás.** A nave leva dano, recebe um tranco **visual** limitado (`max_impact_jolt=30`), a câmera sacoleja sem girar e o casco dá um tranco que o RCS corrige — a **mira/horizonte nunca são perdidos**. Os dois corpos se repelem de fato: com `impulse.z=-932` a nave cai de 120 para ~9 u/s enquanto o obstáculo sai a +93 u/s. O obstáculo recebe o impulso real (nave 10 kg vs. asteroide gigante ~1400 kg → quase não se move). Obstáculos também colidem entre si (deriva inicial sem arrasto) e repetem a mesma cadeia — um impacto da nave pode empurrar um corpo contra o seguinte. A nave perde controle por `stun_duration` (1 s); o jogador deve recuperar o controle para evitar novas colisões. Morte só por `_collision_meter >= 100`; colisões em cooldown ou com a nave já se afastando não somam dano. A detecção é contínua entre a posição anterior e a atual da nave, então mesmo um impacto a 480 u/s é registrado.

**Classes:** `BodyProperties` (`scripts/physics/body_properties.gd`) centraliza escala, densidade, restituição, rigidez e limiar de quebra; `Obstacle` usa `apply_impulse(impulse, point)` (com torque) e se move sem arrasto no vácuo; `Debris` (`scripts/gameplay/debris.gd`) são estilhaços não-letais em linha reta com giro permanente (Síndrome de Kessler).

### Danger Level (0–100)

Ajuste interno de dificuldade, exibido no HUD como referência para o jogador. Escala 0–100, sobe gradualmente com progresso (`danger_ramp_per_100m`). Efeitos: aumenta frequência de spawns (reduz `avg_interval_s` efetivo), aumenta velocidade (`_danger_speed_mult`) e desloca pesos para tiers maiores. Ajuste suave em runtime.

### Perímetro de letalidade 3D dinâmico

Regra de gameplay e economia: o perigo acompanha a nave, eliminando o desvio trivial "só sair da frente".

| Regra | Definição |
|---|---|
| **Volume** | Esfera 3D cobrindo largura, altura e profundidade (X/Y/Z). |
| **Posição** | Nave encostada na parede traseira do volume; maior parte do volume fica à frente. |
| **Centro** | `C = ship_pos + (0, 0, lethal_radius - lethal_rear_margin)`. |
| **Letal/fake** | `dist(obs, C) <= R` => letal; fora => fake/visual (sem dano à nave). |
| **Gatilho** | Ao cruzar margem da faixa; sem aviso visual. Radar cobre sinalização. |
| **Meteoros** | Excluídos da regra (spawner/comportamento próprio). |
| **Economia** | Pares fora do perímetro letal trocam impulso/separação, mas não quebram nem geram flash (`can_shatter` exige os dois corpos letais e já materializados): sem avalanche de splits no horizonte, sem remover densidade visual. |

**Aspectos técnicos:** `vehicle_controller.gd` calcula o volume, reavalia letalidade em evento de margem de faixa + refresh periódico leve (0,2 s) para capturar entrada por fluxo Z. `Obstacle.set_lethal_state()` troca `lethal` e material preservando emerge/fade. Fake continua sendo nó real (pode virar letal), portanto o preenchimento visual barato de fundo permanece no `AsteroidBelt` MultiMesh; o perímetro governa a zona interativa.

---

## Meteoros — categoria balística (implementada, em evolução)

Meteoros são **categoria separada** de asteroides: spawner próprio (`SpawnerMeteoros`), entidade própria (`meteor.gd`, estende `Obstacle`), alerta visual (`meteor_alert.gd`) e telemetria própria.

#### Estado atual no código (`SpawnerMeteoros`/`meteor.gd`):
- Spawner separado: intervalo `2.33–4.67 s`, `max_active=18`, `spawn_distance=1000`, `despawn_radius=1500`, `despawn_behind=180`.
- Velocidade: `2.0–4.0×` a velocidade de cruzeiro da nave, interceptando rota futura.
- Variantes: `errante` 60%, `chuva` 28%, `mineral` 12%.
- Corpo: 1–3 partes compactas, nariz alongado; material emissivo (laranja/mineral amarelo).
- Alerta: `MeteorAlert` (CanvasLayer) mostra seta/ETA na borda (`WARN_SECONDS=3.0`).
- Áudio de aproximação: previsto, atualmente comentado no spawner.
- Colisão em cadeia/explosão em cone/espólio mineral: comportamento-alvo, validar contra implementação atual antes de documentar como concluído.

**Identidade:** asteroide = obstáculo de cenário em deriva lenta; meteoro = ameaça balística de alta energia. Trajetória reta e veloz, com pouca ou nenhuma rotação de desvio, cortando a rota da nave em vez de flutuar nela.

---

## Cinturão de Asteroides — implementado no jogo principal

> Status (2026-12-13): integrado em `scenes/main.tscn` como nó `CinturaoFundo` (`asteroid_belt_layer.gd`). As cenas de teste e o teste `test/asteroid_belt_check.gd` foram removidos; a fonte de verdade agora é o nó da cena principal.
> Medidas atuais: 2.074 u de largura (1,2× a grade), altura interpolada pela distância (30 u no horizonte → 1.000 u perto), `z_near = -800`, `z_far = -1740` (dentro do far plane de 1.800) e `instance_count = 2.200`. A lente vesica piscis continua desligada (`lens_enabled = false`).
> **Custo:** 1 draw call. A deriva das pedras é feita no shader (antes 15.000 instâncias eram reescritas na CPU a cada frame).

- **Surgimento:** nasce muito longe, no horizonte, como algo **minúsculo** (quase uma linha/pontos), em fade-in suave — nunca aparece de repente.
- **Forma/abertura:** surge como uma **lente alongada (vesica piscis alongada)** no centro e vai se abrindo com a aproximação, até tomar a tela. Quando a nave está dentro do cinturão, a faixa cobre **1,2× a grade de movimento** em largura (2074 u) e até **2000 u de altura** perto da nave (60 u no horizonte).
- **Continuidade:** campo contínuo, sem cortes/interrupções. Profundidade 0 = infinito (o cinturão não termina).
- **Densidade e escala:** longe começa ralo (pontos/grupos de pontos); ao avançar a densidade aumenta e os asteroides passam a ser desenhados por completo, com material, até preencher a grade. Asteroides **maiores no centro** e **menores nas bordas** (em ambos os eixos), com exceções aleatórias pouco frequentes.
- **Perigo antes da entrada:** os asteroides que antecedem a entrada do cinturão não vêm de encontro à câmera — seguem a faixa.

---

## "Não faremos" (v1) — lei até o deploy

- Rotação 360° (Roll/Pitch/Yaw) **ativada pelo jogador**
- Combate (tiro, inimigos dinâmicos, projéteis) — *arma hitscan e tiro carregado existem mas são "ferramentas de teste", não loop de gameplay*
- Coletáveis/espólios
- Múltiplas naves
- Múltiplos trechos de pista
- Narrativa ou diálogos
- Multiplayer
- Mobile
- Conquistas
- Tradução (só pt-BR na v1)
- Dash, power-ups

> **Nota:** a arma hitscan (Espaço/F/clique/X) e o tiro carregado (A/E) estão no código como ferramentas de debug/teste de desmembramento. Não fazem parte do loop do MVP. Podem ser desligados no Inspector (`VehicleController` → `enable_weapons = false`).

---

## Direção de arte

| Item | Decisão |
|---|---|
| Paleta | 2–3 cores + brilho (preto, ciano, magenta) |
| Estilo | low-poly, silhuetas fortes, sem textura pesada |
| Fundo | céu procedural de estrelas (shader `shaders/space_sky.gdshader`), leve, sem textura |
| Legibilidade | perigo = quente; caminho = frio; fundo sem void |
| Performance | GL Compatibility, LOD simples, < 4 GB VRAM |

### Céu procedural (atualizado 2026-12-05)

- Shader `res://shaders/space_sky.gdshader` aplicado como `Sky`/`ShaderMaterial` no `WorldEnvironment` (`res://scenes/world/environment.tres`), sem texturas e sem custo de CPU relevante.
- Controles na engine (Inspetor): `sky_color`, `star_density`, `star_brightness`, `star_threshold`, `star_size`, `speed_lines`, `speed_line_stretch`.
- `camera_follow.gd` alimenta `speed_lines`/`speed_line_stretch` conforme a velocidade (efeito de velocidade no céu). Ajuste visual feito no Inspetor, não no código.

---

## Áudio (pendente para G2)

- 1 loop synthwave/ambient de 30–60 s.
- Checkpoint: arpejo ascendente.
- Colisão: impacto curto.
- Morte: queda de tom.

---

## Referências

| Jogo | O que pegar |
|---|---|
| *Tempest* / *Rez* | movimento no eixo 3D |
| *Alto's Odyssey* | fluxo e sensação de velocidade |
| *Subway Surfers* | linguagem de runner |

---

## Riscos

| Risco | Mitigação |
|---|---|
| Escopo 3D crescer | a lista "não faremos" é lei até o deploy |
| Performance na RX 570 | GL Compatibility + low-poly + LLM parado nos testes |
| Câmera desorientar | horizonte fixo, sem rotação com a nave (testar no G2) |
| Dificuldade injusta | espaçamento mínimo garantido + curva por velocidade |

---

## Visão de longo prazo (não é MVP)

O GDD completo (checkpoint racer + rail shooter com rotação 360°, combate dual, 9 trechos) fica como **Voidra 2.0**. Só depois que o MVP 3D provar o loop.

- **Cometas (pós-MVP):** corpos gigantes com cauda longa que alteram a gravidade/física local. Não fazem parte da base oficial de corpos celestes (asteroides + meteoros) e só entram depois do MVP; se entrarem, a primeira versão é visual (cauda), sem campo gravitacional.

---

## Critério do G1

> Explico o jogo em 1 frase e o loop em 3 passos, sem gaguejar.

**Frase:** "Voidra é um corredor espacial 3D onde você desvia, chega ao checkpoint e sobrevive com o collision meter."

**Loop:** desvie → chegue → sobreviva.

---

## Roadmap — Drag / Linear Damping (Fase 2, **não implementado no MVP**)

> A numeração 2.1/2.2/2.3/2.4 abaixo é do plano de movimento; não confundir com as fases do `CHECKLIST-JOGO.md`.

Duas configurações possíveis, aplicadas **somente aos eixos locais X/Y e ao futuro Barrel Roll**, nunca ao avanço frontal (Z):

| Modo | Drag / Linear Damping | Comportamento |
|---|---|---|
| Simulação / Realista | 0,0 a 0,2 | A nave desliza quase infinitamente; exige freio manual (ré). |
| Espacial Clássico (Arcade) | 0,5 a 1,5 | Derrapa um pouco nas curvas e para suavemente em 1–2 s ao soltar. |

- **Regra de ouro:** o avanço na spline permanece constante (rail shooter / checkpoint racer) e a câmera, estável. A alternância de damping nunca mexe no eixo Z.
- **MVP v1 (agora):** movimento lateral 100% preso e responsivo — o `ship_position_smooth=9.0` atual já mantém o estilo Star Fox. Os modos acima ficam guardados; nenhuma mudança de gameplay nesta versão. A única novidade visual é o lag de Z/FOV da câmera descrito antes, que não cria inércia lateral.
- **Fase 2.1 (base e câmera):** X/Y com damping alto (3,0–5,0) ou `move_toward` direto na velocidade lateral; ao soltar a tecla, a nave trava na faixa. A câmera já interpola Z/FOV no boost/freio; aplicar `lerp`/`smooth_damp` leve também em X/Y (em `_physics_process`) fica para esta fase.
- **Fase 2.1/2.3 (drift de esquiva):** ao usar Boost/Esquiva Lateral ou Barrel Roll, damping cai para `0,1` e a nave escorrega pela tela enquanto o jogador continua atirando em linha reta; ao soltar, volta para `4,0`.
- **Fase 2.2 (dano/empurrão):** raspar detrito ou levar tiro pesado reduz o damping lateral por 1 s e aplica `apply_central_impulse` — a nave derrapa até o computador de bordo retomar o controle.
- **Fase 2.3/2.4 (coletáveis/zonas):** Overdrive ou trechos como tempestade iônica alteram o damping, deixando a nave mais solta e rápida nas curvas e aumentando o risco de errar o checkpoint.

---

## Arquitetura técnica (duas categorias)

| Categoria | Definição | Onde fica | Exemplos Voidra |
|---|---|---|---|
| **Declarável no Editor** | Tudo que o Godot consegue representar/configurar no editor | `.tscn`, Inspector, *Node -> Signals*, `.tres`, animações | Main/Track/Follower/Ship, HUD, spawners como nós, WorldEnvironment, materiais, exports, sinais estáticos |
| **Runtime Obrigatório** | Só o que o editor não comporta de forma alguma; depende de execução | GDScript mínimo | Spawn/pool de obstáculos, meteoros, debris, lógica por frame, colisão, IA, rede/TCP, procedural em runtime |

**Regra:** na dúvida, trate como Declarável no Editor. Código só quando o editor não comporta.

---

## Glossário de scripts (`.gd`)

### `body_properties.gd` — a "ficha física" de um corpo
Resource compartilhado por nave, obstáculos e estilhaços. Define massa, raio, elasticidade (restitution), rigidez, fragilidade e partes. Massa = densidade × escala³ × **Σ tamanho³** das partes (o volume do corpo é o volume real dos módulos). `calibrate_part_volume()` normaliza raio e densidade por tier para raio/massa de referência não mudarem; a inércia acompanha o raio de colisão efetivo. `roll_parts(count, min, max, rng)` aceita um RNG opcional para gerar templates determinísticos. Usado em colisões, torque e fragmentação.

### `obstacle.gd` — o obstáculo (asteroide/aglomerado)
O "inimigo" que vem até a nave. Nasce no horizonte como aglomerado de **2–6 partes** (por tier), flui em linha reta, gira livremente (Dzhanibekov). Ao ser atingido, ganha velocidade/torque e pode perder módulos (que viram estilhaços). Quando cai abaixo de 3 partes após um desmembramento, desmonta e some (0,35 s). `reset_for_pool()` e `rebuild_tumble()` preparam o nó reciclado; hiberna (>500 u) e usa LOD visual (>700 u). Nasce com `begin_emerge()` (escala 0,12→1 e alpha 0→1 em 3,5 s), atualizado pelo controller mesmo enquanto hibernado. Registra `obstacle_shrinking`, `obstacle_impulse`, `obstacle_lod_changed`.

### `debris.gd` — o estilhaço (fragmento)
Pedaço que sobra quando um obstáculo perde parte ou fragmenta. Nasce com velocidade/direção aleatórias (3D normalizada × magnitude aleatória) e densidade ×0,5 da origem. Pode se dividir em 1–3 pedaços menores (sem recursão). Encolhe e faz fade alpha nos últimos 1,5 s de ~8 s de vida; limite rígido de 50 vivos. Registra `debris_spawned`, `debris_split` (com `velocity`), `debris_shrinking`.

### `tumble_integrator.gd` — rotação livre (Dzhanibekov)
Simula um corpo rígido assimétrico girando no vácuo (sem torque/arrasto). Eixo intermediário é instável → inverte periodicamente (Efeito Dzhanibekov). Integra com RK4 em subpassos curtos. Limita giro a 30 rad/s. Usado por nave (Hull), obstáculos e estilhaços.

### `vehicle_controller.gd` — o controller principal (nave + spawn + colisão + score)
O "cérebro" do jogo. Mantém a nave fixa (progress=0), faz o fluxo de obstáculos descer em Z, spawna/remove obstáculos no limiar, detecta colisões (swept sphere), resolve impactos obstáculo↔obstáculo, fragmenta, acumula score/checkpoint. Gerencia boost (Shift/RB), freio (Ctrl/LB) e turbo (RB+RT, 40×/480 u/s), além de setores seedados, templates, pool, LOD/hibernação e cor da nave. Telemetria: `vehicle_ready`, `ship_obstacle_collision`, `fragmentation`, `obstacles_replenished`, `sector_changed`, `spawn_state`.

### `camera_follow.gd` — a câmera (terceira pessoa)
Segue a nave com lag/FOV dinâmico. `view_distance=1800`. Lag por estado: boost +1.5 m, freio +1.0 m, turbo proporcional à velocidade real até +2.5 m (travado por `max_boost_lag=3.0`). Horizonte fixo (sem rotação com a nave). Frustum usado pelo cull de obstáculos/estilhaços. NFS banking: roll inercial oposto ao X (até 12°), pitch freio +1.5°/turbo -2°, aplicado após `look_at`. RS nudge/retículo com `aim_mode`.

### `asteroid_model.gd` — malhas procedurais
Gera as malhas dos asteroides e dos perigos do cinturão (icosaedro deformado). Antes havia um `polyhedron_mesh.gd` com tetraedro/hexaedro/octaedro; o arquivo foi removido, e o nome antigo ficava nesta lista.

### `ship_tumble.gd` — rotação do casco (Hull)
Controla a rotação visual do casco (não da nave/câmera). Idle spin (0,35 rad/s), Dzhanibekov, estabilizador RCS em 3 estágios, torque por impacto, banking visual do input (`max_bank_angle` export). Apenas o Hull gira; Ship e câmera ficam fixos. `disarm_drift()` chamado por L3/Z.

### `input_manager.gd` — entrada do jogador
Registra ações (move_left/right/up/down, boost, brake, turbo, restart, pause, camera_look_x/y, camera_recenter, aim_mode, special_weapon, weapon_next, stabilize, lock_target) e logs de input.

### `voidra_flight_hub.gd` — hub de voo (velocidade)
Hub `Node3D` cujos módulos `FlightEngine`/`FlightSteering` vivem na cena (`%FlightEngine`/`%FlightSteering`, ajustados no Inspector). Cobre o contrato `setup()` do addon, converte `-Z` em `+Z` e expõe `thrust_ratio()`, `steer_axes()` e `set_power()`; o vehicle_controller usa isso para calcular `_flight_speed`.

### `game_server.gd` — servidor TCP (127.0.0.1:7777)
Servidor JSON por linha para controle remoto: `state`, `move_*`, `ai_toggle`, `logs`, `log_config`, `log_stats`, `log_clear`. Usado para jogar via script e capturar logs.

### `voidra_logger.gd` — logger central
Logger estruturado: console + arquivo + ring buffer (1500 entradas). Níveis TRACE/DEBUG/INFO/WARN/ERROR. Configurável via TCP (`log_config`). Flush a cada 64 linhas e no fim.

### `ai_controller.gd` — IA do jogador
Piloto automático que desvia de obstáculos. Telemetria: `ai_ready`, `ai_toggled`, `ai_frame`, `ai_decision_changed`, `ai_action`.

### `globals.gd` — sinais globais (autoload)
Autoload que centraliza o estado global e os sinais de comunicação entre nós. Guarda `score`, `high_score` e `time_left`. Emite `score_changed(value)`, `player_died` e `checkpoint_reached`. Registra `globals_ready`, `signal_score_changed`, `signal_player_died`, `signal_checkpoint_reached`. É o "quadro de avisos" do jogo: qualquer nó pode ouvir e reagir a esses eventos. **Salva/carrega preferências em `user://settings.cfg`**.

---

## Próximo passo (para fechar G2)

**Fases 0 e 1 fechadas; protótipo da Fase 2 em andamento:** nave fixa com fluxo de obstáculos, grade 96×96, IA, colisão com momento/torque/fragmentação, céu procedural, boost 120 u/s e turbo RB+RT até 480 u/s já funcionando.

**Falta para o G2 (em ordem de prioridade):**
1. **Recorde local** (`globals.gd` já tem `high_score`, falta persistir e mostrar no menu)
2. **Áudio**: 1 loop de música + 3 SFX (checkpoint, colisão, morte)
3. **Menu mínimo**: jogar / recorde
4. **Playtest de 2 minutos** avaliando diversão e leitura (inclui P1.5: mover + RS olhar)

O roadmap de damping acima entra depois que o loop provar diversão; nenhuma mudança de gameplay nesta versão.

---

## Histórico Arquivado (versões antigas — não reflete o código atual)

<details>
<summary>Clique para expandir versões obsoletas (v1, v2, 2026-12-03, etc.)</summary>

### v1 — conceito original (2026-11)
- Grade 72×72, passo 18/12, limites ±648/±432
- `lane_damping=16` (mola/amortecedor)
- Wrap 0→100 em spline
- 2–20 partes por asteroide, 16 templates
- Câmera `view_distance=600`, recuo até +6 m no turbo
- Turbo 40×/480 u/s mas sem `max_boost_lag` hard ceiling

### v2 — setores + 64 templates (2026-11-29)
- 8 tiers (micro..monstro), 8 templates por tier = 64
- Partes por tier: micro 2, pequeno 4, médio 6, grande 8, enorme 10, gigante 12, colossal 14, monstro 16
- `avg_interval_s` exponencial por tier (2s..45s)
- Divisão exponencial ao quebrar (2 do tier abaixo)
- Casca de Fibonacci deformada por 5 lobos, núcleo rochoso 320 triângulos
- Desmembramento por tiro (hitscan), 10 módulos/tiro, 5 tiros/s, alcance 600 u, cone 45°
- `fused_cluster` ativo

### Atualização 2026-12-03 (branch `hybrid-flight`)
- Movimento suave lateral, não volta ao centro sozinha, recuperação suave do impacto
- Câmera segue suave e puxa lado oposto do movimento
- Grade 96×96
- `scenes/gameplay/asteroid.tscn` + tiers `t1/t2/t3`, forma aleatória com `distortion_strength`
- Split em cena (`next_tier_scene`), até `min_split_scale`
- `SpawnerAsteroides.asteroid_scene` ligado em `asteroid.tscn` na `main.tscn`
- Perigo extremo exponencial depois do nível 100 (`danger_extreme_enabled`)
- `fused_cluster` removido/desligado
- `VoidraLog`, `PERF` ativo; `GameplayRecorder` desligado
- **Não validado:** visual em tela e split acontecendo em gameplay normal

### Versões de câmera antigas
- Sway lateral, banking suave, Y position lerp, FOV lerp, init phase — **todos removidos** (simplificação 2026-12-07)
- Apenas `look_at` + offset angular + recuo Z travado por `max_boost_lag` + NFS banking pós-`look_at` permanece

</details>