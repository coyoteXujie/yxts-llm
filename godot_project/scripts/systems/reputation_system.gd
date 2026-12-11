## 声望系统（门派 / 中立势力 / 城市 三套声望层，数据驱动）
## 由 SystemManager 以 "reputation" 注册为 Node；与既有 sects.json（可加入门派）并存（决策 D3）。
## 声望值仅存本系统，改变时发 EventBus.faction_reputation_changed，供商店折扣/对话语气消费。
extends Node
class_name ReputationSystem

const DATA_PATH := "res://data/faction_reputation.json"
const MIN_VALUE := -5000
const MAX_VALUE := 12000
const SPILLOVER_RATIO := 0.3
const DECAY_PER_DAY := 1

var _data: Dictionary = {}
var _values: Dictionary = {}

func init() -> void:
	_load_data()

func start() -> void:
	pass

func stop() -> void:
	pass

func _load_data() -> void:
	_data.clear()
	_values.clear()
	var file := FileAccess.open(DATA_PATH, FileAccess.READ)
	if file == null:
		push_warning("ReputationSystem: 缺少 %s" % DATA_PATH)
		return
	var parsed: Variant = JSON.parse_string(file.get_as_text())
	if typeof(parsed) != TYPE_DICTIONARY:
		return
	_data = parsed
	for faction_id in _data.keys():
		_values[str(faction_id)] = 0

func _ensure(faction_id: String) -> void:
	if not _values.has(faction_id):
		_values[faction_id] = 0

func has_faction(faction_id: String) -> bool:
	return _data.has(faction_id)

func get_value(faction_id: String) -> int:
	return int(_values.get(faction_id, 0))

func get_faction_name(faction_id: String) -> String:
	var entry: Dictionary = _data.get(faction_id, {})
	return str(entry.get("name", faction_id))

func get_tier(faction_id: String) -> String:
	var entry: Dictionary = _data.get(faction_id, {})
	var tiers: Array = entry.get("tiers", [])
	var labels: Array = entry.get("labels", [])
	if tiers.is_empty() or labels.is_empty():
		return "未知"
	var value := get_value(faction_id)
	var index := 0
	for i in range(tiers.size()):
		if value >= int(tiers[i]):
			index = i
		else:
			break
	return str(labels[mini(index, labels.size() - 1)])

func get_discount(faction_id: String) -> float:
	var entry: Dictionary = _data.get(faction_id, {})
	var tiers: Array = entry.get("tiers", [])
	var discounts: Array = entry.get("discounts", [])
	if tiers.is_empty() or discounts.is_empty():
		return 0.0
	var value := get_value(faction_id)
	var index := 0
	for i in range(tiers.size()):
		if value >= int(tiers[i]):
			index = i
		else:
			break
	return float(discounts[mini(index, discounts.size() - 1)])

func modify(faction_id: String, delta: int, spillover: bool = true) -> void:
	if not _data.has(faction_id) or delta == 0:
		return
	_ensure(faction_id)
	_values[faction_id] = clampi(get_value(faction_id) + delta, MIN_VALUE, MAX_VALUE)
	EventBus.faction_reputation_changed.emit(faction_id, get_value(faction_id))
	if spillover:
		cross_faction_spillover(faction_id, delta)

func cross_faction_spillover(faction_id: String, delta: int) -> void:
	var entry: Dictionary = _data.get(faction_id, {})
	var spill := int(round(float(delta) * SPILLOVER_RATIO))
	if spill == 0:
		return
	for friendly in entry.get("friendly_to", []):
		_apply_spillover(str(friendly), spill)
	for hostile in entry.get("hostile_to", []):
		_apply_spillover(str(hostile), -spill)

func _apply_spillover(target: String, delta: int) -> void:
	if not _data.has(target) or delta == 0:
		return
	_ensure(target)
	_values[target] = clampi(get_value(target) + delta, MIN_VALUE, MAX_VALUE)
	EventBus.faction_reputation_changed.emit(target, get_value(target))

func tick_decay(days: int) -> void:
	if days <= 0:
		return
	for faction_id in _values.keys():
		var value := int(_values[faction_id])
		if value == 0:
			continue
		var step := DECAY_PER_DAY * days
		if value > 0:
			_values[faction_id] = maxi(0, value - step)
		else:
			_values[faction_id] = mini(0, value + step)

func save_state() -> Dictionary:
	return {"values": _values.duplicate(true)}

func load_state(data: Dictionary) -> void:
	if data.is_empty():
		return
	var values: Variant = data.get("values", {})
	if typeof(values) != TYPE_DICTIONARY:
		return
	for faction_id in values.keys():
		_values[str(faction_id)] = int(values[faction_id])
