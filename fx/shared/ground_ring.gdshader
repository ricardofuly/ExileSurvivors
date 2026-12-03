// Flat shockwave ring for the ground: ragged hot leading edge, soft trail and a
// brief hot disc inside. Put it on a horizontal PlaneMesh a few cm above the floor
// (1-particle layer). No depth fade: it is meant to lie on geometry.
shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, shadows_disabled;
#include "res://fx/shared/common.gdshaderinc"

uniform vec4 color : source_color = vec4(1.0, 0.42, 0.08, 1.0);
uniform vec4 hot : source_color = vec4(1.0, 0.95, 0.75, 1.0);
uniform float thickness = 0.3;
uniform float ragged = 0.12;

varying float age;
varying float seed;

void vertex() {
	age = FX_AGE;
	seed = INSTANCE_CUSTOM.x * 7.0;
}

void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float r = length(p);
	float grow = 1.0 - pow(1.0 - age, 4.0);
	float n = fx_fbm(p / max(r, 0.001) * 3.5 + seed);
	float edge = mix(0.1, 0.9, grow) * (1.0 + (n - 0.5) * ragged * 2.0);
	float w = thickness * (1.0 - age * 0.6);
	float ring = (1.0 - smoothstep(0.0, 0.02, r - edge)) * pow(smoothstep(edge - w, edge, r), 2.0);
	float disc = (1.0 - smoothstep(0.0, edge, r)) * pow(1.0 - age, 4.0) * 0.7;
	ALBEDO = mix(color.rgb, hot.rgb, clamp(ring * ring + disc, 0.0, 1.0));
	ALPHA = clamp((ring + disc) * (1.0 - age * age) * color.a, 0.0, 1.0);
}
