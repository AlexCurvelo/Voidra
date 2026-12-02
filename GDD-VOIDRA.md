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
| Controle | teclado: A/D + ←/→ (lateral), W/S + ↑/↓ (vertical), Shift (acelerar), Ctrl (frear); reinício automático |
| Motor | Godot 4, GDScript, GL Compatibility, Jolt Physics |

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

## Movimentação (MVP)

| Eixo | Controle | Faixas |
|---|---|---|
| Longitudinal (Z) | Shift acelera, Ctrl freia; ao soltar volta ao cruzeiro | 4,2 → 120 u/s (0,35×–10×), curva exponencial |
| Lateral (X) | A/D ou ←/→ | 72 faixas (passo 18,0) |
| Vertical (Y) | W/S ou ↑/↓ | 72 faixas (passo 12,0) |

**Total: 5184 faixas** (grade 72×72, índices 0..71). A nave começa perto do centro (faixa 35,35). Movimento entre faixas com **mola/amortecedor de amortecimento alto** (`lane_damping=16`): ao soltar a tecla a nave trava na faixa, sem deriva livre (regra "sem inércia, ação imediata"). Os eixos do módulo `Steering` reforçam o ganho enquanto a tecla está pressionada. Um toque anda uma faixa; **manter A/D/W/S pressionado repete no ritmo da propulsão** (uma faixa a cada `passo / velocidade`, igualando a manobra ao avanço em Z). A área do mundo foi ampliada para ±648 em X e ±432 em Y (grade 72×72 com o mesmo passo, região letal do spawn incluída); como a câmera acompanha a nave, cada passe continua visível na tela.

### Propulsão e inércia (modo híbrido — 2026-11-28)

Foi adotado o **subset MIT do addon Simplified Flight Simulation** (fbcosentino, v1.0.1) apenas para propulsão/direção; as regras do jogo permanecem as mesmas.

- `addons/simplified_flightsim/`: `Engine.gd` + `Steering.gd` + bases + `LICENSE`/`NOTICE.md`. O nó `Aircraft` **não** foi copiado.
- `scripts/flight/voidra_flight_hub.gd`: host `Node3D` que converte o `-Z` do addon no `+Z` da spline e expõe `thrust_ratio()`, `steer_axes()` e `set_power()`.
- Velocidade real de avanço: `speed × (0,35 + (ratio − 0,35) × power)`, com curva exponencial por tempo; `ratio=1` no cruzeiro/freio e `10,0` com Shift. Uma colisão válida **corta o motor** (`collision_power=0`) durante o stun e aplica recuo de até 85% da velocidade no eixo Z.
- Nave fixa no limiar próximo (`PathFollow3D` parado em `progress=0`), fluxo de obstáculos descendo em Z na velocidade de voo, grade 72×72 (área ampliada), spawn no horizonte distante e collision meter. O antigo wrap 0→100 foi removido. A grade é configurável por `grid_columns`/`grid_rows` e a IA não varre todas as faixas.
- Telemetria: `state.flight` no TCP 7777 (`speed`, `power`, `thrust`, `axes`, `boost`, `brake`, `speed_ratio`, `target_power`, `accel_time`, `brake_time`, `boost_speed_ratio`) e `VEHICLE.vehicle_frame` no log.
- O GDD de voo livre 360° segue em branch/visão separada; não substitui este MVP.

### Aceleração e frenagem (2026-11-28)

- **Shift** (ou bumper direito) eleva o ratio de velocidade para `10,0` → até **120 u/s** (teto "absurdo" pedido para o MVP).
- **Ctrl** (ou bumper esquerdo) reduz a potência alvo para `0,0` → **4,2 u/s** (mínimo de 0,35×). O freio tem prioridade se ambos estiverem pressionados.
- A velocidade segue uma **curva exponencial única** (`1-exp(-3·t/T)`): o parâmetro de entrada é o **tempo**, não uma taxa. `accel_time=0,30 s` e `brake_time=0,45 s` são os tempos para cobrir ~95% da mudança, tanto na subida quanto na descida. Não há lag duplo entre potência e velocidade.
- Curva medida em headless: 12 → **81,89 u/s em 0,10 s**, **114,91 em 0,30 s**, **119,76 em 0,60 s** e **120,0 em 1,00 s**; freio 12 → **8,43 em 0,10 s** e **4,61 em 0,45 s** (medições do freio feitas com o teto antigo; a curva de desaceleração é a mesma).
- Durante o stun de colisão o motor fica em `0` (sem aceleração) e o input de acelerador é ignorado; a velocidade volta a subir quando o controle retorna.
- Configurável por `@export` em `vehicle_controller.gd` (`cruise_power`, `brake_power`, `boost_speed_ratio`, `accel_time`, `brake_time`, `collision_power`).
- Para sustentar 120 u/s o horizonte de spawn é **1100 u fixas + 4 s × velocidade** (1148 u no cruzeiro, **1580 u** no boost), com `obstacle_count=144`, grade **72×72** (`bounds ±648/±432`) e `camera_far=1800`. Todo corpo nasce no **limiar distante** desse horizonte (faixa de 120 u em Z) e **emerge suavemente** em 3,5 s (escala 0,12→1 e alpha 0→1); a nave fica no **limiar próximo** (Z=0). Fog exponencial (`density=0,0018`) funde o nascimento à escuridão. A colisão usa **varredura de segmento** equivalente no referencial da nave (o obstáculo vem até ela) para não haver tunelamento: a 120 u/s o fluxo avança ~2 u por frame.
- O ray de spawn não é mais clampado na grade: metade dos hits fora dela volta para dentro com `fposmod` (perigo alcançável) e a outra metade permanece no ponto da tela como **decor não letal, amarelo e emissivo** (visível no escuro). Assim a viewport fica cheia mesmo com a nave na borda, sem mudar o controle da nave. O índice toroidal `grid_lane` vai na telemetria.
- Cada obstáculo vem de um dos **6 tiers** (`micro/pequeno/médio/grande/gigante/monstro`) com **2–6 partes** de 0,30–0,80 u e escala 0,5–2× a nave; densidade 7–14. Massa = `densidade × escala³ × Σ tamanho_parte³`, então o tamanho altera diretamente o momento do impacto. Limites absolutos evitam valores degenerados; `state.physics.spawn_ranges` expõe faixas, `astro_class`, `ship_length_m=130` e `meters_per_unit=65`.

### Sensação de velocidade na câmera (2026-11-28)

- A câmera continua **estável**: sem rotação com a nave e sem atraso em X/Y. Só o eixo Z local recebe um deslocamento curto; o FOV é interpolado à parte. É efeito visual, não muda gameplay, mira nem física.
- **Boost:** FOV `75° → 83°` (`boost_fov_delta=8`) e a câmera recua até **1,5 m** (`boost_z_lag`). As bordas da tela "esticam" sem afastar a nave a ponto de atrapalhar a leitura dos obstáculos.
- **Freio/impacto:** FOV `75° → 70°` (`brake_fov_delta=-5`) e a câmera chega até **0,5 m** mais perto (`brake_z_lag`), inclusive durante o stun da colisão.
- Interpolação exponencial em `_process`: `fov_response=4` e `position_response=6` (s⁻¹), sempre limitada a ±1,5/0,5 m.
- Curva medida em headless: boost 75,00° → 77,70 / 80,68 / 82,31 / 82,86° em 0,1 / 0,3 / 0,6 / 1,0 s (lag 0,69 / 1,27 / 1,46 / 1,50 m); freio → 73,76 / 71,69 / 70,50° (lag −0,21 / −0,41 / −0,49 m); stun segue a mesma curva de freio.

## Entrada (input) — modular

Arquivo: `scripts/input/input_manager.gd` (autoload). Registra InputMap actions e fornece entrada normalizada.

| Dispositivo | Mapeamento | Detalhe |
|---|---|---|
| **Teclado** | A/D, ←/→ (lateral); W/S, ↑/↓ (vertical); Shift (acelerar), Ctrl (frear); T + Shift (turbo); Espaço/Enter/R (restart) | nativo via InputMap |
| **Xbox 360 (PC)** | D-pad + analógico esquerdo (lateral/vertical); LB (frear), RB (acelerar), **RB + RT (turbo)**; botão A (restart) | Godot detecta automaticamente |
| **Mouse** | clique nas 4 zonas da tela (cima-baixo × esq-dir); botão direito + Shift (turbo) | convertido em ações via `_input` |
| **Touch (mobile)** | toque nas 4 zonas da tela | `emulate_mouse_from_touch = true` + handler explícito |

**Turbo:** exige `boost + turbo` (RB + RT). Sobe sem escada até **40× / 480 u/s** em 3 s via lerp, decai em 4 s e recarrega em 5 s. A nave fica verde-amarelada `#9ACD32` no turbo; a câmera afasta até +6 m proporcionalmente à velocidade real.

**Modularidade:** para adicionar um novo dispositivo, basta registrar eventos no InputMap dentro de `_register_actions()`. O `vehicle_controller.gd` só conhece as ações (`move_left`, `move_right`, `move_up`, `move_down`, `boost`, `brake`, `turbo`, `restart`) — nunca o hardware.

## MVP — o que entra na v1

- [x] Nave fixa no limiar próximo; fluxo de obstáculos avança em Z na velocidade de voo (antes: `Path3D` + wrap contínuo)
- [x] Aceleração (Shift) e frenagem (Ctrl) com curva exponencial por tempo (até 120 u/s)
- [x] Controle lateral e vertical preciso, com velocidade de manobra igual à de propulsão (sem rotação 360° *ativada pelo jogador*, sem Barrel Roll na v1)
- [x] Estrelas esticadas (speed lines) proporcionais à velocidade: pontos viram riscos radiais no boost, com brilho compensado e sem deriva azimutal (o céu não gira em torno da nave)
- [x] Speed lines não giram: ponto de fuga fixo na direção da spline (+Z), sem seguir a inclinação da câmera
- [x] Perda de estabilização (RCS) por velocidade em 3 estágios, armada **quando o controle ativo termina** (Shift solto e movimento em X/Y parado) e desarmada ao acelerar ou manobrar de novo: firme (>40%), tremor com controle pesado (40–10%), deriva total com controle perdido até acelerar/manobrar (<10%); damping angular 4→0, giro aleatório proporcional e alinhamento suave ao horizonte ao recuperar. Enquanto a nave se move em X/Y, **não há deriva**
- [x] Giro leve sobre si mesma na deriva profunda (cruzeiro 12 u/s ou piso do freio 4,2 u/s): eixo longitudinal do casco, 0,35 rad/s, câmera/mira fixas
- [x] Nariz do casco aponta (yaw/pitch visual) para a direção do movimento em X/Y, composto com o tombamento sem girar a câmera
- [x] Entrada modular: teclado, Xbox 360, mouse e touch
- [x] 5184 faixas (grade 72×72) com mola/amortecedor de alto damping e área ampliada (±648/±432)
- [x] Controlador de IA (Tab para alternar) — avaliação esparsa, zero latência
- [x] Obstáculos por raio da câmera; cull apenas por frustum; spawn no limiar do horizonte (1100 u + 4 s × v) com zona de segurança de 750 u e surgimento suave de 3,5 s
- [x] Corpos sorteados entre **6 faixas** (micro 34%, pequeno 29%, médio 20%, grande 12%, gigante 4%, monstro 1%) a partir de 48 templates pré-gerados e pool
- [x] Todo spawn é um aglomerado de **2–6 partes menores** (0,30–0,80) com escala de 0,5× a 2× a nave; as peças são espalhadas por tier para preservar os diâmetros planejados (62 m a 13 km) e um núcleo rochoso preenche o interior; cada colisão arranca 1–6 partes e gera estilhaços
- [x] Classificação astronômica com nave de 130 m (1 u = 65 m): tiers vão de 62 m (micro/pequeno) a 10–13 km (monstro/**grande**); `tiers[].astro_class`, `obstacles[].diameter_m/astro_class` e `asteroid_classes` na telemetria
- [x] Ao desmembrar abaixo de 3 partes o corpo encolhe e sai do grupo; estilhaços encolhem e fazem fade alpha antes de sumir
- [x] Forma geométrica de cada parte sorteada entre tetraedro (4 triângulos equiláteros), hexaedro (6 quadrados) e octaedro (8 triângulos equiláteros)
- [x] No impacto cada estilhaço se divide em 1, 2 ou 3 pedaços menores (escala 1,0 / 0,707 / 0,577), com densidade ×0,5 e limite rígido de 50 vivos
- [x] Turbo com RB + RT: 40× / 480 u/s em 3 s, decay 4 s, cooldown 5 s, cor `#9ACD32` e câmera até +6 m
- [x] Deriva e rotação perpétuas sem arrasto; estilhaços com lifetime de 8 s (v1)
- [x] Colisão com varredura de segmento (sem tunelamento a 120 u/s)
- [x] Corte de motor + recuo real no eixo Z: nave e obstáculo se repelem em sentidos opostos
- [x] Ricochete reforçado: reflexão no normal com desvio lateral até 60 u/s, câmera/mira fixas
- [x] Colisão entre spawns com a mesma cadeia de regras (impulso, torque, desmembramento, fragmentação)
- [x] Spawns em grupos convergentes (30% dos corpos, 2–3 por grupo) para a cadeia acontecer na partida
- [x] Checkpoint com multiplicador (sem timer)
- [x] Timer removido: morte só por `collision_meter`
- [x] Morte + reinício automático em 1 s renovando o fluxo no limiar distante
- [x] Câmera 3D estável (sem rotação com a nave; X/Y rígido, com lag/FOV sutil só em Z)
- [~] Pontuação (distância × multiplicador); recorde local pendente
- [ ] 1 loop de música + 3 efeitos (checkpoint, colisão, morte)
- [ ] Menu mínimo: jogar / recorde
- [x] Aglutinamento por tiers de **2–6 partes** (0,30–0,80), com escala 0,5–2× a nave e massa/inércia proporcionais
- [x] Setores com seed estável, templates pré-gerados, ativação por vizinhança, hibernação (>500 u) e LOD visual (>700 u)
- [x] Desmembramento por colisão: arranca um módulo periférico antes do núcleo
- [x] Zona de segurança de 750 u e fade alpha dos estilhaços (v2)

> A ação `restart` está registrada no InputMap, mas o reinício hoje é automático; a tecla ainda não está ligada ao `_restart()`.

## Modo IA (AI play mode)

- **Toggle:** Tab (registrado no `input_manager.gd`).
- **Comportamento:** a IA lê os obstáculos próximos (grupo `"obstacle"`) e avalia apenas as faixas candidatas (centro, atual, arredores dos obstáculos e rotas de escape), não toda a grade. Simula input via `Input.action_press()` — reusa a lógica do `vehicle_controller`.
- **Escalabilidade:** o custo por frame cresce com o número de obstáculos, não com o tamanho da grade; `grid_columns`/`grid_rows` são exportados para expansão futura sem reescrita.
- **Indicador visual:** nave verde = IA ativa, vermelha = jogador.
- **Latência:** zero (roda dentro do `_process`).
- **Limitação:** heurística simples. Não aprende. Para ML de verdade, seria necessário exportar o modelo e rodar via GDExtension (fora do escopo do MVP).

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

**Decisão de gameplay: arcade com física real por trás.** A nave leva dano, recebe um tranco **visual** limitado (`max_impact_jolt=30`), a câmera sacoleja sem girar e o casco dá um tranco que o RCS corrige — a **mira/horizonte nunca são perdidos**. Os dois corpos se repelem de fato: com `impulse.z=-932` a nave cai de 120 para ~9 u/s enquanto o obstáculo sai a +93 u/s. O obstáculo recebe o impulso real (nave 10 kg vs. asteroide gigante ~1400 kg → quase não se move). Obstáculos também colidem entre si (deriva inicial sem arrasto) e repetem a mesma cadeia — um impacto da nave pode empurrar um corpo contra o seguinte. A nave perde controle por `stun_duration` (1 s); o jogador deve recuperar o controle para evitar novas colisões. Morte só por `_collision_meter >= 100`; colisões em cooldown ou com a nave já se afastando não somam dano. A detecção é contínua entre a posição anterior e a atual da nave, então mesmo um impacto a 120 u/s (velocidade rel medida de -118 u/s no teste) é registrado.

**Classes:** `BodyProperties` (`scripts/physics/body_properties.gd`) centraliza escala, densidade, restituição, rigidez e limiar de quebra; `Obstacle` usa `apply_impulse(impulse, point)` (com torque) e se move sem arrasto no vácuo; `Debris` (`scripts/gameplay/debris.gd`) são estilhaços não-letais em linha reta com giro permanente (Síndrome de Kessler).

### Danger Level (0–100)

Ajuste interno de dificuldade, exibido no HUD como referência para o jogador. Escala 0–100, sobe gradualmente com progresso (`danger_ramp_per_100m`). Efeitos: aumenta frequência de spawns (reduz `avg_interval_s` efetivo), aumenta velocidade (`_danger_speed_mult`) e desloca pesos para tiers maiores. Ajuste suave em runtime.

### Perímetro de letalidade 3D dinâmico (2026-12-01)

Regra de gameplay e economia: o perigo acompanha a nave, eliminando o desvio trivial “só sair da frente”.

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

## Spawns e aglutinamento procedural

Conceito integrado e **adaptado ao estado atual**: a grade real é **72×72** (o setor lógico agora é por distância, não por célula da grade). A nave fica fixa em `z=0` e os obstáculos descem em Z na velocidade de voo — não há mais ciclo `progress -= 100`. O toro X/Y existe apenas no spawn/telemetria — a nave continua clampada nas bordas. A letalidade dos asteroides é dinâmica pelo **perímetro 3D** (dentro letal, fora fake visual), não mais pelo limite estático da grade. Checkpoint hoje é só multiplicador de score: **não há portais**.

### v1 — já implementado

- **Corpos variados:** escala e densidade sorteadas entre faixas `min/max` (`0,5–2,0` / `7–14`); gigantes em `2,0–2,0` / `22` com 8% de chance. **Escala entre 0,5× e 2× a nave**, calculada por `min_spawn_scale()`/`max_spawn_scale()` e aplicada também aos gigantes — valores maiores no inspector são clampados. Massa = `densidade × escala³ × Σ tamanho_parte³`, raio = `0,6 × escala × (Σ volume partes)^(1/3)`. Faixas e estado do gerador aparecem em `state.physics.spawn_ranges`/`spawn_state` (preparação para o radar do HUD).
- **Aglutinamento por tiers (2–6 partes):** núcleo + satélites acoplados com leve sobreposição; partes menores (0,30–0,80) mantêm massa/inércia controladas. Inércia ∝ `escala² × (Σ volume partes)^(2/3)` e `omega` inicial dividido por ela — aglomerados grandes giram bem mais devagar. A diferenciação de tamanho vem da escala/diâmetro alvo do tier e do núcleo de preenchimento, não de peças maiores.
- **Desmembramento por colisão:** impacto acima de 20% do limite de quebra arranca um módulo periférico; massa/raio do corpo são recalculados e o módulo vira detrito com a velocidade herdada, em linha reta e girando.
- **Movimento perpétuo:** todo corpo nasce com `velocity` de deriva e `TumbleIntegrator` com damping angular zero — sem gravidade, sem arrasto e com Efeito Dzhanibekov.
- **Zona de segurança:** `obstacle_spawn_min_ahead=750 u` impede nascimento perto da nave; o spawn ocorre no limiar do horizonte (1100 u + 4 s × v), o frustum faz o cull e a telemetria traz `grid_lane`/`body`/`sector`/`lod_level`/`emerging` e `spawn.horizon/far/grid`.
- **Reciclagem:** estilhaços herdam o movimento do impacto, não causam dano, usam densidade ×0,5 e desaparecem após 8 s com fade alpha; máximo rígido de 50 vivos.

### v2 — implementado (2026-11-29)

Os itens abaixo **substituem** os números da v1 acima (2–20 partes, 8% de gigantes, 16 templates).

- **Geração por setor com seed:** setores de 100 u de distância percorrida têm seed estável (`hash("voidra_sector_N")`) que alimenta **64 templates pré-gerados** (8 por faixa/tipo, 8 tiers = 64, `spawn_template_count=8`). Partes por tier: micro 2, pequeno 4, médio 6, grande 8, enorme 10, gigante 12, colossal 14, monstro 16. Cada tier tem **tempo médio entre spawns** (`avg_interval_s`): micro 2s, pequeno 3s, médio 5s, grande 8s, enorme 12s, gigante 20s, colossal 32s, monstro 45s. Divisão exponencial: ao quebrar, gera 2 asteroides do tier imediatamente abaixo; micro vira até 3 debris e acaba. Corpos ativam na vizinhança e hibernam acima de 500 u, com LOD visual acima de 700 u. `obstacle_count=144` mantém densidade de campo.
- **Desmembramento por tiro:** arma hitscan já ligada (Espaço/F/clique/X, `{"cmd":"fire"}`), **10 módulos visíveis por tiro** a 5 tiros/s, alcance 600 u e cone de 45°; num monstro de ~44 mil peças cada módulo vale ~86 peças, então são ~51 tiros (~10 s). Colisão não destrói monstro (`fragility=1e9`).
- **Escala e classe:** nave de 130 m ⇒ 1 u = 65 m. Os tiers medem de 62 m (micro) a **10,3–13,1 km (monstro, classe grande)**; gigantes ficam em 5,8–10,5 km (médio/grande na beira). `astro_class` por obstáculo e por tier, `asteroid_classes`, `ship_length_m` e `meters_per_unit` vão em `state.physics.spawn_ranges`.
- **Otimizações de spawn:** pool com reset completo, RNG por setor, 48 templates, volume agregado virtual (sem arrays por peça), casca de Fibonacci **deformada por 5 lobos** (silhueta irregular) com no máximo 512 módulos desenhados e núcleo rochoso compartilhado (320 triângulos) que preenche o corpo sem virar peça física; corpos grandes usam 2 `MeshInstance3D`, pequenos continuam com 1. Colisões e tiros geram bursts de partículas (`impact_flash.gd`) e o comando TCP `force_collision` permite forçar um impacto no playtest.
- **Reciclagem suave:** fade/dissolução gradual dos estilhaços nos últimos 1,5 s, com material duplicado uma vez por estilhaço (o compartilhado não pode ter alpha animado).

### Meteoros — categoria balística (implementada, em evolução)

Meteoros são **categoria separada** de asteroides: spawner próprio (`SpawnerMeteoros`), entidade própria (`meteor.gd`, estende `Obstacle`), alerta visual (`meteor_alert.gd`) e telemetria própria. A base de design abaixo permanece como referência; o estado do código atual está indicado onde já existe.

#### Base oficial de corpos celestes (2026-11-29)

| Característica | Asteroides (corpos à deriva) | Meteoros (ameaças balísticas) |
|---|---|---|
| Papel no jogo | Obstáculo de cenário / cobertura. Forma corredores, labirintos e exige desvio de rota. | Perigo imediato / armadilha. Testa reflexos rápidos e exige esquiva (Barrel Roll / Drift). |
| Velocidade | Muito baixa ou zero (deriva lenta e rotação contínua). | Extrema (2–4× a nave do jogador, em linha reta). |
| Composição | 1 a 7 partes aglutinadas, de pequenas rochas a megablocos densos. | 1 a 3 partes compactas, aerodinâmicas/alongadas, núcleo denso. |
| Assinatura visual | Rocha fria, escura ou metálica; sem rastro. | Incandescente/brilhante, com cauda de plasma/poeira que desenha a trajetória. |
| Spawn / origem | Fixos por setor (seed) na grade 12×12 ou ao longo da spline. | Dinâmicos fora da tela, lançados para cruzar a rota futura da nave com alerta prévio. |
| Comportamento no impacto | Barreira física: a nave quica, raspa ou empurra o asteroide conforme a massa. | Impacto violento: arremessa a nave fora de rota, alto dano e destrói asteroides no caminho. |
| Destruição | Desmembramento: tiros arrancam partes periféricas antes de quebrar o núcleo. | Explosão em cone: difícil de acertar, mas explode liberando estilhaços velozes ou espólios raros. |

Adaptação ao motor atual (para não confundir GDD com código): "1 a 7 partes" é o
legado v1; o v2 de asteroides usa **2–6 peças** por tier (simplificação de 2026-11-30), com
diâmetros preservados pelo espaçamento entre peças e núcleo de preenchimento.
"Grade 12×12" e "spline" são conceito original; a implementação roda nave fixa com fluxo em Z e grade 72×72.

**Estado atual no código (`SpawnerMeteoros`/`meteor.gd`):**
- Spawner separado: intervalo `2.33–4.67 s`, `max_active=18`, `spawn_distance=1000`, `despawn_radius=1500`, `despawn_behind=180`.
- Velocidade: `2.0–4.0×` a velocidade de cruzeiro da nave, interceptando rota futura.
- Variantes: `errante` 60%, `chuva` 28%, `mineral` 12%.
- Corpo: 1–3 partes compactas, nariz alongado; material emissivo (laranja/mineral amarelo).
- Alerta: `MeteorAlert` (CanvasLayer) mostra seta/ETA na borda (`WARN_SECONDS=3.0`).
- Áudio de aproximação: previsto, atualmente comentado no spawner.
- Colisão em cadeia/explosão em cone/espólio mineral: comportamento-alvo, validar contra implementação atual antes de documentar como concluído.

Interação entre os corpos:

- **Colisão destrutiva:** um meteoro que atinge um asteroide de 7 partes estilhaça
  o asteroide pela energia cinética e muda o caminho do jogador em tempo real.
- **Estratégia do jogador:** asteroides grandes podem servir de escudo contra uma
  chuva de meteoros, ou atrair naves inimigas para a rota de um meteoro.

**Cometas:** ficam **fora desta base oficial** e entrariam apenas na visão de
longo prazo. Uma cauda longa é só arte; alterar a gravidade/física local quebraria
a invariante atual ("sem gravidade, sem arrasto") e adicionaria um sistema de
campos com custo de CPU num jogo já travado no VSync. Se um dia entrarem, começa
pela versão apenas visual.

- **Identidade:** asteroide = obstáculo de cenário em deriva lenta; meteoro =
  ameaça balística de alta energia. Trajetória reta e veloz, com pouca ou nenhuma
  rotação de desvio, cortando a rota da nave em vez de flutuar nela.
- **Composição:** 1–3 partes compactas e densas, alongadas no eixo de voo — um
  núcleo rochoso principal com pequenos fragmentos presos na traseira. Aproveita
  o aglutinamento procedural, mas com silhueta alongada, não esferoidal/lobulada.
- **Assinatura:** rastro luminoso de plasma/poeira ionizada (incandescente) e som
  grave de aproximação quando passa perto da câmera, como aviso antecipado.
- **Três funções:**
  1. *Errante* — entra fora do campo de visão e cruza a rota transversalmente;
     exige reflexo, Barrel Roll ou Drift (assistente desligado).
  2. *Enxame / chuva* — onda coordenada de meteoros menores na mesma direção;
     o desafio é encontrar brechas no fluxo sem perder velocidade.
  3. *Mineral / instável* — brilhante ou fissurado, rápido demais para alcançar;
     se destruído antes de cruzar a tela, libera espólio ou bônus de tempo.
- **Impacto:** momento linear alto — mesmo um meteoro pequeno causa dano severo,
  empurra a nave para fora da rota e desestabiliza temporariamente o assistente
  de voo. Atingindo um asteroide grande ou sendo alvejado, fragmenta em pedaços
  menores que seguem na mesma direção em **cone** (escopeta espacial).

#### Spawn — como e onde surgem

- **Origem fora do campo de visão:** nascem além da distância de visão (ou atrás
  da neblina), nunca dentro da tela. O vetor de direção já vem calculado para
  **interceptar a rota futura da nave**, nunca diretamente sobre ela — há sempre
  uma janela justa de reação.
- **Aviso antecipado (*telegraphing*):** antes da zona de colisão, o HUD mostra
  indicador na borda, há um brilho distante e um som grave crescente (*whoosh*
  de plasma), indicando a direção do perigo.
- **Frequência dinâmica:** na spline, aparecem em **zonas de perigo entre
  checkpoints** para quebrar o ritmo; na arena, surgem periodicamente cruzando
  vários setores em linha reta, como "balas perdidas" gigantes no mapa toroidal.

#### Ciclo de vida e trajetória

- **Velocidade constante e extrema:** 2–4× a velocidade de cruzeiro da nave, em
  linha reta, sem desaceleração (`Drag = 0`).
- **Cauda de rastro:** partículas incandescentes/gás ionizado desenham uma linha
  no espaço 3D; é por ela que o jogador prevê a trajetória e desvia em tempo.
- **Descarte automático:** se não colidirem, cruzam a área e são reciclados ao
  sair do raio de visão — na arena, após cruzar 2 ou 3 setores, para não lotar
  o mapa de projéteis infinitos.

#### Interação e destruição

- **Resistência alta, fragilidade crítica:** tiros comuns só lascam a superfície;
  acerto no **núcleo**, disparo carregado ou míssil faz o meteoro exploder em voo.
- **Colisão em cadeia:** o meteoro não distingue jogador de cenário — cruzando um
  aglomerado de asteroides ou uma nave inimiga, destrói ou arremessa o obstáculo,
  podendo ser usado pelo jogador para limpar a rota estrategicamente.

**Estado vs. implementação atual:** já existem momento/torque, fragmentação,
arma hitscan, colisões com partículas, drag zero e spawn no horizonte distante
(fora da tela). Ainda faltam vetor de interceptação da rota futura, *telegraphing*
no HUD/áudio, velocidade própria de 2–4× o cruzeiro (hoje o fluxo é igual à
velocidade de voo), rastro contínuo, descarte por raio/setores (hoje é só saída
do frustum), tiro carregado/míssil, colisão em cadeia com naves inimigas,
fragmentação em cone e os modos errante/chuva/mineral. A silhueta atual (5 lobos
+ núcleo esferoidal) é de asteroide. **Decisão fechada (2026-11-29):** os 6 tiers (2–6 peças) **continuam sendo
asteroides**; meteoros são categoria nova de 1–3 peças, com `spawners_asteroides`
e `spawners_meteoros` separados na cena. Implementado nesta rodada: origem fora
da visão com interceptação da rota futura, velocidade 2–4× o cruzeiro (drag zero),
rastro de plasma, alerta na borda do HUD, whoosh grave procedural, variantes
errante/chuva/mineral, tiro comum que lasca (3 lascas → núcleo) e explosão em
cone, descarte por raio e colisão em cadeia com os asteroides. Ainda não entraram:
tiro carregado/míssil e naves inimigas na cadeia. "Spline" e "arena 12×12" são
conceitos do GDD; o motor roda nave fixa com fluxo em Z e grade 72×72.

## Modo MCP (play via MCP)

O Godot MCP já possui ferramentas para jogar externamente:

| Ferramenta | Uso para jogar |
|---|---|
| `godot_input_simulate_action` | pressionar ações (move_left, etc.) |
| `godot_input_simulate_key` | teclas diretas |
| `godot_runtime_get_game_scene_tree` | ler posição da nave e obstáculos |
| `godot_runtime_read_property` | ler propriedades (posição, progresso) |
| `godot_runtime_play_scene` / `stop_scene` | iniciar/parar o jogo |

**Limitação:** latência de ~100–500 ms por chamada. Para um runner entre 12 e 120 u/s, isso é lento demais para reação em tempo real. O MCP é útil para **testes e debug**, não para jogar em tempo real.

**Interface rápida já implementada:** endpoint TCP na porta **7777**, JSON por linha, latência ~1–10 ms. Comandos: `state` (inclui `flight`), `move_*`, `play`, `stop`, `ping`, `ai_toggle` e os de log (`logs`, `log_config`, `log_stats`, `log_clear`). É o "MCP de jogo" otimizado para baixa latência; o MCP do Godot continua útil para inspeção/debug.

## "Não faremos" (v1) — lei até o deploy

- Rotação 360° (Roll/Pitch/Yaw)
- Combate (tiro, inimigos dinâmicos, projéteis)
- Coletáveis/espólios
- Múltiplas naves
- Múltiplos trechos de pista
- Narrativa ou diálogos
- Multiplayer
- Mobile
- Conquistas
- Tradução (só pt-BR na v1)
- Dash, power-ups

## Direção de arte

| Item | Decisão |
|---|---|
| Paleta | 2–3 cores + brilho (preto, ciano, magenta) |
| Estilo | low-poly, silhuetas fortes, sem textura pesada |
| Fundo | céu procedural de estrelas (shader `SkyStar.gdshader`, CC0), 4 camadas + deriva/cintilação |
| Legibilidade | perigo = quente; caminho = frio; fundo sem void |
| Performance | GL Compatibility, LOD simples, < 4 GB VRAM |

### Céu procedural (2026-11-28)

- Shader `assets/sky/SkyStar.gdshader` (Procedural Sky Stars v1.0.0, MrPatientNiko, **CC0 1.0**) aplicado como `Sky`/`ShaderMaterial` no `WorldEnvironment` da cena principal, sem texturas e sem custo de CPU.
- Quatro camadas de estrelas com cintilação dessincronizada e deriva lenta; uniformes `space_color`, `space_blue`, `star_brightness`, `twinkle_speed` e `star_movement` ajustáveis no Inspector.
- Compatível com `gl_compatibility` / Godot 4.7.2; validado por captura da sessão GUI (837 pontos claros branco-azulados sobre o fundo escuro) e zero erros.
- Ajuste local (2026-11-28): `star_size_scale=0,60`, `bright_size_scale=0,70` e `bright_star_brightness=4,0` reduzem os pontos grandes em ~62% (maior componente: 72 px → 27 px em 1280×720), mantendo as estrelas visíveis sem halo dominante.

## Áudio

- 1 loop synthwave/ambient de 30–60 s.
- Checkpoint: arpejo ascendente.
- Colisão: impacto curto.
- Morte: queda de tom.

## Referências

| Jogo | O que pegar |
|---|---|
| *Tempest* / *Rez* | movimento no eixo 3D |
| *Alto's Odyssey* | fluxo e sensação de velocidade |
| *Subway Surfers* | linguagem de runner |

## Riscos

| Risco | Mitigação |
|---|---|
| Escopo 3D crescer | a lista "não faremos" é lei até o deploy |
| Performance na RX 570 | GL Compatibility + low-poly + LLM parado nos testes |
| Câmera desorientar | horizonte fixo, sem rotação com a nave (testar no G2) |
| Dificuldade injusta | espaçamento mínimo garantido + curva por velocidade |

## Visão de longo prazo (não é MVP)

O GDD completo (checkpoint racer + rail shooter com rotação 360°, combate dual, 9 trechos) fica como **Voidra 2.0**. Só depois que o MVP 3D provar o loop.

- **Cometas (pós-MVP):** corpos gigantes com cauda longa que alteram a gravidade/física local. Não fazem parte da base oficial de corpos celestes (asteroides + meteoros) e só entram depois do MVP; se entrarem, a primeira versão é visual (cauda), sem campo gravitacional.

## Critério do G1

> Explico o jogo em 1 frase e o loop em 3 passos, sem gaguejar.

**Frase:** "Voidra é um corredor espacial 3D onde você desvia, chega ao checkpoint e sobrevive com o collision meter."

**Loop:** desvie → chegue → sobreviva.

## Roadmap — Drag / Linear Damping (Fase 2, **não implementado no MVP**)

> A numeração 2.1/2.2/2.3/2.4 abaixo é do plano de movimento; não confundir com as fases do `CHECKLIST-JOGO.md`.

Duas configurações possíveis, aplicadas **somente aos eixos locais X/Y e ao futuro Barrel Roll**, nunca ao avanço frontal (Z):

| Modo | Drag / Linear Damping | Comportamento |
|---|---|---|
| Simulação / Realista | 0,0 a 0,2 | A nave desliza quase infinitamente; exige freio manual (ré). |
| Espacial Clássico (Arcade) | 0,5 a 1,5 | Derrapa um pouco nas curvas e para suavemente em 1–2 s ao soltar. |

- **Regra de ouro:** o avanço na spline permanece constante (rail shooter / checkpoint racer) e a câmera, estável. A alternância de damping nunca mexe no eixo Z.
- **MVP v1 (agora):** movimento lateral 100% preso e responsivo — o `lane_damping=16` atual já mantém o estilo Star Fox. Os modos acima ficam guardados; nenhuma mudança de gameplay nesta versão. A única novidade visual é o lag de Z/FOV da câmera descrito antes, que não cria inércia lateral.
- **Fase 2.1 (base e câmera):** X/Y com damping alto (3,0–5,0) ou `move_toward` direto na velocidade lateral; ao soltar a tecla, a nave trava na faixa. A câmera já interpola Z/FOV no boost/freio; aplicar `lerp`/`smooth_damp` leve também em X/Y (em `_physics_process`) fica para esta fase.
- **Fase 2.1/2.3 (drift de esquiva):** ao usar Boost/Esquiva Lateral ou Barrel Roll, damping cai para `0,1` e a nave escorrega pela tela enquanto o jogador continua atirando em linha reta; ao soltar, volta para `4,0`.
- **Fase 2.2 (dano/empurrão):** raspar detrito ou levar tiro pesado reduz o damping lateral por 1 s e aplica `apply_central_impulse` — a nave derrapa até o computador de bordo retomar o controle.
- **Fase 2.3/2.4 (coletáveis/zonas):** Overdrive ou trechos como tempestade iônica alteram o damping, deixando a nave mais solta e rápida nas curvas e aumentando o risco de errar o checkpoint.

## Arquitetura técnica (duas categorias)

| Categoria | Definição | Onde fica | Exemplos Voidra |
|---|---|---|---|
| **Declarável no Editor** | Tudo que o Godot consegue representar/configurar no editor | `.tscn`, Inspector, *Node -> Signals*, `.tres`, animações | Main/Track/Follower/Ship, HUD, spawners como nós, WorldEnvironment, materiais, exports, sinais estáticos |
| **Runtime Obrigatório** | Só o que o editor não comporta de forma alguma; depende de execução | GDScript mínimo | Spawn/pool de obstáculos, meteoros, debris, lógica por frame, colisão, IA, rede/TCP, procedural em runtime |

**Regra:** na dúvida, trate como Declarável no Editor. Código só quando o editor não comporta.

## Glossário de scripts (`.gd`)

Explicação simples de cada script principal do projeto.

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
Segue a nave com lag/FOV dinâmico. `view_distance=600` (não culla no nascer). Lag por estado: boost +3 m, freio +1 m, turbo proporcional à velocidade real até +6 m. Horizonte fixo (sem rotação com a nave). Frustum usado pelo cull de obstáculos/estilhaços.

### `polyhedron_mesh.gd` — malhas procedurais
Gera tetraedro, hexaedro (cubo) e octaedro via `SurfaceTool`. Cache de malhas por (forma, tamanho) e `random_shape(rng)` opcional para templates determinísticos. Usado para criar as partes dos obstáculos e estilhaços.

### `ship_tumble.gd` — rotação do casco (Hull)
Controla a rotação visual do casco (não da nave/câmera). Idle spin (0,35 rad/s), Dzhanibekov, estabilizador RCS em 3 estágios, torque por impacto. Apenas o Hull gira; Ship e câmera ficam fixos.

### `input_manager.gd` — entrada do jogador
Registra ações (move_left/right/up/down, boost, brake, restart) e logs de input. `restart` ainda não ligado ao `_restart()` (backlog).

### `voidra_flight_hub.gd` — hub de voo (velocidade)
Gerencia a curva de aceleração/freio (exponencial). Potência, ratio, coasting. Usado pelo vehicle_controller para calcular `_flight_speed`.

### `game_server.gd` — servidor TCP (127.0.0.1:7777)
Servidor JSON por linha para controle remoto: `state`, `move_*`, `ai_toggle`, `logs`, `log_config`, `log_stats`, `log_clear`. Usado para jogar via script e capturar logs.

### `voidra_logger.gd` — logger central
Logger estruturado: console + arquivo + ring buffer (1500 entradas). Níveis TRACE/DEBUG/INFO/WARN/ERROR. Configurável via TCP (`log_config`). Flush a cada 64 linhas e no fim.

### `ai_controller.gd` — IA do jogador
Piloto automático que desvia de obstáculos. Telemetria: `ai_ready`, `ai_toggled`, `ai_frame`, `ai_decision_changed`, `ai_action`.

### `obstacle_spawner.gd` — spawner legado
Spawner antigo (fora da cena principal). Mantido para referência; não usado no MVP.

### `globals.gd` — sinais globais (autoload)
Autoload que centraliza o estado global e os sinais de comunicação entre nós. Guarda `score`, `high_score` e `time_left`. Emite `score_changed(value)`, `player_died` e `checkpoint_reached`. Registra `globals_ready`, `signal_score_changed`, `signal_player_died`, `signal_checkpoint_reached`. É o "quadro de avisos" do jogo: qualquer nó pode ouvir e reagir a esses eventos.

### `obstacle_spawner.gd` — spawner legado
Spawner antigo (não usado no MVP). Cria `obstacle_count` esferas vermelhas ao longo de uma pista linear (start_z + i×spacing), em 3 faixas laterais. Adiciona ao grupo `obstacle` para a IA detectar. Mantido para referência/testes. O spawn real do MVP é feito pelo `vehicle_controller.gd` (horizonte dinâmico, frustum, clusters).

### Resumo em uma frase (globals)
> É o "quadro de avisos" global: guarda score/recorde e avisa todos os nós quando o score muda, o jogador morre ou um checkpoint é cruzado.

### Resumo em uma frase (obstacle_spawner)
> É um spawner de teste (legado): cria esferas vermelhas em linha reta. Não é usado no MVP.
### Alinhamento visual dos asteroides (2026-11-30)

> O campo de asteroides voltou a ser visível no F6: câmera e fluxo usam +Z como frente, a deriva não corta mais o motor do cruzeiro e uma faixa visível (110–230 u, cota de 18 corpos) garante alvos legíveis sem alterar os 6 tiers nem os diâmetros. O aglomerado de 2–6 peças voltou a ter núcleo rochoso preenchedor. Detalhes técnicos em `TD-VOIDRA.md` §38.

## Próximo passo

Fases 0 e 1 fechadas; protótipo da Fase 2 em andamento (branch `hybrid-flight`): nave fixa com fluxo de obstáculos, grade 72×72, IA, colisão com momento/torque/fragmentação, céu procedural, boost 120 u/s e turbo RB+RT até 480 u/s já funcionando.
Falta para o **G2**: recorde local, áudio (1 loop + 3 SFX), menu mínimo e um playtest de 2 minutos. O roadmap de damping acima entra depois que o loop provar diversão; nenhuma mudança de gameplay nesta versão.
