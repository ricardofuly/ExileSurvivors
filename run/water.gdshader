shader_type spatial;
render_mode blend_mix, cull_back, depth_draw_never, specular_schlick_ggx;
// Água das lagoas. Um quad por lagoa, na altura da lâmina d'água; a forma vem do mapa de água do
// gerador (ground_map.b), então a margem é a mesma do chão.
//   · cor por profundidade (raso translúcido → fundo escuro) e refração do que está embaixo
//   · ondas em duas camadas de ruído + vento, cáusticas no raso, espuma batendo na margem
//   · reflexo do céu pelo ângulo (Fresnel) e brilho do sol nas cristas
//   · o mapa de interação da horda (bend_map) empurra a superfície: quem atravessa deixa rastro

uniform sampler2D ground_map : filter_linear, repeat_disable;
uniform sampler2D bend_map : filter_linear, repeat_disable;
uniform sampler2D noise_tex : filter_linear_mipmap, repeat_enable;
uniform sampler2D screen_tex : hint_screen_texture, filter_linear_mipmap;
uniform sampler2D depth_tex : hint_depth_texture, filter_nearest;
uniform float map_half = 48.0;
uniform vec3 shallow_color : source_color = vec3(0.16, 0.36, 0.34);
uniform vec3 deep_color : source_color = vec3(0.015, 0.07, 0.085);
uniform vec3 sky_color : source_color = vec3(0.55, 0.68, 0.74);
uniform vec3 foam_color : source_color = vec3(0.86, 0.93, 0.9);
uniform vec2 flow = vec2(0.6, 0.35);
uniform float wave_scale = 0.16;
uniform float wave_strength = 0.9;
uniform float refraction = 0.035;
uniform float caustics = 0.55;

varying vec3 wpos;

float luma(vec3 c) { return dot(c, vec3(0.299, 0.587, 0.114)); }

// altura das ondas: duas camadas cruzadas do mesmo ruído
float waves(vec2 p, float t) {
	float a = texture(noise_tex, p * wave_scale + flow * t * 0.035).r;
	float b = texture(noise_tex, p * wave_scale * 1.9 - flow.yx * t * 0.05 + 0.37).r;
	return a * 0.62 + b * 0.38;
}

void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec2 muv = (wpos.xz + map_half) / (2.0 * map_half);
	float wet = texture(ground_map, muv).b;
	if (wet < 0.3) {
		discard;
	}
	float depth = smoothstep(0.35, 1.0, wet);           // 0 na margem, 1 no meio da lagoa
	float t = TIME;

	// normal das ondas (diferenças finitas) + empurrão de quem atravessa
	float e = 0.35;
	float h0 = waves(wpos.xz, t);
	float hx = waves(wpos.xz + vec2(e, 0.0), t);
	float hz = waves(wpos.xz + vec2(0.0, e), t);
	vec2 slope = vec2(h0 - hx, h0 - hz) / e * wave_strength * 0.12;
	vec4 m = texture(bend_map, muv);
	vec2 push = (m.rg * 2.0 - 1.0);
	float stir = clamp(length(push) * 0.9 + m.a * 0.5, 0.0, 1.0);
	// anéis: a parte agitada ondula em círculos que correm para fora
	float ring = sin(length(push) * 22.0 - t * 9.0) * stir;
	slope += push * 0.35 + normalize(push + 1e-4) * ring * 0.14;
	vec3 n = normalize(vec3(slope.x, 1.0, slope.y));
	NORMAL = normalize((VIEW_MATRIX * vec4(n, 0.0)).xyz);

	// refração: o fundo (e as pernas de quem está dentro) tremem sob a água
	vec2 suv = SCREEN_UV + slope * refraction * (0.4 + depth);
	float scene_depth = texture(depth_tex, suv).r;
	vec4 ndc = INV_PROJECTION_MATRIX * vec4(suv * 2.0 - 1.0, scene_depth, 1.0);
	float behind = -ndc.z / ndc.w;
	if (behind < -VERTEX.z) {
		suv = SCREEN_UV;                                   // não refrata o que está na frente da água
	}
	vec3 below = textureLod(screen_tex, suv, 0.0).rgb;

	// cáusticas no raso: bordas finas de duas camadas de ruído animadas
	float c1 = texture(noise_tex, wpos.xz * 0.22 + vec2(t * 0.02, t * 0.015)).r;
	float c2 = texture(noise_tex, wpos.xz * 0.29 - vec2(t * 0.018, -t * 0.022) + 0.5).r;
	float caust = smoothstep(0.93, 0.99, 1.0 - abs(c1 - c2)) * caustics * (1.0 - depth);

	vec3 tint = mix(shallow_color, deep_color, depth);
	// raso: o fundo aparece tingido; fundo: a cor da água domina (degradê forte da margem ao meio)
	vec3 col = mix(below * (shallow_color * 1.7 + 0.3), tint, clamp(0.08 + depth * 0.9, 0.0, 1.0));
	// faixa clara logo depois da margem (água rasa sobre areia)
	col = mix(col, shallow_color * 1.5, (1.0 - smoothstep(0.0, 0.35, depth)) * 0.55);
	col += vec3(0.75, 0.95, 0.9) * caust;

	// céu refletido pelo ângulo de visão
	vec3 v = normalize((INV_VIEW_MATRIX * vec4(VIEW, 0.0)).xyz);
	float fres = pow(1.0 - clamp(dot(n, v), 0.0, 1.0), 4.0);
	// reflexo: o céu entra pelo Fresnel e pelas faces das ondas viradas para a câmera
	float facing = clamp((slope.x - slope.y) * 2.2, 0.0, 1.0);
	col = mix(col, sky_color, clamp(fres * 0.7 + 0.04 + facing * 0.18, 0.0, 0.8));

	// espuma: faixa na margem que vai e volta + espuma onde a água foi agitada
	float edge = 1.0 - smoothstep(0.3, 0.5, wet);
	float fn = texture(noise_tex, wpos.xz * 0.9 + vec2(t * 0.05, 0.0)).r;
	float lap = 0.5 + 0.5 * sin(t * 1.6 + wet * 18.0);
	float foam = smoothstep(0.45, 0.75, edge * (0.6 + 0.6 * lap) + fn * 0.35) * edge;
	// rastro de quem atravessa: espuma fina, só nas cristas da ondulação
	foam = max(foam, smoothstep(0.7, 1.0, stir * (0.45 + fn)) * smoothstep(0.2, 0.9, ring) * 0.55);
	col = mix(col, foam_color, foam * 0.85);

	ALBEDO = col;
	ROUGHNESS = mix(0.04, 0.6, foam);
	METALLIC = 0.0;
	SPECULAR = 0.7;
	// brilhos do sol nas cristas
	// linhas de brilho estilizadas: uma curva de nível das ondas que corre pela superfície
	float band = smoothstep(0.594, 0.6, h0) - smoothstep(0.606, 0.612, h0);
	float lines = band * smoothstep(0.5, 0.72, texture(noise_tex, wpos.xz * 0.1 - t * 0.012).r);
	col = mix(col, vec3(0.9, 0.97, 0.95), lines * 0.38 * (0.3 + depth * 0.7));
	EMISSION = vec3(1.0, 0.97, 0.88) * lines * 0.25 * (1.0 - foam);
	// margem macia (sem serrilhado na borda da lagoa)
	ALPHA = smoothstep(0.3, 0.4, wet) * mix(0.9, 0.97, depth);
}
