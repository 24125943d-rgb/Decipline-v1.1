class_name BattleResultUI
extends Control

static var pending_result: RefCounted = null

@onready var result_title = $CenterContainer/PanelContainer/MarginContainer/VBoxContainer/ResultTitle
@onready var time_label = $CenterContainer/PanelContainer/MarginContainer/VBoxContainer/TimeLabel
@onready var survivor_list = $CenterContainer/PanelContainer/MarginContainer/VBoxContainer/SurvivorList
@onready var btn_return = $CenterContainer/PanelContainer/MarginContainer/VBoxContainer/BtnReturn


func _ready():
	if pending_result != null:
		var r: BattleResult = pending_result
		pending_result = null
		# 把结果存进传令兵，方便地图界面读取
		RunManager.pending_battle_result = r
		setup_ui(r)
		return

	# 测试假数据这里补上 is_timeout = false
	var fake_units = [
		{"name": "CharacterA", "side": "ally", "hp": 100, "max_hp": 100, "alive": true},
		{"name": "CharacterB", "side": "ally", "hp": 45, "max_hp": 100, "alive": true}
	]
	_display_result(false, false, false, 8.2, fake_units)


func setup_ui(result: BattleResult):
	if result == null:
		return
	var is_win: bool = result.is_victory()
	var is_timeout: bool = result.outcome == BattleResult.Outcome.TIMEOUT
	var is_draw: bool = result.outcome == BattleResult.Outcome.DRAW
	var duration: float = result.duration_seconds
	var unit_list: Array[Dictionary] = result.units

	_display_result(is_win, is_timeout, is_draw, duration, unit_list)


func _display_result(is_win: bool, is_timeout: bool, is_draw: bool, time: float, units: Array):
	if is_draw:
		result_title.text = "DRAW"
		result_title.add_theme_color_override("font_color", Color("#B8C7D9"))
	elif is_timeout:
		result_title.text = "TIMEOUT"
		result_title.add_theme_color_override("font_color", Color("#ffffff"))
	elif is_win:
		result_title.text = "VICTORY"
		result_title.add_theme_color_override("font_color", Color("#FFD700"))
	else:
		result_title.text = "DEFEAT"
		result_title.add_theme_color_override("font_color", Color("#FF365E"))

	time_label.text = "Battle Time: %.1fs" % time

	# 清空旧列表
	for child in survivor_list.get_children():
		child.queue_free()

	var any_survivor: bool = false
	for unit in units:
		if unit.get("side", "") == "ally" and bool(unit.get("alive", false)):
			any_survivor = true
			var label = Label.new()
			label.text = "✔ %s (HP: %d/%d)" % [str(unit.get("name", "")), int(unit.get("hp", 0)), int(unit.get("max_hp", 0))]
			label.add_theme_color_override("font_color", Color("#19E4E7"))
			label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			survivor_list.add_child(label)

	if not any_survivor:
		var empty_label = Label.new()
		empty_label.text = "No surviving allies"
		empty_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		survivor_list.add_child(empty_label)

	# 入场动画
	self.scale = Vector2(0.8, 0.8)
	self.modulate.a = 0.0
	var tween = create_tween().set_parallel(true)
	tween.tween_property(self, "scale", Vector2(1.0, 1.0), 0.4).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tween.tween_property(self, "modulate:a", 1.0, 0.3)


func _on_btn_return_pressed():
	# 【修改点】：返回肉鸽地图，而不是主菜单
	if RunManager.current_level_graph != null:
		get_tree().change_scene_to_file("res://scenes/app/PlaceholderRun.tscn")
	else:
		# 如果是单独测试打不开地图，就回主菜单
		get_tree().change_scene_to_file("res://scenes/app/MainMenu.tscn")
