shader_type spatial;
render_mode cull_disabled, world_vertex_coords;
// Grama em tufos (MultiMesh). Vento em duas camadas + mapa de interação da simulação:
//   bend_map.rg = para onde deitar   .b = tinta (queimada > 0,5 > congelada)   .a = amassada
// UV.y = altura na lâmina (0 raiz, 1 ponta). A escala Y da instância é a altura do tufo.

uniform vec3 base_color : source_color = vec3(0.05, 0.16, 0.05);
uniform vec3 tip_color : source_color = vec3(0.42, 0.66, 0.2);
uniform vec3 dry_color : source_color = vec3(0.62, 0.6, 0.28);
uniform sampler2D bend_map : filter_linear, repeat_disable;
uniform sampler2D wind_noise : filter_linear_mipmap, repeat_enable;
uniform float map_half = 48.0;
uniform vec2 wind_dir = vec2(0.8, 0.6);
uniform float wind_speed = 0.055;
uniform float wind_strength = 0.42;
uniform float glow = 0.0;

varying float v_h;
varying vec3 v_col;
varying float v_gust;
varying float v_scorch;

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

void vertex() {
	float h = UV.y;
	v_h = h;
	vec3 origin = MODEL_MATRIX[3].xyz;
	float blade_h = length(MODEL_MATRIX[1].xyz);
	vec2 wp = VERTEX.xz;

	// vento: ondas largas que atravessam o campo + tremor fino por lâmina
	float gust = texture(wind_noise, wp * 0.016 - wind_dir * TIME * wind_speed).r;
	float gust2 = texture(wind_noise, wp * 0.05 + vec2(-0.3, 0.7) * TIME * wind_speed * 1.7).r;
	float flutter = texture(wind_noise, wp * 0.23 + vec2(TIME * 0.31, -TIME * 0.27)).r - 0.5;
	float wave = smoothstep(0.35, 0.75, gust * 0.7 + gust2 * 0.3);
	v_gust = wave;
	vec2 sway = wind_dir * (wave - 0.25) * wind_strength + vec2(flutter, -flutter) * 0.16;

	// interação (amostrada na raiz do tufo: o tufo inteiro reage junto)
	vec4 m = textureLod(bend_map, (origin.xz + map_half) / (2.0 * map_half), 0.0);
	vec2 bend = (m.rg * 2.0 - 1.0);
	bend *= 1.9;
	float press = m.a;
	// mola: grama recém-empurrada treme ao voltar
	bend += bend * sin(TIME * 9.0 + hash(origin.xz) * 6.28) * 0.12;

	float k = h * h;
	vec2 off = (sway * (1.0 - press * 0.85) + bend) * k * blade_h;
	float lean = clamp(length(off) / max(blade_h, 0.01), 0.0, 1.3);
	VERTEX.xz += off;
	// deita em vez de esticar: quanto mais inclina, mais baixa fica
	VERTEX.y -= (lean * lean * 0.33 + press * 0.78) * h * blade_h;
	NORMAL = normalize(vec3(off.x * 0.9, 1.0, off.y * 0.9));

	float var1 = hash(floor(origin.xz * 2.5));
	float var2 = hash(origin.xz);
	vec3 tip = mix(tip_color, dry_color, smoothstep(0.55, 1.0, var1) * 0.7);
	vec3 c = mix(base_color, tip, pow(h, 0.8));
	c *= 0.82 + 0.36 * var2;

	float tint = m.b * 2.0 - 1.0;
	float scorch = clamp(tint * 1.3, 0.0, 1.0);
	float frost = clamp(-tint * 1.3, 0.0, 1.0);
	c = mix(c, vec3(0.035, 0.028, 0.022), scorch * 0.92);
	c = mix(c, vec3(0.72, 0.9, 1.0), frost * 0.85);
	v_scorch = scorch;
	v_col = c;
}

void fragment() {
	float ao = mix(0.3, 1.0, smoothstep(0.0, 0.7, v_h));
	// a crista das ondas de vento pega luz
	vec3 c = v_col * ao * (0.88 + 0.3 * v_gust * v_h);
	ALBEDO = c;
	ROUGHNESS = 0.7;
	SPECULAR = 0.2;
	BACKLIGHT = tip_color * 0.35 * v_h;
	// brasas nas pontas enquanto a queimadura é recente + brilho próprio (Abismo)
	float ember = smoothstep(0.75, 1.0, v_scorch) * smoothstep(0.55, 1.0, v_h);
	EMISSION = vec3(1.0, 0.35, 0.05) * ember * 1.6 + tip_color * glow * v_h;
}
