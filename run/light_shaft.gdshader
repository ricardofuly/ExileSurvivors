shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, shadows_disabled;
// Coluna de luz (loot raro no chão, baús, altares, portal): cilindro aberto com bordas macias pelo
// ângulo de visão, sumindo para o alto e com faixas de brilho subindo. Cor da instância × `tint`.

uniform vec3 tint : source_color = vec3(1.0);
uniform float intensity = 1.0;

varying vec3 v_col;
varying float v_a;

void vertex() {
	v_col = COLOR.rgb * tint;
	v_a = COLOR.a;
}

void fragment() {
	float edge = abs(dot(normalize(NORMAL), normalize(VIEW)));
	float soft = pow(edge, 2.2);                       // centro forte, bordas somem
	float h = 1.0 - UV.y;                              // 0 na base, 1 no topo
	float fade = (1.0 - smoothstep(0.15, 1.0, h)) * smoothstep(0.0, 0.04, h);
	float bands = 0.75 + 0.25 * sin((h * 9.0 - TIME * 1.8) * 6.2831);
	ALBEDO = v_col * soft * fade * bands * intensity * v_a * 1.4;
}
