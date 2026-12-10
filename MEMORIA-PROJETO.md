# Memória do Projeto — demo

> Memória leve (fallback ao MemPalace). **Consolidada em 2026-12-08**: histórico literal em `memoria/arquivo/MEMORIA-PROJETO-2026-12-08-completo.md`; detalhe por dia em `memoria/AAAA-MM-DD.md`.

## Contexto
- Projeto em `/home/korwoo/projetos/demo` (Godot 4.7.2 em `/mnt/dados_unicos/Apps/Godot/Godot_v4.7.2-stable_linux.x86_64`).
- Objetivo: vibecoding + devgame (Godot + Blender) com IA local híbrida, custo zero.
- Restrições: sem upgrade de hardware, sem gasto, instalar sempre nos HDDs (`/mnt/dados_unicos`), poupar o SSD.

## Hardware
- CPU Xeon E5-2680 v4 (14C/28T, 2.4 GHz, AVX2); RAM 16 GiB DDR4-2133 single channel (gargalo principal).
- GPU AMD RX 570 4 GB (Polaris 10), Vulkan via RADV; Linux Mint 22.3, kernel 7.0.

## Stack decidida
- LLM local: KoboldCpp Vulkan (`/mnt/dados_unicos/IA/koboldcpp/`) + Qwen2.5-Coder-3B-Instruct Q4_K_M (`/mnt/dados_unicos/IA/models/`); ~52 tok/s, 37/37 camadas na GPU, ~3,1 GB VRAM.
- OpenCode usa `koboldcpp/qwen2.5-coder-3b-instruct-q4_k_m` (`http://127.0.0.1:5001/v1`); nuvem free (Gemini Flash/Groq) só para arquitetura.
- Memória: este arquivo (leve); Qdrant/Mem0 só sob demanda.

## Regras operacionais
- Nunca LLM local + Blender/render + navegador juntos (VRAM/RAM); parar KoboldCpp (`pkill -f koboldcpp-linux-x64-nocuda`) antes do Blender.
- Modelos/binários nos HDDs; SSD só SO e cache. Tokens/chaves só em env ou config local, nunca no repositório.

## Estrutura de memória
- `AGENTS.md` (auto, ≤100 linhas) → regras + arquitetura visual Godot.
- `MEMORIA-PROJETO.md` (este, ≤200 linhas) → decisões e armadilhas; `memoria/AAAA-MM-DD.md` diário; `memoria/arquivo/` excedente; `memoria/relatorios/` gerados.
- `/memoria` (`.opencode/commands/memoria.md`): ler, add, consolidar; script `scripts/consolidar-memoria.sh` + timer systemd segunda 09:00.

## Decisões — projeto e ferramentas
- 2026-11-27: Google Forms de HQs publicado (HTML local como fallback); plano local híbrido custo zero em `PLANO-IA-LOCAL.md`; skills em `PLANO-SKILLS.md` (4 próprias + até 2 adaptadas, limite 6).
- 2026-11-27: 6 skills ativas no limite: `ia-local`, `vibecoding-hibrido`, `blender-3d` (globais), `devgame`, `memoria-projeto`, `skill-creator` (Apache-2.0); descoberta 6/6 (~195 tokens de descrição).
- 2026-11-27: Blender 5.3 via `DISPLAY=:0`, addon MCP em `127.0.0.1:9876` (protocolo 16, addon v2.0), smoke OK; telemetria do addon desligada (`disable_telemetry` + `DISABLE_TELEMETRY=1` no provider `blender`) porque enviava eventos ao Supabase do autor — vale após reiniciar o MCP.
- 2026-11-27: GitHub MCP oficial 2.3.0 em `/mnt/dados_unicos/Apps/github-mcp-server/`; repo privado `AlxCurvelo/Voidra`; identidade git Korwoo <alxcurvelo@gmail.com>, credencial em `~/.git-credentials` (chmod 600).
- 2026-11-29: Assets avaliados (`memoria/relatorios/2026-11-29-avaliacao-assets.md`): **rejeitados** Advanced Logger (C#/.NET), Rokojori (C#/20 MB), Match-3 (2D). Instalados `addons/gdscript_refactoring` V1.0.14 e `addons/coldrock-gdgist` 2610.2 (habilitados), `addons/gdscript-templates` v1.7.1 desligado (atalhos duplicados); snippets em `.gdgist/`.
- 2026-12-01: Regras de Arquitetura Visual Godot 4.x em `AGENTS.md` + skill global `~/.gemini/config/skills/godot-visual-first/SKILL.md` (Editor Visual Primeiro, zero edição manual de `.tscn`/`.tres`, `@export`, sinais visuais, `.uid`, Contrato de Paragem).
- 2026-12-01: Auditoria (`auditoria/padroes-relatorio.md`): corrigido falso positivo do `skill-creator` (existe em escopo global), fim do flood `TUMBLE.drift_disarmed`, 3 scripts órfãos removidos (`polyhedron_mesh.gd`, `obstacle_spawner.gd`, `meteor_audio.gd` + `.uid`).

## Decisões — jogo
- 2026-11-27: Jogo **Voidra** (codinome `voidrun` descartado, nome ocupado): MVP 3D checkpoint racer com GL Compatibility + low-poly. Docs: `GDD-VOIDRA.md` (one-page), `GDD-VOIDRA-COMPLETO.md` (visão 2.0: 360°, combate dual), `TD-VOIDRA.md`, fases 0–9 em `CHECKLIST-JOGO.md`, deploy grátis no itch.io. G1 fechado, G2 em aberto; vazio é mecânica do MVP.
- 2026-11-27: Fase 0 validada: projeto Godot 3D + `.gitignore` + estrutura, primeiro commit `2f4d7e7` no repo privado.
- 2026-11-28: Input modular (teclado, Xbox 360, mouse, touch) em `input_manager.gd` (autoload); IA alterna com Tab e simula input; `GameServer` TCP 7777 (JSON por linha, ~1–10 ms) com `state/move_*/play/stop/ping/ai_toggle`.
- 2026-11-28: `VoidraLog` (autoload antes de `Globals`): console + `user://voidra/logs/` + ring buffer 1500 consultável por TCP (`logs/log_config/log_stats/log_clear`), níveis TRACE..ERROR (TRACE off).
- 2026-11-28: Fluxo base: nave **fixa** (`progress=0`), obstáculos fluem (`z -= flight_speed·delta`), timer **removido** (checkpoint só dá multiplicador), restart automático apenas em `collision_meter` 100, dano com cooldown (approach ≥1,0 u/s, 0,6 s por id) e culling só por frustum (`camera_far` teve de subir do default 4000, que impedia qualquer saída de visão).
- 2026-11-28: Modo híbrido com subset MIT do Simplified Flight Simulation (`addons/simplified_flightsim/`, v1.0.1, Engine + Steering) e host `scripts/flight/voidra_flight_hub.gd`; `state.flight` exposto no TCP 7777.
- 2026-11-28→12-07: Grade cresceu 3×3 → 12×12 → 24×24 → 36×36 → 72×72 → 96×96 → **180×180** (atual, overrides no nó `Follower` de `main.tscn`: `speed=20`, `boost_speed_ratio=30`, `turbo_max_multiplier=60`); IA avalia de forma esparsa (custo não cresce com a grade).
- 2026-11-29: Controles: Shift/RB boost, Ctrl/LB freio, **turbo RB+RT** (overdrive; hoje `turbo_solo_multiplier=20` no código), manobra lateral/vertical na velocidade da propulsão, deriva armada ao soltar o boost e desarmada ao manobrar, speed lines no `SkyStar.gdshader` (centro fixo `vec2(0.75,0.5)`, só esticamento radial).
- 2026-11-29: Toda variação de velocidade tem lerp (exceto ricochete); câmera acompanha a velocidade real; `coast_time_per_ratio` alonga a desaceleração ao soltar o boost (Ctrl continua curto). Céu estrelado procedural (`SkyStar.gdshader`, CC0).
- 2026-11-29: Casco visual com `tumble_integrator.gd` (Euler/RK4, inércia (1,2,3.5), damping 0, `dzhanibekov_flip`) só no Hull; drift por velocidade em 3 estágios (firme/tremor/deriva) com recuperação por slerp; giro de repouso no eixo longitudinal; nariz inclina para X/Y (máx 20°).
- 2026-11-29: Colisão arcade: `BodyProperties` (escala/densidade/restituição/rigidez/fragilidade, massa = densidade×escala³), impulso com massa reduzida e torque, fragmentação, `ricochet_lateral_cap=60`, `collision_speed_loss_ratio=0,85`, `collision_power=0` no stun, spawns colidem entre si em cadeia.
- 2026-11-29: Meteoros são **categoria separada** dos asteroides (projétil ambiental): `SpawnerMeteoros`, 1–3 peças, 2–4× cruzeiro, rastro, aviso HUD/áudio, variantes errante/chuva/mineral, lasca→núcleo→explosão, cull por raio (TD §37, `memoria/relatorios/2026-11-29-meteoros.md`). Arma hitscan (Espaço/F/clique/X, 5 tiros/s, 600 u, 10 módulos/tiro) e tiro carregado em A/E.
- 2026-11-30→12-03: Asteroides redesenhados: 6→**8 tiers** com `ProceduralAsteroid` (icosaedro deformado por `FastNoiseLite` determinístico, sem buracos), 2–16 partes, `damage_meshes` + `apply_damage()`, pool/templates por setor, divisão exponencial (filhos 2 tiers abaixo, micro→3 debris, `min_split_size=0,25`), `cluster_chance=0`, spawn em horizonte distante com emerge (escala 0,12→1) + faixa visível 110–230 u, `SPAWN_TIERS[].diameter_m` e classes astronômicas no GDD (1 u = 65 m, nave 130 m).
- 2026-11-29: Telemetria TCP é a fonte de validação (`state.physics`, `body`, `grid_lane`, `tumble`, `ricochet`, `spawn_ranges`): medir no jogo, não confiar só em inspeção visual.
- 2026-11-30: Cor provisória da nave removida: `Hull` usa os 3 materiais importados do `fighter03_mesh` e `_update_ship_color()` foi apagado — a cor azul era reaplicada todo frame por `vehicle_controller.gd` e por `ai_controller.gd`/`game_server.gd`, então não bastava apagar o `material_override` da cena.
- 2026-12-01: Playtest headless de 5 min: 0 `SCRIPT ERROR`, sem restart, 38 checkpoints, 5 colisões nave↔obstáculo, 4 splits; `spawn_ray_fallback` só no começo.
- 2026-12-01: Perímetro de letalidade 3D dinâmico (volume à frente, nave na parede traseira, refresh por margem de faixa +0,2 s, meteoros excluídos) e **Danger 0–100** no HUD controlando frequência/velocidade/peso.
- 2026-12-01: HUD declarado no editor: `scenes/ui/hud_overlay.tscn` (17 nós, `%NomeUnico`, `layer=15` na cena), minimapa em `scripts/ui/hud_minimap.gd` (`VoidraMinimap`), vinheta em `scenes/ui/hud_vignette_gradient.tres`, `meteor_alert.tscn` (layer 20); cada cena roda isolada com F6.
- 2026-12-02: Radar/spawn: `_spawn_z_offset` distribui spawns entre faixa próxima e horizonte (sem lacuna no meio) e `_despawn_old_obstacles` mantém corpos à frente dentro do horizonte.
- 2026-12-02: Extração de cenas via MCP Toolkit: `scenes/player/ship.tscn` e `scenes/ui/hud_overlay.tscn` instanciadas em `main.tscn` (`Track/Follower/Ship`, `.../HUD`); FlightEngine/FlightSteering viraram `FlightHub` e `MeteorAlert` virou cena. Geometria do `fighter03.glb` mantida embutida em `ship.tscn` (120/120 vértices idênticos ao glb; instanciar o glb reintroduz risco de orientação).
- 2026-12-02: Composição/Call Down: `get_parent()` eliminado dos nós estáticos (`configure_from_vehicle()` + `track_path` exportado, lookup por `%Nome`); `VehicleController` com `class_name`, grupo e `@export var hud: VoidraHUD` com fallback. Os `*System` do VC **não** viraram nós (são o controller fatiado, 428 acessos a campos privados). 12 sistemas extraídos (VC 2738→1817 linhas; 5 autoloads: VoidraLog, Globals, InputManager, GameServer, MCPRuntimeServer).
- 2026-12-03: `GameplayRecorder` (JSONL em `user://voidra/recordings/`), placar único `Globals.score` (IA = NPC, sem placar próprio), `recording=false`; grade 96×96, ~60 fps, `meter_max=0` em 3 min.
- 2026-12-06/07: Controles analógicos: deadzones no Inspetor (inner/outer/axial) e ganhos por modo (cruzeiro/boost/turbo/freio); deadzone externa remapeia 0..1 (antes o comando cheio ficava em 0,95); atrito lateral só amortece (antes zerava a velocidade e travava a nave); `friction_damping_share=0.5` (evita superamortecimento 16×3,5); `maneuver_speed_min/max_ratio` limita a manobra a 0,5×–2× do cruzeiro; trava final com erro <0,05 u; `movement_system` com resposta imediata e banking em `ship_tumble` (`max_bank_angle`).
- 2026-12-07: Câmera: `follow_x/y/z=true` (com `false` a nave saía da tela na grade 180×180), mira por ângulo de tela (`ship_screen_offset_deg=6`) em vez de `look_at` (que jogava a nave ~13° abaixo), **um** lerp de recuo (antes dois em cascata), `min_follow_distance=6`, X/Z travados na nave e só Y suavizado, `max_boost_lag` 0–5 no Inspetor; estilo NFS com FOV por estado (cruzeiro 75°, freio 70°, boost 90°, turbo 100°) e roll/pitch inerciais aplicados após o `look_at`.
- 2026-12-07: Ações novas em `project.godot`: `camera_look_*` (RS), `camera_recenter` (R3/C), `pause` (Start/Esc), deadzones stick 0.2 / gatilho 0.05; pause ligado no HUD e `special_weapon` (A/E) no tiro carregado.

## Decisões — MCP e memória
- 2026-12-02: **Godot MCP ativo = `addons/godot_mcp_toolkit`** (NPGameDev v1.1.2; ponte `@npgamedev/godot-mcp-server@1.1.2` em `/home/korwoo/.local/opt/godot-mcp`, ws `127.0.0.1:6550`, runtime 6570, registry `~/.local/share/godot-mcp-toolkit`). O `tools.godot.*`/bridge 9080 (hybridindie) está abandonado/não instalado — não confundir. 113 ferramentas embutidas + 2 meta, 28 grupos, 36 visíveis na conexão.
- 2026-12-02: MCPhub (`mcphub.service` systemd user, `WorkingDirectory=/home/korwoo/mcp-central`, settings em `mcp_settings.json`, UI `127.0.0.1:3000`, health em `/health`) sobe os servidores; editar o JSON exige `systemctl --user restart mcphub` (não recarrega em quente). Regra: sempre binário já instalado com `/home/korwoo/.nvm/versions/node/v24.22.3/bin/node`, **nunca `npx`**.
- 2026-12-08: `.mcp.json` do projeto com node absoluto + `dist/index.js` e `GODOT_MCP_PROJECT_PATH=/home/korwoo/projetos/demo` **armadilha:** a unit tem `ProtectHome=read-only`, então `npx` estoura `npm EROFS` no cache — só binário já instalado. Verificado rodando: hub active, `/health` = **10/10 conectados** (eram 3; `/api/*` exige token), editor em 6550, `--tools-count` = 36 eager + 2 meta + 79 sob demanda.
- 2026-12-08: Consolidada esta memória (210 → ~100 linhas) sem perder decisões nem armadilhas; histórico literal arquivado em `memoria/arquivo/MEMORIA-PROJETO-2026-12-08-completo.md`.

## Armadilhas
- 2026-11-28: Não nomear autoload de `Logger` — é classe nativa do Godot 4.7 e o autoload é ignorado.
- 2026-11-29: `SurfaceTool.append_from(mesh, surface_idx, transform)`; `SceneTree.get_node_or_null()` não existe (usar `root.get_node_or_null()`); sem `tanf()/sqrtf()`; `ArrayMesh.generate_normals()` não existe e `ARRAY_VERTEX` exige `PackedVector3Array` — usar `SurfaceTool`.
- 2026-11-29: Impulso de cluster estourava `Basis.set_axis_angle` → `TumbleIntegrator.max_angular_speed=30 rad/s` + guard de eixo não finito.
- 2026-11-30: `Array` de template é passado por referência — sem `.duplicate()` em `_create_obstacle`, `reset_for_pool()` limpava `module_positions` compartilhado e `detach_module()` sempre retornava vazio.
- 2026-11-30: Frente do jogo é **+Z**; `camera_follow` derivava de `-Ship.basis.z` e deixava tudo atrás da câmera (nó `Ship` girado 180° em Y). Minimapa usa `Vector2(rel.x, -rel.z)`.
- 2026-11-30: `MeshInstance3D` sem mesh no nó `Ship` gerava aviso → tipo trocado para `Node3D`.
- 2026-12-01: `begin_emerge()` chamava `_finish_emerge()` antes de capturar a escala-base → todo corpo nascia em escala 1 (visual 3–6× menor que a hitbox; era a "hitbox invisível").
- 2026-12-01: `tier_index` nunca era gravado em `_create_obstacle` → todo impacto caía no ramo micro; `spawn_monster_ahead` passava índice de tier onde se esperava template.
- 2026-12-01: `setsid ... &` + `kill $!` deixava instâncias do Godot vivas e o TCP respondia pelo processo antigo (medições mentiam) — rodar sem `setsid` e conferir `ps`.
- 2026-11-30: Além do eixo, asteroides ficaram invisíveis porque a deriva cortava a potência em 3 pontos do controller e tudo nascia a ~1100 u (<1 px por peça); hoje há faixa visível 110–230 u.
- 2026-12-01: `_build_template_visual`/`_fused_mesh_for` viraram dead code ao simplificar os aglomerados (removidos, 277 linhas).
- 2026-12-02: Rodar o jogo headless sobrescreve `~/.local/share/godot-mcp-toolkit/projects.json` (`port: -1`, `token_path: ""`) e a ponte quebra com `ws://127.0.0.1:-1` → fixar `GODOT_MCP_EDITOR_PORT` e reiniciar o editor.
- 2026-12-02: `AUTH_FAILED` na instância do usuário: subir editor dedicado (`GODOT_MCP_EDITOR_PORT=6560 godot --path . --editor --headless`) e apontar a ponte para a mesma porta.
- 2026-12-02: `resource_write`: `offsets` só como array JSON puro (não `{type:'PackedFloat32Array'}`, grava zeros) e enviar `offsets` + `colors` na mesma chamada (escrita nova do gradient zera as cores).
- 2026-12-02: `runtime_screenshot` só grava em `user://screenshots/` e `game_start` não funciona com editor headless → subir o jogo direto e usar `runtime_port`.
- 2026-12-02: Godot reescreve `project.godot` ao fechar (removeu `emulate_mouse_from_touch`) — reconferir diffs após playtest.
- 2026-12-05/08: Edição por ferramenta de arquivo pode não chegar ao disco (arquivo ficou com `npx` e data antiga) — conferir com `stat`/`cat`/parse antes de dizer que está aplicado.
- 2026-12-08: Terminal exige permissão do usuário (regra do projeto); verificações de MCP anteriores a esta data foram só por leitura de arquivos.
- 2026-12-10: Cena de teste de asteroides agora tem Nível de Impacto (NI) 1–12 (`ni_base=25`, interpolação de escudo/dano) e aplica a faixa letal do jogo principal: `lethal_radius=220`, `lethal_rear_margin=6`, `lethal_hysteresis=8`, aproximação mínima 1,0 u/s, cooldown 0,6 s por id, dano +10 no meter. Validado por `test/asteroid_lethal_check.gd`.
- 2026-12-10: Corrigidos na cena de teste: despawn atrás da câmera (`z > camera.z + 50`), reciclagem do pool sem `queue_free`, movimento mesmo hibernado (senão nunca acorda), `nil`→`null` e `pop_back()` com tipo explícito (parse errors), e `spawn_distance` do `.tscn` estava 100 (agora 1750).
- 2026-12-10: Cinturão de fundo (`asteroid_belt_layer.gd`) em MultiMesh: 1500 pedras, 1 draw call, sem colisão, fade para a cor do fundo perto da câmera (`fade_near 250` + `fade_band 350`) e reciclagem por instância (paralaxe real). Tamanho = 1,5× a grade 96×96 → 2592 × 1728 u (±1296 × ±864). Cena de teste usa o mesmo material `materials/belt_asteroid_material.tres`.
- 2026-12-10: Spawn dos asteroides de perigo agora é uma faixa sobre a grade inteira (±864 × ±576) em vez de 3 pontos; `aim_at_camera_pct = 0.35` (35% vem na nave, o resto segue reto na faixa). Correção: `add_child` duplicado em obstáculos do pool gerava erro de árvore.
- 2026-12-10: Cinturão virou faixa horizontal irregular (9600×640, cruza o horizonte), não bloco: borda recortada (`irregularity`), pedras maiores concentradas no centro (`big_center_bias`) e deriva vertical suave (`drift_y_max`); recicladas reaparecem no far plane para o campo não esvaziar após a entrada.
- 2026-12-10: Cinturão refinado (asteroid_test): 1,2× a grade quando dentro (2074×1382), nasce minúsculo no horizonte e abre com a aproximação; profundidade 0 = infinito/contínuo sem cortes; 4 asteroides de perigo seguem reto (aim_at_camera_pct=0); LOD (ponto→asteroide) e fade de horizonte.
- 2026-12-10: Tentativa de máscara vesica piscis alongada no shader (surge minúscula e abre até 1,2× a grade) — NÃO confirmada pelo usuário ("não deu certo ainda", commit dbce5d5). Continuar amanhã ajustando a forma/crescimento da lente.
