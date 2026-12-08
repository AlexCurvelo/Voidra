# Voidra

**Voidra** é um jogo arcade 3D de nave no espaço (Godot 4.7.2). Você desvia de asteroides/meteoros, acelera/freia, e ganha pontos passando checkpoints.

## Estado do projeto

**Estado:** protótipo jogável em desenvolvimento. Falta validar o portão G2 (divertido por 2 minutos) em playtest humano. Veja [CHECKLIST-JOGO.md](CHECKLIST-JOGO.md) e [GDD-VOIDRA.md](GDD-VOIDRA.md).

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

O jogo usa uma grade de movimento 96×96, checkpoints que elevam o multiplicador e um medidor de colisão: impactos válidos aumentam o medidor; colisões deixam de ser seguras quando ele chega a 100.

## Estrutura

- `scenes/` — cenas Godot
- `scripts/` — gameplay, voo, geração de obstáculos, UI e rede
- `assets/` — modelos e recursos do jogo
- `GDD-VOIDRA.md`, `GDD-VOIDRA-COMPLETO.md` — documentos de design
- `CHECKLIST-JOGO.md` — fases e portões de validação

