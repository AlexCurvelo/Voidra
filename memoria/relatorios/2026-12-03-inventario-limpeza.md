# Inventário de limpeza — 2026-12-03

**Nada foi apagado nem editado neste passo.** Só leitura: `git status`, greps, `find` e leitura de cenas/scripts.

## Números do projeto

| Item | Quantidade |
|---|---|
| Scripts `.gd` | 224 |
| Cenas `.tscn` | 13 |
| Recursos `.tres` | 6 |
| Arquivos `.uid` | 226 |
| `.uid` órfãos (sem arquivo correspondente) | **0** |
| `tmp_*`, `.bak`, `.orig`, `~` | **0** |
| Git | 29 modificados, 15 não rastreados, **0 deletados** |
| Editor | Godot 4.7.2 aberto, ponte MCP escutando em 6005/6550 |

## 1. Legado comprovado

| Item | Prova | Ação |
|---|---|---|
| `fused_cluster` | 0 ocorrências em código; só 2 notas que já dizem "removido" (`MEMORIA-PROJETO.md:193`, `GDD-VOIDRA.md:517`) | nada a remover; manter **uma** nota no GDD |
| `obstacle_spawner` | 0 arquivos no disco; `GDD-VOIDRA.md:485` e `:491` são **duas seções iguais**, mais o "Resumo em uma frase" na `:497`; `TD-VOIDRA.md:584` | GDD: juntar em um bloco único com "removido em 2026-12-02". TD: uma linha de nota |
| `polyhedron_mesh`, `meteor_audio` | 0 arquivos; só docs (`GDD`, `TD`, `auditoria`) | mesma situação; opcional |
| `auditoria/padroes-relatorio.md` | relatório histórico | **não tocar** |

## 2. Cenas de asteroide

- `asteroid.tscn` — **vivo**: `main.tscn:58` liga em `SpawnerAsteroides.asteroid_scene`; malha `asteroid_t3.tres`; próximo tier = `t2`.
- `t1` ← referenciado por `t2`. `t2` ← referenciado por `asteroid.tscn`.
- `t3` — **cena órfã**: nenhum arquivo aponta para ela e o conteúdo é idêntico ao `asteroid.tscn` (mesma malha, mesmo `distortion_strength`).
- Quem usa a cadeia: `collision_system.gd:255` (`next_tier_scene` → `instantiate()` na quebra).
- **Decisão:** `t3.tscn` pode sair (nada aponta); `t1`/`t2` ficam. Remover **pelo editor/MCP + scan**, nunca à mão.

## 3. `asteroid_belt` — MANTER

Não está em `main.tscn`, mas é usado em runtime: `vehicle_controller.gd:7` (preload), `:498` (`_setup_asteroid_belt`) e `lethal_perimeter_system.gd:110`. É o cinturão letal do perímetro. Só o comentário da linha 16 está desatualizado.

## 4. Fallback do `ProceduralAsteroid` — já está como se quer

`asteroid.gd:20`: gera malha **só se `mesh == null`**. As cenas já trazem `.tres`, então o fallback nunca dispara nelas. Nada a mudar.

## 5. Órfãos e arquivos de apoio

- `.uid`: 0 órfãos — a regra vale, mas não há nada a limpar hoje.
- `tmp_*`: 0 no projeto. Sobras existem só em `.godot/editor/*.cfg` (cache do editor, ignorado pelo git).
- `.mcp.json`: **ignorado pelo git** (`.gitignore`), tem só nomes de variáveis (`GODOT_MCP_PROJECT_PATH`, versão) — sem token no repositório.
- `logs/`: ignorado pelo git.
- `/tmp`: ~7 MB de screenshots/logs antigos (`voidra_*`) — fora do repositório, opcional apagar.
- `memoria/`: 8 arquivos, 48 KB — **histórico, não tocar**.
- `formulario-interesse-hqs.html` (14 KB) na raiz: não é do jogo. Decidir à parte.

## 6. Docs com número errado (só texto)

| Local | Diz | Real |
|---|---|---|
| `scripts/vehicle/vehicle_controller.gd:39` | grade 72x72 | 96x96 (`grid_columns/rows = 96`) |
| `scripts/gameplay/asteroid_belt.gd:16` | grade 72x72 | 96x96 |
| `GDD-VOIDRA.md:56` | "índices 0..71" | 0..95 |
| `TD-VOIDRA.md:164` | "0..71, `_lane_center=35.5`" | 0..95, centro 47.5 |
| `GDD-VOIDRA.md:485–497` | `obstacle_spawner` triplicado | um bloco só |

Já corretos: `README.md`, `CHECKLIST-JOGO.md`, `GDD-VOIDRA-COMPLETO.md`, o restante do GDD/TD.
Menções a 72×72 em `MEMORIA-PROJETO.md:128` e em `memoria/relatorios/2026-11-29-*` são **históricas**: preservar.

## 7. Desempenho — `RadialBlurLayer`

- `main.tscn:151` instancia a cena; shader fullscreen com 8 amostras, renderer `gl_compatibility`.
- Não há "render scale" configurado no `project.godot`.
- **Decisão:** medir antes de mexer (`gameplay_recorder` / log de perf). Não remover agora.

## Ordem de execução (quando autorizar)

1. `git commit` do trabalho atual (29 modificados + 15 novos) — limpar com a árvore limpa.
2. Editor + **scan** → `SCRIPT ERROR = 0`.
3. Docs: 4 correções de grade + consolidar `obstacle_spawner` no GDD.
4. Remover `asteroid_t3.tscn` pelo editor (após o commit).
5. **scan** + smoke + `git diff` de conferência.
6. Registrar 1 linha na `MEMORIA-PROJETO.md` (consolidando outra — limite de 200 linhas).

## Não fazer

- Não apagar `.uid`, `.tscn` ou `.tres` à mão.
- Não tocar `memoria/`, `auditoria/` nem histórico do GDD.
- Não commitar `.mcp.json`, `logs/`.
- Não remover `asteroid_belt`, `SpawnerMeteoros`/meteoros nem `RadialBlurLayer` sem medição.
