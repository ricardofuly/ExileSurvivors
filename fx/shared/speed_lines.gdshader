// Radial speed lines shooting outward (1-particle, camera-facing layer).
shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, shadows_disabled;
#include "res://fx/shared/common.gdshaderinc"

uniform vec4 color : source_color = vec4(1.0, 0.85, 0.4, 1.0);
uniform float count = 40.0; // angular slots; about 60 % hold a line
uniform float width = 0.022;
uniform float start_radius = 0.3;

varying float age;
varying float seed;

void vertex() {
	age = FX_AGE;
	seed = floor(INSTANCE_CUSTOM.x * 10.0);
	FX_BILLBOARD
}

void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float r = length(p);
	float n = (atan(p.y, p.x) / TAU + 0.5) * count;
	float id = floor(n);
	float h1 = fx_hash(vec2(id, 1.0 + seed));
	float h2 = fx_hash(vec2(id, 7.0 + seed));
	float lateral = abs(fract(n) - 0.5) * TAU / count * r;
	float grow = 1.0 - pow(1.0 - age, 3.0);
	float head = mix(start_radius, 1.0, grow) * mix(0.6, 1.0, h1);
	float len = mix(0.2, 0.5, h2) * (1.0 - age * 0.7);
	float t = (r - (head - len)) / len; // 0 at the tail, 1 at the head
	float w = width * clamp(t, 0.0, 1.0); // needle: thin tail, wide head
	float line = (1.0 - smoothstep(w * 0.5, w, lateral)) * step(0.0, t) * step(t, 1.0) * step(0.4, h2 + h1 * 0.5);
	ALBEDO = mix(color.rgb, vec3(1.0), 0.3 * clamp(t, 0.0, 1.0));
	ALPHA = clamp(line * (1.0 - age * age) * color.a, 0.0, 1.0) * FX_SOFT;
}
