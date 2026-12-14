# Manual de Shaders — Voidra

> Documento técnico completo da coleção de shaders do projeto.
> Padrão de criação/estrutura: ver também `docs/PADRAO-SHADER-TRES.md`.

## Visão geral

- **Motor:** Godot 4.7 (renderer `gl_compatibility`).
- **Regra do projeto:** shader (`.gdshader`) + material (`.tres`) separados. O `.tres` referencia o `.gdshader`; cenas/scripts usam o `.tres` (nunca embutir shader direto na cena).
- **Pasta de shaders:** `res://shaders/`
- **Pasta de materiais:** `res://materials/`
- **Total:** 9 shaders, 10 materiais `.tres`.

### Convenção (resumo)
1. Criar `shaders/nome.gdshader`.
2. Criar `materials/nome_material.tres` apontando para o shader.
3. Na cena/script, carregar o `.tres` (não o `.gdshader`).
4. Parâmetros por instância: `material.duplicate()` quando cada objeto precisa de valores próprios (fade, intensidade etc.).

---

## Catálogo rápido

| Shader | Tipo | Material(is) | Usado por | Propósito |
|---|---|---|---|---|
| `asteroid.gdshader` | spatial | `asteroid_material.tres`, `asteroid_decor_material.tres` | `scripts/vehicle/vehicle_controller.gd` | Asteroides (letal/decor) com rim, emissão e tint de perigo |
| `belt_asteroid.gdshader` | spatial | `belt_asteroid_material.tres` | `scripts/gameplay/asteroid_belt_layer.gd` | Pedras do cinturão (MultiMesh): fade, tumble, lente/vesica, detalhe por distância |
| `meteor.gdshader` | spatial | `meteor_material.tres`, `meteor_mineral_material.tres` | `scripts/gameplay/spawner_meteoros.gd` | Meteoro incandescente (calor, fresnel, pulso) e variante mineral |
| `debris.gdshader` | spatial | `debris_material.tres` | `scripts/gameplay/debris.gd` (+ collision/weapon/impact) | Detritos/fragmentos com glow e fade de vida |
| `impact_flash.gdshader` | spatial (unshaded) | `impact_flash_material.tres` | `scripts/gameplay/impact_flash.gd` / `impact_system.gd` | Flash de impacto (brilho que some) |
| `ship.gdshader` | spatial | `ship_material.tres` | nave (`scenes/player/ship.tscn` / material da nave) | Casco da nave com emissão e fresnel metálico |
| `space_sky.gdshader` | sky | `space_sky_material.tres` | `scenes/main.tscn`, `scenes/world/environment.tres` | Céu espacial procedural (estrelas, linhas de velocidade) |
| `radial_motion_blur.gdshader` | canvas_item | `radial_motion_blur_material.tres` | `scripts/ui/radial_blur_overlay.gd`, `scenes/ui/radial_blur*` | Pós-processo de motion blur radial na tela |
| `camera_post.gdshader` | compositor (gl_compatibility) | (usado via CompositorEffect, não `.tres`) | `scripts/camera/camera_follow.gd` | Pós-processo de câmera: vinheta, aberração cromática, granulação, blur, color grade |

---

## 1. `asteroid.gdshader`

- **Arquivo:** `res://shaders/asteroid.gdshader`
- **Tipo:** `shader_type spatial` (blend_mix, opaque, cull_back, lambert, schlick_ggx)
- **Materiais:**
  - `res://materials/asteroid_material.tres` (asteroide letal / padrão)
  - `res://materials/asteroid_decor_material.tres` (decorativo, mais transparente/suave)
- **Uso:** `scripts/vehicle/vehicle_controller.gd` escolhe o material (letal ou decor).
- **Efeito:** cor base + emissão sutil + rim light pela normal/visão + `danger_tint` mistura a cor de perigo.

### Uniforms
| Uniform | Tipo | Default | Descrição |
|---|---|---:|---|
| `base_color` | vec4 (color) | (0.45,0.42,0.40,1) | Cor base do asteroide |
| `emission_color` | vec4 (color) | (0.20,0.10,0.05,1) | Cor da emissão |
| `emission_strength` | float 0..8 | 0.15 | Intensidade da emissão |
| `metallic` | float 0..1 | 0.05 | Metalicidade |
| `roughness` | float 0..1 | 0.92 | Rugosidade |
| `rim_power` | float 0.1..8 | 2.5 | Potência do rim (maior = borda mais fina) |
| `rim_strength` | float 0..2 | 0.12 | Intensidade do rim |
| `danger_tint` | float 0..1 | 0.0 | Quanto mistura `danger_color` (0 normal, 1 perigo) |
| `danger_color` | vec4 (color) | (1.0,0.25,0.10,1) | Cor do estado de perigo |

### Presets (materiais)
- **asteroid_material.tres:** `base_color` (0.72,0.74,0.78), `rim_strength` 0.35, `emission_strength` 0.15.
- **asteroid_decor_material.tres:** `base_color` (0.25,0.28,0.35,0.55), `rim_strength` 0.08, `emission_strength` 0.05 (mais escuro/transparente, decor).

---

## 2. `belt_asteroid.gdshader`

- **Arquivo:** `res://shaders/belt_asteroid.gdshader`
- **Tipo:** `shader_type spatial` (cull_back, lambert, schlick_ggx, opaque)
- **Material:** `res://materials/belt_asteroid_material.tres`
- **Uso:** `scripts/gameplay/asteroid_belt_layer.gd` (cinturão de fundo em MultiMesh, 1 draw call). O script seta parâmetros em runtime (fade_end, fade_near/band, fade_far_band, detail_distance, fade_color, tumble, drift etc.).
- **Deriva no GPU:** `drift_x_amp`/`drift_y_amp` movem as pedras no vertex shader usando `TIME` + `INSTANCE_CUSTOM` (fase e ritmo por instância). Assim nenhuma transformação de instância é reescrita por frame.
- **Efeito:** albedo (cor ou textura) + rim + emissão opcional; rotação (tumble) por instância no shader; fade por distância (perto/longe) e dissolução na cor de fundo; detalhamento reduz com a distância; lente/vesica (máscara lateral por distância) para moldar o campo; suporta curva global (`belt_curve_*`).

### Uniforms
| Uniform | Tipo | Default | Descrição |
|---|---|---:|---|
| `belt_curve_x` | global float | 0.0 | Curva global no X (global uniform) |
| `belt_curve_start` | global float | 40.0 | Início da curva global |
| `albedo` | vec4 (color) | (0.42,0.42,0.45,1) | Cor base |
| `albedo_texture` | sampler2D | — | Textura opcional |
| `use_texture` | bool | false | Ativa textura |
| `roughness` | float 0..1 | 0.9 | Rugosidade |
| `metallic` | float 0..1 | 0.0 | Metalicidade |
| `rim_strength` | float 0..2 | 0.18 | Intensidade do rim |
| `rim_color` | vec4 (color) | (0.55,0.65,0.85,1) | Cor do rim |
| `emission_strength` | float 0..2 | 0.0 | Emissão |
| `emission_color` | vec4 (color) | (0.2,0.25,0.35,1) | Cor da emissão |
| `enable_tumble` | bool | true | Gira pedras por instância no shader |
| `tumble_strength` | float 0..4 | 1.0 | Força/velocidade do tumble |
| `fade_end` | float | 520.0 | Distância máxima (fim do fade) |
| `fade_near` | float | 0.0 | Início do fade perto da câmera |
| `fade_band` | float | 0.0 | Largura da faixa de fade perto |
| `fade_far_band` | float 0..2000 | 400.0 | Faixa de surgimento no horizonte |
| `fade_color` | vec4 (color) | (0,0,0,1) | Cor para onde dissolve (usar cor do fundo) |
| `detail_distance` | float 100..4000 | 900.0 | Distância até ficar “completo” (longe simplifica) |
| `drift_x_amp` | float | 0.0 | Deriva lateral por instância, no GPU (amplitude em u) |
| `drift_y_amp` | float | 0.0 | Deriva vertical por instância, no GPU (amplitude em u) |
| `lens_enabled` | bool | true | Ativa máscara de lente/vesica |
| `lens_center_y` | float | 0.0 | Centro Y da lente |
| `lens_r_min` | float 5..500 | 45.0 | Raio mínimo da lente |
| `lens_r_full` | float 100..4000 | 1123.0 | Raio máximo |
| `lens_d_ratio_far` | float 0.1..0.95 | 0.80 | Razão d/r longe |
| `lens_d_ratio_near` | float 0.1..0.95 | 0.385 | Razão d/r perto |
| `lens_soft` | float 1..200 | 50.0 | Suavidade da borda da lente |

### Notas
- O script (`AsteroidBeltLayer`) define em runtime: `fade_end`, `fade_near`, `fade_band`, `fade_far_band`, `fade_color`, `detail_distance`, `enable_tumble`, `tumble_strength`, `rim_strength`, `emission_strength`, `roughness` e a textura (`albedo_texture`/`use_texture`).
- Usa `global uniform` `belt_curve_x/belt_curve_start` (compartilhado globalmente).

---

## 3. `meteor.gdshader`

- **Arquivo:** `res://shaders/meteor.gdshader`
- **Tipo:** `shader_type spatial` (blend_mix, opaque, cull_back, lambert, schlick_ggx)
- **Materiais:** `res://materials/meteor_material.tres` (rocha incandescente), `res://materials/meteor_mineral_material.tres` (variante mineral)
- **Uso:** `scripts/gameplay/spawner_meteoros.gd` (carrega/duplica material por meteoro).
- **Efeito:** cor base + calor/emissão no rim (fresnel) com pulso no tempo.

### Uniforms
| Uniform | Tipo | Default | Descrição |
|---|---|---:|---|
| `base_color` | vec4 (color) | (0.35,0.20,0.12,1) | Cor base da rocha |
| `heat_color` | vec4 (color) | (1.0,0.45,0.10,1) | Cor do calor/incandescência |
| `heat_strength` | float 0..10 | 2.0 | Intensidade do calor |
| `metallic` | float 0..1 | 0.1 | Metalicidade |
| `roughness` | float 0..1 | 0.75 | Rugosidade |
| `fresnel_power` | float 0.1..8 | 2.0 | Potência do fresnel (distribuição do calor na borda) |
| `pulse_speed` | float 0..10 | 2.0 | Velocidade do pulso |
| `pulse_amount` | float 0..1 | 0.15 | Amplitude do pulso |

### Presets
- **meteor_material.tres:** base (0.35,0.2,0.12), heat (1,0.35,0.08), strength 2.0.
- **meteor_mineral_material.tres:** base (0.6,0.45,0.15), heat (1,0.85,0.25), strength 2.5.

---

## 4. `debris.gdshader`

- **Arquivo:** `res://shaders/debris.gdshader`
- **Tipo:** `shader_type spatial` (blend_mix, opaque, cull_back, lambert, schlick_ggx)
- **Material:** `res://materials/debris_material.tres`
- **Uso:** `scripts/gameplay/debris.gd` (também referenciado no fluxo de impacto/colisão/weapon).
- **Efeito:** fragmento com brilho (glow) no rim e `fade` para desaparecer ao longo da vida. O script duplica o material por detrito para animar `fade`.

### Uniforms
| Uniform | Tipo | Default | Descrição |
|---|---|---:|---|
| `base_color` | vec4 (color) | (0.55,0.52,0.50,1) | Cor base |
| `glow_color` | vec4 (color) | (1.0,0.60,0.20,1) | Cor do glow |
| `glow_strength` | float 0..8 | 0.3 | Intensidade do glow |
| `metallic` | float 0..1 | 0.05 | Metalicidade |
| `roughness` | float 0..1 | 0.9 | Rugosidade |
| `fade` | float 0..1 | 1.0 | 1 = visível, 0 = sumiu (animado por script) |

### Preset
- **debris_material.tres:** base (0.75,0.82,0.9), `glow_strength` 1.4, `fade` 1.0.

---

## 5. `impact_flash.gdshader`

- **Arquivo:** `res://shaders/impact_flash.gdshader`
- **Tipo:** `shader_type spatial` (unshaded, cull_disabled, blend_mix)
- **Material:** `res://materials/impact_flash_material.tres`
- **Uso:** `scripts/gameplay/impact_flash.gd`, `scripts/gameplay/impact_system.gd`.
- **Efeito:** flash de impacto não iluminado (emission = cor * intensidade * fade), some via `fade`. O script duplica o material para controlar `intensity/fade`.

### Uniforms
| Uniform | Tipo | Default | Descrição |
|---|---|---:|---|
| `flash_color` | vec4 (color) | (1.0,0.85,0.45,1) | Cor do flash |
| `intensity` | float 0..10 | 3.0 | Intensidade |
| `fade` | float 0..1 | 1.0 | 1 = forte, 0 = invisível |

---

## 6. `ship.gdshader`

- **Arquivo:** `res://shaders/ship.gdshader`
- **Tipo:** `shader_type spatial` (blend_mix, opaque, cull_back, lambert, schlick_ggx)
- **Material:** `res://materials/ship_material.tres`
- **Uso:** material da nave (player ship). 
- **Efeito:** casco metálico com emissão base + fresnel nas bordas.

### Uniforms
| Uniform | Tipo | Default | Descrição |
|---|---|---:|---|
| `base_color` | vec4 (color) | (0.08,0.09,0.12,1) | Cor do casco |
| `emission_color` | vec4 (color) | (0.20,0.70,1.0,1) | Cor de emissão (detalhes/luz) |
| `emission_strength` | float 0..8 | 0.4 | Intensidade da emissão |
| `metallic` | float 0..1 | 0.2 | Metalicidade |
| `roughness` | float 0..1 | 0.45 | Rugosidade |
| `fresnel_power` | float 0.1..8 | 3.0 | Potência do fresnel |
| `fresnel_strength` | float 0..2 | 0.4 | Intensidade do fresnel |

### Preset (ship_material.tres)
`base_color` (0.08,0.09,0.12), `emission_color` (0.20,0.70,1.0), `emission_strength` 0.4, `metallic` 0.7, `roughness` 0.35, `fresnel_power` 3.0, `fresnel_strength` 0.8.

---

## 7. `space_sky.gdshader`

- **Arquivo:** `res://shaders/space_sky.gdshader`
- **Tipo:** `shader_type sky`
- **Material:** `res://materials/space_sky_material.tres` (usado como material de sky no Environment)
- **Uso:** `scenes/main.tscn` e `scenes/world/environment.tres` (cena/mundo).
- **Efeito:** fundo de espaço procedural (cor do céu + estrelas por hash de direção) e linhas de velocidade opcionais.

### Uniforms
| Uniform | Tipo | Default | Descrição |
|---|---|---:|---|
| `sky_color` | vec3 (color) | (0.005,0.008,0.02) | Cor do espaço |
| `star_density` | float 0.01..1 | 0.5 | Densidade de estrelas |
| `star_brightness` | float 0.1..5 | 1.4 | Brilho das estrelas |
| `star_threshold` | float 0.90..0.999 | 0.985 | Limiar (maior = menos estrelas) |
| `star_size` | float 0.01..0.5 | 0.08 | Tamanho da estrela |
| `speed_lines` | float 0..1 | 0.0 | Intensidade das linhas de velocidade |
| `speed_line_stretch` | float 0..1 | 0.0 | Alongamento das linhas |

---

## 8. `radial_motion_blur.gdshader`

- **Arquivo:** `res://shaders/radial_motion_blur.gdshader`
- **Tipo:** `shader_type canvas_item`
- **Material:** `res://materials/radial_motion_blur_material.tres`
- **Uso:** `scripts/ui/radial_blur_overlay.gd` (overlay de UI / pós-processo de tela).
- **Efeito:** blur radial amostrando a textura da tela em direção ao centro; mantém área central nítida (`sharp_radius`).

### Uniforms
| Uniform | Tipo | Default | Descrição |
|---|---|---:|---|
| `screen_texture` | sampler2D (hint_screen_texture) | — | Textura da tela (engine) |
| `center` | vec2 | (0.5,0.5) | Centro do blur (UV) |
| `strength` | float 0..0.05 | 0.0 | Força do blur |
| `samples` | int | 8 | Número de amostras |
| `sharp_radius` | float 0..0.4 | 0.12 | Raio central nítido |

---

## 9. `camera_post.gdshader`

- **Arquivo:** `res://shaders/camera_post.gdshader`
- **Tipo:** `shader_type compositoreffect` (CompositorEffect, alvo `gl_compatibility`)
- **Material:** não usa `.tres` comum; o shader é carregado no código (`preload`) e aplicado via CompositorEffect.
- **Uso:** `scripts/camera/camera_follow.gd`.
- **Efeito:** pós-processo de câmera — vinheta, aberração cromática radial, granulação de filme, motion blur radial (por amostras), contraste/saturação, color grading (lift/gamma/gain).

### Uniforms
| Uniform | Tipo | Default | Descrição |
|---|---|---:|---|
| `vignette_strength` | float 0..1 | 0.4 | Força da vinheta |
| `vignette_size` | float 0..1 | 0.6 | Tamanho da vinheta |
| `vignette_smoothness` | float 0..1 | 0.4 | Suavidade da vinheta |
| `chromatic_aberration` | float 0..0.05 | 0.015 | Deslocamento RGB |
| `chromatic_center` | float 0..1 | 0.5 | Centro de influência da aberração |
| `film_grain_strength` | float 0..1 | 0.08 | Intensidade do granulado |
| `film_grain_size` | float 1..8 | 3.0 | Tamanho do granulado |
| `motion_blur_strength` | float 0..1 | 0.0 | Força do motion blur |
| `motion_blur_samples` | float 4..32 | 16.0 | Amostras do blur |
| `contrast` | float 0.5..2 | 1.05 | Contraste |
| `saturation` | float 0..2 | 1.1 | Saturação |
| `lift` | vec3 (color) | (0,0,0) | Lift (sombras) |
| `gamma` | vec3 (color) | (1,1,1) | Gamma (médios) |
| `gain` | vec3 (color) | (1,1,1) | Gain (altos) |

### Notas
- Caso especial: por ser `compositoreffect` (não spatial/canvas/sky material padrão), é aplicado via script/câmera, não via `.tres` no mesmo fluxo dos outros.

---

## Mapa de uso (referência cruzada)

| Sistema | Shader/Material |
|---|---|
| Cinturão de asteroides (fundo) | `belt_asteroid.gdshader` + `belt_asteroid_material.tres` (`AsteroidBeltLayer`) |
| Asteroides letal/decor (perigo) | `asteroid.gdshader` + `asteroid_material.tres` / `asteroid_decor_material.tres` (`vehicle_controller`) |
| Meteoro / meteoro mineral | `meteor.gdshader` + `meteor_material.tres` / `meteor_mineral_material.tres` (`spawner_meteoros`) |
| Detritos | `debris.gdshader` + `debris_material.tres` (`debris.gd`) |
| Flash de impacto | `impact_flash.gdshader` + `impact_flash_material.tres` (`impact_flash/impact_system`) |
| Nave | `ship.gdshader` + `ship_material.tres` |
| Céu/fundo | `space_sky.gdshader` + `space_sky_material.tres` (`main.tscn` / `environment.tres`) |
| Blur radial (UI/tela) | `radial_motion_blur.gdshader` + `radial_motion_blur_material.tres` (`radial_blur_overlay`) |
| Pós da câmera | `camera_post.gdshader` (`camera_follow.gd`, compositor) |

---

## Manutenção

- Ao criar shader novo: seguir `docs/PADRAO-SHADER-TRES.md` e **adicionar uma seção neste manual** (uniforms, material, uso, efeito).
- Ao renomear/mover shader: atualizar `.tres`, scripts/cenas e este manual.
- Ao adicionar uniforme: documentar aqui (tipo, range, default, efeito).

*Gerado a partir dos arquivos reais em `shaders/` e `materials/` (2026-12-12).*
