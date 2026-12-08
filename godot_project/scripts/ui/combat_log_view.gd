extends Control

# 战斗战报：固定 5 行槽位的滚动日志（新行淡入上浮，旧行被顶掉）
# 空槽保留淡痕，避免整块区域「只剩一行字」的空洞感。

const MAX_LINES := 5
const EXPANDED_LINES := 8
const LINE_LIFE := 1.4
const LINE_HEIGHT := 20.0
const GUTTER := 20.0
const SLOT_MARKERS := ["壹", "贰", "叁", "肆", "伍", "陆", "柒", "捌"]

var max_lines := MAX_LINES
var font_size := 15
var _lines: Array[Dictionary] = []
var _expanded := false


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_process(true)


func set_lines(lines: Array) -> void:
	var incoming: Array[String] = []
	for line in lines:
		incoming.append(str(line))
	# 保留上一轮已有的行，新的行从 0 龄开始
	var rebuilt: Array[Dictionary] = []
	for line in incoming:
		var found := false
		for item in _lines:
			if str(item.get("text", "")) == line:
				rebuilt.append(item)
				found = true
				break
		if not found:
			rebuilt.append({"text": line, "age": 0.0})
	if rebuilt.size() > max_lines:
		rebuilt = rebuilt.slice(rebuilt.size() - max_lines)
	_lines = rebuilt
	queue_redraw()


func toggle_expanded() -> bool:
	_expanded = not _expanded
	max_lines = EXPANDED_LINES if _expanded else MAX_LINES
	if _lines.size() > max_lines:
		_lines = _lines.slice(_lines.size() - max_lines)
	queue_redraw()
	return _expanded


func is_expanded() -> bool:
	return _expanded


func clear_lines() -> void:
	_lines.clear()
	queue_redraw()


func _process(delta: float) -> void:
	if _lines.is_empty():
		return
	for item in _lines:
		item["age"] = float(item.get("age", 0.0)) + delta
	queue_redraw()


func _draw() -> void:
	var slot_count := EXPANDED_LINES if _expanded else MAX_LINES
	var usable := maxf(1.0, size.x - 8.0)
	var rows_top := 4.0
	var rows_height := LINE_HEIGHT * float(slot_count)
	# 竖排间隙线：把区域填满，视觉上像一张战报格纸
	draw_line(Vector2(GUTTER + 2.0, rows_top + 2.0), Vector2(GUTTER + 2.0, rows_top + rows_height - 4.0),
		Color(0.86, 0.66, 0.36, 0.16), 1.0)
	for i in range(slot_count):
		var top := rows_top + LINE_HEIGHT * float(i)
		if i % 2 == 0:
			draw_rect(Rect2(Vector2(GUTTER + 4.0, top + 1.0), Vector2(usable - GUTTER - 6.0, LINE_HEIGHT - 3.0)),
				Color(0.96, 0.86, 0.66, 0.022), true)
		draw_line(Vector2(GUTTER + 4.0, top + LINE_HEIGHT - 3.0), Vector2(size.x - 6.0, top + LINE_HEIGHT - 3.0),
			Color(0.86, 0.66, 0.36, 0.075), 1.0)

	if _lines.is_empty():
		_draw_empty_state(rows_top)
		return

	var count := _lines.size()
	var start_slot := slot_count - count
	for i in range(count):
		var item: Dictionary = _lines[i]
		var slot := start_slot + i
		var age := float(item.get("age", 0.0))
		var t := clampf(age / 0.22, 0.0, 1.0)
		var is_latest := i == count - 1
		var alpha := t * (0.60 + 0.40 * (float(i + 1) / float(count)))
		var slide := (1.0 - t) * 7.0
		var text := str(item.get("text", ""))
		var row_top := rows_top + LINE_HEIGHT * float(slot)
		var baseline := row_top + LINE_HEIGHT * 0.74 + slide
		var color := Color(0.90, 0.85, 0.73, alpha)
		if is_latest:
			color = Color(1.0, 0.95, 0.82, alpha)
			# 最新一行：暖光底 + 上缘墨线，把视线钉在最新的战况上
			draw_rect(Rect2(Vector2(GUTTER + 4.0, row_top + 1.0), Vector2(usable - GUTTER - 6.0, LINE_HEIGHT - 3.0)),
				Color(0.98, 0.78, 0.42, 0.055 * t), true)
			draw_line(Vector2(GUTTER + 4.0, row_top + 1.0), Vector2(size.x - 6.0, row_top + 1.0),
				Color(0.92, 0.68, 0.32, 0.20 * t), 1.0)
		# 行首菱形标记
		var mark_center := Vector2(10.0, row_top + LINE_HEIGHT * 0.52 + slide)
		var mark_size := 3.0 if is_latest else 2.2
		draw_polygon(PackedVector2Array([
			mark_center + Vector2(0.0, -mark_size),
			mark_center + Vector2(mark_size, 0.0),
			mark_center + Vector2(0.0, mark_size),
			mark_center + Vector2(-mark_size, 0.0)
		]), PackedColorArray([
			Color(1.0, 0.80, 0.44, 0.85 * t),
			Color(1.0, 0.80, 0.44, 0.85 * t),
			Color(0.72, 0.50, 0.24, 0.70 * t),
			Color(0.72, 0.50, 0.24, 0.70 * t)
		]))
		draw_string(UiTheme.ui_font(), Vector2(GUTTER + 6.0, baseline + 1.0), text,
			HORIZONTAL_ALIGNMENT_LEFT, usable - GUTTER - 10.0, font_size,
			Color(0.02, 0.014, 0.008, 0.72 * alpha))
		draw_string(UiTheme.ui_font(), Vector2(GUTTER + 6.0, baseline), text,
			HORIZONTAL_ALIGNMENT_LEFT, usable - GUTTER - 10.0, font_size, color)

	# 空白槽：留一行淡痕和序号，让「还没打完」也像一张战报
	for i in range(start_slot):
		var row_top := rows_top + LINE_HEIGHT * float(i)
		# 空槽：只在行首留一枚空心小菱形，像战报上的待填栏位
		var center := Vector2(10.0, row_top + LINE_HEIGHT * 0.52)
		var ring := PackedVector2Array([
			center + Vector2(0.0, -2.6),
			center + Vector2(2.6, 0.0),
			center + Vector2(0.0, 2.6),
			center + Vector2(-2.6, 0.0),
			center + Vector2(0.0, -2.6)
		])
		draw_polyline(ring, Color(0.80, 0.68, 0.46, 0.20), 1.0)
		var dash_start := GUTTER + 8.0
		var dash_len := minf(64.0, usable - GUTTER - 16.0)
		draw_line(Vector2(dash_start, row_top + LINE_HEIGHT * 0.55), Vector2(dash_start + dash_len, row_top + LINE_HEIGHT * 0.55),
			Color(0.90, 0.82, 0.64, 0.10), 1.0)


func _draw_empty_state(rows_top: float) -> void:
	# 空战报：给一句留白式的引子 + 呼吸点，别让整块区域死掉
	var pulse := 0.5 + 0.5 * sin(float(Time.get_ticks_msec()) * 0.0022)
	draw_string(UiTheme.ui_font(), Vector2(GUTTER + 6.0, rows_top + LINE_HEIGHT * 0.78), "静待先手 · 风未起",
		HORIZONTAL_ALIGNMENT_LEFT, size.x - GUTTER - 12.0, font_size,
		Color(0.86, 0.79, 0.62, 0.46 + pulse * 0.10))
	for i in range(MAX_LINES - 1):
		var row_top := rows_top + LINE_HEIGHT * float(i + 1)
		var dash_start := GUTTER + 6.0
		var dash_len := minf(52.0 + float(i) * 10.0, size.x - GUTTER - 18.0)
		draw_line(Vector2(dash_start, row_top + LINE_HEIGHT * 0.55), Vector2(dash_start + dash_len, row_top + LINE_HEIGHT * 0.55),
			Color(0.90, 0.82, 0.64, 0.085), 1.0)
