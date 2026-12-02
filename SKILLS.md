# Skills do projeto — índice

> Limite: **6 skills**. Criar o específico, adaptar o genérico, nunca instalar em massa.
> Toda skill externa precisa de origem, commit e licença registrados aqui.

## Inventário

| ID | Escopo | Status | Origem / licença | Dispara quando |
|---|---|---|---|---|
| `ia-local` | global | ativa | própria | modelo local, KoboldCpp, VRAM, tok/s |
| `vibecoding-hibrido` | global | ativa | própria | escolher local × nuvem, tamanho da tarefa |
| `devgame` | projeto | ativa | própria | Godot, Blender, cena, playtest |
| `memoria-projeto` | projeto | ativa | própria | registrar decisão, consolidar memória |
| `blender-3d` | global | ativa | própria | modelagem 3D, cena, material, render, asset |
| `skill-creator` | global | ativa (adaptada) | `anthropics/skills` @ `b0cbd3df` (Apache-2.0) | criar ou revisar uma skill |

## Regras

1. **Descrição é o gatilho.** Deve conter verbo + quando + termos que o usuário usaria.
2. **Sem duplicar `AGENTS.md`.** A skill referencia os arquivos existentes.
3. **Sem dependência nova** sem aprovação.
4. **Sem segredos.** Nunca token, chave ou senha.
5. **Máximo 6.** Mais que isso dilui a escolha do modelo.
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
