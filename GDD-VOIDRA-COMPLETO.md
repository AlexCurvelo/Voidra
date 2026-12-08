# VOIDRA — GDD Completo (visão 2.0)

> **Este é o jogo completo.** A v1 (MVP 3D) está em `GDD-VOIDRA.md`.
> Regra: nada daqui entra na v1. Só depois que o MVP fechar o G2.

## 1. Visão geral e pilares

| Campo | Valor |
|---|---|
| Nome | Voidra (codinome `voidrun`) |
| Gênero | 3D Checkpoint Racer + Rail Shooter |
| Engine | Godot 4.x, GL Compatibility, Jolt Physics 3D |
| Câmera | terceira pessoa, horizonte estável |

**Pilares:**

1. 🚀 **Fluidez Tridimensional** — movimento por splines nos 3 eixos, rotação completa em 360° no próprio eixo, avanço longitudinal constante.
2. ⏱️ **Gestão de Ritmo por Tempo** — o relógio é o recurso crítico; checkpoints estendem o tempo, recompensando precisão e velocidade.
3. ⚔️ **Ação Dual** — pilotagem ágil e combate simultâneos.

## 2. Movimentação e controles

- **Arranque:** velocidade de cruzeiro constante ao longo da spline; sem inércia, ação imediata.
- **Movimentação 360°:** liberdade total nos eixos locais (cima/baixo/esquerda/direita) + roll/pitch/yaw completos.
- **Câmera direcional estável:** acompanha o deslocamento com damping suave; **não gira** com os giros da nave — horizonte e visão frontal preservados, sem tontura.

## 3. Progressão e desafio

- **Progressão longitudinal:** deslocamento contínuo ao longo da spline principal até o ponto B.
- **Checkpoints:** marcos espaciais que renovam o cronômetro.
- **Obstáculos:** estáticos (detritos, asteroides) e dinâmicos (naves inimigas, projéteis) — evasão ou tiro.
- **Meteoros (2026-11-29, implementado no MVP):** categoria nova, distinta dos 6 tiers de asteroides, com spawner próprio (`spawners_meteoros`, separado de `spawners_asteroides`) — alta velocidade em linha reta (2–4× o cruzeiro, drag zero), 1–3 partes compactas alongadas com fragmentos na traseira, rastro de plasma e aviso sonoro. Nascem fora da visão com vetor de interceptação da rota futura e aviso no HUD; são reciclados ao sair do raio (1500 u) ou ficar 180 u atrás. Variantes: errante (travessia), chuva/enxame (padrão com brechas) e mineral/instável (risco e recompensa). Tiros comuns lascam (3 lascas expõem o núcleo); carga (`fire_charged`) explode em cone — míssil dedicado fica para depois. Colisão em cadeia arremessa obstáculos; impacto de alto momento empurra a nave e desestabiliza o assistente. Detalhamento e tabela oficial asteroides × meteoros em `GDD-VOIDRA.md`, seção "Meteoros"; cometas ficam de fora e só entram no pós-MVP, primeiro como cauda visual.
- **Coletáveis (espólios):** itens flutuantes que pontuam e dão vantagens temporárias.

## 3.1 Escala do mundo e classificação de asteroides (2026-11-29)

A nave de referência terá **130 m de comprimento**. No motor o casco mede 2 u,
logo **1 u = 65 m** e o raio de colisão da nave (0,6 u) equivale a ~39 m.

Na astronomia não há uma classificação oficial única por tamanho; a divisão
usual por **diâmetro** é: **meteoroide** < 1 m, **pequeno** 1–100 m,
**médio** 100 m–10 km, **grande** 10–200 km e **gigante** > 200 km.

### 3.1.1 Tabela original (antes do ajuste)

| Faixa | Peças | Escala | Frequência |
|---|---:|---:|---:|
| Micro | 2–3 | 0,5–0,7 | 34% |
| Pequeno | 4–7 | 0,7–1,0 | 29% |
| Médio | 8–12 | 1,0–1,4 | 20% |
| Grande | 13–20 | 1,4–2,0 | 12% |
| Gigante | 21–109 | 1,8–2,0 | 4% |
| Monstro | 110–120 | 2,0 | 1% |

O monstro dessa tabela media só ~2 km: era 18× o **comprimento** da nave e
ainda um asteroide **médio** na escala astronômica. Para criar o **monstro de
verdade** sem mudar o tamanho da peça individual (0,30–0,80 u) nem a escala
(teto 2× a nave), a correção proporcional aumenta a **aglutinação**:

| Faixa | Peças (corrigido) | Escala | Diâmetro medido | Classe astronômica | Freq. |
|---|---:|---:|---:|---|---:|
| Micro | 2–3 | 0,5–0,7 | 62–97 m | pequeno | 34% |
| Pequeno | 4–15 | 0,7–1,0 | 104–202 m | médio | 29% |
| Médio | 8–200 | 1,0–1,4 | 382 m–1,38 km | médio | 20% |
| Grande | 70–8.700 | 1,4–2,0 | 2,6–5,7 km | médio | 12% |
| Gigante | 6.200–49.000 | 1,8–2,0 | 5,8–10,5 km | médio/grande (beira de 10 km) | 4% |
| **Monstro** | **43.000–100.000** | **2,0** | **10,3–13,1 km** | **grande** | 1% |

Valores medidos nos 8 templates por faixa (conversão 65 m/u). O monstro
representativo tem ~44 mil peças, raio de colisão de **79 u** (~132× o raio da
nave), diâmetro de **10,3 km**, massa ~4,2×10⁵ kg e continua morrendo **só
pela arma** (`fragility=1e9`).

**Estado (2026-12-01):** esta arquitetura de dezenas de milhares de peças foi
substituída — hoje cada obstáculo tem 2–16 módulos reais, o volume é
**Σ tamanho³** (`part_sizes`), raio/densidade são calibrados por tier, e
`virtual_volume_sum`/`parts_per_module`/`VISUAL_MODULE_CAP` não existem mais.
O texto abaixo fica como histórico.

**Arquitetura da aglutinação:** até 120 peças a malha é a cadeia pelas faces
original; acima disso as peças formam uma **casca deformada** (espiral de
Fibonacci modulada por 5 lobos determinísticos por seed) com raio ∝
`peças^0,258`, preenchida por um **núcleo rochoso** de 320 triângulos (icosfera
com as mesmas deformações) para o corpo não parecer oco nem perfeitamente
esférico. Acima de `VISUAL_MODULE_CAP=512` a malha desenha só 512 módulos, mas
física, raio e massa usam **todas** as peças via `virtual_volume_sum` — cada
módulo visível do monstro representa 84–196 peças físicas (~86 no
representativo; ~4.900 triângulos no módulo fundido + 320 no núcleo, em 2 nós
visuais). O núcleo é um nó separado e compartilhado por template: não entra na
física, não cresce com o desmembramento e é limitado ao raio de colisão já
validado. Um tiro
arranca **10 módulos visíveis** (~860 peças no monstro representativo) e gera
**1 estilhaço**, mantendo 5 tiros/s e `max_debris=50`: cerca de
**51 tiros (~10 s)** derrubam um monstro.

**Ajuste adotado:** os nomes `micro/pequeno/médio/grande/gigante/monstro`
continuam **relativos à nave** (gameplay), não classes astronômicas absolutas.
`spawn_ranges.tiers[].astro_class` e, por obstáculo vivo,
`state.physics.obstacles[].astro_class`/`diameter_m` calculam a classe pelo
diâmetro real; `ship_length_m`, `meters_per_unit` e `asteroid_classes` também
vão no TCP para o radar/HUD.

Com o `far plane` ampliado para 1800 u e spawn no horizonte de 1100 u +
4 s × velocidade, o monstro (diâmetro ~13,1 km, raio ~101 u) nasce longe e
emerge em 3,5 s com fog exponencial; a cena também usa grade 96×96 e bursts de
partículas em colisões e tiros. Corpos maiores que o teto de 2× a nave continuam
fora do pool por decisão de gameplay.

## 4. Arquitetura técnica (Godot 4)

### 4.1 Regra de duas categorias

| Categoria | Definição | Onde fica | Exemplos Voidra |
|---|---|---|---|
| **Declarável no Editor** | Tudo que o Godot consegue representar/configurar no editor | `.tscn`, Inspector, *Node -> Signals*, `.tres`, animações | Main/Track/Follower/Ship, HUD, spawners como nós, WorldEnvironment, materiais, exports, sinais estáticos |
| **Runtime Obrigatório** | Só o que o editor não comporta de forma alguma; depende de execução | GDScript mínimo | Spawn/pool de obstáculos, meteoros, debris, lógica por frame, colisão, IA, rede/TCP, procedural em runtime |

**Regra:** na dúvida, trate como Declarável no Editor. Código só quando o editor não comporta.

### 4.2 Estrutura

```
res://scenes/        — cenas principais, jogador, checkpoints, trechos de pista
res://scripts/       — GDScript 4.x por responsabilidade (vehicle/, gameplay/, ui/)
res://assets/models/ — .glb (glTF 2.0) exportados do Blender, eixo +Y Up
res://assets/materials/ — materiais e texturas PBR
res://assets/audio/  — SFX e trilhas pós-processadas
res://ui/            — HUD de tempo, pontuação, menus
res://globals.gd     — Autoload: sinais e estado do jogo
```

## 5. Roadmap do completo (pós-MVP)

| Fase | O que adiciona |
|---|---|
| 2.1 | Rotação 360° + câmera estável |
| 2.2 | Combate (tiro + inimigos dinâmicos) |
| 2.3 | Coletáveis e vantagens temporárias |
| 2.4 | Múltiplos trechos de pista e naves |
| 2.5 | Polimento (juice, som, HUD) |
| 3.0 | Build e deploy |

## 6. Regra de ouro

**Nada daqui entra antes do MVP fechar o G2** ("diverte por 2 minutos?"). A visão completa é o norte, não o plano do dia.
