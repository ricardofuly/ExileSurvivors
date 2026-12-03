// Flat-shaded two-tone diamond shard. Tall thin QuadMesh, CPUParticles3D
// particle_flag_align_y on (the shader faces it to the camera). Shrinks to nothing over its life.
shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, shadows_disabled;
#include "res://fx/shared/common.gdshaderinc"

uniform vec4 light : source_color = vec4(1.0, 0.95, 0.6, 1.0);
uniform vec4 dark : source_color = vec4(1.0, 0.6, 0.1, 1.0);

varying float age;

void vertex() {
	FX_ALIGN_VELOCITY
	age = FX_AGE;
	VERTEX.xy *= 1.0 - age * age;
}

void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float d = abs(p.x) + abs(p.y);
	ALBEDO = mix(light.rgb, dark.rgb, step(0.0, p.x));
	ALPHA = (1.0 - smoothstep(1.0 - fwidth(d) * 1.5, 1.0, d)) * FX_SOFT;
}
