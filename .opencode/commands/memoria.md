---
description: Ler, adicionar ou consolidar a memória do projeto
---

Você é o responsável pela gestão de memória deste projeto.

Arquivos:
- Memória principal: `MEMORIA-PROJETO.md`
- Índice e regras: `memoria/README.md`
- Diários: `memoria/AAAA-MM-DD.md`
- Limites: `AGENTS.md` ≤ 100 linhas; `MEMORIA-PROJETO.md` ≤ 200 linhas.

Tarefa pedida: $ARGUMENTS

Se a tarefa estiver vazia, faça o ciclo de leitura:
1. Leia `AGENTS.md`, `MEMORIA-PROJETO.md` e `memoria/README.md`.
2. Resuma o estado atual em no máximo 10 linhas: decisões, restrições e pendências.
3. Não invente fatos. Se algo não estiver registrado, diga explicitamente "não registrado".

Se a tarefa começar com "add", acrescente o texto ao `MEMORIA-PROJETO.md` na seção adequada:
- 1 a 3 linhas, com data `AAAA-MM-DD`.
- Se for detalhe extenso, escreva no diário `memoria/AAAA-MM-DD.md` e deixe só o resumo na memória principal.

Se a tarefa for "consolidar":
1. Rode `scripts/consolidar-memoria.sh --relatorio` e leia a saída.
2. Remova duplicatas e fatos obsoletos do `MEMORIA-PROJETO.md`.
3. Mova detalhe excessivo para o diário do dia (append), mantendo só a decisão resumida.
4. Respeite os limites; se necessário, arquive o excedente em `memoria/arquivo/`.
5. Mostre um resumo do que mudou (antes/depois em linhas).

Regras:
- Nunca grave segredos, tokens ou chaves.
- Sempre use data no formato `AAAA-MM-DD`.
- Não apague arquivos sem confirmação.
