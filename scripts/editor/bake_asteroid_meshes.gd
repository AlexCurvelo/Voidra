@tool
extends SceneTree
## Headless: godot --headless --editor --path . -s res://scripts/editor/bake_asteroid_meshes.gd
## Salva malhas procedurais como .tres (sem editar .tres manual).

const OUT_DIR := "res://assets/asteroid_meshes"

func _init() -> void:
	var dir := ProjectSettings.globalize_path(OUT_DIR)
	DirAccess.make_dir_recursive_absolute(dir)
	for tier in range(3):
		var mesh := ProceduralAsteroid.build(Vector3(1.0, 1.0, 1.0), tier + 1, 0)
		var path := "%s/asteroid_t%d.tres" % [OUT_DIR, tier + 1]
		var err := ResourceSaver.save(mesh, path)
		print("bake ", path, " err=", err)
	quit()
