extends Control

var run_id: int
var members: Array
var home_instance: HomeModule

var run_state: RunState
var level_graph: LevelGraph

var title_label: Label
var status_label: Label
var return_button: Button

var mouse_viewport_container: SubViewportContainer
var is_animating: bool = false

var current_node: LevelNode = null

# 小鼠出生点（右下角）
const MOUSE_SPAWN: Vector2 = Vector2(1500, 900)

# 选项文字位置
const ROAD_TEXT_POS: Array[Vector2] = [
	Vector2(300, 570),   # 左边选项A
	Vector2(1150, 260)   # 右边选项B（再往右一大步）
]
# 判定区域 Rect2(x,y,w,h)
const AREA_LIST: Array[Rect2] = [
	Rect2(140, 500, 620, 240),  # 选项A区域
	Rect2(830, 150, 720, 300)   # 选项B区域（同步右移）
]

var selected_lock: bool = false
var _last_room_notice: String = ""

func _ready() -> void:
	_build_ui()
	if RunManager.current_level_graph != null:
		run_state = RunManager.current_run_state
		level_graph = RunManager.current_level_graph
		current_node = RunManager.current_node
		home_instance = RunManager.home_module
		run_id = RunManager.run_id
		
		if RunManager.pending_battle_result != null:
			var outcome_str: String = str(RunManager.pending_battle_result.outcome_name())
			print("[E Layer] Battle finished, outcome: ", outcome_str)
			_last_room_notice = "Battle Resolved (%s)! Choose your next path." % outcome_str
			RunManager.pending_battle_result = null
		
		_refresh_ui()
	else:
		_init_d_system()

func setup(r_id: int, mems: Array, home: HomeModule) -> void:
	run_id = r_id
	members = mems
	home_instance = home

func _build_ui() -> void:
	# 底层深色背景
	var bg := ColorRect.new()
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	bg.color = Color(0.0392, 0.0431, 0.0980)
	add_child(bg)

	# 地图底图
	var map_bg := TextureRect.new()
	map_bg.texture = load("res://image/冒险地图.png")
	map_bg.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	map_bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	map_bg.modulate.a = 0.72
	add_child(map_bg)

	# ========== 3D小鼠视口 ==========
	mouse_viewport_container = SubViewportContainer.new()
	mouse_viewport_container.size = Vector2(130, 130)
	mouse_viewport_container.position = MOUSE_SPAWN
	add_child(mouse_viewport_container)

	var sub_viewport := SubViewport.new()
	sub_viewport.size = Vector2(130,130)
	sub_viewport.own_world_3d = true
	sub_viewport.transparent_bg = true
	mouse_viewport_container.add_child(sub_viewport)

	var mouse_model = preload("res://小鼠3d模型.glb").instantiate()
	mouse_model.scale = Vector3(3, 3, 3)
	mouse_model.rotation.y = deg_to_rad(-90)
	sub_viewport.add_child(mouse_model)

	var cam := Camera3D.new()
	cam.position = Vector3(0, 1.6, 3.2)
	sub_viewport.add_child(cam)
	# Camera must be inside the scene tree before look_at() uses global transforms.
	cam.look_at(Vector3.ZERO, Vector3.UP)

	var light := DirectionalLight3D.new()
	light.position = Vector3(1, 4, 2)
	light.light_color = Color(1,1,1)
	light.light_energy = 1.2
	sub_viewport.add_child(light)
	# =================================

	title_label = Label.new()
	title_label.text = "Rust-Code Corridor - Chapter 1"
	title_label.add_theme_font_size_override("font_size", 32)
	title_label.position = Vector2(30, 25)
	add_child(title_label)

	status_label = Label.new()
	status_label.text = "Status: Ready to Depart"
	status_label.add_theme_font_size_override("font_size", 20)
	status_label.position = Vector2(30, 70)
	add_child(status_label)

	return_button = Button.new()
	return_button.text = "(Debug) Force Victory & Return Home"
	return_button.custom_minimum_size = Vector2(250, 50)
	return_button.position = Vector2(30, 900)
	return_button.pressed.connect(_on_return_pressed)
	add_child(return_button)

	set_mouse_filter(Control.MOUSE_FILTER_STOP)

func _init_d_system() -> void:
	run_state = RunState.new()
	level_graph = LevelGraph.chapter_1()
	current_node = level_graph.start()
	
	RunManager.home_module = home_instance
	RunManager.run_id = run_id
	RunManager.current_team_members = members.duplicate(true)
	RunManager.current_run_state = run_state
	RunManager.current_level_graph = level_graph
	RunManager.current_node = current_node
	
	_refresh_ui()

func _refresh_ui() -> void:
	# 重置锁定、动画锁、小鼠出生点
	selected_lock = false
	is_animating = false
	mouse_viewport_container.position = MOUSE_SPAWN

	for child in get_children():
		if child.has_meta("road_choice"):
			child.queue_free()

	if current_node == null:
		status_label.text = "Adventure Complete."
		return
		
	var loc_text: String = "Location: Corridor Entrance (Choose a Path)" if current_node.id == level_graph.start_id else "Location: [%s] %s" % [current_node.room_type.to_upper(), current_node.title]
	if not _last_room_notice.is_empty():
		loc_text += "  |  " + _last_room_notice
	status_label.text = loc_text
	
	var next_nodes = level_graph.next_rooms(current_node.id)
	
	if next_nodes.is_empty():
		status_label.text += " - Final Destination!"
		var end_btn = Button.new()
		end_btn.text = "Complete Run (Return Home)"
		end_btn.custom_minimum_size = Vector2(300, 60)
		end_btn.pressed.connect(_on_return_pressed)
		end_btn.set_meta("road_choice", true)
		# 【修改这里】通关按钮坐标和左边选项A保持一致
		end_btn.position = ROAD_TEXT_POS[0]
		add_child(end_btn)
		return

	var road_theme: Theme = preload("res://ui_theme/SciFiStyle.tres")
	for i in range(next_nodes.size()):
		if i >= ROAD_TEXT_POS.size():
			break
		var node = next_nodes[i]
		var pos = ROAD_TEXT_POS[i]

		var icon = "❓"
		match node.room_type:
			"combat": icon = "🔥"
			"elite": icon = "🔥"
			"event": icon = "📜"
			"shop": icon = "🛒"
			"rest": icon = "⛺"
			"boss": icon = "💀"
		var choice_btn := Button.new()
		choice_btn.text = "%s %s  [%s]" % [icon, node.title, node.room_type.to_upper()]
		choice_btn.position = pos
		choice_btn.custom_minimum_size = Vector2(460, 76)
		choice_btn.theme = road_theme
		choice_btn.add_theme_font_size_override("font_size", 28)
		choice_btn.add_theme_color_override("font_color", Color(1.0, 0.25, 0.4, 1.0))
		choice_btn.pressed.connect(_walk_to_branch.bind(i, node))
		choice_btn.set_meta("road_choice", true)
		add_child(choice_btn)

func _process(_delta: float) -> void:
	if selected_lock or is_animating:
		return
	var mouse_center = mouse_viewport_container.position + mouse_viewport_container.size / 2
	var next_nodes = level_graph.next_rooms(current_node.id)
	for i in range(next_nodes.size()):
		if i >= AREA_LIST.size():
			continue
		if AREA_LIST[i].has_point(mouse_center):
			selected_lock = true
			var target_node = next_nodes[i]
			_on_select_branch(target_node)
			break

func _walk_to_branch(branch_index: int, target_node: LevelNode) -> void:
	if is_animating or selected_lock:
		return
	selected_lock = true
	is_animating = true
	var center_pos: Vector2 = AREA_LIST[branch_index].get_center() if branch_index < AREA_LIST.size() else ROAD_TEXT_POS[branch_index]
	var target_pos: Vector2 = center_pos - mouse_viewport_container.size / 2.0
	var tween := create_tween()
	tween.tween_property(mouse_viewport_container, "position", target_pos, 0.55)
	tween.finished.connect(_on_select_branch.bind(target_node))


func _on_walk_tween_done() -> void:
	is_animating = false

func _on_select_branch(target_node: LevelNode):
	is_animating = true
	status_label.text = "Entering: " + target_node.title
	print("[E Layer] Mouse entered zone, selected node: ", target_node.title, ", type: ", target_node.room_type)
	current_node = target_node
	RunManager.current_node = current_node
	# 战斗节点：切换战斗场景；通关后由战斗场景结算并回到本层/家园
	if target_node.room_type == "combat" or target_node.room_type == "elite" or target_node.room_type == "boss":
		status_label.text = "Entering Battle..."
		get_tree().change_scene_to_file("res://scenes/stance_trial.tscn")
	else:
		match target_node.room_type:
			"event":
				if run_state != null:
					run_state.add_coins(10)
				_last_room_notice = "Event '%s' resolved: Scavenged +10 Gears! Choose your next path." % target_node.title
			"shop":
				if run_state != null:
					run_state.add_shield(10)
				_last_room_notice = "Visited '%s': Equipped +10 Shield! Choose your next path." % target_node.title
			"rest":
				_last_room_notice = "Rested at '%s': Squad regrouped and ready! Choose your next path." % target_node.title
			_:
				_last_room_notice = "Cleared '%s'. Choose your next path." % target_node.title
		# 非战斗：原地刷新下一轮选择，_refresh_ui 会复位动画锁和小鼠位置
		_refresh_ui()

func _unhandled_input(event: InputEvent):
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		if is_animating or selected_lock:
			return
		is_animating = true
		var target_pos = event.position - mouse_viewport_container.size / 2
		var tween = create_tween()
		tween.tween_property(mouse_viewport_container, "position", target_pos, 0.6)
		tween.finished.connect(_on_walk_tween_done)

func _on_return_pressed() -> void:
	var sid := SettlementBuilder.new_id(run_id)
	var settlement := SettlementBuilder.make(
		sid, "victory", 
		{"gold": 50, "herb": 5}, 
		[], [], [], "Placeholder"
	)
	if home_instance:
		home_instance.return_from_run(settlement)
	RunManager.current_level_graph = null
	RunManager.current_run_state = null
	RunManager.current_node = null
	RunManager.current_team_members.clear()
	RunManager.pending_battle_result = null
	get_tree().change_scene_to_file("res://scenes/home/home.tscn")
