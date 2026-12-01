extends Control

# 连接 START 按钮的信号
func _on_start_button_pressed():
	# 修改这里：直接进入 C 的家园场景
	get_tree().change_scene_to_file("res://scenes/home/home.tscn")

# 连接 QUIT 按钮的信号
func _on_quit_button_pressed():
	get_tree().quit()

# Codex 按钮跳转 block_lab.tscn
func _on_codex_button_pressed():
	get_tree().change_scene_to_file("res://scenes/block_lab.tscn")
