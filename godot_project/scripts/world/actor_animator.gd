extends RefCounted
class_name ActorAnimator

## 程序化动画助手：行走起伏/待机呼吸/落步缓冲
##
## 用法：给角色 Sprite2D 节点挂一个 Timer（节拍），在 _process 中调用
## _update_animation(delta, moving_speed) 驱动 transform 变化。
##
## art-lane 使用事项：
##   这个类只做 Transform 级别的 Tween 和 Parameter 计算，
##   不碰贴图、着色器、材质，不会与立绘/阴影产生节点结构冲突。
##   需要由 lead 在 npc.gd/player.gd 的 _process 中插入调用。
##
## 三个功能：
##   1. 行走起伏：上下 2~4px（步频随速度）、左右 ±2°、横向 1px 抖动
##   2. 待机呼吸：8~12 秒周期缩放 1.0↔1.015
##   3. 停下缓冲：0.15s 内振幅线性衰减到 0

# ── 行走参数 ─────────────────────────────
const WALK_BOB_AMPLITUDE := 3.0      # 垂直起伏峰值（px）
const WALK_TILT_AMPLITUDE := 2.0     # 左右倾斜峰值（°）
const WALK_JITTER_AMPLITUDE := 1.0   # 横向抖动峰值（px）
const WALK_FREQUENCY_BASE := 8.0     # 基础步频（rad/s）
const WALK_FREQUENCY_PER_SPEED := 2.5  # 每单位速度加的步频

# ── 待机呼吸参数 ─────────────────────────
const BREATH_PERIOD := 10.0          # 完整一呼一吸的秒数（8~12s 区间内）
const BREATH_SCALE_MAX := 1.015      # 最大呼吸缩放（1.0→1.015）
const BREATH_SCALE_MIN := 1.000      # 最小呼吸缩放（回到 1.0）

# ── 落步缓冲参数 ─────────────────────────
const LANDING_DECAY_TIME := 0.15     # 停下后振幅衰减到 0 的秒数

# ── 状态 ─────────────────────────────────
var _walk_phase := 0.0
var _was_moving := false
var _landing_decay := 0.0           # 0=无落步, 1=刚落步
var _last_moving_speed := 0.0

## 子节点引用（由 lead 注入）
var _target: Node2D = null
var _sprite: Node2D = null          # 可选，如果没有则用 target


func _init(target_node: Node2D, sprite_node: Node2D = null) -> void:
	_target = target_node
	_sprite = sprite_node if sprite_node != null else target_node


## 每帧更新，传入当前移动速度（px/s）
func update(delta: float, moving_speed: float) -> void:
	if _target == null:
		return

	var is_moving := moving_speed > 1.0

	# ── 步频 ────────────────────────────
	var freq := WALK_FREQUENCY_BASE + absf(moving_speed) * WALK_FREQUENCY_PER_SPEED
	_walk_phase += delta * (freq if is_moving else 0.6)

	# ── 行走起伏 ────────────────────────
	var bob_y := 0.0
	var tilt := 0.0
	var jitter_x := 0.0
	var bounce := 0.0

	if is_moving:
		bob_y = sin(_walk_phase) * WALK_BOB_AMPLITUDE
		tilt = sin(_walk_phase * 0.8) * WALK_TILT_AMPLITUDE
		# 「偶尔」横向 1px 抖动：只在每个步周期的落地瞬间短暂出现，不是持续抖
		jitter_x = sin(_walk_phase * 3.7) * WALK_JITTER_AMPLITUDE if sin(_walk_phase) > 0.72 else 0.0
		bounce = absf(sin(_walk_phase)) * 1.5  # 每步落地蹬地的微跳
		_landing_decay = 0.0
	elif _was_moving:
		# 落步缓冲：从走路突然停下，振幅在 0.15s 内衰减到 0
		_landing_decay = 1.0

	if _landing_decay > 0.0:
		_landing_decay = maxf(0.0, _landing_decay - delta / LANDING_DECAY_TIME)
		var last_phase := _walk_phase - delta * (_last_moving_speed * WALK_FREQUENCY_PER_SPEED + WALK_FREQUENCY_BASE)
		var landing_bob := sin(last_phase) * WALK_BOB_AMPLITUDE
		var landing_tilt := sin(last_phase * 0.8) * WALK_TILT_AMPLITUDE
		bob_y = landing_bob * _landing_decay
		tilt = landing_tilt * _landing_decay
		jitter_x = sin(last_phase * 3.7) * WALK_JITTER_AMPLITUDE * _landing_decay
		bounce = absf(sin(last_phase)) * 1.5 * _landing_decay

	_was_moving = is_moving
	_last_moving_speed = moving_speed

	# ── 应用变换（只改 Sprite 的 transform）────────
	_sprite.position.y = bob_y + bounce
	_sprite.position.x = jitter_x
	_sprite.rotation_degrees = tilt

	# ── 待机呼吸（仅当完全停下且落步结束后才计算）────────
	if _landing_decay <= 0.01 and not is_moving:
		var breath_phase := _walk_phase * (TAU / BREATH_PERIOD)
		var breath := (sin(breath_phase) + 1.0) * 0.5  # 0→1
		var breath_scale := lerpf(BREATH_SCALE_MIN, BREATH_SCALE_MAX, breath)
		_sprite.scale = _sprite.scale.lerp(Vector2(breath_scale, breath_scale), delta * 2.0)
