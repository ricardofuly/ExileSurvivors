shader_type canvas_item;
// Frasco que enche: TEXTURE = ícone VAZIO, full_tex = mesmo frasco CHEIO (mesmo enquadramento).
// Abaixo da linha do líquido mostra o cheio; acima, o vidro vazio. A faixa do líquido no ícone
// (y_top..y_bottom, em UV) vem de ui/flask_gauge.gd, que compara as duas imagens.
uniform sampler2D full_tex : filter_linear;
uniform float fill : hint_range(0.0, 1.0) = 1.0;     // cargas cheias / máximo
uniform float partial : hint_range(0.0, 1.0) = 1.0;  // + a carga que está recarregando (fantasma)
uniform float y_top = 0.3;
uniform float y_bottom = 0.9;
uniform int ticks = 0;                                // divisões entre cargas (0 = nenhuma)
uniform float glow = 0.0;                             // pulso (frasco em uso)
uniform float dim = 0.0;                              // indisponível (cinza)
uniform vec4 surface : source_color = vec4(1.0, 0.95, 0.85, 1.0);

void fragment() {
	vec4 e = texture(TEXTURE, UV);
	vec4 f = texture(full_tex, UV);
	// só a área do líquido muda; vidro, tampa, rótulo e contorno ficam iguais nas duas imagens
	float liquid = step(0.06, distance(f.rgb, e.rgb)) * step(0.5, f.a);
	float span = y_bottom - y_top;
	float moving = step(0.001, fill) * (1.0 - step(0.999, fill));
	float wave = sin(UV.x * 22.0 + TIME * 3.2) * 0.008 * moving;
	float lvl = y_bottom - span * fill + wave;
	float plvl = y_bottom - span * partial + wave;
	vec4 c = e;
	if (UV.y >= lvl) {
		c = f;
		c.rgb += f.rgb * glow * (0.35 + 0.25 * sin(TIME * 7.0)) * liquid;
	} else if (UV.y >= plvl) {
		c = mix(e, vec4(f.rgb * 0.75, f.a), 0.45 + 0.1 * sin(TIME * 4.0));
	}
	// linha da superfície
	float surf = (1.0 - smoothstep(0.0, 0.014, abs(UV.y - lvl))) * moving * liquid;
	c.rgb = mix(c.rgb, surface.rgb, surf * 0.75);
	// marcas entre as cargas
	if (ticks > 1) {
		for (int k = 1; k < ticks; k++) {
			float ty = y_bottom - span * float(k) / float(ticks);
			float tk = 1.0 - smoothstep(0.004, 0.009, abs(UV.y - ty));
			c.rgb *= 1.0 - tk * 0.45 * liquid;
		}
	}
	float g = dot(c.rgb, vec3(0.299, 0.587, 0.114));
	c.rgb = mix(c.rgb, vec3(g * 0.6), dim);
	COLOR = c * COLOR;
}
