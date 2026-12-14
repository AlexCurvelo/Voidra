---
name: DevGame (Godot + Blender)
description: Fluxo de desenvolvimento de jogos com Godot e Blender: liberar VRAM, habilitar toolsets do MCP Godot, inspecionar cena, editar script, rodar playtest e ler logs. Inclui asteroides, cinturão, hazards, movimento e colisão do Voidra.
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

## Funil de Decisão aplicado ao Voidra

> Instalado em 2026-12-13 (Protocolo Curvelo Hub). Decisão arquitetural, de escopo, custo/performance ou irreversível passa por C1→C2→C3→C4 (AGENTS global) antes de código. Aqui ficam os critérios extras do projeto.

- **Critérios eliminatórios extras no C2:**
  - Exige mais VRAM/RAM do que a RX 570 4 GB / 16 GB sustentam, ou rodar LLM local + Blender/render + navegador juntos.
  - Quebra a arquitetura (edição manual de `.tscn`/`.tres`, `get_parent()` em filho, Tween onde cabe AnimationPlayer/Resource).
  - Cria um segundo dono para o mesmo estado (movimento, save, spawn) — um sistema, um dono.
- **Vetores extras no C3:**
  - Cabeçalho GDD/contrato apagado ou dessincronizado.
  - Reciclagem/spawn fora do alcance da câmera (far) ou sem tempo de aproximação legível (~10 s).
- **Oráculo no C4:**
  - Decisão visual exige prova visual (screenshot/vídeo); headless sozinho não aprova visual.
  - Decisão de lógica exige teste real rodando, sem mock.

---

# Asteroides do Voidra

> Regras invioláveis. Se uma regra aqui conflitar com o código, PARE e reporte com números; nunca corrija a regra em silêncio.

## Convenção do mundo (medida)

- Câmera olha para **+Z**; nave fixa em z ≈ 0; câmera em z ≈ -5.
- O mundo flui para a nave: **z diminui**. Hazards nascem à frente (cam_z + 600..2600) e reciclam atrás da câmera (`z < cam_z - margem`).
- Sinal de velocidade e reciclagem têm a mesma direção. PROIBIDO inverter sinal sem reportar antes: z da nave, z da câmera, vetor da câmera, z de 3 hazards em dois momentos.

## Um dono do movimento

- `WorldFlowSystem` move o grupo `"obstacle"`; hazard está nesse grupo (colisão lê o grupo), logo `vz = 0` no hazard. Somar = movimento duplo.
- Deriva própria só em x/y. `hazard_speed_mult` com dono explícito único, ou não existe.
- Hibernação em 500 u: se a velocidade muda ao cruzar 500 u, é bug.

## Cinturão × perigo

- Cinturão: ~15.000 instâncias MultiMesh, sem colisão, fora de `"obstacle"`.
- Hazards: pool 12–24, mesh + `CollisionShape3D` + `lethal=true`, separação ≥ 60 u.
- `depth_mode_infinite` e parâmetros da cena versionados e iguais entre GitHub e a máquina. Config não versionada escondendo bug = tarefa aberta.

## Escala e prova

- Tempo de aproximação = spawn ÷ velocidade ≈ **10 s**. Nascer dentro do `far = 1800`. Hazard grande e legível na tela; cinturão como pedras ao redor, não poeira embaixo.
- HUD DANGER/radar não prova perigo visível.
- Método: plano aprovado → uma mudança por vez → diff mostrado → prova com número headless **E** tela/vídeo. Sem os dois, não está pronto.
- Commit só do escopo; registrar estado visual bom e como voltar a ele antes de mexer.

## Erros já cometidos (não repetir)

Inverter sinal no chute; reciclagem contrária à velocidade; movimento duplo; `depth_mode_infinite=false` no commit escondido por cena não versionada; spawn 600–2600 u a ~12 u/s (perigo invisível por minutos); declarar pronto só com headless; colisão nas 15.000 pedras; mexer em far + spawn + velocidade juntos.

## MVP congelado

Travessia do cinturão até o túnel, relógio da Terra, uma arma, teste turbo/marcadores. Recursos, escudo e monetização estacionados pós-MVP.
