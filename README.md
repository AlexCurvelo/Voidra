# Voidra

**Voidra** é um protótipo de jogo arcade 3D de voo espacial, desenvolvido em Godot. Pilote uma nave por um campo de asteroides e meteoros, acelere ou freie para escapar de colisões e atravesse checkpoints para aumentar o multiplicador de pontuação.

## Estado do projeto

O projeto está em desenvolvimento como protótipo jogável. O portão G2 — confirmar por playtest que o jogo é divertido por dois minutos — continua pendente de validação humana após as alterações atuais. Consulte [`CHECKLIST-JOGO.md`](CHECKLIST-JOGO.md) para o estado das fases e [`GDD-VOIDRA.md`](GDD-VOIDRA.md) para o design do MVP.

## Requisitos

- Godot **4.7.2**
- GDScript, renderer **GL Compatibility** e física **Jolt**

## Executar

1. Abra `project.godot` no Godot 4.7.2.
2. Execute a cena principal `scenes/main.tscn`.

## Controles

| Ação | Teclado |
|---|---|
| Mover a nave | A/D e W/S ou teclas de seta |
| Acelerar / boost | Shift |
| Frear | Ctrl |
| Turbo | T + Shift |
| Alternar piloto de IA | Tab |

O jogo usa uma grade de movimento 72×72, checkpoints que elevam o multiplicador e um medidor de colisão: impactos válidos aumentam o medidor; colisões deixam de ser seguras quando ele chega a 100.

## Estrutura

- `scenes/` — cenas Godot
- `scripts/` — gameplay, voo, geração de obstáculos, UI e rede
- `assets/` — modelos e recursos do jogo
- `GDD-VOIDRA.md`, `GDD-VOIDRA-COMPLETO.md` — documentos de design
- `CHECKLIST-JOGO.md` — fases e portões de validação

