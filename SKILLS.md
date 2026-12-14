# Skills do projeto — índice

> Limite: **4 skills ativas** (compactado em 2026-12-04; redundâncias eliminadas).
> **Atualizado 2026-12-13:** as regras de asteroides do Voidra (cinturão, hazards, movimento, colisão) foram coladas na seção "Asteroides do Voidra" do corpo da `devgame`. Nenhuma skill nova foi criada; segue com 4 ativas.
> Toda skill externa precisa de origem, commit e licença registrados aqui.
>
> **Compactação 2026-12-04:** 10 skills ativas reduzidas a 4 por fusão de gatilhos redundantes. As skills fundidas
> permanecem instaladas, mas deixam de ser listadas como ativas (desativar via `metadata.opencode.autoinvoke: false`
> nas globais, se desejado).
> **Ausente 2026-12-04:** o `AGENTS.md` citava a skill global `godot-visual-first`, que **não existe** em nenhum
> dos dois escopos; a menção foi trocada por `devgame`.
> **Tradução 2026-12-03:** o campo `description` (o gatilho) das 3 `blender-*` está em pt-BR, editado no local;
> o corpo do `SKILL.md` segue em inglês. Isso diverge do upstream: atualizar o pacote sobrescreve a tradução.

## Inventário (4 ativas)

| ID | Escopo | Status | Origem / licença | Dispara quando |
|---|---|---|---|---|
| `ia-local` | global | ativa | própria | modelo local, KoboldCpp, VRAM, tok/s, escolha local×nuvem, simplicidade (absorve `vibecoding-hibrido` e `otimizacao-por-simplicidade`) |
| `devgame` | projeto | ativa | própria | Godot, Blender, cena, playtest, mecânica, game feel, dano, spawn, asteroides/cinturão/hazard do Voidra (absorve `game-designer-mode` e a seção Asteroides do Voidra) |
| `memoria-projeto` | projeto | ativa | própria | registrar decisão, consolidar memória |
| `blender-3d` | global | ativa | própria | modelagem 3D, cena, material, render, asset, bpy, exportação, QA (absorve `blender-core`, `blender-export-pipelines`, `blender-asset-qa`) |

### Desativadas por compactação (sob demanda)
- `skill-creator` (criar/revisar skill) — utilitária; reativar quando necessário.
- `vibecoding-hibrido`, `otimizacao-por-simplicidade` — fundidas em `ia-local`.
- `game-designer-mode` — fundida em `devgame`.
- `blender-core`, `blender-export-pipelines`, `blender-asset-qa` — fundidas em `blender-3d`.

## Regras

1. **Descrição é o gatilho.** Deve conter verbo + quando + termos que o usuário usaria.
2. **Sem duplicar `AGENTS.md`.** A skill referencia os arquivos existentes.
3. **Sem dependência nova** sem aprovação.
4. **Sem segredos.** Nunca token, chave ou senha.
5. **Máximo 4 ativas.** Mais que isso dilui a escolha do modelo.
6. **Externa:** ler `SKILL.md` e scripts antes; fixar commit; registrar licença.

## Manutenção

| Ação | Como |
|---|---|
| Atualizar conteúdo | editar `SKILL.md` (OpenCode recarrega sozinho) |
| Desativar do modelo | `metadata.opencode/autoinvoke: false` |
| Revisão | trimestral, ou quando a skill errar o gatilho |
| Remover | só com confirmação do usuário |

## Localização

| Escopo | Caminho |
|---|---|
| Global | `~/.config/opencode/skills/<id>/SKILL.md` |
| Projeto | `.opencode/skills/<id>/SKILL.md` |
| Compatibilidade | `~/.claude/skills`, `~/.agents/skills` |

## Template

`skills-template/SKILL.md` (fora de `.opencode/skills`, para não ser descoberto como skill).
