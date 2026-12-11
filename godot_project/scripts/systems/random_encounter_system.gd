extends Node
class_name RandomEncounterSystem

## 随机奇遇系统（Random Encounter System）
##
## 职责：
##   - 从 `data/random_encounters.json` 加载 8 类奇遇定义（数据驱动，H3）
##   - 由外部低频调用 `tick(context)`，按冷却 + 条件过滤 + 权重随机选出奇遇
##   - 通过 `EventBus.encounter_triggered.emit(payload)` 通知 UI / 对话层
##   - 保存/恢复冷却与已触发状态（serialize / deserialize）
##
## 契约：
##   - 本系统只负责“选中并发信号”，不直接结算奖励；奖励由 UI 消费 payload 后执行。
##   - `tick(context)` 期望低频调用（例如每 5~10 个游戏分钟一次）。
##   - context 推荐字段：
##       region_id: String, region_type: String, level: int,
##       hour: float, day: int (可选), game_minutes: int (可选),
##       weather: String, karma: int (可选), daode: int (可选)
##   - 冷却以“游戏分钟”计；优先用 context.game_minutes，
##     其次 day*1440+hour*60，最后退化为内部 tick 计数。

const DATA_PATH := "res://data/random_encounters.json"
const MINUTES_PER_DAY := 1440
const MINUTES_PER_HOUR := 60
const DEFAULT_COOLDOWN_MINUTES := 30

var _encounters: Array = []
var _by_id: Dictionary = {}
var _running := false
var _initialized := false

## 冷却/已见状态
var _last_trigger_minutes: int = -1000000
var _seen: Dictionary = {}
var _fallback_clock: int = 0

## 本系统自身的 tick 节流（游戏分钟），避免每帧都做加权
var _min_tick_gap_minutes: int = 5
var _last_tick_minutes: int = -1000000

func init() -> void:
	if _initialized:
		return
	_load_encounters()
	_initialized = true

func start() -> void:
	init()
	_running = true

func stop() -> void:
	_running = false

func is_running() -> bool:
	return _running

# ── 数据加载 ───────────────────────────────────────

func _load_encounters() -> void:
	_encounters.clear()
	_by_id.clear()
	if not FileAccess.file_exists(DATA_PATH):
		push_error("RandomEncounterSystem: missing %s" % DATA_PATH)
		return
	var file := FileAccess.open(DATA_PATH, FileAccess.READ)
	if file == null:
		push_error("RandomEncounterSystem: cannot open %s" % DATA_PATH)
		return
	var parsed: Variant = JSON.parse_string(file.get_as_text())
	if typeof(parsed) != TYPE_ARRAY:
		push_error("RandomEncounterSystem: data root must be an Array")
		return
	for raw in parsed:
		if typeof(raw) != TYPE_DICTIONARY:
			continue
		var enc: Dictionary = raw
		var id := str(enc.get("id", ""))
		if id.is_empty():
			continue
		_encounters.append(enc)
		_by_id[id] = enc

func get_all_encounters() -> Array:
	return _encounters.duplicate(true)

func get_encounter(id: String) -> Dictionary:
	if not _by_id.has(id):
		return {}
	return (_by_id[id] as Dictionary).duplicate(true)

# ── 主循环 ─────────────────────────────────────────

func tick(context: Dictionary) -> void:
	if not _running:
		return
	init()
	var now := _resolve_game_minutes(context)
	if now - _last_tick_minutes < _min_tick_gap_minutes:
		return
	_last_tick_minutes = now
	if now - _last_trigger_minutes < _base_cooldown_minutes():
		return
	var candidates := _collect_candidates(context, now)
	if candidates.is_empty():
		return
	var picked := _weighted_pick(candidates)
	if picked.is_empty():
		return
	_mark_triggered(str(picked.get("id", "")), now)
	var payload := build_encounter_payload(picked)
	payload["triggered_minutes"] = now
	EventBus.encounter_triggered.emit(payload)

# ── 条件过滤 ───────────────────────────────────────

func _collect_candidates(context: Dictionary, now: int) -> Array:
	var out: Array = []
	for raw in _encounters:
		var enc: Dictionary = raw
		if not _passes_seen_state(enc, now):
			continue
		if not _passes_conditions(enc, context):
			continue
		out.append(enc)
	return out

func _passes_seen_state(enc: Dictionary, now: int) -> bool:
	var id := str(enc.get("id", ""))
	var seen: Dictionary = _seen.get(id, {})
	if bool(enc.get("one_shot", false)) and int(seen.get("count", 0)) > 0:
		return false
	var cooldown := int(enc.get("cooldown_hours", 0)) * MINUTES_PER_HOUR
	if cooldown <= 0:
		return true
	var last := int(seen.get("last_minutes", -1000000))
	return now - last >= cooldown

func _passes_conditions(enc: Dictionary, context: Dictionary) -> bool:
	var cond: Dictionary = enc.get("conditions", {})
	if cond.is_empty():
		return true
	if not _match_region_type(cond, context):
		return false
	if not _match_level(cond, context):
		return false
	if not _match_time_of_day(cond, context):
		return false
	if not _match_weather(cond, context):
		return false
	if not _match_karma(cond, context):
		return false
	return true

func _match_region_type(cond: Dictionary, context: Dictionary) -> bool:
	var types: Array = cond.get("region_types", [])
	if types.is_empty():
		return true
	var region_type := str(context.get("region_type", ""))
	if types.has(region_type):
		return true
	var region_ids: Array = cond.get("region_ids", [])
	return region_ids.has(str(context.get("region_id", "")))

func _match_level(cond: Dictionary, context: Dictionary) -> bool:
	var level := int(context.get("level", 1))
	if level < int(cond.get("min_level", -9999)):
		return false
	if level > int(cond.get("max_level", 9999)):
		return false
	return true

func _match_time_of_day(cond: Dictionary, context: Dictionary) -> bool:
	var want := str(cond.get("time_of_day", "any"))
	if want.is_empty() or want == "any":
		return true
	var hour := float(context.get("hour", 12.0))
	var bucket := _time_bucket(hour)
	if want == "day":
		return bucket == "day" or bucket == "dawn" or bucket == "dusk"
	return bucket == want

func _match_weather(cond: Dictionary, context: Dictionary) -> bool:
	var weathers: Array = cond.get("weather", [])
	if weathers.is_empty():
		return true
	return weathers.has(str(context.get("weather", "")))

func _match_karma(cond: Dictionary, context: Dictionary) -> bool:
	if not cond.has("min_karma") and not cond.has("max_karma"):
		return true
	var karma := int(context.get("karma", context.get("daode", 0)))
	if karma < int(cond.get("min_karma", -9999)):
		return false
	if karma > int(cond.get("max_karma", 9999)):
		return false
	return true

func _time_bucket(hour: float) -> String:
	var h := fposmod(hour, 24.0)
	if h >= 5.0 and h < 7.0:
		return "dawn"
	if h >= 7.0 and h < 18.0:
		return "day"
	if h >= 18.0 and h < 21.0:
		return "dusk"
	return "night"

# ── 加权随机 ───────────────────────────────────────

func _weighted_pick(candidates: Array) -> Dictionary:
	var total := 0.0
	for raw in candidates:
		total += _effective_weight(raw as Dictionary)
	if total <= 0.0:
		return {}
	var roll := randf() * total
	var acc := 0.0
	for raw in candidates:
		acc += _effective_weight(raw as Dictionary)
		if roll <= acc:
			return raw
	return candidates[candidates.size() - 1]

func _effective_weight(enc: Dictionary) -> float:
	var w := float(enc.get("weight", 0.0))
	if w <= 0.0:
		var rarity := maxf(1.0, float(enc.get("rarity", 1)))
		w = 1.0 / rarity
	return w

# ── payload 构建 ───────────────────────────────────

func build_encounter_payload(encounter: Dictionary) -> Dictionary:
	var choices_in: Array = encounter.get("choices", [])
	var choices_out: Array = []
	for i in range(choices_in.size()):
		var raw: Variant = choices_in[i]
		if typeof(raw) != TYPE_DICTIONARY:
			continue
		choices_out.append(_build_choice(i, raw as Dictionary))
	return {
		"id": str(encounter.get("id", "")),
		"title": str(encounter.get("title", "奇遇")),
		"description": str(encounter.get("description", "")),
		"rarity": int(encounter.get("rarity", 1)),
		"event_type": str(encounter.get("event_type", "choice")),
		"choices": choices_out,
		"outcomes": (encounter.get("outcomes", {}) as Dictionary).duplicate(true),
		"ui": _build_ui_hint(encounter)
	}

func _build_choice(index: int, choice: Dictionary) -> Dictionary:
	return {
		"index": index,
		"text": str(choice.get("text", "")),
		"effects": _normalize_effects(choice.get("effects", {})),
		"outcome_key": str(choice.get("outcome_key", ""))
	}

func _normalize_effects(raw: Variant) -> Dictionary:
	if typeof(raw) != TYPE_DICTIONARY:
		return {}
	var src: Dictionary = raw
	var effects := {
		"money_delta": int(src.get("money_delta", 0)),
		"daode_delta": int(src.get("daode_delta", 0)),
		"exp": int(src.get("exp", 0))
	}
	var item_id := str(src.get("item_id", ""))
	if not item_id.is_empty():
		effects["item_id"] = item_id
		effects["item_qty"] = maxi(1, int(src.get("item_qty", 1)))
	var quest_id := str(src.get("start_quest", ""))
	if not quest_id.is_empty():
		effects["start_quest"] = quest_id
	return effects

func _build_ui_hint(encounter: Dictionary) -> Dictionary:
	var rarity := int(encounter.get("rarity", 1))
	var labels := {1: "寻常", 2: "稀有", 3: "珍奇", 4: "绝世"}
	return {
		"rarity_label": str(labels.get(rarity, "寻常")),
		"event_type": str(encounter.get("event_type", "choice")),
		"is_combat": str(encounter.get("event_type", "choice")) == "combat"
	}

# ── 冷却时钟 ───────────────────────────────────────

func _resolve_game_minutes(context: Dictionary) -> int:
	if context.has("game_minutes"):
		return int(context.get("game_minutes", 0))
	if context.has("day") or context.has("hour"):
		var day := int(context.get("day", 0))
		var hour := float(context.get("hour", 0.0))
		return day * MINUTES_PER_DAY + int(hour * MINUTES_PER_HOUR)
	_fallback_clock += _min_tick_gap_minutes
	return _fallback_clock

func _base_cooldown_minutes() -> int:
	return DEFAULT_COOLDOWN_MINUTES

func get_last_trigger_minutes() -> int:
	return _last_trigger_minutes

func _mark_triggered(id: String, now: int) -> void:
	_last_trigger_minutes = now
	var seen: Dictionary = _seen.get(id, {})
	seen["count"] = int(seen.get("count", 0)) + 1
	seen["last_minutes"] = now
	_seen[id] = seen

# ── 存档 ───────────────────────────────────────────

func serialize() -> Dictionary:
	return {
		"last_trigger_minutes": _last_trigger_minutes,
		"seen": _seen.duplicate(true),
		"fallback_clock": _fallback_clock
	}

func deserialize(data: Dictionary) -> void:
	if data.is_empty():
		return
	_last_trigger_minutes = int(data.get("last_trigger_minutes", -1000000))
	_seen = (data.get("seen", {}) as Dictionary).duplicate(true)
	_fallback_clock = int(data.get("fallback_clock", 0))
