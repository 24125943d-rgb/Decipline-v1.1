extends Node
## TDD suite for the 4 CODE / BlockLab & character program workflow tasks:
## 1. ProgramLibrary save/load/validate & slot persistence + combat injection
## 2. BlockLab Toolbox (clone templates) & Trash drop-to-delete
## 3. HomeView Roster per-character program slot selector & persistence
## 4. Strict contract validation feedback on BlockLab status bar

var _spawned: Array[Node] = []
var _test_save_path: String = ""

static func _lib() -> GDScript:
	return load("res://scripts/program_library.gd") as GDScript

func before_each() -> void:
	_test_save_path = "user://test_program_library_%d.json" % randi()
	_lib().call("set_save_path", _test_save_path)
	_lib().call("reset_to_defaults")

func after_each() -> void:
	for node: Node in _spawned:
		if is_instance_valid(node):
			node.free()
	_spawned.clear()
	await get_tree().process_frame
	await get_tree().process_frame
	if not _test_save_path.is_empty():
		var abs_path: String = ProjectSettings.globalize_path(_test_save_path)
		if FileAccess.file_exists(_test_save_path):
			DirAccess.remove_absolute(abs_path)
	_lib().call("set_save_path", _lib().get("DEFAULT_SAVE_PATH"))
	_lib().call("clear_cache")


func test_program_library_presets_save_validate_and_reload() -> Variant:
	var lib: GDScript = _lib()
	var ids: PackedStringArray = lib.call("list_slot_ids") as PackedStringArray
	if ids.size() < 3:
		return "Expected at least 3 program slots, got %d" % ids.size()

	# Built-in slots must be valid character programs
	for slot_id: String in ids:
		var ast: AST_Node = lib.call("get_program_ast", slot_id) as AST_Node
		if ast == null:
			return "Slot '%s' returned null AST" % slot_id
		var report: Dictionary = lib.call("validate_ast", ast) as Dictionary
		if not bool(report.get("ok", false)):
			return "Default slot '%s' failed strict validation: %s" % [slot_id, str(report.get("problems", []))]

	# Saving an invalid AST must be rejected and not overwrite the slot
	var bad_ast: AST_Node = AST_Command.new("UnknownCommand")
	var bad_save: Dictionary = lib.call("save_program", "custom_1", bad_ast) as Dictionary
	if bool(bad_save.get("ok", true)):
		return "Expected invalid AST save to be rejected"

	# Saving a valid contact AST into custom_1 must persist to disk and reload
	var contact_ast: AST_Node = ASTManager.from_dictionary(CombatAIMock.get_character_attach_program_ast())
	var good_save: Dictionary = lib.call("save_program", "custom_1", contact_ast) as Dictionary
	if not bool(good_save.get("ok", false)):
		return "Expected valid contact AST save to succeed: " + str(good_save)

	lib.call("reload_from_disk")
	var loaded_json: String = str(lib.call("get_program_json", "custom_1"))
	if not loaded_json.contains("\"attach\""):
		return "Reloaded custom_1 JSON did not contain saved attach operator: " + loaded_json
	return null


func test_block_lab_toolbox_trash_save_and_validation_feedback() -> Variant:
	var lib: GDScript = _lib()
	var scene: PackedScene = load("res://scenes/block_lab.tscn") as PackedScene
	var lab: Control = scene.instantiate() as Control
	add_child(lab)
	_spawned.append(lab)
	for _i: int in 15:
		await get_tree().process_frame

	# 1. Default loaded AST in BlockLab must be a valid strict character program
	var current_ast: AST_Node = lab.call("get_program_ast") as AST_Node
	if current_ast == null:
		return "BlockLab did not build default program AST"
	var check: Dictionary = lib.call("validate_ast", current_ast) as Dictionary
	if not bool(check.get("ok", false)):
		return "BlockLab default AST is not strict-valid: " + str(check.get("problems", []))

	# 2. Toolbox must exist and spawn draggable block controls for each template
	var toolbox: Node = lab.call("get_toolbox_container") as Node
	if toolbox == null or toolbox.get_child_count() < 8:
		return "Expected BlockLab toolbox with at least 8 block templates"

	var spawned_cmd: Control = await lab.call("spawn_toolbox_block", "command_attack") as Control
	if spawned_cmd == null:
		return "spawn_toolbox_block('command_attack') returned null"
	_spawned.append(spawned_cmd)

	# 3. Trash drop zone must delete a block from a statement body and repair slots if needed
	var root_ui: Control = lab.get("_block_ui") as Control
	var before_counts: Dictionary = lab.call("count_blocks", root_ui)
	var body_container: VBoxContainer = root_ui.get("body_container") as VBoxContainer
	body_container.add_child(spawned_cmd)
	var with_extra_counts: Dictionary = lab.call("count_blocks", root_ui)
	if int(with_extra_counts["total"]) <= int(before_counts["total"]):
		return "Adding spawned command block did not increase block count"

	var deleted: bool = bool(lab.call("delete_block_ui", spawned_cmd))
	if not deleted:
		return "delete_block_ui failed"
	await get_tree().process_frame
	var after_delete_counts: Dictionary = lab.call("count_blocks", root_ui)
	if int(after_delete_counts["total"]) != int(before_counts["total"]):
		return "Block count after trash delete did not return to original (%d vs %d)" % [int(after_delete_counts["total"]), int(before_counts["total"])]

	# 4. Switching to contact preset and clicking Save persists to the active slot
	lab.call("select_slot", "custom_1")
	await lab.call("load_preset", "contact_rush")
	var save_ok: bool = bool(lab.call("save_current_program"))
	if not save_ok:
		return "save_current_program() failed in BlockLab"
	if not str(lib.call("get_program_json", "custom_1")).contains("\"attach\""):
		return "BlockLab save_current_program did not persist contact_rush to custom_1"
	return null


func test_home_roster_program_assignment_flows_into_battle_entry() -> Variant:
	var lib: GDScript = _lib()
	var contact_ast: AST_Node = ASTManager.from_dictionary(CombatAIMock.get_character_attach_program_ast())
	lib.call("save_program", "custom_1", contact_ast)

	var module: HomeModule = HomeModule.create_default("res://tests/home/__no_such_dir__", false)
	module.save_path = "user://test_home_prog_%d.json" % randi()
	module.state.add_resource(&"gold", 200)
	module.state.add_resource(&"herb", 50)
	module.production.produce_character(module.state, module.registry, &"mouse_scout")

	var home_scene: PackedScene = load("res://scenes/home/home.tscn") as PackedScene
	var view: HomeView = home_scene.instantiate() as HomeView
	view.module = module
	add_child(view)
	_spawned.append(view)
	await get_tree().process_frame

	var ch: OwnedCharacter = module.state.characters[0]
	# Cycle or set character program via HomeView
	view.call("_on_cycle_program", ch.instance_id)
	if ch.program_id.is_empty():
		return "Cycling character program in HomeView did not set program_id"
	ch.program_id = "custom_1"
	module.inventory.set_character_locked(module.state, ch.instance_id, true)
	var snap: HomeResult = module.depart()
	if not snap.ok:
		return "Home depart failed"

	var members: Array = snap.data.get("members", [])
	var resolved_json: String = str(lib.call("resolve_member_ast_json", members[0]))
	if not resolved_json.contains("\"attach\""):
		return "ProgramLibrary.resolve_member_ast_json did not resolve custom_1 attach AST JSON"
	DirAccess.remove_absolute(ProjectSettings.globalize_path(module.save_path))
	return null
