# Shader Presets (saves de configuração)

## O que é
Saves dos parâmetros dos shaders/materiais do jogo.

- **`default.json`** (esta pasta, versionado) — configuração padrão inicial.
- **Saves do usuário** (`user://shader_presets/`) — salvos com **data/hora** e **comentário** do que foi modificado.

## Formato do nome (saves do usuário)
`YYYY-MM-DD_HHMMSS_nome.json`

Ex.: `2026-12-12_213500_asteroide_mais_claro.json`

## Conteúdo de cada save
- `name`: nome do preset
- `date` / `datetime`: quando foi salvo
- `comment`: o que foi modificado
- `items`: lista de materiais com seus parâmetros (`shader_parameter`)

## Como salvar (no jogo/código)
Usar `scripts/tools/shader_preset_manager.gd`:

```gdscript
var mgr := ShaderPresetManager.new()
add_child(mgr)
# salvar (gera arquivo com data+comentário em user://shader_presets/)
mgr.save_preset("Aumentei o rim do asteroide e deixei o belt mais claro", "asteroide_mais_claro")

# carregar default
mgr.load_preset("res://shader_presets/default.json")

# listar
var lista := mgr.list_presets()
```

## Como criar um save manualmente
Copie `default.json`, renomeie com data + nome, e preencha:
- `date` e `datetime`
- `comment` (o que mudou)
- ajuste os valores em `items[].params`
