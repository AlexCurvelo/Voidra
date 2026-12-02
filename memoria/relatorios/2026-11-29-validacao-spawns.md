# Validação: 6 faixas + monstro de verdade (2026-11-29)

## Faixas corrigidas

| Faixa | Peças | Escala | Peso | Diâmetro medido |
|---|---:|---:|---:|---:|
| micro | 2–3 | 0,5–0,7 | 34% | 62–97 m |
| pequeno | 4–15 | 0,7–1,0 | 29% | 104–202 m |
| médio | 8–200 | 1,0–1,4 | 20% | 382 m–1,38 km |
| grande | 70–8.700 | 1,4–2,0 | 12% | 2,6–5,7 km |
| gigante | 6.200–49.000 | 1,8–2,0 | 4% | 5,8–10,5 km |
| monstro | 43.000–100.000 | 2,0 | 1% | 10,3–13,1 km |

Peça individual continua 0,30–0,80 u e teto de escala 2×. 1 u = 65 m
(nave de 130 m). Monstro = asteroide **grande**; gigantes astronômicos
(> 200 km) continuam fora do pool por decisão de gameplay (`far plane=1800 u`).

## Arquitetura do monstro

- Até 120 peças: cadeia pelas faces original. Acima: casca esférica esparsa
  (Fibonacci) com raio ∝ `n^0,258`, ancorada no tamanho medido de 120 peças.
- `VISUAL_MODULE_CAP=512`: a malha fundida desenha no máximo 512 módulos;
  física/massa/raio usam todas as peças via `virtual_volume_sum` e tamanhos
  derivados por hash. `parts_per_module=84–196` no monstro.
- 48 templates em ~2,0 s headless; malha completa do monstro com ~4.900
  triângulos, mais um núcleo rochoso de 320 triângulos em nó separado.
- Correção visual (aglomerados pareciam "abertos"): casca de Fibonacci passou
  a ter preenchedor icosférico com jitter determinístico, limitado a
  `0,99 × raio_de_colisão_local`. Harness `/tmp/opencode/voidra_shell_core_validate.gd`:
  núcleos presentes em todos os 26 templates >120 peças, 320 triângulos cada,
  `core_overflow=0` em todas as faixas; diâmetros medidos inalterados.
- Template representativo do harness: 43.902 peças, escala 1,99, raio
  **79 u** (132× o raio da nave), diâmetro **10,3 km**, massa ~4,2×10⁵ kg,
  `fragility=1e9` (só a arma o destrói).

## Arma

- Hitscan manual contra `obstacle` (≤32 alvos), alcance 600 u, cone 45°.
- 10 **módulos visíveis** por tiro, 5 tiros/s, 1 estilhaço por tiro,
  `max_debris=50`. Em corpos virtuais cada módulo = `parts_per_module` peças.
- Teste headless: 43.902 → 42 peças em **51 tiros** (~10 s a 5 tiros/s).
- `weapon_state()` expõe `modules_per_shot`, `visual_module_cap` e
  `last_shot.damage` em peças físicas removidas.

## Validação em janela real

- `ai_toggle` + 25 s de voo via TCP, depois `spawn_monster` e 60 tiros.
- `spawn_state.tier_counts` (acumulado, 320 spawns): micro 111, pequeno 99,
  médio 60, grande 32, gigante 15, monstro 3 — coerente com 34/29/20/12/4/1%.
- 32 obstáculos vivos; astro_class por obstáculo: pequeno 12, médio 20.
- `spawn_monster` confirmou 79.295 peças, 155 peças/módulo, 13.107 m,
  raio 100,82 u, classe grande; 1.550 peças/tiro e destruição no tiro 53.
- `avg_frame_ms=16,67` em voo e `16,8` após os tiros (VSync), **0 erros** no
  log `voidra-2026-11-29_21-26-09.log`, 60 `weapon_hit` registrados.
- Validação do núcleo preenchedor: 90 s de IA + `spawn_monster` + tiros contínuos
  (275 tiros, 268 `weapon_hit`); `shell_core` presente em 100% dos grandes,
  gigantes e monstros vivos, `avg_frame_ms=16,67–16,95`, **0 erros** no log
  `voidra-2026-11-29_21-43-26.log`.

## Comandos usados

- Scan headless: `Godot_v4.7.2 ... --headless --path /home/korwoo/projetos/demo --editor --quit` → 0 erros.
- Harness de templates: `/tmp/opencode/voidra_tier_radii.gd`.
- Harness de tiro: `/tmp/opencode/voidra_monster_test.gd`.
- Playtest real: `/tmp/opencode/validate_newtiers.py` (TCP 127.0.0.1:7777).

## Validação final: spawns distantes, irregulares e colisões visíveis

Executado em 29/11/2026 às 22:03 com janela real + TCP. Objetivo era responder
"os spawens surgem muito perto", "o formato é muito regular" e "não vi colisões
e partículas" sem alterar física, diâmetro, massa, quantidade de peças ou arma.

- **Cena/horizonte:** grade 72×72 (`bounds ±648/±432`), 48 obstáculos, spawn a
  `1100 u + 4 s × v` (1148 u no cruzeiro / 1580 u turbo), faixa Z de 120 u, piso
  de segurança 750 u, `camera_far=1800`, fog exponencial `density=0,0018`.
- **Emergência:** escala 0,12→1 e alpha/emissão 0→1 em 3,5 s; o controller
  atualiza o fade mesmo com o corpo hibernado/LOD. Telemetria `state.spawn`
  reportou horizonte 1138–1193 u e `emerging` de 1 a 48 corpos por amostra.
- **Forma:** 5 lobos determinísticos deformam casca e núcleo juntos; o raio de
  colisão segue o jitter antigo, então os diâmetros da tabela acima não mudaram
  (`core_overflow=0,000` em 26/26 templates >120 peças).
- **Partículas/colisões:** `impact_flash.gd` gera bursts em tiros e colisões; o
  comando `force_collision` foi disparado 5 vezes (18/40/62/84/106 s) contra
  corpos a 75 u. Estilhaços vivos chegaram a 17 sem estourar `max_debris=50`.
- **Resultado:** monstro forçado nasceu a 1200 u com 79.295 peças, raio 100,82 u
  e diâmetro 13.107 m; `alive=True`, `avg_frame_ms=16,67`, `cmd_errors=0`.
  Contadores finais: 12 `COLLISION.ship_obstacle_collision`, 3
  `COLLISION.fragmentation`, 56 `WEAPON.weapon_hit`, 2 `SPAWN.obstacles_spawned`.
  O score caiu de 1446 para 132 às 105,7 s (reinício natural por
  `collision_meter`), fechando em 327. Log:
  `/home/korwoo/.local/share/godot/app_userdata/Voidra/voidra/logs/voidra-2026-11-29_22-03-30.log`
  (3202 linhas).
- **Correção de build:** erro de parse `Identifier "scale_min"/"scale_max" not
  declared` em `impact_flash.gd` resolvido com `scale_amount_min/max`, as
  propriedades reais de `CPUParticles3D` no Godot 4.7. Scan
  `--headless --editor --quit` terminou em `SCAN_DONE` sem `Parse Error`.
- **Ajuste final após o relatório:** `vehicle_controller.gd` passou a aplicar
  `lod_distance=700 u` (o default de `obstacle.gd` estava sendo sobrescrito por
  300) e elevou o clamp de `_spawn_z_offset()` de 20 para 200 u, habilitando a
  faixa configurada de 120 u. Smoke real de 45 s: `spawn={grid:(72,72),
  far:1800, horizon:1360,62, emerging:16}`, `LOD=700`, 3 colisões forçadas,
  21 `weapon_hit`, 2 fragmentações, 14 estilhaços, 0 erros; log
  `voidra-2026-11-29_22-12-43.log`. Janela deixada aberta. Sem push.
