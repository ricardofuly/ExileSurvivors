shader_type spatial;
render_mode cull_disabled;
// Horda animada por textura (VAT): cada linha da textura é um quadro, cada coluna um vértice.
// INSTANCE_CUSTOM.x = fase da animação (0..1, em loop); .y = flash de dano.
uniform sampler2D vat : filter_nearest, repeat_disable;
uniform float frames = 16.0;
varying float v_flash;

void vertex() {
	float ph = fract(INSTANCE_CUSTOM.x) * frames;
	int f0 = int(ph) % int(frames);
	int f1 = (f0 + 1) % int(frames);
	int vi = int(UV2.x + 0.5);
	vec3 p0 = texelFetch(vat, ivec2(vi, f0), 0).rgb;
	vec3 p1 = texelFetch(vat, ivec2(vi, f1), 0).rgb;
	VERTEX = mix(p0, p1, fract(ph));
	v_flash = INSTANCE_CUSTOM.y;
}

void fragment() {
	// sombreamento chapado (low-poly) a partir das derivadas: dispensa VAT de normais
	vec3 n = normalize(cross(dFdx(VERTEX), dFdy(VERTEX)));
	NORMAL = n.z < 0.0 ? -n : n;   // sempre voltada para a câmera (independe do sinal de dFdy do backend)
	ALBEDO = pow(COLOR.rgb, vec3(2.2));
	ROUGHNESS = 0.9;
	EMISSION = vec3(v_flash) * 0.8;
}
