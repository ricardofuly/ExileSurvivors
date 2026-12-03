// Hard-edged, camera-facing star burst (1-particle layer). Pops to full size in
// the first frames, then its points thin to needles and vanish. Opaque banded
// colours, so it reads without glow and on bright backgrounds.
shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, shadows_disabled;
#include "res://fx/shared/common.gdshaderinc"

uniform vec4 core : source_color = vec4(1.0, 1.0, 0.93, 1.0);
uniform vec4 body : source_color = vec4(1.0, 0.82, 0.2, 1.0);
uniform vec4 rim : source_color = vec4(1.0, 0.45, 0.05, 1.0);
uniform float points = 5.0; // long points; a short point sits between each pair
uniform float short_points = 0.62; // length of the short points (0 = none)

varying float age;

void vertex() {
	age = FX_AGE;
	FX_BILLBOARD
}

void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float r = length(p);
	float a = atan(p.y, p.x);
	float pop = 1.0 - pow(1.0 - clamp(age * 9.0, 0.0, 1.0), 3.0);
	float thin = smoothstep(0.1, 1.0, age);
	float n = a / TAU * points * 2.0;
	float t = abs(fract(n + 0.5) - 0.5) * 2.0; // 0 on a tip, 1 in the valley between tips
	float tip = mix(1.0, short_points, mod(floor(n + 0.5), 2.0));
	float valley = mix(0.5, 0.02, thin * thin);
	float radius = mix(0.65, 1.0, pop) * 0.98 / (1.0 / tip + (1.0 / valley - 1.0 / tip) * t); // straight-ish spikes
	float d = r / max(radius, 0.0001);
	float aa = fwidth(d) * 1.5;
	vec3 col = mix(core.rgb, body.rgb, smoothstep(0.5 - aa, 0.5, d));
	col = mix(col, rim.rgb, smoothstep(0.8 - aa, 0.8, d));
	ALBEDO = mix(core.rgb, col, smoothstep(0.04, 0.12, age)); // first frames: solid hot flash
	ALPHA = (1.0 - smoothstep(1.0 - aa, 1.0, d)) * (1.0 - smoothstep(0.8, 1.0, age)) * FX_SOFT;
}
