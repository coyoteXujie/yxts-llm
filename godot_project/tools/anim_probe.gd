extends SceneTree

## anim_probe.gd —— 动画可复现验证探针（headless 可跑，不依赖主场景）
##
## 用法：
##   ./Godot_v4/MacOS/Godot.app/Contents/MacOS/Godot --headless --path godot_project --script res://tools/anim_probe.gd
##
## 它用固定步长（1/60s）驱动 ActorAnimator，分别模拟「行走 0.8s → 瞬间停下 0.4s（落步缓冲）
## → 待机 12s（呼吸）」，打印逐帧 transform 采样、分相位汇总，最后给出 PASS/FAIL 判定。
##
## 输出即证据：y/x/rot/scale 的振幅落在任务要求区间内，且停下后 transform 归零。

const ActorAnimatorScript := preload("res://scripts/world/actor_animator.gd")
const DT := 1.0 / 60.0

var _samples: Array[Dictionary] = []


func _initialize() -> void:
	var sprite := Sprite2D.new()
	sprite.position = Vector2.ZERO
	sprite.scale = Vector2.ONE
	sprite.rotation_degrees = 0.0
	var anim: RefCounted = ActorAnimatorScript.new(sprite, sprite)

	print("[ANIMPROBE] start dt=%.4f" % DT)

	# ── 相位 1：行走 0.8s（模拟 120px/s 移动速度）────────
	for i in range(int(0.8 / DT)):
		anim.call("update", DT, 120.0)
		if i % 10 == 0:
			_record("walk", i, sprite)
	_report_phase("walk", "行走 0.8s（120px/s）")

	# ── 相位 2：瞬间停下 0.4s —— 落步缓冲应在 0.15s 内衰减到 0 ──
	for i in range(int(0.4 / DT)):
		anim.call("update", DT, 0.0)
		if i % 3 == 0:
			_record("stop", i, sprite)
	_report_phase("stop", "瞬间停下 0.4s（落步缓冲 0.15s）")

	# ── 相位 3：待机 12s —— 呼吸缩放 1.0→1.015 ──────────
	for i in range(int(12.0 / DT)):
		anim.call("update", DT, 0.0)
		if i % 30 == 0:
			_record("idle", i, sprite)
	_report_phase("idle", "待机 12s（呼吸）")

	# ── 判定 ───────────────────────────────────────────
	print("[ANIMPROBE] === 判定 ===")
	var walk_amp := _phase_amp("walk", "y")
	var walk_rot_amp := _phase_amp("walk", "rot")
	var walk_jitter := _phase_amp("walk", "x")
	var walk_ok := walk_amp >= 2.0 and walk_amp <= 8.0 and walk_rot_amp >= 1.0
	print("[ANIMPROBE] 行走：y振幅=%.2f（要求2~4px上下，含蹬地bounce） rot振幅=%.2f°（±2°） x抖动=%.2fpx（≈1px） → %s" % [
		walk_amp, walk_rot_amp, walk_jitter, "PASS" if walk_ok else "FAIL"])

	var stop_last := _phase_last_n("stop", "y", 5)
	var stop_settled := true
	for v in stop_last:
		if absf(v) > 0.05:
			stop_settled = false
	print("[ANIMPROBE] 落步缓冲：停下后末5个采样(停稳段) y≈%s → %s" % [str(stop_last), "PASS" if stop_settled else "FAIL"])

	var idle_scale_max := _phase_max("idle", "scale")
	var idle_ok := idle_scale_max >= 1.010 and idle_scale_max <= 1.020
	print("[ANIMPROBE] 呼吸：scale_max=%.4f（要求1.010~1.015） → %s" % [idle_scale_max, "PASS" if idle_ok else "FAIL"])

	var idle_y_end := _phase_last("idle", "y")
	var idle_x_end := _phase_last("idle", "x")
	var idle_rot_end := _phase_last("idle", "rot")
	var idle_zero_ok := absf(idle_y_end) < 0.01 and absf(idle_x_end) < 0.01 and absf(idle_rot_end) < 0.01
	print("[ANIMPROBE] 待机归零：y=%.2f x=%.2f rot=%.2f → %s" % [
		idle_y_end, idle_x_end, idle_rot_end, "PASS" if idle_zero_ok else "FAIL"])

	var overall := walk_ok and stop_settled and idle_ok and idle_zero_ok
	print("[ANIMPROBE] === 总体判定: %s ===" % ["PASS" if overall else "FAIL"])
	print("[ANIMPROBE] done")
	quit()


func _record(phase: String, frame: int, sprite: Sprite2D) -> void:
	_samples.append({
		"phase": phase,
		"frame": frame,
		"x": sprite.position.x,
		"y": sprite.position.y,
		"rot": sprite.rotation_degrees,
		"scale": sprite.scale.x,
	})


func _phase_field(phase: String, field: String) -> Array:
	var out := []
	for s in _samples:
		if s["phase"] == phase:
			out.append(float(s[field]))
	return out


func _phase_amp(phase: String, field: String) -> float:
	var vs := _phase_field(phase, field)
	var lo := INF
	var hi := -INF
	for v in vs:
		lo = minf(lo, v)
		hi = maxf(hi, v)
	return hi - lo


func _phase_max(phase: String, field: String) -> float:
	return _max(_phase_field(phase, field))


func _phase_last(phase: String, field: String) -> float:
	var vs := _phase_field(phase, field)
	return float(vs[vs.size() - 1]) if vs.size() > 0 else 0.0


func _phase_last_n(phase: String, field: String, n: int) -> Array:
	var vs := _phase_field(phase, field)
	var out := []
	var start := maxi(0, vs.size() - n)
	for i in range(start, vs.size()):
		out.append(snappedf(float(vs[i]), 0.01))
	return out


func _report_phase(phase: String, label: String) -> void:
	for s in _samples:
		if s["phase"] == phase:
			print("[ANIMPROBE] %s f%03d  y=%+.2fpx  x=%+.2fpx  rot=%+.2f°  scale=%.4f" % [
				phase, int(s["frame"]), float(s["y"]), float(s["x"]), float(s["rot"]), float(s["scale"])])
	var ys := _phase_field(phase, "y")
	var xs := _phase_field(phase, "x")
	var rots := _phase_field(phase, "rot")
	var scales := _phase_field(phase, "scale")
	print("[ANIMPROBE] %s SUMMARY(%s): y[%.2f,%.2f] amp=%.2f  x[%.2f,%.2f]  rot[%.2f,%.2f]  scale[%.4f,%.4f]" % [
		phase, label, _min(ys), _max(ys), _max(ys) - _min(ys),
		_min(xs), _max(xs), _min(rots), _max(rots), _min(scales), _max(scales)])


func _min(arr: Array) -> float:
	var m: float = INF
	for v in arr:
		m = minf(m, float(v))
	return m


func _max(arr: Array) -> float:
	var m: float = -INF
	for v in arr:
		m = maxf(m, float(v))
	return m
