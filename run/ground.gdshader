shader_type spatial;
// Chão procedural: mistura solo, terra sob a grama, estrada, piso de pedra, água e vazio a partir dos
// mapas do gerador (run/level_gen.gd), e recebe as marcas de queimado/gelo do mapa de interação.

uniform sampler2D ground_map : filter_linear, repeat_disable;    // R estrada, G grama, B água, A piso de pedra
uniform sampler2D ground_map2 : filter_linear, repeat_disable;   // R vazio
uniform sampler2D bend_map : filter_linear, repeat_disable;
uniform sampler2D detail : filter_linear_mipmap, repeat_enable;
uniform vec3 soil : source_color = vec3(0.23, 0.2, 0.16);
uniform vec3 grass_ground : source_color = vec3(0.1, 0.2, 0.08);
uniform vec3 path_col : source_color = vec3(0.34, 0.28, 0.2);
uniform vec3 stone : source_color = vec3(0.3, 0.3, 0.33);
uniform vec3 water : source_color = vec3(0.04, 0.1, 0.11);
uniform vec3 void_col : source_color = vec3(0.01, 0.0, 0.03);
uniform float map_half = 48.0;
uniform float tile = 2.0;

varying vec3 wp;

void vertex() {
	wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec2 uv = (wp.xz + map_half) / (2.0 * map_half);
	float inside = step(abs(wp.x), map_half) * step(abs(wp.z), map_half);
	vec4 m = texture(ground_map, clamp(uv, 0.0, 1.0));
	float vd = texture(ground_map2, clamp(uv, 0.0, 1.0)).r;
	float d1 = texture(detail, wp.xz * 0.045).r;
	float d2 = texture(detail, wp.xz * 0.27 + 0.37).r;
	float d3 = texture(detail, wp.xz * 0.9).r;

	vec3 c = soil * (0.72 + 0.5 * d1) * (0.9 + 0.2 * d3);
	// terra escura sob a grama
	float g = smoothstep(0.12, 0.55, m.g + (d2 - 0.5) * 0.35);
	c = mix(c, grass_ground * (0.7 + 0.6 * d2), g);
	// estrada de terra batida, com borda irregular
	float p = smoothstep(0.28, 0.62, m.r + (d2 - 0.5) * 0.45);
	c = mix(c, path_col * (0.75 + 0.45 * d1) * (0.9 + 0.2 * d3), p);
	// piso de pedra: lajes com juntas e desgaste
	float st = smoothstep(0.3, 0.6, m.a + (d2 - 0.5) * 0.3) * (1.0 - p * 0.6);
	vec2 tg = abs(fract(wp.xz / tile + vec2(0.0, floor(wp.x / tile) * 0.5)) - 0.5);
	float joint = smoothstep(0.455, 0.5, max(tg.x, tg.y));
	float slab = 0.82 + 0.3 * fract(sin(dot(floor(wp.xz / tile), vec2(12.9898, 78.233))) * 43758.5453);
	c = mix(c, stone * slab * (0.8 + 0.3 * d2) * (1.0 - 0.45 * joint), st);
	// leito da lagoa (a água em si é run/water.gdshader, por cima): lama que escurece com a fundura
	float w = smoothstep(0.3, 0.6, m.b);
	float deep = smoothstep(0.5, 1.0, m.b);
	vec3 bed = mix(soil * 0.62 * (0.8 + 0.4 * d2), water * 0.8, deep);
	c = mix(c, bed, w);
	float rough = mix(0.95, 0.6, w);
	// marcas dos ataques
	float tint = texture(bend_map, clamp(uv, 0.0, 1.0)).b * 2.0 - 1.0;
	float scorch = clamp(tint * 1.25, 0.0, 1.0) * inside;
	float frost = clamp(-tint * 1.25, 0.0, 1.0) * inside;
	c = mix(c, vec3(0.025, 0.02, 0.018), scorch * 0.8 * (1.0 - w));
	c = mix(c, vec3(0.75, 0.88, 1.0), frost * 0.32);
	rough = mix(rough, 0.25, frost * 0.6);
	// vazio (Abismo) e fora da arena
	c = mix(c, void_col, smoothstep(0.45, 0.8, vd));
	c = mix(c * 0.2, c, inside);

	ALBEDO = c;
	ROUGHNESS = rough;
	SPECULAR = mix(0.25, 0.4, w);
	EMISSION = vec3(1.0, 0.3, 0.04) * smoothstep(0.8, 1.0, scorch) * 0.5;
}
