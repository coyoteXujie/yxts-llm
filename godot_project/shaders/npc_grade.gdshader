shader_type canvas_item;
// NPC 立绘统一色调 + 墨线 (npc_grade)
//
// 问题：同一条街上并存两套画风完全不同的立绘——chibi 大头（小童、阿青、
// 店小二、妇人）是平涂亮色、几乎无描边的矢量感；老夫子、主角、李白是
// 带笔触的写实厚涂。两组东西贴在一起，剪贴感极强。
//
// 这一层不能替换图片（美术资源不在绘制代码可控范围），所以用统一的
// 「后期」把两套画风拉到同一幅画的语汇里：
//   1. 内墨线：采样一圈邻居 alpha，靠近剪影边缘的像素压向暖墨色，
//      让所有立绘都获得同一条手绘勾线的轮廓（平涂立绘最缺的就是这个）。
//   2. 降饱和 + 暗部揉进暖墨：chibi 的糖果色被拉回纸本设色。
//   3. 高光滚降：厚涂层的高光不再比平涂层亮一大截。
//   4. 统一顶光：所有立绘共用一个从上到下的柔和光比，抹掉各自内建的
//      光源方向差异。
//   5. 纸纹：一层极轻的低频噪声，给平涂区域补上"手绘介质"的颗粒。

uniform vec2 tex_size = vec2(512.0, 512.0);
uniform vec3 ink_color : source_color = vec3(0.055, 0.042, 0.032);
uniform float ink_strength : hint_range(0.0, 1.0) = 0.70;
uniform float ink_width : hint_range(0.0, 4.0) = 1.7;
uniform float desaturate : hint_range(0.0, 1.0) = 0.28;
uniform float grade_strength : hint_range(0.0, 1.0) = 1.0;
uniform float grain_amount : hint_range(0.0, 0.2) = 0.046;
uniform float light_amount : hint_range(0.0, 0.6) = 0.20;
uniform float highlight_rolloff : hint_range(0.0, 1.0) = 0.26;
// 本版本 canvas_item 里没有 MODULATE 内建，所以同名立绘的色相/明度偏移
// 由 npc.gd 直接作为 uniform 传进来（对应 sprite_node.modulate）。
uniform vec4 tint : source_color = vec4(1.0, 1.0, 1.0, 1.0);

float hash21(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453123);
}

float value_noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	float a = hash21(i);
	float b = hash21(i + vec2(1.0, 0.0));
	float c = hash21(i + vec2(0.0, 1.0));
	float d = hash21(i + vec2(1.0, 1.0));
	return mix(mix(a, b, f.x), mix(c, d, f.x), f.y);
}

void fragment() {
	// 手绘边缘抖动：chibi 立绘是矢量硬边，写实立绘是笔刷软边。
	// 给所有立绘的采样 UV 加一点低频扰动，硬边立刻"手抖"起来，
	// 两种画风的边缘语汇才对得上。
	vec2 wob = vec2(
		value_noise(UV * tex_size * 0.60) - 0.5,
		value_noise(UV * tex_size * 0.60 + vec2(17.3, 5.9)) - 0.5
	);
	vec2 uv = UV + wob * (2.0 / max(tex_size, vec2(1.0)));
	vec4 src = texture(TEXTURE, uv);
	float visible = step(0.004, src.a);

	// ---- 内墨线：剪影边缘向内收一圈墨 ----
	float step_px = max(0.5, ink_width);
	vec2 px = vec2(1.0 / max(tex_size.x, 1.0), 1.0 / max(tex_size.y, 1.0)) * step_px;
	float min_a = 1.0;
	float sum_a = 0.0;
	for (int i = 0; i < 8; i++) {
		float ang = float(i) * 0.7853982;   // TAU / 8
		vec2 o = vec2(cos(ang), sin(ang)) * px;
		float a0 = texture(TEXTURE, uv + o).a;
		float a1 = texture(TEXTURE, uv + o * 1.85).a;
		min_a = min(min_a, min(a0, a1));
		sum_a += a0;
	}
	// 邻居越透明，说明自己越靠外轮廓
	float edge = clamp((0.86 - min_a * 0.86) - (1.0 - min_a) * 0.10, 0.0, 1.0);
	edge = smoothstep(0.18, 0.86, 1.0 - min_a);

	vec3 col = src.rgb;

	// ---- 明度与饱和 ----
	float lum = dot(col, vec3(0.299, 0.587, 0.114));
	col = mix(col, vec3(lum), desaturate * grade_strength);

	// 暗部揉进暖墨（chibi 的纯黑/纯白都被拉暖）
	col = mix(col, ink_color * 2.1, (1.0 - smoothstep(0.0, 0.42, lum)) * 0.30 * grade_strength);

	// 高光滚降：让厚涂层不至于比平涂层亮一档
	col = col / (1.0 + col * highlight_rolloff * grade_strength);

	// ---- 统一顶光 ----
	float key = 1.0 - uv.y;
	col *= mix(1.0, 0.86 + key * light_amount * 2.1, grade_strength);
	// 整体压半档：立绘不再比街景亮，才像画在同一个平面上
	col *= mix(1.0, 0.955, grade_strength);

	// ---- 纸纹：低频噪声 + 细颗粒 ----
	float blotch = value_noise(uv * tex_size * 0.045);
	float grain = value_noise(uv * tex_size * 0.9 + vec2(11.3, 7.1));
	float paper = (blotch - 0.5) * grain_amount * 1.5 + (grain - 0.5) * grain_amount;
	col += vec3(paper);

	// ---- 墨线 ----
	col = mix(col, ink_color, edge * ink_strength);

	COLOR = vec4(clamp(col, vec3(0.0), vec3(1.0)) * tint.rgb, src.a) * tint.a;
	// 边缘 alpha 稍微收一点，避免线性过滤产生浅色描边
	COLOR.a *= smoothstep(0.0, 0.35, src.a) * 0.55 + 0.45;
	COLOR.a *= visible;
}
