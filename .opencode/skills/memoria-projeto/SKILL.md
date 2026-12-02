---
name: Memória do Projeto
description: Registrar decisões, restrições e armadilhas na memória do projeto e consolidar quando passar do limite, sem poluir o contexto.
---

## Quando usar
- Uma decisão foi tomada (stack, caminho, arquitetura).
- Descobriu-se uma restrição ou armadilha que vai se repetir.
- A memória passou do limite ou o timer semanal avisou.
- O usuário pede para lembrar de algo.

## O que registrar

| Entra | Não entra |
|---|---|
| Decisão + motivo | Log de comandos |
| Restrição do projeto | Saída crua de benchmark |
| Fato recorrente (path, porta, versão) | Conversa sem conclusão |
| Armadilha aprendida | Tentativa falhada sem aprendizado |

## Formato

- Uma linha por fato: `- AAAA-MM-DD: fato`.
- Na memória principal: 1–3 linhas, só o essencial.
- Detalhe extenso: diário `memoria/AAAA-MM-DD.md`.

## Limites
- `AGENTS.md` ≤ 100 linhas.
- `MEMORIA-PROJETO.md` ≤ 200 linhas.

## Procedimento

1. **Registrar:** acrescentar na seção adequada de `MEMORIA-PROJETO.md`.
2. **Detalhar:** se passar de 3 linhas, escrever no diário do dia e resumir na principal.
3. **Consolidar:** rodar `scripts/consolidar-memoria.sh --relatorio`, remover duplicatas e fatos obsoletos, mover detalhe para o diário, arquivar excedente em `memoria/arquivo/`.
4. **Verificar:** rodar o script de novo e confirmar "Status: OK".

## Comandos
- `/memoria` — ler e resumir.
- `/memoria add <texto>` — registrar.
- `/memoria consolidar` — deduplicar e encurtar.

## Regras
- **Nunca** gravar token, chave ou senha.
- Sempre data `AAAA-MM-DD`.
- Não apagar arquivo sem confirmação.
- Não duplicar o que já está no `AGENTS.md`: referencie.
