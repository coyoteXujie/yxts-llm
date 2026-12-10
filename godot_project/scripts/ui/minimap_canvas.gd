extends Control
## 小地图画布
class_name MinimapCanvas

const COL_GOLD := Color(0.96, 0.83, 0.55)
const COL_GOLD_DIM := Color(0.78, 0.64, 0.38)
const COL_TEXT := Color(0.86, 0.84, 0.76)
const COL_TEXT_FAINT := Color(0.62, 0.61, 0.56)
const COL_INK := Color(0.086, 0.092, 0.075, 0.96)
const COL_SKY := Color(0.58, 0.78, 0.96)

var marker_target: Texture2D
# 当前所在地图节点（世界图 / 城镇 / 商铺内景），由 HUD 推过来。
# 站在街上时小地图不该继续画整张天下舆图 —— 那颗点会缩成米粒，
# 玩家根本读不出「我在哪条街、谁在我旁边」。
var active_map: Node = null
var player_node: Node2D = null

func set_active_map(map: Node, player: Node2D = null) -> void:
	active_map = map
	player_node = player
	queue_redraw()
var redraw_timer := 0.0
var pulse_time := 0.0

func _ready() -> void:
	custom_minimum_size = Vector2(248, 236)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	marker_target = GameData.load_texture("res://assets/ui/marker_target.png")
	EventBus.region_changed.connect(func(_region: Dictionary, _state: Dictionary) -> void: queue_redraw())
	EventBus.quests_changed.connect(queue_redraw)
	EventBus.map_target_changed.connect(func(_region_id: String) -> void: queue_redraw())

func _process(delta: float) -> void:
	pulse_time += delta
	if pulse_time > 60.0:
		pulse_time -= 60.0
	redraw_timer -= delta
	if redraw_timer <= 0.0:
		redraw_timer = 0.10
		queue_redraw()

func _draw() -> void:
	var font := get_theme_default_font()
	var header_h := 34.0
	var legend_h := 20.0

	# ── 标题行：区域名 + 探索度 ───────────────
	var region_name := GameState.current_region_name
	if region_name.is_empty():
		region_name = "未知之地"
	draw_string(font, Vector2(0, 19), region_name, HORIZONTAL_ALIGNMENT_LEFT, size.x - 42, 16, COL_GOLD)
	var exploration := GameState.get_region_exploration(GameState.current_region_id)
	draw_string(font, Vector2(size.x - 38, 19), "%d%%" % exploration, HORIZONTAL_ALIGNMENT_RIGHT, 38, 12, COL_GOLD)

	# ── 探索度细条（独立一行，不再挤在标题里）────
	var bar_w := size.x
	var bar_rect := Rect2(Vector2(0, 25), Vector2(bar_w, 3))
	draw_rect(bar_rect, Color(1.0, 0.98, 0.90, 0.10), true)
	var filled: float = clampf(float(exploration) / 100.0, 0.0, 1.0)
	if filled > 0.0:
		draw_rect(Rect2(bar_rect.position, Vector2(maxf(2.0, bar_w * filled), 3)), Color(0.86, 0.70, 0.38, 0.86), true)

	# ── 地图区域 ──────────────────────────────
	var map_rect := _fit_map_rect(Rect2(Vector2(0, header_h + 4), Vector2(size.x, size.y - header_h - legend_h - 6)))
	draw_rect(map_rect, COL_INK, true)
	if _local_view_available():
		_draw_local_view(map_rect, font)
		_draw_compass(map_rect)
		draw_rect(map_rect, Color(0.46, 0.40, 0.26, 0.55), false, 1.0)
		return
	_draw_grid(map_rect)

	for region in GameData.get_regions():
		_draw_region(region, map_rect)
	_draw_ink_landscape(map_rect)
	_draw_target_line(map_rect)
	_draw_quest_targets(map_rect)
	_draw_player_marker(map_rect)

	_draw_compass(map_rect)

	# 内描边（盖在内容上，保证边界干净）
	draw_rect(map_rect, Color(0.46, 0.40, 0.26, 0.55), false, 1.0)

	_draw_legend(Vector2(0, size.y - 6))

# ── 指北：小罗盘，给舆图一点「古地图」的锚点 ──────────────
func _draw_compass(map_rect: Rect2) -> void:
	var font := get_theme_default_font()
	var center := Vector2(map_rect.end.x - 15.0, map_rect.position.y + 16.0)
	var col := Color(0.84, 0.70, 0.42, 0.34)
	draw_arc(center, 8.0, 0.0, TAU, 20, Color(0.84, 0.70, 0.42, 0.18), 1.0, true)
	draw_line(center + Vector2(0, -9), center + Vector2(0, 9), col, 1.0)
	draw_line(center + Vector2(-6, 0), center + Vector2(6, 0), col, 1.0)
	draw_colored_polygon(PackedVector2Array([
		center + Vector2(0, -9),
		center + Vector2(-2.4, -4.4),
		center + Vector2(2.4, -4.4),
	]), Color(0.92, 0.76, 0.44, 0.55))
	draw_string(font, center + Vector2(-4.0, -11.0), "北", HORIZONTAL_ALIGNMENT_CENTER, 8.0, 8, Color(0.86, 0.72, 0.46, 0.40))

func _fit_map_rect(available: Rect2) -> Rect2:
	var aspect := float(GameData.MAP_WIDTH) / float(GameData.MAP_HEIGHT)
	var width := available.size.x
	var height := width / aspect
	if height > available.size.y:
		height = available.size.y
		width = height * aspect
	var origin := available.position + Vector2((available.size.x - width) * 0.5, (available.size.y - height) * 0.5)
	return Rect2(origin, Vector2(width, height))

# ── 淡墨山水底纹 ─────────────────────────────────────────
func _draw_ink_landscape(map_rect: Rect2) -> void:
	var base_y := map_rect.position.y + map_rect.size.y
	var steps := 24
	for layer in range(2):
		var points := PackedVector2Array()
		var amp := map_rect.size.y * (0.12 + 0.06 * float(layer))
		var phase := 0.8 + float(layer) * 2.1
		for i in range(steps + 1):
			var t := float(i) / float(steps)
			var x := map_rect.position.x + map_rect.size.x * t
			var hill: float = absf(sin(t * 5.6 + phase)) * 0.65 + absf(sin(t * 2.3 + phase * 0.7)) * 0.35
			var y := base_y - map_rect.size.y * 0.05 - amp * hill
			points.append(Vector2(x, y))
		var col := Color(0.58, 0.68, 0.58, 0.12) if layer == 0 else Color(0.52, 0.64, 0.54, 0.17)
		draw_polyline(points, col, 1.2 + float(layer) * 0.8, true)
	# 淡墨等高线：把整张图（含空白区）都填上地形纹理，避免大片死黑
	for k in range(3):
		var line := PackedVector2Array()
		var y_base: float = map_rect.position.y + map_rect.size.y * (0.22 + 0.26 * float(k))
		for i in range(steps + 1):
			var t := float(i) / float(steps)
			var xx := map_rect.position.x + map_rect.size.x * t
			var yy := y_base + sin(t * (3.0 + float(k)) + float(k) * 1.7) * map_rect.size.y * 0.045
			line.append(Vector2(xx, yy))
		draw_polyline(line, Color(0.58, 0.64, 0.57, 0.075), 1.0, true)
	# 一条横向水线，和水墨山脊呼应
	var water_y := base_y - map_rect.size.y * 0.30
	draw_line(Vector2(map_rect.position.x + 6, water_y), Vector2(map_rect.end.x - 6, water_y), Color(0.52, 0.60, 0.62, 0.09), 1.0)

func _draw_grid(map_rect: Rect2) -> void:
	for i in range(1, 4):
		var x := map_rect.position.x + map_rect.size.x * float(i) / 4.0
		draw_line(Vector2(x, map_rect.position.y), Vector2(x, map_rect.end.y), Color(1, 1, 1, 0.04), 1.0)
	for j in range(1, 3):
		var y := map_rect.position.y + map_rect.size.y * float(j) / 3.0
		draw_line(Vector2(map_rect.position.x, y), Vector2(map_rect.end.x, y), Color(1, 1, 1, 0.04), 1.0)

# ── 区域 ─────────────────────────────────────────────────
func _draw_region(region: Dictionary, map_rect: Rect2) -> void:
	var region_id: String = str(region.get("id", ""))
	var discovered: bool = GameState.is_region_discovered(region_id)
	var is_current: bool = region_id == GameState.current_region_id
	var is_target: bool = region_id == GameState.map_target_region_id
	var region_type: String = str(region.get("type", "wild"))
	var rect := _scaled_rect(region, map_rect)
	var base := _region_color(region_type, int(region.get("danger", 0)))

	if discovered:
		var fill := Color(base.r, base.g, base.b, 0.34 if region_type == "wild" else 0.42)
		draw_rect(rect, fill, true)
		draw_rect(rect, Color(base.r, base.g, base.b, 0.70), false, 1.0)
	elif not is_current:
		# 未探索：不画区域块（区域是零散矩形，画块会变成漂浮色块），
		# 只在极淡处勾一道虚线，像旧舆图上的「未勘界」
		_draw_dashed_rect(rect, Color(0.58, 0.62, 0.53, 0.13), 1.0, 3.0, 6.0)

	if is_current:
		draw_rect(rect.grow(3.0), Color(1.0, 0.84, 0.42, 0.16), true)
		draw_rect(rect.grow(1.0), Color(1.0, 0.86, 0.44, 0.95), false, 2.0)
	if is_target and not is_current:
		_draw_dashed_rect(rect.grow(2.0), Color(COL_SKY.r, COL_SKY.g, COL_SKY.b, 0.80), 1.6, 5.0, 3.0)

func _draw_dashed_rect(rect: Rect2, color: Color, width: float, dash: float, gap: float) -> void:
	var step := maxf(1.0, dash + gap)
	var x := rect.position.x
	while x < rect.end.x:
		var x2: float = minf(x + dash, rect.end.x)
		draw_line(Vector2(x, rect.position.y), Vector2(x2, rect.position.y), color, width)
		draw_line(Vector2(x, rect.end.y), Vector2(x2, rect.end.y), color, width)
		x += step
	var y := rect.position.y
	while y < rect.end.y:
		var y2: float = minf(y + dash, rect.end.y)
		draw_line(Vector2(rect.position.x, y), Vector2(rect.position.x, y2), color, width)
		draw_line(Vector2(rect.end.x, y), Vector2(rect.end.x, y2), color, width)
		y += step

func _draw_target_line(map_rect: Rect2) -> void:
	if GameState.map_target_region_id.is_empty():
		return
	var region: Dictionary = GameData.get_region(GameState.map_target_region_id)
	if region.is_empty():
		return
	var player_pos := _scaled_tile(GameState.current_tile, map_rect)
	var target_pos := _scaled_tile(_region_center_tile(region), map_rect)
	draw_dashed_line(player_pos, target_pos, Color(COL_SKY.r, COL_SKY.g, COL_SKY.b, 0.50), 1.4, 5.0)
	_draw_target_marker(target_pos, 13.0, Color(0.66, 0.88, 1.0, 0.96))

func _draw_quest_targets(map_rect: Rect2) -> void:
	for target_value in GameState.get_active_quest_target_entries():
		if typeof(target_value) != TYPE_DICTIONARY:
			continue
		var target: Dictionary = target_value
		var region_id: String = str(target.get("region_id", ""))
		if region_id.is_empty() or not GameState.is_region_discovered(region_id):
			continue
		var tile: Vector2i = target.get("tile", Vector2i(-1, -1))
		_draw_target_marker(_scaled_tile(tile, map_rect), 11.0, Color(1.0, 0.74, 0.28, 0.96))

# ── 玩家标记：金点 + 脉冲圈 ──────────────────────────────
func _draw_player_marker(map_rect: Rect2) -> void:
	var pos := _scaled_tile(GameState.current_tile, map_rect)
	var t: float = fmod(pulse_time, 1.4) / 1.4
	var ring_radius: float = 7.0 + t * 7.0
	var ring_alpha: float = 0.55 * (1.0 - t)
	draw_circle(pos, 11.0, Color(1.0, 0.82, 0.40, 0.10 * (1.0 - t) + 0.05))
	draw_arc(pos, ring_radius, 0.0, TAU, 32, Color(1.0, 0.84, 0.44, ring_alpha + 0.10), 2.0, true)
	draw_circle(pos, 6.0, Color(0.10, 0.08, 0.04, 0.85))
	draw_circle(pos, 4.6, Color(1.0, 0.84, 0.42, 0.98))
	draw_circle(pos, 1.9, Color(1.0, 0.97, 0.88, 0.98))

func _draw_target_marker(pos: Vector2, size_px: float, tint: Color) -> void:
	if marker_target != null:
		var rect := Rect2(pos - Vector2(size_px * 0.5, size_px * 0.5), Vector2(size_px, size_px))
		draw_texture_rect(marker_target, rect, false, tint)
		return
	draw_circle(pos, size_px * 0.33, tint)
	draw_line(pos + Vector2(-size_px * 0.5, 0), pos + Vector2(size_px * 0.5, 0), Color(1.0, 0.90, 0.55, 0.88), 1.2)
	draw_line(pos + Vector2(0, -size_px * 0.5), pos + Vector2(0, size_px * 0.5), Color(1.0, 0.90, 0.55, 0.88), 1.2)

func _draw_legend(base: Vector2) -> void:
	var font := get_theme_default_font()
	var x := base.x
	draw_circle(Vector2(x + 4, base.y - 4), 3.0, Color(1.0, 0.84, 0.42, 0.98))
	draw_string(font, Vector2(x + 12, base.y), "你", HORIZONTAL_ALIGNMENT_LEFT, -1, 11, COL_TEXT_FAINT)
	x += 42.0
	_draw_target_marker(Vector2(x + 5, base.y - 4), 9.0, Color(1.0, 0.74, 0.28, 0.94))
	draw_string(font, Vector2(x + 14, base.y), "任务", HORIZONTAL_ALIGNMENT_LEFT, -1, 11, COL_TEXT_FAINT)
	x += 56.0
	if not GameState.map_target_region_id.is_empty():
		draw_circle(Vector2(x + 4, base.y - 4), 3.2, Color(COL_SKY.r, COL_SKY.g, COL_SKY.b, 0.94))
		draw_string(font, Vector2(x + 12, base.y), "标记", HORIZONTAL_ALIGNMENT_LEFT, -1, 11, COL_TEXT_FAINT)
	draw_string(font, Vector2(size.x - 52, base.y), "M 舆图", HORIZONTAL_ALIGNMENT_RIGHT, 52, 11, Color(COL_TEXT_FAINT.r, COL_TEXT_FAINT.g, COL_TEXT_FAINT.b, 0.72))

func _scaled_tile(tile: Vector2i, map_rect: Rect2) -> Vector2:
	var scale := Vector2(map_rect.size.x / float(GameData.MAP_WIDTH), map_rect.size.y / float(GameData.MAP_HEIGHT))
	return map_rect.position + Vector2((float(tile.x) + 0.5) * scale.x, (float(tile.y) + 0.5) * scale.y)

func _scaled_rect(region: Dictionary, map_rect: Rect2) -> Rect2:
	var rect_data: Array = region.get("rect", [0, 0, 1, 1])
	var scale := Vector2(map_rect.size.x / float(GameData.MAP_WIDTH), map_rect.size.y / float(GameData.MAP_HEIGHT))
	return Rect2(
		map_rect.position + Vector2(float(rect_data[0]) * scale.x, float(rect_data[1]) * scale.y),
		Vector2(max(2.0, float(rect_data[2]) * scale.x), max(2.0, float(rect_data[3]) * scale.y))
	)

func _region_center_tile(region: Dictionary) -> Vector2i:
	var center: Array = region.get("center", [])
	if center.size() >= 2:
		return Vector2i(int(center[0]), int(center[1]))
	var rect: Array = region.get("rect", [])
	if rect.size() >= 4:
		return Vector2i(int(rect[0]) + int(rect[2]) / 2, int(rect[1]) + int(rect[3]) / 2)
	return GameState.current_tile

func _region_color(region_type: String, danger: int) -> Color:
	match region_type:
		"city":
			return Color(0.82, 0.62, 0.32)
		"town":
			return Color(0.66, 0.52, 0.32)
		"sect":
			return Color(0.46, 0.68, 0.50)
		_:
			if danger >= 4:
				return Color(0.76, 0.28, 0.22)
			if danger >= 3:
				return Color(0.68, 0.44, 0.22)
			if danger >= 2:
				return Color(0.42, 0.58, 0.34)
			return Color(0.34, 0.54, 0.34)

# ── 局部视图：把脚下这条街画进小地图 ────────────────
func _local_view_available() -> bool:
	if active_map == null or not is_instance_valid(active_map):
		return false
	if not active_map.has_method("get_world_rect"):
		return false
	return str(active_map.get("current_mode")) != "world"

func _draw_local_view(rect: Rect2, font: Font) -> void:
	var world: Rect2 = active_map.call("get_world_rect")
	if world.size.x <= 1.0 or world.size.y <= 1.0:
		return
	var scale: float = minf(rect.size.x / world.size.x, rect.size.y / world.size.y)
	var drawn := world.size * scale
	var origin: Vector2 = rect.position + (rect.size - drawn) * 0.5
	var to_rect := func(world_pos: Vector2) -> Vector2:
		return origin + (world_pos - world.position) * scale

	# 天空：薄薄一层冷灰，否则近黑的屋顶贴在近黑的底上完全看不出来
	draw_rect(Rect2(origin, Vector2(drawn.x, drawn.y * 0.58)), Color(0.16, 0.18, 0.20, 1.0), true)

	# 地面带：舞台的下半部分是可行走的街面，上半是建筑。
	var ground_top: float = origin.y + drawn.y * 0.56
	draw_rect(Rect2(Vector2(origin.x, ground_top), Vector2(drawn.x, origin.y + drawn.y - ground_top)),
		Color(0.16, 0.14, 0.11, 0.95), true)
	# 街道中轴亮带（能走的区域）
	draw_rect(Rect2(Vector2(origin.x, ground_top + drawn.y * 0.16), Vector2(drawn.x, drawn.y * 0.20)),
		Color(0.34, 0.29, 0.20, 0.55), true)
	# 屋顶剪影：一条街两边的房檐，用梯形顶压出「镇子」的读感。
	# （之前画成等宽方块，读起来像表格，不像街。）
	var roof_count := 7
	for i in range(roof_count):
		var bw: float = drawn.x / float(roof_count) * 0.92
		var bx: float = origin.x + float(i) * (drawn.x / float(roof_count)) + 1.5
		var bh: float = drawn.y * (0.16 + 0.05 * float(i % 3))
		var top := ground_top - bh
		draw_rect(Rect2(Vector2(bx, top + bh * 0.28), Vector2(bw, bh * 0.72)), Color(0.062, 0.056, 0.048, 0.98), true)
		var eave := PackedVector2Array([
			Vector2(bx - bw * 0.06, top + bh * 0.30),
			Vector2(bx + bw * 0.5, top),
			Vector2(bx + bw * 1.06, top + bh * 0.30),
		])
		draw_colored_polygon(eave, Color(0.048, 0.044, 0.038, 1.0))
		draw_polyline(PackedVector2Array([eave[0], eave[1], eave[2]]), Color(0.62, 0.50, 0.28, 0.42), 1.0, true)

	# NPC / 敌人 / 任务目标
	# 玩家坐标必须换算到 active_map 的局部空间，才能和 NPC 的 position 对齐
	# （GameState.player_position 是世界空间的，直接画会偏上去一截）。
	var player_pos := GameState.player_position
	if player_node != null and is_instance_valid(player_node) and active_map is Node2D:
		player_pos = (active_map as Node2D).to_local(player_node.global_position)
	for child in active_map.get_children():
		if not (child is Node2D):
			continue
		var data: Variant = child.get("data")
		if not (data is Dictionary) or (data as Dictionary).is_empty():
			continue
		var npc_name := str((data as Dictionary).get("name", ""))
		if npc_name.is_empty():
			continue
		if not (child as CanvasItem).visible:
			continue
		var pos: Vector2 = (child as Node2D).position
		if not world.has_point(pos):
			continue
		var rp: Vector2 = to_rect.call(pos)
		var npc_type := str((data as Dictionary).get("npc_type", ""))
		var is_foe := npc_type in ["bandit", "thug", "enemy", "boss", "assassin"]
		var has_quest := bool((data as Dictionary).get("has_quests", false))
		var col := Color(0.72, 0.70, 0.62, 0.85)
		if is_foe:
			col = Color(0.86, 0.34, 0.28, 0.95)
		elif has_quest:
			col = Color(0.96, 0.82, 0.42, 0.95)
		draw_circle(rp, 2.4 if not has_quest else 3.0, col)

	# 玩家：金色脉冲
	if world.has_point(player_pos):
		var pp: Vector2 = to_rect.call(player_pos)
		var t: float = fmod(pulse_time, 1.4) / 1.4
		draw_arc(pp, 3.0 + t * 6.0, 0.0, TAU, 18, Color(0.96, 0.84, 0.45, 0.55 * (1.0 - t)), 1.2, true)
		draw_circle(pp, 3.2, Color(0.99, 0.90, 0.62))

	draw_string(font, Vector2(rect.position.x + 4, rect.position.y + 11), "所在街区", HORIZONTAL_ALIGNMENT_LEFT, rect.size.x - 8, 10, Color(0.72, 0.66, 0.50, 0.75))
