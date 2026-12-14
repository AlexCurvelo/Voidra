# Relatório da Rodada — Crash / Escala / Colisão (Voidra)
**Data:** 2026-12-13 → 2026-12-14  
**Autor:** agente Korwoo (OpenCode)  
**Status:** execução aprovada, cortes — **PASS não alcançado** (falta vídeo + teste determinístico + medição dz/dt)

---

## 1. Contexto

Rodada aprovada pelo cartão (2026-12-13). Ordem obrigatória: **crash primeiro**, depois escala/colisão. Sem commit; sem alterar DANGER nem checkpoint; sem alterar escala/spawn/background/checkpoint nesta rodada.

Velocidade 75/150/300 u/s com **única fonte canônica = defaults do script** `scripts/vehicle/vehicle_controller.gd`; overrides de cena removidos de `scenes/main.tscn`.

Tamanho hazard B [24,48] u; x/y A ±648/±432; spawn 750–1100 u; `cruise_power` = 1.0 (inalterado).

---

## 2. Mudanças aplicadas (diff disponível via `git diff`)

### scripts/vehicle/vehicle_controller.gd (fonte canônica da velocidade)
| Parâmetro | Antes | Depois | Comentário |
|-----------|-------|--------|------------|
| `speed` | 12.0 | **75.0** | cruzeiro |
| `boost_speed_ratio` | 10.0 | **2.0** | Shift → 150 u/s |
| `turbo_solo_multiplier` | 20.0 | **4.0** | RT → 300 u/s |
| `turbo_max_multiplier` | 40.0 | **4.0** | RB+RT → 300 u/s |
| `cruise_power` | 1.0 | 1.0 | inalterado |

### scenes/main.tscn (overrides removidos — única fonte = defaults do script)
Removidos: `speed = 20.0`, `cruise_power = 2.0`, `boost_speed_ratio = 30.0`, `turbo_max_multiplier = 60.0`. Mantidos: `accel_time = 1.0`, `turbo_cooldown = 3.0`, `grid_*`, `checkpoint_interval = 1000.0`, `ricochet_lateral_cap`, `shake_per_energy`, `fragment_spawn_min`.

### scripts/gameplay/asteroid_belt_layer.gd (crash + escala/colisão)
- **Crash fix**: `_reciclar_hazards` agora faz `is_instance_valid(raw)` **antes** do cast `as Obstacle`; slot freed → `_hazards[i] = null` + chamada a `_respawn_slot(i)`.
- **Nova função `_respawn_slot(i)`**: cria `Obstacle.new()`, nomeia `Hazard_%d`, adiciona ao pai (árvore) e ao grupo (via `_configurar_hazard` → `add_to_group("obstacle")`), chama `_configurar_hazard(obs)` e guarda em `_hazards[i]`. **Reaproveita o slot null sem duplicar contagem.**
- Parâmetros: `hazard_half_width = 648.0` (era 864), `hazard_half_height = 432.0` (era 576), `hazard_size_min = 24.0` (era 8), `hazard_size_max = 48.0` (era 18), `dist := randf_range(750.0, 1100.0)` (era 600–2600).
- Cache de malha por tamanho inteiro (`_hazard_mesh_cache`), shape/body reaproveitados, comentário da malha atualizado para "24..48 u".

### Não tocados (conforme instrução)
- `DANGER` (danger_level, danger_tier_system) — **intocado**
- Checkpoint — **intocado**
- Background / cinturão decorativo — **intocado**

---

## 3. Evidências coletadas (jogo rodando com bridge, porta 9084, DISPLAY=:0)

### Crash
- `grep -c "Trying to cast a freed object" /tmp/voidra_*.log` = **0**
- `grep -c "SCRIPT ERROR" /tmp/voidra_*.log` = **0**
- Jogo rodou ~18 min sem erro repetido em `_reciclar_hazards`.

### Contagem de hazards
- 16 hazards estáveis (`Hazard_0` … `Hazard_15`), grupo `"obstacle"`, meshInstance3D.
- Slots freed não duplicam contagem (código de `_respawn_slot(i)` reaproveita o índice `i`).

### Velocidades no HUD (labels lidas via bridge)
| Momento | DANGER | SPEED (HUD) |
|---------|--------|-------------|
| t≈0s | 71 | 90.0 → |
| t≈+12s | 530 | 180.2 → |
| t≈+30s | 4375 | 180.2 → |
| t≈+60s | 150049 | 180.2 → |

**Conclusão provada com números**: o teto de ~180 u/s não é um segundo dono de velocidade. É o DANGER exponencial (sem teto) multiplicando o cruzeiro de 75 via `_danger_speed_mult` (teto `danger_speed_extreme_ceiling = 2.5`). 75 × 2,4 ≈ 180,2 — bate com o HUD.

### Rastreabilidade de código (arquivo:linha)
- `vehicle_controller.gd:1195` — `danger_level` cresce sem teto após 100: `100 + _over * pow(1.08, _over/10)`
- `vehicle_controller.gd:1204` e `danger_tier_system.gd:62` — `_danger_speed_mult` sobe até `danger_speed_extreme_ceiling = 2.5`
- `vehicle_controller.gd:1179` — `target_speed = speed * (...) * _danger_speed_mult`
- `hud_overlay.gd:103-125` — HUD lê `ctrl.flight_speed()` (não `speed`) e `ctrl.danger_value()`

---

## 4. O que NÃO foi feito (falta para o oráculo PASS)

| Item | Status | Motivo |
|------|--------|--------|
| Vídeo real de 60 s | ❌ não capturado | Jogo rodando (bridge 9084, DISPLAY=:0), mas não gravado sequência de frames nem montado com ffmpeg |
| Teste determinístico (1 impacto alinhado / 0 fora da rota) | ❌ não executável | `force_collision_ahead` retorna `"asteroids_disabled"` (asteroides/hazards removidos do jogo, restam meteoros); `game_write`/`call_method` exige confirmação out-of-band não suportada (`ELICITATION_DENIED`) |
| Slot null provado via colisão forçada | ❌ não testado | Código escrito (`_respawn_slot`), nenhuma colisão forçada para provar contagem antes/depois |
| dz/dt efetivo nos três modos (75/150/300) | ❌ não medido | Só label SPEED do HUD lido; não amostrado z de hazard em dois momentos |

**Oráculo PASS:** não alcançado. Exige vídeo real + teste determinístico + velocidades efetivas medidas.

---

## 5. Estado do ambiente (para retomada)

- Jogo rodando: PID 209587, bridge na porta **9084**, DISPLAY=:0 (RX 570 via renderD128)
- Secret bridge: `.godot/mcp_bridge_9084.secret` (mesmo conteúdo do 9085)
- FPS estimado: ~9 (software rendering neste ambiente)
- Sem erros de script
- Nenhuma alteração commitada; working tree com as 3 files modificadas acima

---

## 6. Próximos passos recomendados

1. Capturar vídeo de 60 s do jogo já rodando (bridge 9084, DISPLAY=:0) com `ffmpeg` ou `import` (ImageMagick) + montagem.
2. Verificar se COLLISION sai do 000 com algum impacto natural.
3. Para teste determinístico com hazards alinhados: reabilitar asteroides ou usar `force_meteor_collision_ahead` (meteoros colidem, mas não são hazards — foge do escopo "não alterar escala/spawn").
4. Medir dz/dt efetivo: amostrar `global_position.z` de um hazard em dois momentos via `get_node_properties`, converter `dz/dt = -velocidade`.
5. Forçar colisão para provar slot null: contagem de hazards antes/depois de uma colisão.
