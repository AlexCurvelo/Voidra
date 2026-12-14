# Protocolo Curvelo Hub — Funil de Decisão C1–C4

> Decisão canônica. Aprovada por Alexandre em 2026-12-13. Tags: funil-de-decisao, protocolo-curvelo-hub, C1-C4, governanca, devgame.

## O que é

Funil obrigatório para decisão arquitetural, de escopo, custo/performance ou irreversível. Atravessa C1→C2→C3→C4 antes de código ou execução. Sem salto de etapa.

## Disparo automático

Havendo escolha entre alternativas ou pedido de conselho/recomendação sobre qual caminho tomar, o agente entra no funil sem esperar comando. Declara que entrou e só recomenda depois do C4.

## Gate de entrada

Fora do território de decisão — bug com causa conhecida, pergunta factual, execução já decidida, tarefa mecânica — o agente executa direto.

## Guardrails

- Zero mock como validação (prova real).
- Ambiente real: Xeon E5-2680 v4, 16 GB RAM, RX 570 4 GB VRAM, Linux Mint, SSD 120 GB + armazenamento secundário.
- Baixo atrito cognitivo.
- Em código, contrato/GDD inline validado antes da lógica.

## Etapas

- **C1 Concepção:** reformular o problema real; máx. 3 escopos; 3–4 alternativas viáveis, sem julgar.
- **C2 Filtro binário:** cada alternativa PASSA/REPROVA — estoura memória/VRAM/CPU/I/O? depende de mock ou gambiarra não verificável? viola o escopo ou exige alto atrito? REPROVA sai com justificativa de 1 linha.
- **C3 Stress test (Murphy):** atacar as finalistas — amnésia de contexto/regressão, nulos e tipagem, I/O e loops, pico de RAM/VRAM. Cada falha exige defesa concreta (fallback, trava, validação, degradação graciosa).
- **C4 Cristalização:** matriz 1–5 — eficácia técnica (peso 3), resiliência (peso 3), simplicidade/custo (peso 2). Declarar a vencedora, entregar 3–5 micro-passos (T1) e o oráculo PASS/FAIL verificável na prática.

## Onde mora

- `~/AGENTS.md` (global) — bloco "## Funil de Decisão (Protocolo Curvelo Hub)".
- Skill `devgame` (`.opencode/skills/devgame/SKILL.md`) — seção "## Funil de Decisão aplicado ao Voidra" (critérios eliminatórios extras no C2, vetores extras no C3, oráculo no C4).
- `AGENTS.md` do projeto — ponteiro de 1 linha.
- Este arquivo + MemPalace (wing `voidra-demo`) — registro canônico.
