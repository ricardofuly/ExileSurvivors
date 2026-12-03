shader_type spatial;
render_mode cull_back, specular_schlick_ggx;
// Gema coletável (XP, moedas, itens no chão): cristal facetado na cor da instância (MultiMesh do
// HordeSim) ou de `tint` (MeshInstance), girando e com brilho nas arestas. Faces planas por derivada,
// então qualquer malha de cristal sai facetada.

uniform vec3 tint : source_color = vec3(1.0);
uniform float spin_speed = 1.6;
uniform float glow = 0.22;

varying vec3 v_col;

void vertex() {
	// gira em volta do próprio eixo (fase diferente por posição, para não girarem em sincronia)
	vec3 o = MODEL_MATRIX[3].xyz;
	float a = TIME * spin_speed + fract(sin(dot(o.xz, vec2(12.9898, 78.233))) * 43758.5453) * 6.28;
	float c = cos(a);
	float s = sin(a);
	VERTEX.xz = mat2(vec2(c, -s), vec2(s, c)) * VERTEX.xz;
	// inclinada para a câmera de cima: as facetas aparecem enquanto gira
	float tc = cos(0.45);
	float ts = sin(0.45);
	VERTEX.yz = mat2(vec2(tc, ts), vec2(-ts, tc)) * VERTEX.yz;
	// a cor da instância chega em sRGB (como no cristal do Emberset); o render HDR trabalha em linear
	vec3 c_in = COLOR.rgb * tint;
	if (!OUTPUT_IS_SRGB) {
		c_in = mix(pow((c_in + vec3(0.055)) * (1.0 / 1.055), vec3(2.4)), c_in * (1.0 / 12.92), lessThan(c_in, vec3(0.04045)));
	}
	v_col = c_in;
}

void fragment() {
	vec3 n = normalize(cross(dFdx(VERTEX), dFdy(VERTEX)));
	if (dot(n, VIEW) < 0.0) {
		n = -n;   // a ordem das derivadas depende da plataforma: a face visível sempre olha para a câmera
	}
	NORMAL = n;
	float facing = clamp(dot(n, normalize(VIEW)), 0.0, 1.0);
	float rim = pow(1.0 - facing, 2.5);
	// faces alternam claro/escuro conforme apontam para cima: leitura de cristal mesmo pequeno
	vec3 nw = (INV_VIEW_MATRIX * vec4(n, 0.0)).xyz;
	float facet = clamp(dot(nw, normalize(vec3(0.45, 0.8, 0.4))), 0.0, 1.0);
	vec3 sat = mix(vec3(dot(v_col, vec3(0.3, 0.59, 0.11))), v_col, 1.5);
	vec3 col = max(sat, vec3(0.0)) * mix(0.25, 1.05, facet * facet);
	ALBEDO = col;
	ROUGHNESS = 0.15;
	METALLIC = 0.1;
	SPECULAR = 0.5;
	// brilho na cor do item (não branco): o bloom não lava a cor
	EMISSION = max(sat, vec3(0.0)) * (glow + rim * 0.5 + pow(facet, 8.0) * 0.6) + vec3(1.0) * pow(rim, 4.0) * 0.2;
}
