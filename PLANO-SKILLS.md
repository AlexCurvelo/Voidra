# Plano — Skills do projeto

> Objetivo: dar ao agente conhecimento operacional reutilizável (máquina + projeto) sem inflar o contexto.
> Regra: **criar o específico, adaptar o genérico, nunca instalar em massa.**

## 📍 Status atual (2026-11-27)

**Plano concluído — fases 0 a 5 executadas.**
6 skills ativas, validação de descoberta 6/6, descrições somando ~195 tokens.
O que resta não é fase do plano: validação em uso (smoke test do Blender, modelo local em sessão, Godot).

## Decisões de base

| Decisão | Valor |
|---|---|
| Escopo | **Misto**: `ia-local`, `vibecoding-hibrido` e `blender-3d` globais; `devgame` e `memoria-projeto` no projeto |
| Limite | **6 skills** no total (incluindo adaptadas) |
| Formato | pasta com `SKILL.md` + `scripts/` + `references/` |
| IDs | kebab-case, igual ao nome da pasta |
| Idioma | pt-BR |
| Segurança | ler `SKILL.md` e scripts antes de instalar; fixar commit; sem auto-update |
| Origem | registrar em `SKILLS.md` (fonte, commit, licença) |

## Fase 0 — Inventário (concluída)

- [x] Verificar diretórios globais e do projeto (todos vazios)
- [x] Confirmar que o OpenCode lê `~/.claude/skills` e `~/.agents/skills`
- [x] Mapear fontes: `anthropics/skills`, `ComposioHQ/awesome-claude-skills`, `VoltAgent/awesome-agent-skills`, `gamedev-skills/awesome-gamedev-agent-skills`
- [x] Definir limite de 6 skills

## Fase 1 — Padrão e índice

- [x] Criar template local de `SKILL.md`
- [x] Criar `SKILLS.md` (índice, origem, licença, status)
- [x] Definir convenção de `description`: verbo + quando usar + termos-gatilho

**Aceite:** template e índice revisados; nenhuma skill criada ainda.

## Fase 2 — Skills próprias (4)

### 2.1 `ia-local` (global)
- [x] `SKILL.md` com paths, start/stop, health check, benchmark e troubleshooting
- [x] `scripts/status.sh` (reaproveita `perfil-vibecoding.sh` e `perfil-devgame.sh`)
- [x] Teste de descoberta: "o modelo local está lento"

### 2.2 `devgame` (projeto)
- [x] Pré-voo: parar LLM e conferir VRAM livre
- [x] Protocolo MCP Godot (habilitar toolsets) e ciclo cena → script → playtest
- [x] Blender só sob demanda, com LLM parado
- [x] Teste de descoberta: "abrir Godot e rodar a cena"

### 2.3 `memoria-projeto` (projeto)
- [x] Regras de registro, formato, limites e consolidação
- [x] Referência a `/memoria` e `scripts/consolidar-memoria.sh`
- [x] Teste de descoberta: "registrar essa decisão"

### 2.4 `vibecoding-hibrido` (global)
- [x] Tabela de roteamento local × nuvem
- [x] Critérios objetivos: tamanho, risco, offline, custo
- [x] Teste de descoberta: "escolher modelo para refatorar"

### 2.5 `blender-3d` (global)
- [x] Pré-voo: parar LLM e conectar addon (`localhost:9876`)
- [x] Ferramentas MCP, regras de bpy, materiais e escala
- [x] Fluxo blockout → asset → material → luz → render → export GLB
- [x] Teste de descoberta: "modelar personagem no Blender"

**Aceite:** cada skill carrega no teste e **não duplica** o `AGENTS.md`.

## Fase 3 — Adaptar externas (1–2)

- [x] Baixar `anthropics/skills` (`skill-creator`) para `/tmp/opencode`
- [x] Auditar `SKILL.md` e scripts: injection, dependências, comandos destrutivos
- [x] Adaptar para pt-BR e caminhos locais
- [x] Registrar origem, commit e licença em `SKILLS.md`

**Aceite:** nenhuma dependência nova; licença registrada; conteúdo revisado linha a linha.

## Fase 4 — Validação

- [x] 6 testes de descoberta (um por skill + 1 negativo)
- [x] Medir custo das descrições no contexto
- [x] Ajustar descrições que não dispararem (nenhum ajuste necessário)
- [x] Confirmar que skill não carregada não injeta o corpo

### Resultado da validação (2026-11-27)

| # | Cenário | Skill escolhida | Esperado | OK |
|---|---|---|---|---|
| 1 | modelo local lento / VRAM cheia | `ia-local` | `ia-local` | ✅ |
| 2 | abrir cena Godot e ler log | `devgame` | `devgame` | ✅ |
| 3 | registrar decisão na memória | `memoria-projeto` | `memoria-projeto` | ✅ |
| 4 | local ou nuvem para refatorar 3 arquivos | `vibecoding-hibrido` | `vibecoding-hibrido` | ✅ |
| 5 | capital da França | nenhuma | nenhuma | ✅ |
| 6 | criar skill para commits | `skill-creator` | `skill-creator` | ✅ |

**6/6 acertos.** Descrições somam 783 caracteres (~195 tokens). Carregamento por ID validado (`ia-local`).

**Aceite:** ≥ 5/6 acertos; descrições somando < 1k tokens.

## Fase 5 — Manutenção

- [x] Regra de revisão trimestral
- [x] Documentar atualização (editar arquivo; recarrega sozinho)
- [x] Registrar decisões na memória do projeto

**Aceite:** rotina escrita em `SKILLS.md`.

## Riscos e mitigação

| Risco | Mitigação |
|---|---|
| Prompt injection em skill externa | ler antes; proibir `curl`/execução remota na skill |
| Dependências novas | exigir aprovação; preferir scripts bash já existentes |
| Diluição da escolha | máximo 6 skills; descrições específicas |
| Segredos | nunca gravar token/chave |
| Duplicação com `AGENTS.md` | skill referencia, não copia |

## Estimativa

| Fase | Tempo |
|---|---|
| 1 — Padrão | 10 min |
| 2 — 4 skills | 60–90 min |
| 3 — Adaptação | 20–30 min |
| 4 — Validação | 20 min |
| 5 — Manutenção | 10 min |
| **Total** | **~2 h** |

## Checklist geral

| Fase | Status |
|---|---|
| 0 — Inventário | [x] |
| 1 — Padrão e índice | [x] |
| 2 — Skills próprias | [x] |
| 3 — Adaptar externas | [x] |
| 4 — Validação | [x] |
| 5 — Manutenção | [x] |
