extends SceneTree

## Teste temporário: valida faixa letal + aproximação + cooldown na cena de asteroid_test.
## Rodar: godot --headless --path . --script res://test/asteroid_lethal_check.gd

func _initialize() -> void:
	var scene: PackedScene = load("res://scenes/gameplay/asteroid_test.tscn")
	var n = scene.instantiate()
	get_root().add_child(n)
	await process_frame
	await process_frame

	var obs = n._asteroids[0]
	# Dentro da faixa letal e se aproximando da câmera (+Z).
	obs.global_position = n._lethal_center() + Vector3(0, 0, 50)
	obs.velocity = Vector3(0, 0, 20)
	n._refresh_lethality()
	var letal: bool = obs.letal if false else obs.lethal
	var dano1: bool = n._try_collision_damage(obs)
	var dano2: bool = n._try_collision_damage(obs)  # deve falhar por cooldown
	n._collision_cooldowns.clear()
	obs.velocity = Vector3(0, 0, -20)  # se afastando
	var dano3: bool = n._try_collision_damage(obs)
	# Fora da faixa letal.
	obs.global_position = n._lethal_center() + Vector3(0, 0, 9999)
	obs.velocity = Vector3(0, 0, 20)
	n._refresh_lethality()
	var fora: bool = obs.lethal

	print("RESULT letal_dentro=", letal, " dano_valido=", dano1,
		" cooldown_bloqueia=", (not dano2), " separando_bloqueia=", (not dano3),
		" fora_da_faixa_nao_letal=", (not fora), " meter=", n._collision_meter)
	quit()
