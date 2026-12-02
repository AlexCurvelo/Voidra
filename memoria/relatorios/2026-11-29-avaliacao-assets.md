# Avaliação de assets da Godot Asset Store para Voidra (2026-11-29)

Contexto avaliado: Godot **4.7.2**, projeto **GDScript puro** (sem .NET/C#), janela real
com interface TCP 7777, hardware RX 570 4 GB / 16 GB RAM, restrição de custo zero.
**Decisão de 29/11:** instalados os três plugins de editor (Refactoring, GDGist
e Templates); Advanced Logger, Rokojori e Match-3 continuam fora. Todos os itens
abaixo estão marcados como *unstable* pelo publicador na loja; as versões
instaladas foram fixadas e validadas com scan `--headless --editor --quit`.

| Asset | Versão / licença | Compatibilidade | Veredito | Uso no Voidra |
|---|---|---|---|---|
| [GDScript Templates](https://store.godotengine.org/asset/rumys/gdscript-templates/) | v1.7.1, MIT, 36,04 KB, atualizado 18/11/2026 | mín. 4.5; 4.7.2 na lista | **Adotar se quiser snippets globais** | ~100 templates + `Ctrl+E`/`Ctrl+Space`; acelera escrita de `.gd`. Zero custo em runtime. Config fica no editor, não no repositório. |
| [GDGist Community Edition](https://store.godotengine.org/asset/coldrock-games/gdgist-community-edition/) | 2610.2, MIT, 40,83 KB, atualizado 30/10/2026 | mín. 4.6; 4.7.2 na lista | **Alternativa ao Templates** | Snippets por projeto em `.gdgist` (versionável), inserção contextual com `RAlt+.`. Pro (global/editor scripts) é pago — não necessário. |
| [GDScript Refactoring Plugin](https://store.godotengine.org/asset/quanty-bandit/gdscript-refactoring-plugin/) | V1.0.14, MIT, 60,63 KB, atualizado 18/09/2026 | mín. 4.6; testado em 4.6/4.7; usa LSP na porta 6005 | **Adotar primeiro (editor)** | Rename e *find references* com escopo correto, incluindo nomes em string/`Callable` — essencial aqui por `call("spawn_horizon")`, `call_deferred("_spawn_obstacles")`, `has_method(...)`, comandos TCP e sinais. Zero custo em runtime. |
| [Godot Advanced Logger](https://store.godotengine.org/asset/shotix/godot-advanced-logger/) | v2.4.0, MIT, 146,64 KB, atualizado 25/10/2026 | mín. 4.2, mas **exige Godot .NET/C#** | **Não adotar agora** | `VoidraLog` já faz console + arquivo + ring buffer 1500 + TCP + níveis + filtros + contadores. Trocar por este exigiria C#/.NET e não traria ganho de FPS. Aproveitar ideias: JSONL paralelo, overlay de debug e mute de canais (parcialmente já feito). |
| [Rokojori Action Library](https://store.godotengine.org/asset/rokojori/rokojori-action-library/) | v0.6, **Rokojori Public Indie License**, 19,92 MB, atualizado 08/06/2026 | mín. 4.6.3; marcado instável | **Não adotar** | VFX/câmera/procedural úteis em teoria, mas é projeto C# de 20 MB com licença própria e sobrepõe sistemas já escritos (`camera_follow.gd`, `impact_flash.gd`, shader de estrelas). Risco alto, ganho baixo. |
| [Starter Kit Match-3](https://store.godotengine.org/asset/kenney/starter-kit-match-3/) | 1.0.0, MIT + sprites/áudio CC0, 947,95 KB, atualizado 23/08/2026 | mín. 4.6 | **Não adotar** | Template 2D de outro gênero. Serviria só como referência de partículas/UI; o burst de impacto do Voidra já está em `scripts/gameplay/impact_flash.gd`. |

## Plano recomendado

1. **Refactoring Plugin** em worktree isolado: copiar `addons/gdscript_refactoring/`,
   habilitar em Project → Project Settings → Plugins, validar rename de
   `spawn_horizon`/`force_collision_ahead` e conferir que referências em `.tscn`
   continuam manuais (limitação conhecida do plugin).
2. **Um único gerenciador de snippets**, no máximo:
   - `GDScript Templates` se a preferência for rapidez e templates globais prontos;
   - `GDGist Community` se a preferência for snippets do Voidra versionados no repo.
   Sugestões de snippets: `vlog`, `tcpcmd`, `vbody`, `emerge`, `flash`, `tier`.
3. **Não instalar** Advanced Logger, Rokojori nem Match-3. Copiar apenas conceitos
   leves para `voidra_logger.gd` se necessário: saída `.jsonl` paralela e painel
   *watch* na HUD (o radar de `BodyProperties` continua pendente e separado).

## Otimização: onde estes recursos ajudam (e onde não ajudam)

- **FPS:** nenhum deles melhora o quadro atual. O jogo já roda travado em
  `avg_frame_ms≈16,67` (VSync) com pool, 48 templates pré-gerados, malha fundida,
  LOD a 700 u, hibernação a 500 u, casca limitada a 512 módulos, broad phase
  ordenado por Z e guardas em `VoidraLog.is_enabled()`.
- **Tempo de desenvolvimento:** refactoring + snippets reduzem erro em rename
  e boilerplate, especialmente nos ~15 scripts com comandos TCP dinâmicos.
- **Risco:** todos marcados como instáveis; C# (Rokojori/Advanced Logger) mudaria
  toolchain, tamanho de export e fluxo de build sem necessidade. Licença própria
  da Rokojori também fica fora da regra "MIT/CC0, custo zero" do projeto.

## Instalação realizada em 29/11/2026

- `addons/gdscript_refactoring/` (V1.0.14) e `addons/coldrock-gdgist/` (2610.2)
  habilitados em `project.godot`; `addons/gdscript-templates/` (v1.7.1) instalado,
  mas **desligado** para não duplicar atalhos com o GDGist.
- ZIPs baixados pelo link oficial da loja (redirect assinado) e conferidos:
  `refactor.zip` 59.205 B, `gdgist.zip` 39.873 B, `templates.zip` 35.195 B —
  todos MIT. LSP do Refactoring usa a porta 6005 já livre no editor.
- Snippets do Voidra em `.gdgist/`: `vlog`, `tcpcmd`, `vbody`, `emerge`,
  `flash`, `tier`. Os 6 foram lidos de volta por `GdGistManager.load_gist()`
  em headless (`GIST_COUNT=6`).
- Scan `--headless --editor --quit` terminou em `EXIT=0` sem erros de parse;
  classes `QbScopeFilter` e `GDGistPlugin` registradas. Nenhum código de runtime
  do jogo foi alterado pelos plugins.
- Prova de valor do Refactoring: `qb_string_call_scanner.gd` em headless achou
  as 2 referências em string de `force_collision_ahead` e as 2 de
  `spawn_horizon` (`game_server.gd`), além das 2 de `begin_emerge` em
  `vehicle_controller.gd` — exatamente o caso que um find/replace normal
  deixaria quebrado.

Sem commit e sem push destes assets até decisão explícita.
