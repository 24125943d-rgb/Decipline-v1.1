extends Node
## Run battle launcher. Uses the Home roster snapshot; standalone scene runs a small test team.
signal launch_status(message: String)
@export var autostart: bool = true
var _battle_entry: BattleEntry = null
var _launch_started := false

func _ready() -> void:
	if autostart:
		call_deferred("_launch_battle")

func _launch_battle() -> void:
	if _launch_started:
		return
	_launch_started = true
	var allies: Array = []
	var enemies: Array = []
	var members: Array = RunManager.current_team_members
	if members.is_empty():
		print("[Launcher] no home roster; standalone test 2v2")
		for _i in 2:
			_add_member(allies, "res://scenes/attribute_character.tscn", {})
	else:
		print("[Launcher] home roster snapshot: %d" % members.size())
		for member: Dictionary in members:
			var path := str(member.get("scene_path", member.get("prefab", ""))).strip_edges()
			if path.is_empty() or not ResourceLoader.exists(path):
				push_warning("[Launcher] bad member scene path; fallback prefab used: %s" % path)
				path = "res://scenes/attribute_character.tscn"
			_add_member(allies, path, member)
	var node_id: String = ""
	var room_type: String = "combat"
	if RunManager.current_node != null:
		node_id = str(RunManager.current_node.get("id"))
		room_type = str(RunManager.current_node.get("room_type"))
	var formation: String = _pick_formation(node_id, room_type)
	var enemy_hp: int = 6
	var enemy_dmg: int = 2
	if room_type == "elite":
		enemy_hp = 8
	elif room_type == "boss":
		enemy_hp = 10
	for _i in allies.size():
		enemies.append({"prefab": "res://scenes/attribute_character.tscn", "ast_json": "", "max_hp": enemy_hp, "damage": enemy_dmg})
	if enemies.is_empty():
		enemies.append({"prefab": "res://scenes/attribute_character.tscn", "ast_json": "", "max_hp": enemy_hp, "damage": enemy_dmg})
	var info: Dictionary = {
		"battle_id": StringName("run_%s_%s" % [str(RunManager.run_id), node_id if not node_id.is_empty() else "encounter"]),
		"formation": formation,
		"time_limit_seconds": 0.0,
		"adjustment_budget": 3,
		"ally_mod": {"hp_mult": 1.0, "dmg_mult": 1.0},
		"enemy_mod": {"hp_mult": 1.0, "dmg_mult": 1.0},
		"team_allies": allies,
		"team_enemies": enemies,
	}
	_battle_entry = BattleEntry.new() # retain bridge through asynchronous preparation
	_battle_entry.status_changed.connect(_relay_status)
	var ok: bool = _battle_entry.setup(get_parent(), info)
	print("[Launcher] BattleEntry.setup -> %s" % ok)
	launch_status.emit("Battle preparation submitted; initializing programs and combat system..." if ok else "Battle initialization failed: BattleEntry.setup rejected")
	if not ok:
		push_error("[Launcher] setup failed; see preceding BattleEntry messages")

func _relay_status(message: String) -> void:
	launch_status.emit(message)

func _pick_formation(node_id: String, room_type: String) -> String:
	match node_id:
		"c2":
			return "flank_obstacle"
		"el1":
			return "pincer_elite"
		"c3":
			return "diagonal_ambush"
		"el2":
			return "pincer_elite"
		"boss":
			return "boss_citadel"
	if room_type == "elite":
		return "pincer_elite"
	if room_type == "boss":
		return "boss_citadel"
	var presets: Array[String] = ["standard", "flank_obstacle", "diagonal_ambush"]
	return presets[absi(RunManager.run_id) % presets.size()]

func _add_member(team: Array, path: String, member: Dictionary) -> void:
	var lib: GDScript = load("res://scripts/program_library.gd") as GDScript
	team.append({
		"prefab": path,
		"ast_json": str(lib.call("resolve_member_ast_json", member)),
		"program_id": str(lib.call("normalize_slot_id", str(member.get("program_id", "")))),
		"max_hp": int(member.get("max_hp", 100)),
		"stats": member.get("stats", {}),
	})
