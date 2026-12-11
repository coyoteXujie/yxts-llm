extends Node2D
## 局部横版舞台后期光影层（雾/光束/暗角）
class_name LocalStagePostFx

const LIGHT_SHAFT_COUNT := 6
const LANE_FOCUS_ALPHA := 0.16
const AERIAL_HAZE_ALPHA := 0.18
const EDGE_VIGNETTE_ALPHA := 0.22

var current_region: Dictionary = {}
var map_size := Vector2.ZERO
var tile_size := 48
var visual_phase := 0.0

func setup_region(region: Dictionary, new_map_size: Vector2, new_tile_size: int) -> void:
	current_region = region.duplicate(true)
	map_size = new_map_size
	tile_size = new_tile_size
	queue_redraw()

func set_visual_phase(value: float) -> void:
	visual_phase = value
	queue_redraw()

func _draw() -> void:
	if map_size.x <= 0.0 or map_size.y <= 0.0:
		return
	var region_id := str(current_region.get("id", ""))
	var terrain := str(current_region.get("terrain", ""))
	var region_type := str(current_region.get("type", "wild"))
	var accent := _accent_color(region_type, terrain)
	_draw_aerial_haze(accent, terrain)
	_draw_focus_lane(accent)
	_draw_light_shafts(accent, region_type, terrain)
	_draw_depth_edges(accent, terrain)
	_draw_near_ground_haze(accent, terrain)
	_draw_region_atmosphere(region_id, region_type, terrain, accent)

func _draw_aerial_haze(accent: Color, terrain: String) -> void:
	var haze := Color(accent.r, accent.g, accent.b, AERIAL_HAZE_ALPHA)
	if terrain.contains("snow"):
		haze = Color(0.78, 0.92, 1.0, AERIAL_HAZE_ALPHA + 0.04)
	elif terrain.contains("desert"):
		haze = Color(0.94, 0.72, 0.42, AERIAL_HAZE_ALPHA + 0.02)
	var horizon := map_size.y * 0.47
	_draw_vertical_gradient(Rect2(Vector2.ZERO, Vector2(map_size.x, horizon)), Color(haze.r, haze.g, haze.b, haze.a), Color(haze.r, haze.g, haze.b, haze.a * 0.18))
	_draw_vertical_gradient(Rect2(Vector2(0.0, horizon * 0.74), Vector2(map_size.x, map_size.y * 0.25)), Color(1.0, 0.96, 0.82, 0.055), Color(1.0, 0.96, 0.82, 0.0))

func _draw_focus_lane(accent: Color) -> void:
	var top_y := map_size.y * 0.51
	var bottom_y := map_size.y * 0.96
	var focus := PackedVector2Array([
		Vector2(map_size.x * 0.17, top_y),
		Vector2(map_size.x * 0.83, top_y - tile_size * 0.10),
		Vector2(map_size.x * 0.97, bottom_y),
		Vector2(map_size.x * 0.03, bottom_y)
	])
	draw_polygon(focus, PackedColorArray([
		Color(1.0, 0.92, 0.68, LANE_FOCUS_ALPHA * 0.38),
		Color(accent.r, accent.g, accent.b, LANE_FOCUS_ALPHA * 0.34),
		Color(0.0, 0.0, 0.0, LANE_FOCUS_ALPHA * 0.52),
		Color(0.0, 0.0, 0.0, LANE_FOCUS_ALPHA * 0.62)
	]))
	for i in range(3):
		var t := float(i) / 2.0
		var y := lerpf(top_y, bottom_y, t)
		var inset := lerpf(map_size.x * 0.17, map_size.x * 0.03, t)
		draw_line(Vector2(inset, y), Vector2(map_size.x - inset, y - tile_size * 0.10), Color(accent.r, accent.g, accent.b, 0.045 + t * 0.030), 1.0 + t)

func _draw_light_shafts(accent: Color, region_type: String, terrain: String) -> void:
	var base_alpha := 0.080
	if region_type == "sect":
		base_alpha = 0.105
	elif terrain.contains("snow"):
		base_alpha = 0.095
	elif terrain.contains("desert"):
		base_alpha = 0.070
	for i in range(LIGHT_SHAFT_COUNT):
		var side := -1.0 if i % 2 == 0 else 1.0
		var x0 := map_size.x * (0.12 + float(i) * 0.13)
		var drift := sin(visual_phase * 0.34 + float(i) * 1.17) * tile_size * 0.32
		var top := Vector2(x0 + drift, tile_size * 0.05)
		var bottom := Vector2(x0 + side * tile_size * (2.2 + float(i % 3) * 0.35), map_size.y * (0.70 + float(i % 2) * 0.08))
		var width_top := tile_size * (0.18 + float(i % 3) * 0.04)
		var width_bottom := tile_size * (1.55 + float(i % 3) * 0.28)
		var alpha := base_alpha * (0.70 + float(i % 3) * 0.14)
		var shaft_color := Color(1.0, 0.88, 0.56, alpha)
		if terrain.contains("snow"):
			shaft_color = Color(0.82, 0.94, 1.0, alpha)
		elif _terrain_has_water(terrain):
			shaft_color = Color(0.60, 0.88, 0.94, alpha)
		elif region_type == "sect":
			shaft_color = Color(accent.r, accent.g, accent.b, alpha)
		draw_polygon(PackedVector2Array([
			top + Vector2(-width_top, 0.0),
			top + Vector2(width_top, 0.0),
			bottom + Vector2(width_bottom, 0.0),
			bottom + Vector2(-width_bottom, 0.0)
		]), PackedColorArray([
			Color(shaft_color.r, shaft_color.g, shaft_color.b, shaft_color.a * 0.62),
			Color(shaft_color.r, shaft_color.g, shaft_color.b, shaft_color.a * 0.52),
			Color(shaft_color.r, shaft_color.g, shaft_color.b, 0.0),
			Color(shaft_color.r, shaft_color.g, shaft_color.b, 0.0)
		]))

func _draw_depth_edges(accent: Color, terrain: String) -> void:
	var edge := Color(0.0, 0.0, 0.0, EDGE_VIGNETTE_ALPHA)
	if terrain.contains("snow"):
		edge = Color(0.02, 0.05, 0.07, EDGE_VIGNETTE_ALPHA * 0.82)
	_draw_horizontal_gradient(Rect2(Vector2.ZERO, Vector2(map_size.x * 0.18, map_size.y)), edge, Color(edge.r, edge.g, edge.b, 0.0))
	_draw_horizontal_gradient(Rect2(Vector2(map_size.x * 0.82, 0.0), Vector2(map_size.x * 0.18, map_size.y)), Color(edge.r, edge.g, edge.b, 0.0), edge)
	_draw_vertical_gradient(Rect2(Vector2.ZERO, Vector2(map_size.x, map_size.y * 0.11)), Color(0.0, 0.0, 0.0, EDGE_VIGNETTE_ALPHA * 0.55), Color(0.0, 0.0, 0.0, 0.0))
	_draw_vertical_gradient(Rect2(Vector2(0.0, map_size.y * 0.86), Vector2(map_size.x, map_size.y * 0.14)), Color(accent.r, accent.g, accent.b, 0.02), Color(0.0, 0.0, 0.0, EDGE_VIGNETTE_ALPHA * 0.92))

func _draw_near_ground_haze(accent: Color, terrain: String) -> void:
	var color := Color(accent.r, accent.g, accent.b, 0.070)
	if terrain.contains("desert"):
		color = Color(0.92, 0.70, 0.40, 0.088)
	elif terrain.contains("snow"):
		color = Color(0.84, 0.94, 1.0, 0.092)
	for i in range(5):
		var y := map_size.y * (0.62 + float(i) * 0.055)
		var x := fposmod(float(i * 313) + visual_phase * tile_size * (0.08 + float(i) * 0.012), map_size.x + tile_size * 7.0) - tile_size * 3.5
		var width := map_size.x * (0.42 + float(i) * 0.10)
		_draw_soft_band(Rect2(Vector2(x, y), Vector2(width, tile_size * (0.22 + float(i) * 0.07))), Color(color.r, color.g, color.b, color.a * (0.7 + float(i) * 0.12)))

func _draw_vertical_gradient(rect: Rect2, top_color: Color, bottom_color: Color) -> void:
	# 零面积矩形会让 draw_polygon 退化，Godot 每帧刷 "Invalid polygon data, triangulation failed."
	if rect.size.x <= 0.5 or rect.size.y <= 0.5:
		return
	draw_polygon(PackedVector2Array([
		rect.position,
		rect.position + Vector2(rect.size.x, 0.0),
		rect.position + rect.size,
		rect.position + Vector2(0.0, rect.size.y)
	]), PackedColorArray([top_color, top_color, bottom_color, bottom_color]))

func _draw_horizontal_gradient(rect: Rect2, left_color: Color, right_color: Color) -> void:
	if rect.size.x <= 0.5 or rect.size.y <= 0.5:
		return
	draw_polygon(PackedVector2Array([
		rect.position,
		rect.position + Vector2(rect.size.x, 0.0),
		rect.position + rect.size,
		rect.position + Vector2(0.0, rect.size.y)
	]), PackedColorArray([left_color, right_color, right_color, left_color]))

func _draw_soft_band(rect: Rect2, color: Color) -> void:
	if rect.size.x <= 0.5 or rect.size.y <= 0.5:
		return
	var clear := Color(color.r, color.g, color.b, 0.0)
	draw_polygon(PackedVector2Array([
		rect.position,
		rect.position + Vector2(rect.size.x, 0.0),
		rect.position + rect.size,
		rect.position + Vector2(0.0, rect.size.y)
	]), PackedColorArray([clear, clear, color, color]))

func _accent_color(region_type: String, terrain: String) -> Color:
	var region_accent: Color = _region_accent(str(current_region.get("id", "")))
	if region_accent != Color(0, 0, 0, 0):
		return region_accent
	if terrain.contains("snow"):
		return Color(0.70, 0.90, 1.0)
	if terrain.contains("desert"):
		return Color(0.95, 0.72, 0.36)
	if _terrain_has_water(terrain):
		return Color(0.58, 0.82, 0.86)
	if _terrain_has_forest(terrain):
		return Color(0.50, 0.76, 0.38)
	if region_type == "sect":
		return GameData.get_faction_color(str(current_region.get("faction", "none"))).lightened(0.20)
	if region_type == "city" or region_type == "town":
		return Color(0.92, 0.60, 0.28)
	return Color(0.82, 0.62, 0.32)

## 显式 accent 覆盖：同一 terrain 的 5 个开局区域要有不同主色，
## 否则平安镇/洛阳/长安在 postfx 层全是同一种暖褐。
## 返回 Color(0,0,0,0) 表示「不覆盖」。
func _region_accent(region_id: String) -> Color:
	match region_id:
		"qinghe":
			return Color(0.98, 0.78, 0.58)   # 晨光暖粉
		"luoyang":
			return Color(0.92, 0.52, 0.16)   # 深黄昏橙
		"changan":
			return Color(0.86, 0.36, 0.10)   # 赤红落日
		"zhongnan_mtn":
			return Color(0.56, 0.70, 0.78)   # 冷山青灰
		_:
			return Color(0, 0, 0, 0)

## 开局 5 个区域的「光色」签名。
## 问题：同一个 terrain 的区域全走同一套 accent，于是平安镇/洛阳/长安这三块
## 全是同一种暖褐色黄昏，玩家分不出「我现在在哪」。这里不改素材，只改
## **时段光 + 雾层高度 + 光的方向**，让同一批手绘 PNG 组合出 5 种可辨识的天气。
##   晨光(平安镇)  = 冷粉晨雾压在地平线，光从右上来
##   黄昏(洛阳)    = 低角度暖金侧光，长条横向雾带，重阴影
##   落日(长安)    = 橙红地平线 + 紫灰上空，烟尘横流，灯笼偏红
##   山岚(终南山)  = 冷青灰雾三层叠，云带横切山腰，逆光雪山边
##   正午(其他)    = 不加覆盖，保持原有 postfx
const REGION_ATMOSPHERE := {
	"qinghe": {
		"sky_top": Color(0.60, 0.72, 0.86, 0.16),
		"sky_horizon": Color(0.98, 0.82, 0.74, 0.26),
		"band_count": 3,
		"band_color": Color(0.92, 0.96, 1.0, 0.115),
		"band_min_y": 0.34,
		"band_spread": 0.26,
		"sun_side": -1.0,
		"sun_alpha": 0.085,
		"sun_color": Color(1.0, 0.94, 0.80, 1.0),
	},
	"luoyang": {
		"sky_top": Color(0.42, 0.34, 0.44, 0.20),
		"sky_horizon": Color(1.0, 0.72, 0.38, 0.30),
		"band_count": 2,
		"band_color": Color(1.0, 0.80, 0.52, 0.095),
		"band_min_y": 0.46,
		"band_spread": 0.20,
		"sun_side": 1.0,
		"sun_alpha": 0.115,
		"sun_color": Color(1.0, 0.84, 0.54, 1.0),
	},
	"changan": {
		"sky_top": Color(0.34, 0.26, 0.42, 0.24),
		"sky_horizon": Color(1.0, 0.52, 0.26, 0.34),
		"band_count": 4,
		"band_color": Color(1.0, 0.66, 0.40, 0.082),
		"band_min_y": 0.40,
		"band_spread": 0.32,
		"sun_side": 1.0,
		"sun_alpha": 0.135,
		"sun_color": Color(1.0, 0.66, 0.36, 1.0),
	},
	"zhongnan_mtn": {
		"sky_top": Color(0.58, 0.68, 0.76, 0.22),
		"sky_horizon": Color(0.80, 0.88, 0.90, 0.20),
		"band_count": 5,
		"band_color": Color(0.86, 0.93, 0.96, 0.145),
		"band_min_y": 0.28,
		"band_spread": 0.40,
		"sun_side": -1.0,
		"sun_alpha": 0.070,
		"sun_color": Color(0.90, 0.97, 1.0, 1.0),
	},
}

## 区域光色签名：只叠低透明度梯度与雾带，不遮挡人物读取。
func _draw_region_atmosphere(region_id: String, region_type: String, terrain: String, accent: Color) -> void:
	if not REGION_ATMOSPHERE.has(region_id):
		return
	if map_size.x <= 1.0 or map_size.y <= 1.0:
		return
	var spec: Dictionary = REGION_ATMOSPHERE[region_id]
	var sky_top: Color = spec["sky_top"]
	var sky_horizon: Color = spec["sky_horizon"]
	var horizon := map_size.y * 0.52
	# 天空色温：从顶部到地平线做两段，压住原图的均匀色
	_draw_vertical_gradient(
		Rect2(Vector2.ZERO, Vector2(map_size.x, horizon)),
		Color(sky_top.r, sky_top.g, sky_top.b, sky_top.a),
		Color(sky_horizon.r, sky_horizon.g, sky_horizon.b, sky_horizon.a)
	)
	# 横向雾带：高度错开，宽度错开，读成"层"而不是一块色板
	var band_count := int(spec["band_count"])
	var band_color: Color = spec["band_color"]
	var band_min_y := float(spec["band_min_y"])
	var band_spread := float(spec["band_spread"])
	for i in range(band_count):
		var t := float(i) / maxf(1.0, float(band_count - 1))
		var y := map_size.y * (band_min_y + t * band_spread)
		var width := map_size.x * (0.62 + float(i % 3) * 0.16)
		var drift := sin(visual_phase * (0.22 + float(i) * 0.05) + float(i) * 1.7) * tile_size * (1.1 + float(i) * 0.4)
		var x := fposmod(float(i) * map_size.x * 0.37 + drift, map_size.x + width) - width * 0.5
		var height := tile_size * (0.55 + float(i % 2) * 0.34)
		var band_alpha := band_color.a * (1.0 - t * 0.42)
		var fade := Color(band_color.r, band_color.g, band_color.b, 0.0)
		var solid := Color(band_color.r, band_color.g, band_color.b, band_alpha)
		draw_polygon(
			PackedVector2Array([
				Vector2(x, y), Vector2(x + width, y),
				Vector2(x + width, y + height), Vector2(x, y + height),
			]),
			PackedColorArray([fade, fade, solid, solid])
		)
	# 时段光：一束斜下的柔光，方向决定"早"还是"晚"
	var sun_side := float(spec["sun_side"])
	var sun_alpha := float(spec["sun_alpha"])
	var sun_color: Color = spec["sun_color"]
	var sun_origin := Vector2(
		map_size.x * (0.78 if sun_side > 0.0 else 0.22),
		map_size.y * 0.06
	)
	var sun_width := map_size.x * 0.30
	var sun_len := map_size.y * 0.86
	var top_left := sun_origin + Vector2(-sun_width * 0.16, 0.0)
	var top_right := sun_origin + Vector2(sun_width * 0.16, 0.0)
	var bottom_a := sun_origin + Vector2(sun_side * sun_width * 1.10, sun_len)
	var bottom_b := sun_origin + Vector2(sun_side * sun_width * 0.62, sun_len)
	var bottom_left := bottom_a if bottom_a.x <= bottom_b.x else bottom_b
	var bottom_right := bottom_b if bottom_a.x <= bottom_b.x else bottom_a
	draw_polygon(
		PackedVector2Array([
			top_left,
			top_right,
			bottom_right,
			bottom_left,
		]),
		PackedColorArray([
			Color(sun_color.r, sun_color.g, sun_color.b, sun_alpha),
			Color(sun_color.r, sun_color.g, sun_color.b, sun_alpha * 0.72),
			Color(sun_color.r, sun_color.g, sun_color.b, 0.0),
			Color(sun_color.r, sun_color.g, sun_color.b, 0.0),
		])
	)
	# 地平线暖边：日出/日落时地面和天交界处那一条亮线
	if region_type == "city" or region_type == "town":
		_draw_vertical_gradient(
			Rect2(Vector2(0.0, horizon * 0.94), Vector2(map_size.x, map_size.y * 0.06)),
			Color(sky_horizon.r, sky_horizon.g, sky_horizon.b, sky_horizon.a * 0.55),
			Color(accent.r, accent.g, accent.b, 0.0)
		)
	elif terrain.contains("mountain"):
		# 山岚区域：山腰再加一条冷白雾，把远山推远
		_draw_vertical_gradient(
			Rect2(Vector2(0.0, map_size.y * 0.40), Vector2(map_size.x, map_size.y * 0.14)),
			Color(0.86, 0.93, 0.96, 0.0),
			Color(0.86, 0.93, 0.96, 0.16)
		)

func _terrain_has_water(terrain: String) -> bool:
	return terrain.contains("river") or terrain.contains("lake") or terrain.contains("water") or terrain.contains("waterway") or terrain.contains("canal") or terrain.contains("ford") or terrain.contains("tide") or terrain.contains("weir") or terrain.contains("marsh") or terrain.contains("spring")

func _terrain_has_forest(terrain: String) -> bool:
	return terrain.contains("forest") or terrain.contains("bamboo") or terrain.contains("garden") or terrain.contains("field") or terrain.contains("flower")
