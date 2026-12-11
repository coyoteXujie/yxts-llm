extends Control
## 战斗舞台（战斗场景绘制与演出）
class_name CombatStage

const PLAYER_SCRIPT := preload("res://scripts/entities/player.gd")
const STAGE_BACKDROP_RENDERER := preload("res://scripts/shared/stage_backdrop_renderer.gd")
const COMBAT_BACKGROUND_SHADER := preload("res://shaders/combat_background.gdshader")
const COMBAT_VFX_SHADER := preload("res://shaders/combat_vfx.gdshader")
const COMBAT_ACTOR_SHADER := preload("res://shaders/combat_actor.gdshader")
const COMBAT_ACTOR_VIEW_SCRIPT := preload("res://scripts/ui/combat_actor_view.gd")
const COMBAT_FLOAT_TEXT_SCRIPT := preload("res://scripts/ui/combat_float_text.gd")

const PLAYER_STAGE_HEIGHT := 146.0
const ENEMY_STAGE_HEIGHT := 154.0
const COMBAT_STAGE_REFERENCE_HEIGHT := 334.0
# 角色原图只有 96~168px，放大超过 1.3 倍就会明显发虚（「画质粗糙」的直接来源之一）
## 主角战斗动作帧开关：动作帧是写实美术，与已统一的水彩勾线立绘冲突，默认关闭
const PLAYER_COMBAT_ACTION_FRAMES_ENABLED := false
const COMBAT_STAGE_ACTOR_MAX_SCALE := 1.30
const COMBAT_STAGE_MOTION_MAX_SCALE := 1.45
const COMBAT_STAGE_FOUNDATION_ENABLED := true
const COMBAT_STAGE_BACKGROUND_TEXTURE_ALPHA := 0.58
const COMBAT_STAGE_ASSET_LAYERS_ENABLED := true
const COMBAT_STAGE_BACKDROP_ALPHA := 0.96
const COMBAT_STAGE_MIDGROUND_ALPHA := 0.94
const COMBAT_STAGE_FLOOR_ALPHA := 0.92
const COMBAT_STAGE_FOREGROUND_ALPHA := 0.90
const COMBAT_ACTOR_FRAME_ANIMATION_ENABLED := true
const COMBAT_ACTOR_REQUIRED_ACTIONS := ["idle", "attack", "hurt", "down"]
const ACTOR_AFTERIMAGE_ALPHA := 0.22
const CONTACT_GLOW_ALPHA := 0.18
const DAMAGE_NUMBER_RISE := 28.0
const COMBAT_EVENT_DURATION := 0.72
const FLOAT_TEXT_LIFE := 1.7
const HIT_SHAKE_PIXELS := 7.0
const HEAVY_HIT_SHAKE_PIXELS := 10.5
const HIT_FREEZE_WINDOW := 0.17
const IMPACT_SPEED_LINE_COUNT := 9
const GROUND_CRACK_COUNT := 5
const ACTOR_LUNGE_PIXELS := 24.0
const ACTOR_WINDUP_PIXELS := 12.0
const ACTOR_RECOVER_PIXELS := 8.0
const ACTOR_HURT_RECOIL_PIXELS := 12.0

# ── 打击感（2026-12-10）────────────────────────────
## 命中瞬间：事件播放到「刀光峰值」时冻结 60~90ms（内部时间冻结，不动 Engine.time_scale）
const HITSTOP_DURATION := 0.075
## 刀光命中在事件进度（elapsed 比例）上的位置：与 _pose_window(elapsed,0.48,...) 的
## drive 中心对齐，也就是 sin(impact*PI) 的峰值。
const HIT_MOMENT_RATIO := 0.48
## 浮字晚于刀光 40ms、血条晚于刀光 120ms（时序对齐）
const FLOAT_TEXT_DELAY_AFTER_HIT := 0.04
const HP_BAR_DELAY_AFTER_HIT := 0.12
const ACTOR_ATTACK_STRETCH := 0.08
const ACTOR_HURT_SQUASH := 0.12
const HURT_FLASH_ALPHA := 0.42
const LOW_HP_STANCE_THRESHOLD := 0.30
const COMBAT_POSE_LINE_ALPHA := 0.28
const COMBAT_WEAPON_GLOW_ALPHA := 0.34
const ATTACK_TELEGRAPH_ALPHA := 0.24
const ATTACK_TRAIL_LAYER_COUNT := 5
const HEAVY_DAMAGE_THRESHOLD := 30
const COMBO_BURST_RING_COUNT := 4
const COMBAT_STAGE_SPECTATOR_COUNT := 10
const COMBAT_STAGE_DEPTH_PROP_COUNT := 8
const COMBAT_STAGE_FOREGROUND_OCCLUDER_COUNT := 6
const COMBAT_STAGE_FOOTWORK_TRAIL_COUNT := 5
const COMBAT_STAGE_BACK_RAIL_ALPHA := 0.26
const COMBAT_STAGE_FOREGROUND_PRESSURE_ALPHA := 0.24
const COMBAT_EVENT_AIR_CUT_COUNT := 6
const COMBAT_EVENT_AIR_CUT_ALPHA := 0.24
const COMBAT_EVENT_FOREGROUND_RIPPLE_COUNT := 5
const COMBAT_EVENT_FOREGROUND_RIPPLE_ALPHA := 0.22

var enemy: Dictionary = {}
var snapshot: Dictionary = {}
var player_texture: Texture2D
var enemy_texture: Texture2D
var player_frame_key := ""
var enemy_frame_key := ""
var player_action_frames: Dictionary = {}
var enemy_action_frames: Dictionary = {}
var player_frame_textures: Dictionary = {}
var enemy_frame_textures: Dictionary = {}
var background_texture: Texture2D
var combat_stage_assets: Dictionary = {}
var stage_backdrop_texture: Texture2D
var stage_midground_texture: Texture2D
var stage_floor_texture: Texture2D
var stage_foreground_texture: Texture2D
var current_region: Dictionary = {}
var terrain_key := "plain"
var terrain_color := Color(0.35, 0.34, 0.25)
var accent_color := Color(0.86, 0.65, 0.34)
var last_event_id := 0
var event_timer := 0.0
var event_kind := ""
var event_target := ""
var event_source := ""
var event_amount := 0
var event_crit := false
var event_counter := false
var event_resist := false
var event_element := ""
var event_hits := 1
var effect_style := "impact"
var event_shake_strength := 0.0
# 连击链：命中敌方累计段数，超时或被打断则清零
var _combo_count := 0
var _combo_timer := 0.0
var _event_queue: Array = []
var _freeze_started := false
var pulse := 0.0

# 打击感：命中冻结与浮字延迟（每个事件独立重置）
var _hitstop_remaining := 0.0
var _hitstop_fired := false
var _float_fired := false

# 由 CombatPanel 置为 true：背景交给面板的 combat_stage_backdrop.gdshader
var panel_backdrop := false
# 入场：双方从画外疾步入位（1 → 0），配合面板的墨迹渐显/推镜
var intro := 0.0
var entry_zoom := 1.0
var _entry_zoom_applied := 1.0
var _player_view: Control
var _enemy_view: Control
var _float_layer: Control
var _vfx_rect: ColorRect
var _vfx_material: ShaderMaterial
var _vfx_last_type := -1

func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	_build_render_layers()
	set_process(true)

func _build_render_layers() -> void:
	_player_view = COMBAT_ACTOR_VIEW_SCRIPT.new()
	_player_view.name = "PlayerActorView"
	add_child(_player_view)
	_enemy_view = COMBAT_ACTOR_VIEW_SCRIPT.new()
	_enemy_view.name = "EnemyActorView"
	add_child(_enemy_view)

	_vfx_rect = ColorRect.new()
	_vfx_rect.name = "CombatVfxLayer"
	_vfx_rect.color = Color(0.0, 0.0, 0.0, 0.0)
	_vfx_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_vfx_rect.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_vfx_rect.z_index = 4
	_vfx_material = ShaderMaterial.new()
	_vfx_material.shader = COMBAT_VFX_SHADER
	_vfx_material.set_shader_parameter("effect_type", 0)
	_vfx_material.set_shader_parameter("effect_alpha", 0.0)
	_vfx_rect.material = _vfx_material
	add_child(_vfx_rect)

	_float_layer = COMBAT_FLOAT_TEXT_SCRIPT.new()
	_float_layer.name = "CombatFloatText"
	_float_layer.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(_float_layer)

func _process(delta: float) -> void:
	pulse += delta

	# ── 命中冻结（hitstop）──────────────────────────
	if _hitstop_remaining > 0.0:
		_hitstop_remaining = maxf(0.0, _hitstop_remaining - delta)
		# 冻结期间跳过 event_timer 递减，但保持 pulse 增量（冻结只是视觉暂停）
		if _hitstop_remaining > 0.0:
			_update_vfx()
			queue_redraw()
			return

	# ── 延迟浮字触发 ─────────────────────────────────
	if _float_fired and event_timer > 0.0:
		var elapsed := 1.0 - _event_life_ratio()
		# 浮字在刀光之后 FLOAT_TEXT_DELAY_AFTER_HIT 秒浮现
		if elapsed >= HIT_MOMENT_RATIO + FLOAT_TEXT_DELAY_AFTER_HIT / COMBAT_EVENT_DURATION:
			_spawn_event_float()
			_float_fired = false

	if _combo_timer > 0.0:
		_combo_timer = maxf(0.0, _combo_timer - delta)
		if _combo_timer <= 0.0:
			_combo_count = 0
	if intro > 0.0:
		intro = maxf(0.0, intro - delta * 1.55)
	if not is_equal_approx(entry_zoom, _entry_zoom_applied):
		_entry_zoom_applied = entry_zoom
		pivot_offset = size * 0.5
		scale = Vector2(_entry_zoom_applied, _entry_zoom_applied)
	if event_timer > 0.0:
		# 命中瞬间触发一次 hitstop：冻结 60~90ms，让刀光「咬住」再放开
		var progressed := 1.0 - _event_life_ratio()
		if _should_hitstop() and not _hitstop_fired and progressed >= HIT_MOMENT_RATIO:
			_hitstop_fired = true
			_hitstop_remaining = HITSTOP_DURATION
		else:
			event_timer = maxf(0.0, event_timer - delta)
	elif not _event_queue.is_empty():
		_play_next_event()
	if OS.has_environment("YCTS_FREEZE_EVENT") and event_timer > 0.0:
		event_timer = maxf(event_timer, 0.34)
	_update_vfx()
	queue_redraw()

func setup(enemy_data: Dictionary) -> void:
	enemy = enemy_data.duplicate(true)
	intro = 1.0
	snapshot = {}
	_event_queue.clear()
	last_event_id = 0
	event_timer = 0.0
	event_kind = ""
	event_target = ""
	event_source = ""
	event_amount = 0
	effect_style = "impact"
	event_shake_strength = 0.0
	_refresh_assets()
	if _player_view != null:
		_player_view.call("set_texture", player_texture)
	if _enemy_view != null:
		_enemy_view.call("set_texture", enemy_texture)
	if _float_layer != null:
		_float_layer.call("clear_all")
	queue_redraw()

func update_snapshot(new_snapshot: Dictionary) -> void:
	snapshot = new_snapshot.duplicate(true)
	_enqueue_new_events()
	queue_redraw()

func clear() -> void:
	enemy = {}
	snapshot = {}
	_event_queue.clear()
	event_timer = 0.0
	event_kind = ""
	event_target = ""
	event_source = ""
	event_amount = 0
	effect_style = "impact"
	event_shake_strength = 0.0
	if _float_layer != null:
		_float_layer.call("clear_all")
	queue_redraw()

func _refresh_assets() -> void:
	player_frame_key = "player_%s" % _player_sprite_key()
	enemy_frame_key = "npc_%s" % str(enemy.get("name", ""))
	player_texture = _load_player_texture()
	enemy_texture = _load_enemy_texture()
	current_region = GameData.get_region(GameState.current_region_id).duplicate(true)
	if current_region.is_empty():
		current_region = {"id": "", "type": "wild", "terrain": "plain"}
	terrain_key = str(current_region.get("terrain", "plain"))
	terrain_color = _terrain_color(terrain_key, str(current_region.get("type", "wild")))
	accent_color = GameData.get_faction_color(str(GameState.player.get("faction", "none"))).lightened(0.08)
	background_texture = _load_region_background()
	_refresh_combat_stage_assets()
	_refresh_combat_actor_frames()

func _player_sprite_key() -> String:
	var gender := str(GameState.player.get("gender", "male"))
	if gender != "female":
		gender = "male"
	var faction := str(GameState.player.get("faction", "none"))
	return "%s_%s" % [gender, faction]

func _load_player_texture() -> Texture2D:
	var key := _player_sprite_key()
	var path := str(PLAYER_SCRIPT.PLAYER_SPRITE_OVERRIDES.get(key, "res://assets/characters/player/player_%s.png" % key))
	var texture := GameData.load_texture(path, true)
	if texture == null and key != "male_none":
		texture = GameData.load_texture(str(PLAYER_SCRIPT.PLAYER_SPRITE_OVERRIDES.get("male_none", "res://assets/characters/player/player_male_none.png")), true)
	if texture == null:
		texture = GameData.load_texture("res://assets/characters/player/player_male_none.png", true)
	return texture

func _load_enemy_texture() -> Texture2D:
	var path := GameData.get_npc_sprite_path(str(enemy.get("name", "")))
	if path.is_empty():
		return null
	return GameData.load_texture(path, true)

func _load_region_background() -> Texture2D:
	var region_id := GameState.current_region_id
	if region_id.is_empty():
		return null
	var path := GameData.get_scene_background_path(region_id)
	if path.is_empty():
		return null
	return GameData.load_texture(path, true)

func _refresh_combat_stage_assets() -> void:
	combat_stage_assets = GameData.get_combat_stage_assets(GameState.current_region_id)
	stage_backdrop_texture = _load_combat_stage_texture("backdrop")
	stage_midground_texture = _load_combat_stage_texture("midground")
	stage_floor_texture = _load_combat_stage_texture("floor")
	stage_foreground_texture = _load_combat_stage_texture("foreground")

func _load_combat_stage_texture(layer_name: String) -> Texture2D:
	var path := str(combat_stage_assets.get(layer_name, ""))
	if path.is_empty():
		return null
	return GameData.load_texture(path, true)

func _refresh_combat_actor_frames() -> void:
	# 战斗动作帧（actions/*.png）是写实高个那一套美术，而街面与主角立绘已经统一到
	# 水彩勾线风格。两套混用会让同一个人「街上是矮个水彩、打起来变成高个写实」。
	# 这里让主角只吃立绘 + 程序化动作（combat_actor_view 的刀光/受击/击退），不再叠动作帧。
	if PLAYER_COMBAT_ACTION_FRAMES_ENABLED:
		player_action_frames = GameData.get_combat_actor_frames(player_frame_key)
		if player_action_frames.is_empty() and player_frame_key != "player_male_none":
			player_action_frames = GameData.get_combat_actor_frames("player_male_none")
	else:
		player_action_frames = {}
	enemy_action_frames = GameData.get_combat_actor_frames(enemy_frame_key)
	player_frame_textures = _load_actor_frame_textures(player_action_frames)
	enemy_frame_textures = _load_actor_frame_textures(enemy_action_frames)

func _load_actor_frame_textures(action_frames: Dictionary) -> Dictionary:
	var textures := {}
	for action_name in action_frames.keys():
		var frame_paths: Array = action_frames.get(action_name, [])
		var loaded := []
		for frame_path in frame_paths:
			var texture := GameData.load_texture(str(frame_path), true)
			if texture != null:
				loaded.append(texture)
		textures[str(action_name)] = loaded
	return textures

func _enqueue_new_events() -> void:
	var events: Array = snapshot.get("events", [])
	for entry in events:
		if typeof(entry) != TYPE_DICTIONARY:
			continue
		var event_id := int(entry.get("id", 0))
		if event_id <= last_event_id:
			continue
		last_event_id = event_id
		_event_queue.append(entry)
	# 一次调用可能产生「我方命中 + 敌方反击」两条，最多留 2 条顺序播放
	while _event_queue.size() > 2:
		_event_queue.remove_at(0)
	if OS.has_environment("YCTS_FREEZE_EVENT") and not _freeze_started and not _event_queue.is_empty():
		# 调试：只保留第一条事件，方便截图定格命中瞬间
		_freeze_started = true
		_event_queue = [_event_queue[0]]
	if event_timer <= 0.0:
		_play_next_event()
	if OS.has_environment("YCTS_FREEZE_EVENT"):
		_event_queue.clear()

func _play_next_event() -> void:
	if _event_queue.is_empty():
		return
	var latest: Dictionary = _event_queue[0]
	_event_queue.remove_at(0)
	event_kind = str(latest.get("kind", "damage"))
	event_target = str(latest.get("target", "enemy"))
	event_source = str(latest.get("source", ""))
	event_amount = int(latest.get("amount", 0))
	event_crit = bool(latest.get("crit", false))
	event_counter = bool(latest.get("counter", false))
	event_resist = bool(latest.get("resist", false))
	event_element = str(latest.get("element", ""))
	event_hits = maxi(1, int(latest.get("hits", 1)))
	# 连击链判定
	if event_kind == "damage":
		if event_target == "enemy":
			_combo_count += event_hits
			_combo_timer = 1.4
		else:
			_combo_count = 0
			_combo_timer = 0.0
	elif event_kind == "miss":
		_combo_count = 0
		_combo_timer = 0.0
	effect_style = _effect_style(event_kind, event_source)
	event_shake_strength = _event_shake_strength(event_kind, effect_style, event_amount)
	event_timer = COMBAT_EVENT_DURATION
	# 命中类事件：浮字延迟到刀光之后（时序对齐），冻结在命中峰值触发
	_hitstop_fired = false
	_hitstop_remaining = 0.0
	_float_fired = true
	queue_redraw()

## 只有「真实的打击命中」才做 hitstop，闪避/回气/格挡不做
func _should_hitstop() -> bool:
	if event_kind == "damage" or event_kind == "phase" or event_kind == "stun":
		return true
	return false

func _event_anchor(target: String) -> Vector2:
	var ground_y := size.y * 0.585
	if target == "player":
		return Vector2(size.x * 0.28, ground_y - 96.0)
	return Vector2(size.x * 0.72, ground_y - 122.0)

func _spawn_event_float() -> void:
	if _float_layer == null:
		return
	var anchor := _event_anchor(event_target) - Vector2(0.0, 8.0)
	var color := _event_color(event_kind, event_target)
	var text := ""
	var font_size := 28
	var life := FLOAT_TEXT_LIFE
	match event_kind:
		"miss":
			text = "闪避"
			color = Color(0.80, 0.86, 0.90)
			font_size = 22
		"guard":
			text = "格挡"
			color = Color(0.96, 0.80, 0.42)
			font_size = 23
		"heal", "mp":
			text = "+%d" % maxi(0, event_amount)
			font_size = 27
		"phase":
			text = "破势 %d" % event_amount
			font_size = 33
		"stun":
			text = "眩晕"
			font_size = 24
		_:
			var suffix := ""
			if event_counter:
				suffix += " 克制"
			elif event_resist:
				suffix += " 受制"
			if event_crit:
				suffix += " 会心"
				color = Color(1.0, 0.62, 0.30)
			text = "-%d%s" % [maxi(0, event_amount), suffix]
			font_size = 36 if event_amount >= HEAVY_DAMAGE_THRESHOLD else 30
			if event_crit:
				font_size += 4
			if event_amount >= HEAVY_DAMAGE_THRESHOLD:
				life += 0.25
	if text.is_empty():
		return
	_float_layer.call("spawn", text, anchor, color, font_size, life)

func _vfx_type_for_event() -> int:
	var elapsed := 1.0 - _event_life_ratio()
	var hit_hold := _hit_freeze_alpha()
	if event_kind == "miss":
		return 12
	if event_kind == "heal" or event_kind == "mp" or event_kind == "guard":
		return 13
	# 命中瞬间：轻击用火星，重击才用墨爆（墨爆覆盖大，必须克制）
	if hit_hold > 0.42:
		return 10 if _is_heavy_hit() else 14
	if elapsed < 0.36:
		match effect_style:
			"blade":
				return 1
			"sword":
				return 2
			"palm":
				return 3
			"fire":
				return 4
			"poison":
				return 5
			"ice":
				return 6
			"shadow":
				return 7
			_:
				return 1
	if elapsed < 0.72:
		return 14
	return 11 if _is_heavy_hit() else 9

func _update_vfx() -> void:
	if _vfx_material == null or _vfx_rect == null:
		return
	if size.x < 80.0 or size.y < 80.0:
		return
	if event_timer <= 0.0:
		if _vfx_last_type != 0:
			_vfx_last_type = 0
			_vfx_material.set_shader_parameter("effect_type", 0)
			_vfx_material.set_shader_parameter("effect_alpha", 0.0)
		return
	var elapsed := 1.0 - _event_life_ratio()
	var attack_side := "player" if event_target == "enemy" else "enemy"
	var start := _event_anchor(attack_side)
	var finish := _event_anchor(event_target)
	var fade_in := clampf(elapsed / 0.10, 0.0, 1.0)
	var fade_out := 1.0 - clampf((elapsed - 0.72) / 0.28, 0.0, 1.0)
	var alpha := fade_in * fade_out
	var kind_type := _vfx_type_for_event()
	_vfx_material.set_shader_parameter("effect_type", kind_type)
	_vfx_material.set_shader_parameter("start_pos", start / size)
	_vfx_material.set_shader_parameter("end_pos", finish / size)
	_vfx_material.set_shader_parameter("tint_color", _event_color(event_kind, event_target))
	var alpha_scale := 0.85 if _is_heavy_hit() else 0.62
	_vfx_material.set_shader_parameter("effect_alpha", alpha * alpha_scale)
	_vfx_material.set_shader_parameter("pulse_time", pulse)
	_vfx_material.set_shader_parameter("event_life", _event_life_ratio())
	_vfx_material.set_shader_parameter("hit_freeze", _hit_freeze_alpha())
	_vfx_material.set_shader_parameter("intensity", _event_intensity())
	_vfx_material.set_shader_parameter("shake_strength", event_shake_strength)
	_vfx_material.set_shader_parameter("is_heavy_hit", 1 if _is_heavy_hit() else 0)
	_vfx_last_type = kind_type

func set_entry_zoom(zoom_value: float) -> void:
	entry_zoom = clampf(zoom_value, 0.90, 1.12)

func _draw() -> void:
	var rect := Rect2(Vector2.ZERO, size)
	if rect.size.x < 100.0 or rect.size.y < 80.0:
		return
	var shake := _stage_shake_offset()
	draw_set_transform(shake, 0.0, Vector2.ONE)
	if not panel_backdrop:
		_draw_backplate(rect)
		_draw_background(rect)
		if stage_backdrop_texture == null:
			_draw_parallax_silhouette(rect)
	_draw_stage_back_life(rect)
	_draw_painted_midground(rect)
	_draw_lane(rect)
	_draw_painted_floor(rect)
	_draw_stage_mid_props(rect)
	_draw_combatants(rect)
	_draw_combo_counter()
	_draw_impact_dust(rect)
	_draw_foreground(rect)
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	_draw_impact_overlay(rect)
	_draw_frame(rect)

func _draw_backplate(rect: Rect2) -> void:
	draw_rect(rect, Color(0.04, 0.035, 0.028, 0.92), true)

func _draw_background(rect: Rect2) -> void:
	if COMBAT_STAGE_FOUNDATION_ENABLED:
		var palette := _stage_palette()
		var stage_tile_size := maxi(32, int(rect.size.y / 7.0))
		STAGE_BACKDROP_RENDERER.draw_stage_foundation(self, rect.size, stage_tile_size, current_region, pulse, palette)
	if stage_backdrop_texture != null and COMBAT_STAGE_ASSET_LAYERS_ENABLED:
		_draw_cover_texture(stage_backdrop_texture, rect, Color(1.0, 1.0, 1.0, COMBAT_STAGE_BACKDROP_ALPHA))
		if background_texture != null:
			_draw_cover_texture(background_texture, rect, Color(1.0, 1.0, 1.0, COMBAT_STAGE_BACKGROUND_TEXTURE_ALPHA * 0.16))
	elif background_texture != null:
		_draw_cover_texture(background_texture, rect, Color(1.0, 1.0, 1.0, COMBAT_STAGE_BACKGROUND_TEXTURE_ALPHA))
	elif not COMBAT_STAGE_FOUNDATION_ENABLED:
		draw_rect(rect, terrain_color.darkened(0.48), true)
		draw_rect(Rect2(rect.position, Vector2(rect.size.x, rect.size.y * 0.44)), terrain_color.darkened(0.24), true)
		draw_rect(Rect2(rect.position + Vector2(0, rect.size.y * 0.44), Vector2(rect.size.x, rect.size.y * 0.56)), terrain_color.darkened(0.06), true)
	draw_rect(rect, Color(0.04, 0.035, 0.028, 0.26), true)
	draw_rect(Rect2(rect.position, Vector2(rect.size.x, rect.size.y * 0.26)), Color(0.0, 0.0, 0.0, 0.18), true)
	var haze_alpha := 0.11 + sin(pulse * 0.55) * 0.025
	for index in range(5):
		var y := rect.position.y + rect.size.y * (0.16 + float(index) * 0.105)
		var width := rect.size.x * (0.55 + float(index % 2) * 0.16)
		var x := rect.position.x + fmod(pulse * (8.0 + index * 2.0) + float(index) * 91.0, rect.size.x + width) - width
		_draw_soft_band(Rect2(Vector2(x, y), Vector2(width, 16 + index * 3)), Color(0.92, 0.88, 0.76, haze_alpha))

func _draw_painted_midground(rect: Rect2) -> void:
	if panel_backdrop:
		return
	_draw_combat_stage_texture_layer(stage_midground_texture, rect, COMBAT_STAGE_MIDGROUND_ALPHA)

func _draw_painted_floor(rect: Rect2) -> void:
	if panel_backdrop:
		return
	_draw_combat_stage_texture_layer(stage_floor_texture, rect, COMBAT_STAGE_FLOOR_ALPHA)

func _draw_combat_stage_texture_layer(texture: Texture2D, rect: Rect2, alpha: float) -> void:
	if not COMBAT_STAGE_ASSET_LAYERS_ENABLED or texture == null:
		return
	_draw_cover_texture(texture, rect, Color(1.0, 1.0, 1.0, alpha))

func _draw_cover_texture(texture: Texture2D, rect: Rect2, modulate: Color) -> void:
	var texture_size := texture.get_size()
	if texture_size.x <= 0.0 or texture_size.y <= 0.0:
		return
	var scale: float = maxf(rect.size.x / texture_size.x, rect.size.y / texture_size.y)
	var source_size := rect.size / scale
	var source_pos := (texture_size - source_size) * 0.5
	draw_texture_rect_region(texture, rect, Rect2(source_pos, source_size), modulate)

func _draw_parallax_silhouette(rect: Rect2) -> void:
	var horizon := rect.position.y + rect.size.y * 0.50
	var far := terrain_color.darkened(0.38)
	var mid := terrain_color.darkened(0.22)
	if _is_snow_terrain():
		far = Color(0.34, 0.40, 0.45, 0.42)
		mid = Color(0.50, 0.56, 0.60, 0.36)
	elif _is_city_terrain():
		far = Color(0.10, 0.09, 0.08, 0.44)
		mid = Color(0.20, 0.13, 0.09, 0.42)
	elif _is_forest_terrain():
		far = Color(0.08, 0.14, 0.10, 0.45)
		mid = Color(0.12, 0.22, 0.14, 0.40)
	_draw_mountain_band(rect, horizon - 58.0, 0.34, far)
	_draw_mountain_band(rect, horizon - 28.0, 0.22, mid)
	if _is_city_terrain():
		_draw_roofline(rect, horizon - 78.0)
	elif _is_forest_terrain():
		_draw_bamboo_cluster(rect, horizon - 72.0, rect.position.x + rect.size.x * 0.12, Color(0.04, 0.12, 0.07, 0.42))
		_draw_bamboo_cluster(rect, horizon - 64.0, rect.position.x + rect.size.x * 0.82, Color(0.04, 0.12, 0.07, 0.36))

func _draw_mountain_band(rect: Rect2, base_y: float, roughness: float, color: Color) -> void:
	var points := PackedVector2Array()
	var colors := PackedColorArray()
	points.append(Vector2(rect.position.x, rect.position.y + rect.size.y))
	colors.append(color)
	var steps := 9
	for i in range(steps + 1):
		var x := rect.position.x + rect.size.x * float(i) / float(steps)
		var y := base_y - sin(float(i) * 1.41 + pulse * 0.04) * rect.size.y * roughness * 0.18
		points.append(Vector2(x, y))
		colors.append(color)
	points.append(Vector2(rect.position.x + rect.size.x, rect.position.y + rect.size.y))
	colors.append(color)
	draw_polygon(points, colors)

func _draw_roofline(rect: Rect2, y: float) -> void:
	var roof_color := Color(0.08, 0.055, 0.045, 0.55)
	for i in range(5):
		var x := rect.position.x + float(i) * rect.size.x * 0.24 - 30.0
		var roof := PackedVector2Array([
			Vector2(x, y + 28.0),
			Vector2(x + 66.0, y),
			Vector2(x + 144.0, y + 28.0),
			Vector2(x + 130.0, y + 36.0),
			Vector2(x + 11.0, y + 36.0)
		])
		draw_polygon(roof, PackedColorArray([roof_color, roof_color, roof_color, roof_color, roof_color]))
		draw_line(Vector2(x + 8.0, y + 34.0), Vector2(x + 136.0, y + 34.0), Color(0.0, 0.0, 0.0, 0.34), 4.0)

func _draw_bamboo_cluster(rect: Rect2, y: float, x: float, color: Color) -> void:
	for i in range(7):
		var stalk_x := x + float(i - 3) * 9.0
		var top := y - float((i * 13) % 26)
		draw_line(Vector2(stalk_x, rect.position.y + rect.size.y), Vector2(stalk_x + sin(float(i)) * 8.0, top), color, 2.0)
		draw_line(Vector2(stalk_x + 2.0, top + 28.0), Vector2(stalk_x + 24.0, top + 18.0), color, 1.3)
		draw_line(Vector2(stalk_x - 2.0, top + 42.0), Vector2(stalk_x - 22.0, top + 34.0), color, 1.3)

func _draw_stage_back_life(rect: Rect2) -> void:
	var ground_y := _ground_y(rect)
	var rail_y := ground_y - 64.0
	var rail_color := Color(0.02, 0.016, 0.012, COMBAT_STAGE_BACK_RAIL_ALPHA)
	# 远处塔影：给左右两侧一点纵深，不再是一张纸剪影
	_draw_far_pagoda(Vector2(rect.position.x + rect.size.x * 0.108, rail_y + 12.0), 1.0, Color(0.045, 0.036, 0.028, 0.52))
	_draw_far_pagoda(Vector2(rect.position.x + rect.size.x * 0.888, rail_y + 7.0), 0.78, Color(0.038, 0.031, 0.024, 0.44))
	# 一道木栏：上下两根横枋 + 等距立柱，读得出「院子」的边界而不是一根铁丝
	var rail_left := rect.position.x + 30.0
	var rail_right := rect.position.x + rect.size.x - 30.0
	draw_line(Vector2(rail_left, rail_y), Vector2(rail_right, rail_y - 6.0), rail_color, 4.0)
	draw_line(Vector2(rail_left + 14.0, rail_y + 15.0), Vector2(rail_right - 14.0, rail_y + 9.0), rail_color.lerp(Color(0.35, 0.26, 0.16, 1.0), 0.22), 2.2)
	var post_count := 13
	for i in range(post_count):
		var t := float(i) / float(post_count - 1)
		var px := lerpf(rail_left + 6.0, rail_right - 6.0, t)
		var py := rail_y - 6.0 * t
		draw_line(Vector2(px, py), Vector2(px, py + 22.0), rail_color, 2.4)
		draw_circle(Vector2(px, py + 1.0), 1.8, Color(accent_color.r, accent_color.g, accent_color.b, 0.20))
	for i in range(COMBAT_STAGE_SPECTATOR_COUNT):
		var t := float(i) / float(maxi(1, COMBAT_STAGE_SPECTATOR_COUNT - 1))
		var x := lerpf(rect.position.x + rect.size.x * 0.08, rect.position.x + rect.size.x * 0.92, t)
		var bob := sin(pulse * 0.82 + float(i) * 0.73) * 1.4
		var y := rail_y + 13.0 + float(i % 3) * 2.4 + bob
		var alpha := 0.18 + float(i % 3) * 0.018
		_draw_stage_spectator(Vector2(x, y), 0.62 + float(i % 2) * 0.08, alpha)
	# 立幡：横杆挑出布幡，比原来的小三角旗更有仪式感
	for i in range(4):
		var x := rect.position.x + rect.size.x * (0.20 + float(i) * 0.20)
		_draw_stage_banner(Vector2(x, rail_y + 12.0), rail_y - 96.0 - float(i % 2) * 8.0, i)

func _draw_far_pagoda(base: Vector2, scale: float, color: Color) -> void:
	var s := scale
	# 塔身
	draw_rect(Rect2(base + Vector2(-9.0, -44.0) * s, Vector2(18.0, 46.0) * s), color, true)
	# 三层飞檐
	for i in range(3):
		var y := base.y - (48.0 + float(i) * 24.0) * s
		var w := (36.0 - float(i) * 7.0) * s
		var eave := PackedVector2Array([
			Vector2(base.x - w, y),
			Vector2(base.x - w * 0.42, y - 5.0 * s),
			Vector2(base.x, y - 13.0 * s),
			Vector2(base.x + w * 0.42, y - 5.0 * s),
			Vector2(base.x + w, y),
			Vector2(base.x + w * 0.74, y + 6.0 * s),
			Vector2(base.x, y + 3.0 * s),
			Vector2(base.x - w * 0.74, y + 6.0 * s)
		])
		draw_polygon(eave, PackedColorArray([color, color, color, color, color, color.darkened(0.35), color.darkened(0.35), color.darkened(0.35)]))
	# 塔刹
	draw_line(Vector2(base.x, base.y - 48.0 * s), Vector2(base.x, base.y - 96.0 * s), color, 1.8 * s)
	draw_circle(Vector2(base.x, base.y - 96.0 * s), 2.6 * s, Color(accent_color.r, accent_color.g, accent_color.b, 0.34))

func _draw_stage_banner(base: Vector2, top_y: float, index: int) -> void:
	var sway := sin(pulse * 0.55 + float(index) * 0.9)
	var pole_color := Color(0.042, 0.028, 0.016, 0.58)
	var pole_x := base.x
	# 幡杆
	draw_line(Vector2(pole_x, base.y), Vector2(pole_x, top_y), pole_color, 3.2)
	draw_line(Vector2(pole_x - 1.0, base.y), Vector2(pole_x - 6.0, base.y + 3.0), pole_color, 2.0)
	draw_line(Vector2(pole_x + 1.0, base.y), Vector2(pole_x + 6.0, base.y + 3.0), pole_color, 2.0)
	# 横杆
	var arm := 40.0
	draw_line(Vector2(pole_x - 5.0, top_y + 3.0), Vector2(pole_x + arm, top_y + 6.0 + sway * 0.5), pole_color, 2.0)
	# 顶饰
	draw_circle(Vector2(pole_x, top_y - 2.0), 2.8, Color(accent_color.r, accent_color.g, accent_color.b, 0.52))
	# 垂布
	var cloth_top := Vector2(pole_x + 7.0, top_y + 7.0)
	var cloth_w := 32.0 + float(index % 2) * 6.0
	var cloth_h := 66.0 + float(index % 3) * 9.0
	var wave := sway * 3.2
	var cloth := PackedVector2Array([
		cloth_top,
		cloth_top + Vector2(cloth_w, -1.0 + sway * 0.5),
		cloth_top + Vector2(cloth_w * 0.86 + wave * 0.5, cloth_h),
		cloth_top + Vector2(cloth_w * 0.46 + wave, cloth_h + 6.0),
		cloth_top + Vector2(wave, cloth_h - 2.0)
	])
	draw_polygon(cloth, PackedColorArray([
		Color(0.60, 0.38, 0.17, 0.46),
		Color(0.72, 0.47, 0.20, 0.40),
		Color(0.36, 0.21, 0.10, 0.34),
		Color(0.26, 0.15, 0.07, 0.30),
		Color(0.44, 0.27, 0.12, 0.36)
	]))
	# 布面折痕 + 下缘墨线
	draw_line(cloth[1], cloth[2], Color(0.90, 0.72, 0.42, 0.22), 1.2)
	draw_line(cloth_top + Vector2(cloth_w * 0.34, 2.0), cloth_top + Vector2(cloth_w * 0.30 + wave, cloth_h - 4.0), Color(0.22, 0.12, 0.05, 0.30), 1.2)
	draw_line(cloth_top + Vector2(cloth_w * 0.62, 2.0), cloth_top + Vector2(cloth_w * 0.58 + wave, cloth_h - 3.0), Color(0.92, 0.74, 0.44, 0.16), 1.0)
	draw_line(cloth[2], cloth[3], Color(0.18, 0.10, 0.04, 0.34), 1.4)
	# 飘带
	draw_line(cloth_top + Vector2(5.0, cloth_h), cloth_top + Vector2(3.0 + sway * 5.0, cloth_h + 16.0), Color(0.66, 0.40, 0.18, 0.32), 1.6)

func _draw_stage_spectator(pos: Vector2, scale: float, alpha: float) -> void:
	var body_color := Color(0.018, 0.014, 0.010, alpha)
	var trim_color := Color(accent_color.r, accent_color.g, accent_color.b, alpha * 0.44)
	draw_circle(pos + Vector2(0.0, -15.0) * scale, 4.8 * scale, body_color.lightened(0.10))
	draw_line(pos + Vector2(0.0, -10.0) * scale, pos + Vector2(0.0, 10.0) * scale, body_color, 4.2 * scale)
	draw_line(pos + Vector2(-5.0, -4.0) * scale, pos + Vector2(5.0, 4.0) * scale, trim_color, 1.2 * scale)
	draw_line(pos + Vector2(-4.0, 10.0) * scale, pos + Vector2(-8.0, 18.0) * scale, body_color, 2.0 * scale)
	draw_line(pos + Vector2(4.0, 10.0) * scale, pos + Vector2(8.0, 18.0) * scale, body_color, 2.0 * scale)

func _draw_stage_mid_props(rect: Rect2) -> void:
	var ground_y := _ground_y(rect)
	# 两侧摆件：形成左右配重，中间留给打斗
	_draw_stage_weapon_rack(Vector2(rect.position.x + rect.size.x * 0.132, ground_y + 26.0), 1.45)
	_draw_stage_battle_crate(Vector2(rect.position.x + rect.size.x * 0.083, ground_y + 52.0), 1.34)
	_draw_stage_floor_lantern(Vector2(rect.position.x + rect.size.x * 0.186, ground_y + 16.0), 1.30)
	_draw_stage_floor_lantern(Vector2(rect.position.x + rect.size.x * 0.842, ground_y + 10.0), 1.38)
	_draw_stage_weapon_rack(Vector2(rect.position.x + rect.size.x * 0.906, ground_y + 22.0), 1.32)
	_draw_stage_battle_crate(Vector2(rect.position.x + rect.size.x * 0.952, ground_y + 50.0), 1.28)
	# 地面碎石与草簇：补足前景材质
	_draw_ground_pebbles(rect, ground_y)

func _draw_ground_pebbles(rect: Rect2, ground_y: float) -> void:
	var spots := [
		Vector2(0.048, 40.0), Vector2(0.106, 58.0), Vector2(0.152, 74.0),
		Vector2(0.238, 68.0), Vector2(0.842, 70.0), Vector2(0.902, 56.0),
		Vector2(0.948, 42.0), Vector2(0.70, 78.0), Vector2(0.34, 80.0)
	]
	for i in range(spots.size()):
		var spot: Vector2 = spots[i]
		var p := Vector2(rect.position.x + rect.size.x * spot.x, ground_y + spot.y)
		var w := 13.0 + float(i % 3) * 5.0
		_draw_ellipse(p + Vector2(1.5, 3.5), Vector2(w * 0.72, w * 0.22), Color(0.0, 0.0, 0.0, 0.20))
		_draw_ellipse(p, Vector2(w * 0.38, w * 0.15), Color(0.085, 0.068, 0.048, 0.55))
		_draw_ellipse(p - Vector2(0.0, 1.2), Vector2(w * 0.26, w * 0.085), Color(0.215, 0.178, 0.122, 0.42))
		draw_line(p - Vector2(w * 0.30, 0.0), p - Vector2(w * 0.06, 5.0), Color(0.30, 0.25, 0.17, 0.22), 1.2)
	# 零散草簇
	for i in range(6):
		var x := rect.position.x + rect.size.x * (0.06 + float(i) * 0.176)
		var base := Vector2(x, ground_y + 58.0 + float(i % 2) * 8.0)
		_draw_grass_tuft(base, 12.0 + float(i % 3) * 4.0, Color(0.10, 0.11, 0.055, 0.34))

func _draw_grass_tuft(base: Vector2, height: float, color: Color) -> void:
	for i in range(5):
		var lean := (float(i) - 2.0) * 2.4 + sin(pulse * 1.1 + float(i)) * 0.8
		var tip := base + Vector2(lean * 1.6, -height * (0.62 + float(i % 3) * 0.16))
		draw_line(base + Vector2(lean * 0.3, 0.0), tip, color, 1.3)

func _draw_stage_weapon_rack(pos: Vector2, scale: float) -> void:
	var alpha := 0.56
	# 架身
	draw_line(pos + Vector2(-11.0, 20.0) * scale, pos + Vector2(-4.0, -20.0) * scale, Color(0.028, 0.018, 0.012, alpha), 2.4 * scale)
	draw_line(pos + Vector2(12.0, 20.0) * scale, pos + Vector2(4.0, -20.0) * scale, Color(0.028, 0.018, 0.012, alpha), 2.4 * scale)
	draw_line(pos + Vector2(-17.0, -9.0) * scale, pos + Vector2(17.0, -11.0) * scale, Color(accent_color.r, accent_color.g, accent_color.b, alpha * 0.60), 1.6 * scale)
	draw_line(pos + Vector2(-12.0, 19.0) * scale, pos + Vector2(13.0, 18.0) * scale, Color(0.02, 0.014, 0.009, alpha * 0.9), 2.0 * scale)
	# 架上的枪与刀
	for i in range(3):
		var x := (-8.0 + float(i) * 8.0) * scale
		draw_line(pos + Vector2(x, 13.0 * scale), pos + Vector2(x + 7.0 * scale, -31.0 * scale), Color(0.80, 0.76, 0.60, alpha * 0.72), 1.2 * scale)
		draw_line(pos + Vector2(x + 7.0 * scale, -31.0 * scale), pos + Vector2(x + 13.0 * scale, -40.0 * scale), Color(0.90, 0.84, 0.66, alpha * 0.62), 1.0 * scale)
		draw_circle(pos + Vector2(x + 13.0 * scale, -40.0 * scale), 1.4 * scale, Color(0.86, 0.72, 0.44, alpha * 0.5))

func _draw_stage_floor_lantern(pos: Vector2, scale: float) -> void:
	var alpha := 0.62
	# 灯杆
	draw_line(pos + Vector2(0.0, 12.0) * scale, pos + Vector2(0.0, -14.0) * scale, Color(0.05, 0.032, 0.018, alpha), 1.8 * scale)
	# 暖光晕（避免出现刺眼红点）
	draw_circle(pos + Vector2(0.0, -6.0) * scale, 34.0 * scale, Color(1.0, 0.62, 0.26, 0.045))
	draw_circle(pos + Vector2(0.0, -6.0) * scale, 16.0 * scale, Color(1.0, 0.70, 0.34, 0.070))
	# 灯笼纸罩：暖黄纸面 + 上下墨框
	draw_rect(Rect2(pos + Vector2(-5.0, -11.0) * scale, Vector2(10.0, 11.0) * scale), Color(0.94, 0.68, 0.34, alpha * 0.70), true)
	draw_rect(Rect2(pos + Vector2(-5.5, -11.5) * scale, Vector2(11.0, 12.0) * scale), Color(0.10, 0.06, 0.03, alpha * 0.9), false, 1.0 * scale)
	draw_line(pos + Vector2(-5.0, -6.0) * scale, pos + Vector2(5.0, -6.0) * scale, Color(0.10, 0.06, 0.03, alpha * 0.7), 1.0 * scale)
	# 底座
	draw_line(pos + Vector2(-4.0, 12.0) * scale, pos + Vector2(4.0, 12.0) * scale, Color(0.03, 0.02, 0.012, alpha), 2.0 * scale)

func _draw_stage_battle_crate(pos: Vector2, scale: float) -> void:
	var size := Vector2(26.0, 16.0) * scale
	var rect := Rect2(pos - size * 0.5, size)
	draw_rect(rect, Color(0.075, 0.050, 0.030, 0.62), true)
	draw_rect(rect, Color(0.0, 0.0, 0.0, 0.34), false, 1.2 * scale)
	draw_line(rect.position + Vector2(3.0, size.y * 0.5), rect.position + Vector2(size.x - 3.0, size.y * 0.45), Color(accent_color.r, accent_color.g, accent_color.b, 0.24), 1.2 * scale)
	draw_line(rect.position + Vector2(size.x * 0.5, 2.0), rect.position + Vector2(size.x * 0.5, size.y - 2.0), Color(0.0, 0.0, 0.0, 0.28), 1.0 * scale)

func _draw_lane(rect: Rect2) -> void:
	var ground_y := _ground_y(rect)
	if panel_backdrop:
		# shader 已铺好石板地面，这里叠加墨迹/脚印/浮尘/受光
		# 两道站位投影 + 一圈暖色舞台光圈（原来那两个半屏宽的椭圆墨渍像
		# 抹脏的橡皮擦，现在收成"脚下这一点"和"舞台中线这一圈"）
		for foot_x in [0.28, 0.72]:
			var foot_pos := Vector2(rect.position.x + rect.size.x * float(foot_x), ground_y + 38.0)
			_draw_ellipse(foot_pos, Vector2(58.0, 15.0), Color(0.0, 0.0, 0.0, 0.20))
			_draw_ellipse(foot_pos + Vector2(0.0, 1.5), Vector2(34.0, 8.0), Color(0.0, 0.0, 0.0, 0.18))
		var ring_center := Vector2(rect.position.x + rect.size.x * 0.50, ground_y + 30.0)
		_draw_ellipse_ring(ring_center, Vector2(rect.size.x * 0.40, 40.0), Color(accent_color.r, accent_color.g, accent_color.b, 0.055), 1.2)
		# 石板地面：程序化的透视线缝，保证 1280x720 下也能看见地面的材质
		_draw_paved_ground(rect, ground_y)
		# 扫帚痕：几道很淡的弧线，让地面“有被扫过”的质感
		for i in range(5):
			var y := ground_y + 8.0 + float(i) * 16.0
			var sway := sin(pulse * 0.6 + float(i) * 0.7) * 2.0
			var pts := PackedVector2Array()
			for j in range(9):
				var t := float(j) / 8.0
				var x := lerpf(rect.position.x + 60.0, rect.position.x + rect.size.x - 60.0, t)
				pts.append(Vector2(x, y + sin(t * PI * 1.6 + float(i)) * 3.0 + sway * t))
			draw_polyline(pts, Color(0.016, 0.012, 0.008, 0.13 - float(i) * 0.014), 1.2)
		# 双方站位的脚印（一前一后，指向对手）
		_draw_footprint_trail(Vector2(rect.position.x + rect.size.x * 0.18, ground_y + 34.0), Vector2(rect.position.x + rect.size.x * 0.30, ground_y + 46.0), 4)
		_draw_footprint_trail(Vector2(rect.position.x + rect.size.x * 0.82, ground_y + 30.0), Vector2(rect.position.x + rect.size.x * 0.70, ground_y + 44.0), 4)
		# 缓慢上升的浮尘（暖光里能看见空气）
		for i in range(24):
			var seed := float(i)
			var span := 150.0
			var rise := fmod(seed * 37.0 + pulse * (7.0 + fmod(seed * 5.0, 6.0)), span)
			var x := rect.position.x + fmod(seed * 113.0 + pulse * (3.0 + fmod(seed * 3.0, 4.0)), rect.size.x)
			var y := ground_y + 52.0 - rise
			var mote_alpha := (1.0 - rise / span) * 0.17
			draw_circle(Vector2(x, y), 0.8 + fmod(seed, 2.0) * 0.7, Color(1.0, 0.90, 0.66, mote_alpha))
		return
	var lane_color := terrain_color.lightened(0.12)
	var shadow_color := Color(0.0, 0.0, 0.0, 0.22)
	var lane := PackedVector2Array([
		Vector2(rect.position.x + rect.size.x * 0.06, ground_y - 24.0),
		Vector2(rect.position.x + rect.size.x * 0.94, ground_y - 24.0),
		Vector2(rect.position.x + rect.size.x * 1.06, rect.position.y + rect.size.y + 10.0),
		Vector2(rect.position.x - rect.size.x * 0.06, rect.position.y + rect.size.y + 10.0)
	])
	draw_polygon(lane, PackedColorArray([lane_color.darkened(0.18), lane_color.darkened(0.10), lane_color.darkened(0.34), lane_color.darkened(0.30)]))
	for i in range(8):
		var y := ground_y + float(i) * 19.0
		var alpha := 0.18 - float(i) * 0.012
		draw_line(Vector2(rect.position.x + 44.0 + i * 8.0, y), Vector2(rect.position.x + rect.size.x - 64.0 - i * 6.0, y - 6.0), Color(0.0, 0.0, 0.0, alpha), 1.4)
	_draw_ellipse(Vector2(rect.position.x + rect.size.x * 0.50, ground_y + 56.0), Vector2(rect.size.x * 0.44, 30.0), shadow_color)
	_draw_ellipse(Vector2(rect.position.x + rect.size.x * 0.50, ground_y + 35.0), Vector2(rect.size.x * 0.32, 17.0), Color(accent_color.r, accent_color.g, accent_color.b, 0.08))

## 战斗地面：透视石板。
## 原来这里是 8 条贯通全宽的横线 + 竖缝——和街面上踩过的同一个坑：整块地面
## 读成一张巨大的木地板，然后 overlay 又和 backdrop shader 里那套透视石板
## 叠在一起，两套缝互相打架，地面就变成一片"灰白带纹路的板子"。
## 现在改成逐块石块的多边形铺装：近大远小、近暗远灰、缝是石块间的真实空隙。
func _draw_paved_ground(rect: Rect2, ground_y: float) -> void:
	var top := ground_y + 2.0
	var bottom := rect.position.y + rect.size.y
	if bottom - top < 12.0:
		return
	var rows := 11
	var ys: Array[float] = []
	for i in range(rows + 1):
		var t := float(i) / float(rows)
		ys.append(top + (bottom - top) * pow(t, 1.62))
	# 先铺一层"地面底色"。没有这层，row_fade 与石块间隙露出的是 backdrop
	# 的深色，整片铺装会读成一堵砌好的砖墙而不是"站得住脚的地"。
	_draw_vertical_gradient(
		Rect2(Vector2(rect.position.x, top), Vector2(rect.size.x, bottom - top)),
		Color(0.176, 0.148, 0.112, 0.86),
		Color(0.098, 0.082, 0.058, 0.94)
	)
	for r in range(rows):
		var y0: float = ys[r]
		var y1: float = ys[r + 1]
		if y1 - y0 < 1.2:
			continue
		var depth := float(r) / float(rows - 1)
		var cols := 13
		var stagger := 0.5 if r % 2 == 1 else 0.0
		var spread := lerpf(0.92, 1.14, depth)
		var cell_w := rect.size.x * spread / float(cols)
		var left := rect.position.x + rect.size.x * 0.5 - cell_w * float(cols) * 0.5
		var gap := 1.1 + depth * 0.8
		# 最上面两排淡出，和 backdrop shader 的地面无缝交叠（否则会出现
		# 一条横向的"两套铺装交界线"，看起来像地面被切了一刀）
		var row_fade := clampf((float(r) - 0.5) / 3.0, 0.0, 1.0)
		for c in range(cols + 1):
			var seed := _stage_seed(r * 61 + c * 13)
			var shade := float((seed / 3) % 1000) / 999.0
			var wide := 1.0
			if seed % 9 == 0:
				wide = 1.5
			var x0 := left + cell_w * (float(c) + stagger) + (float((seed / 7) % 100) / 100.0 - 0.5) * cell_w * 0.10
			var x1 := x0 + cell_w * wide
			var jy0 := (float((seed / 11) % 100) / 100.0 - 0.5) * (y1 - y0) * 0.22
			var jy1 := (float((seed / 17) % 100) / 100.0 - 0.5) * (y1 - y0) * 0.22
			# 石块：四角乱抖的平石板。这一层只负责"铺装读法"，
			# 材质细节交给 backdrop shader；两边都做圆石头就叠成一片泡泡。
			var quad := PackedVector2Array([
				Vector2(x0 + gap * 0.5, y0 + gap * 0.6 + jy0),
				Vector2(x1 - gap * 0.5, y0 + gap * 0.6 - jy0),
				Vector2(x1 - gap * 0.5, y1 - gap * 0.6 + jy1),
				Vector2(x0 + gap * 0.5, y1 - gap * 0.6 - jy1),
			])
			var tone := terrain_color.darkened(0.34).lerp(Color(0.300, 0.248, 0.176), 0.50)
			tone = tone.lightened((shade - 0.5) * 0.085)
			tone = tone.darkened(0.04 + depth * 0.26)
			tone.a = (0.72 + shade * 0.16) * row_fade
			draw_polygon(quad, PackedColorArray([tone, tone, tone.darkened(0.05), tone.darkened(0.05)]))
		# 磨损：几处被踩亮的斑，把规整的砖缝打散一点
		var wear_seed := _stage_seed(r * 131 + 7)
		if wear_seed % 3 == 0:
			var wx := left + cell_w * float((wear_seed / 5) % cols)
			var wy := (y0 + y1) * 0.5
			_draw_ellipse(Vector2(wx, wy), Vector2(cell_w * 0.55, (y1 - y0) * 0.42),
				Color(0.36, 0.30, 0.21, 0.055 * row_fade))
	# 中庭受光：舞台中央一块暖色亮带，把两名对手的站位衬出来
	var lit_center := Vector2(rect.position.x + rect.size.x * 0.50, ground_y + 46.0)
	_draw_ellipse(lit_center, Vector2(rect.size.x * 0.30, 26.0), Color(0.92, 0.70, 0.40, 0.045))
	# 地面接舞台前缘的压深，避免地面一路亮到操作栏
	var near_top := rect.position.y + rect.size.y * 0.80
	_draw_vertical_gradient(
		Rect2(Vector2(rect.position.x, near_top), Vector2(rect.size.x, rect.position.y + rect.size.y - near_top)),
		Color(0.020, 0.015, 0.010, 0.0),
		Color(0.014, 0.010, 0.007, 0.46)
	)


func _stage_seed(value: int) -> int:
	var v := (value * 374761393 + 1442695040) ^ 2246822519
	v = (v ^ (v >> 13)) * 1274126177
	return (v ^ (v >> 16)) & 0x7fffffff


func _draw_footprint_trail(from: Vector2, to: Vector2, count: int) -> void:
	var dir := (to - from).normalized()
	var side := Vector2(-dir.y, dir.x)
	for i in range(count):
		var t := float(i) / float(maxi(1, count - 1))
		var center := from.lerp(to, t)
		var offset := side * (4.0 if i % 2 == 0 else -4.0)
		var p := center + offset
		var fade := 0.30 - t * 0.10
		_draw_ellipse(p, Vector2(5.0, 2.1), Color(0.02, 0.015, 0.010, fade))
		_draw_ellipse(p + Vector2(0.0, 1.0), Vector2(3.2, 1.2), Color(0.14, 0.11, 0.075, fade * 0.5))

func _draw_combatants(rect: Rect2) -> void:
	var ground_y := _ground_y(rect)
	var intro_ease := intro * intro
	var player_foot := Vector2(rect.position.x + rect.size.x * 0.28 - 128.0 * intro_ease, ground_y + 40.0 + intro_ease * 8.0)
	var enemy_foot := Vector2(rect.position.x + rect.size.x * 0.72 + 128.0 * intro_ease, ground_y + 35.0 + intro_ease * 6.0)
	var player_pose := _actor_pose("player", player_foot)
	var enemy_pose := _actor_pose("enemy", enemy_foot)
	var player_draw_foot: Vector2 = player_pose.get("foot", player_foot)
	var enemy_draw_foot: Vector2 = enemy_pose.get("foot", enemy_foot)
	var player_action := float(player_pose.get("action", 0.0))
	var enemy_action := float(enemy_pose.get("action", 0.0))
	var player_height := _scaled_stage_actor_height(PLAYER_STAGE_HEIGHT, rect)
	var enemy_height := _scaled_stage_actor_height(ENEMY_STAGE_HEIGHT, rect)
	var player_draw_texture := _actor_texture_for_pose("player", player_texture, player_pose)
	var enemy_draw_texture := _actor_texture_for_pose("enemy", enemy_texture, enemy_pose)
	var player_shadow_scale := 1.08 + player_action * 0.08 + float(player_pose.get("low_hp", 0.0)) * 0.04
	var enemy_shadow_scale := 1.15 + enemy_action * 0.08 + float(enemy_pose.get("low_hp", 0.0)) * 0.04
	var shake := _stage_shake_offset()
	_draw_combat_footwork_trails(rect, player_draw_foot, enemy_draw_foot, player_pose, enemy_pose)
	_draw_actor_shadow(player_draw_foot + shake, player_shadow_scale)
	_draw_actor_shadow(enemy_draw_foot + shake, enemy_shadow_scale)
	_draw_actor_contact_light(player_draw_foot + shake, accent_color, 0.90 + player_action * 0.45, 1.0)
	_draw_actor_contact_light(enemy_draw_foot + shake, Color(0.92, 0.66, 0.36), 0.52 + enemy_action * 0.40, 1.08)
	_draw_actor_combat_pose_lines(player_draw_foot + shake, "player", player_pose, accent_color.lightened(0.12))
	_draw_actor_combat_pose_lines(enemy_draw_foot + shake, "enemy", enemy_pose, Color(0.95, 0.28, 0.18))
	_update_actor_view("player", _player_view, player_pose, player_draw_texture, player_height, player_action, shake)
	_update_actor_view("enemy", _enemy_view, enemy_pose, enemy_draw_texture, enemy_height, enemy_action, shake)
	if player_draw_texture == null:
		_draw_actor_fallback(player_draw_foot, accent_color, "你")
	if enemy_draw_texture == null:
		_draw_actor_fallback(enemy_draw_foot, Color(0.62, 0.18, 0.14), str(enemy.get("name", "敌")))
	_draw_action_effects(rect, player_foot, enemy_foot)

func _actor_base_tint(side: String, pose: Dictionary) -> Color:
	var tint := Color(1.0, 1.0, 1.0, 1.0)
	if side == "enemy":
		tint = Color(1.0, 0.965, 0.925, 1.0)
	if bool(pose.get("collapsed", false)):
		tint = tint.darkened(0.30)
	return tint

func _update_actor_view(side: String, view: Control, pose: Dictionary, texture: Texture2D,
		target_height: float, action_intensity: float, shake: Vector2) -> void:
	if view == null:
		return
	if texture == null:
		view.visible = false
		return
	view.visible = true
	var current_texture: Variant = view.get("_texture")
	if current_texture != texture:
		view.call("set_texture", texture)
	var foot: Vector2 = pose.get("foot", Vector2.ZERO) + shake
	var draw_height := target_height + action_intensity * 8.0 * _stage_motion_scale()
	view.call("update_pose", foot, draw_height, pose, _actor_base_tint(side, pose), pulse)

func _actor_pose(side: String, base_foot: Vector2) -> Dictionary:
	var hp_ratio := _actor_hp_ratio(side)
	var low_hp := 0.0
	if hp_ratio > 0.0 and hp_ratio <= LOW_HP_STANCE_THRESHOLD:
		low_hp = clampf((LOW_HP_STANCE_THRESHOLD - hp_ratio) / LOW_HP_STANCE_THRESHOLD, 0.0, 1.0)
	var pose := {
		"foot": base_foot,
		"action": 0.0,
		"hurt": 0.0,
		"flash": 0.0,
		"scale_x": 1.0 + low_hp * 0.04,
		"scale_y": 1.0 - low_hp * 0.07,
		"lift": -low_hp * 3.0,
		"afterimage": 0.0,
		"afterimage_x": 0.0,
		"low_hp": low_hp,
		"frame_action": "idle",
		"frame_index": int(floor(pulse * 2.0)) % 2,
		"collapsed": false
	}
	if hp_ratio <= 0.0:
		pose["scale_x"] = 1.34
		pose["scale_y"] = 0.42
		pose["lift"] = 0.0
		pose["collapsed"] = true
		pose["frame_action"] = "down"
		pose["frame_index"] = 0
		pose["foot"] = base_foot + Vector2(0.0, 8.0)
		return pose
	if event_timer <= 0.0:
		return pose
	var hostile_event := event_kind == "damage" or event_kind == "phase" or event_kind == "stun" or event_kind == "miss"
	if not hostile_event:
		return pose
	var motion_scale := _stage_motion_scale()
	var attacker_side := "player" if event_target == "enemy" else "enemy"
	var elapsed := 1.0 - _event_life_ratio()
	var windup := _pose_window(elapsed, 0.16, 0.17)
	var drive := _pose_window(elapsed, 0.48, 0.27)
	var recover := _pose_window(elapsed, 0.78, 0.24)
	var hit_hold := _hit_freeze_alpha()
	if side == attacker_side:
		var direction := 1.0 if side == "player" else -1.0
		var lunge := drive * (ACTOR_LUNGE_PIXELS + hit_hold * 8.0) * motion_scale
		var windback := windup * ACTOR_WINDUP_PIXELS * motion_scale
		var settle := recover * ACTOR_RECOVER_PIXELS * motion_scale
		var attack_foot: Vector2 = pose["foot"]
		pose["foot"] = attack_foot + Vector2(direction * (lunge - windback - settle), (-drive * 4.0 + windup * 1.5) * motion_scale)
		# 前摇 = 蓄力压缩（蹲身蓄劲）：横向略收、纵向压低；出手时再拉开前冲
		pose["scale_x"] = float(pose["scale_x"]) + drive * ACTOR_ATTACK_STRETCH + windup * 0.035
		pose["scale_y"] = float(pose["scale_y"]) - windup * 0.065 - drive * 0.03
		pose["action"] = clampf(maxf(drive, windup * 0.55) + hit_hold * 0.20, 0.0, 1.0)
		pose["afterimage"] = clampf(drive + hit_hold * 0.35, 0.0, 1.0)
		pose["afterimage_x"] = -direction * (24.0 + lunge * 0.65)
		pose["frame_action"] = "attack"
		if drive > 0.34 or hit_hold > 0.20:
			pose["frame_index"] = 1
		elif recover > 0.36:
			pose["frame_index"] = 2
		else:
			pose["frame_index"] = 0
	elif event_kind != "miss" and side == event_target:
		var hurt_direction := -1.0 if side == "player" else 1.0
		var hurt_wave := sin(elapsed * PI * 3.0) * (1.0 - hit_hold) * 3.0 * motion_scale
		var hurt_foot: Vector2 = pose["foot"]
		pose["foot"] = hurt_foot + Vector2(hurt_direction * (hit_hold * ACTOR_HURT_RECOIL_PIXELS * motion_scale + hurt_wave), hit_hold * 2.5 * motion_scale)
		pose["scale_x"] = float(pose["scale_x"]) + hit_hold * ACTOR_HURT_SQUASH
		pose["scale_y"] = float(pose["scale_y"]) - hit_hold * ACTOR_HURT_SQUASH
		pose["hurt"] = hit_hold
		pose["flash"] = hit_hold
		pose["frame_action"] = "hurt"
		pose["frame_index"] = 0 if hit_hold > 0.34 else 1
	return pose

func _actor_hp_ratio(side: String) -> float:
	if side == "player":
		var player_max := maxi(1, int(GameState.player.get("max_hp", 1)))
		var player_hp := int(GameState.player.get("hp", player_max))
		return clampf(float(maxi(0, player_hp)) / float(player_max), 0.0, 1.0)
	var current_enemy: Dictionary = snapshot.get("enemy", enemy)
	var enemy_max := maxi(1, int(current_enemy.get("max_hp", enemy.get("max_hp", 1))))
	var enemy_hp := int(current_enemy.get("hp", enemy.get("hp", enemy_max)))
	return clampf(float(maxi(0, enemy_hp)) / float(enemy_max), 0.0, 1.0)

func _actor_tint(side: String, base: Color, pose: Dictionary) -> Color:
	var tint := base
	var flash := float(pose.get("flash", 0.0))
	if flash > 0.01:
		var flash_color := Color(1.0, 0.58, 0.44, 1.0) if side == "enemy" else Color(1.0, 0.66, 0.55, 1.0)
		tint = tint.lerp(flash_color, clampf(flash * 0.64, 0.0, 0.64))
	var low_hp := float(pose.get("low_hp", 0.0))
	if low_hp > 0.01:
		tint = tint.lerp(Color(0.78, 0.72, 0.66, 1.0), low_hp * 0.30)
	if bool(pose.get("collapsed", false)):
		tint = tint.darkened(0.28)
	return tint

func _draw_player_actor(pose: Dictionary, target_height: float, texture: Texture2D) -> void:
	var foot: Vector2 = pose.get("foot", Vector2.ZERO)
	var action_intensity := float(pose.get("action", 0.0))
	if texture != null:
		var tint := _actor_tint("player", Color(1.0, 1.0, 1.0, 1.0), pose)
		_draw_actor_texture(texture, foot, target_height + action_intensity * 8.0 * _stage_motion_scale(), tint, action_intensity, pose)
	else:
		_draw_actor_fallback(foot, accent_color, "你")

func _draw_enemy_actor(pose: Dictionary, target_height: float, texture: Texture2D) -> void:
	var foot: Vector2 = pose.get("foot", Vector2.ZERO)
	var action_intensity := float(pose.get("action", 0.0))
	if texture != null:
		var tint := _actor_tint("enemy", Color(1.0, 0.96, 0.91, 1.0), pose)
		_draw_actor_texture(texture, foot, target_height + action_intensity * 8.0 * _stage_motion_scale(), tint, action_intensity, pose)
	else:
		_draw_actor_fallback(foot, Color(0.62, 0.18, 0.14), str(enemy.get("name", "敌")))

func _actor_texture_for_pose(side: String, fallback: Texture2D, pose: Dictionary) -> Texture2D:
	if not COMBAT_ACTOR_FRAME_ANIMATION_ENABLED:
		return fallback
	var frame_bank: Dictionary = player_frame_textures if side == "player" else enemy_frame_textures
	if frame_bank.is_empty():
		return fallback
	var action_name := str(pose.get("frame_action", "idle"))
	var frames: Array = frame_bank.get(action_name, [])
	if frames.is_empty() and action_name != "idle":
		frames = frame_bank.get("idle", [])
	if frames.is_empty():
		return fallback
	var frame_index := int(pose.get("frame_index", 0))
	return frames[abs(frame_index) % frames.size()]

func _draw_actor_texture(texture: Texture2D, foot: Vector2, target_height: float, tint: Color, action_intensity: float = 0.0, pose: Dictionary = {}) -> void:
	var texture_size := texture.get_size()
	if texture_size.x <= 0.0 or texture_size.y <= 0.0:
		return
	var scale_x := maxf(0.24, float(pose.get("scale_x", 1.0)))
	var scale_y := maxf(0.24, float(pose.get("scale_y", 1.0)))
	var lift := float(pose.get("lift", 0.0))
	var collapsed := bool(pose.get("collapsed", false))
	var factor := maxf(24.0, target_height * scale_y) / texture_size.y
	var draw_size := Vector2(texture_size.x * factor * scale_x, texture_size.y * factor)
	var anchor_y := draw_size.y + action_intensity * 5.0 + lift
	if collapsed:
		anchor_y = draw_size.y * 0.54
	var top_left := foot - Vector2(draw_size.x * 0.5, anchor_y)
	var outline := Rect2(top_left - Vector2(3.0, 1.5), draw_size + Vector2(6.0, 5.0))
	draw_texture_rect(texture, outline, false, Color(0.0, 0.0, 0.0, 0.46 + action_intensity * 0.08))
	if action_intensity > 0.01:
		draw_texture_rect(texture, Rect2(top_left - Vector2(1.5, 1.5), draw_size), false, Color(tint.r, tint.g, tint.b, 0.12 * action_intensity))
	draw_texture_rect(texture, Rect2(top_left, draw_size), false, tint)
	var flash := float(pose.get("flash", 0.0))
	if flash > 0.01:
		draw_texture_rect(texture, Rect2(top_left - Vector2(2.0, 0.0), draw_size + Vector2(4.0, 0.0)), false, Color(1.0, 0.32, 0.18, HURT_FLASH_ALPHA * flash))
	var rim_alpha := 0.13 + action_intensity * 0.10
	if float(pose.get("low_hp", 0.0)) > 0.01:
		rim_alpha += 0.05
	draw_line(top_left + Vector2(draw_size.x * 0.20, draw_size.y * 0.12), top_left + Vector2(draw_size.x * 0.78, draw_size.y * 0.70), Color(1.0, 0.92, 0.62, rim_alpha), 1.8)

func _draw_actor_afterimage(texture: Texture2D, foot: Vector2, target_height: float, tint: Color, alpha: float) -> void:
	if texture == null or alpha <= 0.01:
		return
	var texture_size := texture.get_size()
	if texture_size.x <= 0.0 or texture_size.y <= 0.0:
		return
	var factor := target_height / texture_size.y
	var draw_size := texture_size * factor
	var top_left := foot - Vector2(draw_size.x * 0.5, draw_size.y)
	draw_texture_rect(texture, Rect2(top_left, draw_size), false, Color(tint.r, tint.g, tint.b, ACTOR_AFTERIMAGE_ALPHA * alpha))

func _scaled_stage_actor_height(base_height: float, rect: Rect2) -> float:
	var scale := clampf(rect.size.y / COMBAT_STAGE_REFERENCE_HEIGHT, 1.0, COMBAT_STAGE_ACTOR_MAX_SCALE)
	return base_height * scale

func _stage_motion_scale() -> float:
	return clampf(size.y / COMBAT_STAGE_REFERENCE_HEIGHT, 1.0, COMBAT_STAGE_MOTION_MAX_SCALE)

func _draw_combat_footwork_trails(rect: Rect2, player_foot: Vector2, enemy_foot: Vector2, player_pose: Dictionary, enemy_pose: Dictionary) -> void:
	var player_intensity := clampf(float(player_pose.get("action", 0.0)) + float(player_pose.get("hurt", 0.0)) * 0.48 + float(player_pose.get("low_hp", 0.0)) * 0.24, 0.16, 1.0)
	var enemy_intensity := clampf(float(enemy_pose.get("action", 0.0)) + float(enemy_pose.get("hurt", 0.0)) * 0.48 + float(enemy_pose.get("low_hp", 0.0)) * 0.24, 0.16, 1.0)
	_draw_actor_footwork_trail(player_foot, 1.0, accent_color.lightened(0.12), player_intensity)
	_draw_actor_footwork_trail(enemy_foot, -1.0, Color(0.95, 0.28, 0.18), enemy_intensity)
	if event_timer > 0.0 and (event_kind == "damage" or event_kind == "phase" or event_kind == "stun"):
		var color := _event_color(event_kind, event_target)
		var alpha := sin(_event_life_ratio() * PI) * 0.26
		var y := _ground_y(rect) + 75.0
		draw_line(Vector2(player_foot.x, y), Vector2(enemy_foot.x, y - 7.0), Color(color.r, color.g, color.b, alpha), 5.0)
		draw_line(Vector2(player_foot.x, y + 3.0), Vector2(enemy_foot.x, y - 2.0), Color(1.0, 0.86, 0.44, alpha * 0.44), 1.4)

func _draw_actor_footwork_trail(foot: Vector2, direction: float, color: Color, intensity: float) -> void:
	for i in range(COMBAT_STAGE_FOOTWORK_TRAIL_COUNT):
		var t := float(i) / float(maxi(1, COMBAT_STAGE_FOOTWORK_TRAIL_COUNT - 1))
		var x := foot.x - direction * (18.0 + t * 34.0)
		var y := foot.y + 7.0 + t * 2.4
		var radius := Vector2(24.0 - t * 3.0, 4.5 - t * 0.35)
		var alpha := (0.11 - t * 0.012) * intensity
		_draw_ellipse(Vector2(x, y), radius, Color(color.r, color.g, color.b, alpha))
		draw_line(Vector2(x - direction * radius.x * 0.38, y - 1.0), Vector2(x + direction * radius.x * 0.42, y - 2.0), Color(1.0, 0.86, 0.45, alpha * 0.58), 1.0)

func _draw_actor_fallback(foot: Vector2, color: Color, label: String) -> void:
	_draw_ellipse(foot - Vector2(0, 31), Vector2(22, 34), color.darkened(0.18))
	draw_circle(foot - Vector2(0, 83), 17.0, color.lightened(0.28))
	draw_line(foot - Vector2(21, 52), foot - Vector2(47, 28), color.darkened(0.22), 5.0)
	draw_line(foot + Vector2(21, -52), foot + Vector2(47, -28), color.darkened(0.22), 5.0)
	draw_string(ThemeDB.fallback_font, foot - Vector2(22, 116), label.left(2), HORIZONTAL_ALIGNMENT_CENTER, 44, 15, Color(0.95, 0.88, 0.70, 0.9))

func _draw_actor_shadow(foot: Vector2, scale: float) -> void:
	# 夕阳在山后逆光：影子朝镜头方向（画面下方）拖长，
	# 三层由虚到实。原来只有两个小椭圆，人被"贴"在地面上而不是站在上面。
	_draw_ellipse(foot + Vector2(10.0, 15.0), Vector2(72.0 * scale, 20.0 * scale), Color(0.0, 0.0, 0.0, 0.16))
	_draw_ellipse(foot + Vector2(6.0, 8.0), Vector2(56.0 * scale, 14.0 * scale), Color(0.0, 0.0, 0.0, 0.24))
	_draw_ellipse(foot + Vector2(1.5, 2.0), Vector2(34.0 * scale, 8.0 * scale), Color(0.0, 0.0, 0.0, 0.30))

func _draw_actor_contact_light(foot: Vector2, color: Color, intensity: float, scale: float) -> void:
	_draw_ellipse(foot + Vector2(0.0, 1.0), Vector2(56.0 * scale, 13.0 * scale), Color(color.r, color.g, color.b, CONTACT_GLOW_ALPHA * intensity))
	_draw_ellipse(foot + Vector2(0.0, 2.0), Vector2(30.0 * scale, 5.8 * scale), Color(1.0, 0.84, 0.46, CONTACT_GLOW_ALPHA * intensity * 0.40))

func _draw_actor_combat_pose_lines(foot: Vector2, side: String, pose: Dictionary, color: Color) -> void:
	if bool(pose.get("collapsed", false)):
		return
	var direction := 1.0 if side == "player" else -1.0
	var action := float(pose.get("action", 0.0))
	var hurt := float(pose.get("hurt", 0.0))
	var low_hp := float(pose.get("low_hp", 0.0))
	var pulse_alpha := 0.56 + sin(pulse * 2.0 + (0.0 if side == "player" else 0.8)) * 0.12
	var stance_alpha := COMBAT_POSE_LINE_ALPHA * clampf(0.55 + action * 0.62 + hurt * 0.34 + low_hp * 0.22, 0.0, 1.18) * pulse_alpha
	var shoulder := foot + Vector2(direction * 16.0, -108.0)
	var hand := foot + Vector2(direction * (35.0 + action * 24.0 - hurt * 7.0), -69.0 + action * 5.0)
	var tip := hand + Vector2(direction * (36.0 + action * 32.0), -20.0 + action * 4.0)
	var hip := foot + Vector2(direction * 10.0, -54.0)
	draw_line(shoulder, hand, Color(color.r, color.g, color.b, stance_alpha), 2.0 + action * 1.3)
	draw_line(shoulder, hip, Color(1.0, 0.90, 0.62, stance_alpha * 0.54), 1.3)
	draw_line(hand, tip, Color(1.0, 0.92, 0.64, COMBAT_WEAPON_GLOW_ALPHA * clampf(0.42 + action * 0.70, 0.0, 1.0)), 1.6 + action * 1.1)
	if action > 0.05:
		var normal := Vector2(-direction * 0.16, -0.98)
		draw_line(hand - normal * 7.0, tip + normal * 8.0, Color(color.r, color.g, color.b, COMBAT_WEAPON_GLOW_ALPHA * action * 0.42), 4.0)

func _draw_status_bars(player_foot: Vector2, enemy_foot: Vector2) -> void:
	_draw_bar(player_foot + Vector2(-54.0, -150.0), 108.0, int(GameState.player.get("hp", 0)), int(GameState.player.get("max_hp", 1)), Color(0.72, 0.18, 0.12), "你")
	var current_enemy: Dictionary = snapshot.get("enemy", enemy)
	_draw_bar(enemy_foot + Vector2(-56.0, -158.0), 112.0, int(current_enemy.get("hp", enemy.get("hp", 0))), int(current_enemy.get("max_hp", enemy.get("max_hp", 1))), Color(0.75, 0.22, 0.16), str(enemy.get("name", "敌人")))

func _draw_bar(pos: Vector2, width: float, value: int, max_value: int, color: Color, label: String) -> void:
	var safe_max := maxi(1, max_value)
	var ratio := clampf(float(maxi(0, value)) / float(safe_max), 0.0, 1.0)
	draw_rect(Rect2(pos, Vector2(width, 8.0)), Color(0.04, 0.025, 0.02, 0.72), true)
	draw_rect(Rect2(pos + Vector2(1.0, 1.0), Vector2((width - 2.0) * ratio, 6.0)), color, true)
	draw_rect(Rect2(pos, Vector2(width, 8.0)), Color(0.92, 0.72, 0.38, 0.42), false, 1.0)
	draw_string(ThemeDB.fallback_font, pos + Vector2(0, -5), label.left(6), HORIZONTAL_ALIGNMENT_CENTER, width, 13, Color(0.93, 0.86, 0.72, 0.92))

func _draw_combo_counter() -> void:
	# 连击链：仅在 2 段以上显示，靠近敌方头顶，超时淡出
	if _combo_count < 2:
		return
	var anchor := _event_anchor("enemy") + Vector2(0.0, -128.0)
	var alpha := clampf(_combo_timer / 0.7, 0.0, 1.0)
	if alpha <= 0.02:
		return
	var pop := 1.0 + 0.12 * sin(pulse * 9.0)
	var text := "%d 连击" % _combo_count
	var font_size := int(23.0 * pop) if _combo_count < 5 else int(28.0 * pop)
	# 旋转斜置，像刀风刻在空中的战意
	var width := 180.0
	var draw_pos := anchor + Vector2(-width * 0.5, 0.0)
	draw_string(ThemeDB.fallback_font, draw_pos + Vector2(1.5, 1.5), text,
		HORIZONTAL_ALIGNMENT_CENTER, width, font_size, Color(0.02, 0.012, 0.006, 0.72 * alpha))
	draw_string(ThemeDB.fallback_font, draw_pos, text,
		HORIZONTAL_ALIGNMENT_CENTER, width, font_size, Color(1.0, 0.66, 0.28, 0.92 * alpha))
	draw_string(ThemeDB.fallback_font, draw_pos + Vector2(0.0, -1.0), text,
		HORIZONTAL_ALIGNMENT_CENTER, width, font_size, Color(1.0, 0.94, 0.72, 0.45 * alpha))

func _draw_action_effects(rect: Rect2, player_foot: Vector2, enemy_foot: Vector2) -> void:
	if event_timer <= 0.0:
		return
	var impact := _event_life_ratio()
	var alpha := sin(impact * PI)
	var start := player_foot - Vector2(-26.0, 82.0)
	var finish := enemy_foot - Vector2(35.0, 82.0)
	if event_target == "player":
		start = enemy_foot - Vector2(28.0, 86.0)
		finish = player_foot - Vector2(-32.0, 84.0)
	var color := _event_color(event_kind, event_target)
	if event_kind == "miss":
		_draw_miss_wisp(finish, alpha)
		return
	if event_kind == "heal" or event_kind == "mp" or event_kind == "guard":
		_draw_focus_ring(start, color, alpha, effect_style)
		return
	_draw_attack_ground_streak(start, finish, color, alpha)
	# 出招前摇：先透出一道蓄势残影，再落下实体招式，攻击更有预告感
	_draw_attack_telegraph(start, finish, color, alpha)
	match effect_style:
		"blade":
			_draw_blade_slash(start, finish, color, alpha)
		"sword":
			_draw_sword_qi(start, finish, color, alpha)
		"palm":
			_draw_palm_wave(start, finish, color, alpha)
		"fire":
			_draw_fire_burst(start, finish, alpha)
		"poison":
			_draw_poison_mist(start, finish, alpha)
		"ice":
			_draw_ice_shards(start, finish, alpha)
		"shadow":
			_draw_shadow_strike(start, finish, alpha)
		_:
			_draw_impact_arc(start, finish, color, alpha)
	if _is_heavy_hit():
		_draw_combo_burst(finish, color, alpha)
	_draw_hit_sparks(finish, color, alpha)
	_draw_ground_cracks(finish + Vector2(0.0, 86.0), color, alpha)
	if event_kind == "phase" or event_kind == "stun":
		_draw_focus_ring(finish, color, alpha, effect_style)
	var fog_rect := Rect2(rect.position + Vector2(rect.size.x * 0.18, rect.size.y * 0.72), Vector2(rect.size.x * 0.64, 22.0))
	_draw_soft_band(fog_rect, Color(color.r, color.g, color.b, 0.10 * alpha))

func _draw_attack_ground_streak(start: Vector2, finish: Vector2, color: Color, alpha: float) -> void:
	var ground_start := start + Vector2(0.0, 88.0)
	var ground_finish := finish + Vector2(0.0, 90.0)
	var mid := ground_start.lerp(ground_finish, 0.55)
	_draw_ellipse(mid, Vector2(86.0, 13.0), Color(color.r, color.g, color.b, 0.08 * alpha))
	draw_line(ground_start, ground_finish, Color(1.0, 0.86, 0.45, 0.18 * alpha), 4.0)

func _draw_attack_telegraph(start: Vector2, finish: Vector2, color: Color, alpha: float) -> void:
	var elapsed := 1.0 - _event_life_ratio()
	var windup := _pose_window(elapsed, 0.18, 0.22)
	var hit_hold := _hit_freeze_alpha()
	var trail_alpha := clampf(alpha * 0.38 + windup * 0.54 + hit_hold * 0.18, 0.0, 1.0)
	if trail_alpha <= 0.02:
		return
	var dir := (finish - start).normalized()
	var normal := Vector2(-dir.y, dir.x)
	var intensity := _event_intensity()
	_draw_focus_ring(start, color, ATTACK_TELEGRAPH_ALPHA * trail_alpha * 0.72, effect_style)
	for i in range(ATTACK_TRAIL_LAYER_COUNT):
		var t := float(i) / float(maxi(1, ATTACK_TRAIL_LAYER_COUNT - 1))
		var from := start.lerp(finish, 0.08 + t * 0.22)
		var to := start.lerp(finish, 0.48 + t * 0.36)
		var offset := normal * sin(pulse * 1.8 + float(i) * 0.82) * (5.0 + t * 9.0)
		var line_alpha := ATTACK_TELEGRAPH_ALPHA * trail_alpha * (0.70 - t * 0.08) * intensity
		draw_line(from + offset, to - offset * 0.30, Color(color.r, color.g, color.b, line_alpha), 2.8 + t * 1.1)
		draw_line(from + offset * 0.45, to - offset * 0.15, Color(1.0, 0.92, 0.62, line_alpha * 0.42), 1.0)

func _draw_event_air_cuts(start: Vector2, finish: Vector2, color: Color, alpha: float) -> void:
	var delta := finish - start
	if delta.length_squared() <= 0.001:
		return
	var hit_hold := _hit_freeze_alpha()
	var elapsed := 1.0 - _event_life_ratio()
	var pressure := clampf(alpha * 0.46 + hit_hold * 0.46 + _pose_window(elapsed, 0.34, 0.28) * 0.22, 0.0, 1.0)
	if pressure <= 0.02:
		return
	var dir := delta.normalized()
	var normal := Vector2(-dir.y, dir.x)
	var intensity := _event_intensity()
	var heavy_bonus := 1.22 if _is_heavy_hit() else 1.0
	for i in range(COMBAT_EVENT_AIR_CUT_COUNT):
		var t := float(i) / float(maxi(1, COMBAT_EVENT_AIR_CUT_COUNT - 1))
		var cut_center := start.lerp(finish, 0.18 + t * 0.68)
		var stagger := normal * (float(i) - float(COMBAT_EVENT_AIR_CUT_COUNT - 1) * 0.5) * (6.2 + intensity * 1.8)
		var lift := Vector2(0.0, -18.0 - sin(pulse * 2.0 + float(i) * 0.7) * 6.0 - t * 5.0)
		var length := (26.0 + float((i * 13) % 21) + intensity * 12.0) * heavy_bonus
		var sweep := dir * length
		var skew := normal * sin(pulse * 1.3 + float(i)) * 5.0
		var p0 := cut_center - sweep * 0.5 + stagger + lift + skew
		var p1 := cut_center + sweep * 0.5 + stagger + lift - skew * 0.4
		var line_alpha := COMBAT_EVENT_AIR_CUT_ALPHA * pressure * (0.92 - t * 0.10) * heavy_bonus
		draw_line(p0, p1, Color(color.r, color.g, color.b, line_alpha), 1.6 + intensity * 0.55 + float(i % 2) * 0.45)
		if i % 2 == 0:
			draw_line(p0 + normal * 3.0, p1 + normal * 1.0, Color(1.0, 0.95, 0.72, line_alpha * 0.38), 0.9)

func _draw_event_foreground_ripples(rect: Rect2, start: Vector2, finish: Vector2, color: Color, alpha: float) -> void:
	var hit_hold := _hit_freeze_alpha()
	var elapsed := 1.0 - _event_life_ratio()
	var ripple_alpha := clampf(alpha * 0.34 + hit_hold * 0.58 + _pose_window(elapsed, 0.50, 0.24) * 0.20, 0.0, 1.0)
	if ripple_alpha <= 0.02:
		return
	var direction := 1.0 if finish.x >= start.x else -1.0
	var intensity := _event_intensity()
	var life := 1.0 - _event_life_ratio()
	var y_base := rect.position.y + rect.size.y * 0.765
	var travel := direction * life * rect.size.x * 0.10
	for i in range(COMBAT_EVENT_FOREGROUND_RIPPLE_COUNT):
		var t := float(i) / float(maxi(1, COMBAT_EVENT_FOREGROUND_RIPPLE_COUNT - 1))
		var center_x := start.lerp(finish, 0.52 + (t - 0.5) * 0.18).x + travel + direction * (float(i) - 2.0) * 13.0
		center_x = clampf(center_x, rect.position.x + 52.0, rect.position.x + rect.size.x - 52.0)
		var band_y := y_base + t * 14.0 + sin(pulse * 1.4 + float(i)) * 2.0
		var width := rect.size.x * (0.20 + intensity * 0.035) + float(i) * 24.0
		var height := 5.0 + float(i % 3) * 2.0 + hit_hold * 2.0
		var shear := direction * (34.0 + intensity * 12.0 + float(i) * 4.0)
		var band_alpha := COMBAT_EVENT_FOREGROUND_RIPPLE_ALPHA * ripple_alpha * (0.95 - t * 0.10)
		var points := PackedVector2Array([
			Vector2(center_x - width * 0.5, band_y),
			Vector2(center_x + width * 0.5, band_y - 6.0),
			Vector2(center_x + width * 0.5 + shear, band_y + height),
			Vector2(center_x - width * 0.5 + shear * 0.35, band_y + height + 5.0)
		])
		draw_polygon(points, PackedColorArray([
			Color(color.r, color.g, color.b, band_alpha * 0.18),
			Color(1.0, 0.90, 0.58, band_alpha * 0.32),
			Color(color.r, color.g, color.b, band_alpha * 0.25),
			Color(0.08, 0.045, 0.025, band_alpha * 0.20)
		]))
		draw_line(points[0], points[1], Color(1.0, 0.86, 0.46, band_alpha * 0.46), 1.0 + t * 0.5)

func _draw_combo_burst(center: Vector2, color: Color, alpha: float) -> void:
	var hit_hold := _hit_freeze_alpha()
	var burst_alpha := clampf(maxf(alpha * 0.54, hit_hold), 0.0, 1.0)
	if burst_alpha <= 0.02:
		return
	var intensity := _event_intensity()
	for i in range(COMBO_BURST_RING_COUNT):
		var radius := 24.0 + float(i) * 15.0 + intensity * 6.0
		draw_arc(center, radius, -0.42 + float(i) * 0.12, TAU - 0.42, 56, Color(color.r, color.g, color.b, 0.24 * burst_alpha / float(i + 1)), 2.2)
	for i in range(COMBO_BURST_RING_COUNT + 2):
		var angle := float(i) * TAU / float(COMBO_BURST_RING_COUNT + 2) + pulse * 0.24
		var dir := Vector2(cos(angle), sin(angle) * 0.62)
		var inner := center + dir * (12.0 + intensity * 4.0)
		var outer := center + dir * (44.0 + float(i % 3) * 9.0 + intensity * 8.0)
		draw_line(inner, outer, Color(1.0, 0.90, 0.58, 0.34 * burst_alpha), 1.8)

func _draw_damage_number(center: Vector2, amount: int, kind: String, color: Color, alpha: float) -> void:
	if alpha <= 0.01:
		return
	var text := "-%d" % maxi(0, amount)
	if kind == "heal" or kind == "mp":
		text = "+%d" % maxi(0, amount)
	elif kind == "guard":
		text = "GUARD"
	elif kind == "stun":
		text = "STUN"
	var life := 1.0 - _event_life_ratio()
	var rise := life * DAMAGE_NUMBER_RISE
	var width := maxf(52.0, float(text.length()) * 12.0)
	var pos := center + Vector2(-width * 0.5, -46.0 - rise)
	draw_string(ThemeDB.fallback_font, pos + Vector2(1.5, 1.5), text, HORIZONTAL_ALIGNMENT_CENTER, width, 22, Color(0.02, 0.015, 0.01, 0.74 * alpha))
	draw_string(ThemeDB.fallback_font, pos, text, HORIZONTAL_ALIGNMENT_CENTER, width, 22, Color(color.r, color.g, color.b, 0.95 * alpha))

func _draw_miss_wisp(center: Vector2, alpha: float) -> void:
	for i in range(4):
		var offset := Vector2(cos(float(i) * 1.5 + pulse) * 18.0, sin(float(i) * 1.8 + pulse) * 8.0)
		draw_arc(center + offset, 13.0 + i * 3.0, 0.2, PI * 1.4, 18, Color(0.82, 0.84, 0.86, 0.42 * alpha), 1.6)

func _draw_focus_ring(center: Vector2, color: Color, alpha: float, style: String = "focus") -> void:
	for i in range(3):
		draw_arc(center, 24.0 + i * 10.0, 0.0, TAU, 48, Color(color.r, color.g, color.b, 0.30 * alpha / float(i + 1)), 2.2)
	if style == "guard":
		for i in range(4):
			var angle := float(i) * PI * 0.5 + pulse * 0.6
			var a := center + Vector2(cos(angle), sin(angle)) * 25.0
			var b := center + Vector2(cos(angle + 0.56), sin(angle + 0.56)) * 34.0
			draw_line(a, b, Color(0.96, 0.82, 0.42, 0.38 * alpha), 2.0)

func _draw_impact_arc(start: Vector2, finish: Vector2, color: Color, alpha: float) -> void:
	# 普攻：一刀月牙 + 命中爆点（去掉细碎折线，读起来更干净）
	_draw_blade_slash(start, finish, color, alpha * 0.9)
	var pulse_scale := 1.0 + 0.18 * sin(pulse * 18.0)
	_draw_ellipse(finish, Vector2(30.0, 26.0) * pulse_scale, Color(1.0, 0.94, 0.74, 0.20 * alpha))
	_draw_ellipse_ring(finish, Vector2(26.0, 22.0) * pulse_scale, Color(1.0, 0.96, 0.82, 0.50 * alpha), 2.4)
	for i in range(6):
		var ang := TAU * float(i) / 6.0 + pulse * 0.6
		var inner := 12.0
		var outer := 30.0 + float(i % 3) * 8.0
		draw_line(finish + Vector2(cos(ang), sin(ang)) * inner,
			finish + Vector2(cos(ang), sin(ang)) * outer,
			Color(1.0, 0.95, 0.78, 0.44 * alpha), 2.0)

func _draw_blade_slash(start: Vector2, finish: Vector2, color: Color, alpha: float) -> void:
	# 一刀：贴着命中点掠过的一道弧形墨刃（用逐段折线绘制，避免凹多边形三角化出错）
	var dir := (finish - start).normalized()
	var normal := Vector2(-dir.y, dir.x)
	var intensity := _event_intensity()
	var reach := 148.0 + intensity * 42.0
	var trail := 68.0
	var a := finish - dir * trail + normal * (34.0 + intensity * 10.0)
	var b := finish + dir * reach - normal * (28.0 + intensity * 8.0)
	var control := finish + normal * 30.0 - Vector2(0.0, 14.0)
	var steps := 20
	var prev := a
	var prev_tangent := (b - a).normalized()
	for i in range(1, steps + 1):
		var t := float(i) / float(steps)
		var p := a.lerp(b, t).lerp(control, sin(t * PI) * 0.34)
		var tangent := (p - prev).normalized() if p.distance_to(prev) > 0.01 else prev_tangent
		var taper := sin(pow(t - 0.5 / float(steps), 0.62) * PI)
		var thick := 1.8 + taper * (13.0 + intensity * 6.0)
		# 外晕：金
		draw_line(prev, p, Color(1.0, 0.72, 0.30, 0.34 * alpha * taper), thick * 1.7, true)
		# 刃身：白
		draw_line(prev, p, Color(1.0, 0.99, 0.94, 0.96 * alpha * taper), thick, true)
		# 墨压边：贴着刃的下侧压一条深墨
		var side := Vector2(-tangent.y, tangent.x)
		draw_line(prev - side * thick * 0.62, p - side * thick * 0.62, Color(0.05, 0.03, 0.015, 0.46 * alpha * taper), maxf(1.0, thick * 0.34), true)
		prev = p
		prev_tangent = tangent
	# 第二道余刃：更短更淡，错开一点，让刀势有「拖尾」
	var echo_a := a + normal * 14.0 - dir * 10.0
	var echo_b := finish + dir * reach * 0.34 - normal * 4.0
	for i in range(2):
		var offset := normal * float(i + 1) * 8.0
		draw_line(echo_a + offset, echo_b + offset, Color(1.0, 0.90, 0.66, (0.28 - float(i) * 0.09) * alpha), 2.2 - float(i) * 0.7, true)
	# 命中爆点：三层暖白光斑，让「穿身」的一瞬有实感
	var bloom := 0.55 + 0.45 * (1.0 - _event_life_ratio())
	draw_circle(finish, 30.0 + intensity * 10.0, Color(1.0, 0.86, 0.52, 0.10 * alpha * bloom))
	draw_circle(finish, 18.0 + intensity * 6.0, Color(1.0, 0.93, 0.74, 0.16 * alpha * bloom))
	draw_circle(finish, 8.0 + intensity * 3.0, Color(1.0, 0.99, 0.95, 0.34 * alpha * bloom))
	# 命中处：碎金与墨点飞溅
	for i in range(9):
		var ang := -0.9 + float(i) * 0.24 + pulse * 0.5
		var dist := 16.0 + float((i * 7) % 17) + intensity * 6.0
		var p := finish + Vector2(cos(ang), sin(ang)) * dist
		draw_circle(p, 2.4 - float(i % 2) * 0.9, Color(0.06, 0.04, 0.02, 0.40 * alpha))
		draw_circle(p + Vector2(0.0, -0.6), 1.2, Color(1.0, 0.93, 0.72, 0.58 * alpha))

func _draw_sword_qi(start: Vector2, finish: Vector2, color: Color, alpha: float) -> void:
	var dir := (finish - start).normalized()
	var normal := Vector2(-dir.y, dir.x)
	var beam_start := start.lerp(finish, 0.18)
	var beam_end := finish + dir * 22.0
	for i in range(3):
		var offset := normal * float(i - 1) * 6.0
		draw_line(beam_start + offset, beam_end + offset * 0.35, Color(0.72, 0.88, 1.0, 0.22 * alpha), 8.0 - i * 1.8)
	draw_line(beam_start, beam_end, Color(0.98, 0.98, 0.86, 0.78 * alpha), 2.0)
	for i in range(5):
		var t := float(i) / 4.0
		var p := beam_start.lerp(beam_end, t)
		draw_line(p - normal * (10.0 + t * 7.0), p + normal * (8.0 + t * 6.0), Color(color.r, color.g, color.b, 0.26 * alpha), 1.3)

func _draw_palm_wave(start: Vector2, finish: Vector2, color: Color, alpha: float) -> void:
	var dir := (finish - start).normalized()
	var normal := Vector2(-dir.y, dir.x)
	for i in range(4):
		var center := start.lerp(finish, 0.30 + float(i) * 0.17)
		var radius := 18.0 + float(i) * 8.0
		draw_arc(center, radius, -0.7, 0.7, 28, Color(color.r, color.g, color.b, 0.30 * alpha), 2.1)
		draw_line(center - normal * radius * 0.52, center + normal * radius * 0.52, Color(0.96, 0.92, 0.72, 0.13 * alpha), 1.2)
	draw_circle(finish, 22.0, Color(color.r, color.g, color.b, 0.11 * alpha))
	draw_line(start + dir * 24.0, finish - dir * 18.0, Color(0.95, 0.90, 0.62, 0.28 * alpha), 3.0)

func _draw_fire_burst(start: Vector2, finish: Vector2, alpha: float) -> void:
	var fire := Color(1.0, 0.33, 0.10, 1.0)
	var gold := Color(1.0, 0.76, 0.22, 1.0)
	_draw_impact_arc(start, finish, fire, alpha)
	for i in range(9):
		var angle := float(i) * TAU / 9.0 + pulse * 0.45
		var length := 16.0 + float((i * 7) % 13)
		var origin := finish + Vector2(cos(angle), sin(angle) * 0.65) * 10.0
		draw_line(origin, origin + Vector2(cos(angle), sin(angle)) * length, Color(gold.r, gold.g, gold.b, 0.50 * alpha), 2.0)
		draw_circle(origin + Vector2(cos(angle), sin(angle)) * length, 2.0, Color(fire.r, fire.g, fire.b, 0.34 * alpha))

func _draw_poison_mist(start: Vector2, finish: Vector2, alpha: float) -> void:
	var poison := Color(0.42, 0.86, 0.26, 1.0)
	var dir := (finish - start).normalized()
	var normal := Vector2(-dir.y, dir.x)
	for i in range(8):
		var t := float(i) / 7.0
		var center := start.lerp(finish, t) + normal * sin(t * PI * 2.0 + pulse) * 16.0
		var radius := Vector2(15.0 + float(i % 3) * 5.0, 6.0 + float(i % 2) * 4.0)
		_draw_ellipse(center, radius, Color(poison.r, poison.g, poison.b, 0.13 * alpha))
	draw_line(start, finish, Color(0.76, 1.0, 0.52, 0.24 * alpha), 2.0)

func _draw_ice_shards(start: Vector2, finish: Vector2, alpha: float) -> void:
	var ice := Color(0.62, 0.88, 1.0, 1.0)
	var dir := (finish - start).normalized()
	var normal := Vector2(-dir.y, dir.x)
	draw_line(start, finish, Color(0.90, 0.97, 1.0, 0.62 * alpha), 2.4)
	for i in range(7):
		var t := 0.20 + float(i) * 0.10
		var center := start.lerp(finish, t) + normal * float((i % 3) - 1) * 10.0
		var tip := center + dir * (18.0 + float(i % 2) * 7.0)
		var shard := PackedVector2Array([center - normal * 4.0, tip, center + normal * 5.0, center - dir * 8.0])
		draw_polygon(shard, PackedColorArray([
			Color(ice.r, ice.g, ice.b, 0.10 * alpha),
			Color(0.96, 1.0, 1.0, 0.54 * alpha),
			Color(ice.r, ice.g, ice.b, 0.18 * alpha),
			Color(0.35, 0.62, 0.78, 0.08 * alpha)
		]))
	draw_arc(finish, 25.0, 0.0, TAU, 36, Color(0.74, 0.92, 1.0, 0.26 * alpha), 1.8)

func _draw_shadow_strike(start: Vector2, finish: Vector2, alpha: float) -> void:
	var shadow := Color(0.18, 0.08, 0.26, 1.0)
	var dir := (finish - start).normalized()
	var normal := Vector2(-dir.y, dir.x)
	for i in range(4):
		var offset := normal * float(i - 1) * 8.0 + Vector2(0.0, float(i) * 3.0)
		draw_line(start + offset, finish + offset - dir * float(i) * 6.0, Color(shadow.r, shadow.g, shadow.b, 0.46 * alpha), 5.2 - i * 0.7)
	draw_line(start, finish, Color(0.86, 0.70, 1.0, 0.30 * alpha), 1.6)

func _draw_hit_sparks(finish: Vector2, color: Color, alpha: float) -> void:
	var spark_count := 7 if event_amount >= 30 else 5
	for i in range(spark_count):
		var spark_origin := finish + Vector2(cos(float(i) * 1.2) * 12.0, sin(float(i) * 1.2) * 10.0)
		var length := 16.0 + float((i * 5) % 9)
		draw_line(spark_origin, spark_origin + Vector2(length - i * 3.0, -10.0 + i * 4.0), Color(color.r, color.g, color.b, 0.56 * alpha), 1.7)

func _draw_impact_speed_lines(rect: Rect2, start: Vector2, finish: Vector2, color: Color, alpha: float) -> void:
	var hit_hold := _hit_freeze_alpha()
	if alpha <= 0.02 or hit_hold <= 0.01:
		return
	var dir := (finish - start).normalized()
	var normal := Vector2(-dir.y, dir.x)
	var center := start.lerp(finish, 0.58)
	for i in range(IMPACT_SPEED_LINE_COUNT):
		var spread := (float(i) - float(IMPACT_SPEED_LINE_COUNT - 1) * 0.5) * 13.5
		var length := 42.0 + float((i * 11) % 28)
		var origin := center - dir * (38.0 + float(i % 3) * 11.0) + normal * spread
		var end := origin + dir * length + normal * sin(pulse + float(i)) * 3.0
		var line_alpha := (0.10 + float(i % 3) * 0.035) * alpha * hit_hold
		draw_line(origin, end, Color(1.0, 0.94, 0.70, line_alpha), 1.4 + float(i % 2) * 0.7)
		if rect.has_point(end):
			draw_circle(end, 1.2, Color(color.r, color.g, color.b, line_alpha * 1.3))

func _draw_ground_cracks(center: Vector2, color: Color, alpha: float) -> void:
	var hit_hold := _hit_freeze_alpha()
	if alpha <= 0.02 or hit_hold <= 0.01:
		return
	for i in range(GROUND_CRACK_COUNT):
		var angle := -0.78 + float(i) * 0.39 + sin(pulse * 0.8 + float(i)) * 0.04
		var length := 18.0 + float((i * 9) % 17) + event_shake_strength * 1.6
		var start := center + Vector2(cos(angle), sin(angle) * 0.38) * 7.0
		var end := start + Vector2(cos(angle), sin(angle) * 0.46) * length
		draw_line(start + Vector2(1.0, 1.5), end + Vector2(1.0, 1.5), Color(0.0, 0.0, 0.0, 0.24 * alpha * hit_hold), 2.4)
		draw_line(start, end, Color(color.r, color.g, color.b, 0.20 * alpha * hit_hold), 1.5)

func _draw_impact_overlay(rect: Rect2) -> void:
	if event_timer <= 0.0 or event_shake_strength <= 0.0:
		return
	var hit_hold := _hit_freeze_alpha()
	if hit_hold <= 0.01:
		return
	var color := _event_color(event_kind, event_target)
	draw_rect(rect, Color(1.0, 0.92, 0.68, 0.055 * hit_hold), true)
	var center_x := rect.position.x + rect.size.x * (0.72 if event_target == "enemy" else 0.28)
	var center := Vector2(center_x, rect.position.y + rect.size.y * 0.50)
	for i in range(4):
		var radius := 44.0 + float(i) * 28.0
		draw_arc(center, radius, -0.35, TAU - 0.35, 64, Color(color.r, color.g, color.b, 0.16 * hit_hold / float(i + 1)), 2.0)

func _draw_skill_auras(rect: Rect2) -> void:
	# 技能释放时角色脚下出现光环/法阵
	if event_timer <= 0.0:
		return
	var elapsed := 1.0 - _event_life_ratio()
	var windup := _pose_window(elapsed, 0.18, 0.22)
	var hit_hold := _hit_freeze_alpha()
	if windup <= 0.01 and hit_hold <= 0.01:
		return
	
	var ground_y := _ground_y(rect)
	var color := _event_color(event_kind, event_target)
	# 攻击者在光环位置
	var attacker_foot := Vector2(rect.position.x + rect.size.x * 0.28, ground_y + 40.0)
	if event_target == "player":
		attacker_foot = Vector2(rect.position.x + rect.size.x * 0.72, ground_y + 35.0)
	var aura_alpha := clampf(windup * 0.8 + hit_hold * 0.5, 0.0, 1.0)
	var aura_radius := Vector2(28.0 + windup * 16.0 + hit_hold * 12.0, 8.0 + windup * 4.0)
	
	# 法阵光环
	var ring_color := Color(color.r, color.g, color.b, 0.30 * aura_alpha)
	draw_arc(attacker_foot + Vector2(0.0, 12.0), aura_radius.x * 1.2, 0.0, TAU, 32, ring_color, 2.0)
	draw_arc(attacker_foot + Vector2(0.0, 12.0), aura_radius.x * 1.6, 0.1, TAU * 0.8, 24, Color(color.r, color.g, color.b, 0.15 * aura_alpha), 1.5)
	# 底部光晕
	var glow_color := Color(color.r, color.g, color.b, 0.08 * aura_alpha)
	_draw_ellipse(attacker_foot + Vector2(0.0, 14.0), aura_radius * Vector2(0.5, 0.5), glow_color)
	
	# 回复/增益特效：绿色光环
	if event_kind == "heal" or event_kind == "mp":
		var heal_radius := Vector2(22.0 + sin(pulse * 2.0) * 4.0, 7.0 + sin(pulse * 2.0) * 1.5)
		_draw_ellipse(attacker_foot + Vector2(0.0, 12.0), heal_radius, Color(0.42, 0.95, 0.56, 0.12 * aura_alpha))
		draw_arc(attacker_foot + Vector2(0.0, 12.0), 26.0, 0.0, TAU, 24, Color(0.42, 0.95, 0.56, 0.20 * aura_alpha), 1.5)

func _draw_status_icons(rect: Rect2) -> void:
	# 在角色旁边显示状态图标（中毒/流血/燃烧等）
	var ground_y := _ground_y(rect)
	var player_foot := Vector2(rect.position.x + rect.size.x * 0.28, ground_y + 40.0)
	var enemy_foot := Vector2(rect.position.x + rect.size.x * 0.72, ground_y + 35.0)
	
	var player_statuses: Dictionary = snapshot.get("player_statuses", {})
	var enemy_statuses: Dictionary = snapshot.get("enemy_statuses", {})
	
	# 状态图标颜色映射
	var status_colors := {
		"bleed": Color(0.92, 0.18, 0.20),
		"poison": Color(0.40, 0.78, 0.26),
		"burn": Color(1.00, 0.43, 0.18),
		"stun": Color(0.56, 0.72, 1.00),
		"slow": Color(0.35, 0.80, 0.88),
		"weaken": Color(0.73, 0.48, 0.88),
		"vulnerable": Color(1.00, 0.76, 0.30),
		"guard": Color(0.92, 0.78, 0.42),
	}
	
	var idx := 0
	for status_id in player_statuses.keys():
		if idx >= 3:
			break
		var color: Color = status_colors.get(status_id, Color(0.78, 0.76, 0.68))
		var px := player_foot.x - 36.0 - float(idx) * 24.0
		var py := player_foot.y - 80.0 + sin(pulse * 0.8 + float(idx)) * 2.0
		var icon_rect := Rect2(Vector2(px, py), Vector2(18.0, 18.0))
		# 状态矩形背景
		draw_rect(icon_rect, Color(color.r * 0.2, color.g * 0.2, color.b * 0.2, 0.60), true)
		draw_rect(icon_rect, Color(color.r, color.g, color.b, 0.80), false, 1.5)
		# 状态缩写
		var short_label := _status_short_label(status_id)
		draw_string(ThemeDB.fallback_font, icon_rect.position + Vector2(2.0, 14.0), short_label.left(2),
			HORIZONTAL_ALIGNMENT_CENTER, 14, 11, Color(0.98, 0.92, 0.78, 0.95))
		idx += 1
	
	idx = 0
	for status_id in enemy_statuses.keys():
		if idx >= 3:
			break
		var color: Color = status_colors.get(status_id, Color(0.78, 0.76, 0.68))
		var px := enemy_foot.x + 16.0 + float(idx) * 24.0
		var py := enemy_foot.y - 90.0 + sin(pulse * 0.8 + float(idx) * 0.5) * 2.0
		var icon_rect := Rect2(Vector2(px, py), Vector2(18.0, 18.0))
		draw_rect(icon_rect, Color(color.r * 0.2, color.g * 0.2, color.b * 0.2, 0.60), true)
		draw_rect(icon_rect, Color(color.r, color.g, color.b, 0.80), false, 1.5)
		var short_label := _status_short_label(status_id)
		draw_string(ThemeDB.fallback_font, icon_rect.position + Vector2(2.0, 14.0), short_label.left(2),
			HORIZONTAL_ALIGNMENT_CENTER, 14, 11, Color(0.98, 0.92, 0.78, 0.95))
		idx += 1

func _status_short_label(status_id: String) -> String:
	match status_id:
		"bleed": return "血"
		"poison": return "毒"
		"burn": return "炎"
		"stun": return "晕"
		"slow": return "缓"
		"weaken": return "弱"
		"vulnerable": return "破"
		"guard": return "守"
		_: return status_id.left(1)

func _draw_foreground(rect: Rect2) -> void:
	# 顶部：与 HUD 之间做暖褐渐隐，去掉那条硬边
	_draw_vertical_gradient(Rect2(rect.position, Vector2(rect.size.x, rect.size.y * 0.22)),
		Color(0.078, 0.058, 0.042, 0.42), Color(0.078, 0.058, 0.042, 0.0))
	# 底部：向战况栏过渡的暖墨
	_draw_vertical_gradient(Rect2(rect.position + Vector2(0.0, rect.size.y * 0.70), Vector2(rect.size.x, rect.size.y * 0.30)),
		Color(0.055, 0.042, 0.030, 0.0), Color(0.030, 0.022, 0.016, 0.60))
	# 左右侧墨气：把视线收回中间，同时压住画面边缘
	_draw_horizontal_gradient(Rect2(rect.position, Vector2(rect.size.x * 0.060, rect.size.y)),
		Color(0.035, 0.026, 0.019, 0.32), Color(0.035, 0.026, 0.019, 0.0))
	_draw_horizontal_gradient(Rect2(rect.position + Vector2(rect.size.x * 0.940, 0.0), Vector2(rect.size.x * 0.060, rect.size.y)),
		Color(0.035, 0.026, 0.019, 0.0), Color(0.035, 0.026, 0.019, 0.32))
	# 前景芦苇：给舞台加上一层「镜头前」的遮挡
	_draw_foreground_reeds(rect)
	# 近景墨石：真正贴着"镜头"的一层，比人物更暗更虚，把表演区推远一档
	_draw_foreground_depth(rect)
	if panel_backdrop:
		return
	var bottom_fog := Color(0.90, 0.84, 0.70, 0.13 + sin(pulse * 0.7) * 0.025)
	_draw_soft_band(Rect2(rect.position + Vector2(0.0, rect.size.y * 0.78), Vector2(rect.size.x, 40.0)), bottom_fog)
	_draw_stage_foreground_pressure(rect)
	if _is_city_terrain():
		draw_rect(Rect2(rect.position, Vector2(rect.size.x, 16.0)), Color(0.05, 0.035, 0.025, 0.52), true)
		for i in range(7):
			var x := rect.position.x + float(i) * rect.size.x / 6.0 - 20.0
			draw_line(Vector2(x, rect.position.y + 3.0), Vector2(x + 42.0, rect.position.y + 26.0), Color(0.02, 0.016, 0.012, 0.45), 3.0)
	elif _is_snow_terrain():
		for i in range(20):
			var x := rect.position.x + fmod(float(i) * 47.0 + pulse * (9.0 + i % 4), rect.size.x)
			var y := rect.position.y + 18.0 + fmod(float(i * 31) + pulse * 13.0, rect.size.y * 0.74)
			draw_circle(Vector2(x, y), 1.2 + float(i % 3) * 0.5, Color(0.92, 0.96, 1.0, 0.30))
	elif terrain_key.contains("desert"):
		_draw_soft_band(Rect2(rect.position + Vector2(0, rect.size.y * 0.18), Vector2(rect.size.x, 28.0)), Color(0.92, 0.74, 0.45, 0.14))
	elif _is_forest_terrain():
		_draw_bamboo_cluster(rect, rect.position.y + rect.size.y * 0.40, rect.position.x + 28.0, Color(0.02, 0.09, 0.05, 0.46))
		_draw_bamboo_cluster(rect, rect.position.y + rect.size.y * 0.42, rect.position.x + rect.size.x - 34.0, Color(0.02, 0.09, 0.05, 0.42))
	_draw_combat_stage_texture_layer(stage_foreground_texture, rect, COMBAT_STAGE_FOREGROUND_ALPHA)

func _draw_vertical_gradient(area: Rect2, top_color: Color, bottom_color: Color) -> void:
	draw_polygon(PackedVector2Array([
		area.position,
		area.position + Vector2(area.size.x, 0.0),
		area.position + area.size,
		area.position + Vector2(0.0, area.size.y)
	]), PackedColorArray([top_color, top_color, bottom_color, bottom_color]))

func _draw_horizontal_gradient(area: Rect2, left_color: Color, right_color: Color) -> void:
	draw_polygon(PackedVector2Array([
		area.position,
		area.position + Vector2(area.size.x, 0.0),
		area.position + area.size,
		area.position + Vector2(0.0, area.size.y)
	]), PackedColorArray([left_color, right_color, right_color, left_color]))

## 前景纵深：画面左右下角各压一块几乎纯墨的石头剪影，最近的边缘再压一圈
## 暗角。纵深不足的本质不是背景太平，而是"人手到画面之间什么都没有"，
## 加一层比人物更暗、更虚的近景，人物立刻退到中景里去。
func _draw_foreground_depth(rect: Rect2) -> void:
	var y := _ground_y(rect)
	var ink := Color(0.012, 0.010, 0.008)
	# 左下角岩块：两层叠出体积，顶上留一线暖光
	for i in range(3):
		var base := Vector2(rect.position.x + rect.size.x * (0.012 + float(i) * 0.056), y + 78.0 + float(i) * 6.0)
		var w := 74.0 - float(i) * 14.0
		var h := 46.0 - float(i) * 9.0
		draw_polygon(
			PackedVector2Array([
				base + Vector2(-w * 0.5, h * 0.25),
				base + Vector2(-w * 0.30, -h * 0.62),
				base + Vector2(w * 0.06, -h * 0.86),
				base + Vector2(w * 0.46, -h * 0.30),
				base + Vector2(w * 0.52, h * 0.30),
			]),
			PackedColorArray([
				Color(ink.r, ink.g, ink.b, 0.86),
				Color(ink.r + 0.020, ink.g + 0.016, ink.b + 0.012, 0.92),
				Color(accent_color.r * 0.24, accent_color.g * 0.22, accent_color.b * 0.18, 0.95),
				Color(ink.r, ink.g, ink.b, 0.94),
				Color(ink.r, ink.g, ink.b, 0.86),
			])
		)
	# 右下角岩块
	for i in range(3):
		var base := Vector2(rect.position.x + rect.size.x * (0.988 - float(i) * 0.056), y + 84.0 + float(i) * 5.0)
		var w := 68.0 - float(i) * 13.0
		var h := 42.0 - float(i) * 8.0
		draw_polygon(
			PackedVector2Array([
				base + Vector2(w * 0.5, h * 0.25),
				base + Vector2(w * 0.30, -h * 0.60),
				base + Vector2(-w * 0.06, -h * 0.84),
				base + Vector2(-w * 0.46, -h * 0.28),
				base + Vector2(-w * 0.52, h * 0.30),
			]),
			PackedColorArray([
				Color(ink.r, ink.g, ink.b, 0.86),
				Color(ink.r + 0.020, ink.g + 0.016, ink.b + 0.012, 0.92),
				Color(accent_color.r * 0.22, accent_color.g * 0.20, accent_color.b * 0.16, 0.95),
				Color(ink.r, ink.g, ink.b, 0.94),
				Color(ink.r, ink.g, ink.b, 0.86),
			])
		)
	# 近景草叶：比芦苇更近、更暗，压在石头前面
	for i in range(7):
		var side := -1.0 if i % 2 == 0 else 1.0
		var x := rect.position.x + (rect.size.x * (0.03 + float(i) * 0.014) if side < 0.0
			else rect.size.x * (0.97 - float(i) * 0.014))
		var base_y := y + 96.0 + float(i % 3) * 7.0
		var sway := sin(pulse * 0.9 + float(i) * 1.3) * 3.0
		for k in range(3):
			var tip := Vector2(x + float(k - 1) * 4.0 + sway, base_y - 46.0 - float(k * 7))
			draw_line(Vector2(x + float(k - 1) * 3.0, base_y), tip, Color(0.018, 0.014, 0.010, 0.72), 1.6)


func _draw_foreground_reeds(rect: Rect2) -> void:
	var ground_y := _ground_y(rect)
	# 只留四丛、靠画面外缘，避免细杆过多显得杂乱
	var bases := [
		Vector2(0.022, 48.0), Vector2(0.062, 38.0),
		Vector2(0.976, 42.0), Vector2(0.936, 50.0)
	]
	for i in range(bases.size()):
		var base_spot: Vector2 = bases[i]
		_draw_reed_clump(Vector2(rect.position.x + rect.size.x * base_spot.x, ground_y + base_spot.y), 1.0 + float(i % 3) * 0.16, i)

func _draw_reed_clump(base: Vector2, scale: float, index: int) -> void:
	var sway := sin(pulse * 0.75 + float(index) * 1.1) * 4.0
	for i in range(5):
		var offset := (float(i) - 2.0) * 8.4 * scale + sin(float(i) * 2.1 + float(index)) * 3.0
		var height := (92.0 + float((i * 17) % 46)) * scale
		var bend := sway + float((i * 5) % 7) - 3.0
		var root := base + Vector2(offset, 0.0)
		var mid := root + Vector2(bend * 0.30, -height * 0.55)
		var tip := root + Vector2(bend, -height)
		draw_line(root, mid, Color(0.034, 0.027, 0.018, 0.56), 1.7 * scale)
		draw_line(mid, tip, Color(0.052, 0.041, 0.026, 0.48), 1.3 * scale)
		# 穗子：细碎的一点暖色，避免整簇死黑
		draw_line(tip, tip + Vector2(bend * 0.2 + 2.0, -11.0 * scale), Color(0.44, 0.33, 0.18, 0.30), 1.1 * scale)
		draw_circle(tip + Vector2(bend * 0.2 + 2.0, -12.0 * scale), 1.2 * scale, Color(0.62, 0.46, 0.24, 0.26))

func _draw_stage_foreground_pressure(rect: Rect2) -> void:
	var alpha := COMBAT_STAGE_FOREGROUND_PRESSURE_ALPHA
	for i in range(COMBAT_STAGE_FOREGROUND_OCCLUDER_COUNT):
		var side := -1.0 if i % 2 == 0 else 1.0
		var x := rect.position.x + (rect.size.x * (0.035 + float(i / 2) * 0.028) if side < 0.0 else rect.size.x * (0.965 - float(i / 2) * 0.028))
		var y0 := rect.position.y + rect.size.y * (0.08 + float(i % 3) * 0.035)
		var y1 := rect.position.y + rect.size.y * (0.93 - float(i % 2) * 0.05)
		var width := 6.0 + float(i % 3) * 2.0
		draw_line(Vector2(x, y0), Vector2(x + side * 16.0, y1), Color(0.014, 0.010, 0.007, alpha * (0.76 - float(i) * 0.045)), width)
		draw_line(Vector2(x + side * 2.5, y0 + 24.0), Vector2(x + side * 20.0, y0 + 74.0), Color(accent_color.r, accent_color.g, accent_color.b, alpha * 0.30), 1.4)
	for i in range(3):
		var x := rect.position.x + rect.size.x * (0.22 + float(i) * 0.28)
		var y := rect.position.y + 1.0
		var sway := sin(pulse * 0.7 + float(i) * 0.8) * 7.0
		draw_polygon(PackedVector2Array([
			Vector2(x, y),
			Vector2(x + 34.0 + sway, y + 4.0),
			Vector2(x + 29.0 + sway, y + 28.0),
			Vector2(x - 3.0, y + 23.0)
		]), PackedColorArray([
			Color(0.036, 0.022, 0.014, alpha * 0.88),
			Color(accent_color.r, accent_color.g, accent_color.b, alpha * 0.38),
			Color(0.018, 0.012, 0.008, alpha * 0.78),
			Color(0.028, 0.018, 0.011, alpha * 0.82)
		]))

func _draw_frame(rect: Rect2) -> void:
	draw_rect(rect, Color(0.92, 0.65, 0.32, 0.34), false, 1.6)
	draw_rect(rect.grow(-3.0), Color(0.0, 0.0, 0.0, 0.22), false, 1.0)
	if panel_backdrop:
		# 交给 _draw_foreground 的渐变，这里不再压黑带（避免又出现硬边）
		return
	draw_rect(Rect2(rect.position, Vector2(rect.size.x, rect.size.y * 0.08)), Color(0.0, 0.0, 0.0, 0.22), true)
	draw_rect(Rect2(rect.position + Vector2(0, rect.size.y * 0.86), Vector2(rect.size.x, rect.size.y * 0.14)), Color(0.0, 0.0, 0.0, 0.20), true)

func _draw_impact_dust(rect: Rect2) -> void:
	# 受击/落地扬尘：脚下一圈向外翻的土色尘，比纯闪白更有重量
	if event_timer <= 0.0:
		return
	if event_kind != "damage" and event_kind != "stun" and event_kind != "phase":
		return
	var elapsed := 1.0 - _event_life_ratio()
	if elapsed > 0.75:
		return
	var ground_y := _ground_y(rect)
	var target_x := rect.position.x + rect.size.x * (0.72 if event_target == "enemy" else 0.28)
	var foot := Vector2(target_x, ground_y + (35.0 if event_target == "enemy" else 40.0))
	var spread := clampf(elapsed / 0.6, 0.0, 1.0)
	var fade := (1.0 - spread) * 0.85
	var heavy := 1.35 if _is_heavy_hit() else 1.0
	for i in range(7):
		var dir := -1.0 if i % 2 == 0 else 1.0
		var t := float(i) / 6.0
		var p := foot + Vector2(dir * (12.0 + t * 48.0) * spread * heavy, 2.0 - t * 6.0)
		var radius := (7.0 + t * 12.0) * (0.5 + spread * 0.9) * heavy
		_draw_ellipse(p, Vector2(radius, radius * 0.42), Color(0.62, 0.53, 0.38, 0.20 * fade))
		_draw_ellipse(p + Vector2(0.0, 2.0), Vector2(radius * 0.8, radius * 0.3), Color(0.24, 0.19, 0.13, 0.16 * fade))
	# 地面尘环
	_draw_ellipse_ring(foot + Vector2(0.0, 3.0), Vector2(30.0 + spread * 62.0, 8.0 + spread * 12.0),
		Color(0.86, 0.75, 0.55, 0.22 * fade), 2.0)

func _draw_ellipse_ring(center: Vector2, radius: Vector2, color: Color, width: float) -> void:
	var points := PackedVector2Array()
	for i in range(49):
		var angle := TAU * float(i) / 48.0
		points.append(center + Vector2(cos(angle) * radius.x, sin(angle) * radius.y))
	draw_polyline(points, color, width, true)

func _draw_soft_band(rect: Rect2, color: Color) -> void:
	if rect.size.x <= 0.5 or rect.size.y <= 0.5:
		return
	var points := PackedVector2Array([
		rect.position,
		rect.position + Vector2(rect.size.x, 0.0),
		rect.position + rect.size,
		rect.position + Vector2(0.0, rect.size.y)
	])
	var clear := Color(color.r, color.g, color.b, 0.0)
	draw_polygon(points, PackedColorArray([clear, clear, color, color]))

func _draw_ellipse(center: Vector2, radius: Vector2, color: Color) -> void:
	if radius.x <= 0.01 or radius.y <= 0.01:
		return
	var points := PackedVector2Array()
	var colors := PackedColorArray()
	for i in range(32):
		var angle := TAU * float(i) / 32.0
		points.append(center + Vector2(cos(angle) * radius.x, sin(angle) * radius.y))
		colors.append(color)
	draw_polygon(points, colors)

func _ground_y(rect: Rect2) -> float:
	return rect.position.y + rect.size.y * 0.585

func _event_life_ratio() -> float:
	return clampf(event_timer / COMBAT_EVENT_DURATION, 0.0, 1.0)

func _hit_freeze_alpha() -> float:
	if event_timer <= 0.0 or event_shake_strength <= 0.0:
		return 0.0
	var distance := absf(_event_life_ratio() - 0.50)
	return clampf(1.0 - distance / HIT_FREEZE_WINDOW, 0.0, 1.0)

func _pose_window(value: float, center: float, radius: float) -> float:
	return clampf(1.0 - absf(value - center) / maxf(0.001, radius), 0.0, 1.0)

func _stage_shake_offset() -> Vector2:
	var hit_hold := _hit_freeze_alpha()
	if hit_hold <= 0.01:
		return Vector2.ZERO
	var strength := event_shake_strength * hit_hold
	var direction := 1.0 if event_target == "enemy" else -1.0
	return Vector2(
		sin(pulse * 82.0 + float(last_event_id) * 1.7) * strength * direction,
		cos(pulse * 73.0 + float(last_event_id) * 0.9) * strength * 0.42
	)

func _event_shake_strength(kind: String, style: String, amount: int) -> float:
	if kind != "damage" and kind != "phase" and kind != "stun":
		return 0.0
	var strength := HIT_SHAKE_PIXELS
	if amount >= HEAVY_DAMAGE_THRESHOLD or kind == "phase" or kind == "stun":
		strength = HEAVY_HIT_SHAKE_PIXELS
	match style:
		"fire", "blade", "palm", "shadow":
			strength *= 1.12
		"poison", "ice":
			strength *= 0.88
		_:
			strength *= 1.0
	return strength

func _event_intensity() -> float:
	if event_kind == "phase" or event_kind == "stun":
		return 1.22
	if event_kind != "damage":
		return 0.0
	var amount_ratio := float(maxi(0, event_amount)) / float(maxi(1, HEAVY_DAMAGE_THRESHOLD))
	return clampf(0.45 + amount_ratio * 0.42, 0.45, 1.05)

func _is_heavy_hit() -> bool:
	return event_kind == "phase" or event_kind == "stun" or (event_kind == "damage" and event_amount >= HEAVY_DAMAGE_THRESHOLD)

func _event_color(kind: String, target: String) -> Color:
	match kind:
		"miss":
			return Color(0.74, 0.78, 0.82)
		"heal":
			return Color(0.42, 0.95, 0.56)
		"mp":
			return Color(0.42, 0.70, 1.0)
		"guard":
			return Color(0.95, 0.78, 0.42)
		"phase":
			return Color(0.92, 0.45, 1.0)
		"stun":
			return Color(0.64, 0.82, 1.0)
		_:
			return Color(1.0, 0.42, 0.26) if target == "player" else Color(1.0, 0.86, 0.48)

func _effect_style(kind: String, source: String) -> String:
	if kind == "heal" or kind == "mp":
		return "focus"
	if kind == "guard":
		return "guard"
	if kind == "miss":
		return "miss"
	if kind == "phase":
		return "shadow"
	if kind == "stun":
		return "palm"
	var text := source.to_lower()
	if source.is_empty() or source.contains("普通"):
		return "impact"
	if source.contains("雪") or source.contains("冰") or source.contains("霜"):
		return "ice"
	if source.contains("火") or source.contains("炎") or source.contains("阳") or source.contains("莲"):
		return "fire"
	if source.contains("毒") or source.contains("忍") or source.contains("雾"):
		return "poison"
	if source.contains("影") or source.contains("暗"):
		return "shadow"
	if source.contains("剑"):
		return "sword"
	if source.contains("刀") or source.contains("劈") or source.contains("斩"):
		return "blade"
	if source.contains("掌") or source.contains("拳") or source.contains("击") or source.contains("爪"):
		return "palm"
	if text.contains("blade"):
		return "blade"
	if text.contains("sword"):
		return "sword"
	if text.contains("palm") or text.contains("fist"):
		return "palm"
	return "impact"

func _terrain_color(terrain: String, region_type: String) -> Color:
	if terrain.contains("snow"):
		return Color(0.46, 0.55, 0.60)
	if terrain.contains("desert"):
		return Color(0.58, 0.42, 0.24)
	if terrain.contains("forest") or terrain.contains("bamboo"):
		return Color(0.20, 0.31, 0.19)
	if terrain.contains("river") or terrain.contains("lake") or terrain.contains("water") or terrain.contains("canal"):
		return Color(0.22, 0.34, 0.40)
	if region_type == "city" or region_type == "town" or terrain.contains("city") or terrain.contains("town"):
		return Color(0.40, 0.31, 0.22)
	if region_type == "sect" or terrain.contains("sect") or terrain.contains("temple"):
		return Color(0.36, 0.34, 0.28)
	return Color(0.34, 0.36, 0.24)

func _stage_palette() -> Dictionary:
	var region_type := str(current_region.get("type", "wild"))
	var sky := Color(0.29, 0.34, 0.31, 0.34)
	var far := Color(0.10, 0.12, 0.10, 0.42)
	var mid := Color(0.16, 0.18, 0.13, 0.36)
	var floor := terrain_color.lightened(0.08)
	var accent := accent_color
	if terrain_key.contains("snow"):
		sky = Color(0.48, 0.58, 0.66, 0.38)
		far = Color(0.34, 0.42, 0.50, 0.42)
		mid = Color(0.52, 0.58, 0.62, 0.34)
		floor = Color(0.58, 0.64, 0.66, 1.0)
		accent = Color(0.70, 0.90, 1.0, 1.0)
	elif terrain_key.contains("desert"):
		sky = Color(0.58, 0.46, 0.28, 0.36)
		far = Color(0.46, 0.32, 0.18, 0.42)
		mid = Color(0.63, 0.46, 0.24, 0.34)
		floor = Color(0.56, 0.42, 0.24, 1.0)
		accent = Color(0.95, 0.72, 0.36, 1.0)
	elif terrain_key.contains("river") or terrain_key.contains("lake") or terrain_key.contains("water") or terrain_key.contains("canal") or terrain_key.contains("ford"):
		sky = Color(0.27, 0.42, 0.47, 0.34)
		far = Color(0.12, 0.22, 0.26, 0.42)
		mid = Color(0.18, 0.32, 0.36, 0.34)
		floor = Color(0.30, 0.39, 0.36, 1.0)
		accent = Color(0.58, 0.82, 0.86, 1.0)
	elif terrain_key.contains("forest") or terrain_key.contains("bamboo") or terrain_key.contains("garden") or terrain_key.contains("field"):
		sky = Color(0.22, 0.34, 0.24, 0.34)
		far = Color(0.06, 0.16, 0.08, 0.44)
		mid = Color(0.12, 0.25, 0.12, 0.36)
		floor = Color(0.26, 0.34, 0.20, 1.0)
		accent = Color(0.50, 0.76, 0.38, 1.0)
	elif region_type == "sect":
		floor = Color(0.38, 0.34, 0.27, 1.0)
		accent = GameData.get_faction_color(str(current_region.get("faction", "none"))).lightened(0.20)
	elif region_type == "city" or region_type == "town":
		floor = Color(0.44, 0.34, 0.22, 1.0)
		accent = Color(0.92, 0.60, 0.28, 1.0)
	return {
		"sky": sky,
		"far": far,
		"mid": mid,
		"floor": floor,
		"accent": accent
	}

func _is_snow_terrain() -> bool:
	return terrain_key.contains("snow")

func _is_forest_terrain() -> bool:
	return terrain_key.contains("forest") or terrain_key.contains("bamboo") or terrain_key.contains("marsh")

func _is_city_terrain() -> bool:
	return terrain_key.contains("city") or terrain_key.contains("town") or terrain_key.contains("village") or terrain_key.contains("sect") or terrain_key.contains("temple")
