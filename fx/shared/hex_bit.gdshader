// Small hexagon fragment that stays hidden until `appear_at` (fraction of its
// life), then shows and shrinks away. Scatter the particles over a surface at
// frame 0 and they read as pieces of it breaking off later. Faces local +Z.
shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, shadows_disabled;
#include "res://fx/shared/common.gdshaderinc"

uniform vec4 color : source_color = vec4(0.2, 0.6, 1.0, 1.0);
uniform vec4 edge : source_color = vec4(0.85, 0.97, 1.0, 1.0);
uniform float appear_at = 0.45;

varying float life;

void vertex() {
	life = clamp((FX_AGE - appear_at) / (1.0 - appear_at), 0.0, 1.0);
	VERTEX.xy *= step(0.001, life) * (1.0 - life * life);
}

void fragment() {
	vec2 g = abs(UV * 2.0 - 1.0);
	float hd = max(dot(g, vec2(0.5, 0.8660254)), g.x);
	ALBEDO = mix(color.rgb, edge.rgb, smoothstep(0.62, 0.7, hd));
	ALPHA = (1.0 - smoothstep(0.84, 0.88, hd)) * mix(0.55, 1.0, smoothstep(0.62, 0.7, hd)) * FX_SOFT;
}
