class_name LevelGraph
extends RefCounted
## 章节地图：节点 + 单向分支边。提供「当前房间 → 下一批可选房间」的查询，
## 供上层做路线选择与房间生成。一章的示例见 [method chapter_1]。

const ROOM_COMBAT := "combat"
const ROOM_ELITE := "elite"
const ROOM_SHOP := "shop"
const ROOM_EVENT := "event"
const ROOM_TREASURE := "treasure"
const ROOM_REST := "rest"
const ROOM_BOSS := "boss"

var nodes: Array[LevelNode] = []
var _edges: Dictionary = {}  # node_id -> Array[node_id]
var start_id: String = ""
var boss_id: String = ""


func add_node(p_node: LevelNode) -> void:
	if p_node == null or p_node.id.is_empty():
		return
	if node_id_exists(p_node.id):
		return
	nodes.append(p_node)
	_edges[p_node.id] = []


## 建一条单向边 from_id → to_id。（不能用 connect 这个名字：那是 Object 的内建方法。）
func link(from_id: String, to_id: String) -> void:
	if not _edges.has(from_id) or not node_id_exists(to_id):
		return
	var list: Array = _edges[from_id]
	if not list.has(to_id):
		list.append(to_id)


func node(id: String) -> LevelNode:
	for room: LevelNode in nodes:
		if room.id == id:
			return room
	return null


func next_rooms(from_id: String) -> Array[LevelNode]:
	var result: Array[LevelNode] = []
	for id: Variant in _edges.get(from_id, []):
		var room := node(String(id))
		if room != null:
			result.append(room)
	return result


func start() -> LevelNode:
	return node(start_id)


func boss() -> LevelNode:
	return node(boss_id)


func room_count() -> int:
	return nodes.size()


func node_id_exists(id: String) -> bool:
	return node(id) != null


# ------------------------------------------------------------------ 示例章节
## 一章 = 3 层 + Boss：12 个节点，第 2 层末、Boss 前各一个休整房。
static func chapter_1() -> RefCounted:
	var graph: RefCounted = (load("res://scripts/roguelike/level_graph.gd") as GDScript).new()
	graph.add_node(_n("start", ROOM_COMBAT, "Disordered Workshop Entrance"))
	graph.add_node(_n("e1", ROOM_EVENT, "Abandoned Vending Machine"))
	graph.add_node(_n("s1", ROOM_SHOP, "Supply Station"))
	graph.add_node(_n("c2", ROOM_COMBAT, "Conveyor Zone"))
	graph.add_node(_n("el1", ROOM_ELITE, "Fuse Guardian"))
	graph.add_node(_n("ev1", ROOM_EVENT, "Assembly Core Event"))
	graph.add_node(_n("r1", ROOM_REST, "Rest Pod"))
	graph.add_node(_n("c3", ROOM_COMBAT, "Mainframe Corridor"))
	graph.add_node(_n("ev2", ROOM_EVENT, "Terminal Log"))
	graph.add_node(_n("el2", ROOM_ELITE, "Compiler Colossus"))
	graph.add_node(_n("r2", ROOM_REST, "Final Rest"))
	graph.add_node(_n("boss", ROOM_BOSS, "Core MAINFRAME"))
	graph.start_id = "start"
	graph.boss_id = "boss"

	graph.link("start", "e1")
	graph.link("start", "s1")
	graph.link("e1", "c2")
	graph.link("s1", "c2")
	graph.link("c2", "el1")
	graph.link("c2", "ev1")
	graph.link("el1", "r1")
	graph.link("ev1", "r1")
	graph.link("r1", "c3")
	graph.link("r1", "ev2")
	graph.link("c3", "el2")
	graph.link("ev2", "el2")
	graph.link("el2", "r2")
	graph.link("r2", "boss")
	return graph


static func _n(id: String, room_type: String, title: String) -> LevelNode:
	var n := LevelNode.new()
	n.id = id
	n.room_type = room_type
	n.title = title
	return n
