extends Node
## 家园视图冒烟测试：实例化 home.tscn，直接触发按钮回调，验证 UI 刷新链路与业务接口联通。

var _passed: int = 0
var _failed: int = 0
var _notices: Array = []
var _module: HomeModule = null
var _view: HomeView = null

func after_each() -> void:
	await get_tree().process_frame
	if is_instance_valid(_view):
		_view.free()
	_view = null
	_module = null

	for child: Node in get_tree().root.get_children():
		if child.scene_file_path == "res://scenes/app/PlaceholderRun.tscn":
			child.free()
	RunManager.current_level_graph = null
	RunManager.current_run_state = null
	RunManager.current_node = null
	RunManager.home_module = null
	RunManager.current_team_members.clear()
	RunManager.pending_battle_result = null

func test_home_view_smoke() -> Variant:
	_passed = 0
	_failed = 0
	_notices.clear()
	var module: HomeModule = HomeModule.create_default("res://tests/home/__no_such_dir__", false)
	module.save_path = "user://home_view_test_%d.json" % randi()
	var scene: PackedScene = load("res://scenes/home/home.tscn") as PackedScene
	_ok(scene != null, "home.tscn loads")
	var view: HomeView = scene.instantiate() as HomeView
	view.module = module
	view.notice.connect(func(text: String, ok: bool) -> void: _notices.append({"text": text, "ok": ok}))
	add_child(view)
	_module = module
	_view = view
	await get_tree().process_frame
	_assertions()
	if _failed > 0:
		return "HomeView tests failed: %d" % _failed
	return null

func _assertions() -> void:
	var module: HomeModule = _module
	var view: HomeView = _view
	_ok(view._res_box.get_child_count() == 3, "3 resource labels rendered")
	_ok(view._production_box.get_child_count() == 3, "3 facility cards rendered")
	_ok(view._depart_btn.disabled, "depart disabled with empty team")

	view._on_produce_character(&"mouse_scout")
	_eq(module.state.characters.size(), 1, "scout produced via UI")
	_eq(view._roster_box.get_child_count(), 2, "roster header + 1 row")
	_eq(view._res_box.get_child_count(), 3, "resource labels rebuilt")

	view._on_produce_item(&"bandage")
	_eq(module.inventory.count_item(module.state, &"bandage"), 1, "bandage produced via UI")

	module.state.add_resource(&"gold", -80)
	view._on_produce_character(&"mouse_scout")
	_ok(_last_notice_is(false, "Insufficient resources"), "insufficient resources notice shown: %s" % str(_notices.back()))
	_eq(module.state.characters.size(), 1, "no character produced")

	module.state.add_resource(&"gold", 500)
	var cid: String = module.state.characters[0].instance_id
	view._on_toggle_lock(cid)
	_ok(not view._depart_btn.disabled, "depart enabled after locking a character")
	_ok(view._team_label.text.find("Mouse Scout") != -1, "team label lists scout")

	var gold_before: int = module.state.get_resource(&"gold")
	view._on_simulate_settlement()
	_eq(module.state.get_resource(&"gold"), gold_before + 30, "settlement gold +30 via UI")
	_eq(module.inventory.get_team(module.state).size(), 0, "team released after settlement")
	_ok(view._depart_btn.disabled, "depart disabled again after team release")

	view._on_toggle_lock(cid)
	var depart_notices: int = _notices.size()
	view._on_departure()
	_ok(_notices.size() == depart_notices + 1, "departure notice emitted")
	_ok(_notices.back()["ok"] == true, "departure ok: %s" % str(_notices.back()))
	_eq(module.state.run_counter, 1, "run_counter 1")

	view._on_save()
	view._on_reset()
	_eq(module.state.characters.size(), 0, "reset clears roster")
	_ok(view._depart_btn.disabled, "depart disabled after reset")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(module.save_path))

func _ok(cond: bool, msg: String) -> void:
	if cond:
		_passed += 1
	else:
		_failed += 1
		printerr("FAIL [home_view] %s" % msg)

func _eq(actual: Variant, expected: Variant, msg: String) -> void:
	_ok(actual == expected, "%s (expected=%s actual=%s)" % [msg, str(expected), str(actual)])

func _last_notice_is(ok: bool, contains: String) -> bool:
	if _notices.is_empty():
		return false
	var n: Dictionary = _notices.back()
	return bool(n.get("ok", true)) == ok and str(n.get("text", "")).find(contains) != -1
