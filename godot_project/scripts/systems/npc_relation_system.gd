extends Node
class_name NpcRelationSystem

## NPC 关系网络系统
##
## 职责：
##   - 从 `data/npc_relations.json` 加载 NPC 间关系图（family/friend/rival/master/colleague）
##   - `propagate(from_npc, favor_delta)`：好感变化沿关系网络单向传播，
##     有界 BFS 最多 3 跳，每跳按 50% 衰减，仅写入内部 `_propagated_favor` 字典
##   - `get_relation(a, b)`：查询两 NPC 之间的关系
##   - `save_state()` / `load_state()`：与存档桥接种传播后的好感偏移
##
## 传播规则：
##   - 第 0 跳（源 NPC 自身）不加；从邻居开始累积
##   - 每跳衰减 50%：hop 1 乘 0.5，hop 2 乘 0.25，hop 3 乘 0.125
##   - 关系类型修正：family/master/friend/colleague 为正影响，rival 为反向影响
##   - 双向边按邻接对称存储；`propagate` 返回所有被改动的 NPC 名

const DATA_PATH := "res://data/npc_relations.json"
const MAX_HOPS := 3
const DECAY_PER_HOP := 0.5
const RELATION_TYPE_FACTOR := {
	"family": 1.6,
	"master": 1.3,
	"friend": 1.0,
	"colleague": 0.8,
	"rival": -1.5
}

var _edges: Dictionary = {}
var _propagated_favor: Dictionary = {}
var _initialized := false
var _running := false

# ── SystemManager 生命周期 ─────────────────────────────

func init() -> void:
	if _initialized:
		return
	_load_relations()
	_initialized = true

func start() -> void:
	init()
	_running = true

func stop() -> void:
	_running = false

func is_running() -> bool:
	return _running

# ── 关系图访问 ─────────────────────────────────────────

func get_relation(a: String, b: String) -> Dictionary:
	return _edges.get(a, {}).get(b, {}).duplicate(true)

func get_propagated_favor(npc_name: String) -> int:
	return int(_propagated_favor.get(npc_name, 0))

func has_relation(a: String, b: String) -> bool:
	return _edges.get(a, {}).has(b) or _edges.get(b, {}).has(a)

# ── 好感传播 ───────────────────────────────────────────

func propagate(from_npc: String, favor_delta: int) -> Array[String]:
	if not _running or from_npc.is_empty() or favor_delta == 0:
		return []
	return _bfs_propagate(from_npc, favor_delta)

func save_state() -> Dictionary:
	return {
		"propagated_favor": _propagated_favor.duplicate(true)
	}

func load_state(data: Dictionary) -> void:
	if data.is_empty():
		return
	var favor: Variant = data.get("propagated_favor", {})
	if typeof(favor) != TYPE_DICTIONARY:
		return
	_propagated_favor = (favor as Dictionary).duplicate(true)

# ── 数据加载 ───────────────────────────────────────────

func _load_relations() -> void:
	_edges.clear()
	if not FileAccess.file_exists(DATA_PATH):
		push_error("NpcRelationSystem: missing %s" % DATA_PATH)
		return
	var file := FileAccess.open(DATA_PATH, FileAccess.READ)
	if file == null:
		push_error("NpcRelationSystem: cannot open %s" % DATA_PATH)
		return
	var parsed: Variant = JSON.parse_string(file.get_as_text())
	if typeof(parsed) != TYPE_ARRAY:
		push_error("NpcRelationSystem: data root must be an Array")
		return
	for raw in parsed:
		if typeof(raw) != TYPE_DICTIONARY:
			continue
		var entry: Dictionary = raw
		var a := str(entry.get("id_a", ""))
		var b := str(entry.get("id_b", ""))
		if a.is_empty() or b.is_empty() or a == b:
			continue
		var relation_type := str(entry.get("relation_type", "friend"))
		var strength := clampf(float(entry.get("strength", 1.0)), 0.1, 5.0)
		_add_edge(a, b, relation_type, strength)
		_add_edge(b, a, relation_type, strength)

func _add_edge(a: String, b: String, relation_type: String, strength: float) -> void:
	if not _edges.has(a):
		_edges[a] = {}
	_edges[a][b] = {
		"relation_type": relation_type,
		"strength": strength
	}

func _bfs_propagate(from_npc: String, favor_delta: int) -> Array[String]:
	var changed: Array[String] = []
	var visited: Dictionary = {}
	var open: Array = [[from_npc, 1]]
	visited[from_npc] = true
	while not open.is_empty():
		var current: Array = open.pop_front()
		var hop := int(current[1])
		var neighbors: Dictionary = _edges.get(str(current[0]), {})
		for other_name in neighbors.keys():
			var other := str(other_name)
			if bool(visited.get(other, false)):
				continue
			visited[other] = true
			var edge: Dictionary = neighbors[other]
			var relation_type := str(edge.get("relation_type", "friend"))
			var strength := float(edge.get("strength", 1.0))
			var type_factor := float(RELATION_TYPE_FACTOR.get(relation_type, 1.0))
			var decay := pow(DECAY_PER_HOP, float(hop))
			var delta := int(round(float(favor_delta) * decay * type_factor * strength))
			var current_favor := int(_propagated_favor.get(other, 0))
			if delta != 0:
				_propagated_favor[other] = current_favor + delta
				changed.append(other)
			if hop < MAX_HOPS:
				open.push_back([other, hop + 1])
	return changed
