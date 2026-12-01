extends Control
## 2D CODE editor & visualizer: renders AST into draggable code blocks, provides a
## cloneable Block Toolbox, Trash drop-to-delete zone, slot selector, and ProgramLibrary persistence.

## 积木树的挂载点（ScrollContainer 里的 VBoxContainer）。
@export var content_path: NodePath = ^"Layout/Column/Scroll/Content"
## 状态行。
@export var status_label_path: NodePath = ^"Layout/Column/Status"
## 每帧最多构建几块积木（越大越快，越小越能看到逐块生长）。
@export var blocks_per_frame: int = 64
## 进场景就自动构建当前选中的角色程序槽位。
@export var build_on_ready: bool = true

var _engine: BlockSyncEngine = null
var _block_ui: Control = null
var _status: Label = null
var active_slot_id: String = "default"
var _toolbox_box: VBoxContainer = null
var _trash_zone: PanelContainer = null
var _slot_buttons: Dictionary = {}

@export var home_scene_path: String = "res://scenes/home/home.tscn"

static func _program_library() -> GDScript:
	return load("res://scripts/program_library.gd") as GDScript

const TOOLBOX_TEMPLATES: Dictionary = {
	"stmt_if": {
		"label": "IF [condition]",
		"ast": {
			"type": "statement",
			"condition": {"type": "variable", "name": "Enemy.visible.exists"},
			"body": [],
		}
	},
	"stmt_while": {
		"label": "WHILE [condition]",
		"ast": {
			"type": "statement",
			"loop": true,
			"condition": {"type": "variable", "name": "Enemy.visible.exists"},
			"body": [],
		}
	},
	"cmd_attack": {
		"label": "Attack(Enemy.visible.closest)",
		"ast": {
			"type": "command",
			"opcode": "Attack",
			"args": [{"type": "variable", "name": "Enemy.visible.closest"}],
		}
	},
	"command_attack": {
		"label": "Attack(Enemy.visible.closest)",
		"ast": {
			"type": "command",
			"opcode": "Attack",
			"args": [{"type": "variable", "name": "Enemy.visible.closest"}],
		}
	},
	"cmd_chase": {
		"label": "Chase(Enemy.visible.closest)",
		"ast": {
			"type": "command",
			"opcode": "Chase",
			"args": [{"type": "variable", "name": "Enemy.visible.closest"}],
		}
	},
	"expr_in_range": {
		"label": "Enemy.visible.closest IN Attack-range",
		"ast": {
			"type": "expression",
			"operator": "in",
			"left": {"type": "variable", "name": "Enemy.visible.closest"},
			"right": {"type": "variable", "name": "Attack-range"},
			"value": null,
		}
	},
	"expr_attach": {
		"label": "Self attach Enemy.visible.closest",
		"ast": {
			"type": "expression",
			"operator": "attach",
			"left": {"type": "variable", "name": "Self"},
			"right": {"type": "variable", "name": "Enemy.visible.closest"},
			"value": null,
		}
	},
	"var_visible_exists": {
		"label": "Enemy.visible.exists",
		"ast": {"type": "variable", "name": "Enemy.visible.exists"}
	},
	"var_visible_closest": {
		"label": "Enemy.visible.closest",
		"ast": {"type": "variable", "name": "Enemy.visible.closest"}
	},
	"var_self": {
		"label": "Self",
		"ast": {"type": "variable", "name": "Self"}
	},
	"var_attack_range": {
		"label": "Attack-range",
		"ast": {"type": "variable", "name": "Attack-range"}
	},
}


class TrashDropPanel:
	extends PanelContainer
	var lab_ref: WeakRef = null

	func _can_drop_data(_at_position: Vector2, data: Variant) -> bool:
		return BlockDragDrop.is_block_payload(data)

	func _drop_data(_at_position: Vector2, data: Variant) -> void:
		if not BlockDragDrop.is_block_payload(data) or lab_ref == null:
			return
		var lab_node: Control = lab_ref.get_ref() as Control
		if lab_node == null:
			return
		var source: Control = BlockDragDrop.payload_source(data)
		lab_node.call("delete_block_ui", source)


func _exit_tree() -> void:
	clear()
	_slot_buttons.clear()
	_toolbox_box = null
	_trash_zone = null
	_status = null


func _ready() -> void:
	_status = get_node_or_null(status_label_path) as Label
	_wire_editor_chrome()
	if build_on_ready:
		await build_from_combat_ai()


func _wire_editor_chrome() -> void:
	if not build_on_ready and not visible:
		return
	var save_btn: Button = get_node_or_null(^"Layout/Column/Toolbar/SaveButton") as Button
	if save_btn != null and not save_btn.pressed.is_connected(_on_save_button_pressed):
		save_btn.pressed.connect(_on_save_button_pressed)

	var column: VBoxContainer = get_node_or_null(^"Layout/Column") as VBoxContainer
	var scroll: ScrollContainer = get_node_or_null(^"Layout/Column/Scroll") as ScrollContainer
	if column == null or scroll == null:
		return
	if column.get_node_or_null("EditorSplit") != null:
		return

	# Top slot & preset selector bar
	var slot_bar := HBoxContainer.new()
	slot_bar.name = "SlotBar"
	slot_bar.add_theme_constant_override("separation", 12)
	column.add_child(slot_bar)
	column.move_child(slot_bar, scroll.get_index())

	var slot_title := Label.new()
	slot_title.text = "Program Slot:"
	slot_bar.add_child(slot_title)

	var lib: GDScript = _program_library()
	var slot_ids: PackedStringArray = lib.call("list_slot_ids") as PackedStringArray
	for slot_id: String in slot_ids:
		var btn := Button.new()
		btn.text = str(lib.call("slot_label", slot_id))
		btn.pressed.connect(_on_slot_selected.bind(slot_id))
		slot_bar.add_child(btn)
		_slot_buttons[slot_id] = btn

	var spacer := Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	slot_bar.add_child(spacer)

	var preset_range_btn := Button.new()
	preset_range_btn.text = "Load Preset: Range"
	preset_range_btn.pressed.connect(_on_load_preset_pressed.bind("default"))
	slot_bar.add_child(preset_range_btn)

	var preset_contact_btn := Button.new()
	preset_contact_btn.text = "Load Preset: Contact Rush"
	preset_contact_btn.pressed.connect(_on_load_preset_pressed.bind("contact_rush"))
	slot_bar.add_child(preset_contact_btn)

	# Wrap the workspace scroll and a left Toolbox + Trash sidebar in an HSplitContainer
	var split := HBoxContainer.new()
	split.name = "EditorSplit"
	split.size_flags_vertical = Control.SIZE_EXPAND_FILL
	split.add_theme_constant_override("separation", 16)
	var scroll_idx: int = scroll.get_index()
	column.add_child(split)
	column.move_child(split, scroll_idx)

	var sidebar := VBoxContainer.new()
	sidebar.name = "ToolboxSidebar"
	sidebar.custom_minimum_size = Vector2(360, 0)
	sidebar.add_theme_constant_override("separation", 8)
	split.add_child(sidebar)

	var toolbox_header := Label.new()
	toolbox_header.text = "Block Toolbox (Drag or Click to Add)"
	sidebar.add_child(toolbox_header)

	var toolbox_scroll := ScrollContainer.new()
	toolbox_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	toolbox_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	sidebar.add_child(toolbox_scroll)

	_toolbox_box = VBoxContainer.new()
	_toolbox_box.name = "ToolboxItems"
	_toolbox_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_toolbox_box.add_theme_constant_override("separation", 8)
	toolbox_scroll.add_child(_toolbox_box)

	var trash := TrashDropPanel.new()
	trash.name = "TrashDropZone"
	trash.lab_ref = weakref(self)
	trash.custom_minimum_size = Vector2(0, 68)
	var trash_label := Label.new()
	trash_label.text = "🗑 Drop Block Here to Delete"
	trash_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	trash_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	trash.add_child(trash_label)
	sidebar.add_child(trash)
	_trash_zone = trash

	scroll.reparent(split)
	scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var content_node: Node = scroll.get_node_or_null("Content")
	if content_node != null:
		content_path = get_path_to(content_node)
	_populate_toolbox()
	_refresh_slot_buttons()


func _populate_toolbox() -> void:
	if _toolbox_box == null:
		return
	for child: Node in _toolbox_box.get_children():
		child.free()
	var ordered_keys: Array[String] = [
		"stmt_if",
		"stmt_while",
		"cmd_attack",
		"cmd_chase",
		"expr_in_range",
		"expr_attach",
		"var_visible_exists",
		"var_visible_closest",
		"var_self",
		"var_attack_range",
	]
	for key: String in ordered_keys:
		var spec: Dictionary = TOOLBOX_TEMPLATES[key]
		var btn := Button.new()
		btn.name = "Tool_" + key
		btn.text = "+ " + str(spec["label"])
		btn.alignment = HORIZONTAL_ALIGNMENT_LEFT
		btn.pressed.connect(_append_toolbox_template_to_root.bind(key))
		_toolbox_box.add_child(btn)


func get_toolbox_container() -> Node:
	return _toolbox_box


func spawn_toolbox_block(template_id: String) -> Control:
	if not TOOLBOX_TEMPLATES.has(template_id):
		return null
	if _engine == null or not is_instance_valid(_engine):
		_engine = BlockSyncEngine.new()
		_engine.blocks_per_frame = maxi(blocks_per_frame, 64)
		add_child(_engine)
	var ast_dict: Dictionary = (TOOLBOX_TEMPLATES[template_id]["ast"] as Dictionary).duplicate(true)
	var ast_node: AST_Node = ASTManager.from_dictionary(ast_dict)
	if ast_node == null:
		return null
	var saved_root: Control = _block_ui
	var built: Control = await _engine.build_ui_from_ast(ast_node)
	if saved_root != null and is_instance_valid(saved_root):
		_engine._last_root = saved_root
	return built


func _append_toolbox_template_to_root(template_id: String) -> void:
	if not is_instance_valid(_block_ui):
		return
	var block: Control = await spawn_toolbox_block(template_id)
	if block == null:
		return
	const BlockUIScript: GDScript = preload("res://BlockSystem/Logic/BlockUIType.gd")
	if BlockUIScript.matches(_block_ui, BlockUIScript.STATEMENT) and (BlockUIScript.matches(block, BlockUIScript.STATEMENT) or BlockUIScript.matches(block, BlockUIScript.COMMAND)):
		_block_ui.call("add_body_block", block)
		_refresh_validation_status()
	else:
		# Expressions/variables are spawned onto the top of the workspace so the user can drag them into any slot
		var content: Node = get_node_or_null(content_path)
		if content != null:
			content.add_child(block)
			_set_status("Spawned '%s' - drag it into a matching slot." % TOOLBOX_TEMPLATES[template_id]["label"])
		else:
			block.free()


func delete_block_ui(block: Control) -> bool:
	if block == null or not is_instance_valid(block):
		return false
	if block == _block_ui:
		_set_status("Cannot delete the root program container.")
		return false
	BlockDragDrop.commit_drag(block)
	var old_parent: Node = block.get_parent()
	if old_parent != null:
		old_parent.remove_child(block)
		BlockDragDrop.repair_after_removal(old_parent)
	block.free()
	_refresh_validation_status()
	return true


func _on_slot_selected(slot_id: String) -> void:
	select_slot(slot_id)
	await build(_program_library().call("get_program_ast", slot_id) as AST_Node)


func _on_load_preset_pressed(preset_id: String) -> void:
	await load_preset(preset_id)


func select_slot(slot_id: String) -> void:
	active_slot_id = str(_program_library().call("normalize_slot_id", slot_id))
	_refresh_slot_buttons()


func _refresh_slot_buttons() -> void:
	var lib: GDScript = _program_library()
	for slot_id: String in _slot_buttons:
		var btn: Button = _slot_buttons[slot_id] as Button
		if is_instance_valid(btn):
			btn.text = ("★ " if slot_id == active_slot_id else "") + str(lib.call("slot_label", slot_id))


func load_preset(preset_id: String) -> Control:
	var dict: Dictionary = _program_library().call("preset_dictionary", preset_id) as Dictionary
	var ast: AST_Node = ASTManager.from_dictionary(dict)
	return await build(ast)


func save_current_program() -> bool:
	var lib: GDScript = _program_library()
	var ast: AST_Node = get_program_ast()
	var res: Dictionary = lib.call("save_program", active_slot_id, ast) as Dictionary
	if bool(res.get("ok", false)):
		_set_status("Saved to %s! Required capabilities: %s" % [
			str(lib.call("slot_label", active_slot_id)),
			", ".join(res.get("capabilities", PackedStringArray()))
		])
		return true
	var problems: PackedStringArray = res.get("problems", PackedStringArray())
	_set_status("Save rejected (%d error(s)): %s" % [problems.size(), "; ".join(problems)])
	return false


func _on_save_button_pressed() -> void:
	save_current_program()


func go_to_home() -> void:
	get_tree().change_scene_to_file(home_scene_path)


## 把一棵 AST 渲染成积木，返回根控件（失败返回 null）。
func build(ast: AST_Node) -> Control:
	clear()
	if ast == null:
		_set_status("AST is empty - nothing to show.")
		return null
	_engine = BlockSyncEngine.new()
	_engine.blocks_per_frame = maxi(blocks_per_frame, 1)
	_engine.ast_rebuilt.connect(_on_ast_rebuilt)
	add_child(_engine)
	_block_ui = await _engine.build_ui_from_ast(ast)
	if _block_ui == null:
		_set_status("Build failed - see the Output panel for details.")
		return null
	var content: Node = get_node_or_null(content_path)
	if content == null:
		_set_status("Missing mount point: %s" % content_path)
		return null
	content.add_child(_block_ui)
	_refresh_validation_status()
	return _block_ui


func _on_ast_rebuilt(_rebuilt: AST_Node) -> void:
	_refresh_validation_status()


func _refresh_validation_status() -> void:
	if not is_instance_valid(_block_ui):
		return
	var counts: Dictionary = count_blocks(_block_ui)
	if not visible or _status == null:
		_set_status(
			"%d blocks  -  statement %d / command %d / expression %d"
			% [counts["total"], counts["statement"], counts["command"], counts["expression"]]
		)
		return
	var lib: GDScript = _program_library()
	var ast: AST_Node = get_program_ast()
	var report: Dictionary = lib.call("validate_ast", ast) as Dictionary
	var label_text: String = str(lib.call("slot_label", active_slot_id))
	if bool(report.get("ok", false)):
		_set_status(
			"[%s] Valid Program  |  %d blocks (statement %d / command %d / expression %d)"
			% [label_text, counts["total"], counts["statement"], counts["command"], counts["expression"]]
		)
	else:
		var problems: PackedStringArray = report.get("problems", PackedStringArray())
		_set_status(
			"[%s] Invalid (%d issue(s)): %s"
			% [label_text, problems.size(), "; ".join(problems)]
		)


## 渲染当前选中的角色程序槽位（本场景的默认内容）。
func build_from_combat_ai() -> Control:
	var ast: AST_Node = _program_library().call("get_program_ast", active_slot_id) as AST_Node
	if ast == null:
		ast = ASTManager.from_dictionary(CombatAIMock.get_character_program_ast())
	return await build(ast)


## 从当前积木 UI 重建 AST；未构建或已清空时静默返回 null。
func get_program_ast() -> AST_Node:
	if not is_instance_valid(_engine) or not is_instance_valid(_block_ui):
		return null
	return _engine.build_ast_from_ui(_block_ui)


## 清掉当前展示。
func clear() -> void:
	if is_instance_valid(_block_ui):
		var old_ui: Control = _block_ui
		_block_ui = null
		if old_ui.get_parent() != null:
			old_ui.get_parent().remove_child(old_ui)
		old_ui.free()
	if is_instance_valid(_engine):
		var old_engine: BlockSyncEngine = _engine
		_engine = null
		if old_engine.get_parent() != null:
			old_engine.get_parent().remove_child(old_engine)
		old_engine.free()


## 数一数渲染出来的积木（按种类）。占位插槽与装饰节点不算积木。
func count_blocks(root: Node) -> Dictionary:
	var counts: Dictionary = {"total": 0, "statement": 0, "command": 0, "expression": 0}
	_count_into(root, counts)
	return counts


func _count_into(node: Node, counts: Dictionary) -> void:
	if node == null:
		return
	const BlockUIScript: GDScript = preload("res://BlockSystem/Logic/BlockUIType.gd")
	var block: Control = BlockSyncEngine.as_block(node)
	if block != null:
		counts["total"] += 1
		if BlockUIScript.matches(block, BlockUIScript.STATEMENT):
			counts["statement"] += 1
		elif BlockUIScript.matches(block, BlockUIScript.COMMAND):
			counts["command"] += 1
		else:
			counts["expression"] += 1
	for child: Node in node.get_children():
		_count_into(child, counts)


func _set_status(message: String) -> void:
	if _status != null:
		_status.text = message
	print(message)


func _on_home_button_pressed() -> void:
	go_to_home()
