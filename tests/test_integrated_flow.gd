extends Node
## 端到端整合回归测试（TDD：先写测试暴露问题，再逐项修复）

var _spawned: Array[Node] = []
var _temp_files: Array[String] = []

func after_each() -> void:
	await get_tree().process_frame
	for node: Node in _spawned:
		if is_instance_valid(node):
			node.free()
	_spawned.clear()
	await get_tree().process_frame
	await get_tree().physics_frame
	if get_tree().current_scene != null and get_tree().current_scene != get_parent():
		get_tree().current_scene.free()
	for path: String in _temp_files:
		var abs_path: String = ProjectSettings.globalize_path(path)
		if FileAccess.file_exists(path):
			DirAccess.remove_absolute(abs_path)
	_temp_files.clear()
	RunManager.current_level_graph = null
	RunManager.current_run_state = null
	RunManager.current_node = null
	RunManager.home_module = null
	RunManager.current_team_members.clear()
	RunManager.pending_battle_result = null
	BattleResultUI.pending_result = null


func test_attribute_character_default_six_attributes_are_ten() -> Variant:
	var scene: PackedScene = load("res://scenes/attribute_character.tscn") as PackedScene
	var hero: AttributeCharacter = scene.instantiate() as AttributeCharacter
	add_child(hero)
	_spawned.append(hero)
	for attr: int in [
		AttributeCharacter.ATTR_STR,
		AttributeCharacter.ATTR_DEX,
		AttributeCharacter.ATTR_CON,
		AttributeCharacter.ATTR_INT,
		AttributeCharacter.ATTR_WIS,
		AttributeCharacter.ATTR_CHM,
	]:
		if hero.get_attribute(attr) != 10:
			return "Expected default attribute %d == 10, got %d" % [attr, hero.get_attribute(attr)]
	return null


func test_home_depart_to_placeholder_run_to_battle_entry_and_result() -> Variant:
	var home: HomeModule = HomeModule.create_default("res://tests/home/__no_such_dir__", false)
	home.save_path = "user://test_integrated_home_%d.json" % randi()
	_temp_files.append(home.save_path)
	home.state.add_resource(&"gold", 100)
	home.state.add_resource(&"herb", 100)
	var prod: HomeResult = home.production.produce_character(home.state, home.registry, &"mouse_scout")
	if not prod.ok:
		return "Failed to produce character: " + prod.message
	var ch: OwnedCharacter = home.state.characters[0]
	var lock_res: HomeResult = home.inventory.set_character_locked(home.state, ch.instance_id, true)
	if not lock_res.ok:
		return "Failed to lock character: " + lock_res.message
	var dep: HomeResult = home.depart()
	if not dep.ok:
		return "Depart failed: " + dep.message
	var members: Array = dep.data.get("members", [])
	if members.size() != 1:
		return "Expected 1 departed member, got %d" % members.size()

	# Instantiate PlaceholderRun and initialize run state
	var run_scene: PackedScene = load("res://scenes/app/PlaceholderRun.tscn") as PackedScene
	var run_ui: Control = run_scene.instantiate() as Control
	run_ui.call("setup", int(dep.data.get("run_id", 1)), members, home)
	add_child(run_ui)
	_spawned.append(run_ui)
	await get_tree().process_frame
	if RunManager.current_team_members.size() != 1:
		return "RunManager did not store 1 team member"

	# Instantiate new stance_trial (with DebugBattleLauncher autostart=false to control it)
	var battle_scene: PackedScene = load("res://scenes/stance_trial.tscn") as PackedScene
	var battle_root: Node = battle_scene.instantiate()
	var launcher: Node = battle_root.get_node_or_null("DebugBattleLauncher")
	if launcher != null:
		launcher.set("autostart", false)
	add_child(battle_root)
	_spawned.append(battle_root)
	await get_tree().process_frame

	var manager: BattleManager = battle_root.get_node_or_null("BattleManager") as BattleManager
	if manager == null:
		return "BattleManager missing in stance_trial"

	var entry: BattleEntry = BattleEntry.new()
	var info: Dictionary = {
		"battle_id": &"tdd_integrated_fight",
		"time_limit_seconds": 0.0,
		"adjustment_budget": 3,
		"ally_mod": {"hp_mult": 1.0, "dmg_mult": 1.0},
		"enemy_mod": {"hp_mult": 1.0, "dmg_mult": 1.0},
		"team_allies": [{"prefab": members[0].get("scene_path", "res://scenes/attribute_character.tscn"), "ast_json": "", "max_hp": 100}],
		"team_enemies": [{"prefab": "res://scenes/attribute_character.tscn", "ast_json": "", "max_hp": 50}],
	}
	if not entry.setup(battle_root, info):
		return "BattleEntry.setup failed"

	for _i: int in 30:
		if manager.is_running():
			break
		await get_tree().process_frame
	if not manager.is_running():
		return "BattleManager did not enter RUNNING after BattleEntry.setup"
	if manager.allies.size() != 1 or manager.enemies.size() != 1:
		return "Expected 1v1 fighters, got %d vs %d" % [manager.allies.size(), manager.enemies.size()]

	# Defeat enemy and verify BattleResult
	manager.enemies[0].take_damage(9999)
	if manager.result == null or not manager.result.is_victory():
		return "Expected VICTORY after enemy downed"
	return null


func test_battle_entry_formations_vary_spawn_positions() -> Variant:
	var battle_scene: PackedScene = load("res://scenes/stance_trial.tscn") as PackedScene
	var root_a: Node = battle_scene.instantiate()
	if root_a.get_node_or_null("DebugBattleLauncher") != null:
		root_a.get_node("DebugBattleLauncher").set("autostart", false)
	add_child(root_a)
	_spawned.append(root_a)

	var root_b: Node = battle_scene.instantiate()
	if root_b.get_node_or_null("DebugBattleLauncher") != null:
		root_b.get_node("DebugBattleLauncher").set("autostart", false)
	add_child(root_b)
	_spawned.append(root_b)
	await get_tree().process_frame

	var entry_a := BattleEntry.new()
	var info_a: Dictionary = {
		"battle_id": &"form_standard",
		"formation": "standard",
		"time_limit_seconds": 0.0,
		"adjustment_budget": 3,
		"ally_mod": {"hp_mult": 1.0, "dmg_mult": 1.0},
		"enemy_mod": {"hp_mult": 1.0, "dmg_mult": 1.0},
		"team_allies": [{"prefab": "res://scenes/attribute_character.tscn", "ast_json": "", "max_hp": 50}],
		"team_enemies": [{"prefab": "res://scenes/attribute_character.tscn", "ast_json": "", "max_hp": 50}],
	}
	var entry_b := BattleEntry.new()
	var info_b: Dictionary = {
		"battle_id": &"form_flank",
		"formation": "flank_obstacle",
		"time_limit_seconds": 0.0,
		"adjustment_budget": 3,
		"ally_mod": {"hp_mult": 1.0, "dmg_mult": 1.0},
		"enemy_mod": {"hp_mult": 1.0, "dmg_mult": 1.0},
		"team_allies": [{"prefab": "res://scenes/attribute_character.tscn", "ast_json": "", "max_hp": 50}],
		"team_enemies": [{"prefab": "res://scenes/attribute_character.tscn", "ast_json": "", "max_hp": 50}],
	}
	if not entry_a.setup(root_a, info_a) or not entry_b.setup(root_b, info_b):
		return "BattleEntry.setup failed for formation comparison"
	var ally_a: Character = root_a.get_node_or_null("CharacterA") as Character
	var ally_b: Character = root_b.get_node_or_null("CharacterA") as Character
	var enemy_a: Character = root_a.get_node_or_null("CharacterD") as Character
	var enemy_b: Character = root_b.get_node_or_null("CharacterD") as Character
	if ally_a == null or ally_b == null or enemy_a == null or enemy_b == null:
		return "Spawned fighters missing"
	if ally_a.position.distance_to(ally_b.position) < 1.0 or enemy_a.position.distance_to(enemy_b.position) < 1.0:
		return "Expected distinct spawn positions across formations, got ally %s vs %s" % [str(ally_a.position), str(ally_b.position)]
	return null
