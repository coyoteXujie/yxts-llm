shader_type canvas_item;

// ─────────────────────────────────────────────────────────────
// 战斗舞台水墨背景（纯程序化）
//   · 远/中/近三层山脊，湿边+墨晕
//   · 雾带、月晕、纸纹、暗角
//   · progress 控制「墨迹泼开 → 露出舞台」入场
// ─────────────────────────────────────────────────────────────

uniform float time = 0.0;
uniform float progress : hint_range(0.0, 1.0) = 1.0;
uniform float aspect = 1.7777;

uniform vec4 sky_top : source_color = vec4(0.115, 0.135, 0.165, 1.0);
uniform vec4 sky_bottom : source_color = vec4(0.430, 0.360, 0.265, 1.0);
uniform vec4 ridge_far : source_color = vec4(0.360, 0.380, 0.360, 1.0);
uniform vec4 ridge_mid : source_color = vec4(0.190, 0.215, 0.195, 1.0);
uniform vec4 ridge_near : source_color = vec4(0.075, 0.088, 0.078, 1.0);
uniform vec4 mist_color : source_color = vec4(0.80, 0.77, 0.66, 1.0);
uniform vec4 ground_color : source_color = vec4(0.185, 0.160, 0.115, 1.0);
uniform vec4 accent : source_color = vec4(0.96, 0.66, 0.33, 1.0);
uniform vec4 moon_color : source_color = vec4(0.98, 0.93, 0.80, 1.0);
uniform float moon_x = 0.500;
uniform float moon_y = 0.205;
uniform float moon_radius = 0.046;
uniform float horizon = 0.640;
uniform float grain = 0.035;
uniform float vignette = 0.34;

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
	return base - r * r * amp;
}

// 一层山：mask 内部为墨色，山脊处有湿边与雾
vec4 mountain_layer(vec2 uv, float seed, float base, float amp, float freq,
		vec4 color, float density, float edge_strength) {
	float h = ridge_line(uv.x, seed, base, amp, freq);
	float body = smoothstep(h - 0.003, h + 0.004, uv.y);
	if (body <= 0.001) {
		return vec4(0.0);
	}
	// 山体内部墨色浓淡
	float wash = fbm(vec2(uv.x * 9.0 + seed, uv.y * 14.0 + seed));
	vec3 rgb = color.rgb * (0.80 + wash * 0.42);
	float wet = exp(-abs(uv.y - h) * 260.0) * edge_strength;
	rgb += color.rgb * 1.4 * wet;
	// 山脚被雾吃掉
	float fog = smoothstep(h + 0.02, h + 0.16, uv.y);
	rgb = mix(rgb, mist_color.rgb, fog * 0.55);
	float alpha = body * density;
	return vec4(rgb, alpha);
}

void fragment() {
	vec2 uv = UV;
	float t = time;
	vec3 col;

	// ── 天空 ──
	col = mix(sky_top.rgb, sky_bottom.rgb, smoothstep(0.0, horizon, uv.y));
	// 天际暖光
	float glow = exp(-abs(uv.y - horizon) * 5.0);
	col += accent.rgb * glow * 0.10;

	// ── 流云（缓慢横向漂移的墨迹） ──
	vec2 cloud_uv = vec2((uv.x + t * 0.004) * 2.6, uv.y * 7.0);
	float cloud = fbm(cloud_uv + vec2(0.0, t * 0.01));
	cloud = smoothstep(0.52, 0.82, cloud) * smoothstep(0.34, 0.06, uv.y) * 0.16;
	col = mix(col, sky_bottom.rgb * 1.35, cloud);
	float streak = fbm(vec2((uv.x + t * 0.006) * 1.4, uv.y * 34.0));
	streak = smoothstep(0.60, 0.86, streak) * smoothstep(0.55, 0.12, uv.y);
	col += mist_color.rgb * streak * 0.045;

	// ── 月轮与月晕 ──
	vec2 moon_delta = vec2((uv.x - moon_x) * aspect, uv.y - moon_y);
	float moon_dist = length(moon_delta);
	float halo = exp(-moon_dist * 6.2);
	col += accent.rgb * halo * 0.22;
	col += moon_color.rgb * exp(-moon_dist * 26.0) * 0.20;
	float disc = smoothstep(moon_radius, moon_radius * 0.86, moon_dist);
	// 月亮上淡淡的云遮挡
	float moon_cloud = smoothstep(0.42, 0.72, fbm(vec2(uv.x * 5.0 + t * 0.01, uv.y * 9.0))) * 0.35;
	col = mix(col, mix(moon_color.rgb, sky_bottom.rgb, moon_cloud * 0.6), disc * 0.92);

	// ── 三层山脊 ──
	vec4 far_layer = mountain_layer(uv, 4.7, horizon - 0.050, 0.145, 4.2,
		mix(ridge_far, mist_color, 0.10), 0.42, 0.45);
	col = mix(col, far_layer.rgb, far_layer.a);
	// 远山雾带
	float far_h = ridge_line(uv.x, 4.7, horizon - 0.050, 0.145, 4.2);
	float far_fog = exp(-abs(uv.y - far_h) * 70.0) * 0.14;
	col = mix(col, mist_color.rgb, far_fog);

	vec4 mid_layer = mountain_layer(uv, 11.3, horizon + 0.030, 0.115, 6.5,
		ridge_mid, 0.62, 0.60);
	col = mix(col, mid_layer.rgb, mid_layer.a);

	vec4 near_layer = mountain_layer(uv, 23.1, 0.985, 0.030, 3.2,
		ridge_near, 0.90, 0.55);
	col = mix(col, near_layer.rgb, near_layer.a);

	// ── 地面 ──
	float ground_mask = smoothstep(horizon + 0.055, horizon + 0.115, uv.y);
	if (ground_mask > 0.001) {
		float depth = clamp((uv.y - horizon) / (1.0 - horizon), 0.0, 1.0);
		vec3 ground = ground_color.rgb * (0.62 + depth * 0.92);
		// 地面的墨笔横扫
		float strokes = fbm(vec2(uv.x * 2.4, uv.y * 22.0 + 3.0));
		ground *= 0.88 + strokes * 0.30;
		// 远处地面接雾
		ground = mix(ground, mist_color.rgb * 0.62, (1.0 - depth) * 0.42);
		// 中庭一小片受光
		float light_pool = exp(-pow((uv.x - 0.5) * 2.3, 2.0) * 2.4) * exp(-pow((uv.y - 0.80) * 8.0, 2.0));
		ground += accent.rgb * light_pool * 0.045;
		// 透视线
		float line_y = fract((uv.y - horizon) * 14.0);
		float stroke_line = smoothstep(0.965, 1.0, line_y) * (1.0 - depth) * 0.06;
		ground += mist_color.rgb * stroke_line;
		col = mix(col, ground, ground_mask);
	}

	// ── 墨迹泼开入场 ──
	vec2 p = vec2(uv.x * aspect, uv.y);
	float reveal_noise = fbm(p * vec2(3.4, 2.6) + vec2(5.0, 11.0));
	float edge = progress * 1.32 - 0.16;
	float reveal = smoothstep(edge + 0.13, edge - 0.03, reveal_noise);
	// 泼墨边缘渗出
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

	// ── 暗角（水墨压边） ──
	vec2 vc = (uv - vec2(0.5, 0.47)) * vec2(aspect * 0.72, 1.0);
	float vig = smoothstep(0.98, 0.28, length(vc));
	col *= mix(1.0 - vignette * 0.55, 1.0, mix(vig, 1.0, 0.18));

	// 顶部压暗，和 HUD 衔接
	col *= 1.0 - smoothstep(0.10, 0.0, uv.y) * 0.30;

	COLOR = vec4(col, 1.0);
}
