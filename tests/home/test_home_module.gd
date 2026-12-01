extends Node
## 家园模块（成员 C）headless 测试。
## 运行：在项目根目录执行
##   godot --headless -s tests/home/test_home_module.gd
## 退出码 0 = 全部通过。无需场景，不依赖项目现有测试框架，便于单独回归。

var _passed := 0
var _failed := 0
var _current := ""


func test_home_module_all() -> Variant:
	_passed = 0
	_failed = 0
	seed(20261129)
	_run_all()
	if _failed > 0:
		return "HomeModule tests failed: %d" % _failed
	return null


# ------------------------------------------------------------------ helpers

func _test(name: String, body: Callable) -> void:
	_current = name
	body.call()


func _ok(cond: bool, msg: String) -> void:
	if cond:
		_passed += 1
	else:
		_failed += 1
		printerr("FAIL [%s] %s" % [_current, msg])


func _eq(actual, expected, msg: String) -> void:
	_ok(actual == expected, "%s (expected=%s actual=%s)" % [msg, str(expected), str(actual)])


## 全新模块：使用内置定义，不读写磁盘
func _fresh() -> HomeModule:
	return HomeModule.create_default("res://tests/home/__no_such_dir__", false)


func _give(state: HomeState, res: Dictionary) -> void:
	for k in res:
		state.add_resource(StringName(str(k)), int(res[k]))


# ------------------------------------------------------------------ tests

func _run_all() -> void:
	_test("registry_builtin", func():
		var reg: HomeDefinitionRegistry = HomeDefinitionRegistry.create_builtin()
		_eq(reg.resources.size(), 3, "3 resources")
		_eq(reg.characters.size(), 2, "2 characters")
		_eq(reg.items.size(), 3, "3 items")
		_eq(reg.facilities.size(), 3, "3 facilities")
		_ok(reg.validate().is_empty(), "builtin definitions valid: %s" % str(reg.validate()))
	)

	_test("registry_directory_when_present", func():
		var abs := ProjectSettings.globalize_path("res://data/home")
		if not DirAccess.dir_exists_absolute(abs):
			print("  (skip) res://data/home not present")
			return
		var reg: HomeDefinitionRegistry = HomeDefinitionRegistry.load_from_directory("res://data/home")
		_ok(reg != null, "registry loaded")
		_ok(reg.load_errors.is_empty(), "no load errors: %s" % str(reg.load_errors))
		_eq(reg.characters.size(), 2, "2 characters from .tres")
		_eq(reg.items.size(), 3, "3 items from .tres")
		_eq(reg.facilities.size(), 3, "3 facilities from .tres")
		_eq(reg.resources.size(), 3, "3 resources from .tres")
		_ok(reg.validate().is_empty(), ".tres definitions valid: %s" % str(reg.validate()))
		var b: HomeDefinitionRegistry = HomeDefinitionRegistry.create_builtin()
		_eq(reg.get_character(&"mouse_scout").production_cost, b.get_character(&"mouse_scout").production_cost, "scout cost matches builtin")
		_eq(reg.get_facility(&"character_nest").capacity_per_level, b.get_facility(&"character_nest").capacity_per_level, "nest capacity matches builtin")
	)

	_test("fresh_state_defaults", func():
		var m: HomeModule = _fresh()
		_eq(m.state.get_resource(&"gold"), 100, "starting gold")
		_eq(m.state.get_facility_level(&"character_nest"), 1, "nest starts at level 1")
		_eq(m.production.get_roster_capacity(m.state, m.registry), 3, "roster capacity at level 1")
		_eq(m.production.get_item_capacity(m.state, m.registry), 6, "item capacity at level 1")
	)

	_test("produce_character_success", func():
		var m: HomeModule = _fresh()
		var r := m.production.produce_character(m.state, m.registry, &"mouse_scout")
		_ok(r.ok, "produce scout ok: %s" % r.message)
		_eq(m.state.get_resource(&"gold"), 80, "gold paid 20")
		_eq(m.state.get_resource(&"herb"), 25, "herb paid 5")
		_eq(m.state.characters.size(), 1, "one character")
		var c: OwnedCharacter = r.data.get("character")
		_ok(c != null and c.definition_id == &"mouse_scout", "returned character is scout")
		_ok(c.is_available(), "new character available")
		_eq(int(m.state.stats.get("characters_produced", 0)), 1, "stat bumped")
		_ok(not c.instance_id.is_empty(), "instance id generated")
	)

	_test("produce_character_insufficient_no_side_effect", func():
		var m: HomeModule = _fresh()
		m.state.add_resource(&"gold", -100)  # gold 0
		var r := m.production.produce_character(m.state, m.registry, &"mouse_scout")
		_ok(not r.ok and r.code == HomeCodes.INSUFFICIENT_RESOURCES, "fails with INSUFFICIENT_RESOURCES")
		_eq(int(r.data.get("missing", {}).get("gold", -1)), 20, "missing gold reported")
		_eq(m.state.get_resource(&"herb"), 30, "herb untouched")
		_eq(m.state.characters.size(), 0, "no character created")
		_eq(int(m.state.stats.get("characters_produced", 0)), 0, "stat untouched")
	)

	_test("facility_level_gate", func():
		var m: HomeModule = _fresh()
		var r := m.production.produce_character(m.state, m.registry, &"mouse_guard")
		_ok(not r.ok and r.code == HomeCodes.FACILITY_LEVEL_TOO_LOW, "guard requires nest level 2")
		_eq(int(r.data.get("required_level", 0)), 2, "required level in data")
		_eq(m.state.get_resource(&"gold"), 100, "no gold paid")
	)

	_test("roster_full", func():
		var m: HomeModule = _fresh()
		_give(m.state, {"gold": 1000, "herb": 1000})
		for i in 3:
			var r := m.production.produce_character(m.state, m.registry, &"mouse_scout")
			_ok(r.ok, "produce #%d ok" % i)
		var before := m.state.get_resource(&"gold")
		var r4 := m.production.produce_character(m.state, m.registry, &"mouse_scout")
		_ok(not r4.ok and r4.code == HomeCodes.ROSTER_FULL, "4th rejected: ROSTER_FULL")
		_eq(m.state.get_resource(&"gold"), before, "no gold paid on rejection")
		_eq(m.state.characters.size(), 3, "still 3 characters")
	)

	_test("upgrade_facility_unlocks_production", func():
		var m: HomeModule = _fresh()
		var r := m.production.upgrade_facility(m.state, m.registry, &"character_nest")
		_ok(r.ok, "upgrade nest ok: %s" % r.message)
		_eq(m.state.get_resource(&"gold"), 20, "gold 100-80")
		_eq(m.state.get_resource(&"herb"), 20, "herb 30-10")
		_eq(m.state.get_facility_level(&"character_nest"), 2, "nest level 2")
		_eq(m.production.get_roster_capacity(m.state, m.registry), 5, "capacity 5 at level 2")
		_give(m.state, {"gold": 1000, "crystal": 10})
		var g := m.production.produce_character(m.state, m.registry, &"mouse_guard")
		_ok(g.ok, "guard producible after upgrade: %s" % g.message)
		_eq(m.state.get_resource(&"crystal"), 28, "crystal 20 + 10 - 2")
	)

	_test("upgrade_max_level", func():
		var m: HomeModule = _fresh()
		_give(m.state, {"gold": 10000, "herb": 1000, "crystal": 100})
		for i in 3:
			m.production.upgrade_facility(m.state, m.registry, &"character_nest")
		var r := m.production.upgrade_facility(m.state, m.registry, &"character_nest")
		_ok(not r.ok and r.code == HomeCodes.MAX_LEVEL, "4th upgrade rejected MAX_LEVEL")
		_eq(m.state.get_facility_level(&"character_nest"), 3, "level stays 3")
		_eq(m.production.get_roster_capacity(m.state, m.registry), 8, "capacity 8 at level 3")
	)

	_test("produce_item_stacks", func():
		var m: HomeModule = _fresh()
		var r := m.production.produce_item(m.state, m.registry, &"bandage", 2)
		_ok(r.ok, "produce 2 bandage ok: %s" % r.message)
		_eq(m.state.items.size(), 1, "one stack")
		_eq(m.inventory.count_item(m.state, &"bandage"), 2, "count 2")
		_eq(m.state.get_resource(&"herb"), 30 - 8, "herb paid 4 x 2")
		_give(m.state, {"herb": 1000})
		m.production.produce_item(m.state, m.registry, &"bandage", 5)
		_eq(m.state.items.size(), 2, "two stacks (5 + 2)")
		_eq(m.inventory.count_item(m.state, &"bandage"), 7, "count 7")
		_eq(int(m.state.stats.get("items_produced", 0)), 7, "items_produced stat")
	)

	_test("inventory_full_zero_side_effect", func():
		var m: HomeModule = _fresh()
		for i in 6:
			m.state.items.append(ItemStack.create(&"sharpen_stone", 3))
		_give(m.state, {"herb": 1000})
		var before_herb := m.state.get_resource(&"herb")
		var r := m.production.produce_item(m.state, m.registry, &"bandage", 1)
		_ok(not r.ok and r.code == HomeCodes.INVENTORY_FULL, "6 full stacks -> INVENTORY_FULL")
		_eq(m.state.get_resource(&"herb"), before_herb, "herb untouched")
		_eq(m.state.items.size(), 6, "no new stack")
		var direct := m.inventory.add_item(m.state, &"bandage", 1)
		_ok(not direct.ok, "direct add also rejected")
	)

	_test("add_item_fills_existing_stack_without_new_slot", func():
		var m: HomeModule = _fresh()
		m.state.items.append(ItemStack.create(&"bandage", 4))
		var r := m.inventory.add_item(m.state, &"bandage", 3)
		_ok(r.ok, "add 3 ok")
		_eq(m.state.items.size(), 2, "4+1 fills first stack, 2 in new stack")
		_eq(m.state.items[0].amount, 5, "first stack full")
		_eq(m.state.items[1].amount, 2, "second stack 2")
	)

	_test("remove_item", func():
		var m: HomeModule = _fresh()
		m.inventory.add_item(m.state, &"bandage", 7)
		var r := m.inventory.remove_item(m.state, &"bandage", 6)
		_ok(r.ok, "remove 6 ok")
		_eq(m.inventory.count_item(m.state, &"bandage"), 1, "1 left")
		_eq(m.state.items.size(), 1, "empty stack removed")
		var r2 := m.inventory.remove_item(m.state, &"bandage", 2)
		_ok(not r2.ok and r2.code == HomeCodes.INSUFFICIENT_RESOURCES, "cannot remove more than owned")
		_eq(m.inventory.count_item(m.state, &"bandage"), 1, "unchanged after failed removal")
	)

	_test("team_lock_and_limit", func():
		var m: HomeModule = _fresh()
		for i in 4:
			m.state.characters.append(OwnedCharacter.create(&"mouse_scout"))
		_eq(m.inventory.get_team(m.state).size(), 0, "team empty")
		var r := m.inventory.set_character_locked(m.state, m.state.characters[0].instance_id, true)
		_ok(r.ok, "lock #1")
		_ok(not m.state.characters[0].is_available(), "locked char not available")
		m.inventory.set_character_locked(m.state, m.state.characters[1].instance_id, true)
		m.inventory.set_character_locked(m.state, m.state.characters[2].instance_id, true)
		var r4 := m.inventory.set_character_locked(m.state, m.state.characters[3].instance_id, true)
		_ok(not r4.ok and r4.code == HomeCodes.INVALID_INPUT, "4th lock rejected (max_team_size=3)")
		_eq(m.inventory.get_team(m.state).size(), 3, "team size 3")
		var r5 := m.inventory.set_character_locked(m.state, "oc_does_not_exist", true)
		_ok(not r5.ok and r5.code == HomeCodes.UNKNOWN_CHARACTER, "unknown instance rejected")
		_eq(m.inventory.release_team(m.state), 3, "release 3")
		_eq(m.inventory.get_team(m.state).size(), 0, "team empty after release")
	)

	_test("dead_cannot_be_locked", func():
		var m: HomeModule = _fresh()
		m.state.characters.append(OwnedCharacter.create(&"mouse_scout"))
		var c := m.state.characters[0]
		c.status = OwnedCharacter.Status.DEAD
		var r := m.inventory.set_character_locked(m.state, c.instance_id, true)
		_ok(not r.ok and r.code == HomeCodes.CHARACTER_UNAVAILABLE, "dead cannot join team")
		_ok(not c.is_available(), "dead unavailable")
	)

	_test("team_snapshot", func():
		var m: HomeModule = _fresh()
		var empty := m.inventory.build_team_snapshot(m.state, m.registry)
		_ok(not empty.ok and empty.code == HomeCodes.EMPTY_TEAM, "empty team rejected")
		m.production.produce_character(m.state, m.registry, &"mouse_scout")
		m.state.characters[0].locked = true
		var r := m.inventory.build_team_snapshot(m.state, m.registry)
		_ok(r.ok, "snapshot ok")
		_eq(int(r.data.get("run_id", 0)), 1, "run_id 1")
		var members: Array = r.data.get("members", [])
		_eq(members.size(), 1, "1 member")
		_eq(str(members[0].get("definition_id", "")), "mouse_scout", "member definition id")
		_ok(members[0].has("program_id"), "snapshot carries program_id for B")
		_eq(m.state.run_counter, 1, "run_counter incremented")
		var snap := JSON.stringify(r.data)
		_ok(snap.find("Object(") == -1, "snapshot is JSON-serializable data only")
	)

	_test("settlement_victory_and_idempotency", func():
		var m: HomeModule = _fresh()
		var s := SettlementBuilder.make("run_1_victory", "victory", {"gold": 50, "herb": 5}, [{"id": "bandage", "amount": 2}], [], ["unlock_nest_2"])
		var r := m.settlement.apply_settlement(m.state, m.registry, s)
		_ok(r.ok, "settlement applied: %s" % r.message)
		_eq(m.state.get_resource(&"gold"), 150, "gold +50")
		_eq(m.state.get_resource(&"herb"), 35, "herb +5")
		_eq(m.inventory.count_item(m.state, &"bandage"), 2, "bandage +2")
		_ok(m.state.has_unlock("unlock_nest_2"), "unlock recorded")
		_eq(int(m.state.stats.get("victories", 0)), 1, "victories 1")
		_eq(int(m.state.stats.get("runs_completed", 0)), 1, "runs_completed 1")
		var gold_before := m.state.get_resource(&"gold")
		var again := m.settlement.apply_settlement(m.state, m.registry, s)
		_ok(not again.ok and again.code == HomeCodes.DUPLICATE_SETTLEMENT, "duplicate rejected")
		_eq(m.state.get_resource(&"gold"), gold_before, "no double reward")
		_eq(int(m.state.stats.get("runs_completed", 0)), 1, "runs_completed unchanged")
	)

	_test("settlement_invalid_is_atomic", func():
		var m: HomeModule = _fresh()
		var s := SettlementBuilder.make("run_bad", "victory", {"gold": 50, "not_a_resource": 1}, [{"id": "not_an_item", "amount": 1}])
		var r := m.settlement.apply_settlement(m.state, m.registry, s)
		_ok(not r.ok and r.code == HomeCodes.INVALID_INPUT, "invalid settlement rejected")
		_eq((r.data.get("problems", []) as Array).size(), 2, "two problems reported")
		_eq(m.state.get_resource(&"gold"), 100, "gold untouched")
		_eq(int(m.state.stats.get("runs_completed", 0)), 0, "stats untouched")
		_ok(not m.state.has_applied_settlement("run_bad"), "invalid id not recorded (can retry)")
	)

	_test("settlement_overflow_items_reported_not_blocking", func():
		var m: HomeModule = _fresh()
		for i in 6:
			m.state.items.append(ItemStack.create(&"sharpen_stone", 3))
		var s := SettlementBuilder.make("run_overflow", "victory", {"gold": 10}, [{"id": "bandage", "amount": 2}, {"id": "sharpen_stone", "amount": 1}])
		var r := m.settlement.apply_settlement(m.state, m.registry, s)
		_ok(r.ok, "settlement still succeeds")
		var applied: Dictionary = r.data.get("applied", {})
		_eq((applied.get("overflow_items", []) as Array).size(), 2, "bandage + sharpen_stone both overflow (storage full)")
		_eq(m.state.items.size(), 6, "no new stacks")
		_eq(m.state.get_resource(&"gold"), 110, "resources still applied")
		_eq(m.state.items[0].amount, 3, "full stack not modified")
	)

	_test("settlement_character_states", func():
		var m: HomeModule = _fresh()
		m.production.produce_character(m.state, m.registry, &"mouse_scout")
		var cid: String = m.state.characters[0].instance_id
		var s := SettlementBuilder.make("run_hurt", "defeat", {}, [], [{"instance_id": cid, "status": "injured"}])
		var r := m.settlement.apply_settlement(m.state, m.registry, s)
		_ok(r.ok, "applied")
		_eq(m.state.characters[0].status, OwnedCharacter.Status.INJURED, "character injured")
		_eq(int(m.state.stats.get("defeats", 0)), 1, "defeats 1")
		var bad := SettlementBuilder.make("run_hurt2", "defeat", {}, [], [{"instance_id": "oc_nope", "status": "injured"}])
		var rb := m.settlement.apply_settlement(m.state, m.registry, bad)
		_ok(not rb.ok, "unknown character rejected")
	)

	_test("heal_injured_with_cost", func():
		var m: HomeModule = _fresh()
		m.production.produce_character(m.state, m.registry, &"mouse_scout")  # gold 80
		var c := m.state.characters[0]
		var not_injured := m.inventory.heal_character(m.state, c.instance_id)
		_ok(not not_injured.ok and not_injured.code == HomeCodes.NOT_INJURED, "heal ready char rejected NOT_INJURED")
		c.status = OwnedCharacter.Status.INJURED
		m.state.add_resource(&"gold", -75)  # gold 5
		var poor := m.inventory.heal_character(m.state, c.instance_id)
		_ok(not poor.ok and poor.code == HomeCodes.INSUFFICIENT_RESOURCES, "heal without gold rejected")
		_eq(c.status, OwnedCharacter.Status.INJURED, "still injured")
		m.state.add_resource(&"gold", 45)  # gold 50
		var ok := m.inventory.heal_character(m.state, c.instance_id)
		_ok(ok.ok, "heal ok")
		_eq(c.status, OwnedCharacter.Status.READY, "ready after heal")
		_eq(m.state.get_resource(&"gold"), 40, "heal cost 10 gold")
	)

	_test("settlement_builder_policies", func():
		var m: HomeModule = _fresh()
		m.production.produce_character(m.state, m.registry, &"mouse_scout")
		var team := m.inventory.get_available_characters(m.state)
		m.rules.failure_policy = HomeRules.FailurePolicy.INJURED
		var s1 := SettlementBuilder.from_team_outcome("p1", "defeat", team, m.rules)
		_eq((s1["character_states"] as Array)[0]["status"], "injured", "INJURED policy")
		m.rules.failure_policy = HomeRules.FailurePolicy.RETURN_READY
		var s2 := SettlementBuilder.from_team_outcome("p2", "defeat", team, m.rules)
		_eq((s2["character_states"] as Array)[0]["status"], "ready", "RETURN_READY policy")
		m.rules.failure_policy = HomeRules.FailurePolicy.PERMANENT_DEATH
		var s3 := SettlementBuilder.from_team_outcome("p3", "victory", team, m.rules, [team[0].instance_id])
		_eq((s3["character_states"] as Array)[0]["status"], "dead", "downed on victory follows policy")
		var s4 := SettlementBuilder.from_team_outcome("p4", "victory", team, m.rules)
		_eq((s4["character_states"] as Array)[0]["status"], "ready", "victory -> ready")
	)

	_test("module_return_from_run_releases_team", func():
		var m: HomeModule = _fresh()
		m.production.produce_character(m.state, m.registry, &"mouse_scout")
		m.inventory.set_character_locked(m.state, m.state.characters[0].instance_id, true)
		var depart := m.depart()
		_ok(depart.ok, "depart ok")
		_eq(m.state.run_counter, 1, "run 1")
		var r := m.return_from_run(SettlementBuilder.make("run_1_end", "victory", {"gold": 5}))
		_ok(r.ok, "return ok")
		_eq(m.inventory.get_team(m.state).size(), 0, "team released")
		var dup := m.return_from_run(SettlementBuilder.make("run_1_end", "victory", {"gold": 5}))
		_ok(not dup.ok and dup.code == HomeCodes.DUPLICATE_SETTLEMENT, "duplicate return rejected")
	)

	_test("state_serialization_roundtrip", func():
		var m: HomeModule = _fresh()
		m.production.produce_character(m.state, m.registry, &"mouse_scout")
		m.state.characters[0].locked = true
		m.state.characters[0].status = OwnedCharacter.Status.INJURED
		m.state.characters[0].program_id = "prog_chase_nearest"
		m.inventory.add_item(m.state, &"bandage", 3)
		m.production.upgrade_facility(m.state, m.registry, &"storage")
		m.state.unlock("u1")
		m.state.record_settlement("s1", 100)
		var d := m.state.to_dict()
		var json := JSON.stringify(d)
		var parsed = JSON.parse_string(json)
		_ok(parsed is Dictionary, "to_dict is JSON-serializable")
		var back: HomeState = HomeState.from_dict(parsed)
		_eq(back.get_resource(&"gold"), m.state.get_resource(&"gold"), "resources")
		_eq(back.characters.size(), 1, "characters")
		_eq(back.characters[0].status, OwnedCharacter.Status.INJURED, "status")
		_ok(back.characters[0].locked, "locked")
		_eq(back.characters[0].instance_id, m.state.characters[0].instance_id, "instance id")
		_eq(back.characters[0].program_id, "prog_chase_nearest", "program_id persisted")
		_eq(back.get_facility_level(&"storage"), 2, "facility level")
		_eq(back.items.size(), 1, "items")
		_eq(back.items[0].amount, 3, "item amount")
		_ok(back.has_unlock("u1"), "unlock")
		_ok(back.has_applied_settlement("s1"), "settlement id")
	)

	_test("state_from_old_save_missing_fields", func():
		var s: HomeState = HomeState.from_dict({"version": 1, "resources": {"gold": 7}})
		_eq(s.get_resource(&"gold"), 7, "gold loaded")
		_eq(int(s.stats.get("runs_completed", -1)), 0, "default stats filled")
		_eq(s.characters.size(), 0, "no characters")
		_eq(s.applied_settlement_ids.size(), 0, "no settlement ids")
	)

	_test("save_adapter_file_roundtrip", func():
		var path := "user://home_test_%d.json" % randi()
		var adapter := HomeSaveAdapter.new(HomeRules.new())
		var missing := adapter.load(path)
		_ok(missing.ok and bool(missing.data.get("fresh", false)), "missing file -> fresh")
		var m: HomeModule = _fresh()
		m.production.produce_character(m.state, m.registry, &"mouse_scout")
		var saved := adapter.save(m.state, path)
		_ok(saved.ok, "save ok: %s" % saved.message)
		var loaded := adapter.load(path)
		_ok(loaded.ok and not bool(loaded.data.get("fresh", true)), "load ok, not fresh")
		var st: HomeState = loaded.data.get("state")
		_eq(st.get_resource(&"gold"), 80, "gold persisted")
		_eq(st.characters.size(), 1, "character persisted")
		_ok(not FileAccess.file_exists(path + ".tmp"), "temp file cleaned up")
		_ok(adapter.delete(path).ok, "delete ok")
		_ok(not FileAccess.file_exists(path), "file removed")
	)

	_test("module_load_save_roundtrip_via_file", func():
		var path := "user://home_module_test_%d.json" % randi()
		var m: HomeModule = HomeModule.create_default("res://tests/home/__no_such_dir__", true, path)
		_ok(bool(m.load_report.data.get("fresh", false)), "first load is fresh")
		m.production.produce_character(m.state, m.registry, &"mouse_scout")
		m.inventory.add_item(m.state, &"bandage", 2)
		_ok(m.save().ok, "save ok")
		var m2: HomeModule = HomeModule.create_default("res://tests/home/__no_such_dir__", true, path)
		_ok(not bool(m2.load_report.data.get("fresh", true)), "second load reads file")
		_eq(m2.state.get_resource(&"gold"), 80, "gold")
		_eq(m2.state.characters.size(), 1, "characters")
		_eq(m2.inventory.count_item(m2.state, &"bandage"), 2, "items")
		m2.reset()
		_eq(m2.state.get_resource(&"gold"), 100, "reset restores defaults")
		var m3: HomeModule = HomeModule.create_default("res://tests/home/__no_such_dir__", true, path)
		_eq(m3.state.characters.size(), 0, "reset persisted to disk")
		DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
	)

	_test("unlock_idempotent", func():
		var m: HomeModule = _fresh()
		m.state.unlock("x")
		m.state.unlock("x")
		_eq(m.state.unlocked_ids.size(), 1, "unlock idempotent")
	)
