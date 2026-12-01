extends Node
## 章节地图（LevelNode / LevelGraph）单元测试。

var _failures: PackedStringArray = PackedStringArray()


func before_each() -> void:
	_failures.clear()


func test_chapter_1_structure() -> Variant:
	var graph: LevelGraph = LevelGraph.chapter_1()
	_check_eq(graph.room_count(), 12, "12 个节点")

	var start := graph.start()
	var boss := graph.boss()
	_check(start != null and boss != null, "有起点和 Boss")
	if start != null:
		_check_eq(start.room_type, LevelGraph.ROOM_COMBAT, "起点是战斗房")
	if boss != null:
		_check_eq(boss.room_type, LevelGraph.ROOM_BOSS, "Boss 房类型正确")
	_check_eq(graph.next_rooms("start").size(), 2, "起点有两个分支")
	_check_eq(graph.next_rooms("boss").size(), 0, "Boss 无后续")
	return _verdict("test_chapter_1_structure")


func test_next_rooms_and_lookup() -> Variant:
	var graph: LevelGraph = LevelGraph.chapter_1()
	var from_start := graph.next_rooms("start")
	_check_eq(from_start.size(), 2, "起点两个下一房间")
	if from_start.size() == 2:
		var ids := PackedStringArray([from_start[0].id, from_start[1].id])
		_check("e1" in ids and "s1" in ids, "分支是 e1 和 s1")

	_check(graph.node("nope") == null, "查不到返回 null")
	var rest := graph.node("r2")
	_check(rest != null, "能查到 r2")
	if rest != null:
		_check_eq(rest.title, "Final Rest", "按 id 查到标题")
		_check_eq(rest.room_type, LevelGraph.ROOM_REST, "r2 是休整房")
	return _verdict("test_next_rooms_and_lookup")


func test_invalid_links_ignored() -> Variant:
	var graph: LevelGraph = LevelGraph.new()
	var a := LevelNode.new()
	a.id = "a"
	a.room_type = LevelGraph.ROOM_COMBAT
	graph.add_node(a)
	graph.link("a", "missing")   # 目标不存在 → 忽略
	_check_eq(graph.next_rooms("a").size(), 0, "非法边被忽略")
	graph.link("missing", "a")   # 起点不存在 → 忽略
	graph.add_node(a)             # 重复加节点 → 忽略（不重复）
	_check_eq(graph.room_count(), 1, "节点不重复")
	return _verdict("test_invalid_links_ignored")


# ------------------------------------------------------------------ 工具
func _check(condition: bool, label: String) -> void:
	if not condition:
		_failures.append(label)


func _check_eq(actual: Variant, expected: Variant, label: String) -> void:
	_check(actual == expected, "%s（期望 %s，实际 %s）" % [label, expected, actual])


func _verdict(test_name: String) -> Variant:
	if _failures.is_empty():
		print("PASS  ", test_name)
		return null
	var message := ""
	for failure: String in _failures:
		message += "\n   - " + failure
	print("FAIL  ", test_name, message)
	return message
