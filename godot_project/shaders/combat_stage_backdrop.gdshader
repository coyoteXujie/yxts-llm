shader_type canvas_item;

// ─────────────────────────────────────────────────────────────
// 战斗舞台水墨背景（纯程序化）
//   · 三层山脊（山体内有笔触、湿边、山脚雾）
//   · 左右前景水墨崖石 + 芦苇，补齐画面两侧层次
//   · 石板地面：透视铺装、砖缝、磨损、脚印尘土
//   · 雾带、月晕、纸纹、暗角、与 HUD 的柔化过渡
//   · progress 控制「墨迹泼开 → 露出舞台」入场
// ─────────────────────────────────────────────────────────────

uniform float time = 0.0;
uniform float progress : hint_range(0.0, 1.0) = 1.0;
uniform float aspect = 1.7777;

uniform vec4 sky_top : source_color = vec4(0.062, 0.074, 0.104, 1.0);
uniform vec4 sky_bottom : source_color = vec4(0.404, 0.268, 0.158, 1.0);
uniform vec4 ridge_far : source_color = vec4(0.330, 0.318, 0.288, 1.0);
uniform vec4 ridge_mid : source_color = vec4(0.072, 0.066, 0.052, 1.0);
uniform vec4 ridge_near : source_color = vec4(0.022, 0.019, 0.014, 1.0);
uniform vec4 mist_color : source_color = vec4(0.840, 0.780, 0.640, 1.0);
uniform vec4 ground_color : source_color = vec4(0.132, 0.100, 0.068, 1.0);
uniform vec4 accent : source_color = vec4(0.980, 0.700, 0.400, 1.0);
uniform vec4 moon_color : source_color = vec4(0.985, 0.940, 0.810, 1.0);
uniform float moon_x = 0.500;
uniform float moon_y = 0.188;
uniform float moon_radius = 0.040;
uniform float horizon = 0.585;
uniform float grain = 0.035;
uniform float vignette = 0.54;

float hash21(vec2 p) {
	p = fract(p * vec2(443.8975, 397.2973));
	p += dot(p, p + 19.19);
	return fract(p.x * p.y);
}

float vnoise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	float a = hash21(i);
	float b = hash21(i + vec2(1.0, 0.0));
	float c = hash21(i + vec2(0.0, 1.0));
	float d = hash21(i + vec2(1.0, 1.0));
	return mix(mix(a, b, f.x), mix(c, d, f.x), f.y);
}

float fbm(vec2 p) {
	float v = 0.0;
	float a = 0.5;
	for (int i = 0; i < 5; i++) {
		v += a * vnoise(p);
		p = p * 2.03 + vec2(17.31, 9.17);
		a *= 0.5;
	}
	return v;
}

// 山脊线：返回该 x 处的屏幕高度
float ridge_line(float x, float seed, float base, float amp, float freq) {
	float n = fbm(vec2(x * freq + seed, seed * 2.3));
	float r = 1.0 - abs(n * 2.0 - 1.0);
	float minor = fbm(vec2(x * freq * 3.4 + seed * 1.7, seed));
	return base - r * r * amp - minor * amp * 0.10;
}

// 一层山：mask 内部为墨色，山体有竖向笔触，山脚被雾吃掉
vec4 mountain_layer(vec2 uv, float seed, float base, float amp, float freq,
		vec4 color, float density, float edge_strength) {
	float h = ridge_line(uv.x, seed, base, amp, freq);
	float body = smoothstep(h - 0.0025, h + 0.0045, uv.y);
	if (body <= 0.001) {
		return vec4(0.0);
	}
	// 山体内部：竖向墨笔 + 大块浓淡，避免「纸片剪影」观感
	float brush = fbm(vec2(uv.x * 44.0 + seed, uv.y * 6.0 + seed * 2.0));
	float wash = fbm(vec2(uv.x * 8.5 + seed, uv.y * 17.0 + seed));
	float grain_y = vnoise(vec2(uv.x * 120.0 + seed * 4.0, uv.y * 2.2));
	vec3 rgb = color.rgb * (0.74 + wash * 0.46 + brush * 0.20 + grain_y * 0.10);
	// 越靠山脚越暗，山脊处留一线湿亮
	float depth_t = clamp((uv.y - h) / max(0.001, horizon - h + 0.06), 0.0, 1.0);
	rgb *= 0.72 + depth_t * 0.36;
	float wet = exp(-abs(uv.y - h) * 220.0) * edge_strength;
	rgb += mix(color.rgb, mist_color.rgb, 0.55) * wet * 0.85;
	// 山体上的浅色裂纹（石理）
	float crack = smoothstep(0.86, 1.0, fbm(vec2(uv.x * 26.0 + seed, uv.y * 9.0)));
	rgb += mist_color.rgb * crack * 0.035;
	// 山脚被雾吃掉
	float fog = smoothstep(h + 0.015, h + 0.14, uv.y);
	rgb = mix(rgb, mist_color.rgb * 0.88, fog * 0.34);
	float alpha = body * density;
	return vec4(rgb, alpha);
}

// 侧边水墨崖石：从画面下角升起的深色岩壁，边缘有笔触毛边
float cliff_mask(vec2 uv, float side, float seed) {
	float xd = side < 0.0 ? uv.x : (1.0 - uv.x);
	float jag = fbm(vec2(uv.y * 6.5 + seed, seed * 3.0)) - 0.5;
	float jag2 = fbm(vec2(uv.y * 21.0 + seed * 2.0, seed)) - 0.5;
	// 崖顶自屏幕边缘向画面中央迅速下沉，形成下角取景框
	float top = 0.625 + xd * 6.40 + jag * 0.050 + jag2 * 0.018;
	float side_fade = 1.0 - smoothstep(0.018, 0.082, xd);
	return smoothstep(top - 0.012, top + 0.012, uv.y) * side_fade;
}

vec4 cliff_layer(vec2 uv, float side, float seed, vec3 color) {
	float m = cliff_mask(uv, side, seed);
	if (m <= 0.001) {
		return vec4(0.0);
	}
	float xd = side < 0.0 ? uv.x : (1.0 - uv.x);
	float brush = fbm(vec2(uv.x * 30.0 + seed, uv.y * 9.0 + seed));
	float dry = fbm(vec2(uv.x * 90.0 + seed, uv.y * 4.0));
	vec3 rgb = color * (0.68 + brush * 0.52 + dry * 0.16);
	// 靠外缘更黑，像一个取景框
	rgb *= 0.55 + smoothstep(0.0, 0.12, xd) * 0.55;
	// 崖顶一线暖光
	float top = 0.625 + xd * 6.40;
	float rim = exp(-abs(uv.y - top) * 130.0) * 0.55;
	rgb += accent.rgb * rim * 0.26;
	return vec4(rgb, m * 0.46);
}

// 地面：透视石板 + 砖缝 + 磨损 + 脚印尘痕
vec3 stone_ground(vec2 uv) {
	float depth = clamp((uv.y - horizon) / (1.0 - horizon), 0.0, 1.0);
	vec3 base = ground_color.rgb * (0.46 + depth * 1.22);

	// 透视石板：行高随深度增大
	float row_f = depth * 7.4;
	float row = floor(row_f);
	float row_t = fract(row_f);
	// 列宽也随深度放大，形成放射状铺装
	float col_scale = 0.085 + depth * 0.34;
	float col_f = (uv.x - 0.5) / col_scale + row * 0.5;
	float col = floor(col_f);
	float col_t = fract(col_f);

	float stone_id = hash21(vec2(row, col) + vec2(3.1, 7.7));
	base *= 0.86 + stone_id * 0.30;
	// 板块内部磨损
	float wear = fbm(vec2(uv.x * 26.0, uv.y * 46.0));
	base *= 0.90 + wear * 0.22;

	// 砖缝：横缝与纵缝，fade 掉远处
	float joint_w = 0.030 + depth * 0.022;
	float dist_h = min(row_t, 1.0 - row_t);
	float dist_v = min(col_t, 1.0 - col_t);
	float h_joint = 1.0 - smoothstep(0.0, joint_w, dist_h);
	float v_joint = 1.0 - smoothstep(0.0, joint_w, dist_v);
	float joints = max(h_joint, v_joint) * smoothstep(0.06, 0.30, depth);
	base *= 1.0 - joints * 0.82;

	// 中庭受光
	float pool = exp(-pow((uv.x - 0.5) * 2.1, 2.0) * 2.2) * exp(-pow((uv.y - 0.79) * 7.0, 2.0));
	base += accent.rgb * pool * 0.055;

	// 脚印/拖痕：两条沿双方站位的浅尘带
	float foot_a = exp(-pow((uv.x - 0.285) * 12.0, 2.0)) * exp(-pow((uv.y - 0.80) * 7.5, 2.0));
	float foot_b = exp(-pow((uv.x - 0.715) * 12.0, 2.0)) * exp(-pow((uv.y - 0.795) * 7.5, 2.0));
	base += mist_color.rgb * (foot_a + foot_b) * 0.035;
	float pocks = smoothstep(0.72, 1.0, fbm(vec2(uv.x * 70.0, uv.y * 140.0)));
	base += vec3(0.055, 0.046, 0.032) * pocks * 0.85 * depth;

	// 远处地面接雾
	base = mix(base, mist_color.rgb * 0.46, (1.0 - depth) * 0.34);
	return base;
}

// 横向漂移的雾带
float mist_band(vec2 uv, float y, float thickness, float speed, float seed) {
	float x = uv.x + time * speed + seed;
	float wave = fbm(vec2(x * 3.0, y * 9.0 + seed));
	float band = exp(-pow((uv.y - y - wave * 0.012) / thickness, 2.0));
	return band * (0.55 + wave * 0.65);
}

void fragment() {
	vec2 uv = UV;
	float t = time;
	vec3 col;

	// ── 天空（暖褐黄昏）──
	col = mix(sky_top.rgb, sky_bottom.rgb, smoothstep(0.0, horizon * 0.96, uv.y));
	// 天际暖光
	float glow = exp(-abs(uv.y - horizon) * 4.2);
	col += accent.rgb * glow * 0.13;

	// ── 流云（缓慢横向漂移的墨迹）──
	vec2 cloud_uv = vec2((uv.x + t * 0.004) * 2.6, uv.y * 7.0);
	float cloud = fbm(cloud_uv + vec2(0.0, t * 0.01));
	cloud = smoothstep(0.52, 0.82, cloud) * smoothstep(0.34, 0.06, uv.y) * 0.15;
	col = mix(col, sky_bottom.rgb * 1.30, cloud);
	float streak = fbm(vec2((uv.x + t * 0.006) * 1.4, uv.y * 34.0));
	streak = smoothstep(0.60, 0.86, streak) * smoothstep(0.55, 0.12, uv.y);
	col += mist_color.rgb * streak * 0.05;

	// ── 月轮与月晕 ──
	vec2 moon_delta = vec2((uv.x - moon_x) * aspect, uv.y - moon_y);
	float moon_dist = length(moon_delta);
	float halo = exp(-moon_dist * 5.6);
	col += accent.rgb * halo * 0.20;
	col += moon_color.rgb * exp(-moon_dist * 26.0) * 0.22;
	float disc = smoothstep(moon_radius, moon_radius * 0.86, moon_dist);
	float moon_cloud = smoothstep(0.42, 0.72, fbm(vec2(uv.x * 5.0 + t * 0.01, uv.y * 9.0))) * 0.35;
	col = mix(col, mix(moon_color.rgb, sky_bottom.rgb, moon_cloud * 0.6), disc * 0.94);

	// ── 三层山脊 ──
	vec4 far_layer = mountain_layer(uv, 4.7, horizon - 0.085, 0.185, 4.0,
		mix(ridge_far, mist_color, 0.30), 0.30, 0.34);
	col = mix(col, far_layer.rgb, far_layer.a);
	// 远山雾带
	float far_h = ridge_line(uv.x, 4.7, horizon - 0.085, 0.185, 4.0);
	float far_fog = exp(-abs(uv.y - far_h) * 34.0) * 0.15;
	col = mix(col, mist_color.rgb, far_fog);

	vec4 mid_layer = mountain_layer(uv, 11.3, horizon + 0.006, 0.128, 6.2,
		ridge_mid, 0.86, 0.62);
	col = mix(col, mid_layer.rgb, mid_layer.a);

	// 近景一道树石剪影：压在地平线上，给中景一个实边
	vec4 near_layer = mountain_layer(uv, 23.1, horizon - 0.030, 0.050, 5.2,
		ridge_near, 0.86, 0.24);
	col = mix(col, near_layer.rgb, near_layer.a);

	// ── 地面：石板铺装 ──
	float ground_mask = smoothstep(horizon + 0.040, horizon + 0.105, uv.y);
	if (ground_mask > 0.001) {
		vec3 ground = stone_ground(uv);
		col = mix(col, ground, ground_mask);
	}

	// ── 地平接触带 ──
	// 症状「地面像一块浮在半空的板」的成因：远山墨色到 y=horizon 就结束，
	// 地面 mask 却从 horizon+0.04 才开始，中间是一条被雾糊平的过渡缝。
	// 这里补三样东西把它焊死：一条压实的暗带（远处地皮本身就是暗的）、
	// 一线贴地的逆光亮边（黄昏从山后打过来）、一道近地压深（透视暗角）。
	float contact = smoothstep(horizon + 0.010, horizon + 0.052, uv.y)
		* (1.0 - smoothstep(horizon + 0.052, horizon + 0.190, uv.y));
	col = mix(col, vec3(0.028, 0.022, 0.015), contact * 0.42);
	float rim = exp(-abs(uv.y - (horizon + 0.040)) * 70.0) * step(uv.y, horizon + 0.075);
	col += accent.rgb * rim * 0.20;
	// 逆光：山脊后面的火色天光，把中景从背景里推出来
	vec2 sun_d = vec2((uv.x - 0.50) * aspect, (uv.y - (horizon - 0.035)) * 1.35);
	float sun_glow = exp(-length(sun_d) * 3.1);
	col += accent.rgb * sun_glow * 0.16;
	col = mix(col, accent.rgb * 1.15, sun_glow * 0.10);

	// ── 地面雾（把舞台和远山分开）──
	float horizon_mist = mist_band(uv, horizon - 0.010, 0.014, 0.005, 5.0) * 0.14;
	col = mix(col, mist_color.rgb, horizon_mist);
	float ground_fog = mist_band(uv, horizon + 0.075, 0.030, 0.006, 3.0) * 0.16;
	col = mix(col, mist_color.rgb, ground_fog);
	float low_fog = mist_band(uv, horizon + 0.175, 0.055, -0.004, 8.0) * 0.10;
	col = mix(col, mist_color.rgb, low_fog);

	// ── 近地压深 + 中央受光：把视线钉在两名对手之间 ──
	float near_dark = smoothstep(0.74, 1.02, uv.y);
	col *= 1.0 - near_dark * 0.34;
	float focus = exp(-pow((uv.x - 0.5) * 2.35, 2.0)) * exp(-pow((uv.y - 0.80) * 5.2, 2.0));
	col += accent.rgb * focus * 0.055;

	// ── 左右前景崖石（水墨取景框）──
	vec4 cliff_l = cliff_layer(uv, -1.0, 2.0, ridge_near.rgb * 0.85);
	col = mix(col, cliff_l.rgb, cliff_l.a);
	vec4 cliff_r = cliff_layer(uv, 1.0, 9.0, ridge_near.rgb * 0.78);
	col = mix(col, cliff_r.rgb, cliff_r.a);

	// ── 墨迹泼开入场 ──
	vec2 p = vec2(uv.x * aspect, uv.y);
	float reveal_noise = fbm(p * vec2(3.4, 2.6) + vec2(5.0, 11.0));
	float edge = progress * 1.32 - 0.16;
	float reveal = smoothstep(edge + 0.13, edge - 0.03, reveal_noise);
	float bleed = exp(-abs(reveal_noise - edge) * 26.0) * (1.0 - progress) * 0.9;
	vec3 ink = vec3(0.020, 0.017, 0.014);
	col = mix(ink, col, reveal);
	col = mix(col, ink, bleed * 0.55);

	// ── 纸纹与颗粒 ──
	float paper = fbm(p * 42.0);
	float fibers = vnoise(p * vec2(190.0, 38.0));
	col *= 0.955 + paper * 0.075;
	col += vec3(fibers - 0.5) * grain * 0.30;
	col += (hash21(uv * vec2(1280.0, 720.0) + fract(t) * 37.0) - 0.5) * grain * 0.55;

	// ── 暗角（水墨压边）──
	vec2 vc = (uv - vec2(0.5, 0.47)) * vec2(aspect * 0.72, 1.0);
	float vig = smoothstep(1.02, 0.26, length(vc));
	col *= mix(1.0 - vignette * 0.62, 1.0, mix(vig, 1.0, 0.16));

	// 顶部与 HUD 的柔化过渡（暖褐渐隐，不留硬边）
	float top_fade = smoothstep(0.20, 0.0, uv.y);
	col = mix(col, vec3(0.085, 0.062, 0.045), top_fade * 0.72);
	// 底部与操作栏衔接
	float bottom_fade = smoothstep(0.80, 1.0, uv.y);
	col = mix(col, vec3(0.055, 0.040, 0.030), bottom_fade * 0.45);

	COLOR = vec4(col, 1.0);
}
