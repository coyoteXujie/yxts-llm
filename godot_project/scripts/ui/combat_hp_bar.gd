extends Control

# 水墨风格血条：金框 + 渐变填充 + 掉血残段 + 数值
# 兼容 ProgressBar 的 value / max_value 接口，方便面板平滑 tween

const FRAME_COLOR := Color(0.86, 0.68, 0.36, 0.82)
const FRAME_DARK := Color(0.10, 0.072, 0.045, 0.92)
const TRACK_TOP := Color(0.16, 0.10, 0.070, 0.90)
const TRACK_BOTTOM := Color(0.07, 0.045, 0.032, 0.94)

var value: float = 0.0:
	set(new_value):
		value = new_value
		if ghost < value:
			ghost = value
		queue_redraw()
var max_value: float = 1.0:
	set(new_value):
		max_value = maxf(1.0, new_value)
		queue_redraw()
var fill_color := Color(0.78, 0.20, 0.15, 1.0)
var label_text := ""
var ghost: float = 0.0
var show_label := true
var compact := false


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_process(true)


func configure(color: Color, height: float = 20.0) -> void:
	fill_color = color
	custom_minimum_size = Vector2(custom_minimum_size.x, height)


func _process(delta: float) -> void:
	if ghost > value + 0.01:
		ghost = maxf(value, ghost - max_value * delta * 0.55)
		queue_redraw()
	elif ghost < value:
		ghost = value
		queue_redraw()


func _draw() -> void:
	var rect := Rect2(Vector2.ZERO, size)
	if rect.size.x < 8.0 or rect.size.y < 6.0:
		return
	var ratio := clampf(value / maxf(1.0, max_value), 0.0, 1.0)
	var ghost_ratio := clampf(ghost / maxf(1.0, max_value), 0.0, 1.0)

	# 外阴影 + 内底
	draw_rect(Rect2(rect.position + Vector2(0.0, 1.5), rect.size), Color(0.0, 0.0, 0.0, 0.40), true)
	draw_rect(rect, TRACK_BOTTOM, true)
	var band := Rect2(rect.position + Vector2(1.0, 1.0), Vector2(rect.size.x - 2.0, rect.size.y * 0.5))
	draw_rect(band, TRACK_TOP, true)

	# 掉血残段（浅色）
	if ghost_ratio > ratio + 0.002:
		var ghost_rect := Rect2(rect.position + Vector2(1.0, 1.0),
			Vector2((rect.size.x - 2.0) * ghost_ratio, rect.size.y - 2.0))
		draw_rect(ghost_rect, Color(0.95, 0.78, 0.52, 0.42), true)

	# 主填充：三段渐变
	if ratio > 0.0:
		var inner_w := (rect.size.x - 2.0) * ratio
		var top_color := fill_color.lightened(0.32)
		var mid_color := fill_color
		var bottom_color := fill_color.darkened(0.34)
		var rows := 3
		for i in range(rows):
			var t := float(i) / float(rows)
			var color := top_color.lerp(mid_color, t * 2.0) if t < 0.5 else mid_color.lerp(bottom_color, (t - 0.5) * 2.0)
			var row_rect := Rect2(rect.position + Vector2(1.0, 1.0 + (rect.size.y - 2.0) * t),
				Vector2(inner_w, (rect.size.y - 2.0) / float(rows) + 0.6))
			draw_rect(row_rect, color, true)
		# 高光
		draw_rect(Rect2(rect.position + Vector2(1.0, 1.0), Vector2(inner_w, maxf(1.0, rect.size.y * 0.22))),
			Color(1.0, 1.0, 1.0, 0.22), true)
		# 尾部亮边
		draw_line(rect.position + Vector2(1.0 + inner_w, 1.0),
			rect.position + Vector2(1.0 + inner_w, rect.size.y - 1.0),
			Color(1.0, 0.94, 0.74, 0.55), 1.4)

	# 刻度
	for i in range(1, 4):
		var x := rect.position.x + rect.size.x * float(i) * 0.25
		draw_line(Vector2(x, rect.position.y + 1.0), Vector2(x, rect.position.y + rect.size.y - 1.0),
			Color(0.0, 0.0, 0.0, 0.28), 1.0)

	# 金框
	draw_rect(rect, FRAME_DARK, false, 2.0)
	draw_rect(Rect2(rect.position + Vector2(1.0, 1.0), rect.size - Vector2(2.0, 2.0)), FRAME_COLOR, false, 1.0)

	# 数值
	if show_label:
		var text := label_text if not label_text.is_empty() else "%d / %d" % [int(round(value)), int(round(max_value))]
		var font_size := 12 if compact else 14
		var text_width := rect.size.x - 12.0
		var baseline := rect.position.y + rect.size.y * 0.5 + float(font_size) * 0.38
		draw_string(ThemeDB.fallback_font, Vector2(rect.position.x + 6.0, baseline + 1.0), text,
			HORIZONTAL_ALIGNMENT_RIGHT, text_width, font_size, Color(0.0, 0.0, 0.0, 0.72))
		draw_string(ThemeDB.fallback_font, Vector2(rect.position.x + 6.0, baseline), text,
			HORIZONTAL_ALIGNMENT_RIGHT, text_width, font_size, Color(0.98, 0.92, 0.78, 0.96))
