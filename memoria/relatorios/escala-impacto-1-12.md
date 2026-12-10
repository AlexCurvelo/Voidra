# Escala de Nível de Impacto (NI) 1–12

> Quantifica a energia de uma colisão/ataque numa escala única de 1 (risível) a 12 (apocalíptico).
> Serve para **escudo**, **dano na nave** e **poder de armas** falarem a mesma língua.

## Fórmula

```
energia  = 0.5 * massa * velocidade_relativa²
NI       = clamp(round(energia / ni_base), 1, 12)
ni_base  = 25.0  (ajustável no Inspector)
```

## Tabela

| NI | Nome | Energia | Origem típica | Absorção escudo | Dano na nave (meter) |
|----|------|---------|---------------|-----------------|----------------------|
| 1 | Risível | < 25 | micro detrito | 5% | 6 |
| 2 | Baixo | ~50 | asteroide micro | 9,5% | 14,4 |
| 3 | Leve | ~100 | asteroide pequeno | 14% | 22,7 |
| 4 | Moderado | ~200 | asteroide médio | 18,6% | 31,1 |
| 5 | Forte | ~400 | asteroide grande | 23,2% | 39,5 |
| 6 | Intenso | ~800 | asteroide enorme | 27,7% | 47,8 |
| 7 | Severo | ~1600 | asteroide gigante | 32,3% | 56,2 |
| 8 | Crítico | ~3200 | asteroide colossal | 36,8% | 64,5 |
| 9 | Extremo | ~6400 | asteroide monstro | 41,4% | 72,9 |
| 10 | Devastador | ~12800 | nave × monstro | 45,9% | 81,3 |
| 11 | Catastrófico | ~25600 | múltiplos monstros | 50,5% | 89,6 |
| 12 | Apocalíptico | > 25600 | corpo celeste | 55% | 98 |

Interpolação: `lerp(valor_NI1, valor_NI12, (NI-1)/11)`.

## Uso

**Escudo**
```
absorcao = lerp(escudo_absorcao_ni1, escudo_absorcao_ni12, (NI-1)/11)
dano_passante = dano_bruto * (1 - absorcao/100)
```

**Dano na nave**
```
dano_meter = lerp(dano_meter_ni1, dano_meter_ni12, (NI-1)/11)
morte quando collision_meter >= 100
```

**Armas** — cada arma declara seu NI de saída; escudo/armadura do alvo compara NI.

## Mapeamento com os 8 tiers de asteroide

| Tier | Asteroide | NI típico na colisão |
|------|-----------|----------------------|
| 1 | micro | 1–2 |
| 2 | pequeno | 2–3 |
| 3 | medio | 3–4 |
| 4 | grande | 4–5 |
| 5 | enorme | 6–7 |
| 6 | gigante | 7–8 |
| 7 | colossal | 8–9 |
| 8 | monstro | 9–12 |

## Implementação

`scripts/gameplay/asteroid_test.gd`:
- `@export_group("Nível de Impacto 1-12 (Escudo / Danos / Armas)")`
- `ni_base`, `escudo_absorcao_ni1/ni12`, `dano_meter_ni1/ni12`
- `_calcular_ni()`, `_escudo_absorcao_pct()`, `_dano_meter_por_ni()`
- O log `asteroid_collision` já emite `ni`.
