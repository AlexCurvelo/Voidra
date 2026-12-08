# Resumo simples (2026-12-03)

## Como está agora
- **Nave:** move suave para os lados, **não volta ao centro** sozinha, e volta do impacto com **recuperação suave**.
- **Grade:** **96×96**.
- **Asteroides:** cenas `scenes/gameplay/asteroid.tscn` + `t1/t2/t3`. Forma aleatória com limite seguro. Ao quebrar, vira **2 pedaços menores** até o tamanho mínimo.
- **Spawner:** `SpawnerAsteroides.asteroid_scene` ligado na `main.tscn`.
- **Perigo extremo:** depois do nível 100, dificuldade sobe **exponencial**. Desligar fácil: `danger_extreme_enabled=false`.
- **Performance/logs:** smoke headless ok (~60-130 fps dependendo do cenário). `GameplayRecorder` desligado (`recording=false`).

## O que você pode ajustar
- **Asteroide:** `distortion_strength`, `min_split_scale`, `next_tier_scene`, `shape_seed`.
- **Perigo:** `danger_extreme_enabled`, `danger_extreme_base`, `danger_ramp_per_100m`.

## Validado / falta validar
- **Validado:** scan `SCRIPT ERROR=0`, smoke 40s, perigo passou de 100, split em cena isolada (`scene_split:true`).
- **Falta:** ver na tela (visual) e confirmar split em gameplay normal.
