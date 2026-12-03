// Freeze-frame parry flash (1-particle, camera-facing layer). For the first `hold`
// fraction of its life nothing moves: a hard white four-point glint, a thin sharp
// ring and a dark backing disc that makes the white read on any background. Then
// the glint snaps shut and the ring shoots outward.
shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, shadows_disabled;
#include "res://fx/shared/common.gdshaderinc"

uniform vec4 color : source_color = vec4(1.0, 1.0, 1.0, 1.0);
uniform vec4 tint : source_color = vec4(0.6, 0.8, 1.0, 1.0);
uniform float hold = 0.24;
uniform float backing = 0.55; // opacity of the dark disc during the hold

varying float age;

float blade(vec2 p, float len, float width) { // pointed lens along x; < 1 inside
	return abs(p.y) / max(width * pow(max(1.0 - abs(p.x) / len, 0.0), 1.6), 0.00001);
}

void vertex() {
	age = FX_AGE;
	FX_BILLBOARD
}

void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float r = length(p);
	float rel = clamp((age - hold) / (1.0 - hold), 0.0, 1.0); // 0 during the freeze, then 0..1
	float shut = pow(1.0 - rel, 3.0);
	float first = 1.0 - smoothstep(0.06, 0.13, age); // first 2-3 frames: fatter and fully white

	float w = (0.075 + 0.05 * first) * shut;
	vec2 d45 = vec2(p.x + p.y, p.x - p.y) * 0.7071;
	float d = min(min(blade(p, 1.0, w), blade(p.yx, 0.62, w * 0.9)), min(blade(d45, 0.36, w * 0.7), blade(d45.yx, 0.36, w * 0.7)));
	d = min(d, r / max((0.13 + 0.25 * first) * shut, 0.00001));
	float aa = min(fwidth(d) * 1.5, 0.5); // clamped: d jumps at the blade tips
	float glint = 1.0 - smoothstep(1.0 - aa, 1.0, d);

	float ring_r = mix(0.3, 0.64, 1.0 - pow(1.0 - rel, 4.0));
	float ring_w = 0.014 * (1.0 - rel);
	float ring = (1.0 - smoothstep(ring_w, ring_w + fwidth(r) * 1.5, abs(r - ring_r))) * step(0.001, ring_w);

	float dark = backing * (1.0 - smoothstep(0.4, 0.8, r)) * (1.0 - smoothstep(0.0, 0.25, rel));
	float white = max(glint, ring);
	ALBEDO = mix(vec3(0.0, 0.01, 0.04), mix(color.rgb, tint.rgb, smoothstep(0.55, 0.9, d) * glint * (1.0 - first)), white);
	ALPHA = max(white, dark) * FX_SOFT;
}
