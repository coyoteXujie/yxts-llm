extends Node2D
## 街面陈设层 (Street dressing)
##
## 成因记录：手绘街景（scene_<region>_v2.png）只画到「店铺台阶底部」为止，
## 台阶下方到地图底边是一整条**没有任何笔触**的平面——屏幕下方那一条
## 灰褐色「空地带」就是它。这一层专门补街面上的一切细节：石板、接缝、
## 水洼反光、街边杂物、灯下暖光、近景压深。
##
## 坐标约定（踩过的坑，别再改错）：
##   * 手绘街景的台阶底线在世界坐标 y ≈ 0.735 * map_h（本文件 PAVEMENT_TOP_RATIO）。
##     早期写的是 0.505，于是石板缝全画到店铺立面上去了，街面反而还是空的。
##   * 相机 zoom 约 0.98，屏幕上一像素 ≈ 一世界像素；这条可见街面只有
##     0.735*H ~ 0.81*H 这一小段（约 100px），所以细节密度必须按「可见带」
##     来排，不能按整块 500px 高的区域平均摊——摊下去的道具全埋在 HUD 黑条里。
##
## 只画程序化低透明度内容，不参与逻辑，不影响碰撞与寻路。
## 由 local_area_map.gd 创建并 setup()，z_index 放在舞台贴图之上、人物之下。

const TILE_HINT := 48.0

## 手绘街景里「店铺台阶底部」所在的世界坐标比例 —— 街面从这里开始。
const PAVEMENT_TOP_RATIO := 0.735
## 可见街面带的高度比例（相机视野内真正露出来的那一段）。
const VISIBLE_BAND_RATIO := 0.085

var world_size := Vector2(2784.0, 1920.0)
var palette: Dictionary = {}
var region_id := ""


func setup(size: Vector2, region_palette: Dictionary, id: String) -> void:
	world_size = size
	palette = region_palette
	region_id = id
	queue_redraw()


func _ready() -> void:
	if palette.is_empty():
		palette = {
			"floor": Color(0.20, 0.18, 0.15),
			"accent": Color(0.72, 0.58, 0.34),
		}
	# 这一层由 local_area_map 创建；宿主曾经在「宿主还没显示」的时刻调过一次
	# 可见性同步，于是本层被永久留在 visible=false 上（画了但永远看不见，
	# 街面仍然是空的）。这里主动跟随宿主的可见性，免得再被卡死。
	_bind_host_visibility()


func _bind_host_visibility() -> void:
	var host := get_parent() as CanvasItem
	if host == null:
		return
	if not host.visibility_changed.is_connected(_on_host_visibility_changed):
		host.visibility_changed.connect(_on_host_visibility_changed)
	_on_host_visibility_changed()


func _on_host_visibility_changed() -> void:
	var host := get_parent() as CanvasItem
	if host != null:
		visible = host.visible


func _draw() -> void:
	if world_size.x <= 0.0 or world_size.y <= 0.0:
		return
	var floor_color: Color = palette.get("floor", Color(0.20, 0.18, 0.15))
	var accent: Color = palette.get("accent", Color(0.72, 0.58, 0.34))
	var top_y := world_size.y * PAVEMENT_TOP_RATIO
	var band := world_size.y * VISIBLE_BAND_RATIO
	var tile_hint := world_size.y / 40.0

	_draw_ground_wash(top_y, floor_color, accent)
	_draw_light_pools(top_y, band, accent)
	_draw_curb_shadow(top_y, band)
	_draw_paving(top_y, band, floor_color, accent)
	_draw_puddles(top_y, band, floor_color)
	_draw_scatter(top_y, band, floor_color, accent)
	_draw_props(top_y, band, floor_color, accent, tile_hint)
	_draw_near_fade(top_y, band)


## 底色统一：台阶下方整体压成比街景更暗的暖灰，避免出现「一块没有笔触的
## 死平面」和上方手绘街景的色温脱节。往下越来越暗，视线被压回人物身上。
func _draw_ground_wash(top_y: float, floor_color: Color, accent: Color) -> void:
	var bottom_y := world_size.y
	var base := Color(
		floor_color.r * 1.16 + accent.r * 0.10,
		floor_color.g * 1.10 + accent.g * 0.09,
		floor_color.b * 1.02 + accent.b * 0.07
	)
	draw_polygon(
		PackedVector2Array([
			Vector2(0.0, top_y),
			Vector2(world_size.x, top_y),
			Vector2(world_size.x, bottom_y),
			Vector2(0.0, bottom_y),
		]),
		PackedColorArray([
			Color(base.r * 1.10, base.g * 1.10, base.b * 1.08, 0.52),
			Color(base.r * 1.10, base.g * 1.10, base.b * 1.08, 0.52),
			Color(base.r * 0.62, base.g * 0.62, base.b * 0.66, 0.72),
			Color(base.r * 0.62, base.g * 0.62, base.b * 0.66, 0.72),
		])
	)
	# 横向的灯下暖调，让街面偏向屋里的灯火色
	for i in range(3):
		var lane_y := lerpf(top_y, top_y + world_size.y * VISIBLE_BAND_RATIO * 1.6, float(i) / 2.0)
		draw_polygon(
			PackedVector2Array([
				Vector2(0.0, lane_y - world_size.y * 0.022),
				Vector2(world_size.x, lane_y - world_size.y * 0.022),
				Vector2(world_size.x, lane_y + world_size.y * 0.022),
				Vector2(0.0, lane_y + world_size.y * 0.022),
			]),
			PackedColorArray([
				Color(accent.r, accent.g, accent.b, 0.0),
				Color(accent.r, accent.g, accent.b, 0.0),
				Color(accent.r, accent.g, accent.b, 0.10),
				Color(accent.r, accent.g, accent.b, 0.10),
			])
		)


## 台阶根部投影：店铺压在地上的那道暗影，把「墙」和「地」焊在一起。
## 没有这一道，地面永远像贴在立面下方的一张纸。
func _draw_curb_shadow(top_y: float, band: float) -> void:
	var h := band * 0.55
	draw_polygon(
		PackedVector2Array([
			Vector2(0.0, top_y - band * 0.10),
			Vector2(world_size.x, top_y - band * 0.10),
			Vector2(world_size.x, top_y + h),
			Vector2(0.0, top_y + h),
		]),
		PackedColorArray([
			Color(0.03, 0.02, 0.015, 0.42),
			Color(0.03, 0.02, 0.015, 0.42),
			Color(0.03, 0.02, 0.015, 0.0),
			Color(0.03, 0.02, 0.015, 0.0),
		])
	)
	# 台阶下沿一条实实在在的石坎亮边
	draw_line(
		Vector2(0.0, top_y),
		Vector2(world_size.x, top_y),
		Color(0.86, 0.78, 0.62, 0.16),
		maxf(1.0, band * 0.035)
	)


## 石板铺装。
## 三版踩坑记录：
##   v1 只画满宽横缝 → 整条街读成横向木甲板。
##   v2 靠"石块空隙"留缝 → 半透明叠加把缝吃掉，石头糊成一块。
##   v3 逐块断开的横缝 → 缝有了，但石块 250x15，还是长条木板。
##   v4（当前）按手绘底图的真实石路来：不等边多边形鹅卵石，宽高比 1.5~2，
##        石块用不透明填充，缝就是石块之间那 2px 的真实空隙，读感才对。
## 参考 assets/world/scenes/scene_qinghe_v2.png 底部那片石板广场的比例。
func _draw_paving(top_y: float, band: float, floor_color: Color, accent: Color) -> void:
	var rows := 5
	var ys: Array[float] = []
	for i in range(rows + 1):
		var t := float(i) / float(rows)
		ys.append(top_y + band * 1.0 * pow(t, 1.42))
	var center_x := world_size.x * 0.5
	for r in range(rows):
		var y0: float = ys[r]
		var y1: float = ys[r + 1]
		var depth := float(r) / float(rows - 1)
		var row_h := y1 - y0
		if row_h < 2.0:
			continue
		var count := 34 - int(round(depth * 6.0))
		var stagger := 0.5 if r % 2 == 1 else 0.0
		var spread := lerpf(0.98, 1.12, depth)
		var left := center_x - world_size.x * 0.5 * spread
		var cell_w := world_size.x * spread / float(count)
		var cy := y0 + row_h * 0.5
		var gap_x := 1.5
		var gap_y := maxf(1.0, row_h * 0.055)
		var hw := cell_w * 0.5 - gap_x
		var hh := row_h * 0.5 - gap_y
		if hh < 1.0 or hw < 2.0:
			continue
		for c in range(-1, count + 1):
			var seed := _seed_of(r * 131 + c * 7, 5150)
			var shade := float(seed % 1000) / 999.0
			var warm := float((seed / 7) % 1000) / 999.0
			var jx := (float((seed / 11) % 1000) / 999.0 - 0.5) * cell_w * 0.10
			var cx := left + cell_w * (float(c) + 0.5 + stagger) + jx
			if cx < -cell_w or cx > world_size.x + cell_w:
				continue
			var cool := Color(0.36, 0.335, 0.295)
			var warmc := Color(0.47, 0.375, 0.255)
			var tone := cool.lerp(warmc, 0.28 + warm * 0.58)
			tone = tone.lerp(floor_color.lightened(0.20), 0.30)
			tone = tone.lightened((shade - 0.45) * 0.18)
			var far := 1.0 - depth * 0.34
			tone = Color(tone.r * far, tone.g * far, tone.b * far * 1.03)
			# 8 边不规则多边形：手绘石路没有直角，也没有两块一样
			var pts := PackedVector2Array()
			var cols := PackedColorArray()
			var rot := (float((seed / 23) % 1000) / 999.0 - 0.5) * 0.5
			for k in range(8):
				var ang := TAU * float(k) / 8.0 + rot
				var rad_j := 0.93 + float((seed >> (k + 1)) % 100) / 100.0 * 0.13
				pts.append(Vector2(
					cx + cos(ang) * hw * rad_j * 1.26,
					cy + sin(ang) * hh * rad_j * 1.16
				))
				# 上亮下暗：一块石头自己就有体积
				var lit := 0.5 - sin(ang) * 0.5     # 1 = 上缘
				cols.append(Color(
					tone.lightened(lit * 0.14 - 0.03).r,
					tone.lightened(lit * 0.14 - 0.03).g,
					tone.lightened(lit * 0.14 - 0.03).b,
					1.0
				))
			draw_polygon(pts, cols)
		# 行末再补一道极弱的湿痕，避免整排石头过于均匀
		if r > 0:
			draw_line(
				Vector2(0.0, y0),
				Vector2(world_size.x, y0),
				Color(0.06, 0.05, 0.04, 0.10 + depth * 0.10),
				1.0
			)


## 水洼：低透明度椭圆 + 一道高光，让平灰地面有一点反射层次。
func _draw_puddles(top_y: float, band: float, floor_color: Color) -> void:
	for i in range(6):
		var seed := _seed_of(i * 37 + 11, 4211)
		var u := 0.06 + float(seed % 1000) / 999.0 * 0.88
		var v := 0.16 + float((seed / 7) % 1000) / 999.0 * 0.62
		var center := Vector2(world_size.x * u, top_y + band * v)
		var radius := Vector2(band * (0.30 + v * 0.46), band * (0.05 + v * 0.06))
		var wet := floor_color.lightened(0.52)
		_draw_ellipse(center, radius, Color(wet.r, wet.g, wet.b, 0.18 + v * 0.10))
		# 水面反光：一条横向冷高光 + 一条更细的暖高光
		draw_line(
			center + Vector2(-radius.x * 0.54, -radius.y * 0.26),
			center + Vector2(radius.x * 0.24, -radius.y * 0.48),
			Color(0.96, 0.95, 0.88, 0.22),
			maxf(1.1, radius.y * 0.30)
		)
		draw_line(
			center + Vector2(-radius.x * 0.20, radius.y * 0.30),
			center + Vector2(radius.x * 0.44, radius.y * 0.16),
			Color(0.98, 0.90, 0.72, 0.14),
			maxf(1.0, radius.y * 0.22)
		)


## 灯下暖光池：街面本来是一整条平灰，加几片低饱和暖光落在石板上，
## 立刻有「夜市灯火照地」的层次。纯叠加，不改变底色明度分布太多。
func _draw_light_pools(top_y: float, band: float, accent: Color) -> void:
	for i in range(6):
		var seed := _seed_of(i * 53 + 7, 90210)
		var u := 0.08 + float(seed % 1000) / 999.0 * 0.84
		var v := 0.15 + float((seed / 11) % 1000) / 999.0 * 0.70
		var center := Vector2(world_size.x * u, top_y + band * v)
		var radius := Vector2(band * (0.72 + v * 0.60), band * (0.14 + v * 0.13))
		_draw_ellipse(center, radius, Color(accent.r, accent.g * 0.94, accent.b * 0.78, 0.085 + v * 0.05))
		_draw_ellipse(center, radius * 0.58, Color(accent.r, accent.g, accent.b, 0.07 + v * 0.04))


## 零散小石子 / 落叶 / 竹签：铺装的「脏度」，近景不空。
func _draw_scatter(top_y: float, band: float, floor_color: Color, accent: Color) -> void:
	for i in range(46):
		var seed := _seed_of(i * 29 + 5, 66613)
		var u := float(seed % 1000) / 999.0
		var v := float((seed / 17) % 1000) / 999.0
		var pos := Vector2(world_size.x * u, top_y + band * v)
		var r := band * (0.008 + v * 0.012)
		if i % 5 == 0:
			# 落叶：一片暖色的扁三角
			var leaf := Color(accent.r * 0.92, accent.g * 0.62, accent.b * 0.42, 0.32)
			draw_polygon(
				PackedVector2Array([
					pos + Vector2(-r * 1.6, 0.0),
					pos + Vector2(0.0, -r * 0.9),
					pos + Vector2(r * 1.5, r * 0.2),
				]),
				PackedColorArray([leaf, leaf, leaf])
			)
		else:
			var grit := floor_color.darkened(0.55)
			draw_circle(pos, r, Color(grit.r, grit.g, grit.b, 0.26))


## 街边杂物：木箱 / 酒坛 / 竹筐 / 布幡 / 灯笼串 / 水缸 / 石墩 / 拴马桩。
## Count=32 → 每屏约 8-10 件不同种类，且按近/中/远三层纵向错开。
##   远层 (v=0.02~0.10)：拴马桩 / 布幡 / 灯笼串 —— 挂在店铺立面上，人物在它前面走
##   中层 (v=0.10~0.22)：水缸 / 石墩 / 木箱 —— 齐腰到膝盖高，NPC 可被局部遮挡
##   近层 (v=0.22~0.38)：酒坛 / 竹筐 / 摊车 —— 地面倾倒摆放，前景逐渐压深
## 近层尺寸放大，远层压小，产生纵深感。
func _draw_props(top_y: float, band: float, floor_color: Color, accent: Color, tile_hint: float) -> void:
	var count := 32
	for i in range(count):
		var seed := _seed_of(i * 71 + 13, 31415)
		var u := (float(i) + 0.5) / float(count) + (float(seed % 100) / 100.0 - 0.5) * 0.060
		# 远/中/近三层
		var depth_band: int
		if i < 8:
			# 远层：贴店铺立面（人物在前）
			depth_band = 0
		elif i < 18:
			# 中层：人物可能从它前/后穿过
			depth_band = 1
		else:
			# 近层：人物被它挡
			depth_band = 2
		var v_min: float = [0.02, 0.10, 0.22][depth_band]
		var v_max: float = [0.10, 0.22, 0.38][depth_band]
		var v := v_min + float((seed / 13) % 1000) / 999.0 * (v_max - v_min)
		var base := Vector2(world_size.x * u, top_y + band * v)
		var unit := tile_hint * (1.0 + v * 1.8)  # 近大远小
		var prop_type := (i * 7 + seed) % 9
		match prop_type:
			0:
				_draw_crate(base, unit, floor_color, accent)
			1:
				_draw_jar(base, unit, floor_color, accent)
			2:
				_draw_basket(base, unit, floor_color, accent)
			3:
				_draw_water_vat(base, unit, floor_color, accent)
			4:
				_draw_stall_cart(base, unit, floor_color, accent)
			5:
				_draw_banner_pole(base, unit, floor_color, accent)
			6:
				_draw_hitching_post(base, unit, floor_color, accent)
			7:
				_draw_lantern_string(base, unit, floor_color, accent)
			_:
				_draw_stone_block(base, unit, floor_color, accent)


func _draw_crate(base: Vector2, unit: float, _floor_color: Color, accent: Color) -> void:
	var w := unit * 0.82
	var h := unit * 0.62
	# 木箱：暖木色本体 + 受光斜面 + 落地暗影。不用 palette 的 darkened()，
	# 那会把道具压成纯黑剪影，在街面上像几个"黑洞"。
	var wood := Color(0.31, 0.22, 0.14)
	var lit := Color(0.50, 0.37, 0.23)
	var back := Vector2.ZERO - Vector2(0.0, w * 0.17)  # 顶面往后推的进深
	_draw_ellipse(base + Vector2(0.0, unit * 0.02), Vector2(w * 0.74, unit * 0.13), Color(0.0, 0.0, 0.0, 0.42))
	draw_rect(Rect2(base + Vector2(-w * 0.5, -h), Vector2(w, h)), Color(wood.r, wood.g, wood.b, 0.96), true)
	# 顶面：梯形（后沿更窄），不做成一条横板——否则箱子读成"平顶木桩"
	draw_polygon(
		PackedVector2Array([
			base + Vector2(-w * 0.5, -h),
			base + Vector2(w * 0.5, -h),
			base + Vector2(w * 0.40, -h) + back,
			base + Vector2(-w * 0.40, -h) + back,
		]),
		PackedColorArray([
			Color(lit.r * 0.86, lit.g * 0.86, lit.b * 0.86, 0.94),
			Color(lit.r * 0.86, lit.g * 0.86, lit.b * 0.86, 0.94),
			Color(lit.r, lit.g, lit.b, 0.94),
			Color(lit.r, lit.g, lit.b, 0.94),
		])
	)
	# 整只箱子的墨线轮廓（含顶面斜边），把道具从背景里"抠"出来
	draw_polyline(
		PackedVector2Array([
			base + Vector2(-w * 0.40, -h) + back,
			base + Vector2(w * 0.40, -h) + back,
			base + Vector2(w * 0.5, -h),
			base + Vector2(w * 0.5, 0.0),
			base + Vector2(-w * 0.5, 0.0),
			base + Vector2(-w * 0.5, -h),
			base + Vector2(-w * 0.40, -h) + back,
		]),
		Color(0.09, 0.06, 0.035, 0.60), 1.4, true
	)
	# 木板缝
	draw_line(base + Vector2(-w * 0.5, -h * 0.55), base + Vector2(w * 0.5, -h * 0.55), Color(0.10, 0.07, 0.04, 0.70), 1.6)
	draw_line(base + Vector2(-w * 0.5, -h * 0.82), base + Vector2(w * 0.5, -h * 0.82), Color(0.10, 0.07, 0.04, 0.45), 1.2)
	# 受光的左上棱：把道具和背景"脱开"
	draw_line(base + Vector2(-w * 0.5, -h * 0.14), base + Vector2(-w * 0.5, -h), Color(accent.r, accent.g, accent.b, 0.42), 1.5)
	draw_line(base + Vector2(-w * 0.5, -h), base + Vector2(w * 0.5, -h), Color(accent.r, accent.g, accent.b, 0.34), 1.3)


func _draw_jar(base: Vector2, unit: float, _floor_color: Color, accent: Color) -> void:
	var w := unit * 0.54
	var h := unit * 0.78
	var clay := Color(0.30, 0.19, 0.14)
	var clay_lit := Color(0.46, 0.30, 0.21)
	_draw_ellipse(base + Vector2(0.0, unit * 0.01), Vector2(w * 0.74, unit * 0.11), Color(0.0, 0.0, 0.0, 0.40))
	# 坛身：两层椭圆叠出鼓腹
	_draw_ellipse(base + Vector2(0.0, -h * 0.42), Vector2(w * 0.58, h * 0.50), Color(clay.r, clay.g, clay.b, 0.97))
	_draw_ellipse(base + Vector2(-w * 0.16, -h * 0.48), Vector2(w * 0.26, h * 0.34), Color(clay_lit.r, clay_lit.g, clay_lit.b, 0.55))
	# 坛口 + 封布
	_draw_ellipse(base + Vector2(0.0, -h * 0.92), Vector2(w * 0.34, h * 0.13), Color(0.14, 0.09, 0.07, 0.95))
	_draw_ellipse(base + Vector2(0.0, -h * 0.95), Vector2(w * 0.30, h * 0.08), Color(accent.r * 0.7, accent.g * 0.5, accent.b * 0.4, 0.70))
	# 腰间一道釉光
	draw_line(
		base + Vector2(-w * 0.52, -h * 0.56),
		base + Vector2(w * 0.30, -h * 0.62),
		Color(accent.r, accent.g, accent.b, 0.30),
		1.4
	)


func _draw_basket(base: Vector2, unit: float, _floor_color: Color, accent: Color) -> void:
	var w := unit * 0.72
	var h := unit * 0.42
	var straw := Color(0.34, 0.27, 0.16)
	var straw_lit := Color(0.50, 0.40, 0.24)
	_draw_ellipse(base + Vector2(0.0, unit * 0.01), Vector2(w * 0.66, unit * 0.10), Color(0.0, 0.0, 0.0, 0.38))
	# 筐身：下半截梯形 + 口沿亮椭圆
	draw_polygon(
		PackedVector2Array([
			base + Vector2(-w * 0.50, -h * 0.92),
			base + Vector2(w * 0.50, -h * 0.92),
			base + Vector2(w * 0.34, 0.0),
			base + Vector2(-w * 0.34, 0.0),
		]),
		PackedColorArray([
			Color(straw_lit.r, straw_lit.g, straw_lit.b, 0.90),
			Color(straw.r, straw.g, straw.b, 0.96),
			Color(straw.r * 0.8, straw.g * 0.8, straw.b * 0.8, 0.96),
			Color(straw.r * 0.8, straw.g * 0.8, straw.b * 0.8, 0.96),
		])
	)
	_draw_ellipse(base + Vector2(0.0, -h * 0.92), Vector2(w * 0.50, h * 0.17), Color(0.12, 0.09, 0.05, 0.92))
	# 编织纹
	for i in range(3):
		var y := -h * (0.22 + float(i) * 0.24)
		draw_line(base + Vector2(-w * 0.44, y), base + Vector2(w * 0.44, y), Color(0.14, 0.10, 0.05, 0.42), 1.2)
	draw_line(
		base + Vector2(-w * 0.48, -h * 0.92),
		base + Vector2(-w * 0.34, 0.0),
		Color(accent.r, accent.g, accent.b, 0.30),
		1.3
	)


## 水缸：宽胖陶缸，半人高，收口矮颈。摆在屋檐滴水处，街面最暗的一层体量。
func _draw_water_vat(base: Vector2, unit: float, _floor_color: Color, _accent: Color) -> void:
	var w := unit * 0.74
	var h := unit * 0.48
	var pot := Color(0.22, 0.20, 0.16)
	var pot_lit := Color(0.42, 0.38, 0.30)
	_draw_ellipse(base + Vector2(unit * 0.03, unit * 0.01), Vector2(w * 0.80, unit * 0.09), Color(0.0, 0.0, 0.0, 0.35))
	draw_polygon(
		PackedVector2Array([
			base + Vector2(-w * 0.36, -h),
			base + Vector2(w * 0.36, -h),
			base + Vector2(w * 0.50, 0.0),
			base + Vector2(-w * 0.50, 0.0),
		]),
		PackedColorArray([
			Color(pot_lit.r, pot_lit.g, pot_lit.b, 0.92),
			Color(pot_lit.r, pot_lit.g, pot_lit.b, 0.92),
			Color(pot.r, pot.g, pot.b, 0.96),
			Color(pot.r, pot.g, pot.b, 0.96),
		])
	)
	_draw_ellipse(base + Vector2(0.0, -h), Vector2(w * 0.42, h * 0.12), Color(0.36, 0.32, 0.26, 0.95))
	_draw_ellipse(base + Vector2(0.0, -h * 0.96), Vector2(w * 0.36, h * 0.07), Color(0.20, 0.18, 0.14, 0.80))
	draw_arc(base + Vector2(-w * 0.32, -h * 0.46), w * 0.24, -0.3, 0.8, 12, Color(0.60, 0.64, 0.68, 0.15), 1.8, true)
	draw_polyline(
		PackedVector2Array([
			base + Vector2(-w * 0.36, -h),
			base + Vector2(-w * 0.50, 0.0),
			base + Vector2(w * 0.50, 0.0),
			base + Vector2(w * 0.36, -h),
			base + Vector2(-w * 0.36, -h),
		]),
		Color(0.08, 0.07, 0.05, 0.55), 1.3, true
	)


## 摊车：方木桌 + 垂布 + 桌腿，布顶有下垂料子，桌下留暗空间。
func _draw_stall_cart(base: Vector2, unit: float, _floor_color: Color, accent: Color) -> void:
	var w := unit * 1.10
	var h := unit * 0.66
	var wood := Color(0.32, 0.22, 0.14)
	var cloth := Color(accent.r * 0.50, accent.g * 0.36, accent.b * 0.28, 0.85)
	_draw_ellipse(base + Vector2(0.0, unit * 0.01), Vector2(w * 0.72, unit * 0.08), Color(0.0, 0.0, 0.0, 0.40))
	draw_rect(Rect2(base + Vector2(-w * 0.44, -h * 0.72), Vector2(w * 0.88, h * 0.72)), Color(0.10, 0.08, 0.05, 0.45), true)
	draw_rect(Rect2(base + Vector2(-w * 0.48, -h * 0.76), Vector2(w * 0.96, h * 0.08)), Color(wood.r, wood.g, wood.b, 0.95), true)
	draw_polygon(
		PackedVector2Array([
			base + Vector2(-w * 0.50, -h * 0.76),
			base + Vector2(w * 0.50, -h * 0.76),
			base + Vector2(w * 0.44, -h * 0.22),
			base + Vector2(-w * 0.44, -h * 0.28),
		]),
		PackedColorArray([
			Color(cloth.r, cloth.g, cloth.b, 0.90),
			Color(cloth.r, cloth.g, cloth.b, 0.90),
			Color(cloth.r * 0.70, cloth.g * 0.70, cloth.b * 0.70, 0.80),
			Color(cloth.r * 0.70, cloth.g * 0.70, cloth.b * 0.70, 0.80),
		])
	)
	var leg_color := Color(0.18, 0.13, 0.08, 0.80)
	draw_line(base + Vector2(-w * 0.46, -h * 0.72), base + Vector2(-w * 0.40, 0.0), leg_color, 2.0)
	draw_line(base + Vector2(w * 0.46, -h * 0.72), base + Vector2(w * 0.40, 0.0), leg_color, 2.0)
	draw_polyline(
		PackedVector2Array([
			base + Vector2(-w * 0.50, -h * 0.76),
			base + Vector2(-w * 0.44, -h * 0.28),
			base + Vector2(w * 0.44, -h * 0.22),
			base + Vector2(w * 0.50, -h * 0.76),
		]),
		Color(0.10, 0.07, 0.04, 0.50), 1.5, true
	)


## 布幡/幌子：细高竹竿 + 横挑 + 垂布。挂得比人高，是"立面装饰"层。
func _draw_banner_pole(base: Vector2, unit: float, _floor_color: Color, accent: Color) -> void:
	var pole_h := unit * 1.50
	var flag_w := unit * 0.40
	draw_line(base, base + Vector2(0.0, -pole_h), Color(0.24, 0.18, 0.10, 0.70), 2.0)
	draw_line(
		base + Vector2(0.0, -pole_h * 0.76),
		base + Vector2(flag_w * 1.10, -pole_h * 0.76),
		Color(0.20, 0.15, 0.08, 0.55), 1.6
	)
	var flag_x := base.x + unit * 0.04
	var flag_top := base.y - pole_h * 0.72
	var flag_bot_l := base.y - pole_h * 0.24
	var flag_bot_r := base.y - pole_h * 0.18
	var banner_col := Color(accent.r * 0.44, accent.g * 0.22, accent.b * 0.16, 0.75)
	draw_polygon(
		PackedVector2Array([
			Vector2(flag_x, flag_top),
			Vector2(flag_x + flag_w, flag_top),
			Vector2(flag_x + flag_w * 0.86, flag_bot_r),
			Vector2(flag_x + flag_w * 0.12, flag_bot_l),
		]),
		PackedColorArray([
			Color(banner_col.r, banner_col.g, banner_col.b, banner_col.a),
			Color(banner_col.r, banner_col.g, banner_col.b, banner_col.a),
			Color(banner_col.r * 0.60, banner_col.g * 0.60, banner_col.b * 0.60, banner_col.a * 0.80),
			Color(banner_col.r * 0.60, banner_col.g * 0.60, banner_col.b * 0.60, banner_col.a * 0.80),
		])
	)
	draw_line(Vector2(flag_x, flag_top), Vector2(flag_x + flag_w * 0.12, flag_bot_l), Color(0.10, 0.06, 0.03, 0.45), 1.2)
	draw_line(Vector2(flag_x + flag_w, flag_top), Vector2(flag_x + flag_w * 0.86, flag_bot_r), Color(0.10, 0.06, 0.03, 0.45), 1.0)


## 栓马桩：矮方石柱，桩顶圆鼓。店门口一排，人从桩前走过形成前后遮挡。
func _draw_hitching_post(base: Vector2, unit: float, _floor_color: Color, _accent: Color) -> void:
	var w := unit * 0.18
	var h := unit * 0.90
	var stone := Color(0.34, 0.32, 0.28)
	draw_rect(Rect2(base + Vector2(-w * 0.80, 0.0), Vector2(w * 1.60, unit * 0.04)), Color(0.0, 0.0, 0.0, 0.30), true)
	draw_rect(Rect2(base + Vector2(-w * 0.50, -h), Vector2(w, h)), Color(stone.r, stone.g, stone.b, 0.94), true)
	_draw_ellipse(base + Vector2(0.0, -h), Vector2(w * 0.72, h * 0.08), Color(0.38, 0.36, 0.32, 0.95))
	draw_line(base + Vector2(-w * 0.20, -h * 0.86), base + Vector2(-w * 0.14, -h * 0.50), Color(0.16, 0.14, 0.10, 0.60), 1.0)
	draw_line(base + Vector2(-w * 0.14, -h * 0.50), base + Vector2(-w * 0.20, -h * 0.22), Color(0.16, 0.14, 0.10, 0.50), 0.8)
	draw_rect(Rect2(base + Vector2(-w * 0.50, -h), Vector2(w, h)), Color(0.10, 0.08, 0.06, 0.55), false, 1.2)


## 石墩：矮圆鼓形，废弃压脚石，比水缸小一圈，可三五个一组。
func _draw_stone_block(base: Vector2, unit: float, _floor_color: Color, _accent: Color) -> void:
	var w := unit * 0.38
	var h := unit * 0.34
	var rock := Color(0.36, 0.34, 0.30)
	var rock_lit := Color(0.48, 0.46, 0.40)
	_draw_ellipse(base + Vector2(unit * 0.02, unit * 0.01), Vector2(w * 0.76, unit * 0.07), Color(0.0, 0.0, 0.0, 0.32))
	_draw_ellipse(base + Vector2(0.0, -h * 0.58), Vector2(w * 0.72, h * 0.76), Color(rock.r, rock.g, rock.b, 0.94))
	_draw_ellipse(base + Vector2(-w * 0.16, -h * 0.74), Vector2(w * 0.38, h * 0.28), Color(rock_lit.r, rock_lit.g, rock_lit.b, 0.50))
	draw_arc(base + Vector2(0.0, -h * 0.54), w * 0.48, 0.0, 6.28, 16, Color(0.18, 0.16, 0.12, 0.30), 0.8, true)


## 灯笼串：一根横绳串 4 只灯笼，挂在店檐高度。暖红点光，夜里最亮的一层。
func _draw_lantern_string(base: Vector2, unit: float, _floor_color: Color, accent: Color) -> void:
	var span := unit * 1.60
	var rope_y := -unit * 1.30
	var sag := unit * 0.10
	draw_line(
		base + Vector2(-span * 0.5, rope_y),
		base + Vector2(span * 0.5, rope_y + sag),
		Color(0.16, 0.12, 0.08, 0.55), 1.2
	)
	for i in range(4):
		var t := (float(i) + 0.5) / 4.0
		var lx := -span * 0.5 + span * t
		var ly := rope_y + sag * t
		var lantern_r := unit * 0.11
		# 挂绳
		draw_line(base + Vector2(lx, ly), base + Vector2(lx, ly + lantern_r * 0.7), Color(0.14, 0.10, 0.06, 0.60), 1.0)
		# 灯身：暖红为主，accent 提亮
		var body := Color(0.78, 0.22, 0.14, 0.90)
		_draw_ellipse(base + Vector2(lx, ly + lantern_r * 1.6), Vector2(lantern_r, lantern_r * 0.86), body)
		# 灯心亮斑
		_draw_ellipse(base + Vector2(lx - lantern_r * 0.20, ly + lantern_r * 1.45), Vector2(lantern_r * 0.34, lantern_r * 0.30), Color(1.0, 0.86, 0.52, 0.55))
		# 上下箍
		draw_line(base + Vector2(lx - lantern_r * 0.42, ly + lantern_r * 0.78), base + Vector2(lx + lantern_r * 0.42, ly + lantern_r * 0.78), Color(0.30, 0.16, 0.08, 0.75), 1.4)
		draw_line(base + Vector2(lx - lantern_r * 0.30, ly + lantern_r * 2.40), base + Vector2(lx + lantern_r * 0.30, ly + lantern_r * 2.40), Color(0.30, 0.16, 0.08, 0.70), 1.2)
		# 地面暖光斑（低透明度）
		_draw_ellipse(base + Vector2(lx, unit * 0.02), Vector2(unit * 0.26, unit * 0.05), Color(accent.r, accent.g * 0.6, accent.b * 0.4, 0.10))

## 近景压深：越靠近镜头越暗，把视线压回人物身上。

func _draw_near_fade(top_y: float, band: float) -> void:
	var fade_top := top_y + band * 1.02
	var bottom_y := world_size.y
	draw_polygon(
		PackedVector2Array([
			Vector2(0.0, fade_top),
			Vector2(world_size.x, fade_top),
			Vector2(world_size.x, bottom_y),
			Vector2(0.0, bottom_y),
		]),
		PackedColorArray([
			Color(0.0, 0.0, 0.0, 0.0),
			Color(0.0, 0.0, 0.0, 0.0),
			Color(0.0, 0.0, 0.0, 0.42),
			Color(0.0, 0.0, 0.0, 0.42),
		])
	)


func _draw_ellipse(center: Vector2, radius: Vector2, color: Color) -> void:
	if radius.x <= 0.01 or radius.y <= 0.01:
		return
	var points := PackedVector2Array()
	var colors := PackedColorArray()
	for i in range(28):
		var angle := TAU * float(i) / 28.0
		points.append(center + Vector2(cos(angle) * radius.x, sin(angle) * radius.y))
		colors.append(color)
	draw_polygon(points, colors)


func _seed_of(ix: int, salt: int) -> int:
	var value := (ix * 374761393 + salt) ^ 668265263
	value = (value ^ (value >> 13)) * 1274126177
	value = value ^ (value >> 16)
	return value & 0x7fffffff
