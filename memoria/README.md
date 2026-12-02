# Memória do projeto — índice e regras

## Estrutura

| Camada | Arquivo | Carregamento | Limite |
|---|---|---|---|
| Regras | `AGENTS.md` | automático em toda sessão | 100 linhas |
| Memória principal | `MEMORIA-PROJETO.md` | lida no início da sessão (ver `AGENTS.md`) | 200 linhas |
| Diários | `memoria/AAAA-MM-DD.md` | sob demanda | sem limite |
| Arquivo | `memoria/arquivo/` | sob demanda | sem limite |
| Relatórios | `memoria/relatorios/` | gerado pelo script | — |

## O que entra na memória

| Entra | Não entra |
|---|---|
| Decisão tomada e o motivo | Log de comandos |
| Restrição do projeto | Saída crua de benchmark |
| Fato recorrente (caminho, porta, versão) | Conversa sem conclusão |
| Armadilha aprendida | Tentativa que falhou sem aprendizado |

## Regras

1. **Formato:** uma linha por fato, começando com `- AAAA-MM-DD: ...`.
2. **Tamanho:** `AGENTS.md` ≤ 100 linhas; `MEMORIA-PROJETO.md` ≤ 200 linhas.
3. **Consolidação:** quando o script acusar excesso ou a cada semana.
   - Fundir duplicatas.
   - Apagar o que virou obsoleto.
   - Mover detalhe para o diário.
4. **Segredos:** nunca gravar tokens, chaves ou senhas.
5. **Exclusão:** só com confirmação do usuário.

## Comandos

| Comando | Ação |
|---|---|
| `/memoria` | Lê e resume o estado atual |
| `/memoria add <texto>` | Registra um fato novo |
| `/memoria consolidar` | Deduplica, encurta e arquiva |

## Rotina semanal

- Script: `scripts/consolidar-memoria.sh --timer`
- Timer: `memoria-consolidar.timer` (systemd user, segunda 09:00)
- Só grava relatório em `memoria/relatorios/` quando há algo fora do limite.
