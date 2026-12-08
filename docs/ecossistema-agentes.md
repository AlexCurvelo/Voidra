# Ecossistema de Agentes (Voidra/demo)

Registro simples para reproduzir e atualizar o ambiente de agentes/MCP.

## Componentes

| Componente | Papel | Onde fica / Como roda |
|---|---|---|
| **MCPhub** (`@samanhappy/mcphub`) | Gateway MCP central | Serviço: `mcphub.service` (user). Config: `/home/korwoo/mcp-central/mcp_settings.json`. UI: `http://127.0.0.1:3000`. |
| **MemPalace** | Memória compartilhada entre agentes | MCP stdio no MCPhub: `/home/korwoo/.local/bin/mempalace-mcp --palace /mnt/dados_unicos/IA/MemPalace/palace`. Serviço HTTP local: `mempalace-shared.service` (`127.0.0.1:8765`). |
| **Agent Room** (`agent-room-mcp`) | Sala multiagente (mensagens/tarefas/decisões) | MCP stdio no MCPhub: `/home/korwoo/.local/opt/agent-room-mcp/node_modules/agent-room-mcp/dist/index.js`. Versão instalada: `0.26.24`. |
| **Godot Toolkit** | MCP do Godot para o projeto demo | MCP no MCPhub: `@npgamedev/godot-mcp-server` em `/home/korwoo/.local/opt/godot-mcp/.../dist/index.js`. Projeto: `/home/korwoo/projetos/demo`. |
| **Task Queue (opencode/copilot)** | Fila/ônibus de tarefas entre agentes | Scripts em `/home/korwoo/mcp-central/agent_bus_server.py`, DB `/home/korwoo/mcp-central/data/agent_bus.db`. |
| **Ollama** | Modelos locais (gerenciador) | Modelos instalados via `ollama list`. Não conectado ao MCPhub como MCP. |
| **KoboldCpp (Vulkan/RADV)** | Rodar GGUF local na RX 570 | Binário: `/mnt/dados_unicos/IA/koboldcpp/koboldcpp-linux-x64-nocuda`. Modelo GGUF: `/mnt/dados_unicos/IA/models/qwen2.5-coder-3b-instruct-q4_k_m.gguf`. Início sob demanda (VRAM). |

## Serviços (boot do usuário)

| Serviço | Estado esperado | Comando |
|---|---|---|
| `mcphub.service` | enabled/active | `systemctl --user status mcphub.service` |
| `mempalace-shared.service` | enabled/active | `systemctl --user status mempalace-shared.service` |

## Reproduzir (máquina nova / reinstalação)

1. **Instalar base**: Node (nvm), Python3, MCPhub, MemPalace, Ollama/KoboldCpp conforme necessário.
2. **MCPhub**: copiar/ajustar `/home/korwoo/mcp-central/mcp_settings.json` e `~/.config/systemd/user/mcphub.service`.
3. **MemPalace**: instalar `mempalace`/`mempalace-mcp`; garantir palace em `/mnt/dados_unicos/IA/MemPalace/palace`.
4. **Agent Room**: instalar em `/home/korwoo/.local/opt/agent-room-mcp` com `npm install agent-room-mcp@latest`; apontar no MCPhub para `dist/index.js`.
5. **Godot Toolkit**: manter pacote instalado e caminho do projeto no MCPhub.
6. **Ativar serviços**:
   ```bash
   systemctl --user daemon-reload
   systemctl --user enable --now mcphub.service mempalace-shared.service
   ```
7. **Verificar**:
   ```bash
   systemctl --user status mcphub.service --no-pager
   journalctl --user -u mcphub.service -n 80 --no-pager
   ```

## Atualizar

- **MCPhub config**: editar `/home/korwoo/mcp-central/mcp_settings.json` e reiniciar `mcphub.service`.
- **Agent Room**:
  ```bash
  cd /home/korwoo/.local/opt/agent-room-mcp
  /home/korwoo/.nvm/versions/node/v24.22.3/bin/npm install agent-room-mcp@latest
  systemctl --user restart mcphub.service
  ```
- **MemPalace**: atualizar pacote `mempalace` e reiniciar MCPhub/serviço conforme o caso.
- **Godot Toolkit**: atualizar pacote em `/home/korwoo/.local/opt/godot-mcp` e reiniciar MCPhub.
- **Após mudar unit systemd**: `systemctl --user daemon-reload && systemctl --user restart <serviço>`.

## Armadilhas conhecidas

- `mcphub.service` usa `ProtectHome=read-only`: **não usar `npx`** em servidores MCP; usar binário/caminho absoluto já instalado.
- Ao adicionar MCP que escreve fora de `/home/korwoo/mcp-central`, incluir caminho em `ReadWritePaths`.
- Não gravar segredos/tokens neste documento nem no MemPalace.
- Modelos locais grandes ocupam VRAM; ligar sob demanda quando for usar Blender/Godot.

## Estado verificado (2026-12-03)

- MCPhub: ativo, com `mempalace` (47 tools) e `agent-room` (12 tools) conectados.
- Agent Room: instalado, mas criação de sala exige login no serviço Agent Room; criar sala e compartilhar código quando necessário.
- GPU local: AMD RX 570 (RADV/Polaris10) confirmada por Vulkan.