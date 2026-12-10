# Escala de Impacto — 8 Tiers de Asteroides

> Regra base: **um único impacto** entre a nave e um asteroide de determinado tier.
> Energia de impacto = 0.5 × massa × velocidade_relativa²
> Dano efetivo = energia / resistência, onde resistência = rigidez × (1/fragilidade)
> Se dano ≥ threshold → o asteroide fragmenta (lasca/núcleo/explode)

## Parâmetros Globais de Impacto

| Parâmetro | Valor | Significado |
|-----------|-------|-------------|
| `impact_damage_threshold` | 50.0 | Energia mínima para causar dano no asteroide |
| `impact_rigidity_factor` | 1.0 | Multiplicador da rigidez na resistência |
| `impact_fragility_factor` | 1.0 | Multiplicador da fragilidade na resistência |
| `collision_radius_nave` | 1.0 u | Raio de colisão da nave |
| `meter_max` | 100.0 | Limite do collision_meter (morte) |

---

## Tabela de Tiers — Resultado de Um Único Impacto

| # | Tier | Escala (u) | Diâmetro (m) | Massa rel. | Velocidade (u/s) | Energia impacto | Resistência | Resultado 1 impacto | Dano na nave |
|---|------|-----------|-------------|-----------|-----------------|-----------------|-------------|---------------------|--------------|
| 1 | **micro** | 1.5–2.0 | 372–582 | 1× | 15–20 | Muito baixa | Muito baixa | **Lasca** (dano nível 1/3) | +5–10 meter |
| 2 | **pequeno** | 2.0–2.6 | 624–1212 | 2× | 18–24 | Baixa | Baixa | **Lasca** (dano nível 1/3) | +10–15 meter |
| 3 | **medio** | 2.6–3.2 | 2292–8256 | 4× | 22–28 | Média | Média | **Lasca** (dano nível 2/3) | +15–25 meter |
| 4 | **grande** | 3.2–4.0 | 7860–17121 | 8× | 26–32 | Alta | Alta | **Resiste** (sem dano visível) | +25–35 meter |
| 5 | **enorme** | 4.0–4.8 | 12000–22000 | 12× | 30–36 | Muito alta | Muito alta | **Resiste** (sem dano visível) | +35–45 meter |
| 6 | **gigante** | 4.8–5.4 | 17466–31644 | 16× | 34–42 | Extrema | Extrema | **Resiste** (sem dano visível) | +45–55 meter |
| 7 | **colossal** | 5.4–5.8 | 24000–36000 | 20× | 38–46 | Máxima | Máxima | **Resiste** (sem dano visível) | +55–65 meter |
| 8 | **monstro** | 5.8–6.0 | 30900–39321 | 25× | 42–50 | Extrema+ | Extrema+ | **Resiste** (apenas tiro carregado danifica) | +65–80 meter |

---

## Lógica de Um Único Impacto por Tier

### Tiers 1–3 (micro, pequeno, medio) — Fragmentam no 1º impacto
- Energia suficiente para superar a resistência → `apply_damage()` é chamado
- **micro**: 1 impacto = 1 lasca (damage_level 1/3, meteor_core = false)
- **pequeno**: 1 impacto = 1 lasca (damage_level 1/3)
- **medio**: 1 impacto = 1 lasca (damage_level 2/3, fica mais danificado)
- Após 3 lascas acumuladas → explosão + fragmentos

### Tiers 4–8 (grande, enorme, gigante, colossal, monstro) — Resistem ao 1º impacto
- Energia não supera a resistência → asteroide não danifica visualmente
- A nave ainda recebe dano (collision_meter), mas o asteroide permanece intacto
- **monstro**: requer tiro carregado (charged=true) para sofrer dano; impacto comum não lasca

---

## Fórmula de Impacto (implementada em `asteroid_test.gd`)

```gdscript
# Energia cinética da colisão
energia := 0.5 * massa * velocidade_relativa.length_squared()

# Resistência do asteroide
resistencia := rigidez * impact_rigidity_factor / maxf(fragilidade * impact_fragility_factor, 0.001)

# Dano efetivo
dano := energia / resistencia

# Se dano >= threshold → aplica dano (lasca/fragmenta)
if dano >= impact_damage_threshold:
    apply_damage(charged=false)
```

---

## Dano na Nave (collision_meter)

O dano na nave é proporcional à energia do impacto, não à resistência do asteroide:

| Tier | Dano por impacto (meter) |
|------|-------------------------|
| micro | 5–10 |
| pequeno | 10–15 |
| medio | 15–25 |
| grande | 25–35 |
| enorme | 35–45 |
| gigante | 45–55 |
| colossal | 55–65 |
| monstro | 65–80 |

A morte ocorre quando `collision_meter >= 100`.

---

## Arquivo de referência

Este documento espelha os 8 tiers já definidos em `scripts/vehicle/vehicle_controller.gd` (const `SPAWN_TIERS`, linhas 221–230) e a regra de impacto implementada em `scripts/gameplay/asteroid_test.gd`.
