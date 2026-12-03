extends Node
## Resumo das métricas locais (core/metrics.gd):
##   godot --headless --path . res://tools/metrics_report.tscn [-- --bot | --file=CAMINHO.jsonl]
## Para medir com o bot: rode várias vezes  godot --headless --path . -- --autorun --until=760 --metrics
func _ready() -> void:
	var path := Metrics.PATH
	for a in OS.get_cmdline_user_args():
		if a == "--bot":
			path = Metrics.PATH_BOT
		if a.begins_with("--file="):
			path = a.trim_prefix("--file=")
	print(Metrics.report(Metrics.load_rows(path)))
	get_tree().quit()
