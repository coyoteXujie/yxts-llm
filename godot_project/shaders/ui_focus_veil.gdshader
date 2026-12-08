shader_type canvas_item;
// ui_focus_veil —— 面板/对话压到前景时的"对焦层"
//
// 症状：窗口弹出来以后，背后的街景和窗口一样清楚——石板、招牌、街坊立绘的
// 笔触全在抢注意力，窗口就浮不起来，看着像"贴在街上的一张纸"。
//
// 约束：panel_manager 的 dim 层不能动（0.62 纯色，而且只对模态面板生效，
// 对话面板根本没有 dim）。所以把对焦做在氛围层：这一层在 UI 面板之下、
// 世界之上，压暗的是街景，窗口本身不受影响。
//
// 做四件事：
//   1. 径向取景框：从画面中心向外收紧的墨色暗角（不是四条硬边）
//   2. 上下柔化：顶部街景与底部操作区各压一道，去掉"平铺一整张街景"的观感
//   3. 离焦雾：低频噪声做的横向雾带，模拟浅景深里远处的糊
//   4. 暖光核心：窗口背后一圈极淡的暖光，让窗口看起来是"被灯照着"的

uniform float strength : hint_range(0.0, 1.0) = 0.0;
uniform float aspect = 1.7777;
uniform vec4 ink_color : source_color = vec4(0.045, 0.033, 0.024, 1.0);
uniform vec4 warm_color : source_color = vec4(1.0, 0.78, 0.46, 1.0);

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

void fragment() {
	if (strength <= 0.001) {
		COLOR = vec4(0.0);
	} else {
		vec2 uv = UV;
		float s = clamp(strength, 0.0, 1.0);

		// 中心略低于画面中线：注意力落在窗口与说话人之间
		vec2 c = vec2(0.5, 0.58);
		vec2 d = (uv - c) * vec2(aspect * 0.66, 1.0);
		float r = length(d);
		float vig = smoothstep(0.16, 0.72, r);
		float alpha = vig * 0.52;

		// 顶部与底部各一道柔化（不用硬矩形，避免出现"黑边色块"）
		alpha += smoothstep(0.30, 0.0, uv.y) * 0.30;
		alpha += smoothstep(0.86, 1.0, uv.y) * 0.28;

		// 离焦雾：低频横向噪声，只在边缘明显
		float haze = vnoise(vec2(uv.x * 2.6, uv.y * 5.4)) * 0.6
			+ vnoise(vec2(uv.x * 7.1 + 3.0, uv.y * 11.0)) * 0.4;
		alpha += smoothstep(0.24, 0.78, r) * (haze - 0.35) * 0.22;

		alpha = clamp(alpha * s, 0.0, 0.78);

		// 暖光核心：窗口背后那一点灯下的亮，抵消暗角带来的"死黑"
		float core = exp(-pow(length((uv - vec2(0.5, 0.44)) * vec2(aspect * 0.52, 1.0)) * 2.05, 2.0));
		vec3 col = ink_color.rgb;
		col = mix(col, warm_color.rgb, core * 0.30);
		float warm = core * 0.045 * s;

		// 纸纹：极轻，避免一整片纯色平涂在宣纸上显得脏
		col += (vnoise(uv * vec2(220.0, 130.0)) - 0.5) * 0.02;

		COLOR = vec4(col + warm_color.rgb * warm, alpha);
	}
}
