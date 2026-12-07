extends Control

# 战斗战报：最近 N 条日志逐行淡入上浮，被挤掉的行淡出

const MAX_LINES := 5
const EXPANDED_LINES := 8
const LINE_LIFE := 1.4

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
	if _lines.is_empty():
		draw_string(ThemeDB.fallback_font, Vector2(6.0, 26.0), "静待先手……",
			HORIZONTAL_ALIGNMENT_LEFT, size.x - 12.0, font_size,
			Color(0.80, 0.75, 0.64, 0.55))
		return
	var line_height := float(font_size) + 7.0
	var count := _lines.size()
	var hover := 2.0
	for i in range(count):
		var item: Dictionary = _lines[i]
		var age := float(item.get("age", 0.0))
		var t := clampf(age / 0.22, 0.0, 1.0)
		var alpha := t * (0.68 + 0.32 * (float(i + 1) / float(count)))
		var slide := (1.0 - t) * 8.0
		var text := str(item.get("text", ""))
		var y := hover + line_height * float(i) + line_height * 0.72 + slide
		var color := Color(0.92, 0.87, 0.76, alpha)
		if i == count - 1:
			color = Color(1.0, 0.94, 0.80, alpha)
			# 最新一行墨线
			draw_line(Vector2(2.0, y - float(font_size) * 0.78),
				Vector2(size.x - 6.0, y - float(font_size) * 0.78),
				Color(0.86, 0.62, 0.30, 0.22 * t), 1.0)
		# 行首小墨点
		draw_circle(Vector2(5.0, y - float(font_size) * 0.34), 2.2,
			Color(0.95, 0.72, 0.38, 0.55 * t))
		draw_string(ThemeDB.fallback_font, Vector2(14.0, y + 1.0), text,
			HORIZONTAL_ALIGNMENT_LEFT, size.x - 18.0, font_size,
			Color(0.02, 0.014, 0.008, 0.70 * alpha))
		draw_string(ThemeDB.fallback_font, Vector2(14.0, y), text,
			HORIZONTAL_ALIGNMENT_LEFT, size.x - 18.0, font_size, color)
