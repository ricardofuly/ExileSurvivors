shader_type spatial;
render_mode cull_disabled, world_vertex_coords, depth_draw_opaque;
// Grama em cartões virados para a câmera (técnica do BinbunGrass: atlas 2×2 de tufos em tons de
// cinza + paleta de cor por ruído no mundo), com o que a grama antiga já fazia no jogo:
//   bend_map.rg = para onde deitar   .b = tinta (queimada > 0,5 > congelada)   .a = amassada
// A malha é um QuadMesh 1×1 com a base em y = 0; a escala da instância dá largura (X) e altura (Y).

#include "res://assets/shaders/grass/dither.gdshaderinc"

uniform sampler2D shape_atlas : source_color, filter_linear_mipmap, repeat_disable;
uniform sampler2D color_gradient : source_color, filter_linear, repeat_disable;
uniform sampler2D wind_noise : filter_linear_mipmap, repeat_enable;
uniform sampler2D bend_map : filter_linear, repeat_disable;
uniform float map_half = 48.0;
uniform vec2 wind_dir = vec2(0.8, 0.6);
uniform float wind_speed = 0.055;
uniform float wind_strength = 0.42;
uniform float glow = 0.0;
uniform vec3 glow_color : source_color = vec3(0.6, 0.3, 1.0);
uniform float alpha_cut = 0.42;
uniform float color_scale = 0.045;

varying float v_h;
varying vec3 v_col;
varying float v_gust;
varying float v_scorch;
varying flat int v_tile;

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

void vertex() {
	vec3 origin = MODEL_MATRIX[3].xyz;
	float w = length(MODEL_MATRIX[0].xyz);
	float hgt = length(MODEL_MATRIX[1].xyz);
	float h = 1.0 - UV.y;                 // 0 na raiz, 1 no topo
	v_h = h;
	v_tile = int(hash(origin.xz * 1.37) * 4.0);

	// cartão: eixo X da câmera na horizontal, de pé na vertical do mundo inclinado para a câmera
	vec3 right = normalize(vec3(INV_VIEW_MATRIX[0].x, 0.0, INV_VIEW_MATRIX[0].z));
	vec3 up = normalize(mix(vec3(0.0, 1.0, 0.0), INV_VIEW_MATRIX[1].xyz, 0.55));

	// vento: ondas largas + tremor fino
	vec2 wp = origin.xz;
	float gust = texture(wind_noise, wp * 0.016 - wind_dir * TIME * wind_speed).r;
	float gust2 = texture(wind_noise, wp * 0.05 + vec2(-0.3, 0.7) * TIME * wind_speed * 1.7).r;
	float flutter = texture(wind_noise, wp * 0.23 + vec2(TIME * 0.31, -TIME * 0.27)).r - 0.5;
	float wave = smoothstep(0.35, 0.75, gust * 0.7 + gust2 * 0.3);
	v_gust = wave;
	vec2 sway = wind_dir * (wave - 0.25) * wind_strength + vec2(flutter, -flutter) * 0.16;

	// interação da simulação (na raiz: o tufo inteiro reage junto)
	vec4 m = textureLod(bend_map, (origin.xz + map_half) / (2.0 * map_half), 0.0);
	vec2 bend = (m.rg * 2.0 - 1.0) * 1.9;
	float press = m.a;
	bend += bend * sin(TIME * 9.0 + hash(origin.xz) * 6.28) * 0.12;

	float k = h * h;
	vec2 off = (sway * (1.0 - press * 0.85) + bend) * k * hgt;
	float lean = clamp(length(off) / max(hgt, 0.01), 0.0, 1.3);
	vec3 pos = origin + right * (UV.x - 0.5) * w + up * h * hgt;
	pos.xz += off;
	pos.y -= (lean * lean * 0.33 + press * 0.7) * h * hgt;
	VERTEX = pos;
	NORMAL = normalize(vec3(off.x * 0.9, 1.0, off.y * 0.9));

	// cor: paleta pelo ruído no mundo (manchas), variação por tufo, queimada/congelada
	float n = texture(wind_noise, origin.xz * color_scale).r;
	n = clamp(n + (hash(origin.xz) - 0.5) * 0.25, 0.0, 1.0);
	vec3 c = texture(color_gradient, vec2(n, 0.5)).rgb;
	float tint = m.b * 2.0 - 1.0;
	float scorch = clamp(tint * 1.3, 0.0, 1.0);
	float frost = clamp(-tint * 1.3, 0.0, 1.0);
	c = mix(c, vec3(0.035, 0.028, 0.022), scorch * 0.92);
	c = mix(c, vec3(0.72, 0.9, 1.0), frost * 0.85);
	v_scorch = scorch;
	v_col = c;
}

vec2 atlas_uv(vec2 uv, int index) {
	float x = float(index % 2);
	float y = float(index / 2);
	return uv * 0.5 + vec2(x, y) * 0.5;
}

void fragment() {
	float shape = texture(shape_atlas, atlas_uv(UV, v_tile)).r;
	// recorte com dither (sem ordenação de transparência: barato com milhares de cartões)
	float a = clamp((shape - alpha_cut * 0.5) / max(alpha_cut, 0.01), 0.0, 1.0);
	if (a < bayer4(FRAGCOORD.xy) + 0.02) {
		discard;
	}
	float ao = mix(0.45, 1.0, smoothstep(0.0, 0.75, v_h));
	vec3 c = v_col * ao * (0.88 + 0.28 * v_gust * v_h) * (0.75 + 0.35 * shape);
	ALBEDO = c;
	ROUGHNESS = 0.8;
	SPECULAR = 0.15;
	BACKLIGHT = v_col * 0.3 * v_h;
	float ember = smoothstep(0.75, 1.0, v_scorch) * smoothstep(0.55, 1.0, v_h);
	EMISSION = vec3(1.0, 0.35, 0.05) * ember * 1.6 + glow_color * glow * v_h * shape;
}
