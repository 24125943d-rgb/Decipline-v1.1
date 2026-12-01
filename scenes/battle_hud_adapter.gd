extends CanvasLayer
## Themed HUD bridge for BattleManager. Controls only enqueue adjustments; combat rules remain in BattleManager.

var manager: BattleManager
var launcher: Node
var status_label: Label
var roster_label: Label
var queue_label: Label
var help_label: Label
var pause_button: Button
var turn_button: Button
var move_button: Button
var attack_button: Button
var undo_button: Button
var portrait_row: HBoxContainer
var enemy_portrait_row: HBoxContainer
var portrait_buttons: Array[Button] = []
var enemy_portrait_buttons: Array[Button] = []
var selected_ally: Character = null
var feedback: String = ""

const HUD_THEME: Theme = preload("res://ui_theme/SciFiStyle.tres")
const PORTRAIT_SCENE: PackedScene = preload("res://scenes/mouse_appearance.tscn")


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	manager = get_parent().get_node_or_null("BattleManager") as BattleManager
	launcher = get_parent().get_node_or_null("DebugBattleLauncher")
	if manager == null:
		push_error("BattleHUDAdapter: BattleManager missing")
		return
	if launcher != null and launcher.has_signal("launch_status"):
		launcher.launch_status.connect(_on_launch_status)

	_build_hud()
	manager.battle_started.connect(_on_battle_started)
	manager.battle_paused.connect(_refresh)
	manager.battle_resumed.connect(_refresh)
	manager.adjustments_changed.connect(_on_adjustments_changed)
	manager.adjustment_executed.connect(_on_adjustment_executed)
	manager.battle_ended.connect(_on_ended)
	_refresh()


func _on_battle_started() -> void:
	_rebuild_portraits()
	_refresh()


func _build_hud() -> void:
	# Left: selected unit + tactical controls. Right: roster portraits. Keep them independent.
	var left_panel := PanelContainer.new()
	left_panel.name = "BattleInfoPanel"
	left_panel.anchor_left = 0.0
	left_panel.anchor_top = 1.0
	left_panel.anchor_right = 0.0
	left_panel.anchor_bottom = 1.0
	left_panel.offset_left = 18.0
	left_panel.offset_top = -260.0
	left_panel.offset_right = 458.0
	left_panel.offset_bottom = -18.0
	left_panel.custom_minimum_size = Vector2(440.0, 242.0)
	left_panel.theme = HUD_THEME
	add_child(left_panel)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 5)
	left_panel.add_child(column)
	status_label = Label.new()
	status_label.text = "Initializing battle..."
	status_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	column.add_child(status_label)
	roster_label = Label.new()
	roster_label.text = "Selected Unit: None"
	column.add_child(roster_label)
	var actions_top := HBoxContainer.new()
	actions_top.add_theme_constant_override("separation", 5)
	column.add_child(actions_top)
	pause_button = _make_button("Pause (P)", _on_toggle_pause)
	pause_button.custom_minimum_size = Vector2(128, 38)
	actions_top.add_child(pause_button)
	turn_button = _make_button("Turn 90 deg (T)", _queue_turn)
	actions_top.add_child(turn_button)
	var actions_bottom := HBoxContainer.new()
	actions_bottom.add_theme_constant_override("separation", 5)
	column.add_child(actions_bottom)
	move_button = _make_button("Move 2m (M)", _queue_move)
	actions_bottom.add_child(move_button)
	attack_button = _make_button("Attack Nearest (G)", _queue_attack)
	actions_bottom.add_child(attack_button)
	undo_button = _make_button("Undo (U)", _queue_undo)
	actions_bottom.add_child(undo_button)
	queue_label = Label.new()
	queue_label.text = "Adjustment Queue: 0 / 3"
	column.add_child(queue_label)
	help_label = Label.new()
	help_label.text = "Pause, select a mouse unit, and queue adjustments; Resume executes them. Shortcuts: P/T/M/G/U."
	help_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	help_label.add_theme_font_size_override("font_size", 12)
	column.add_child(help_label)

	var roster_panel := PanelContainer.new()
	roster_panel.name = "BattleRosterPanel"
	roster_panel.anchor_left = 1.0
	roster_panel.anchor_top = 1.0
	roster_panel.anchor_right = 1.0
	roster_panel.anchor_bottom = 1.0
	roster_panel.offset_left = -390.0
	roster_panel.offset_top = -258.0
	roster_panel.offset_right = -108.0
	roster_panel.offset_bottom = -18.0
	roster_panel.custom_minimum_size = Vector2(282.0, 228.0)
	roster_panel.theme = HUD_THEME
	add_child(roster_panel)
	var roster_column := VBoxContainer.new()
	roster_column.add_theme_constant_override("separation", 4)
	roster_panel.add_child(roster_column)
	var roster_title := Label.new()
	roster_title.text = "Enemy Units"
	roster_column.add_child(roster_title)
	enemy_portrait_row = HBoxContainer.new()
	enemy_portrait_row.add_theme_constant_override("separation", 5)
	roster_column.add_child(enemy_portrait_row)
	var ally_title := Label.new()
	ally_title.text = "Allied Units - Click to Select"
	roster_column.add_child(ally_title)
	portrait_row = HBoxContainer.new()
	portrait_row.add_theme_constant_override("separation", 5)
	roster_column.add_child(portrait_row)


func _make_button(text_value: String, callback: Callable) -> Button:
	var button := Button.new()
	button.text = text_value
	button.focus_mode = Control.FOCUS_NONE
	button.theme = HUD_THEME
	button.pressed.connect(callback)
	return button


func _rebuild_portraits() -> void:
	if portrait_row == null or enemy_portrait_row == null:
		return
	for child: Node in portrait_row.get_children():
		child.queue_free()
	for child: Node in enemy_portrait_row.get_children():
		child.queue_free()
	portrait_buttons.clear()
	enemy_portrait_buttons.clear()
	selected_ally = null
	for enemy_index in manager.enemies.size():
		var enemy_fighter: Character = manager.enemies[enemy_index]
		if not is_instance_valid(enemy_fighter):
			continue
		var enemy_card := _make_portrait_card(enemy_fighter, false)
		enemy_portrait_row.add_child(enemy_card)
		enemy_portrait_buttons.append(enemy_card)
	for index in manager.allies.size():
		var fighter: Character = manager.allies[index]
		if not is_instance_valid(fighter):
			continue
		var button := _make_portrait_card(fighter, true)
		portrait_row.add_child(button)
		portrait_buttons.append(button)
	if manager.allies.size() > 0:
		_select_fighter(manager.allies[0])


func _make_portrait_card(fighter: Character, selectable: bool) -> Button:
	var button := Button.new()
	button.name = "Portrait_%s" % fighter.name
	button.custom_minimum_size = Vector2(84, 98)
	button.focus_mode = Control.FOCUS_NONE
	button.theme = HUD_THEME
	button.text = ""
	button.set_meta("fighter", fighter)
	if selectable:
		button.pressed.connect(_select_fighter.bind(fighter))
	_add_mouse_thumbnail(button)
	var caption := Label.new()
	caption.position = Vector2(1.0, 62.0)
	caption.size = Vector2(82.0, 34.0)
	caption.text = fighter.name.replace("Character", "Unit ")
	caption.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	caption.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	caption.mouse_filter = Control.MOUSE_FILTER_IGNORE
	caption.set_meta("base_caption", fighter.name.replace("Character", "Unit "))
	button.set_meta("caption", caption)
	button.add_child(caption)
	return button


func _add_mouse_thumbnail(card: Button) -> void:
	var viewport := SubViewport.new()
	viewport.name = "PortraitViewport"
	viewport.size = Vector2i(96, 58)
	viewport.transparent_bg = true
	viewport.own_world_3d = true
	viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	card.add_child(viewport)
	var mouse := PORTRAIT_SCENE.instantiate() as Node3D
	if mouse != null:
		mouse.process_mode = Node.PROCESS_MODE_DISABLED
		viewport.add_child(mouse)
	var camera := Camera3D.new()
	viewport.add_child(camera)
	camera.look_at_from_position(Vector3(0.0, 0.55, 2.1), Vector3(0.0, 0.1, 0.0), Vector3.UP)
	camera.make_current()
	var light := DirectionalLight3D.new()
	light.rotation_degrees = Vector3(-35.0, -25.0, 0.0)
	viewport.add_child(light)
	var image := TextureRect.new()
	image.position = Vector2(2.0, 2.0)
	image.size = Vector2(96.0, 58.0)
	image.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	image.texture = viewport.get_texture()
	image.mouse_filter = Control.MOUSE_FILTER_IGNORE
	card.add_child(image)


func _select_fighter(fighter: Character) -> void:
	if not is_instance_valid(fighter) or not manager.allies.has(fighter):
		return
	selected_ally = fighter
	feedback = "Selected %s" % fighter.name
	_refresh()


func _on_toggle_pause() -> void:
	if manager.is_running():
		manager.pause()
	elif manager.is_paused():
		manager.resume()
	_refresh()


func _queue_turn() -> void:
	if not _selected_is_valid():
		_set_feedback("Select a living allied unit first")
		return
	var response: Dictionary = manager.queue_turn(selected_ally, 90.0)
	_show_queue_response("Turn", response)


func _queue_move() -> void:
	if not _selected_is_valid():
		_set_feedback("Select a living allied unit first")
		return
	var forward: Vector3 = -selected_ally.global_transform.basis.z
	var response: Dictionary = manager.queue_move(selected_ally, forward, 2.0)
	_show_queue_response("Move", response)


func _queue_attack() -> void:
	if not _selected_is_valid():
		_set_feedback("Select a living allied unit first")
		return
	var target: Character = _nearest_enemy()
	if target == null:
		_set_feedback("No living enemy to attack")
		return
	var response: Dictionary = manager.queue_attack(selected_ally, target)
	_show_queue_response("Attack %s" % target.name, response)


func _queue_undo() -> void:
	if manager.undo_last():
		_set_feedback("Undid last adjustment")
	else:
		_set_feedback("No adjustment to undo")


func _nearest_enemy() -> Character:
	var best: Character = null
	var best_distance := INF
	for enemy: Character in manager.enemies:
		if not is_instance_valid(enemy) or not enemy.is_alive():
			continue
		var distance := selected_ally.global_position.distance_squared_to(enemy.global_position)
		if distance < best_distance:
			best_distance = distance
			best = enemy
	return best


func _selected_is_valid() -> bool:
	return is_instance_valid(selected_ally) and selected_ally.is_alive() and manager.allies.has(selected_ally)


func _show_queue_response(action: String, response: Dictionary) -> void:
	if response.get("ok", false):
		_set_feedback("Queued: %s (%d remaining)" % [action, int(response.get("remaining", 0))])
	else:
		var reason: String = str(response.get("reason", "unknown"))
		_set_feedback("Rejected: %s" % _reason_text(reason))


func _reason_text(reason: String) -> String:
	match reason:
		"not_paused":
			return "Pause battle first"
		"invalid_unit":
			return "Invalid unit"
		"unit_downed":
			return "Unit is downed"
		"budget_exhausted":
			return "Adjustment budget exhausted"
		"no_movement":
			return "Unit lacks Movement component"
		"no_attack":
			return "Unit lacks Attack component"
		"bad_direction":
			return "Invalid move direction"
		"bad_distance":
			return "Move distance out of bounds"
		"invalid_target":
			return "Invalid attack target"
	return reason


func _set_feedback(message: String) -> void:
	feedback = message
	_refresh()


func _on_launch_status(message: String) -> void:
	feedback = message
	_refresh()


func _on_adjustments_changed(used: int, budget: int) -> void:
	queue_label.text = "Adjustment Queue: %d / %d" % [used, budget]
	_refresh()


func _on_adjustment_executed(index: int, kind: String, success: bool) -> void:
	feedback = "Action #%d (%s): %s" % [index + 1, kind, "OK" if success else "Failed/Blocked"]
	_refresh()


func _on_ended(result: BattleResult) -> void:
	feedback = "Battle Ended: %s" % result.outcome_name()
	_refresh()


func _refresh() -> void:
	if manager == null:
		return
	if status_label != null:
		var state_text := _state_text()
		status_label.text = (feedback + "\n" if not feedback.is_empty() else "") + "Battle State: %s | %.1f s" % [state_text, manager.elapsed]
	if roster_label != null:
		var selected_name: String = str(selected_ally.name) if is_instance_valid(selected_ally) else "None"
		var selected_hp := ""
		if is_instance_valid(selected_ally):
			selected_hp = "  HP %d/%d" % [selected_ally.hp, selected_ally.max_hp]
		roster_label.text = "Allies %d / Enemies %d  |  Selected: %s%s" % [manager.allies.size(), manager.enemies.size(), selected_name, selected_hp]
	if pause_button != null:
		pause_button.text = "Resume (P)" if manager.is_paused() else "Pause (P)"
		pause_button.disabled = not (manager.is_running() or manager.is_paused())
	var paused := manager.is_paused()
	var valid_selected := _selected_is_valid()
	var can_queue := paused and valid_selected and manager.adjustments_remaining() > 0
	if turn_button != null:
		turn_button.disabled = not can_queue
	if move_button != null:
		move_button.disabled = not can_queue
	if attack_button != null:
		attack_button.disabled = not can_queue or _nearest_enemy() == null
	if undo_button != null:
		undo_button.disabled = not paused or manager.adjustments_used() <= 0
	if queue_label != null:
		queue_label.text = "Adjustment Queue: %d / %d  Queued: %s" % [manager.adjustments_used(), manager.adjustment_budget, str(manager.get_snapshot().get("queued", []))]
	for enemy_card: Button in enemy_portrait_buttons:
		var enemy_fighter := enemy_card.get_meta("fighter") as Character
		var enemy_caption := enemy_card.get_meta("caption") as Label
		if not is_instance_valid(enemy_fighter):
			enemy_card.disabled = true
			continue
		if enemy_caption != null:
			enemy_caption.text = "%s\n%s" % [enemy_fighter.name.replace("Character", "Unit "), "DOWN" if not enemy_fighter.is_alive() else "HP %d/%d" % [enemy_fighter.hp, enemy_fighter.max_hp]]
		enemy_card.modulate = Color(0.5, 0.5, 0.5, 0.65) if not enemy_fighter.is_alive() else Color.WHITE
	for card: Button in portrait_buttons:
		var fighter := card.get_meta("fighter") as Character
		var caption := card.get_meta("caption") as Label
		if not is_instance_valid(fighter):
			card.disabled = true
			continue
		var prefix := "▶ " if fighter == selected_ally else ""
		var hp_text := "DOWN" if not fighter.is_alive() else "HP %d/%d" % [fighter.hp, fighter.max_hp]
		if caption != null:
			caption.text = "%s%s\n%s" % [prefix, fighter.name.replace("Character", "Unit "), hp_text]
		card.modulate = Color(0.72, 1.0, 1.0, 1.0) if fighter == selected_ally else Color.WHITE
		card.disabled = not fighter.is_alive()


func _state_text() -> String:
	if manager == null:
		return "Unknown"
	match manager.state:
		BattleManager.State.IDLE:
			return "Idle"
		BattleManager.State.RUNNING:
			return "Running"
		BattleManager.State.PAUSED:
			return "Paused"
		BattleManager.State.RESUMING:
			return "Resuming"
		BattleManager.State.ENDED:
			return "Ended"
	return "Unknown"


func _process(_delta: float) -> void:
	if manager != null:
		_refresh()
