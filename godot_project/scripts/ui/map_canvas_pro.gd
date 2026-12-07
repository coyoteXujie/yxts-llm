extends Control
## 江湖舆图绘制层（panel-polish 新建，仅供 world_map_panel 使用）
## 相比旧的 region_map_canvas：补齐区域节点、图标、危险等级、"你在此处"、悬停高亮与图例。

signal region_clicked(region_id: String)

const UI_ART := preload("res://scripts/ui/ui_art.gd")
const PK := preload("res://scripts/ui/panel_kit.gd")

var selected_region_id := ""
var route_plan: Dictionary = {}
var backdrop_texture: Texture2D
var marker_npc: Texture2D
var marker_quest: Texture2D
var marker_target: Texture2D

var _hover_region_id := ""
var _hover_pos := Vector2.ZERO
var _pulse := 0.0

const TYPE_COLORS := {
	"city": Color(0.898, 0.741, 0.478),
	"town": Color(0.760, 0.647, 0.435),
	"sect": Color(0.596, 0.760, 0.588),
	"wild": Color(0.512, 0.612, 0.435)
}

const TYPE_GLYPHS := {
	"city": "城",
	"town": "镇",
	"sect": "派",
	"wild": "野"
}

func _ready() -> void:
	custom_minimum_size = Vector2(660, 380)
	mouse_filter = Control.MOUSE_FILTER_STOP
	backdrop_texture = UI_ART.load_texture(UI_ART.WORLD_MAP_BACKDROP)
	marker_npc = GameData.load_texture("res://assets/ui/marker_npc.png")
	marker_quest = GameData.load_texture("res://assets/ui/marker_quest.png")
	marker_target = GameData.load_texture("res://assets/ui/marker_target.png")

func _process(delta: float) -> void:
	if not is_visible_in_tree():
		return
	_pulse = fmod(_pulse + delta * 1.6, TAU)
	queue_redraw()

func set_selected_region(region_id: String) -> void:
	selected_region_id = region_id
	queue_redraw()

## 由左侧列表悬停联动使用
func set_hover_region(region_id: String) -> void:
	_hover_region_id = region_id
	queue_redraw()

func set_route_plan(plan: Dictionary) -> void:
	route_plan = plan.duplicate(true)
	queue_redraw()

func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and event.pressed:
		var region_id := _region_id_at_point(event.position)
		if region_id.is_empty():
			return
		set_selected_region(region_id)
		region_clicked.emit(region_id)
		accept_event()
		return
	if event is InputEventMouseMotion:
		_hover_pos = event.position
		var hovered := _region_id_at_point(event.position)
		if hovered != _hover_region_id:
			_hover_region_id = hovered
		mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND if not hovered.is_empty() else Control.CURSOR_ARROW
		queue_redraw()

func _notification(what: int) -> void:
	if what == NOTIFICATION_MOUSE_EXIT:
		_hover_region_id = ""
		queue_redraw()

# ════════════════════════════════════════════════════════
# 绘制
# ════════════════════════════════════════════════════════
func _draw() -> void:
	var canvas := Rect2(Vector2.ZERO, size)
	_draw_backdrop(canvas)

	for region in GameData.get_regions():
		_draw_region_area(region, canvas)

	for region in GameData.get_regions():
		_draw_region_node(region, canvas)

	_draw_route_overlay(canvas)
	_draw_npc_markers(canvas)
	_draw_quest_markers(canvas)
	_draw_current_region(canvas)
	_draw_target_region(canvas)
	_draw_hover_tooltip(canvas)
	_draw_legend(canvas)
	_draw_compass(canvas)
	draw_rect(canvas, Color(0.760, 0.647, 0.435, 0.55), false, 1.0)

func _draw_backdrop(canvas: Rect2) -> void:
	if backdrop_texture != null:
		draw_texture_rect(backdrop_texture, canvas, false, Color(0.98, 0.95, 0.88, 0.92))
	else:
		draw_rect(canvas, Color(0.090, 0.082, 0.062, 0.98), true)
	# 压暗 + 四周内阴影，让金色节点更跳
	draw_rect(canvas, Color(0.048, 0.040, 0.028, 0.50), true)
	draw_rect(canvas, Color(0.130, 0.100, 0.055, 0.34), true)
	var edge := 26.0
	for i in 6:
		var t := float(i) / 6.0
		var alpha := 0.05 * (1.0 - t)
		var inset := edge * t
		draw_rect(Rect2(inset, inset, canvas.size.x - inset * 2, canvas.size.y - inset * 2), Color(0.02, 0.016, 0.01, alpha), false, edge * (1.0 - t) * 0.5 + 1.0)

func _draw_region_area(region: Dictionary, canvas: Rect2) -> void:
	var region_id := str(region.get("id", ""))
	var rect := _scaled_rect(region, canvas)
	var discovered := GameState.is_region_discovered(region_id)
	var region_type := str(region.get("type", "wild"))
	var base: Color = TYPE_COLORS.get(region_type, TYPE_COLORS["wild"])
	var danger := int(region.get("danger", 1))

	var fill := Color(base.r, base.g, base.b, 0.20 if discovered else 0.05)
	if discovered and region_type == "wild" and danger >= 4:
		fill = Color(0.70, 0.28, 0.20, 0.20)
	draw_rect(rect, fill, true)

	var border := Color(base.r, base.g, base.b, 0.42 if discovered else 0.12)
	if discovered and region_type == "wild" and danger >= 4:
		border = Color(0.86, 0.40, 0.28, 0.45)
	draw_rect(rect, border, false, 1.0)

	if region_id == _hover_region_id and region_id != selected_region_id:
		draw_rect(rect, Color(0.98, 0.86, 0.58, 0.35), false, 1.5)
	if region_id == selected_region_id:
		var quads := PK.GOLD_BRIGHT
		draw_rect(rect.grow(2.0), Color(quads.r, quads.g, quads.b, 0.30), false, 4.0)
		draw_rect(rect.grow(1.0), Color(quads.r, quads.g, quads.b, 0.95), false, 1.5)

func _draw_region_node(region: Dictionary, canvas: Rect2) -> void:
	var region_id := str(region.get("id", ""))
	var discovered := GameState.is_region_discovered(region_id)
	if not discovered:
		return
	var region_type := str(region.get("type", "wild"))
	var base: Color = TYPE_COLORS.get(region_type, TYPE_COLORS["wild"])
	var center := _scaled_region_center(region, canvas)
	var danger := int(region.get("danger", 1))
	var is_current := region_id == str(GameState.current_region_id)

	var radius := 9.0
	if region_type == "city":
		radius = 10.0
	elif region_type == "wild":
		radius = 5.0

	# 阴影 + 节点
	draw_circle(center + Vector2(0, 1.5), radius + 2.0, Color(0.02, 0.015, 0.01, 0.55))
	if region_type == "wild":
		var pts := PackedVector2Array([
			center + Vector2(0, -radius),
			center + Vector2(radius, 0),
			center + Vector2(0, radius),
			center + Vector2(-radius, 0)
		])
		draw_colored_polygon(pts, Color(base.r, base.g, base.b, 0.85))
	else:
		draw_circle(center, radius, Color(0.086, 0.070, 0.048, 0.96))
		draw_arc(center, radius, 0.0, TAU, 24, Color(base.r, base.g, base.b, 0.95), 2.0)

	# 类型字
	var glyph: String = TYPE_GLYPHS.get(region_type, "野")
	var font := get_theme_default_font()
	if region_type != "wild":
		var glyph_size := 10 if glyph.length() > 0 else 10
		var text_size := font.get_string_size(glyph, HORIZONTAL_ALIGNMENT_LEFT, -1, glyph_size)
		draw_string(font, center - Vector2(text_size.x * 0.5, -text_size.y * 0.28), glyph, HORIZONTAL_ALIGNMENT_LEFT, -1, glyph_size, Color(base.r + 0.12, base.g + 0.12, base.b + 0.12, 0.98))

	# 危险点（右上角）
	if danger >= 3:
		var dot_count := 1 if danger == 3 else 2
		for i in dot_count:
			draw_circle(center + Vector2(radius + 4.0 + i * 5.0, -radius + 1.0), 1.8, Color(0.90, 0.36, 0.26, 0.92))

	# 名称
	if region_type != "wild" or is_current:
		var name := str(region.get("name", region_id))
		if name.length() > 6:
			name = name.substr(0, 6)
		var name_size := 11
		var width := font.get_string_size(name, HORIZONTAL_ALIGNMENT_LEFT, -1, name_size).x
		var pos := center + Vector2(-width * 0.5, radius + 13.0)
		draw_string(font, pos + Vector2(1, 1), name, HORIZONTAL_ALIGNMENT_LEFT, -1, name_size, Color(0.02, 0.015, 0.01, 0.80))
		draw_string(font, pos, name, HORIZONTAL_ALIGNMENT_LEFT, -1, name_size, Color(0.94, 0.86, 0.66, 0.95))

func _draw_current_region(canvas: Rect2) -> void:
	var region := GameData.get_region(str(GameState.current_region_id))
	if region.is_empty():
		return
	var center := _scaled_region_center(region, canvas)
	var font := get_theme_default_font()

	# 呼吸双环
	var breathe := 0.5 + 0.5 * sin(_pulse)
	draw_arc(center, 14.0 + breathe * 5.0, 0.0, TAU, 32, Color(0.98, 0.86, 0.58, 0.55 - breathe * 0.25), 2.0)
	draw_arc(center, 15.0, 0.0, TAU, 32, Color(0.98, 0.86, 0.58, 0.80), 1.5)

	# 标签
	var text := "你在此处"
	var text_size := 12
	var width := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, text_size).x
	var label_pos := center + Vector2(-width * 0.5, -27.0)
	var bg := Rect2(label_pos + Vector2(-6, -13), Vector2(width + 12, 18))
	draw_rect(bg, Color(0.075, 0.062, 0.044, 0.90), true)
	draw_rect(bg, Color(0.98, 0.86, 0.58, 0.55), false, 1.0)
	draw_string(font, label_pos, text, HORIZONTAL_ALIGNMENT_LEFT, -1, text_size, Color(0.99, 0.90, 0.66, 0.98))

func _draw_target_region(canvas: Rect2) -> void:
	var target_id := str(GameState.map_target_region_id)
	if target_id.is_empty():
		return
	var region := GameData.get_region(target_id)
	if region.is_empty() or not GameState.is_region_discovered(target_id):
		return
	var center := _scaled_region_center(region, canvas)
	var font := get_theme_default_font()

	# 旗标
	var pole_top := center + Vector2(12, -20)
	draw_line(pole_top, center + Vector2(12, 2), Color(0.98, 0.86, 0.58, 0.95), 1.6)
	var flag := PackedVector2Array([pole_top, pole_top + Vector2(13, 4), pole_top + Vector2(0, 9)])
	draw_colored_polygon(flag, Color(0.86, 0.42, 0.28, 0.95))

	# 从当前位置到目的地的虚线
	var current := GameData.get_region(str(GameState.current_region_id))
	if not current.is_empty() and target_id != str(GameState.current_region_id):
		var a := _scaled_region_center(current, canvas)
		var dash := 6.0
		var gap := 5.0
		var total := a.distance_to(center)
		if total > 1.0:
			var dir := (center - a) / total
			var traveled := 0.0
			while traveled < total:
				var seg_end: float = min(traveled + dash, total)
				draw_line(a + dir * traveled, a + dir * seg_end, Color(0.98, 0.80, 0.42, 0.55), 1.5, true)
				traveled = seg_end + gap

	var name := str(region.get("name", target_id))
	var width := font.get_string_size(name, HORIZONTAL_ALIGNMENT_LEFT, -1, 11).x
	draw_string(font, center + Vector2(20, -14) - Vector2(0, 0), name, HORIZONTAL_ALIGNMENT_LEFT, -1, 11, Color(0.98, 0.84, 0.52, 0.95))

func _draw_hover_tooltip(canvas: Rect2) -> void:
	if _hover_region_id.is_empty() or _hover_region_id == selected_region_id:
		return
	var region := GameData.get_region(_hover_region_id)
	if region.is_empty():
		return
	var discovered := GameState.is_region_discovered(_hover_region_id)
	var text := "未知之地" if not discovered else "%s · %s · %s" % [
		str(region.get("name", _hover_region_id)),
		_type_name(str(region.get("type", "wild"))),
		PK.danger_name(int(region.get("danger", 1)))
	]
	var font := get_theme_default_font()
	var width := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, 12).x
	var pos := _hover_pos + Vector2(14, 14)
	pos.x = min(pos.x, size.x - width - 18)
	pos.y = min(pos.y, size.y - 26)
	var bg := Rect2(pos + Vector2(-6, -13), Vector2(width + 12, 20))
	draw_rect(bg, Color(0.075, 0.062, 0.044, 0.94), true)
	draw_rect(bg, Color(0.76, 0.65, 0.44, 0.60), false, 1.0)
	draw_string(font, pos, text, HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color(0.95, 0.88, 0.70))

func _draw_legend(canvas: Rect2) -> void:
	var entries := [
		{"color": TYPE_COLORS["city"], "label": "城池"},
		{"color": TYPE_COLORS["town"], "label": "小镇"},
		{"color": TYPE_COLORS["sect"], "label": "门派"},
		{"color": TYPE_COLORS["wild"], "label": "荒野"},
		{"color": Color(0.98, 0.86, 0.58), "label": "你在此处"},
		{"color": Color(0.86, 0.42, 0.28), "label": "目的地"}
	]
	var font := get_theme_default_font()
	var strip_h := 22.0
	var strip := Rect2(Vector2(0, canvas.size.y - strip_h), Vector2(canvas.size.x, strip_h))
	draw_rect(strip, Color(0.055, 0.046, 0.032, 0.86), true)
	draw_line(Vector2(0, canvas.size.y - strip_h), Vector2(canvas.size.x, canvas.size.y - strip_h), Color(0.76, 0.65, 0.44, 0.45), 1.0)
	var x := 12.0
	for entry in entries:
		var color: Color = entry["color"]
		draw_circle(Vector2(x + 4, canvas.size.y - strip_h * 0.5), 3.4, Color(color.r, color.g, color.b, 0.95))
		var label_text := str(entry["label"])
		draw_string(font, Vector2(x + 12, canvas.size.y - 7), label_text, HORIZONTAL_ALIGNMENT_LEFT, -1, 11, Color(0.88, 0.81, 0.66))
		x += 12 + font.get_string_size(label_text, HORIZONTAL_ALIGNMENT_LEFT, -1, 11).x + 14

func _draw_compass(canvas: Rect2) -> void:
	var center := Vector2(canvas.size.x - 28, 28)
	draw_arc(center, 15.0, 0.0, TAU, 28, Color(0.76, 0.65, 0.44, 0.55), 1.2)
	var tip := center + Vector2(0, -11)
	draw_colored_polygon(PackedVector2Array([tip, center + Vector2(4, 4), center + Vector2(-4, 4)]), Color(0.98, 0.86, 0.58, 0.85))
	var font := get_theme_default_font()
	draw_string(font, center + Vector2(-4, -16), "北", HORIZONTAL_ALIGNMENT_LEFT, -1, 10, Color(0.94, 0.86, 0.66, 0.9))

# ════════════════════════════════════════════════════════
# 路线与标记
# ════════════════════════════════════════════════════════
func _draw_route_overlay(canvas: Rect2) -> void:
	var route: Array = route_plan.get("route", [])
	if route.size() < 2:
		return
	var points: Array[Vector2] = []
	for region_id_value in route:
		var region_id := str(region_id_value)
		var region := GameData.get_region(region_id)
		if region.is_empty():
			continue
		points.append(_scaled_region_center(region, canvas))
	if points.size() < 2:
		return
	var risk_level := int(route_plan.get("risk_level", 1))
	var route_color := _route_color(risk_level)
	for index in range(points.size() - 1):
		var a := points[index]
		var b := points[index + 1]
		draw_line(a + Vector2(0, 2), b + Vector2(0, 2), Color(0.02, 0.015, 0.01, 0.55), 7.0, true)
		draw_line(a, b, Color(route_color.r, route_color.g, route_color.b, 0.30), 7.0, true)
		draw_line(a, b, route_color, 2.5, true)
	for index in points.size():
		var radius := 5.0 if index == 0 or index == points.size() - 1 else 3.4
		draw_circle(points[index], radius + 2.0, Color(0.02, 0.015, 0.01, 0.62))
		draw_circle(points[index], radius, route_color)
	var mid_point := points[int(points.size() / 2)]
	var label := "%s %.1f时辰 %d两" % [
		str(route_plan.get("risk_label", "")),
		float(route_plan.get("hours", 0.0)),
		int(route_plan.get("fare", 0))
	]
	var font := get_theme_default_font()
	var width := font.get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1, 11).x
	var bg := Rect2(mid_point + Vector2(6, -22), Vector2(width + 10, 18))
	draw_rect(bg, Color(0.075, 0.062, 0.044, 0.92), true)
	draw_rect(bg, Color(route_color.r, route_color.g, route_color.b, 0.55), false, 1.0)
	draw_string(font, mid_point + Vector2(11, -8), label, HORIZONTAL_ALIGNMENT_LEFT, -1, 11, Color(0.98, 0.92, 0.74))

func _draw_npc_markers(canvas: Rect2) -> void:
	for npc in GameData.get_npcs():
		var tile := Vector2i(int(npc.get("pos_x", -1)), int(npc.get("pos_y", -1)))
		if not _tile_region_discovered(tile):
			continue
		var pos := _scaled_tile(tile, canvas)
		var important := bool(npc.get("has_quests", false)) or bool(npc.get("is_master", false))
		if important:
			_draw_marker_texture(marker_npc, pos, 14.0, Color(1, 1, 1, 0.90))
		else:
			draw_circle(pos, 2.0, Color(0.82, 0.78, 0.62, 0.45))

func _draw_quest_markers(canvas: Rect2) -> void:
	for target_value in GameState.get_active_quest_target_entries():
		if typeof(target_value) != TYPE_DICTIONARY:
			continue
		var target: Dictionary = target_value
		var region_id := str(target.get("region_id", ""))
		if region_id.is_empty() or not GameState.is_region_discovered(region_id):
			continue
		var tile: Vector2i = target.get("tile", Vector2i(-1, -1))
		_draw_marker_texture(marker_target, _scaled_tile(tile, canvas), 17.0, Color(1, 1, 1, 0.95))

	for quest in GameData.get_available_quests():
		var giver := str(quest.get("giver", ""))
		if giver.is_empty() or GameState.completed_quests.has(str(quest.get("id", ""))) or GameState.active_quests.has(str(quest.get("id", ""))):
			continue
		var npc := GameData.get_npc_by_name(giver)
		if npc.is_empty():
			continue
		var tile := Vector2i(int(npc.get("pos_x", -1)), int(npc.get("pos_y", -1)))
		if not _tile_region_discovered(tile):
			continue
		var pos := _scaled_tile(tile, canvas)
		_draw_marker_texture(marker_quest, pos + Vector2(5, -5), 14.0, Color(1, 1, 1, 0.92))

func _draw_marker_texture(texture: Texture2D, pos: Vector2, size_px: float, tint: Color) -> void:
	if texture == null:
		draw_circle(pos, size_px * 0.30, tint)
		return
	var rect := Rect2(pos - Vector2(size_px * 0.5, size_px * 0.5), Vector2(size_px, size_px))
	draw_texture_rect(texture, rect, false, tint)

# ════════════════════════════════════════════════════════
# 工具
# ════════════════════════════════════════════════════════
func _scaled_tile(tile: Vector2i, canvas: Rect2) -> Vector2:
	var scale := Vector2(canvas.size.x / float(GameData.MAP_WIDTH), canvas.size.y / float(GameData.MAP_HEIGHT))
	return Vector2((float(tile.x) + 0.5) * scale.x, (float(tile.y) + 0.5) * scale.y)

func _region_id_at_point(point: Vector2) -> String:
	if size.x <= 0.0 or size.y <= 0.0:
		return ""
	var tile := Vector2i(
		clampi(floori(point.x / size.x * float(GameData.MAP_WIDTH)), 0, GameData.MAP_WIDTH - 1),
		clampi(floori(point.y / size.y * float(GameData.MAP_HEIGHT)), 0, GameData.MAP_HEIGHT - 1)
	)
	var region := GameData.get_region_at_tile(tile)
	return str(region.get("id", ""))

func _tile_region_discovered(tile: Vector2i) -> bool:
	var region := GameState.get_region_for_map_tile(tile)
	if region.is_empty():
		return false
	return GameState.is_region_discovered(str(region.get("id", "")))

func _scaled_rect(region: Dictionary, canvas: Rect2) -> Rect2:
	var rect_data: Array = region.get("rect", [0, 0, 1, 1])
	var scale := Vector2(canvas.size.x / float(GameData.MAP_WIDTH), canvas.size.y / float(GameData.MAP_HEIGHT))
	return Rect2(
		Vector2(float(rect_data[0]) * scale.x, float(rect_data[1]) * scale.y),
		Vector2(max(2.0, float(rect_data[2]) * scale.x), max(2.0, float(rect_data[3]) * scale.y))
	)

func _scaled_region_center(region: Dictionary, canvas: Rect2) -> Vector2:
	var center_data: Array = region.get("center", [])
	if center_data.size() >= 2:
		return _scaled_tile(Vector2i(int(center_data[0]), int(center_data[1])), canvas)
	return _scaled_rect(region, canvas).get_center()

func _type_name(region_type: String) -> String:
	match region_type:
		"city":
			return "城池"
		"town":
			return "小镇"
		"sect":
			return "门派"
		_:
			return "荒野"

func _route_color(risk_level: int) -> Color:
	if risk_level >= 5:
		return Color(0.95, 0.20, 0.16, 0.96)
	if risk_level >= 4:
		return Color(0.95, 0.44, 0.18, 0.96)
	if risk_level >= 3:
		return Color(0.92, 0.67, 0.24, 0.96)
	if risk_level >= 2:
		return Color(0.72, 0.80, 0.42, 0.94)
	return Color(0.50, 0.78, 0.48, 0.92)
