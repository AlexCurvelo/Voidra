# Padrão Shader + .tres (Voidra)

Padrão simples para todo efeito visual do jogo.

## Estrutura

- `shaders/<nome>.gdshader` — código do efeito (o que ele faz).
- `materials/<nome>_material.tres` — material salvo que aponta para o shader e guarda os valores padrão.
- Cena/nó no Godot — aplica o material (Inspetor).

## Regras

1. **Visual no shader/.tres, não no código.**
   - Cores, brilho, tamanho, intensidade, velocidade do efeito = `uniform` no shader e valor no `.tres`.
   - Código só mexe em valor **dinâmico de runtime** (ex.: força do blur conforme velocidade, fade diminuindo no tempo).

2. **Nome igual e claro.**
   - Shader: `shaders/meteor.gdshader`
   - Material: `materials/meteor_material.tres`
   - Variante: `materials/meteor_mineral_material.tres`

3. **Shader com controles bons (Inspetor).**
   - Use `uniform` com tipo e faixa:
     - cor: `uniform vec4 base_color : source_color = ...;`
     - número: `uniform float intensity : hint_range(0.0, 10.0) = 1.0;`
   - Nome do parâmetro simples (o que significa).

4. **`.tres` sempre existe para cada shader.**
   - Mesmo que o material também esteja na cena, manter o `.tres` como padrão reutilizável.

5. **Aplicação na cena pelo Inspetor.**
   - No nó: Material/Material Override → carregar o `.tres` (ou ShaderMaterial com o shader).
   - Sem hardcode de material no script.

6. **Painel/controles com descrição curta.**
   - Todo `@export`/controle novo deve ter comentário `##` curto acima explicando o que faz.

## Passo a passo (novo shader)

1. Criar `shaders/<nome>.gdshader` com `uniform`s.
2. Criar `materials/<nome>_material.tres` apontando para o shader.
3. Ajustar valores padrão no `.tres`.
4. Aplicar no nó/cena pelo Inspetor.
5. Se precisar animar algo em runtime, o código só atualiza o parâmetro já existente no shader.

## Exemplo mínimo (.tres)

```tres
[gd_resource type="ShaderMaterial" load_steps=2 format=3]

[ext_resource type="Shader" path="res://shaders/exemplo.gdshader" id="1"]

[resource]
shader = ExtResource("1")
shader_parameter/intensity = 1.0
```
