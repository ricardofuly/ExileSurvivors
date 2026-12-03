// Parallel curved claw streaks drawn on one quad (1-particle layer, NOT camera
// facing: the quad lies in the layer's local XY plane, so rotate the effect to aim
// the swipe; use local_coords). Each streak whips across left to right, a moment
// after the previous one, then thins out from its tail. Flat colour bands.
shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, shadows_disabled;
#include "res://fx/shared/common.gdshaderinc"

uniform vec4 core : source_color = vec4(1.0, 1.0, 1.0, 1.0);
uniform vec4 body : source_color = vec4(1.0, 0.25, 0.4, 1.0);
uniform vec4 rim : source_color = vec4(0.5, 0.05, 0.3, 1.0);
uniform int streaks : hint_range(1, 5) = 3;
uniform float spacing = 0.4; // gap between streaks, in quad half-widths
uniform float thickness = 0.16;
uniform float stagger = 0.12; // delay between streaks, as a fraction of the lifetime
uniform float curve = 1.7; // arc radius; bigger = straighter

varying float age;
varying float angle;

void vertex() {
	age = FX_AGE;
	angle = INSTANCE_CUSTOM.x; // the particle angle tilts the swipe inside the quad
}

void fragment() {
	vec2 p = vec2(UV.x * 2.0 - 1.0, 1.0 - UV.y * 2.0);
	p = mat2(vec2(cos(angle), sin(angle)), vec2(-sin(angle), cos(angle))) * p;
	vec2 q = p + vec2(0.0, curve);
	float rho = length(q);
	float u = 0.5 + atan(q.x, q.y) / (2.0 * asin(0.9 / curve)); // 0..1 along the swipe
	float mid = float(streaks - 1) * 0.5;
	float alpha = 0.0;
	vec3 col = core.rgb;
	for (int k = 0; k < streaks; k++) {
		float off = (float(k) - mid) * spacing;
		float t = clamp((age - float(k) * stagger) / (1.0 - float(streaks - 1) * stagger), 0.0, 1.0);
		float head = clamp(0.3 + t / 0.1, 0.0, 1.3);
		float tail = smoothstep(0.25, 1.0, t);
		float uu = (u - 0.5) / (1.0 - 0.14 * abs(float(k) - mid)) + 0.5; // outer streaks are shorter
		float profile = pow(max(sin(PI * pow(clamp(uu, 0.0, 1.0), 0.65)), 0.0), 0.8); // pointed ends, fattest early on
		float wd = thickness * profile * (1.0 - 0.75 * tail) * smoothstep(0.0, 0.3, head - uu) * smoothstep(0.0, 0.25, uu - tail);
		float d = abs(rho - (curve + off)) / max(wd, 0.0001);
		float aa = fwidth(d) * 1.5;
		float a = (1.0 - smoothstep(1.0 - aa, 1.0, d)) * step(0.001, t);
		vec3 c = mix(core.rgb, body.rgb, smoothstep(0.42 - aa, 0.42, d));
		c = mix(c, rim.rgb, smoothstep(0.78 - aa, 0.78, d));
		c = mix(core.rgb, c, smoothstep(0.05, 0.2, t)); // each streak starts as a white-hot flash
		if (a > alpha) {
			alpha = a;
			col = c;
		}
	}
	ALBEDO = col;
	ALPHA = alpha * FX_SOFT;
}
