# Auditoria Completa do Projeto — Voidra (demo)

Data da auditoria: 2026-12-01  
Escopo: estrutura do repositório `/home/korwoo/projetos/demo`, scripts GDScript, arquitetura Godot 4.x (`AGENTS.md` / `godot-visual-first`), documentação, skills, memória e higiene de arquivos.  
Restrição aplicada: sem edição manual de `.tscn`/`.tres` (sem ponte MCP Godot ativa) e sem execução de testes no terminal sem permissão prévia.

---

## 1. Resumo Executivo

| Área | Status | Observação |
|---|---|---|
| **Skills e `SKILLS.md`** | Corrigido | Auditoria anterior gerou falso positivo; `skill-creator/SKILL.md` existe no escopo global (`~/.config/opencode/skills/skill-creator/SKILL.md`). Nota incorreta removida de `SKILLS.md`. |
| **Memória e Regras** | Corrigido | `AGENTS.md` (25/100 linhas) e `MEMORIA-PROJETO.md` (≤ 200 linhas) dentro dos limites. Removidos registros falsos/fora de ordem de `2026-12-01` e atualizado com esta auditoria. |
| **Segredos e Segurança** | Aprovado | Nenhum token, senha ou chave exposto nos arquivos de documentação, skills ou memória. |
| **Sidecars `.uid` (Godot 4.4+)** | Aprovado | 100% pareados: todos os `.gd` e `.gdshader` em `scripts/`, `shaders/` e `assets/sky/` possuem `.uid` correspondente, sem órfãos. |
| **Log Flood (`ship_tumble.gd`)** | Corrigido | `disarm_drift()` emitia `TUMBLE.drift_disarmed` a cada frame com boost pressionado (14.657 eventos em 3 min). Agora só registra na transição de estado ativo → desarmado. |
| **Scripts Órfãos / Mortos** | Corrigido | `polyhedron_mesh.gd`, `obstacle_spawner.gd` e `meteor_audio.gd` (e seus `.uid` + diretório vazio `scripts/audio/`) removidos após confirmação de ausência de referências ativas. |
| **Validação Godot 4.7.2** | Aprovado | `--headless --editor --quit` retornou código `0`, zero `SCRIPT ERROR` (apenas aviso de `project.godot` em `Voidra-gdd-worktree`). |
| **Arquitetura Visual Godot 4.x** | Pendente (editor) | Scripts legados do protótipo (`hud_overlay.gd`, `vehicle_controller.gd`, `camera_follow.gd`, `ai_controller.gd`, `ship_tumble.gd`, `spawner_meteoros.gd`, `voidra_flight_hub.gd`) usam `Node.new()`/`add_child()`/`.connect()`/`get_parent()`. Migração exige editor Godot (ou MCP ativo) para montar `.tscn` e sinais visuais. |
| **Higiene do Repositório** | Pendente (decisão) | Há muitos arquivos não rastreados no `git status` (modelos, scripts novos, `Voidra-gdd-worktree/`, `.local/share/tailscale` vazio). Sem commit/push nesta sessão. |

---

## 2. Achados Detalhados e Ações

### A1 — Falso positivo anterior sobre `skill-creator` (Corrigido)
- **O que havia**: `auditoria/padroes-relatorio.md` (P1, P4, P5), `SKILLS.md` e `MEMORIA-PROJETO.md` afirmavam que `skill-creator` não possuía `SKILL.md` visível.
- **Evidência real**: Em `SKILLS.md`, `skill-creator` é listado com escopo `global` (`~/.config/opencode/skills/<id>/SKILL.md`). A verificação direta confirmou `~/.config/opencode/skills/skill-creator/SKILL.md` (3.302 bytes).
- **Ação tomada**: Removida a nota de padrão incorreta de `SKILLS.md`; removidas as linhas falsas/fora de ordem em `MEMORIA-PROJETO.md`; relatório `auditoria/padroes-relatorio.md` reescrito e corrigido (removendo também erros de formatação como `semimpacto`, `End` e tag HTML quebrada).

### A2 — Log flood em `scripts/gameplay/ship_tumble.gd` (Corrigido)
- **Problema**: `disarm_drift()` (linha 236) chamava `VoidraLog.info("TUMBLE", "drift_disarmed", {"reason": "boost_pressed"})` incondicionalmente toda vez que era invocado, mesmo quando a deriva já estava desarmada (registrado anteriormente como 14.657 eventos em 3 min).
- **Ação tomada**: Adicionada guarda `var was_active := drift_armed or _drift_eligible or current_drift_factor > 0.0` para emitir o log apenas quando houver transição real de estado.

### A3 — Integridade de `.uid` e Autoloads (Aprovado)
- **Evidência**: Varredura em `scripts/`, `shaders/` e `assets/sky/` retornou zero `MISSING_UID` e zero `ORPHAN_UID`.
- **Autoloads (`project.godot`)**: `VoidraLog` antes de `Globals` (evitando conflito com a classe nativa `Logger` do Godot 4.7), `MCPRuntimeProbe`, `InputManager` e `GameServer`.

### A4 — Scripts sem uso ativo em `scenes/main.tscn` (Corrigido)
Os arquivos abaixo não eram referenciados em `scenes/main.tscn` nem em outros scripts ativos (exceto comentários):
1. `scripts/gameplay/polyhedron_mesh.gd` (+ `.uid`) — substituído por `AsteroidModel` / `ProceduralAsteroid`.
2. `scripts/gameplay/obstacle_spawner.gd` (+ `.uid`) — substituído por `SpawnerAsteroides` / `vehicle_controller.gd`.
3. `scripts/audio/meteor_audio.gd` (+ `.uid`) — pré-carregamento comentado em `scripts/gameplay/spawner_meteoros.gd` ("audio removido a pedido do usuario").
- **Ação tomada**: Os 3 scripts, seus respectivos `.uid` e o diretório vazio `scripts/audio/` foram removidos. Validação `--headless --editor --quit` no Godot 4.7.2 concluída com código `0` e zero `SCRIPT ERROR`.

### A5 — Desvios da Arquitetura Visual Godot 4.x (`AGENTS.md` / `godot-visual-first`) (Pendente de editor)
Os scripts abaixo foram escritos antes da adoção das diretrizes `godot-visual-first` (`2026-12-01`) e contêm padrões que dependem de cenas `.tscn` no editor para refatoração segura:
- `scripts/ui/hud_overlay.gd`: monta toda a árvore de UI via `Node.new()` + `add_child()` e conecta sinais via `Globals.*.connect(...)`.
- `scripts/vehicle/vehicle_controller.gd`: usa `get_parent() as Path3D`, instancia `HUD_SCRIPT.new()`/`add_child()` e cria spawns via `preload` de `.gd` em vez de `@export var ...: PackedScene`.
- `scripts/camera/camera_follow.gd`, `scripts/ai/ai_controller.gd`, `scripts/gameplay/ship_tumble.gd`: acessam nós via `get_parent()` / `get_node_or_null("Ship")` em vez de `@export` ou `%NomeUnico`.
- `scripts/gameplay/spawner_meteoros.gd` e `scripts/flight/voidra_flight_hub.gd`: instanciam nós filhos via `.new()` + `add_child()`.
- **Recomendação**: Manter funcional no MVP atual e migrar gradualmente via Editor Godot (ou ponte MCP ativa) conforme novas cenas forem criadas.

### A6 — Higiene de Git e Diretórios (Pendente de decisão)
- `git status --short` mostra arquivos modificados (`AGENTS.md`, `MEMORIA-PROJETO.md`, `SKILLS.md`, `scenes/main.tscn`, scripts) e vários não rastreados (`Voidra-gdd-worktree/`, `assets/models/Asteroid/`, `scripts/gameplay/meteor.gd`, etc.).
- Diretório vazio `.local/share/tailscale` presente na raiz do projeto.
- **Recomendação**: Avaliar commit organizado dos arquivos do Voidra, exclusão de `.local/` se não utilizado e decisão sobre manter ou limpar `Voidra-gdd-worktree/`.
