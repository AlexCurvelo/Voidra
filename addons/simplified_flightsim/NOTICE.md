# Simplified Flight Simulation - subset vendido no Voidra

- Upstream: https://github.com/fbcosentino/godot-simplified-flightsim
- Asset Store: https://store.godotengine.org/asset/fbcosentino/simplified-flight-simulation/
- Licenca: MIT (ver LICENSE), Copyright (c) 2022 fbcosentino.
- Versao de origem: v1.0.1 (2026-11-18), branch main, Godot 4.

Foram copiados apenas os arquivos necessarios ao modo hibrido do Voidra:
- aircraft_modules/base_module.gd
- aircraft_modules/base_module_spatial.gd
- aircraft_modules/Engine/Engine.gd
- aircraft_modules/Steering/Steering.gd

Alteracoes locais:
- remocao dos @icon (os PNGs do addon nao foram copiados);
- Engine.gd: efeitos sonoros protegidos contra AudioStream nulo;
- plugin.cfg renomeado para deixar claro que este e um subset.

O no Aircraft original NAO foi copiado: o Voidra continua usando PathFollow3D,
grade 3x3, spawn por frustum e o collision meter validado. O host
scripts/flight/voidra_flight_hub.gd apenas chama os modulos no tempo certo e
converte a saida deles em propulsao/inercia para a nave atual.
