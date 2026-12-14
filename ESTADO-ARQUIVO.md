# ESTADO-ARQUIVO — Voidra
**Branch:** `arquivo-2026-12-14` (main intocada)  
**Data:** 2026-12-14  
**Origem:** rodada crash/escala/colisão aprovada pelo cartão, execução com cortes, sem commit na main.

---

## O que funciona

| Item | Status | Detalhe |
|------|--------|---------|
| Crash do cast freed | ✅ Corrigido | `_reciclar_hazards` faz `is_instance_valid(raw)` **antes** do `as Obstacle`; slot freed vira `_hazards[i] = null` + `_respawn_slot(i)` recria no mesmo slot sem duplicar contagem. Prova runtime: ~18 min com bridge, 0 "Trying to cast a freed object", 0 SCRIPT ERROR, 16 hazards estáveis (Hazard_0…Hazard_15). |
| Jogo roda com bridge | ✅ | Porta 9084, DISPLAY=:0 (RX 570), sem erros de script |
| Velocidade — fonte canônica única | ✅ | Defaults de `scripts/vehicle/vehicle_controller.gd`: `speed=75`, `boost_speed_ratio=2.0`, `turbo_solo_multiplier=4.0`, `turbo_max_multiplier=4.0`, `cruise_power=1.0`. Overrides removidos de `scenes/main.tscn` (speed=20, cruise_power=2.0, boost_speed_ratio=30, turbo_max_multiplier=60). |
| Escala/colisão dos hazards | ✅ | Tamanho 24–48 u, x/y ±648/±432, spawn 750–1100 u, mesh cache por tamanho, shape/body reaproveitados |
| DANGER e checkpoint | ✅ Intocados | Não modificados nesta rodada, conforme pedido |

---

## O que está quebrado

### 1. DANGER multiplicando a velocidade (teto ~180 u/s em vez de 75)
- `danger_level` cresce sem teto após 100: `danger_level = 100 + _over * pow(1.08, _over/10)` (`vehicle_controller.gd:1195`)
- `_danger_speed_mult` sobe até `danger_speed_extreme_ceiling = 2.5` (`vehicle_controller.gd:1204`, `danger_tier_system.gd:62`)
- `target_speed = speed * (...) * _danger_speed_mult` (`vehicle_controller.gd:1179`)
- Resultado observado via bridge: t=0 DANGER=71 SPEED=90; t=+12s DANGER=530 SPEED=180.2; t=+60s DANGER=150049 SPEED=180.2
- O cruzeiro efetivo nunca se estabiliza em 75 u/s porque o DANGER acumula exponencialmente sem limite.

### 2. Colisão não contando (COLLISION fica 000/100)
- HUD lê `ctrl.collision_meter_value()` (`hud_overlay.gd:123`) e exibe "COLLISION %03d / 100"
- O `_collision_meter` só incrementa em `collision_system.gd:156` via `handle_collision`, mas `force_collision_ahead` retorna `"asteroids_disabled"` — asteroides/hazards foram removidos do jogo, restam apenas meteoros
- Não há como forçar colisão de hazard para validar o meter; o contador não sobe com impactos naturais observados
- `game_write`/`call_method` exige confirmação out-of-band não suportada neste ambiente (`ELICITATION_DENIED`)

---

## Decisão de recomeço

**Recomeçar só dos asteroides.**  
Não aplicar patches no sistema atual de hazards/cinturão. Reconstruir o sistema de asteroides/hazards do zero (spawn, colisão, reciclagem de slot, perigo letal) em vez de tentar consertar incrementalmente o build atual. O restante do jogo (nave, câmera, HUD, flight, UI) permanece.

Motivo: o sistema atual de hazards está desabilitado em produção (`asteroids_disabled`), o DANGER está desvinculado de qualquer teto, e a colisão não alimenta o meter. Patchar sobre isso acumula dívida; recomeçar dos asteroides é mais limpo.

---

## Próximo passo quando retomar

1. Capturar vídeo real de 60 s (jogo já rodando na porta bridge 9084, DISPLAY=:0): sem crash repetido, hazard legível antes do contato, FPS registrado apenas como base.
2. Teste determinístico: hazard alinhado (dx=dy=0) gera exatamente 1 impacto; hazard fora da rota (dx grande) gera 0.
3. Provar slot null: forçar colisão que destrua um hazard; verificar que `_hazards` não tem cast freed e que o slot foi reutilizado (contagem antes/depois inalterada).
4. Medir dz/dt efetivo nos três modos (cruzeiro 75 / boost 150 / turbo 300 u/s): amostrar `global_position.z` de um hazard em dois momentos, converter `dz/dt = -velocidade`.
5. Corrigir DANGER com teto (clamp 0–100, remover ramo exponencial) e fazer COLLISION contar do mesmo evento que gera o IMPACTO (um dono só).
6. Só então aplicar o diff mínimo em plano e buscar o oráculo PASS (números + vídeo).

---

## Arquivos-chave

- `scripts/gameplay/asteroid_belt_layer.gd` — crash fix (`_reciclar_hazards`, `_respawn_slot`), params de hazard
- `scripts/vehicle/vehicle_controller.gd` — defaults de velocidade (75/2/4/4), lógica de DANGER×velocidade
- `scripts/gameplay/collision_system.gd` — `handle_collision`, incremento do `_collision_meter`
- `scripts/gameplay/danger_tier_system.gd` — `_danger_speed_mult` com teto 2.5
- `scripts/ui/hud_overlay.gd` — HUD lê `collision_meter_value()` e `danger_value()`
- `scenes/main.tscn` — overrides de velocidade removidos
- `memoria/relatorios/2026-12-14-relatorio-rodada-crash-escala-colisao.md` — relatório completo da rodada
- `MEMORIA-PROJETO.md` — memória do projeto atualizada com esta rodada

---

**Nada foi corrigido nesta rodada de arquivamento.** Apenas guardado o estado atual para retomada posterior.
