extends Node
## NPC 生活系统（作息 / 人物弧光 / 死亡）
##
## 职责：
##   - 从 `data/npc_schedules.json` 读取 NPC 24 小时作息，按小时返回所在地点标签
##   - 从 `data/npc_arcs.json` 读取人物弧光阶段，记录已触发的阶段与性格偏移
##   - 从 `data/npc_death_events.json` 提供不可逆选择导致的 NPC 死亡事件定义
##   - 对外暴露只读查询、弧光推进、死亡标记，以及 `save_state/load_state` 存档桥接
##
## 约定：
##   - 所有数据文件缺失或格式异常时静默降级，不抛错、不阻塞启动
##   - `location_tag` 为语义地点（market/home/temple…），`sleep` 表示睡眠中
##   - 死亡是不可逆状态，死亡 NPC 不再有作息位置、也不再视为清醒
class_name NpcLifeSystem

const SCHEDULE_PATH := "res://data/npc_schedules.json"
const ARC_PATH := "res://data/npc_arcs.json"
const DEATH_PATH := "res://data/npc_death_events.json"
const SLEEP_TAG := "sleep"

var _schedules: Dictionary = {}
var _arcs: Dictionary = {}
var _death_events: Dictionary = {}
var _arc_state: Dictionary = {}
var _dead_npcs: Dictionary = {}
var _current_day: int = 1
var _initialized: bool = false
var _running: bool = false

# ── SystemManager 生命周期 ─────────────────────────────

func init() -> void:
	if _initialized:
		return
	_load_schedules()
	_load_arcs()
	_load_death_events()
	_initialized = true

func start() -> void:
	init()
	_running = true

func stop() -> void:
	_running = false

func is_running() -> bool:
	return _running

# ── 作息查询 ───────────────────────────────────────────

## 返回指定小时 NPC 所在地点标签；无作息、睡眠中或已死亡时返回空串。
func get_schedule_location(npc_name: String, hour: float) -> String:
	if npc_name.is_empty() or is_npc_dead(npc_name):
		return ""
	var entries: Array = _schedules.get(npc_name, []) as Array
	var normalized := _normalize_hour(hour)
	for raw in entries:
		if typeof(raw) != TYPE_DICTIONARY:
			continue
		var entry: Dictionary = raw
		var from_hour := float(entry.get("from_hour", 0.0))
		var to_hour := float(entry.get("to_hour", 0.0))
		if not _hour_in_range(normalized, from_hour, to_hour):
			continue
		var tag := str(entry.get("location_tag", ""))
		if tag.is_empty() or tag == SLEEP_TAG:
			return ""
		return tag
	return ""

## NPC 在该小时是否清醒（有非睡眠作息且未死亡）。
func is_npc_awake(npc_name: String, hour: float) -> bool:
	return not get_schedule_location(npc_name, hour).is_empty()

# ── 人物弧光 ───────────────────────────────────────────

## 记录某 NPC 的弧光阶段；命中该 trigger_flag 的阶段返回 true。
func apply_arc_stage(npc_name: String, trigger_flag: String) -> bool:
	if npc_name.is_empty() or trigger_flag.is_empty():
		return false
	var stages: Array = _arcs.get(npc_name, []) as Array
	for raw in stages:
		if typeof(raw) != TYPE_DICTIONARY:
			continue
		var stage: Dictionary = raw
		if str(stage.get("trigger_flag", "")) != trigger_flag:
			continue
		var shift: Dictionary = stage.get("personality_shift", {})
		var record := {
			"trigger_flag": trigger_flag,
			"primary": str(shift.get("primary", "")),
			"secondary": str(shift.get("secondary", "")),
			"dialogue_set": str(stage.get("dialogue_set", "")),
			"note": str(stage.get("note", "")),
			"day": _current_day
		}
		_arc_state[npc_name] = _merge_arc_history(npc_name, record)
		_notify("%s 的心境起了变化。" % npc_name)
		return true
	return false

## 返回当前生效的弧光性格 {primary, secondary}；未推进过弧光返回空字典。
func get_arc_personality(npc_name: String) -> Dictionary:
	var state: Dictionary = _arc_state.get(npc_name, {}) as Dictionary
	if state.is_empty():
		return {}
	var primary := str(state.get("primary", ""))
	var secondary := str(state.get("secondary", ""))
	if primary.is_empty() and secondary.is_empty():
		return {}
	return {"primary": primary, "secondary": secondary}

## 返回某 NPC 最近的弧光记录（含对话集与备注），无记录返回空字典。
func get_arc_record(npc_name: String) -> Dictionary:
	var state: Dictionary = _arc_state.get(npc_name, {}) as Dictionary
	return state.duplicate(true)

# ── 死亡 ───────────────────────────────────────────────

## 标记 NPC 死亡（不可逆）；已死亡时仅更新原因。
func mark_npc_dead(npc_name: String, reason: String) -> void:
	if npc_name.is_empty():
		return
	if is_npc_dead(npc_name):
		var existing: Dictionary = _dead_npcs[npc_name] as Dictionary
		if not reason.is_empty():
			existing["reason"] = reason
		_dead_npcs[npc_name] = existing
		return
	_dead_npcs[npc_name] = {
		"reason": reason,
		"day": _current_day
	}
	_notify("%s 已不在人世。" % npc_name)

func is_npc_dead(npc_name: String) -> bool:
	return _dead_npcs.has(npc_name)

## 返回死亡记录 {reason, day}；未死亡返回空字典。
func get_death_record(npc_name: String) -> Dictionary:
	var record: Dictionary = _dead_npcs.get(npc_name, {}) as Dictionary
	return record.duplicate(true)

## 返回与某 trigger_flag 对应的死亡事件定义（供外部选择逻辑查询），无则空字典。
func get_death_event_by_flag(trigger_flag: String) -> Dictionary:
	if trigger_flag.is_empty():
		return {}
	var event: Dictionary = _death_events.get(trigger_flag, {}) as Dictionary
	return event.duplicate(true)

# ── 日推进 ─────────────────────────────────────────────

## 每日推进：更新内部天数，供新发生的弧光/死亡事件打上日期戳。
func tick_day(day: int) -> void:
	if day <= 0:
		return
	_current_day = day

func get_current_day() -> int:
	return _current_day

# ── 存档 ───────────────────────────────────────────────

func save_state() -> Dictionary:
	return {
		"arc_state": _arc_state.duplicate(true),
		"dead_npcs": _dead_npcs.duplicate(true),
		"current_day": _current_day
	}

func load_state(data: Dictionary) -> void:
	if data.is_empty():
		return
	var arc_state: Variant = data.get("arc_state", {})
	if typeof(arc_state) == TYPE_DICTIONARY:
		_arc_state = (arc_state as Dictionary).duplicate(true)
	var dead_npcs: Variant = data.get("dead_npcs", {})
	if typeof(dead_npcs) == TYPE_DICTIONARY:
		_dead_npcs = (dead_npcs as Dictionary).duplicate(true)
	var day: Variant = data.get("current_day", 1)
	if typeof(day) == TYPE_INT or typeof(day) == TYPE_FLOAT:
		_current_day = maxi(1, int(day))

# ── 数据加载 ───────────────────────────────────────────

func _load_schedules() -> void:
	_schedules.clear()
	var parsed: Variant = _read_json(SCHEDULE_PATH)
	if typeof(parsed) != TYPE_DICTIONARY:
		return
	var root: Dictionary = parsed
	for raw_name in root.keys():
		var npc_name := str(raw_name)
		var entries: Variant = root[raw_name]
		if npc_name.is_empty() or typeof(entries) != TYPE_ARRAY:
			continue
		_schedules[npc_name] = _sanitize_schedule_entries(entries as Array)

func _load_arcs() -> void:
	_arcs.clear()
	var parsed: Variant = _read_json(ARC_PATH)
	if typeof(parsed) != TYPE_ARRAY:
		return
	for raw in parsed as Array:
		if typeof(raw) != TYPE_DICTIONARY:
			continue
		var entry: Dictionary = raw
		var npc_name := str(entry.get("npc", ""))
		var stages: Variant = entry.get("stages", [])
		if npc_name.is_empty() or typeof(stages) != TYPE_ARRAY:
			continue
		_arcs[npc_name] = _sanitize_arc_stages(stages as Array)

func _load_death_events() -> void:
	_death_events.clear()
	var parsed: Variant = _read_json(DEATH_PATH)
	if typeof(parsed) != TYPE_ARRAY:
		return
	for raw in parsed as Array:
		if typeof(raw) != TYPE_DICTIONARY:
			continue
		var entry: Dictionary = raw
		var trigger_flag := str(entry.get("trigger_flag", ""))
		if trigger_flag.is_empty():
			continue
		_death_events[trigger_flag] = entry.duplicate(true)

func _read_json(path: String) -> Variant:
	if not FileAccess.file_exists(path):
		return null
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null:
		return null
	var parsed: Variant = JSON.parse_string(file.get_as_text())
	if parsed == null:
		return null
	return parsed

# ── 内部辅助 ───────────────────────────────────────────

func _sanitize_schedule_entries(entries: Array) -> Array:
	var cleaned: Array = []
	for raw in entries:
		if typeof(raw) != TYPE_DICTIONARY:
			continue
		var entry: Dictionary = raw
		if not entry.has("from_hour") or not entry.has("to_hour"):
			continue
		var from_hour := clampf(float(entry.get("from_hour", 0.0)), 0.0, 24.0)
		var to_hour := clampf(float(entry.get("to_hour", 0.0)), 0.0, 24.0)
		if is_equal_approx(from_hour, to_hour):
			continue
		cleaned.append({
			"from_hour": from_hour,
			"to_hour": to_hour,
			"location_tag": str(entry.get("location_tag", ""))
		})
	return cleaned

func _sanitize_arc_stages(stages: Array) -> Array:
	var cleaned: Array = []
	for raw in stages:
		if typeof(raw) != TYPE_DICTIONARY:
			continue
		var stage: Dictionary = raw
		var trigger_flag := str(stage.get("trigger_flag", ""))
		if trigger_flag.is_empty():
			continue
		var shift: Variant = stage.get("personality_shift", {})
		var shift_dict: Dictionary = {}
		if typeof(shift) == TYPE_DICTIONARY:
			shift_dict = (shift as Dictionary).duplicate(true)
		cleaned.append({
			"trigger_flag": trigger_flag,
			"personality_shift": shift_dict.duplicate(true),
			"dialogue_set": str(stage.get("dialogue_set", "")),
			"note": str(stage.get("note", ""))
		})
	return cleaned

func _merge_arc_history(npc_name: String, record: Dictionary) -> Dictionary:
	var merged := record.duplicate(true)
	var previous: Dictionary = _arc_state.get(npc_name, {}) as Dictionary
	var history: Array = []
	if previous.has("history") and typeof(previous["history"]) == TYPE_ARRAY:
		history = (previous["history"] as Array).duplicate(true)
	history.append({
		"trigger_flag": str(record.get("trigger_flag", "")),
		"day": int(record.get("day", _current_day))
	})
	while history.size() > 8:
		history.remove_at(0)
	merged["history"] = history
	return merged

func _normalize_hour(hour: float) -> float:
	var wrapped := fmod(hour, 24.0)
	if wrapped < 0.0:
		wrapped += 24.0
	return wrapped

func _hour_in_range(hour: float, from_hour: float, to_hour: float) -> bool:
	if from_hour < to_hour:
		return hour >= from_hour and hour < to_hour
	return hour >= from_hour or hour < to_hour

func _notify(message: String) -> void:
	if message.is_empty():
		return
	var bus := get_node_or_null("/root/EventBus")
	if bus != null and bus.has_method("emit_toast"):
		bus.call("emit_toast", message)
