# Checklist do Jogo — do brainstorm ao deploy

> Um caminho único, com **portões de decisão**. Não se avança de fase sem fechar o portão.
> Fase aberta vira dívida. Fase fechada vira jogo.

## Como usar

- Marque `[x]` ao concluir. `[~]` = em andamento.
- Cada fase termina num **portão** (G0…G8): uma pergunta de sim/não.
- Se o portão falhar, **volta uma fase** — não empurra com a barriga.
- Toda decisão relevante vai para `MEMORIA-PROJETO.md` (skill `memoria-projeto`).

---

## Fase 0 — Preparação (30 min)

- [x] Criar `.gitignore` (ignorar `logs/`, `*.zip`, `.godot/`, `export/`)
- [x] Primeiro commit do repositório (commit `2f4d7e7`, push para GitHub privado `AlxCurvelo/Voidra`)
- [x] Criar projeto Godot (`project.godot`)
- [x] Rodar uma cena vazia e fechar (Godot 4.7.2 carrega sem erro)
- [x] Confirmar MCP do Godot conectado (skill `devgame`) — bridge conectado, cena `main.tscn` lida via MCP
- [x] Definir pasta de exports fora do SSD (`/mnt/dados_unicos`)

**Portão G0:** o projeto abre e roda sem erro, e o commit existe.

---

## Fase 1 — Brainstorm e concepção

- [ ] 10 ideias em 10 minutos, sem julgar
- [ ] Filtrar para 3
  > Atalho tomado: a ideia nasceu do nome `Space Runner` → `Voidra`. O brainstorm foi de nomes, não de ideias.
- [ ] Testar as 3 contra as restrições reais:

| Restrição | Limite |
|---|---|
| Escopo | 1 pessoa, tempo livre |
| Hardware | RX 570 4 GB — 3D permitido, mas GL Compatibility + low-poly + LLM local parado nos testes |
| Custo | zero |
| Arte | placeholder → Blender sob demanda |

- [x] Escolher **1** ideia
- [x] Escrever a one-page:

| Campo | Conteúdo |
|---|---|
| Pitch | 1 frase |
| Gênero | ex.: plataforma 2D |
| Loop | o que o jogador repete |
| Fantasia | o que ele sente |
| Referências | 2–3 jogos |
| Público | quem joga isso |

- [x] Definir **3 pilares** (o que não pode dar errado)
- [x] Definir o **MVP** e o **"não faremos"** (lista explícita)
- [x] Nome provisório

**Portão G1:** explico o jogo em 1 frase e o loop em 3 passos, sem gaguejar.

---

## Fase 2 — Protótipo jogável (a nave que avança)

- [x] Movimento automático ao longo da spline (Path3D + PathFollow3D)
- [x] Entrada modular: teclado, Xbox 360, mouse e touch (input_manager.gd)
- [x] Grade 96×96 com movimento suave (não volta ao centro; recovery suave no impacto)
- [x] Controlador de IA (Tab) — zero latência, simula input
- [x] Fast play interface (TCP 7777) — JSON, ~1-10ms, testada
- [x] Obstáculos por raio da câmera, cull por frustum

- [x] Checkpoint com multiplicador (sem timer)
- [x] Timer removido: morte só por `collision_meter`
- [ ] Pontuação e recorde local
- [ ] Morte + reinício em 1 tecla
- [ ] Câmera 3D estável
- [ ] 1 música + 3 SFX
- [ ] Menu mínimo: jogar / recorde

**Portão G2:** é divertido por 2 minutos? **Não → volta para a Fase 1.**

---

## Fase 3 — Vertical slice (uma fatia completa)

- [ ] Uma fase inteira, do início ao fim
- [ ] Um asset 3D definitivo (testar pipeline Blender → GLB → Godot)
- [ ] Som básico (passos, acerto, ambiente)
- [ ] UI mínima: menu inicial, HUD, pausa
- [ ] Salvar e carregar progresso

**Portão G3:** um estranho entende o que fazer **sem** explicação.

---

## Fase 4 — Produção

- [ ] Conteúdo: fases, inimigos, itens, obstáculos
- [ ] Sistemas: progressão, dificuldade, balanceamento
- [ ] Menus completos (início, opções, créditos)
- [ ] Controles: teclado, mouse e gamepad
- [ ] Idioma: pt-BR e/ou inglês
- [ ] Assets restantes (Blender com LLM local parado)

**Portão G4:** o jogo tem começo, meio e fim.

---

## Fase 5 — Polimento

- [ ] *Juice*: partículas, tremor de tela, som de impacto, transições
- [ ] Performance: 60 fps estáveis na sua máquina
- [ ] Acessibilidade: remapear teclas, legendas, contraste, volume
- [ ] Bugs conhecidos: zerados ou documentados
- [ ] Tela de erro amigável (nada de crash seco)

**Portão G5:** não dá vergonha de mostrar para alguém.

---

## Fase 6 — Playtest

- [ ] 3 pessoas jogam (não precisam ser gamers)
- [ ] Observar em silêncio, sem ajudar
- [ ] Anotar **onde travam** e **onde desistem**
- [ ] Corrigir os 5 problemas mais graves
- [ ] Repetir com 1 pessoa nova

**Portão G6:** 3 de 3 terminam sem ajuda.

---

## Fase 7 — Build

- [ ] Presets de exportação (Linux; Windows; Web se fizer sentido)
- [ ] Ícone, nome e versão definidos
- [ ] Testar o build numa pasta limpa (fora do editor)
- [ ] Conferir tamanho e dependências
- [ ] Guardar o build em `/mnt/dados_unicos`

**Portão G7:** o build roda fora do Godot.

---

## Fase 8 — Deploy

- [ ] Página no **itch.io** (grátis)
- [ ] Imagem de capa 630×500
- [ ] 3 GIFs curtos + descrição honesta
- [ ] Build enviado e marcado como jogável
- [ ] Preço: grátis ou *pay-what-you-want*
- [ ] Testar o download/execução como visitante anônimo
- [ ] Link público divulgado

**Portão G8:** o link abre e o jogo roda na máquina de outra pessoa.

> **Web export:** o Godot 4 exige `SharedArrayBuffer`; no itch.io basta marcar a opção correspondente. Se der problema, priorize Linux/Windows.

---

## Fase 9 — Pós-lançamento

- [ ] Divulgar em 2–3 comunidades e num devlog
- [ ] Coletar feedback por 1–2 semanas
- [ ] Corrigir bugs críticos (patch)
- [ ] Escrever a retrospectiva na memória do projeto
- [ ] Decidir: encerrar, expandir ou começar o próximo

---

## Portões (resumo)

| Portão | Pergunta |
|---|---|
| G0 | Abre e roda? |
| G1 | Sei explicar em 1 frase? |
| G2 | Diverte por 2 minutos? |
| G3 | Um estranho entende? |
| G4 | Tem começo, meio e fim? |
| G5 | Não dá vergonha? |
| G6 | 3/3 terminam? |
| G7 | Roda fora do editor? |
| G8 | Roda na máquina dos outros? |

---

## Onde a IA ajuda em cada fase

| Fase | IA local (Qwen 3B) | Nuvem free |
|---|---|---|
| 1 — Brainstorm | ❌ | ✅ ideias, crítica, one-page |
| 2 — Protótipo | ✅ código curto | ✅ quando travar |
| 3 — Slice | ✅ scripts | ✅ arquitetura |
| 4 — Produção | ✅ tarefas repetitivas | ✅ sistemas complexos |
| 5 — Polimento | ✅ ajustes pontuais | ✅ revisão |
| 6 — Playtest | ❌ | ❌ (é humano) |
| 7 — Build | ✅ config | ✅ troubleshooting |
| 8 — Deploy | ❌ | ✅ texto da página |
| 9 — Pós | ❌ | ✅ retrospectiva |

---

## Regras transversais (valem em toda fase)

- **VRAM:** Blender e LLM local nunca ao mesmo tempo (skill `ia-local`).
- **Custo zero:** só ferramentas grátis e modelos locais/nuvem free.
- **HDDs:** builds, assets e modelos em `/mnt/dados_unicos`.
- **Git:** commit ao fim de cada sessão de trabalho.
- **Memória:** decisão relevante → 1 linha com data.
- **Nada destrutivo** sem confirmação.

---

## Primeiro passo

**Fase 0.** São 30 minutos e destravam todo o resto.
