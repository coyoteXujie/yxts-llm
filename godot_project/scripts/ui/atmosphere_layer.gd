extends Control
class_name AtmosphereLayer

## 面板/对话压到前景时的"对焦层"（见 shaders/ui_focus_veil.gdshader 顶部说明）。
## 它挂在氛围层（CanvasLayer 1，UI 面板在 3），所以压暗的是街景，窗口不受影响。
const FOCUS_VEIL_SHADER := preload("res://shaders/ui_focus_veil.gdshader")
const FOCUS_VEIL_RISE := 4.2     # 面板弹出后淡入速度
const FOCUS_VEIL_FALL := 3.0     # 关闭后淡出速度

var weather := "晴朗"
var hour := 8.0
var region: Dictionary = {}
var phase := 0.0

var weather_overlay: Control  # WeatherOverlay (GPU 粒子层) 由 main.gd 注入

var _focus_veil: ColorRect
var _focus_veil_material: ShaderMaterial
var _focus_amount := 0.0
# 重绘节流：氛围是缓慢动画，30fps 足够，避免 60fps 全屏重绘的开销
var _redraw_accum := 0.0
const REDRAW_INTERVAL := 1.0 / 30.0

func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	EventBus.time_changed.connect(_on_time_changed)
	EventBus.region_changed.connect(_on_region_changed)
	_on_time_changed(GameState.day, GameState.hour, GameState.weather)
	_on_region_changed(GameData.get_region(GameState.current_region_id), GameState.get_region_state(GameState.current_region_id))
	_build_focus_veil()

func _process(delta: float) -> void:
	phase += delta
	_update_focus_veil(delta)
	# 对焦层透明度需要逐帧平滑，但氛围重绘节流到 30fps
	_redraw_accum += delta
	if _redraw_accum >= REDRAW_INTERVAL:
		_redraw_accum = 0.0
		queue_redraw()

## 建立对焦层：一块全屏 ColorRect，正常是 0 强度的透明，面板出现才淡入。
func _build_focus_veil() -> void:
	if _focus_veil != null:
		return
	_focus_veil = ColorRect.new()
	_focus_veil.name = "PanelFocusVeil"
	_focus_veil.color = Color(1.0, 1.0, 1.0, 1.0)
	_focus_veil.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_focus_veil.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_focus_veil_material = ShaderMaterial.new()
	_focus_veil_material.shader = FOCUS_VEIL_SHADER
	_focus_veil_material.set_shader_parameter("strength", 0.0)
	_focus_veil_material.set_shader_parameter("aspect", 1.7777)
	_focus_veil.material = _focus_veil_material
	add_child(_focus_veil)

## 只有"面板/对话框压在世界之上"的模式才对焦；探索与战斗保持原样。
## 对话面板没有 dim，需要满强度；背包/任务这类模态面板本来就有 0.62 的
## dim 压着，再叠满强度会把街景压成死黑，只补一半。
func _focus_target() -> float:
	match GameState.mode:
		GameState.Mode.DIALOGUE:
			return 1.0
		GameState.Mode.INVENTORY, GameState.Mode.JOURNAL, GameState.Mode.SHOP, \
		GameState.Mode.CULTIVATION, GameState.Mode.FORGE, GameState.Mode.MAP, \
		GameState.Mode.SECT, GameState.Mode.ACHIEVEMENT, GameState.Mode.PET:
			return 0.52
	return 0.0

func _update_focus_veil(delta: float) -> void:
	if _focus_veil_material == null:
		return
	var target := _focus_target()
	var speed := FOCUS_VEIL_RISE if target > _focus_amount else FOCUS_VEIL_FALL
	_focus_amount = move_toward(_focus_amount, target, delta * speed)
	_focus_veil_material.set_shader_parameter("strength", _focus_amount)
	if size.y > 0.0:
		_focus_veil_material.set_shader_parameter("aspect", size.x / size.y)
	_focus_veil.visible = _focus_amount > 0.004

func _on_time_changed(_day: int, next_hour: float, next_weather: String) -> void:
	hour = next_hour
	weather = next_weather
	queue_redraw()
	_redraw_accum = 0.0
	# 同步到 GPU 天气层
	if weather_overlay != null:
		if weather_overlay.has_method("set_weather"):
			weather_overlay.set_weather(next_weather)
		if weather_overlay.has_method("set_time"):
			weather_overlay.set_time(next_hour)
	# 同步环境音
	AudioManager.play_ambient(_ambient_key_for_weather(next_weather))

func _ambient_key_for_weather(w: String) -> String:
	match w:
		"细雨", "阴雨":
			return "rain"
		"暴雨", "雷暴":
			return "storm"
		"飞雪", "大雪":
			return "snow"
		"薄雾", "大雾":
			return "fog"
		"多云":
			return "cloudy"
		_:
			return "sunny"

func _on_region_changed(next_region: Dictionary, _state: Dictionary) -> void:
	region = next_region
	queue_redraw()
	# 同步地域主题到 GPU 天气层
	if weather_overlay != null and weather_overlay.has_method("set_region_theme"):
		weather_overlay.set_region_theme(_region_theme())
	# 同步门派气场
	if weather_overlay != null and weather_overlay.has_method("set_sect_aura"):
		var aura := false
		var aura_color := Color(1.0, 0.86, 0.38, 0.28)
		match _region_theme():
			"snow_sect":
				aura = true; aura_color = Color(0.62, 0.82, 1.0, 0.28)
			"flame_sect":
				aura = true; aura_color = Color(1.0, 0.60, 0.24, 0.36)
			"shadow_sect":
				aura = true; aura_color = Color(0.58, 0.40, 0.88, 0.28)
			"flower_sect":
				aura = true; aura_color = Color(1.0, 0.82, 0.92, 0.32)
			"water_sect":
				aura = true; aura_color = Color(0.76, 0.96, 1.0, 0.30)
			"daoist_sect":
				aura = true; aura_color = Color(0.88, 0.92, 0.76, 0.28)
			"sect":
				aura = true; aura_color = Color(1.0, 0.86, 0.38, 0.28)
		weather_overlay.set_sect_aura(aura, aura_color)

func _draw() -> void:
	var canvas := Rect2(Vector2.ZERO, size)
	if canvas.size.x <= 0.0 or canvas.size.y <= 0.0:
		return
	_draw_region_tint(canvas)
	_draw_time_tint(canvas)
	_draw_sky_grade(canvas)
	_draw_weather(canvas)
	if _is_daylight() and not _is_overcast():
		_draw_light_shafts(canvas)
	_draw_region_motif(canvas)
	_draw_ambient_motes(canvas)
	_draw_ground_air(canvas)
	_draw_depth_haze(canvas)
	_draw_vignette(canvas)

func _draw_region_tint(canvas: Rect2) -> void:
	if region.is_empty():
		return
	var terrain := str(region.get("terrain", ""))
	# alpha 预算：区域色只做「色彩倾向」，上限 0.040，禁止压暗整屏。
	var tint := Color(0.42, 0.46, 0.50, 0.026)
	if terrain.find("water") >= 0 or terrain.find("river") >= 0 or terrain.find("lake") >= 0 or terrain.find("canal") >= 0:
		tint = Color(0.30, 0.56, 0.66, 0.034)
	elif terrain.find("mountain") >= 0 or terrain.find("cliff") >= 0 or terrain.find("pass") >= 0:
		tint = Color(0.44, 0.50, 0.52, 0.030)
	elif terrain.find("forest") >= 0 or terrain.find("bamboo") >= 0 or terrain.find("garden") >= 0:
		tint = Color(0.34, 0.56, 0.40, 0.032)
	elif terrain.find("desert") >= 0 or terrain.find("plateau") >= 0:
		tint = Color(0.74, 0.62, 0.40, 0.030)
	elif terrain.find("snow") >= 0:
		tint = Color(0.56, 0.66, 0.78, 0.036)
	elif str(region.get("type", "")) == "city":
		tint = Color(0.60, 0.50, 0.38, 0.026)
	draw_rect(canvas, tint, true)

	var danger := int(region.get("danger", 0))
	if danger >= 3:
		draw_rect(canvas, Color(0.28, 0.05, 0.03, 0.018 * float(danger)), true)

func _region_theme() -> String:
	if region.is_empty():
		return "plain"
	var region_id := str(region.get("id", ""))
	var region_type := str(region.get("type", ""))
	var terrain := str(region.get("terrain", ""))
	if terrain.find("snow") >= 0 or region_id.find("xueshan") >= 0:
		return "snow_sect" if region_type == "sect" else "snow"
	if region_id.find("honglian") >= 0:
		return "flame_sect"
	if terrain.find("shadow") >= 0 or region_id.find("naja") >= 0:
		return "shadow_sect"
	if terrain.find("flower") >= 0 or region_id.find("flower") >= 0:
		return "flower_sect" if region_type == "sect" else "flower"
	if terrain.find("lake_palace") >= 0 or region_id.find("xiaoyao") >= 0:
		return "water_sect"
	if terrain.find("daoist") >= 0 or region_id.find("taiji") >= 0:
		return "daoist_sect"
	if region_type == "sect" or terrain == "sect":
		return "sect"
	if _is_water_terrain(terrain):
		return "water_city" if region_type == "city" else "water"
	if region_type == "city":
		return "city"
	if region_type == "town" or terrain.find("town") >= 0:
		return "town"
	if terrain.find("garden") >= 0:
		return "flower"
	if terrain.find("forest") >= 0 or terrain.find("bamboo") >= 0:
		return "forest"
	if terrain.find("desert") >= 0 or terrain.find("plateau") >= 0:
		return "desert"
	if terrain.find("spring") >= 0 or terrain.find("bath") >= 0:
		return "spring"
	if _is_mountain_terrain(terrain):
		return "mountain"
	if terrain.find("mound") >= 0:
		return "mound"
	if terrain.find("field") >= 0 or terrain.find("plain") >= 0 or terrain.find("town") >= 0:
		return "plain"
	return "plain"

func _is_water_terrain(terrain: String) -> bool:
	return (
		terrain.find("water") >= 0
		or terrain.find("river") >= 0
		or terrain.find("lake") >= 0
		or terrain.find("canal") >= 0
		or terrain.find("marsh") >= 0
		or terrain.find("ford") >= 0
		or terrain.find("tide") >= 0
		or terrain.find("weir") >= 0
	)

func _is_mountain_terrain(terrain: String) -> bool:
	return (
		terrain.find("mountain") >= 0
		or terrain.find("cliff") >= 0
		or terrain.find("pass") >= 0
		or terrain.find("gorge") >= 0
		or terrain.find("valley") >= 0
	)

func _draw_time_tint(canvas: Rect2) -> void:
	# alpha 预算：白天几乎不着色（<=0.05），只有夜间才允许压暗（夜景需要）。
	if hour < 5.0 or hour >= 21.0:
		_draw_gradient_bar(canvas, 0.0, canvas.size.y, Color(0.06, 0.10, 0.22, 0.24), Color(0.03, 0.05, 0.12, 0.14), 2)
	elif hour < 7.0:
		draw_rect(canvas, Color(0.62, 0.44, 0.28, 0.050), true)
	elif hour >= 18.0:
		draw_rect(canvas, Color(0.66, 0.42, 0.24, 0.055), true)
	elif hour >= 12.0 and hour < 15.0:
		draw_rect(canvas, Color(1.0, 0.92, 0.66, 0.022), true)

func _is_daylight() -> bool:
	return hour >= 5.8 and hour < 18.4

func _is_overcast() -> bool:
	return weather in ["细雨", "阴雨", "暴雨", "雷暴", "飞雪", "大雪", "薄雾", "大雾", "多云"]

func _draw_gradient_bar(canvas: Rect2, y0: float, y1: float, color_top: Color, color_bottom: Color, steps: int = 16) -> void:
	# 使用 draw_polygon 顶点色渐变覆盖全区域，避免多条 draw_rect 之间产生 alpha 重叠接缝。
	# 网格线根因：之前用 step_h + 1.0 的 draw_rect，相邻段 1px 重叠造成 alpha 倍增 → 全场等距横线。
	if steps < 1:
		steps = 1
	var height := y1 - y0
	if height <= 0.0 or canvas.size.x <= 0.5:
		return
	# 用 4 个顶点（矩形）+ 顶点色渐变，一次完成过渡，无接缝
	var points := PackedVector2Array([
		Vector2(canvas.position.x, y0),
		Vector2(canvas.position.x + canvas.size.x, y0),
		Vector2(canvas.position.x + canvas.size.x, y1),
		Vector2(canvas.position.x, y1)
	])
	var colors := PackedColorArray([
		color_top,
		color_top,
		color_bottom,
		color_bottom
	])
	draw_polygon(points, colors)

func _draw_sky_grade(canvas: Rect2) -> void:
	# 天空/远景色调：只作用于画面顶部 25%，并在 25%~32% 之间渐隐到 0。
	# 禁止整屏铺色——整屏铺色就是把画面压成一片棕褐色的元凶。
	var top_color := Color(0.92, 0.82, 0.64, 0.075)
	var bottom_color := Color(0.30, 0.38, 0.48, 0.030)
	if hour < 6.5:
		top_color = Color(0.62, 0.46, 0.62, 0.070)
		bottom_color = Color(0.16, 0.22, 0.38, 0.090)
	elif hour < 10.0:
		top_color = Color(1.0, 0.90, 0.70, 0.090)
		bottom_color = Color(0.34, 0.42, 0.50, 0.026)
	elif hour < 15.5:
		top_color = Color(1.0, 0.95, 0.80, 0.070)
		bottom_color = Color(0.34, 0.42, 0.52, 0.022)
	elif hour < 18.6:
		top_color = Color(1.0, 0.78, 0.52, 0.110)
		bottom_color = Color(0.30, 0.32, 0.42, 0.034)
	else:
		top_color = Color(0.24, 0.30, 0.56, 0.120)
		bottom_color = Color(0.10, 0.14, 0.26, 0.045)
	# 顶部 25% 铺色 + 25%→32% 渐隐到 0
	_draw_gradient_bar(canvas, 0.0, canvas.size.y * 0.25, top_color, bottom_color, 2)
	_draw_gradient_bar(canvas, canvas.size.y * 0.25, canvas.size.y * 0.32, bottom_color, Color(bottom_color.r, bottom_color.g, bottom_color.b, 0.0), 2)
	# 先前提黑位（整屏 +0.082 暖白）已移除：它把整幅画糊成一张旧照片。

func _draw_light_shafts(canvas: Rect2) -> void:
	# 斜射光柱：晴天/黄昏时从左上斜插进街面，配合灰尘粒子做出「有空气」的感觉。
	# 光柱两侧外缘 alpha 0，避免多边形硬边在地面上切出可见直线。
	var warmth := 0.5 + sin(phase * 0.21) * 0.06
	var base_alpha := (0.026 if hour < 17.0 else 0.040) * warmth
	var drift := sin(phase * 0.14) * 40.0
	for i in range(4):
		var start_x := canvas.size.x * (0.06 + float(i) * 0.24) + drift * (0.4 + float(i) * 0.16)
		var width := canvas.size.x * (0.055 + float(i % 2) * 0.030)
		var skew := canvas.size.x * (0.26 + float(i) * 0.05)
		var top_alpha := base_alpha * (0.55 + float(i % 2) * 0.25)
		# 8 顶点：左右两侧外扩，外缘 alpha=0 让边界消除
		var band_out := width * 0.35
		var skew_out := skew * 0.30
		var bottom_y := canvas.size.y * 0.92
		var points := PackedVector2Array([
			Vector2(start_x - band_out, -20.0),                    # 左上外
			Vector2(start_x, -20.0),                               # 左上
			Vector2(start_x + width, -20.0),                       # 右上
			Vector2(start_x + width + band_out, -20.0),            # 右上外
			Vector2(start_x + width + band_out + skew + skew_out, bottom_y),  # 右下外
			Vector2(start_x + width + skew, bottom_y),             # 右下
			Vector2(start_x + skew * 0.92, bottom_y),              # 左下
			Vector2(start_x + skew * 0.92 - skew_out * 0.7, bottom_y),  # 左下外
		])
		var colors := PackedColorArray([
			Color(1.0, 0.92, 0.68, 0.0),          # 左上外
			Color(1.0, 0.92, 0.68, top_alpha),    # 左上
			Color(1.0, 0.92, 0.68, top_alpha * 0.85),  # 右上
			Color(1.0, 0.92, 0.68, 0.0),          # 右上外
			Color(1.0, 0.88, 0.60, 0.0),          # 右下外
			Color(1.0, 0.88, 0.60, 0.004),        # 右下
			Color(1.0, 0.88, 0.60, 0.006),        # 左下
			Color(1.0, 0.88, 0.60, 0.0),          # 左下外
		])
		draw_polygon(points, colors)

func _draw_ambient_motes(canvas: Rect2) -> void:
	# 空气里的浮尘 / 光点：数量和对比度都做足，远景才有「活物在呼吸」的观感。
	var night := hour < 6.4 or hour >= 19.2
	var mote_color := Color(0.66, 0.80, 1.0) if night else Color(1.0, 0.90, 0.66)
	var count := 64
	var span_x := canvas.size.x + 80.0
	var span_y := canvas.size.y + 80.0
	for i in range(count):
		var seed_f := float(i)
		var speed := 5.0 + fmod(seed_f * 3.7, 11.0)
		var x := fposmod(seed_f * 197.0 + phase * speed + sin(phase * 0.42 + seed_f) * 26.0, span_x) - 40.0
		var rise := 4.0 + fmod(seed_f * 5.3, 9.0)
		var y := fposmod(seed_f * 131.0 - phase * rise + sin(phase * 0.55 + seed_f * 1.7) * 18.0, span_y) - 40.0
		var depth := fmod(seed_f * 7.1, 10.0) / 10.0
		var radius := 0.7 + depth * 1.9
		var twinkle := 0.55 + sin(phase * (1.1 + depth) + seed_f * 2.3) * 0.45
		var alpha := (0.045 + depth * 0.125) * (0.55 + twinkle * 0.55)
		if night:
			alpha *= 0.75
		draw_circle(Vector2(x, y), radius, Color(mote_color.r, mote_color.g, mote_color.b, alpha))
		if depth > 0.86 and twinkle > 0.82:
			draw_circle(Vector2(x, y), radius * 2.6, Color(mote_color.r, mote_color.g, mote_color.b, alpha * 0.22))

func _draw_ground_air(canvas: Rect2) -> void:
	# 贴近地面的一层空气：用一个平滑的「底部渐浓」渐变打底，再叠 3 团极淡的滚动尘埃。
	# 关键是不能用硬边横条，否则画面上会出现一条条浅色条纹（比空地板更难看）。
	var theme := _region_theme()
	# 颜色一律走冷灰青（不再用暖棕，暖棕叠加会把地面糊成一片褐色）
	var band := Color(0.55, 0.60, 0.62)
	if theme == "water" or theme == "water_city" or theme == "water_sect":
		band = Color(0.52, 0.66, 0.70)
	elif theme == "forest" or theme == "flower" or theme == "flower_sect":
		band = Color(0.54, 0.64, 0.54)
	elif theme == "snow" or theme == "snow_sect":
		band = Color(0.62, 0.70, 0.78)
	elif theme == "desert":
		band = Color(0.70, 0.64, 0.52)
	var strength := 1.0
	if weather in ["薄雾", "大雾"]:
		strength = 1.85
	elif weather in ["细雨", "阴雨", "暴雨", "雷暴"]:
		strength = 1.40
	elif hour < 6.4 or hour >= 19.2:
		strength = 1.30
	# alpha 预算：只影响下半部（y>0.52），底部峰值 <=0.10
	var top_alpha := 0.0
	var bottom_alpha := (0.072 if _is_daylight() else 0.090) * strength
	bottom_alpha = minf(bottom_alpha, 0.10)
	_draw_gradient_bar(canvas, canvas.size.y * 0.52, canvas.size.y, Color(band.r, band.g, band.b, top_alpha), Color(band.r, band.g, band.b, bottom_alpha), 2)
	# 滚动尘埃团：大而极淡，缓慢横移，让地面有「被风扫过」的层次
	for i in range(3):
		var t := float(i) / 3.0
		var cx := fposmod(float(i) * 421.0 + phase * (6.0 + t * 4.0), canvas.size.x + 520.0) - 260.0
		var cy := canvas.size.y * (0.80 + t * 0.13) + sin(phase * 0.37 + float(i)) * 6.0
		var radius := 190.0 + t * 120.0
		draw_circle(Vector2(cx, cy), radius, Color(band.r, band.g, band.b, 0.010 * strength))
		draw_circle(Vector2(cx + radius * 0.55, cy + radius * 0.10), radius * 0.62, Color(band.r, band.g, band.b, 0.008 * strength))
	# 地面反光：底部极淡的冷色高光（暖色会重新把地面拉回褐色）
	if _is_daylight():
		_draw_gradient_bar(canvas, canvas.size.y * 0.84, canvas.size.y, Color(0.86, 0.90, 0.92, 0.0), Color(0.86, 0.90, 0.92, 0.016), 2)

func _draw_weather(canvas: Rect2) -> void:
	match weather:
		"细雨":
			_draw_rain(canvas)
		"飞雪":
			_draw_snow(canvas)
		"薄雾":
			_draw_fog(canvas, 0.12)
		"多云":
			_draw_cloud_shadows(canvas)
		_:
			_draw_sun_wash(canvas)

func _draw_region_motif(canvas: Rect2) -> void:
	match _region_theme():
		"water_city":
			_draw_water_mist(canvas, 0.78)
			_draw_lantern_glows(canvas, 0.56)
		"water":
			_draw_water_mist(canvas, 1.0)
		"city":
			_draw_lantern_glows(canvas, 0.78)
		"town":
			_draw_town_market_motes(canvas)
		"mountain":
			_draw_mountain_clouds(canvas)
		"forest":
			_draw_leaf_drift(canvas, Color(0.44, 0.66, 0.32, 0.24), 54)
		"flower":
			_draw_flower_petals(canvas)
		"desert":
			_draw_sand_drift(canvas)
		"spring":
			_draw_spring_steam(canvas)
		"mound":
			_draw_mound_wisps(canvas)
		"snow":
			_draw_snow_glimmer(canvas, 0.72)
		"snow_sect":
			_draw_snow_glimmer(canvas, 1.0)
			_draw_sect_aura(canvas, Color(0.62, 0.82, 1.0, 0.10), Color(0.94, 0.98, 1.0, 0.34))
		"flame_sect":
			_draw_ember_drift(canvas)
			_draw_sect_aura(canvas, Color(0.88, 0.22, 0.08, 0.10), Color(1.0, 0.60, 0.24, 0.36))
		"shadow_sect":
			_draw_shadow_wisps(canvas)
			_draw_sect_aura(canvas, Color(0.12, 0.08, 0.18, 0.13), Color(0.58, 0.40, 0.88, 0.28))
		"flower_sect":
			_draw_flower_petals(canvas)
			_draw_sect_aura(canvas, Color(0.86, 0.40, 0.68, 0.10), Color(1.0, 0.82, 0.92, 0.32))
		"water_sect":
			_draw_water_mist(canvas, 0.88)
			_draw_sect_aura(canvas, Color(0.24, 0.58, 0.72, 0.10), Color(0.76, 0.96, 1.0, 0.30))
		"daoist_sect":
			_draw_mountain_clouds(canvas)
			_draw_sect_aura(canvas, Color(0.40, 0.58, 0.52, 0.10), Color(0.88, 0.92, 0.76, 0.28))
		"sect":
			_draw_sect_aura(canvas, Color(0.72, 0.56, 0.22, 0.08), Color(1.0, 0.86, 0.38, 0.28))
		_:
			_draw_plain_motes(canvas)

	var danger := int(region.get("danger", 0))
	if danger >= 4:
		_draw_danger_edges(canvas, float(danger))

func _draw_water_mist(canvas: Rect2, strength: float) -> void:
	for i in range(8):
		var y := fposmod(float(i * 83) + phase * (9.0 + float(i % 3) * 1.7), canvas.size.y + 80.0) - 40.0
		var x_shift := sin(phase * 0.31 + float(i) * 1.7) * 58.0
		var width := canvas.size.x * (0.36 + float(i % 3) * 0.11)
		var alpha := (0.040 + float(i % 2) * 0.014) * strength
		draw_rect(Rect2(Vector2(x_shift - 80.0, y), Vector2(width, 18.0)), Color(0.72, 0.86, 0.88, alpha), true)
		draw_line(Vector2(x_shift + 18.0, y + 14.0), Vector2(x_shift + width - 42.0, y + 10.0), Color(0.78, 0.92, 0.94, alpha * 1.35), 1.1)
	for i in range(18):
		var x := fposmod(float(i * 137) + phase * 24.0, canvas.size.x + 70.0) - 35.0
		var y := 92.0 + fposmod(float(i * 71), max(canvas.size.y - 160.0, 80.0))
		var flicker := 0.5 + sin(phase * 1.8 + float(i)) * 0.5
		draw_line(Vector2(x - 8.0, y), Vector2(x + 12.0, y - 2.0), Color(0.86, 0.96, 1.0, (0.075 + flicker * 0.030) * strength), 1.15)

func _draw_lantern_glows(canvas: Rect2, strength: float) -> void:
	for i in range(13):
		var x := fposmod(float(i * 173) + sin(phase * 0.45 + float(i)) * 18.0, canvas.size.x + 96.0) - 48.0
		var y := 66.0 + fposmod(float(i * 91), max(canvas.size.y - 132.0, 96.0))
		var pulse := 0.5 + sin(phase * 2.2 + float(i) * 0.8) * 0.5
		draw_circle(Vector2(x, y), 18.0 + pulse * 5.0, Color(1.0, 0.62, 0.30, 0.026 * strength))
		draw_circle(Vector2(x, y), 4.0, Color(1.0, 0.80, 0.40, 0.070 * strength))
		draw_line(Vector2(x, y - 12.0), Vector2(x, y - 22.0), Color(0.45, 0.24, 0.10, 0.18 * strength), 1.0)

func _draw_town_market_motes(canvas: Rect2) -> void:
	_draw_lantern_glows(canvas, 0.42)
	for i in range(26):
		var x := fposmod(float(i * 109) + phase * 12.0, canvas.size.x + 48.0) - 24.0
		var y := 84.0 + fposmod(float(i * 73), max(canvas.size.y - 144.0, 96.0))
		var alpha := 0.08 + sin(phase * 1.3 + float(i)) * 0.025
		draw_circle(Vector2(x, y), 1.8, Color(0.96, 0.78, 0.36, alpha))
		if i % 4 == 0:
			draw_line(Vector2(x - 9.0, y + 7.0), Vector2(x + 10.0, y + 5.0), Color(0.78, 0.62, 0.38, 0.075), 1.0)

func _draw_mountain_clouds(canvas: Rect2) -> void:
	for i in range(7):
		var y := 42.0 + fposmod(float(i * 77) + phase * 7.0, canvas.size.y * 0.62)
		var x := fposmod(float(i * 211) + phase * (12.0 + float(i % 2) * 3.0), canvas.size.x + 260.0) - 160.0
		var alpha := 0.038 + float(i % 3) * 0.009
		draw_rect(Rect2(Vector2(x, y), Vector2(canvas.size.x * 0.44, 24.0)), Color(0.76, 0.80, 0.76, alpha), true)
		draw_circle(Vector2(x + 34.0, y + 13.0), 28.0, Color(0.78, 0.82, 0.78, alpha * 0.9))
		draw_circle(Vector2(x + 122.0, y + 9.0), 36.0, Color(0.72, 0.76, 0.74, alpha * 0.75))

func _draw_leaf_drift(canvas: Rect2, color: Color, count: int) -> void:
	for i in range(count):
		var x := fposmod(float(i * 89) + phase * (20.0 + float(i % 5) * 3.0), canvas.size.x + 60.0) - 30.0
		var y := fposmod(float(i * 47) + sin(phase * 0.8 + float(i)) * 34.0, canvas.size.y + 40.0) - 20.0
		var sway := sin(phase * 1.4 + float(i) * 0.6) * 5.0
		draw_line(Vector2(x, y), Vector2(x + 5.0 + sway, y + 7.0), color, 1.35)
		draw_circle(Vector2(x + sway * 0.25, y + 3.0), 1.2, color)

func _draw_flower_petals(canvas: Rect2) -> void:
	_draw_leaf_drift(canvas, Color(0.96, 0.74, 0.78, 0.24), 36)
	for i in range(28):
		var x := fposmod(float(i * 127) + phase * 18.0, canvas.size.x + 50.0) - 25.0
		var y := fposmod(float(i * 61) + phase * (10.0 + float(i % 4)), canvas.size.y + 50.0) - 25.0
		var radius := 1.4 + float(i % 3) * 0.45
		draw_circle(Vector2(x, y), radius, Color(1.0, 0.86, 0.88, 0.23))

func _draw_sand_drift(canvas: Rect2) -> void:
	draw_rect(canvas, Color(0.32, 0.22, 0.10, 0.045), true)
	for i in range(42):
		var x := fposmod(float(i * 113) + phase * 56.0, canvas.size.x + 150.0) - 75.0
		var y := fposmod(float(i * 67) + phase * 10.0, canvas.size.y + 60.0) - 30.0
		var length := 24.0 + float(i % 5) * 8.0
		draw_line(Vector2(x, y), Vector2(x + length, y - 8.0), Color(0.88, 0.70, 0.42, 0.12), 1.0)

func _draw_spring_steam(canvas: Rect2) -> void:
	for i in range(10):
		var y := fposmod(float(i * 67) - phase * (13.0 + float(i % 3) * 2.0), canvas.size.y + 80.0) - 40.0
		var x := fposmod(float(i * 151) + sin(phase + float(i)) * 52.0, canvas.size.x + 120.0) - 60.0
		draw_circle(Vector2(x, y), 38.0 + float(i % 3) * 12.0, Color(0.92, 0.82, 0.68, 0.032))
		draw_rect(Rect2(Vector2(x - 38.0, y - 8.0), Vector2(92.0, 18.0)), Color(0.92, 0.86, 0.72, 0.042), true)

func _draw_mound_wisps(canvas: Rect2) -> void:
	for i in range(12):
		var x := fposmod(float(i * 149) + sin(phase * 0.6 + float(i)) * 35.0, canvas.size.x + 90.0) - 45.0
		var y := fposmod(float(i * 73) - phase * 12.0, canvas.size.y + 70.0) - 35.0
		draw_line(Vector2(x, y), Vector2(x + 24.0, y - 16.0), Color(0.56, 0.58, 0.52, 0.095), 1.1)
		draw_circle(Vector2(x + 28.0, y - 18.0), 8.0, Color(0.30, 0.34, 0.32, 0.045))

func _draw_snow_glimmer(canvas: Rect2, strength: float) -> void:
	draw_rect(canvas, Color(0.62, 0.70, 0.78, 0.030 * strength), true)
	for i in range(16):
		var x := fposmod(float(i * 131) + sin(phase * 0.7 + float(i)) * 20.0, canvas.size.x + 50.0) - 25.0
		var y := fposmod(float(i * 59) + phase * (7.0 + float(i % 4)), canvas.size.y + 50.0) - 25.0
		var alpha := (0.040 + sin(phase * 2.0 + float(i)) * 0.010) * strength
		draw_line(Vector2(x - 4.0, y), Vector2(x + 4.0, y), Color(0.92, 0.98, 1.0, alpha), 1.0)
		draw_line(Vector2(x, y - 4.0), Vector2(x, y + 4.0), Color(0.92, 0.98, 1.0, alpha), 1.0)

func _draw_sect_aura(canvas: Rect2, wash: Color, spark: Color) -> void:
	draw_rect(canvas, wash, true)
	var center := Vector2(canvas.size.x * 0.52, canvas.size.y * 0.55)
	for i in range(4):
		var radius := 82.0 + float(i) * 46.0 + sin(phase * 0.7 + float(i)) * 5.0
		draw_arc(center, radius, phase * 0.22 + float(i), phase * 0.22 + float(i) + PI * 1.38, 96, spark, 1.25, true)
	for i in range(18):
		var angle := phase * (0.26 + float(i % 3) * 0.03) + float(i) * TAU / 18.0
		var radius := 80.0 + float(i % 5) * 34.0
		var point := center + Vector2(cos(angle), sin(angle)) * radius
		if canvas.has_point(point):
			draw_circle(point, 2.0 + float(i % 3) * 0.45, spark)

func _draw_ember_drift(canvas: Rect2) -> void:
	for i in range(40):
		var x := fposmod(float(i * 97) + sin(phase * 1.2 + float(i)) * 20.0, canvas.size.x + 60.0) - 30.0
		var y := fposmod(float(i * 43) - phase * (22.0 + float(i % 5) * 3.0), canvas.size.y + 50.0) - 25.0
		var alpha := 0.16 + sin(phase * 1.8 + float(i)) * 0.05
		draw_circle(Vector2(x, y), 1.5 + float(i % 3) * 0.5, Color(1.0, 0.46, 0.16, alpha))

func _draw_shadow_wisps(canvas: Rect2) -> void:
	draw_rect(canvas, Color(0.03, 0.02, 0.05, 0.075), true)
	for i in range(16):
		var x := fposmod(float(i * 151) + phase * 10.0, canvas.size.x + 130.0) - 65.0
		var y := fposmod(float(i * 79) + sin(phase * 0.7 + float(i)) * 40.0, canvas.size.y + 80.0) - 40.0
		draw_rect(Rect2(Vector2(x, y), Vector2(118.0, 10.0)), Color(0.18, 0.12, 0.26, 0.060), true)
		draw_line(Vector2(x + 12.0, y + 9.0), Vector2(x + 94.0, y - 12.0), Color(0.28, 0.18, 0.36, 0.085), 1.1)

func _draw_plain_motes(canvas: Rect2) -> void:
	# 旷野/平地的风纹：几条极淡的弧线扫过地面，暗示有风在走。
	if not _is_daylight():
		return
	for i in range(6):
		var t := fposmod(float(i) * 0.19 + phase * 0.022, 1.0)
		var y := canvas.size.y * (0.55 + t * 0.42)
		var x := fposmod(float(i) * 231.0 + phase * 26.0, canvas.size.x + 260.0) - 130.0
		draw_line(Vector2(x, y), Vector2(x + 150.0, y - 9.0), Color(0.94, 0.86, 0.66, 0.045), 1.4)

func _draw_danger_edges(canvas: Rect2, danger: float) -> void:
	var alpha: float = min(0.10, 0.022 * danger)
	for i in range(5):
		var y := fposmod(float(i * 137) + phase * 19.0, canvas.size.y + 70.0) - 35.0
		draw_line(Vector2(0.0, y), Vector2(canvas.size.x, y - 26.0), Color(0.46, 0.05, 0.03, alpha), 1.25)

func _draw_rain(canvas: Rect2) -> void:
	draw_rect(canvas, Color(0.06, 0.10, 0.13, 0.13), true)
	for i in range(105):
		var x := fposmod(float(i * 73) + phase * 220.0, canvas.size.x + 90.0) - 45.0
		var y := fposmod(float(i * 41) + phase * 350.0, canvas.size.y + 80.0) - 40.0
		draw_line(Vector2(x, y), Vector2(x - 11.0, y + 28.0), Color(0.74, 0.86, 0.92, 0.30), 1.15)
	for i in range(8):
		var y_band := fposmod(float(i * 91) + phase * 12.0, canvas.size.y + 80.0) - 40.0
		draw_rect(Rect2(Vector2(0, y_band), Vector2(canvas.size.x, 22)), Color(0.58, 0.70, 0.76, 0.035), true)

func _draw_snow(canvas: Rect2) -> void:
	draw_rect(canvas, Color(0.12, 0.18, 0.24, 0.11), true)
	for i in range(85):
		var x := fposmod(float(i * 97) + sin(phase + float(i)) * 28.0, canvas.size.x + 50.0) - 25.0
		var y := fposmod(float(i * 53) + phase * (24.0 + float(i % 5) * 4.0), canvas.size.y + 60.0) - 30.0
		var radius := 1.1 + float(i % 4) * 0.35
		draw_circle(Vector2(x, y), radius, Color(1.0, 1.0, 1.0, 0.34))
	_draw_fog(canvas, 0.055)

func _draw_fog(canvas: Rect2, alpha: float) -> void:
	for i in range(7):
		var y := fposmod(float(i * 93) + phase * 9.0, canvas.size.y + 90.0) - 45.0
		var x_shift := sin(phase * 0.35 + float(i)) * 42.0
		draw_rect(Rect2(Vector2(x_shift - 60.0, y), Vector2(canvas.size.x + 120.0, 34.0)), Color(0.82, 0.84, 0.76, alpha), true)

func _draw_cloud_shadows(canvas: Rect2) -> void:
	for i in range(5):
		var x := fposmod(float(i * 287) + phase * 18.0, canvas.size.x + 260.0) - 160.0
		var y := 70.0 + float(i * 93 % 420)
		draw_circle(Vector2(x, y), 90.0, Color(0.03, 0.04, 0.04, 0.045))
		draw_circle(Vector2(x + 70.0, y + 20.0), 110.0, Color(0.03, 0.04, 0.04, 0.038))

func _draw_sun_wash(canvas: Rect2) -> void:
	# 晴天 / 黄昏的太阳光斑：由内向外多层递减，边缘柔和、中心可见但不刺眼。
	if hour < 6.0 or hour >= 19.4:
		return
	var dusk := clampf(absf(hour - 12.0) / 7.0, 0.0, 1.0)
	var center := Vector2(canvas.size.x * (0.78 - dusk * 0.18), canvas.size.y * (0.12 + dusk * 0.16))
	var tint := Color(1.0, 0.86, 0.52).lerp(Color(1.0, 0.66, 0.38), dusk)
	for i in range(7):
		var fade := 1.0 - float(i) / 7.0
		draw_circle(center, 70.0 + float(i) * 46.0, Color(tint.r, tint.g, tint.b, 0.052 * fade * fade))
	if dusk > 0.45:
		draw_rect(canvas, Color(tint.r, tint.g * 0.84, tint.b * 0.7, 0.030 * dusk), true)

func _draw_vignette(canvas: Rect2) -> void:
	# 四边渐隐暗角：必须用渐变而不是硬矩形，否则画面上会出现「黑边色块」。
	# 左右侧同样改用顶点色多边形，避免竖条 1px 重叠 → 垂直网格线。
	var night := hour < 6.0 or hour >= 20.0
	var edge_alpha := 0.135 if night else 0.082
	_draw_gradient_bar(canvas, 0.0, canvas.size.y * 0.26, Color(0.0, 0.0, 0.0, edge_alpha), Color(0.0, 0.0, 0.0, 0.0), 20)
	_draw_gradient_bar(canvas, canvas.size.y * 0.72, canvas.size.y, Color(0.0, 0.0, 0.0, 0.0), Color(0.0, 0.0, 0.0, edge_alpha * 1.15), 20)
	var side_width := canvas.size.x * 0.20
	_draw_side_vignette(canvas, side_width, edge_alpha * 0.92, true)
	_draw_side_vignette(canvas, side_width, edge_alpha * 0.92, false)
	# 底部 0~12% 前景暗部：把镜头 offset 腾出来的空地板压住，同时给画面一条「收边」。
	_draw_bottom_foreground_edge(canvas)

func _draw_bottom_foreground_edge(canvas: Rect2) -> void:
	# 只作用于最底部 14%，峰值 <=0.16，中间是渐变，不留硬边。
	var y0 := canvas.size.y * 0.86
	_draw_gradient_bar(canvas, y0, canvas.size.y, Color(0.03, 0.025, 0.022, 0.0), Color(0.02, 0.016, 0.014, 0.075), 2)
	# 前景剪影道具：贴着底边的暗部色块，制造「镜头外还有东西」的纵深。
	var props: Array[Vector3] = [
		Vector3(canvas.size.x * 0.06, canvas.size.y * 1.02, 74.0),
		Vector3(canvas.size.x * 0.93, canvas.size.y * 1.05, 96.0)
	]
	for prop in props:
		var cx: float = prop.x
		var cy: float = prop.y
		var r: float = prop.z
		for i in range(3):
			var shrink := 1.0 - float(i) * 0.26
			draw_circle(Vector2(cx, cy), r * shrink, Color(0.035, 0.028, 0.024, 0.10 - float(i) * 0.026))

func _draw_side_vignette(canvas: Rect2, side_width: float, base_alpha: float, from_left: bool) -> void:
	# 三列顶点色（边缘深 → 中段淡 → 外侧透明），一次 draw_polygon 完成，无接缝。
	var x_edge := canvas.position.x if from_left else canvas.position.x + canvas.size.x
	var dir := 1.0 if from_left else -1.0
	var x0 := x_edge
	var x1 := x_edge + dir * side_width * 0.42
	var x2 := x_edge + dir * side_width
	var y0 := canvas.position.y
	var y1 := canvas.position.y + canvas.size.y
	var cols: Array[Color] = [
		Color(0.0, 0.0, 0.0, base_alpha),
		Color(0.0, 0.0, 0.0, base_alpha * 0.34),
		Color(0.0, 0.0, 0.0, 0.0)
	]
	var xs := [x0, x1, x2]
	for i in range(2):
		var points := PackedVector2Array([
			Vector2(xs[i], y0),
			Vector2(xs[i + 1], y0),
			Vector2(xs[i + 1], y1),
			Vector2(xs[i], y1)
		])
		var colors := PackedColorArray([cols[i], cols[i + 1], cols[i + 1], cols[i]])
		draw_polygon(points, colors)

func _draw_depth_haze(canvas: Rect2) -> void:
	if region.is_empty() or canvas.size.x <= 0.5 or canvas.size.y <= 0.5:
		return
	var theme := _region_theme()
	# 冷灰青雾带，只在上半部，峰值 <=0.045；横带用顶点色渐变，避免硬边直线。
	_draw_gradient_bar(canvas, 0.0, canvas.size.y * 0.22, Color(0.62, 0.68, 0.70, 0.045), Color(0.62, 0.68, 0.70, 0.0), 2)
	for i in range(2):
		var band_y := canvas.size.y * (0.20 + float(i) * 0.13) + sin(phase * 0.22 + float(i)) * 8.0
		var band_h := 26.0 + float(i % 2) * 14.0
		_draw_gradient_bar(canvas, band_y - band_h * 0.5, band_y + band_h * 0.5, Color(0.64, 0.70, 0.72, 0.0), Color(0.64, 0.70, 0.72, 0.0), 2)
		_draw_gradient_bar(canvas, band_y - band_h * 0.5, band_y, Color(0.64, 0.70, 0.72, 0.0), Color(0.64, 0.70, 0.72, 0.016), 2)
		_draw_gradient_bar(canvas, band_y, band_y + band_h * 0.5, Color(0.64, 0.70, 0.72, 0.016), Color(0.64, 0.70, 0.72, 0.0), 2)
	match theme:
		"city", "town", "water_city":
			_draw_foreground_eaves(canvas)
		"forest", "flower", "flower_sect":
			_draw_foreground_canopy(canvas, Color(0.02, 0.05, 0.025, 0.18))
		"mountain", "snow", "snow_sect", "daoist_sect":
			_draw_foreground_mountain_mist(canvas)
		"desert":
			_draw_foreground_sand_veil(canvas)
		"sect", "flame_sect", "shadow_sect", "water_sect":
			_draw_foreground_eaves(canvas, 0.12)
			_draw_foreground_canopy(canvas, Color(0.02, 0.025, 0.018, 0.10))
		_:
			_draw_low_ground_shadow(canvas, 0.055)

func _draw_foreground_eaves(canvas: Rect2, strength: float = 0.16) -> void:
	var top_y := canvas.size.y * 0.055
	for i in range(6):
		var x := float(i) * canvas.size.x / 5.0 - 80.0 + sin(phase * 0.14 + float(i)) * 8.0
		var width := canvas.size.x * 0.22
		var points := PackedVector2Array([
			Vector2(x, top_y),
			Vector2(x + width * 0.50, top_y - 28.0),
			Vector2(x + width, top_y),
			Vector2(x + width - 18.0, top_y + 20.0),
			Vector2(x + 18.0, top_y + 20.0)
		])
		var colors := PackedColorArray([
			Color(0.04, 0.025, 0.014, strength),
			Color(0.12, 0.07, 0.032, strength * 0.72),
			Color(0.04, 0.025, 0.014, strength),
			Color(0.02, 0.012, 0.008, strength * 1.15),
			Color(0.02, 0.012, 0.008, strength * 1.15)
		])
		draw_polygon(points, colors)
		draw_line(Vector2(x + 16.0, top_y + 20.0), Vector2(x + width - 16.0, top_y + 20.0), Color(0.82, 0.58, 0.28, strength * 0.45), 1.2)
	_draw_low_ground_shadow(canvas, strength * 0.62)

func _draw_foreground_canopy(canvas: Rect2, color: Color) -> void:
	var top_points := PackedVector2Array([
		Vector2(0, 0),
		Vector2(canvas.size.x, 0),
		Vector2(canvas.size.x, canvas.size.y * 0.12),
		Vector2(canvas.size.x * 0.82, canvas.size.y * 0.09),
		Vector2(canvas.size.x * 0.68, canvas.size.y * 0.15),
		Vector2(canvas.size.x * 0.52, canvas.size.y * 0.10),
		Vector2(canvas.size.x * 0.34, canvas.size.y * 0.17),
		Vector2(canvas.size.x * 0.18, canvas.size.y * 0.10),
		Vector2(0, canvas.size.y * 0.14)
	])
	var colors := PackedColorArray()
	for _point in top_points:
		colors.append(color)
	draw_polygon(top_points, colors)
	for i in range(10):
		var x := fposmod(float(i * 149) + sin(phase * 0.18 + float(i)) * 16.0, canvas.size.x + 80.0) - 40.0
		var y := canvas.size.y * (0.05 + float(i % 4) * 0.035)
		draw_line(Vector2(x, y - 30.0), Vector2(x + 18.0, y + 42.0), Color(color.r, color.g, color.b, color.a * 0.70), 2.0)
		draw_line(Vector2(x + 18.0, y + 5.0), Vector2(x + 48.0, y - 18.0), Color(color.r, color.g, color.b, color.a * 0.50), 1.5)
	_draw_low_ground_shadow(canvas, color.a * 0.35)

func _draw_foreground_mountain_mist(canvas: Rect2) -> void:
	for i in range(5):
		var y := canvas.size.y * (0.12 + float(i) * 0.12) + sin(phase * 0.18 + float(i)) * 10.0
		draw_rect(Rect2(Vector2(-80.0, y), Vector2(canvas.size.x + 160.0, 18.0)), Color(0.78, 0.80, 0.76, 0.045), true)
	draw_rect(Rect2(Vector2(0, canvas.size.y * 0.78), Vector2(canvas.size.x, canvas.size.y * 0.22)), Color(0.04, 0.045, 0.048, 0.055), true)

func _draw_foreground_sand_veil(canvas: Rect2) -> void:
	for i in range(5):
		var y := canvas.size.y * (0.18 + float(i) * 0.13)
		var x := fposmod(phase * (18.0 + float(i) * 2.0), 96.0) - 96.0
		draw_line(Vector2(x, y), Vector2(canvas.size.x + x + 140.0, y - 34.0), Color(0.76, 0.58, 0.32, 0.055), 5.0)
	_draw_low_ground_shadow(canvas, 0.045)

func _draw_low_ground_shadow(canvas: Rect2, alpha: float) -> void:
	# 前景地面压暗：从 y=72% 到屏幕底部渐变加深，让画面有「近景更暗」的纵深
	_draw_gradient_bar(canvas, canvas.size.y * 0.74, canvas.size.y, Color(0.0, 0.0, 0.0, alpha * 0.35), Color(0.02, 0.015, 0.02, alpha * 2.1), 14)
