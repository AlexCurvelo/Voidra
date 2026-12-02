# Plano — IA local híbrida (custo zero)

> Restrições: **sem upgrade de hardware, sem gasto, instalar sempre nos HDDs (poupar o SSD)**.
> Atualizado a cada ação. Legenda: `[ ]` pendente · `[~]` em andamento · `[x]` concluído.

## Hardware verificado

| Item | Valor |
|---|---|
| CPU | Intel Xeon E5-2680 v4 — 14C/28T, 2.4 GHz, AVX2 |
| RAM | 16 GiB DDR4-2133, **1 pente (single channel)** |
| GPU | AMD RX 570, **4 GB VRAM**, Polaris 10 |
| Vulkan | 1.4 via RADV/Mesa 25.2.8 (funciona) |
| Discos | SSD 112 GB (raiz) + LVM dos HDDs em `/mnt/dados_unicos` (1,3 TB livres) |
| SO | Linux Mint 22.3, kernel 7.0 |

## Fase 0 — Diagnóstico

- [x] Levantar CPU/RAM/GPU/Vulkan/discos
- [x] Confirmar que o Ollama já usa `/mnt/dados_unicos/Ollama` (SSD poupado)
- [x] Confirmar que o Ollama oficial cai para CPU na RX 570 (sem Vulkan)

## Fase 1 — Runtime Vulkan (custo zero)

- [x] Criar `/mnt/dados_unicos/IA/` (HDDs)
- [x] Baixar KoboldCpp `nocuda` v1.125.1 (106 MB) para o HDD
- [x] Baixar Qwen2.5-Coder-3B-Instruct Q4_K_M (2,0 GB) para o HDD
- [x] Rodar com `--usevulkan 0 --gpulayers 99`
- [x] Benchmark: **51,8 tok/s**, 37/37 camadas na GPU, ~3,1 GB VRAM
- [x] Criar `start-kobold.sh` e `README-IA.txt`
- [x] Encerrar o servidor de teste e liberar VRAM

**Critério de aceite:** ≥ 8–10 tok/s com GPU ativa → **atingido (51,8 tok/s)**.

## Fase 2 — Roteamento híbrido no OpenCode

- [x] Fazer backup do `~/.config/opencode/opencode.jsonc` no HDD
- [x] Adicionar provider `koboldcpp` (OpenAI-compatível, `http://127.0.0.1:5001/v1`)
- [x] Validar o provider no OpenCode
- [x] Testar requisição com o modelo local
- [x] Criar memória de projeto leve (`MEMORIA-PROJETO.md`) — fallback ao MemPalace
- [x] Documentar o fluxo: local p/ autocomplete, nuvem free p/ arquitetura

**Critério de aceite:** modelo local listado no OpenCode e respondendo; sem OOM. ✅ (`koboldcpp/qwen2.5-coder-3b-instruct-q4_k_m` respondeu)

### Fluxo híbrido (documentado)

| Tarefa | Onde | Modelo |
|---|---|---|
| Autocomplete, funções pequenas, GDScript/Python curto | local | Qwen2.5-Coder 3B (Vulkan) |
| Arquitetura, refatoração grande, GDD, revisão | nuvem free | Gemini Flash / Groq Llama 3.3 70B |
| Fallback offline de raciocínio | local CPU | qwen2.5-coder:7b / qwen3:8b (Ollama) |

Sequência segura: `perfil-vibecoding.sh` → trabalhar → `perfil-devgame.sh` → Godot/Blender.

## Fase 3 — Consolidação (sem hardware)

- [x] Script de perfil `vibecoding` (sobe KoboldCpp)
- [x] Script de perfil `devgame` (para KoboldCpp antes de abrir Blender/Godot)
- [x] Rotina de backup da config e da memória
- [x] Revisão final de custos/limites

**Critério de aceite:** trocar de perfil sem reiniciar a máquina e sem estourar RAM.

## Fase 4 — Gestão de memória

- [x] Vincular a memória no `AGENTS.md` (carregamento automático)
- [x] Criar comando `/memoria` (ler, add, consolidar)
- [x] Criar `memoria/README.md` (índice e regras)
- [x] Criar diário `memoria/2026-11-27.md`
- [x] Criar `scripts/consolidar-memoria.sh`
- [x] Agendar timer semanal (systemd user, segunda 09:00)
- [x] Testar script e timer

**Critério de aceite:** memória carregada automaticamente, consolidação com um comando e alerta semanal quando passar do limite. ✅

## Memória de agente — alternativas avaliadas

Todas exigem um LLM para extrair/resumir fatos. Com o Qwen 3B local a extração é fraca; use Gemini Flash/Groq (free) para essa função.

| Solução | Arquitetura | Peso real nesta máquina | Veredito |
|---|---|---|---|
| **Memória em arquivo** (atual) | `AGENTS.md` + `MEMORIA-PROJETO.md` | ~0 | **Usar agora** — simples, auditável, zero RAM |
| **Mem0 local** | Vetorial + grafo + chave-valor; atualiza fatos | ~0,4–1 GB (Qdrant + SQLite) | **Viável** — melhor opção se quiser fatos automáticos |
| **Letta / Letta Code** (ex-MemGPT) | Harness de agente com memória própria (blocos em markdown no MemFS + recall/archival); CLI local ou App Server | CLI ~0,2–0,5 GB; App Server ~0,5–1,5 GB | **É um agente concorrente do OpenCode**, não um plugin de memória. Só se quiser um segundo agente persistente |
| **Zep / Graphiti** | Grafo de conhecimento temporal | **1,5–2,5 GB+** (Neo4j/FalkorDB, JVM) | **Evitar** — estoura a RAM junto com Godot/Blender |
| **Cognee** | GraphRAG local em Python | ~1 GB+ | Só sob demanda, para cruzar muitos arquivos |

**Nota sobre Letta:** hoje o projeto é o **Letta Code** (harness open source, `npm i -g @letta-ai/letta-code`, Node 22.19+). Estado local em `~/.letta/lc-local-backend` — mova com `LETTA_LOCAL_BACKEND_DIR` para o HDD. Aceita provedores locais (Ollama, LM Studio, llama.cpp) e OpenAI-compatíveis. Não substitui o OpenCode como "plugin": ele **é** o agente.

**Decisão:** manter arquivo agora; se precisar de busca semântica/fatos automáticos, instalar **Mem0 + Qdrant** (leve, Rust) usando LLM na nuvem free para extração. Graphiti/Neo4j e Cognee ficam fora desta máquina.

## Custos

| Item | Custo |
|---|---|
| KoboldCpp + modelo | R$ 0 |
| Ollama (já instalado) | R$ 0 |
| APIs free tier (Gemini Flash/Groq) | R$ 0 (com limites) |
| Hardware | R$ 0 (sem upgrade) |

## Limites aceitos

- 7B/8B locais na CPU: ~1,5–3,5 tok/s (fallback offline).
- 4 GB VRAM: 3B confortável; 7B só parcial.
- Sem dual-channel, modelos grandes nunca serão rápidos.
- Free tiers mudam sem aviso.

## Registro de ações

| # | Ação | Status |
|---|---|---|
| 1 | Plano criado | [x] |
| 2 | Backup da config | [x] |
| 3 | Provider local adicionado | [x] |
| 4 | Provider validado | [x] |
| 5 | Memória de projeto | [x] |
| 6 | Scripts de perfil | [x] |
| 7 | Rotina de backup | [x] |
| 8 | Fase 2 e 3 concluídas | [x] |
