# Procedural Sky Stars no Voidra

- Upstream: https://store.godotengine.org/asset/mrpatientniko/procedural-sky-stars/
- Autor: MrPatientNiko
- Licenca: CC0 1.0 Universal (ver LICENSE.txt) — dominio publico, sem obrigacao de atribuicao.
- Versao de origem: 1.0.0 (2026-08-18), Godot 4, compativel com 4.7.2.

Arquivo copiado: `SkyStar.gdshader`. Alteracoes locais: uniformes `star_size_scale`,
`bright_size_scale` e `bright_star_brightness` (pontos ~60% menores e halo reduzido),
para evitar que as estrelas brilhantes dominem a tela com o glow ligado. O material `ShaderMaterial`
e o `Sky` sao sub-resources em `scenes/main.tscn`, aplicados ao `WorldEnvironment`
com `background_mode = 2` (BG_SKY). Uniformes expostos: `space_color`,
`space_blue`, `star_brightness`, `twinkle_speed` e `star_movement`.
