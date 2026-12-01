extends Node

# 用来装局内数据（C 给的队伍，D 给的状态）
var current_run_state: RefCounted = null
var current_level_graph: RefCounted = null
var current_node: RefCounted = null
var home_module: RefCounted = null
var run_id: int = 0

# Snapshot of the home-base squad for the active run (scene paths/data only).
var current_team_members: Array = []

# 战斗结束后用来暂存的结果
var pending_battle_result: RefCounted = null

# 存储地图里当前走到的位置，方便打回来
var visited_nodes: Array[String] = []
