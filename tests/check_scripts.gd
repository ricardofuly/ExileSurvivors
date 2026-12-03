extends Node
## Carrega todos os scripts do projeto e acusa erros de parse. Uso:
##   godot --headless --path . res://tests/check_scripts.tscn

func _ready() -> void:
	var bad := 0
	var total := 0
	for dir in ["res://core", "res://run", "res://hub", "res://items", "res://passives", "res://ui", "res://"]:
		var d := DirAccess.open(dir)
		if d == null:
			continue
		for f in d.get_files():
			if not f.ends_with(".gd"):
				continue
			total += 1
			var path: String = dir.path_join(f)
			var s = load(path)
			if s == null or not (s as GDScript).can_instantiate():
				bad += 1
				print("PARSE FAIL: ", path)
	print("CHECK SCRIPTS: %d arquivos, %d com erro" % [total, bad])
	get_tree().quit()
