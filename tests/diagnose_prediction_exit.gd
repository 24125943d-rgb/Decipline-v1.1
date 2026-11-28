extends SceneTree

func _initialize() -> void:
	call_deferred("run")

func run() -> void:
	var suite: Node = load("res://tests/test_battle_prediction_ui.gd").new()
	root.add_child(suite)
	for method: Dictionary in suite.get_method_list():
		if String(method.name).begins_with("test_"):
			print(method.name, ": ", await suite.call(method.name))
	suite.free()
	await process_frame
	quit()
