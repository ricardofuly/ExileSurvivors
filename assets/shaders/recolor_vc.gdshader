shader_type spatial;
// Recolore um modelo de cor de vértice (personagens do criador): as cores perto de uma "chave"
// viram a cor escolhida, mantendo a luminância relativa (o sombreado pintado no vértice).
uniform vec3 robe_key = vec3(0.0);
uniform vec3 robe_col = vec3(0.0);
uniform bool robe_on = false;
uniform vec3 trim_key = vec3(0.0);
uniform vec3 trim_col = vec3(0.0);
uniform bool trim_on = false;
uniform float tol = 0.16;

vec3 to_linear(vec3 c) {
	return mix(c / 12.92, pow((c + 0.055) / 1.055, vec3(2.4)), step(vec3(0.04045), c));
}

float luma(vec3 c) { return dot(c, vec3(0.299, 0.587, 0.114)); }

vec3 swap(vec3 c, vec3 key, vec3 col) {
	return col * clamp(luma(c) / max(luma(key), 0.001), 0.4, 1.8);
}

void fragment() {
	vec3 c = COLOR.rgb;
	if (robe_on && distance(c, robe_key) < tol) {
		c = swap(c, robe_key, robe_col);
	} else if (trim_on && distance(c, trim_key) < tol) {
		c = swap(c, trim_key, trim_col);
	}
	// cores de vértice e chaves estão em sRGB (como o criador grava)
	ALBEDO = to_linear(c);
	ROUGHNESS = 0.9;
}
