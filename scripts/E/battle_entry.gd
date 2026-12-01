# Runtime bridge: home team snapshot -> dynamic fighters -> BattleManager -> E settlement.
# Fighter spawning, tinting and default AST binding intentionally stay here.
class_name BattleEntry
extends RefCounted
signal status_changed(message: String)


var _manager: BattleManager
var _root: Node
var _tree: SceneTree
var _spawned: Array[Character] = []
var _program_labs: Array[Control] = []
var _ally_asts: Dictionary = {}
var _battle_ended_cb: Callable
var _finish_callback: Callable
var _setup_done := false


func setup(root_node: Node, battle_info: Dictionary, finish_cb: Callable = Callable()) -> bool:
	if _setup_done:
		push_error("[BattleEntry] setup called more than once")
		return false
	if root_node == null or not is_instance_valid(root_node):
		push_error("[BattleEntry] invalid scene root")
		return false
	for required in ["team_allies", "team_enemies", "ally_mod", "enemy_mod"]:
		if not battle_info.has(required):
			push_error("[BattleEntry] battle_info missing: %s" % required)
			return false
	if not battle_info.team_allies is Array or not battle_info.team_enemies is Array or battle_info.team_allies.is_empty() or battle_info.team_enemies.is_empty():
		push_error("[BattleEntry] team arrays invalid or empty")
		return false
	if battle_info.team_allies.size() > 3 or battle_info.team_enemies.size() > 4:
		push_error("[BattleEntry] unsupported formation size: allies max 3, enemies max 4")
		return false
	_root = root_node
	_tree = root_node.get_tree()
	_finish_callback = finish_cb
	_manager = root_node.get_node_or_null("BattleManager") as BattleManager
	if _manager == null or _manager.state != BattleManager.State.IDLE:
		push_error("[BattleEntry] BattleManager missing or not idle")
		return false
	_cleanup_spawned()
	print("[BattleEntry] spawn request allies=%d enemies=%d" % [battle_info.team_allies.size(), battle_info.team_enemies.size()])
	status_changed.emit("Spawning Allies %d / Enemies %d" % [battle_info.team_allies.size(), battle_info.team_enemies.size()])
	var formation := str(battle_info.get("formation", "standard")).strip_edges()
	if not _spawn_team(battle_info.team_allies, true, formation) or not _spawn_team(battle_info.team_enemies, false, formation):
		_cleanup_spawned()
		return false
	var request := BattleRequest.new()
	request.battle_id = StringName(str(battle_info.get("battle_id", "run_encounter")))
	request.time_limit_seconds = float(battle_info.get("time_limit_seconds", 0.0))
	request.adjustment_budget = int(battle_info.get("adjustment_budget", 3))
	var ally_mod: Dictionary = battle_info.get("ally_mod", {})
	var enemy_mod: Dictionary = battle_info.get("enemy_mod", {})
	request.ally_hp_multiplier = float(ally_mod.get("hp_mult", 1.0))
	request.ally_damage_multiplier = float(ally_mod.get("dmg_mult", 1.0))
	request.enemy_hp_multiplier = float(enemy_mod.get("hp_mult", 1.0))
	request.enemy_damage_multiplier = float(enemy_mod.get("dmg_mult", 1.0))
	var problems := request.validate()
	if not problems.is_empty():
		push_error("[BattleEntry] BattleRequest validation failed: %s" % ", ".join(problems))
		_cleanup_spawned()
		return false
	if not _manager.apply_request(request):
		push_error("[BattleEntry] BattleManager.apply_request rejected request")
		_cleanup_spawned()
		return false
	_battle_ended_cb = Callable(self, "_on_battle_ended")
	if _manager.battle_ended.is_connected(_battle_ended_cb):
		_manager.battle_ended.disconnect(_battle_ended_cb)
	_manager.battle_ended.connect(_battle_ended_cb, CONNECT_ONE_SHOT)
	_setup_done = true
	# Keep the call_deferred startup rule: after the scene tree finishes its setup.
	_start_battle.call_deferred()
	return true


func _spawn_team(team_data: Array, is_ally: bool, formation: String = "standard") -> bool:
	for i in team_data.size():
		var member: Variant = team_data[i]
		if not member is Dictionary:
			push_error("[BattleEntry] member %d is not Dictionary" % i)
			return false
		var path := str(member.get("prefab", member.get("scene_path", ""))).strip_edges()
		if path.is_empty() or not ResourceLoader.exists(path):
			path = "res://scenes/attribute_character.tscn"
			push_warning("[BattleEntry] member prefab missing/empty; fallback used: %s" % path)
		var packed := load(path) as PackedScene
		if packed == null:
			push_error("[BattleEntry] prefab load failed: %s" % path)
			return false
		var fighter := packed.instantiate() as Character
		if fighter == null:
			push_error("[BattleEntry] prefab root is not Character: %s" % path)
			return false
		fighter.stance = 1 if is_ally else -1
		var labels: Array = ["A", "B", "C"] if is_ally else ["D", "E", "F", "G"]
		fighter.name = "Character%s" % labels[i]
		var pose: Dictionary = _resolve_spawn_pose(member, i, team_data.size(), is_ally, formation)
		fighter.position = pose["position"] as Vector3
		fighter.rotation.y = float(pose["yaw"])
		fighter.max_hp = max(1, int(member.get("max_hp", fighter.max_hp)))
		fighter.hp = fighter.max_hp
		_root.add_child(fighter)
		_spawned.append(fighter)
		_attach_battle_components(fighter, member, is_ally)
		_tint_character_team_color(fighter)
		if is_ally:
			var ast: AST_Node = null
			var ast_json := str(member.get("ast_json", ""))
			if not ast_json.is_empty():
				ast = ASTManager.parse_json_to_ast(ast_json)
			else:
				var lib_script: GDScript = load("res://scripts/program_library.gd") as GDScript
				ast = lib_script.call("get_program_ast", str(member.get("program_id", ""))) as AST_Node
			if ast == null:
				ast = ASTManager.from_dictionary(CombatAIMock.get_character_program_ast())
			if ast == null:
				push_error("[BattleEntry] AST parse failed for %s" % fighter.name)
				return false
			_ally_asts[fighter] = ast
	return true


func _resolve_spawn_pose(member: Dictionary, i: int, count: int, is_ally: bool, formation: String) -> Dictionary:
	if member.get("spawn_pos", null) is Vector3:
		return {
			"position": member["spawn_pos"] as Vector3,
			"yaw": float(member.get("spawn_yaw", 0.0 if is_ally else PI)),
		}
	var spread: float = (float(i) - float(count - 1) * 0.5) * 2.6
	match formation:
		"flank_obstacle":
			if is_ally:
				return {"position": Vector3(-5.2 + float(i) * 2.3, 0.9, 7.8), "yaw": deg_to_rad(-15.0)}
			return {"position": Vector3(-1.8 + float(i) * 2.3, 0.9, -7.2), "yaw": deg_to_rad(165.0)}
		"diagonal_ambush":
			if is_ally:
				return {"position": Vector3(4.8 - float(i) * 2.2, 0.9, 8.2 + float(i) * 0.8), "yaw": deg_to_rad(20.0)}
			return {"position": Vector3(-4.2 + float(i) * 2.2, 0.9, -7.5 - float(i) * 0.8), "yaw": deg_to_rad(-160.0)}
		"pincer_elite":
			if is_ally:
				return {"position": Vector3(spread * 0.85, 0.9, 6.8), "yaw": 0.0}
			var side_x: float = -4.5 if (i % 2 == 0) else 5.2
			var row_z: float = -7.0 - floorf(float(i) / 2.0) * 2.4
			return {"position": Vector3(side_x, 0.9, row_z), "yaw": PI}
		"boss_citadel":
			if is_ally:
				return {"position": Vector3(-3.5 + float(i) * 2.5, 0.9, 9.2), "yaw": 0.0}
			return {"position": Vector3(spread * 1.1, 0.9, -8.5 - float(i % 2) * 1.6), "yaw": PI}
		_:
			return {
				"position": Vector3((float(i) - float(count - 1) * 0.5) * 2.8, 0.9, 10.0 if is_ally else -10.0),
				"yaw": 0.0 if is_ally else PI,
			}


func _attach_battle_components(fighter: Character, member: Dictionary = {}, is_ally: bool = true) -> void:
	var stats: Dictionary = member.get("stats", {}) if member.get("stats", {}) is Dictionary else {}
	var vision := CharacterVision.new()
	vision.name = "Vision"
	vision.view_radius = 36.0
	vision.fov_degrees = 360.0
	fighter.add_child(vision)
	var vision_renderer := VisionAreaRenderer.new()
	vision_renderer.name = "VisionArea"
	vision_renderer.enabled = false
	fighter.add_child(vision_renderer)
	var attack := CharacterAttack.new()
	attack.name = "Attack"
	attack.attack_range = 3.0
	attack.fov_degrees = 360.0
	if stats.has("attack"):
		attack.damage = maxi(1, int(stats["attack"]))
	elif not is_ally:
		attack.damage = int(member.get("damage", 2))
	fighter.add_child(attack)
	var attack_renderer := AttackAreaRenderer.new()
	attack_renderer.name = "AttackArea"
	attack_renderer.enabled = false
	fighter.add_child(attack_renderer)
	var movement := CharacterMovement.new()
	movement.name = "Movement"
	if stats.has("speed"):
		movement.speed = maxf(0.5, float(stats["speed"]))
	fighter.add_child(movement)


func _prepare_allied_programs() -> bool:
	# Create one hidden BlockLab per ally; build() is a coroutine, so await it before start.
	var lab_scene := load("res://scenes/block_lab.tscn") as PackedScene
	if lab_scene == null:
		push_error("[BattleEntry] BlockLab scene missing")
		return false
	for fighter: Character in _spawned:
		if fighter.stance != 1:
			continue
		var ast: AST_Node = _ally_asts.get(fighter) as AST_Node
		var discipline := fighter.get_node_or_null("Decipline") as CharacterDecipline
		if ast == null or discipline == null:
			push_error("[BattleEntry] missing AST or Decipline for ally %s" % fighter.name)
			return false
		var lab := lab_scene.instantiate() as Control
		if lab == null:
			push_error("[BattleEntry] BlockLab instantiation failed for %s" % fighter.name)
			return false
		lab.name = "BattleProgramLab_%s" % fighter.name
		lab.visible = false
		# Disable BlockLab default mock build to avoid two asynchronous builds racing.
		lab.set("build_on_ready", false)
		lab.set("blocks_per_frame", 10000)
		_root.add_child(lab)
		_program_labs.append(lab)
		var build_result: Control = await lab.call("build", ast)
		if build_result == null:
			push_error("[BattleEntry] AST-to-BlockLab build failed for %s" % fighter.name)
			return false
		if not discipline.link(discipline.get_path_to(lab)):
			push_error("[BattleEntry] Decipline link failed for %s" % fighter.name)
			return false
		var uses_attach: bool = ASTManager.serialize_ast_to_json(ast).contains("\"attach\"")
		var host := fighter.get_node_or_null("CombatHost") as CharacterCombatHost
		if host == null:
			host = CharacterCombatHost.new()
			host.name = "CombatHost"
			fighter.add_child(host)
		host.chase_stop_policy = CharacterCombatHost.ChaseStopPolicy.CONTACT if uses_attach else CharacterCombatHost.ChaseStopPolicy.ATTACK_RANGE
		print("[BattleEntry] per-ally AST linked and block UI built: ", fighter.name)
	_ally_asts.clear()
	return true


func _start_battle() -> void:
	if not is_instance_valid(_manager):
		push_error("[BattleEntry] manager became invalid before deferred start")
		return
	status_changed.emit("Preparing block programs for allied units...")
	var programs_ready: bool = await _prepare_allied_programs()
	if not is_instance_valid(_manager) or not _manager.is_inside_tree():
		return
	# Ensure physics shapes and CharacterVision snapshots are populated before starting WHILE loops
	await _tree.physics_frame
	for fighter: Character in _spawned:
		if not is_instance_valid(fighter):
			continue
		var vision := fighter.get_node_or_null("Vision") as CharacterVision
		if vision != null:
			vision.request_update()
	await _tree.physics_frame
	if not is_instance_valid(_manager) or not _manager.is_inside_tree():
		return
	if not programs_ready:
		push_warning("[BattleEntry] one or more allied programs failed; will start combat with fallback AI")
	var started := _manager.start()
	print("[BattleEntry] deferred manager.start() -> %s; spawned=%d allies=%d enemies=%d" % [started, _spawned.size(), _manager.allies.size(), _manager.enemies.size()])
	if started:
		if not programs_ready:
			_start_fallback_allied_brains()
			status_changed.emit("Battle started (fallback chase AI active) | Allies %d / Enemies %d" % [_manager.allies.size(), _manager.enemies.size()])
		else:
			status_changed.emit("Battle started! Allies %d / Enemies %d" % [_manager.allies.size(), _manager.enemies.size()])
	else:
		push_error("[BattleEntry] battle start rejected; check team spawn/stance")
		status_changed.emit("BattleManager.start() rejected: failed to collect fighters")


func _start_fallback_allied_brains() -> void:
	for ally: Character in _manager.allies:
		var discipline := ally.get_node_or_null("Decipline") as CharacterDecipline
		if discipline != null and discipline.is_running():
			continue
		var brain := ally.get_node_or_null("EnemyBrain") as EnemyBrain
		if brain == null:
			brain = EnemyBrain.new()
			brain.name = "EnemyBrain"
			ally.add_child(brain)
		if not brain.start():
			push_warning("[BattleEntry] fallback AI could not start for %s" % ally.name)


func _tint_character_team_color(character: Character) -> void:
	if character.model_instance == null:
		return
	var color := Color.WHITE if character.stance == 1 else Color(0.62, 0.62, 0.62)
	var shared_material := StandardMaterial3D.new()
	shared_material.albedo_color = color
	character._stance_tint_material = shared_material
	for node in character.model_instance.find_children("*", "MeshInstance3D", true, false):
		var mesh_node := node as MeshInstance3D
		if mesh_node == null or mesh_node.mesh == null:
			continue
		for surface in mesh_node.mesh.get_surface_count():
			mesh_node.set_surface_override_material(surface, shared_material)


func _cleanup_spawned() -> void:
	for lab: Control in _program_labs:
		if is_instance_valid(lab):
			lab.queue_free()
	_program_labs.clear()
	_ally_asts.clear()
	for fighter in _spawned:
		if is_instance_valid(fighter):
			fighter.queue_free()
	_spawned.clear()


func _on_battle_ended(result: BattleResult) -> void:
	if result == null:
		push_error("[BattleEntry] manager emitted null result")
		status_changed.emit("Battle ended with null result")
		return
	await _tree.process_frame
	if not is_instance_valid(_root) or not _root.is_inside_tree():
		return
	var result_ui_script: GDScript = load("res://scenes/app/battle_result_ui.gd") as GDScript
	if result_ui_script != null:
		result_ui_script.set("pending_result", result)
	if _finish_callback.is_valid():
		_finish_callback.call(result)
	if _tree.current_scene != _root:
		return
	var path := "res://scenes/app/BattleResultUI.tscn"
	var error := _tree.change_scene_to_file(path)
	if error != OK:
		push_error("[BattleEntry] result scene transition failed: %s (code=%d)" % [path, error])
		if result_ui_script != null:
			result_ui_script.set("pending_result", null)
	else:
		print("[BattleEntry] transitioning to E settlement: ", path)
		status_changed.emit("Battle ended, opening settlement screen...")
