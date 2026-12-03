// Flat-shaded three-tone debris chunk for a low-poly mesh (e.g. a 5-segment
// SphereMesh). Unshaded, so it looks the same in every renderer; shrinks away at
// the end of its life. Opaque: it sorts correctly against dust.
shader_type spatial;
render_mode unshaded, shadows_disabled;

uniform vec4 light : source_color = vec4(0.62, 0.55, 0.47, 1.0);
uniform vec4 mid : source_color = vec4(0.36, 0.31, 0.27, 1.0);
uniform vec4 dark : source_color = vec4(0.17, 0.14, 0.13, 1.0);

void vertex() {
	float age = clamp(INSTANCE_CUSTOM.y / max(INSTANCE_CUSTOM.w, 0.001), 0.0, 1.0);
	VERTEX *= 1.0 - smoothstep(0.75, 1.0, age);
}

void fragment() {
	vec3 n = normalize(cross(dFdx(VERTEX), dFdy(VERTEX))); // facet normal, view space
	n = n.z < 0.0 ? -n : n;
	float d = dot(n, normalize((VIEW_MATRIX * vec4(0.35, 1.0, 0.3, 0.0)).xyz));
	ALBEDO = d > 0.4 ? light.rgb : (d > -0.15 ? mid.rgb : dark.rgb);
}
