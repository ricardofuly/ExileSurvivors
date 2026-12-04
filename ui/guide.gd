extends RefCounted
## Guia interno (GDD §15.3) — acessível com F1 em qualquer tela, inclusive com a árvore pausada.
## Uso: load("res://ui/guide.gd").build_overlay(on_close) -> Control (adicione como filho de um Control/CanvasLayer).

const PANEL_SIZE := Vector2(1060, 780)

## Seções do guia: [título, BBCode].
static func sections() -> Array:
	var a: String = UIKit.hex(UIKit.ACCENT)
	var d: String = UIKit.hex(UIKit.TEXT_DIM)
	var g: String = UIKit.hex(UIKit.GOOD)
	var b: String = UIKit.hex(UIKit.BAD)
	var out: Array = []
	out.append(["Controles", "\n".join([
		"[b]W A S D[/b] — mover (as skills disparam sozinhas; a mira é automática, conforme a gema)",
		"[b]Espaço[/b] — esquiva: rolamento com invulnerabilidade curta (0,25 s), recarga de ~3 s",
		"[b]Q[/b] — Frasco de Vida: cura rápida, 3 cargas, recarrega com abates",
		"[b]E[/b] — Frasco utilitário: efeito temporário",
		"[b]Esc[/b] — pausa",
		"[b]F1[/b] — abre/fecha este guia (funciona até na tela de level-up)",
		"[b]F3[/b] — overlay de debug (FPS, inimigos vivos, DPS)",
		"[b]F4[/b] — acelera o tempo (para testar)",
		"[b]Controle na run[/b] — analógico esquerdo ou direcional para mover. A / ✕ para esquivar, LB / L1 e RB / R1 para os frascos, Menu / Options para pausar, View / Create para o guia.",
		"[b]Controle nos menus[/b] — direcional para navegar, A / ✕ para confirmar e B / ○ para voltar. LB / L1 e RB / R1 trocam a aba do hub.",
		"[b]Cursor do controle[/b] — mova um analógico. Segure A / ✕ para arrastar, use X / □ para ações secundárias e os gatilhos para rolar ou aplicar zoom.",
		"[color=%s]No hub: na Árvore Passiva, arraste para mover, scroll para zoom, clique para alocar e clique direito para reembolsar.[/color]" % d,
	])])
	out.append(["Linha do tempo de uma run", "\n".join([
		"[b]0:00[/b]  Você nasce no centro da arena com as skills equipadas já ativas.",
		"[b]0:30[/b]  Primeiro level-up: escolha 1 carta.",
		"[b]1:30[/b]  Primeiro [b]Evento[/b] (Cerco, Estouro, Chuva de Dardos, Emboscada, Pacto, Maré) — depois ~1 a cada 90 s.",
		"[b]3:00[/b]  Primeiros [b]Raros[/b]: elites com 1–3 afixos, soltam o melhor loot.",
		"[color=%s][b]5:00[/b]  Baú de Altar:[/color] escolha 1 de 3 Boons grandes." % a,
		"[b]7:00[/b]  Evento “Cerco”: atiradores e caçadores.",
		"[b]9:00[/b]  Aviso “O Guardião desperta”: a arena fecha um pouco.",
		"[color=%s][b]10:00[/b]  Chefe do mapa.[/color] Ao morrer: [b]Baú de Relíquia[/b] (evolução) + portal de saída." % a,
		"[b]12:00[/b]  Se o chefe ainda vive, começa o [b]Anoitecer[/b]: o dano global cresce até o fim (não dá para enrolar).",
		"",
		"[b]Sair pelo portal[/b] sela tudo que você pegou. [b]Morrer antes do chefe[/b] falha a run: você mantém moedas, XP e itens coletados, mas perde a Chave do mapa.",
	])])
	out.append(["Dano: Aumentado vs. Mais", "\n".join([
		"[code]Dano = (Base da gema × nível + Dano Adicionado)[/code]",
		"[code]     × (1 + soma de todo “Aumentado”)[/code]   [color=%s]← tudo somado num único bolo[/color]" % d,
		"[code]     × (1 + Mais₁) × (1 + Mais₂) × …[/code]     [color=%s]← cada “Mais” multiplica separado[/color]" % d,
		"[code]     × (Crítico? Multiplicador : 1)[/code]     [color=%s]← base: 5%% de chance, 150%% de multiplicador[/color]" % d,
		"",
		"• [b]Aumentado[/b] (ex.: “+25% Dano de Fogo”) é aditivo: dois de +25% dão +50%. Rende menos quanto mais você já tem.",
		"• [color=%s][b]Mais[/b][/color] (ex.: “45%% Mais dano”) é multiplicativo e sempre vale o valor cheio. “Menos” é o mesmo, para baixo." % a,
		"• Exemplo: base 10, +100% Aumentado, 45% Mais e 22% Menos → 10 × 2,0 × 1,45 × 0,78 = [b]22,6[/b].",
		"• Cada nível de gema na run dá +22% do dano base; “Dano Adicionado” entra antes dos multiplicadores, então escala com tudo.",
		"• [b]Ciclo[/b]: cada suporte multiplica o tempo de recarga da skill. Mais efeitos = skill mais lenta. “Recuperação de Ciclo” acelera (teto de 60%).",
	])])
	out.append(["Defesa", "\n".join([
		"• [b]Vida[/b]: acabou, morreu. [b]Escudo de Energia[/b] absorve antes da Vida e recarrega após alguns segundos sem levar dano.",
		"• [b]Armadura[/b] reduz dano físico (rende menos contra golpes grandes). [b]Esquiva[/b] é a chance de ignorar um acerto (teto 60%).",
		"• [b]Resistências[/b] a Fogo/Gelo/Raio/Caos têm teto de 75%; mods de mapa podem reduzi-las.",
		"• Nenhum ataque tira mais de 60%% da Vida sem avisar: [color=%s]marca no chão = saia de cima[/color]." % b,
	])])
	out.append(["Ailments", "\n".join([
		"• [color=%s][b]Queimadura[/b][/color] (dano de Fogo): dano ao longo do tempo." % UIKit.hex(DB.DMG_COLORS.fire),
		"• [color=%s][b]Lentidão / Congelamento[/b][/color] (dano de Gelo): lentifica; acumulando, congela." % UIKit.hex(DB.DMG_COLORS.cold),
		"• [color=%s][b]Choque[/b][/color] (dano de Raio): o alvo recebe mais dano de todas as fontes." % UIKit.hex(DB.DMG_COLORS.lightning),
		"• [color=%s][b]Sangramento[/b][/color] (dano Físico): dano ao longo do tempo, maior se o alvo estiver se movendo." % UIKit.hex(DB.DMG_COLORS.phys),
		"“Chance de Ailment” aumenta a frequência; “Dano ao Longo do Tempo” aumenta Queimadura e Sangramento.",
	])])
	out.append(["Gemas, suportes e como evoluir uma skill", "\n".join([
		"• Você entra na run com até [b]4 skills[/b]; cada gema ativa tem [b]2–5 sockets[/b] de suporte (aba Gemas).",
		"• Um suporte só entra se a gema tiver uma das etiquetas dele (ex.: Perfuração só em Projétil), e só 1 cópia por skill.",
		"• Gemas pedem [b]atributo[/b] (Força/Destreza/Inteligência) e Auras reservam [b]Espírito[/b].",
		"• [b]Gemas Brutas[/b] e [b]Suportes Brutos[/b] caem nas runs: grave-os no hub e escolha o que viram.",
		"",
		"[color=%s][b]Evolução[/b][/color] — os três requisitos:" % a,
		"  1. a gema ativa no [b]nível 8[/b] da run (cartas “Nível de Gema”);",
		"  2. os [b]2 suportes da receita[/b] encaixados nela;",
		"  3. abrir o [b]Baú de Relíquia[/b] (chefe de 10:00).",
		"A skill evoluída absorve os 2 suportes e libera os sockets. Receitas não descobertas aparecem como “???” com uma dica (aba Gemas e Codex).",
	])])
	out.append(["Level-up: cartas", "\n".join([
		"Cada nível da run pausa o jogo e oferece [b]3 cartas[/b] (4 com Sorte):",
		"• [b]Nível de Gema[/b] — sobe uma skill equipada (até 8). Os níveis 3, 5 e 7 destravam marcos.",
		"• [b]Nova Skill[/b] — uma gema da sua [b]Bolsa de Gemas[/b] entra num slot livre.",
		"• [b]Fragmento de Suporte[/b] — suporte temporário, só nesta run.",
		"• [b]Boon[/b] — passivo da run, com níveis.  • [b]Consumível[/b] — cura, ímã de XP etc.",
		"",
		"[color=%s][b]Reroll[/b][/color] (2 por run): troca as cartas.   [color=%s][b]Banir[/b][/color] (2 por run): remove uma carta do resto da run.   [color=%s][b]Pular[/b][/color]: não pega nada e ganha um bônus de XP." % [g, b, d],
		"De onde vêm as cartas: 60% do seu loadout, 30% da [b]Afinidade[/b] (aglomerados alocados na Árvore Passiva), 10% coringa.",
	])])
	out.append(["Maldição e Prolongamento", "\n".join([
		"[b]Maldição[/b] (0–5, escolhida no Atlas antes da run) — por nível:",
		"  [color=%s]inimigos +12%% Vida, +6%% Velocidade, +8%% Dano[/color]  ·  [color=%s]loot +15%% Quantidade e +15%% Raridade[/color]." % [b, g],
		"",
		"[b]Prolongamento (“Descer mais fundo”)[/b] — depois do chefe você pode ficar em vez de sair:",
		"• a Maldição sobe sozinha, ~10% por minuto;",
		"• o loot coletado no prolongamento é [b]não selado[/b]: se morrer, perde só ele;",
		"• sair pelo portal sela tudo.",
	])])
	out.append(["Entre as runs", "\n".join([
		"• [b]Árvore Passiva[/b]: 1 ponto por nível de personagem + 1 por vitória (até 12). Reembolso grátis até o nível 20; depois, 1 Lágrima de Arrependimento por nó.",
		"• [b]Ascendência[/b]: liberada ao derrotar um chefe; cada chefe dá 1 ponto (máx. 4).",
		"• [b]Atlas[/b]: cada run gasta uma Chave de Mapa. Use moedas para dar mods à Chave (mais risco, mais loot) e funda 3 do mesmo Tier para subir de Tier. Sem Chaves, o Cartógrafo vende uma T1.",
		"• [b]Boneco de Treino[/b] (topo do hub): teste o DPS do loadout sem gastar Chave.",
	])])
	return out

static func bbcode() -> String:
	var parts: PackedStringArray = []
	for s in sections():
		parts.append("[font_size=20][color=%s][b]%s[/b][/color][/font_size]\n%s" % [UIKit.hex(UIKit.ACCENT), s[0], s[1]])
	return "\n\n".join(parts)

## Overlay de tela cheia com o guia. `on_close` é chamado pelo botão Fechar (quem abriu remove o overlay).
static func build_overlay(on_close: Callable) -> Control:
	var root := Control.new()
	root.name = "GuideOverlay"
	root.process_mode = Node.PROCESS_MODE_ALWAYS
	root.theme = UIKit.make_theme()
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_STOP
	root.add_to_group(Gamepad.OVERLAY_GROUP)
	root.set_meta("gamepad_guide", true)
	root.z_index = 50

	var dim := ColorRect.new()
	dim.color = Color(0, 0, 0, 0.78)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	dim.mouse_filter = Control.MOUSE_FILTER_STOP
	root.add_child(dim)

	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(center)

	var panel := UIKit.panel(UIKit.PANEL, UIKit.ACCENT)
	panel.custom_minimum_size = PANEL_SIZE
	center.add_child(panel)
	var v := UIKit.vbox(8)
	panel.add_child(v)

	var head := UIKit.hbox(10)
	v.add_child(head)
	var title := UIKit.label("GUIA DO EXILADO", 22, UIKit.ACCENT)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(title)
	head.add_child(UIKit.label("F1 abre e fecha", 13, UIKit.TEXT_DIM))
	var close := UIKit.button("Fechar", Callable(), 120)
	close.pressed.connect(func():
		if on_close.is_valid():
			on_close.call())
	head.add_child(close)
	v.add_child(HSeparator.new())

	var body := UIKit.rich(bbcode())
	body.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	body.custom_minimum_size.x = PANEL_SIZE.x - 60.0
	var sc := UIKit.scroll(body)
	sc.custom_minimum_size.y = PANEL_SIZE.y - 90.0
	v.add_child(sc)
	return root
