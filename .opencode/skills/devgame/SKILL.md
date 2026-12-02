---
name: DevGame (Godot + Blender)
description: Fluxo de desenvolvimento de jogos com Godot e Blender: liberar VRAM, habilitar toolsets do MCP Godot, inspecionar cena, editar script, rodar playtest e ler logs.
---

## Quando usar
- Criar ou editar cena, nó, script GDScript ou física no Godot.
- Rodar o jogo, simular input ou depurar erro no Godot.
- Gerar ou ajustar asset 3D no Blender para o jogo.

## Pré-voo (obrigatório)

1. Liberar VRAM/RAM do LLM local:

```bash
/mnt/dados_unicos/IA/perfil-devgame.sh
```

2. Confirmar VRAM abaixo de ~1 GB:

```bash
cat /sys/class/drm/card*/device/mem_info_vram_used | awk '{printf "%.0f MB\n", $1/1024/1024}'
```

3. Confirmar o projeto Godot aberto e o MCP conectado.

## Protocolo do MCP Godot

Sempre nesta ordem — os toolsets vêm desabilitados:

1. `godot_get_server_info` — versão, bridge, cena ativa.
2. `godot_list_toolsets` — estado real das categorias.
3. `godot_enable_toolset` — habilitar só o necessário:
   - `scene_edit` para nós e propriedades
   - `scripts` para GDScript
   - `runtime` + `input` para rodar e simular
   - `testing` para asserções
   - `physics` para corpos e colisões

Nunca chamar ferramenta de toolset desabilitado; nunca adivinhar nome de ferramenta.

## Ciclo de trabalho

```
inspecionar cena/nós → editar (dry_run quando disponível) → salvar
        → rodar/playtest → ler log/erro → corrigir → repetir
```

- Alterações mutantes: usar `dry_run: true` primeiro quando houver dúvida.
- Destrutivas (delete, reload): exigem `confirm: true`.
- Scripts: escrever, checar erros de parse, só então rodar.

## Blender

- Só quando precisar de asset 3D; LLM local **parado**.
- Importar/gerar modelo, conferir `world_bounding_box`, ajustar escala e pousar no chão.
- Exportar para a pasta do projeto Godot.

## Critério de aceite
- Cena abre sem erro.
- Playtest roda e o log não mostra erro novo.
- Nenhuma alteração destrutiva sem confirmação.

## Não faça
- Rodar Godot + Blender + LLM local ao mesmo tempo.
- Editar `.tscn`/`.gd` por fora enquanto o editor está aberto (risco de conflito).
- Apagar nó/cena sem confirmação do usuário.
