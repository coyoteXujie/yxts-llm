## 动态行情系统（供需时令 / 事件驱动的物价浮动，数据驱动）
## 由 SystemManager 以 "dynamic_market" 注册为 Node；商店买卖价按本系统因子二次浮动。
## 因子 = 1.0 × 时令系数(品类,季节) × 活跃事件系数叠加，并夹在 0.6..1.6。
## 季节映射：season_index = floor((day-1)/30) % 4（春→夏→秋→冬，每季30天，120天一轮）。
## 事件按天确定性掷骰触发、按时长过期，状态可存档。
extends Node
class_name DynamicMarketSystem

const SEASONAL_PATH := "res://data/seasonal_market_effects.json"
const EVENTS_PATH := "res://data/market_events.json"
const FACTOR_MIN := 0.6
const FACTOR_MAX := 1.6
const DEFAULT_SEASON_LENGTH := 30
const DEFAULT_SEASON_ORDER := ["spring", "summer", "autumn", "winter"]
const MAX_ACTIVE_EVENTS := 3
const TRIGGER_CHANCE := 0.10
const SEASON_LABELS := {
	"spring": "春",
	"summer": "夏",
	"autumn": "秋",
	"winter": "冬"
}
const MEDICINE_KEYWORDS := ["药", "丹", "散", "膏", "丸", "参", "莲", "藤", "乌", "灵芝"]

var _season_length: int = DEFAULT_SEASON_LENGTH
var _season_order: Array = DEFAULT_SEASON_ORDER.duplicate()
var _seasonal: Dictionary = {}
var _event_defs: Array[Dictionary] = []
var _active: Array[Dictionary] = []
var _last_day: int = 0

func init() -> void:
	_load_seasonal()
	_load_events()

func start() -> void:
	var state_node := get_node_or_null("/root/GameState")
	if state_node != null:
		tick_daily(maxi(1, int(state_node.get("day"))))

func stop() -> void:
	pass

# ── 数据加载 ────────────────────────────────────────────
func _load_seasonal() -> void:
	_seasonal.clear()
	var parsed: Variant = _read_json(SEASONAL_PATH)
	if typeof(parsed) != TYPE_DICTIONARY:
		push_warning("DynamicMarketSystem: 缺少或损坏 %s" % SEASONAL_PATH)
		return
	var data: Dictionary = parsed
	_season_length = maxi(1, int(data.get("_meta", {}).get("season_length_days", data.get("season_length_days", DEFAULT_SEASON_LENGTH))))
	var order_variant: Variant = data.get("_meta", {}).get("season_order", [])
	if typeof(order_variant) == TYPE_ARRAY and not (order_variant as Array).is_empty():
		_season_order.clear()
		for season in order_variant:
			_season_order.append(str(season))
	var factors: Variant = data.get("factors", {})
	if typeof(factors) == TYPE_DICTIONARY:
		_seasonal = (factors as Dictionary).duplicate(true)

func _load_events() -> void:
	_event_defs.clear()
	var parsed: Variant = _read_json(EVENTS_PATH)
	if parsed == null:
		push_warning("DynamicMarketSystem: 缺少或损坏 %s" % EVENTS_PATH)
		return
	var raw_list: Array = []
	if typeof(parsed) == TYPE_ARRAY:
		raw_list = parsed
	elif typeof(parsed) == TYPE_DICTIONARY:
		var events_variant: Variant = (parsed as Dictionary).get("events", [])
		if typeof(events_variant) == TYPE_ARRAY:
			raw_list = events_variant
	for raw in raw_list:
		if typeof(raw) != TYPE_DICTIONARY:
			continue
		var def: Dictionary = raw
		if str(def.get("id", "")).is_empty():
			continue
		_event_defs.append(def.duplicate(true))

func _read_json(path: String) -> Variant:
	if not FileAccess.file_exists(path):
		return null
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null:
		return null
	return JSON.parse_string(file.get_as_text())

# ── 对外 API ───────────────────────────────────────────
## 返回该物品在指定地区的动态价格因子（含时令与事件叠加，已夹在 0.6..1.6）。
func get_price_factor(region_id: String, item_id: String, item_type: String) -> float:
	var category := _item_category(item_id, item_type)
	var factor := 1.0
	factor *= _seasonal_factor(category, _season_for_day(_current_day()))
	for entry in _active:
		var def := _event_def(str(entry.get("id", "")))
		if def.is_empty():
			continue
		if _event_affects(def, item_id, item_type, category):
			factor *= float(def.get("magnitude", 1.0))
	return clampf(factor, FACTOR_MIN, FACTOR_MAX)

## 返回该物品价格浮动的简短缘由，如 "时令·夏、瘟疫"；无浮动返回空串。
func get_factor_reason(region_id: String, item_id: String, item_type: String) -> String:
	var category := _item_category(item_id, item_type)
	var season := _season_for_day(_current_day())
	var parts: Array[String] = []
	var seasonal_factor := _seasonal_factor(category, season)
	if not category.is_empty() and absf(seasonal_factor - 1.0) >= 0.005:
		parts.append("时令·%s" % str(SEASON_LABELS.get(season, season)))
	for entry in _active:
		var def := _event_def(str(entry.get("id", "")))
		if def.is_empty():
			continue
		if _event_affects(def, item_id, item_type, category):
			parts.append(str(def.get("name", def.get("id", ""))))
	return "、".join(parts)

## 每日推进：过期旧事件，按确定性掷骰触发新事件（同一天重复调用不会重复触发）。
func tick_daily(day: int) -> void:
	if day <= 0:
		return
	_expire_events(day)
	if day <= _last_day:
		_last_day = maxi(_last_day, day)
		return
	_roll_events(day)
	_last_day = day

## 返回当前活跃事件（含名称/倍率/起止日/影响范围）。
func get_active_events() -> Array:
	var result: Array = []
	for entry in _active:
		var id := str(entry.get("id", ""))
		var def := _event_def(id)
		if def.is_empty():
			continue
		result.append({
			"id": id,
			"name": str(def.get("name", id)),
			"magnitude": float(def.get("magnitude", 1.0)),
			"start_day": int(entry.get("start_day", 0)),
			"end_day": int(entry.get("end_day", 0)),
			"affects_types": (def.get("affects_types", []) as Array).duplicate(),
			"affects_items": (def.get("affects_items", []) as Array).duplicate(),
			"affects_categories": (def.get("affects_categories", []) as Array).duplicate()
		})
	return result

func save_state() -> Dictionary:
	return {
		"active_events": _active.duplicate(true),
		"last_day": _last_day
	}

func load_state(data: Dictionary) -> void:
	if data.is_empty():
		return
	_active.clear()
	_last_day = int(data.get("last_day", _last_day))
	var events_variant: Variant = data.get("active_events", [])
	if typeof(events_variant) != TYPE_ARRAY:
		return
	for raw in (events_variant as Array):
		if typeof(raw) != TYPE_DICTIONARY:
			continue
		var entry: Dictionary = raw
		var id := str(entry.get("id", ""))
		if id.is_empty() or _event_def(id).is_empty():
			continue
		_active.append({
			"id": id,
			"start_day": int(entry.get("start_day", 0)),
			"end_day": int(entry.get("end_day", 0))
		})

# ── 事件滚动与过期 ─────────────────────────────────────
func _expire_events(day: int) -> void:
	var kept: Array[Dictionary] = []
	for entry in _active:
		if int(entry.get("end_day", 0)) >= day:
			kept.append(entry)
	_active = kept

func _roll_events(day: int) -> void:
	if _active.size() >= MAX_ACTIVE_EVENTS:
		return
	for def in _event_defs:
		if _active.size() >= MAX_ACTIVE_EVENTS:
			break
		var id := str(def.get("id", ""))
		if id.is_empty() or _is_active(id):
			continue
		if _roll01(id, day) < TRIGGER_CHANCE:
			_start_event(def, day)

func _start_event(def: Dictionary, day: int) -> void:
	var duration := maxi(1, int(def.get("duration_days", 5)))
	_active.append({
		"id": str(def.get("id", "")),
		"start_day": day,
		"end_day": day + duration - 1
	})

func _is_active(id: String) -> bool:
	for entry in _active:
		if str(entry.get("id", "")) == id:
			return true
	return false

func _event_def(id: String) -> Dictionary:
	for def in _event_defs:
		if str(def.get("id", "")) == id:
			return def
	return {}

## 确定性伪随机：同一 (事件, 日期) 结果稳定，便于存读档一致。
func _roll01(id: String, day: int) -> float:
	var mixed: int = (day * 73856093) ^ (id.hash() * 19349663) ^ 0x5bf03635
	return float(absi(mixed % 10000)) / 10000.0

# ── 事件匹配 ───────────────────────────────────────────
func _event_affects(def: Dictionary, item_id: String, item_type: String, category: String) -> bool:
	var types: Array = def.get("affects_types", [])
	if item_type in types:
		return true
	var items: Array = def.get("affects_items", [])
	if item_id in items:
		return true
	if not category.is_empty():
		var categories: Array = def.get("affects_categories", [])
		if category in categories:
			return true
	return false

# ── 季节与品类 ─────────────────────────────────────────
func _current_day() -> int:
	var state_node := get_node_or_null("/root/GameState")
	if state_node != null:
		return maxi(1, int(state_node.get("day")))
	return maxi(1, _last_day)

func _season_for_day(day: int) -> String:
	if _season_order.is_empty():
		return "spring"
	var index := int((maxi(1, day) - 1) / _season_length) % _season_order.size()
	return str(_season_order[index])

func _seasonal_factor(category: String, season: String) -> float:
	if category.is_empty():
		return 1.0
	var entry: Variant = _seasonal.get(category, {})
	if typeof(entry) != TYPE_DICTIONARY:
		return 1.0
	return float((entry as Dictionary).get(season, 1.0))

func _item_category(item_id: String, item_type: String) -> String:
	match item_type:
		"weapon":
			return "weapon"
		"armor", "accessory":
			return "armor"
		"material":
			return "material"
		"treasure":
			return "treasure"
		"consumable":
			return _consumable_category(item_id)
	return ""

func _consumable_category(item_id: String) -> String:
	var probe := item_id
	var gd := get_node_or_null("/root/GameData")
	if gd != null and gd.has_method("get_item"):
		var item: Dictionary = gd.call("get_item", item_id)
		var item_name := str(item.get("name", ""))
		if not item_name.is_empty():
			probe = item_name
	for keyword in MEDICINE_KEYWORDS:
		if probe.contains(str(keyword)):
			return "medicine"
	return "food"
