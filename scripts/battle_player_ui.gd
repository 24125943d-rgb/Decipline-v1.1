extends CanvasLayer
## Player-only controls: no program editor is exposed here.
var controller: Node
var selector: Node
var mode: String = ""
var buttons: Dictionary = {}
var readout: Label
var feedback: Label
var renderer: Node3D
var has_candidate: bool = false
var point_locked: bool = false
var candidate_point: Vector3 = Vector3.ZERO
var editing_actor: Node3D
var panel: PanelContainer
var closeup: Node
var queue_list: ItemList
var selected_command: int = -1
var queue_signature: String = ""
var confirm_panel: PanelContainer
var confirm_title: Label
var confirm_reason: Label
var portraits: Control

func _input(event: InputEvent) -> void:
	if not event is InputEventKey or not event.pressed or event.echo:
		return
	var focus := get_viewport().gui_get_focus_owner()
	if focus is LineEdit or focus is TextEdit:
		return
	if event.physical_keycode == KEY_SPACE or event.keycode == KEY_SPACE:
		if controller.state == "running":
			controller.pause()
		elif controller.state == "paused":
			clear_candidate()
			controller.resume()
		get_viewport().set_input_as_handled()
	elif event.physical_keycode == KEY_F or event.keycode == KEY_F:
		closeup.toggle()
		get_viewport().set_input_as_handled()

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	controller = get_parent()
	selector = controller.get_parent()
	closeup = preload("res://scripts/battle_closeup.gd").new()
	controller.add_child.call_deferred(closeup)
	panel = PanelContainer.new()
	panel.position = Vector2(16, 100)
	add_child(panel)
	var box := VBoxContainer.new()
	panel.add_child(box)
	readout = Label.new()
	box.add_child(readout)
	var row := HBoxContainer.new()
	box.add_child(row)
	for titles: Array in [["Start", "Pause", "Resume", "End", "Reset"], ["A", "B", "C", "Turn", "Move", "Confirm", "Cancel", "Delete"]]:
		for title: String in titles:
			var b := Button.new()
			b.text = title
			b.name = title
			b.focus_mode = Control.FOCUS_NONE
			if title in ["Start", "Pause", "Resume"]:
				b.custom_minimum_size = Vector2(200, 64)
				b.add_theme_font_size_override("font_size", 24)
			row.add_child(b)
			buttons[title] = b
			b.pressed.connect(_action.bind(title))
		row = HBoxContainer.new()
		box.add_child(row)
	queue_list = ItemList.new()
	queue_list.custom_minimum_size = Vector2(600, 100)
	box.add_child(queue_list)
	queue_list.item_selected.connect(func(index: int) -> void: selected_command = int(queue_list.get_item_metadata(index)))
	feedback = Label.new()
	feedback.text = "Ready. Start runs the prepared AI programs."
	box.add_child(feedback)
	var legend: Label = Label.new()
	legend.text = "Prediction (geometry only) | hover → left click to lock → Confirm"
	box.add_child(legend)
	renderer = preload("res://scripts/battle_prediction_renderer.gd").new()
	renderer.ui = self
	selector.add_child.call_deferred(renderer)
	_build_portraits.call_deferred()
	_build_confirm_panel()
	controller.state_changed.connect(_on_state_changed)

func _on_state_changed(value: String) -> void:
	clear_candidate()
	if value == "ended" and controller.get("result") != null:
		var r: BattleResult = controller.get("result") as BattleResult
		if r != null:
			feedback.text = "Battle ended: %s (%.1fs)" % [r.outcome_name(), r.duration_seconds]
			return
	feedback.text = "State: " + value

func _build_portraits() -> void:
	portraits = preload("res://scripts/battle_portrait_cards.gd").new()
	portraits.ui = self
	add_child(portraits)
	for title: String in ["A", "B", "C", "Move", "Turn"]:
		buttons[title].hide()

func clear_candidate() -> void:
	if is_instance_valid(editing_actor) and controller.state == "paused":
		controller.cancel_preview(editing_actor)
	mode = ""
	has_candidate = false
	point_locked = false
	editing_actor = null
	if is_instance_valid(confirm_panel):
		confirm_panel.hide()

func _action(title: String) -> void:
	var actor: Node = selector.selected if is_instance_valid(selector.selected) else null
	if title in ["Turn", "Move", "Confirm", "Cancel", "Delete"] and controller.state != "paused":
		return
	match title:
		"Close-up / Overview": closeup.toggle()
		"Start": controller.start()
		"Pause": controller.pause()
		"Resume":
			clear_candidate()
			controller.resume()
		"End": controller.end()
		"Reset":
			controller.end()
			get_tree().reload_current_scene.call_deferred()
		"A", "B", "C":
			clear_candidate()
			selector.select_character(selector.get_node("Character" + title))
		"Turn", "Move":
			clear_candidate()
			if controller.begin_preview(actor):
				editing_actor = actor
				mode = title.to_lower()
				var camera: Node = selector.get_node_or_null("Camera3D")
				if camera != null and camera.has_method("_set_dragging"):
					camera._set_dragging(false)
				feedback.text = "Move pointer over ground; left click locks. Confirm queues."
		"Delete":
			feedback.text = "#%d cancelled. Started commands are not refunded." % selected_command if controller.delete_command(selected_command) else controller.last_error
		"Confirm":
			var reason: String = confirmation_reason()
			if not reason.is_empty():
				feedback.text = reason
				return
			var kind: String = mode
			if controller.confirm_preview(editing_actor):
				feedback.text = "#%d | %s | %s | queued" % [controller.last_confirmed_id, actor.name, kind]
				clear_candidate()
			else:
				feedback.text = controller.last_error
		"Cancel":
			controller.cancel_preview(actor)
			clear_candidate()
			feedback.text = "Cancelled. Preview did not change position."

func _unhandled_input(event: InputEvent) -> void:
	if mode.is_empty() or controller.state != "paused" or point_locked:
		return
	if event is InputEventMouseMotion:
		pick_ground(event.position)
	elif event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and event.pressed:
		if pick_ground(event.position):
			point_locked = true
			feedback.text = "Point locked. Confirm to queue or Cancel."
		get_viewport().set_input_as_handled()

func pick_ground(screen_position: Vector2) -> bool:
	if point_locked or controller.state != "paused" or mode.is_empty() or not controller._eligible(selector.selected):
		return false
	# Both event.position and project_ray_* use viewport coordinates, already
	# transformed by Godot stretch. Never apply window scaling a second time.
	if panel.get_global_rect().has_point(screen_position):
		return false
	var camera: Camera3D = get_viewport().get_camera_3d()
	if camera == null:
		return false
	var origin: Vector3 = camera.project_ray_origin(screen_position)
	var ray: PhysicsRayQueryParameters3D = PhysicsRayQueryParameters3D.create(origin, origin + camera.project_ray_normal(screen_position) * 500.0, 1)
	var hit: Dictionary = camera.get_world_3d().direct_space_state.intersect_ray(ray)
	if hit.is_empty() or hit.collider != selector.get_node("Floor") or hit.normal.y < 0.9:
		has_candidate = false
		controller.cancel_preview(selector.selected)
		feedback.text = "Choose visible arena floor."
		return false
	return set_candidate(hit.position)

func set_candidate(point: Vector3) -> bool:
	var actor: Node3D = selector.selected as Node3D
	if point_locked or mode.is_empty() or controller.state != "paused" or not controller._eligible(actor):
		return false
	candidate_point = controller.clamp_preview_point(actor, point) if mode == "move" else point
	# Revalidate the CLAMPED endpoint against Floor, not just the pointer hit.
	has_candidate = controller.preview_move(actor, candidate_point) if mode == "move" else controller.preview_turn_point(actor, candidate_point)
	if not has_candidate:
		controller.cancel_preview(actor)
	feedback.text = "Left click to lock; Confirm queues." if has_candidate else controller.last_error
	if is_instance_valid(renderer) and renderer.is_inside_tree():
		renderer.refresh()
	return has_candidate

func _process(_delta: float) -> void:
	if controller == null:
		return
	var actor: Node = selector.selected if is_instance_valid(selector.selected) else null
	if not mode.is_empty() and (not is_instance_valid(editing_actor) or editing_actor != actor or not controller._eligible(actor)):
		clear_candidate()
	if is_instance_valid(portraits):
		portraits.refresh_gate()
	var eligible: bool = controller.state == "paused" and controller._eligible(actor)
	for title: String in buttons:
		var b: Button = buttons[title]
		match title:
			"Start": b.visible = controller.state == "preparation"
			"Pause": b.visible = controller.state == "running"
			"Resume": b.visible = controller.state == "paused"
			"End": b.visible = controller.state in ["running", "paused", "preparing"]
			"Reset": pass
			"A", "B", "C": b.disabled = controller.state != "paused"
			_: b.disabled = not eligible
	buttons["Delete"].disabled = controller.state != "paused" or selected_command < 0
	var queue: String = ""
	var commands: Array = controller.queue_status()
	commands.append_array(controller.history_status())
	var deletable: bool = false
	for entry: Dictionary in commands:
		if entry.id == selected_command and entry.status in ["queued", "running"]:
			deletable = true
	buttons["Delete"].disabled = controller.state != "paused" or not deletable
	for command: Dictionary in commands:
		queue += "#%d %s %s [%s]  " % [command.id, command.actor_name, command.kind, command.status]
	if queue != queue_signature:
		queue_signature = queue
		queue_list.clear()
		for command: Dictionary in commands:
			var index: int = queue_list.add_item("#%d | %s | %s | %s" % [command.id, command.actor_name, command.kind, command.status])
			queue_list.set_item_metadata(index, command.id)
			if command.id == selected_command:
				queue_list.select(index)
	var owner: String = "AI"
	if is_instance_valid(actor):
		var host: Node = actor.get_node_or_null("CombatHost")
		if host != null and host.manual_control:
			owner = "Manual"
	readout.text = "BATTLE | %s | Selected: %s | Owner: %s\nBudget: %d / %d spent | Radius: %.1f m (defaults 3 uses / 3 m; configurable before battle)\nQueue: %s" % [controller.state, actor.name if is_instance_valid(actor) else "none", owner, controller.spent, controller.intervention_limit, controller.move_radius, queue if not queue.is_empty() else "none"]
	_refresh_confirm_panel()

func _build_confirm_panel() -> void:
	confirm_panel = PanelContainer.new()
	confirm_panel.name = "ConfirmOrderPanel"
	add_child(confirm_panel)
	confirm_panel.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	confirm_panel.offset_left = -210
	confirm_panel.offset_right = 210
	confirm_panel.offset_top = -330
	confirm_panel.offset_bottom = -190
	confirm_panel.mouse_filter = Control.MOUSE_FILTER_STOP
	confirm_panel.mouse_force_pass_scroll_events = false
	var box := VBoxContainer.new()
	confirm_panel.add_child(box)
	confirm_title = Label.new()
	confirm_title.add_theme_font_size_override("font_size", 22)
	box.add_child(confirm_title)
	confirm_reason = Label.new()
	box.add_child(confirm_reason)
	var row := HBoxContainer.new()
	box.add_child(row)
	for title: String in ["Confirm", "Cancel"]:
		var button: Button = buttons[title]
		button.reparent(row)
		button.custom_minimum_size = Vector2(200, 56)
		button.add_theme_font_size_override("font_size", 24)
		button.mouse_filter = Control.MOUSE_FILTER_STOP
	confirm_panel.hide()
	panel.mouse_filter = Control.MOUSE_FILTER_STOP
	panel.mouse_force_pass_scroll_events = false

func confirmation_reason() -> String:
	if controller.state != "paused":
		return "Editing requires Pause."
	if not is_instance_valid(editing_actor) or editing_actor != selector.selected or not controller._eligible(editing_actor):
		return "Selected actor is no longer eligible."
	if not point_locked or not has_candidate:
		return "Left click ground to lock a valid point first."
	if not controller._orders.has(editing_actor):
		return "No editable command."
	controller._refresh_preview(editing_actor)
	var order: Dictionary = controller._orders[editing_actor]
	if order.kind != mode or not order.get("valid", false):
		return "Preview is invalid after queue change."
	if mode == "move" and not controller.preview_move(editing_actor, order.destination):
		return controller.last_error
	if controller.spent + controller._queue.size() >= maxi(0, controller.intervention_limit):
		return "No unreserved interventions remaining."
	return ""

func _refresh_confirm_panel() -> void:
	if not is_instance_valid(confirm_panel):
		return
	confirm_panel.visible = controller.state == "paused" and point_locked and has_candidate and is_instance_valid(editing_actor) and editing_actor == selector.selected and controller._eligible(editing_actor)
	var reason: String = confirmation_reason()
	buttons["Confirm"].disabled = not confirm_panel.visible or not reason.is_empty()
	if confirm_panel.visible:
		confirm_title.text = "Confirm order | %s | %s" % [editing_actor.name, mode.capitalize()]
		confirm_reason.text = "Target: (%.2f, %.2f) | Queued? No
%s" % [candidate_point.x, candidate_point.z, "Ready to queue" if reason.is_empty() else reason]
