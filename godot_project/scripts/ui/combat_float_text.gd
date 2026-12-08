extends Control

# ─────────────────────────────────────────────────────────────
# 战斗浮动文字层（伤害数字 / 闪避 / 格挡 / 暴击）
#   独立于事件计时器，保证 1.6s 内都能看到命中反馈
# ─────────────────────────────────────────────────────────────

const DEFAULT_LIFE := 1.55

var _items: Array[Dictionary] = []


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	z_index = 24
	set_process(false)


func spawn(text: String, world_pos: Vector2, color: Color,
		font_size: int = 26, life: float = DEFAULT_LIFE, rise: float = 54.0) -> void:
	if text.is_empty():
		return
	_items.append({
		"text": text,
		"pos": world_pos,
		"color": color,
		"size": font_size,
		"life": life,
		"age": 0.0,
		"rise": rise,
		"drift": randf_range(-9.0, 9.0)
	})
	set_process(true)
	queue_redraw()


func clear_all() -> void:
	_items.clear()
	set_process(false)
	queue_redraw()


func _process(delta: float) -> void:
	if _items.is_empty():
		set_process(false)
		return
	var alive: Array[Dictionary] = []
	for item in _items:
		item["age"] = float(item.get("age", 0.0)) + delta
		if float(item["age"]) < float(item["life"]):
			alive.append(item)
	_items = alive
	if _items.is_empty():
		set_process(false)
	queue_redraw()


func _draw() -> void:
	if _items.is_empty():
		return
	for item in _items:
		var life := maxf(0.001, float(item.get("life", DEFAULT_LIFE)))
		var age := float(item.get("age", 0.0))
		var t := clampf(age / life, 0.0, 1.0)
		# 先炸开再回落，最后淡出
		var pop := clampf(age / 0.10, 0.0, 1.0)
		var scale := 0.62 + pop * 0.48 - t * 0.10
		var alpha := clampf((1.0 - t) / 0.32, 0.0, 1.0)
		var ease_out := 1.0 - pow(1.0 - t, 2.4)
		var rise := ease_out * float(item.get("rise", 54.0))
		var drift := float(item.get("drift", 0.0)) * ease_out
		var pos: Vector2 = item.get("pos", Vector2.ZERO)
		var color: Color = item.get("color", Color.WHITE)
		var text := str(item.get("text", ""))
		var font_size := int(float(item.get("size", 26)) * scale)
		var width := maxf(64.0, float(text.length()) * float(font_size) * 0.78)
		var draw_pos := pos + Vector2(-width * 0.5 + drift, -rise)
		# 墨色描边（八向）+ 暖光底 + 本体，保证在深色背景上也清晰可读
		var font := UiTheme.body_font()
		var outline := 1.4 + float(font_size) / 42.0
		for dir in [Vector2(outline,0), Vector2(-outline,0), Vector2(0,outline), Vector2(0,-outline),
				Vector2(outline,outline), Vector2(-outline,outline), Vector2(outline,-outline), Vector2(-outline,-outline)]:
			draw_string(font, draw_pos + dir, text,
				HORIZONTAL_ALIGNMENT_CENTER, width, font_size,
				Color(0.03, 0.018, 0.008, 0.94 * alpha))
		# 外扩暖光：让数字在黄昏色背景上「亮起来」
		draw_string(font, draw_pos + Vector2(0.0, 2.0), text,
			HORIZONTAL_ALIGNMENT_CENTER, width, int(font_size * 1.30),
			Color(color.r, color.g, color.b, 0.26 * alpha))
		draw_string(font, draw_pos + Vector2(0.0, 1.0), text,
			HORIZONTAL_ALIGNMENT_CENTER, width, int(font_size * 1.12),
			Color(1.0, 0.95, 0.80, 0.18 * alpha))
		# 本体：语义色向暖白提亮，既保留「敌/我」区分又不会糊进黄昏底色
		var body_color := color.lerp(Color(1.0, 0.97, 0.90), 0.34)
		draw_string(font, draw_pos, text,
			HORIZONTAL_ALIGNMENT_CENTER, width, font_size,
			Color(body_color.r, body_color.g, body_color.b, alpha))
		# 顶部高光：数字上沿提亮一线，像墨未干时的反光
		draw_string(font, draw_pos + Vector2(0.0, -1.0), text,
			HORIZONTAL_ALIGNMENT_CENTER, width, font_size,
			Color(1.0, 0.97, 0.88, 0.30 * alpha))
