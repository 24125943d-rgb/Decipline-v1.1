extends RefCounted
## Persistent repository of strict character block programs (Member B contract).
## Connects the CODE editor (BlockLab), Home Base character roster (OwnedCharacter.program_id),
## and combat deployment (DebugBattleLauncher -> BattleEntry).

const DEFAULT_SAVE_PATH: String = "user://character_programs.json"
const SLOT_DEFAULT: String = "default"
const SLOT_CONTACT: String = "contact_rush"
const SLOT_CUSTOM_1: String = "custom_1"

const SLOT_LABELS: Dictionary = {
	SLOT_DEFAULT: "Slot 1: Range Tactics",
	SLOT_CONTACT: "Slot 2: Contact Rush",
	SLOT_CUSTOM_1: "Slot 3: Custom Program",
}

static func get_save_path() -> String:
	var tree: SceneTree = Engine.get_main_loop() as SceneTree
	if tree != null and tree.root != null and tree.root.has_meta(&"program_library_save_path"):
		return str(tree.root.get_meta(&"program_library_save_path"))
	return DEFAULT_SAVE_PATH


static func clear_cache() -> void:
	pass


static func set_save_path(path: String) -> void:
	var tree: SceneTree = Engine.get_main_loop() as SceneTree
	if tree != null and tree.root != null:
		if path.is_empty() or path == DEFAULT_SAVE_PATH:
			if tree.root.has_meta(&"program_library_save_path"):
				tree.root.remove_meta(&"program_library_save_path")
		else:
			tree.root.set_meta(&"program_library_save_path", path)


static func list_slot_ids() -> PackedStringArray:
	return PackedStringArray([SLOT_DEFAULT, SLOT_CONTACT, SLOT_CUSTOM_1])


static func slot_label(slot_id: String) -> String:
	var normalized: String = normalize_slot_id(slot_id)
	return str(SLOT_LABELS.get(normalized, normalized))


static func normalize_slot_id(slot_id: String) -> String:
	var trimmed: String = slot_id.strip_edges()
	if trimmed in [SLOT_DEFAULT, SLOT_CONTACT, SLOT_CUSTOM_1]:
		return trimmed
	return SLOT_DEFAULT


static func next_slot_id(current_id: String) -> String:
	var ids: PackedStringArray = list_slot_ids()
	var normalized: String = normalize_slot_id(current_id)
	var idx: int = ids.find(normalized)
	return ids[(idx + 1) % ids.size()]


static func _mock_script() -> GDScript:
	return load("res://scripts/combat_ai_mock.gd") as GDScript


static func preset_dictionary(preset_id: String) -> Dictionary:
	var mock: GDScript = _mock_script()
	if preset_id == SLOT_CONTACT:
		return mock.call("get_character_attach_program_ast") as Dictionary
	return mock.call("get_character_program_ast") as Dictionary


static func validate_ast(ast: RefCounted) -> Dictionary:
	if ast == null:
		return {"ok": false, "problems": PackedStringArray(["root: Program AST is empty."]), "capabilities": PackedStringArray()}
	var contract_script: GDScript = load("res://scripts/character_program_contract.gd") as GDScript
	var contract: RefCounted = contract_script.new() as RefCounted
	var source: String = str(contract.call("generate_strict", ast))
	var problems: PackedStringArray = contract.get("problems").duplicate()
	var capabilities: PackedStringArray = contract.get("required_capabilities").duplicate()
	var ok: bool = not source.is_empty() and problems.is_empty()
	return {
		"ok": ok,
		"problems": problems,
		"capabilities": capabilities,
	}


static func _ast_manager() -> GDScript:
	return load("res://BlockSystem/Core/ASTManager.gd") as GDScript


static func _default_slots() -> Dictionary:
	var mgr: GDScript = _ast_manager()
	var mock: GDScript = _mock_script()
	return {
		SLOT_DEFAULT: str(mgr.call("serialize_ast_to_json", mgr.call("from_dictionary", mock.call("get_character_program_ast")))),
		SLOT_CONTACT: str(mgr.call("serialize_ast_to_json", mgr.call("from_dictionary", mock.call("get_character_attach_program_ast")))),
		SLOT_CUSTOM_1: str(mgr.call("serialize_ast_to_json", mgr.call("from_dictionary", mock.call("get_character_program_ast")))),
	}


static func reset_to_defaults() -> void:
	_write_to_disk(_default_slots())


static func reload_from_disk() -> void:
	pass


static func reload() -> void:
	pass


static func _read_slots() -> Dictionary:
	var mgr: GDScript = _ast_manager()
	var slots: Dictionary = _default_slots()
	var path: String = get_save_path()
	if not FileAccess.file_exists(path):
		return slots
	var file: FileAccess = FileAccess.open(path, FileAccess.READ)
	if file == null:
		return slots
	var text: String = file.get_as_text()
	file.close()
	var parsed: Variant = JSON.parse_string(text)
	if not (parsed is Dictionary):
		return slots
	var saved_slots: Variant = (parsed as Dictionary).get("slots", {})
	if not (saved_slots is Dictionary):
		return slots
	for key: String in list_slot_ids():
		var entry: Variant = (saved_slots as Dictionary).get(key, null)
		var candidate_ast: RefCounted = null
		var candidate_json: String = ""
		if entry is Dictionary:
			candidate_ast = mgr.call("from_dictionary", entry as Dictionary) as RefCounted
			if candidate_ast != null:
				candidate_json = str(mgr.call("serialize_ast_to_json", candidate_ast))
		elif entry is String:
			candidate_json = (entry as String).strip_edges()
			if not candidate_json.is_empty():
				candidate_ast = mgr.call("parse_json_to_ast", candidate_json) as RefCounted
		if candidate_ast != null and bool(validate_ast(candidate_ast).get("ok", false)):
			slots[key] = candidate_json
	return slots


static func get_program_json(slot_id: String = SLOT_DEFAULT) -> String:
	var slots: Dictionary = _read_slots()
	var normalized: String = normalize_slot_id(slot_id)
	return str(slots.get(normalized, slots[SLOT_DEFAULT]))


static func get_program_ast(slot_id: String = SLOT_DEFAULT) -> RefCounted:
	var json_text: String = get_program_json(slot_id)
	return _ast_manager().call("parse_json_to_ast", json_text) as RefCounted


static func save_program(slot_id: String, ast: RefCounted) -> Dictionary:
	var report: Dictionary = validate_ast(ast)
	if not bool(report.get("ok", false)):
		return report
	var normalized: String = normalize_slot_id(slot_id)
	var json_text: String = str(_ast_manager().call("serialize_ast_to_json", ast))
	if json_text.is_empty():
		return {"ok": false, "problems": PackedStringArray(["root: Failed to serialize AST to JSON."]), "capabilities": PackedStringArray()}
	var slots: Dictionary = _read_slots()
	slots[normalized] = json_text
	if not _write_to_disk(slots):
		return {"ok": false, "problems": PackedStringArray(["root: Failed to write program library to disk."]), "capabilities": report.get("capabilities", PackedStringArray())}
	return {"ok": true, "problems": PackedStringArray(), "capabilities": report.get("capabilities", PackedStringArray()), "slot_id": normalized}


static func resolve_member_ast_json(member: Dictionary) -> String:
	var explicit_json: String = str(member.get("ast_json", "")).strip_edges()
	if not explicit_json.is_empty():
		return explicit_json
	var slot_id: String = str(member.get("program_id", "")).strip_edges()
	return get_program_json(slot_id)


static func _write_to_disk(slots: Dictionary) -> bool:
	var payload: Dictionary = {"version": 1, "slots": slots.duplicate()}
	var file: FileAccess = FileAccess.open(get_save_path(), FileAccess.WRITE)
	if file == null:
		return false
	file.store_string(JSON.stringify(payload, "\t", true))
	file.flush()
	file.close()
	return true
