// Hexagon energy shield that takes a hit: flashes in, a ripple runs outward from
// the centre, jagged cracks grow, then the cells drop out in random order.
// 1-particle layer on a quad in the layer's local XY plane (NOT camera facing: the
// shield faces local +Z, toward the attacker; use local_coords).
shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, shadows_disabled;
#include "res://fx/shared/common.gdshaderinc"

uniform vec4 color : source_color = vec4(0.15, 0.5, 1.0, 1.0);
uniform vec4 hot : source_color = vec4(0.85, 0.97, 1.0, 1.0);
uniform float cells = 8.0; // hexagons across the shield
uniform float crack_count = 7.0;
uniform float fill = 0.3; // opacity of an idle cell

varying float age;
varying float seed;

float jag(float x, float s) {
	return mix(fx_hash(vec2(floor(x), s)), fx_hash(vec2(floor(x) + 1.0, s)), fract(x)) - 0.5;
}

void vertex() {
	age = FX_AGE;
	seed = floor(INSTANCE_CUSTOM.x * 10.0);
}

void fragment() {
	vec2 p = vec2(UV.x * 2.0 - 1.0, 1.0 - UV.y * 2.0);
	float appear = 1.0 - pow(1.0 - clamp(age * 12.0, 0.0, 1.0), 2.0);
	float r = length(p) / mix(0.7, 1.0, appear);
	float dome = sqrt(max(1.0 - r * r, 0.0)); // fake curvature: cells squeeze toward the rim

	const vec2 hs = vec2(1.0, 1.7320508);
	vec2 uv = p * cells * 0.5 / (0.5 + 0.5 * dome);
	vec2 ga = mod(uv, hs) - hs * 0.5;
	vec2 gb = mod(uv - hs * 0.5, hs) - hs * 0.5;
	vec2 g = dot(ga, ga) < dot(gb, gb) ? ga : gb;
	float cell = fx_hash(floor((uv - g) * 2.0 + 0.5) + seed); // rounded: one stable id per cell
	float hd = max(dot(abs(g), hs * 0.5), abs(g).x); // 0 in a cell centre, 0.5 on its edge
	float line = smoothstep(0.41, 0.45, hd);

	float ripple = (1.0 - smoothstep(0.0, 0.22, abs(r - age * 3.5))) * step(age, 0.4);
	float flash = pow(1.0 - age, 8.0);
	float rim = smoothstep(0.75, 0.94, r);

	float n = (atan(p.y, p.x) / TAU + 0.5) * crack_count;
	float s = floor(n) * 13.0 + seed;
	float len = mix(0.5, 1.0, fx_hash(vec2(s, 5.0))) * smoothstep(0.08, 0.3, age);
	float bend = (jag(r * 7.0, s) * 0.6 + jag(r * 19.0, s + 3.0) * 0.25) * smoothstep(0.0, 0.2, r);
	float lateral = abs(fract(n) - 0.5 + bend) * TAU / crack_count * r;
	float cw = 0.035 * (1.0 - r / max(len, 0.001));
	float crack = (1.0 - smoothstep(cw * 0.5, cw, lateral)) * step(r, len) * step(0.2, fx_hash(vec2(s, 9.0)));

	float shatter = smoothstep(0.5, 0.95, age);
	float alive = step(shatter * 1.15, cell + 0.05) * (1.0 - smoothstep(0.93, 0.95, r));
	float body = clamp(fill + 0.2 * step(0.75, cell) + 0.5 * rim + 0.6 * ripple + flash, 0.0, 0.92);
	float bright = max(max(line * (0.55 + 0.45 * ripple), crack), max(ripple * 0.6, flash));
	ALBEDO = mix(color.rgb, hot.rgb, clamp(bright, 0.0, 1.0));
	ALPHA = max(body, max(line, crack)) * alive * (1.0 - smoothstep(0.88, 1.0, age)) * FX_SOFT;
}
