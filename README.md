# Exile Survivors — protótipo

Protótipo jogável do GDD (`GDD_ExileSurvivors.md`) em **Godot 4.7 (.NET)**. Personagens e VFX vêm dos pacotes em `assets/`; a UI é de protótipo, feita para validar o loop **hub (build) → run de 12 min → loot → craft → run**.

## Build para Windows

Baixe o ZIP da [versão de teste](https://github.com/ricardofuly/ExileSurvivors/releases), extraia todo o conteúdo e abra `Exile Survivors.exe`. A pasta `data_ExileSurvivors_windows_x86_64` deve ficar ao lado do executável. O runtime .NET está no pacote.

## Como rodar a partir do código

Para reproduzir a exportação completa, restaure os assets da sua cópia licenciada nos caminhos originais antes de importar o projeto. A lista de caminhos está em [Assets de terceiros](ASSETS.md). As instruções abaixo pressupõem que os arquivos foram restaurados.

1. Abra a pasta no editor **Godot 4.7.x .NET (mono)** e aperte F5 (o editor compila o C# sozinho), ou:
2. Pela linha de comando:

```bash
dotnet build ExileSurvivors.csproj
```

```bash
"F:/Dev/Godot_v4.7.2/Godot_v4.7.2-stable_mono_win64.exe" --path .
```

## Controles (run)

WASD mover · Espaço esquiva · Q frasco de vida · E frasco utilitário · roda do mouse zoom · 1–4 escolher carta · Esc pausa · F1 guia · F3 overlay de debug · F4 velocidade ×1/×2/×4.

### Gamepad

| Ação | Xbox | PlayStation | Genérico |
| --- | --- | --- | --- |
| Mover na partida | Analógico esquerdo ou direcional | Analógico esquerdo ou direcional | Analógico esquerdo ou direcional |
| Esquivar / confirmar nos menus | A | ✕ | Botão de baixo |
| Usar frasco de vida / aba anterior no hub | LB | L1 | Ombro esquerdo |
| Usar frasco utilitário / próxima aba no hub | RB | R1 | Ombro direito |
| Pausar | Menu | Options | Start |
| Abrir o guia | View | Share / Create | Select |
| Voltar nos menus | B | ○ | Botão direito |
| Ação secundária no cursor | X | □ | Botão esquerdo |

Use o direcional para navegar pelos botões e escolher cartas. Mova um analógico no menu para usar o cursor, segure o botão de confirmar para arrastar e use os gatilhos para rolar listas ou dar zoom na árvore passiva.
Na partida, os gatilhos ajustam o zoom da câmera. No treino, pressione o analógico direito (R3) para navegar pelos botões do boneco.

No Windows, o Godot usa os mapeamentos SDL para reconhecer controles. Para um modelo genérico sem mapeamento, adicione uma linha de mapeamento SDL ao arquivo `gamepad_mappings.txt` na pasta de dados do jogo (`%APPDATA%/Godot/app_userdata/Exile Survivors`) e reinicie o jogo. O arquivo pode conter um mapeamento por linha.

## O que está implementado

| GDD | Protótipo |
|---|---|
| §4 Run | Linha do tempo de 12 min: eventos a cada ~90 s, Raros aos 3:00, Altar aos 5:00, Cerco aos 7:00, aviso aos 9:00, Chefe aos 10:00, Anoitecer aos 12:00, portal de saída e Prolongamento (loot não selado) |
| §6 Combate | Dano Aumentado × Mais × crítico, 5 tipos de dano, 4 ailments, Vida/Escudo/Armadura/Esquiva/Resistências, esquiva com i-frames, 2 frascos |
| §7 Skills | 36 gemas ativas (12 por atributo, lista no Apêndice D do GDD), 46 suportes, 12 evoluções (nível 8 + 2 suportes + Relíquia). As 22 gemas novas ficam em `run/gems2.gd` |
| §8 Personagem | 3 classes, 6 ascendências, árvore passiva de 149 nós com 4 keystones e Afinidade |
| §9 Itens | 30 bases, 63 afixos T5–T1, 10 únicos, 11 moedas de crafting, Selo, Bancada do Artesão, mercador |
| §10 Cartas | 3 cartas (60% loadout / 30% afinidade / 10% coringa), Reroll, Banir, Pular, Boons 1–5, Boons do Altar, Maldição 0–5 |
| §11 Inimigos | 7 arquétipos, 10 afixos de Raro, 6 eventos, chefe com 3 fases e ataques telegrafados |
| §12 Atlas | Chaves Tier 1–10, 5 biomas, 16 mods de mapa, craft/fusão de Chaves, Cartógrafo |
| §16 Técnica | Horda fora da árvore de cenas: SoA + spatial hash + flow field + MultiMesh, em C# (`sim/HordeSim.cs`); arenas procedurais por semente |

## Primeiras runs, objetivos e áudio (P0)

- **Runs guiadas** (`GameState.is_guided`, 3 primeiras runs de mapa de cada personagem): dica de objetivo no início, **evolução de prova** na Relíquia (a skill de nível mais alto que tem evolução evolui mesmo sem a receita, com aviso da receita real) e a **Chave volta** ao morrer.
- **Cartas**: até o nível 12 a carta de Nível de Gema pesa 2,6× (1,5× até o 24); a partir do nível 5, com uma skill só, uma das cartas é sempre **Nova Skill** (da Bolsa).
- **Curva**: dano dos inimigos sobe mais devagar nos primeiros 5 min e alcança a mesma força aos 10:00; Atirador 9→7 e Explosivo 22→16 de dano. Com o bot (personagem recém-criado, T1), 5 de 6 runs chegam ao chefe (antes: 1 de 3 perto dos 10:00).
- **Fim de run**: cartão **Próximos objetivos** (`GameState.next_goals`) com até 3 metas concretas (pontos de árvore, receita de evolução que falta, Gema Bruta, itens novos, chefe/tier) e um atalho para a aba que resolve.
- **Áudio** (`ui/sound.gd`, autoload `Sound`): efeitos de combate e do hub do *Free Sounds Pack* com limite por segundo e variação de tom; coleta de XP com tom que sobe em sequência; ambiente em loop por bioma; **trilha adaptativa** com o *Eternity Pack* de DavidKBD (`assets/sounds/music`, faixas em loop): menu, hub, uma faixa por bioma que começa abafada (passa-baixas) e abre conforme a horda cresce, e crossfade para a faixa do chefe; sem os arquivos, cai em tambores sintetizados; silêncio dramático no chefe e na evolução. Interface com o *Cozy UI SFX* (os sons sintetizados ficam de reserva).

## Metas longas e chefes (P1)

- **Desafios** (`core/meta.gd`, Codex → Desafios): 18 desafios (vencer chefes de cada bioma, descobrir evoluções, abates, Tier alto, vencer com as 3 classes, Maldição, prolongar, diárias, chefe final). Cada um libera **variedade, não poder**: uma gema que passa a poder ser gravada com a Gema Bruta (12 gemas começam trancadas) ou uma cor de manto/detalhes na criação de personagem. A tela de fim de run mostra os concluídos e o mais próximo vira um dos "Próximos objetivos".
- **5 chefes distintos** (`run/director.gd`, `BOSS_KITS`): cada chefe de bioma tem 2 ataques próprios além do golpe e da invocação — Guardião das Ruínas (colunas em faixas com uma brecha, onda de choque em anéis), Mãe do Lodo (trilha de poças tóxicas, ninhadas de explosivos), Arquivista Morto (espiral de projéteis, selo de runas com uma saída), Vigia das Cinzas (investida tripla, chuva de brasas), O Sem-Rosto (salto sombrio para trás do jogador, fendas em estrela).
- **Impacto dos ataques** (`run/hazards.gd`, `impact` / `line_impact`): cada área de ataque explode com o efeito do elemento (Físico: explosão de chão e poeira; Fogo: erupção de lava; Gelo: círculo de gelo; Raio: raio do céu; Caos: raio do vazio e impacto roxo) e as faixas (investidas, colunas, fendas) explodem ao longo do caminho, com tremor de câmera.
- **O chefe quebra o cenário** (`Director.smash_props` → `Arena.smash`): árvores e pedras em que ele encosta caem (lascas, poeira, tremor) e a colisão delas some para o jogador e a horda; as investidas atravessam o bosque quebrando tudo no caminho. Não dá para prender o chefe atrás de árvores e matá-lo de longe.
- **Troféus e chefe final**: o Atlas mostra o maior Tier vencido em cada bioma. Vencer chefes de 4 biomas diferentes no Tier 2+ junta os fragmentos do **Trono Cinzento** (Tier 5, chega aos 3:00, vida ×2,5, usa os ataques de todos os chefes).
- **Run diária** (Atlas): mesmo bioma, 2 mods, Tier 2, Maldição 1 e semente para todos no dia, sem gastar Chave; pontos = abates + 5×segundos + 3.000 pelo chefe; recorde do dia e dias seguidos.
- Testes do bot: `--bossat=SEG` (chefe mais cedo), `--godmode` (jogador invulnerável sem mexer nas skills), `--pinnacle` (chefe final); com o bot, cada ataque usado é impresso como `BOSS_ATK`.

## Conteúdo do mapa, dica de receita e métricas (P2)

- **Santuários** (`run/run.gd`, `SHRINES`): 3 por run (1:10, 3:50, 6:40), longe do jogador. Passar por cima dá uma bênção temporária: Fúria (+50% dano), Celeridade (+30% movimento e ciclo), Ímã (puxa todo o XP + ímã enorme), Proteção (+80 Armadura e regeneração) ou Fortuna (+60% quantidade e raridade de loot, 45 s).
- **Baús guardados**: 2 por run (2:30 e 7:30), cada um protegido por um Raro com escolta; só abrem quando o guardião morre e soltam 2–3 itens Mágicos+, moedas e às vezes uma Chave.
- **Dica de receita nas cartas** (`run/cards.gd`, `run/hud.gd`): fragmentos de suporte da receita de evolução da skill entram primeiro entre as opções, com o texto "★ COMPLETA A RECEITA de X" (ou "Receita de X (1/2)") e moldura dourada; a carta de gema que leva ao nível 8 com a receita montada também fica dourada.
- **Métricas locais** (`core/metrics.gd`): cada run de mapa grava uma linha em `user://metrics.jsonl` (classe, bioma, Tier, tempo, morte, nível, cartas oferecidas/escolhidas, skills, evoluções); nada sai da máquina. Lotes do bot com `--metrics` vão para `user://metrics_bot.jsonl`. Resumo:

| Comando | O que faz |
|---|---|
| `"$GODOT" --headless --path . res://tools/metrics_report.tscn` | Resumo das suas runs: vitórias, tempo de morte (mediana e faixas), por classe e bioma, escolha por tipo de carta e por gema, evoluções |
| `"$GODOT" --headless --path . -- --autorun --class=ID --until=760 --metrics` | Uma run do bot que entra no relatório do bot (`metrics_report.tscn -- --bot`) |

## Níveis procedurais e grama interativa

**Gerador** (`run/level_gen.gd`): cada bioma combina várias técnicas sobre a grade de 48×48 células (2 m), para formas orgânicas em vez de blocos alinhados. Mesma semente = mesmo mapa (`--seed=N`; o embaralhamento também usa a semente).

| Técnica | Para quê |
|---|---|
| Ruído fBm com *domain warp* | Contornos irregulares de bosques, afloramentos, cristas e da ilha do Abismo |
| Autômato celular | Arredonda manchas e apaga blocos soltos; nas Catacumbas, as próprias cavernas |
| Amostragem de Poisson | Espaçamento natural de salas, clareiras, lagoas, mesas, colunas e cristais |
| Caminho por agente (*drunkard walk* guiado) | Trilhas sinuosas do centro até ruínas e clareiras |
| Bolhas de raio deformado | Clareiras para a horda, mesas de pedra; lagoas com satélites sobrepostos (margem irregular) |
| Validação | Espaço livre mínimo (abre clareiras onde está fechado), centro livre, flood fill + corredores |

| Bioma | Layout |
|---|---|
| Ruínas | Bosques e afloramentos orgânicos, 8–11 salas em ruína em pontos de Poisson tomadas pelo mato (piso desgastado), poucos muros soltos, clareiras e trilhas |
| Pântano | Bosques densos suavizados, lagoas de margem irregular nas partes baixas, clareiras e trilhas |
| Catacumbas | Autômato celular sobre ruído distorcido (cavernas largas), salões com grupos de colunas |
| Deserto | Cristas de pedra (ruído *ridged* distorcido), mesas em bolha, rochas deslocadas e de tamanhos variados |
| Abismo | Ilha de borda irregular, fendas sinuosas, aglomerados de cristal |

**Prévia do mapa no Atlas** (`hub/map_scene_preview.gd`, design "Hub: Atlas"): o centro da tela é o próprio mapa da Chave em 3D, de fundo, com o texto por cima num degradê. Cada Chave guarda uma semente (criada na primeira vez que aparece) e a run usa essa semente, então a prévia é exatamente o mapa que você vai jogar. A arena é montada num SubViewport (modo natural, luz e névoa do bioma, câmera inclinada mirando a parte mais interessante) e renderizada uma vez só. `hub/map_preview.gd` gera também um minimapa 2D do mesmo mapa (numa thread, com cache).

**Interagíveis com espaço** (`Arena.clear_area`): ao surgir um baú, altar, santuário, Relíquia ou portal, as árvores, rochas, paredes e enfeites que ocupam o círculo somem e as células bloqueadas são liberadas (a horda recalcula o caminho com `HordeSim.SetBlocked`). Nada fica atravessado no objeto e o jogador sempre alcança. Prévia: `tools/env_preview.tscn -- --loot` (coloca os interagíveis de propósito no mato) e `-- --overview` (mapa inteiro de cima).

O centro fica sempre livre e toda área livre é ligada ao centro (corredores são abertos quando preciso). A saída alimenta a colisão do jogador, o flow field da horda, os props (MultiMesh) e os mapas do chão (estrada, grama, água, pedra, vazio).

**Ambiente** (`run/arena.gd`): árvores, pedras e enfeites usam os modelos do **Stylized Nature MegaKit** (`assets/environment/…/glTF`; as pastas FBX/OBJ repetidas têm `.gdignore`). Cada bioma tem seus modelos e uma tinta (pântano mais escuro, deserto seco, abismo roxo, pedras na cor do bioma e com a textura de deserto no Deserto). O gerador também devolve `decor`: flores, trevos, samambaias e arbustos encostados em árvores/paredes, cogumelos na margem da água e perto de árvores, pedrinhas e lajes no caminho e no piso de pedra — nunca em célula bloqueada, na água, no vazio ou no centro. Tudo em MultiMesh por bloco de 16 m (recorte por câmera); enfeites sem sombra. Sem o kit, volta aos primitivos. `--nodecor` desliga os enfeites.

**Água** (`run/water.gdshader`): um quad por lagoa na altura da lâmina d'água (pés de quem atravessa ficam submersos); a forma vem do mapa de água do gerador. Degradê do raso (fundo visível e refratado) ao fundo escuro, faixa clara na margem, espuma rendada batendo na borda, cáusticas, reflexo do céu por Fresnel e linhas de brilho estilizadas correndo pela superfície. O mapa de interação da horda empurra a água: quem atravessa deixa ondulação e espuma. Cores por bioma em `WATER` (`run/arena.gd`); o chão debaixo vira leito de lama. Prévia sem run: `"$GODOT" --path . res://tools/env_preview.tscn -- --out=PASTA [--biome=pantano] [--natural]`.

**Loot e interagíveis** (`run/loot_visuals.gd`): sem caixas sem textura. Coletáveis (XP, moedas, itens) viram cristais facetados que giram e brilham na cor do item (`run/pickup_gem.gdshader`, trocando só a malha do MultiMesh do HordeSim); feixes de loot raro e as marcas dos interagíveis viram colunas de luz macias (`run/light_shaft.gdshader`). Relíquia = baú com textura (`assets/props/chest.gltf`, do pacote chest-looting-vfx); Altar = pedestal de rocha do kit com um cristal flutuando; Portal = anel de pedras do kit com o portal arcano do Emberset. Prévia: `tools/env_preview.tscn -- --loot`.

**Grama** (`run/grass_card.gdshader`, montada em `run/arena.gd`): cartões virados para a câmera com o atlas de tufos do **BinbunGrass** (copiado para `assets/shaders/grass/`) e a cor vinda de uma paleta por bioma amostrada por ruído no mundo; ~25–35 mil cartões em chunks de 8 m, vento em duas camadas, recorte com dither (sem ordenar transparência). `--oldgrass` volta aos tufos de lâminas (`run/grass.gdshader`). A simulação C# mantém um **mapa de interação** de 256² que o shader lê:

- jogador, inimigos e projéteis **empurram** a grama, que volta sozinha com um tremor de mola;
- toda área de dano empurra para fora; fogo **queima** (grama escurece, pontas em brasa, marca no chão), gelo **congela**, o Ciclone gira;
- telegrafias inimigas **amassam** a grama para o aviso no chão aparecer.

Densidade ajustável em `settings.grass_density` do save; `--nograss` desliga.

## Assets integrados

| Pacote | Onde entra |
|---|---|
| Personagens FBX (12, mesmo esqueleto) | **Jogador**: `hero_m`/`hero_f` com esqueleto e animações (idle, run, dash, collapse) + arma na mão. **Lacaios**: esqueletos azulados. **Horda**: malha + animação assadas em textura (VAT), um MultiMesh por tipo |
| Armas FBX | Espada/escudo/besta/cajado na mão do herói; espadas das Lâminas Giratórias; cajado do Totem Sentinela |
| Magic Circles 3D (free) | Zonas no chão, auras, armadilhas, Marca, Nova, level-up, Altar/Relíquia/Portal |
| Storm & Wind 3D (free) | Raios (Corrente, Tempestade Interior, elites), rajada da esquiva, tempestade do Deserto |
| ExplosionFX (free) | Meteoros, impactos grandes do chefe, morte de Raro/chefe, Bomba |
| Stylized VFX Pack (flipbooks) | Explosões de fogo, coluna de erupção, cortes, impacto roxo |
| Edgeflux Lite | Corte do Golpe Sísmico, rastro das lâminas, faísca ao levar dano |
| Tornado VFX | Gema nova **Ciclone** |
| Hit & Impact (squigglyfish, com som) | Golpes corpo a corpo, Terremoto, Martelos, Golem, Totem Ancestral (`res://fx/`) |
| Binbun Battle/Dark/Electric/Status FX | Corte do Chamado Ancestral, Grito, Contágio, Granada de Gás, Corrente de Raios, Orbe de Tempestade, Bomba de Gelo |
| Binbun Magic Projectiles e Loot | Lança Relampejante; feixe no chão para itens Raros e Únicos |
| Emberset (2 amostras) | Fenda Vulcânica, Muralha de Chamas, Bomba de Gelo, Detonar Mortos, Espíritos Furiosos, Golem |
| PixelDreamer Movement/Nature | Esquiva (arrancada), passos na água do Pântano, Abalo Secundário, Chuva Tóxica |
| Glacilux Lite | Estilhaços de gelo (Nova Gélida, Bomba de Gelo) |

Mapeamento inimigo → modelo em `DB.ENEMIES` (`model`, `mscale`, `anim`, `tint`); efeitos em `run/vfx.gd` (`SCENES` lista cada cena de efeito com limite simultâneo e duração).

**Reassar os personagens** (só se os FBX mudarem): `"$GODOT" --headless --path . res://tools/bake_characters.tscn` → grava `assets/baked/`.

Os addons esperam caminhos fixos, então foram **copiados** para `addons/` (magic_circles, storm_wind, edgeflux_fx, emberset, glacilux_fx, pd_move_vfx, pd_nature_vfx, pd_vfx_tools), `assets/BinbunVFX_Vol2/`, `assets/BinbunVFX/`, `assets/vfx_tornado/` e `fx/`. Os originais em `assets/effects/` ficaram intactos (o Godot ignora pastas com `project.godot` próprio; as que seriam importadas em duplicata receberam um `.gdignore`). REEBOO e Grass não foram usados.

## Criador de personagens (procedural)

`tools/character_maker.tscn` gera personagens novos no estilo do pacote (low-poly chapado, cabeça grande, mãos flutuantes) a partir de uma **receita** — proporções, formato da cabeça, acessórios, paleta e semente — sem assets externos. As receitas ficam em `tools/recipes/<nome>.json`; as de exemplo são `maga`, `arauto` (chefe), `cultista`, `cultista_brasa` (variação: `"base": "cultista"` + só as diferenças), `totem_pacto` e `fera_estouro`. Há também uma **família por bioma** (`ruinas_`, `pantano_`, `catacumbas_`, `deserto_`, `abismo_` × `enxame`, `explosivo`, `atirador`, `xama`, `invocador`, `bruto`, `raro`, `chefe` — 40 receitas): `Visuals.setup_horde(horde, bioma)` troca o modelo de cada tipo pelo `<bioma>_<papel>` quando ele existe (senão vale o `model` do `DB.ENEMIES`); `--nofamilies` desliga. Cada inimigo da família tem **5 variações** (`<bioma>_<papel>_v1` … `_v5`: Tingido, Veterano, Robusto/Esguio, Outro rosto, Corrompido), receitas com `"base"` geradas por `python tools/scripts/make_family_variants.py`. A cada run, cada tipo sorteia a base ou uma variação (a horda tem uma malha por tipo, então a variedade é entre runs, não dentro da mesma horda); `--fvariant=N` fixa a variação (0 = base). **Lacaios do jogador** (receitas `lacaio_*`): esqueleto arqueiro, esqueleto mago, espectro e golem por elemento (`lacaio_golem`, `_fogo`, `_gelo`, `_raio`, `_caos`). A gema Golem usa o golem do elemento da skill (`run/gems2.gd`), e as gemas **Arqueiros Esqueleto**, **Magos Esqueleto** e **Espectros** (`DB.GEMS`) invocam os outros. O comportamento é o mesmo `_tick_minions` dos Guerreiros Esqueleto, configurado por `p` na gema: `model`/`height`/`weapon` (visual), `shoot_range` + `pspeed`/`plife`/`pradius`/`explode` (lacaio à distância) e `drain` (sanguessuga).

| Comando | O que faz |
|---|---|
| `"$GODOT" --path . res://tools/character_maker.tscn` | Abre a ferramenta: lista de receitas, sliders, paleta, **Aleatorizar**, prévia girando com seletor de animação, **Ver como horda (VAT)** e **Exportar** |
| `"$GODOT" --headless --path . res://tools/character_maker.tscn -- --export-all` | Regenera todos os personagens das receitas salvas (`--export=a,b` para alguns) |
| `"$GODOT" --path . res://tools/character_maker.tscn -- --shots=PASTA` | Salva PNGs de cada receita parada, correndo e na versão da horda (precisa de janela) |
| `"$GODOT" --headless --path . res://tests/test_passives.tscn [-- --verbose] [-- --strict]` | Árvore passiva: funcionamento (erros), balanceamento e satisfação (avisos + nota 0–100). Ver "Teste da árvore passiva" abaixo |
| `"$GODOT" --path . res://tests/test_tutorial.tscn [-- --tut-shots=PASTA]` | Joga o tutorial "Primeiros Passos" de ponta a ponta no jogo real (teclas simuladas, andando até altar/relíquia/portal), depois o hub **clicando com o mouse no centro do que o foco ilumina** (falha se o foco apontar errado), e o aviso de pular; precisa de janela (~4 min). Ver "Tutorial" abaixo |
| `"$GODOT" --headless --path . res://tests/test_chargen.tscn` | Valida as saídas (malha, VAT, pesos, `characters.json`, clipes pelo `Visuals.Actor`) |

**Como funciona.** `CharParts` monta peças facetadas (`CharMesh`: loft, blob, caixa, tubo, placa) presas a ossos. Os humanoides usam uma cópia dos **16 ossos do pacote** e a biblioteca de ~58 animações dele (copiada uma vez para `assets/generated/anims_humanoid.res` e compartilhada), então tocam `idle_a`, `run_a`, ataques etc. sem reanimar nada. Como esses clipes têm chaves de posição absolutas, as juntas não mudam de lugar: as proporções variam na malha e na escala (`mscale` / altura do `Actor`). O **quadrúpede** e o **totem** têm esqueleto próprio e clipes escritos por código em `CharRig` (galope, passo, parado, cabeçada, queda), com os mesmos nomes.

**Saídas de cada personagem:**

- horda: `assets/baked/<nome>.mesh.res` + `<nome>.vat.res` + entrada no `assets/baked/characters.json` — o mesmo formato dos FBX assados (o bake é o `CharBake`, que `tools/bake_characters.gd` também usa);
- jogador/lacaios: `assets/generated/<nome>.scn`, com a mesma estrutura dos FBX (`RigPawn/Skeleton3D` + `AnimationPlayer`). A entrada no `characters.json` leva `"scene"`, e é por ela que `Visuals.Actor` acha o personagem.

**Criar e ligar um personagem novo:**

1. Na ferramenta: **Nova** (ou **Duplicar**/**Variação** de uma receita), ajuste, dê um nome e clique **Exportar este personagem**.
2. Inimigo da horda: em `DB.ENEMIES` (`core/db.gd`), ponha `"model": "<nome>"` e ajuste `mscale` (× `height` = altura visual), `anim` (ciclos/s) e `tint`. Hoje `runner` usa `fera_estouro` e `totem` usa `totem_pacto`.
3. Classe ou lacaio: use o nome em `Visuals.CLASS_LOOK` (`run/visuals.gd`) ou em `Visuals.make_actor("<nome>", altura)`; armas continuam presas em `DEF_hand_R`/`DEF_hand_L` (só humanoides).

**Corpo "plataforma" (exportação para o Unreal).** Corpo extra para o plugin *Classic Platformer Movement* do projeto Sandbox (`tools/char_platformer.gd`):
- **Esqueleto:** nomes e hierarquia do Manny do Unreal (`root`, `pelvis`, `spine_01–05`, `neck_01/02`, `head`, `clavicle/upperarm/lowerarm/hand`, `thigh/calf/foot/ball`, sufixos `_l/_r`), em metros.
- **Visual:** mãos flutuantes, como o resto do criador.
- **Animações:** 43 clipes originais escritos por código, um por ação do plugin (corrida, pulo duplo/triplo, backflip, side flip, long jump, wall kick, dive, ground pound, slides, socos, quedas, ledge grab/escalada), todos no lugar.
- **Receita de exemplo:** `tico`.

| Comando | O que faz |
|---|---|
| `"$GODOT" --headless --path . res://tools/character_maker.tscn -- --export-gltf=tico --gltf-out=PASTA` | Grava `PASTA/tico.glb` (malha + esqueleto + clipes, cores numa textura de paleta) |
| `"$GODOT" --path . res://tools/platformer_sheet.tscn -- --recipe=tico --out=PASTA [--side] [--front --cell=420] [--clips=run,jump]` | Folhas de contato de cada clipe para revisar as poses (precisa de janela) |

Limites: chapéus e chifres altos entram na `height`, então o corpo fica menor na mesma altura pedida (compense no `mscale`); peças não se fundem (são sólidos sobrepostos, como no pacote, mas mais simples); o quadrúpede não tem ossos de mão, logo não segura armas.

### Equipamento: armas, armaduras, joias, frascos e gemas

A aba **Equipamentos** da mesma ferramenta gera itens com as mesmas primitivas facetadas. As receitas ficam em `tools/recipes/gear/<nome>.json` e são criadas sozinhas para tudo que existe em `ItemDB.BASES` (`item_<base>`), `DB.GEMS` (`gem_<gema>`) e `DB.SUPPORTS` (`sup_<suporte>`), mais `cur_gema_bruta` e `cur_suporte_bruto`. O botão **Faltantes** (ou a exportação) cria receitas para bases/gemas novas e nunca sobrescreve as que você ajustou.

| Comando | O que faz |
|---|---|
| `"$GODOT" --headless --path . res://tools/character_maker.tscn -- --export-gear` | Cria as receitas que faltam e regenera malhas, ícones e manifesto (`--export-gear=item_sword,gem_fireball` para alguns) |
| `"$GODOT" --path . res://tools/character_maker.tscn -- --gear-shots=PASTA` | PNGs de alguns itens no manequim (parado e correndo) e sozinhos |
| `"$GODOT" --headless --path . res://tests/test_gear.tscn` | Cobertura do ItemDB/DB, malhas em dia com as receitas, espaço das armas, pesos das armaduras, ícones e a API do `Visuals` |

Saídas: `assets/generated/gear/<nome>.mesh.res`, `assets/generated/icons/<nome>.png` (128×128, fundo transparente) e `assets/generated/gear/gear.json`. Depois de exportar com o editor fechado, rode `"$GODOT" --headless --path . --import` para os PNG virarem texturas importadas (sem isso, `Visuals.icon` lê o PNG direto do disco).

- **Armas e mão secundária** saem no mesmo espaço das armas FBX do pacote (empunhadura na origem, lâmina para −Y, escala 0,01): `Actor.attach_weapon("item_sword", "DEF_hand_R")` e `Visuals.weapon_node("item_staff", 2.0)` funcionam como com `sword`/`staff_orb`.
- **Armaduras** (elmo/capuz/tiara, peitoral/manto, botas) são malhas com skin no esqueleto de 16 ossos: `actor.attach_gear("item_plate")` veste qualquer humanoide (FBX do pacote ou gerado) e acompanha todas as animações; `actor.remove_gear("item_plate")` tira.
- **Ícones**: `Visuals.item_icon(base)`, `Visuals.gem_icon(gema)`, `Visuals.support_icon(suporte)` ou `Visuals.icon(nome)`. Gemas ativas: cor pelo atributo, topo pela cor do dano, lapidação pelas tags (projétil → pontuda, corpo a corpo → octaedro, lacaio/totem/armadilha → bruta). Suportes: disco/hexágono/losango por atributo, com runas.
- **Frascos (poções)**: o construtor `frasco` tem 7 formatos (redondo, alto, cantil, cônico, gota, ampola, jarro), gargalo ajustável, colar de metal/ouro com gema, tampa (rolha, lacre de cera escorrendo, tampa de metal com argola), gaiola de metal, alça de couro, rótulo com selo e superfície do líquido brilhante (cor "Brilho"), além de um reflexo no vidro. Cada frasco do jogo tem um desenho próprio em `GearRecipe.ITEM_BASES`: Vida (redondo, colar de ouro, rótulo), Cantil Largo (cantil com alça), Concentrado (gota engaiolada com lacre), Mercúrio (ampola com tampa de metal), Fúria (Erlenmeyer com lacre) e Granito (jarro engaiolado).
- **Frascos que enchem**: para cada frasco a exportação grava também `item_<base>_full.png` e `item_<base>_empty.png` (mesma geometria, líquido cheio/vazio). `FlaskGauge` (`ui/flask_gauge.gd` + `ui/flask_fill.gdshader`) mistura os dois pelo nível: abaixo da linha mostra o cheio, acima o vidro vazio, com superfície ondulando, marcas entre cargas, a carga que recarrega em "fantasma", pulso enquanto age e cinza quando indisponível. No **HUD**, o frasco de vida (Q) enche pelas cargas (+ a próxima carga por abates) e o utilitário (E) enche pela recarga e esvazia brilhando enquanto dura; na tela **Personagem**, os slots mostram o frasco equipado cheio com as cargas (ou a duração) embaixo, e a silhueta vazia quando não há frasco.
- **Desenho único de cada gema** (`tools/gem_motifs.gd` + `GearParts.motif`): as 36 gemas ativas e os 46 suportes têm um motivo modelado em relevo 3D na frente do cristal (ativas) ou gravado na face do disco (suportes): totem, chuva de flechas, balista, bandeira, bumerangue, tornado, floco de neve, granada, golem, martelo, mira, ossos cruzados, gota, ampulheta, correntes, seta bifurcada, caveira… Leitura: **forma do cristal** = atributo (ativa) ou suporte (disco com moldura); **cor do motivo** = tipo de dano; **desenho** = qual skill. Cada motivo é uma lista de polígonos 2D (côncavos permitidos) em camadas — principal, detalhe escuro e segunda cor — extrudados com contorno escuro para ler a 40 px. Na aba Equipamentos do Character Maker, o parâmetro **Motivo** de Gema/Suporte escolhe o desenho (as receitas padrão usam o da própria gema).
- Os ícones são desenhados por um rasterizador próprio (`tools/icon_raster.gd`), então também saem com `--headless`.

**No jogo:** as telas Personagem (boneco e stash), Gemas (slots, suportes, bolsa, lista e seletores), Bancada, Mercador e o loot pós-run mostram os ícones; o HUD mostra o ícone da gema em cada slot de skill. O jogador entra na run vestindo o que tem equipado: `Visuals.make_class_actor` usa a arma/mão secundária geradas no lugar das armas padrão da classe e veste elmo, peitoral e botas (a Arcanista não usa elmo por causa do chapéu: `{"no_helmet": true}` em `CLASS_LOOK`; arco vai na mão esquerda; aljava não aparece). Slot vazio ou base sem malha gerada mantém o visual padrão.

### Ícones de interface (game-icons.net)

84 ícones SVG de [game-icons.net](https://game-icons.net) (CC BY 3.0 — Lorc, Delapouite, Carl Olsen, Sbed, Skoll e Zeromancer; créditos na tela Créditos) em `assets/ui_icons/<categoria>/<id>.svg`, importados a 128 px com mipmaps. São brancos: a UI pinta na cor do contexto. `assets/ui_icons/sources.json` diz de qual ícone original veio cada um; a licença está em `assets/ui_icons/LICENSE-game-icons.txt`.

| Categoria | Onde aparece |
|---|---|
| `cur` (14 moedas) | Orbes da Bancada, botões de craft da chave no Atlas, moedas do loot pós-run |
| `boon` (21 boons + 7 do altar) | Cartas de level-up e do altar; lista de Boons do Codex |
| `use` (3 consumíveis) | Cartas de Poção Rubra, Ímã de Almas e Bomba de Cinzas |
| `enemy` (11) | Bestiário do Codex |
| `affix` (10 afixos de Raro) | Lista de afixos do Codex |
| `chal` (18 desafios) | Desafios do Codex |

API: `UIIcons.get_icon(cat, id)`, `UIIcons.draw(canvas, cat, id, rect, cor)`, `UIIcons.rect(cat, id, px, cor)` e `UIIcons.bb(cat, id, px, cor)` (BBCode). Para trocar um ícone, substitua o SVG mantendo o nome (e ajuste o `.import` se for novo: `svg/scale=0.25`, `mipmaps/generate=true`). As Evoluções do Codex usam o ícone da gema base.

### Únicos de Habilidade (GDD §9.8)

Cinco Únicos dão uma **Habilidade de Item** com engastes de suporte, cada uma disparada por uma ação do jogador:

| Único (chefe) | Habilidade | Gatilho |
|---|---|---|
| Couraça do Guardião (Ruínas) | Represália de Pedra | Levar dano |
| Ventre da Mãe do Lodo (Pântano) | Ninhada | Coletar XP |
| Lanterna do Arquivista (Catacumbas) | Almas Arquivadas | Matar perto |
| Elmo do Vigia (Deserto) | Farol das Cinzas | Tempo |
| Passos do Sem-Rosto (Abismo) | Fenda do Vazio | Esquivar (vira teleporte) |

- **Dados:** `items/item_db.gd` (`UNIQUES` com `skill`, e `ITEM_SKILLS` no formato de `DB.GEMS`).
- **Regras:** `core/game_state.gd` (limite de 2 equipados, 2–4 engastes, suportes em uso, `item_loadout()`).
- **Comportamento:** `run/item_skills.gd`.
- **No hub:** a tela de Gemas tem a faixa "Habilidades de Item" para encaixar suportes e gastar Vínculo.
- **Na run:** os slots ficam dourados no HUD, com a carga do gatilho. A carta Fragmento de Suporte também pode cair num engaste livre do item.
- **Drop:** cada chefe de bioma solta o seu (garantido na primeira vitória em Tier 3+).
- **Teste com o bot:** `-- --autorun --uniques=guardian_plate:leech+multi,warden_helm:area` equipa os únicos (com suportes) e o `RUN_RESULT` mostra o dano de cada `[item]`.
- **Teste headless:** `res://tests/test_item_skills.tscn`.

## Fora do escopo do protótipo

Campanha, Atlas passivo, Pináculo, joias, áudio, shader PSX, controle (gamepad só no movimento/esquiva/frascos), hardcore, multithread da horda. A simulação está em C# (alternativa prevista no GDD §16.1), não em GDExtension C++. O jogador colide com a grade da arena em vez de usar Jolt.

## Estrutura

```
core/      DB (conteúdo data-driven), GameState (save JSON versionado), StatBlock
sim/       HordeSim.cs — inimigos, projéteis e coletáveis
run/       run (loop), player, skills, cards, director, hazards, fx, vfx, visuals, hud, arena, level_gen + shaders (grama, chão, VAT)
tools/     bake_characters (FBX → malha + VAT para a horda), character_maker (personagens e equipamento procedurais) + recipes/ e recipes/gear/
addons/    VFX de terceiros (cópias dos pacotes em assets/effects)
hub/       shell + telas: Personagem, Gemas, Árvore, Bancada, Atlas, Mercador, Codex, loot
items/     ItemDB + Items (geração, afixos, crafting)
passives/  PassiveTree
ui/        UIKit, guia (F1)
tests/     testes headless
```

## Testes e simulador headless (GDD §16.9)

Defina `GODOT="F:/Dev/Godot_v4.7.2/Godot_v4.7.2-stable_mono_win64_console.exe"`.

| Comando | O que faz |
|---|---|
| `"$GODOT" --headless --path . res://tests/check_scripts.tscn` | Acusa erros de parse em todos os scripts |
| `"$GODOT" --headless --path . res://tests/test_levelgen.tscn` | Gerador de níveis: conectividade, espaço livre, determinismo (imprime os mapas) |
| `"$GODOT" --headless --path . res://tests/test_items.tscn` | Itemização e telas de itens |
| `"$GODOT" --headless --path . res://tests/test_build.tscn` | Árvore, gemas, atlas, codex |
| `"$GODOT" --headless --path . res://tests/test_chargen.tscn` | Personagens gerados (ver "Criador de personagens") |
| `"$GODOT" --path . res://tests/test_flow.tscn [-- --flow-shots=PASTA]` | Fluxo de telas de ponta a ponta no jogo real (menu → seleção de personagem → hub e abas → boneco → run → resultados → menu), com Esc; precisa de janela. Em cada etapa confere que nenhum texto/botão sai da tela; rode com `--resolution LxA` (ex.: 1024x768, 1280x1024, 1680x720, 1920x540) para testar outras proporções |
| `"$GODOT" --path . res://tests/test_gamepad.tscn -- --nodemo` | Gamepad simulado no menu, criação de personagem, hub, cursor, combate, cartas, pausa e treino |
| `"$GODOT" --headless --path . res://tests/test_gear.tscn` | Equipamento gerado: malhas, ícones, armaduras vestíveis |
| `"$GODOT" --headless --path . res://tests/test_item_skills.tscn` | Únicos de Habilidade: dados, engastes, limite, tela de Gemas, visual |
| `"$GODOT" --headless --path . -- --autorun` | Um bot joga uma run inteira (~25 s) e imprime `RUN_RESULT` |

**Tutorial "Primeiros Passos"** (`core/tutorial.gd`, estado em `GameState.data.tutorial`).
- **Na run** (`run/tutorial_coach.gd`, nas runs guiadas até ser concluído): painel à esquerda com "Passo N/12", título, texto, teclas e progresso. Cada passo termina quando o jogo detecta a ação: **Mover** (8 m) → **Skills automáticas** (10 abates) → **Experiência** (nível 2) → **Escolha uma carta** → **Esquiva** (Espaço) → **Frasco de vida** (Q; só aparece quando você perde vida) → **Frasco utilitário** (E) → **Loot** (só aparece quando algo cai; seta aponta) → **Altar** (contagem até 5:00, depois seta) → **Chefe** (contagem até 10:00) → **Relíquia** (seta) → **Portal** (seta). Passos feitos fora de ordem contam; um modal de carta/altar aberto passa o passo dele na frente; morrer no meio retoma na próxima run guiada; morrer não conta como "Portal".
- **No hub** (`hub/tutorial_hub.gd`, depois da primeira run): faixa abaixo do cabeçalho com o próximo passo, botão "Ir para…" e a aba piscando: **Equipe um item** → **Gaste seus pontos** → **Monte suas gemas** → **Próxima Chave** (termina ao iniciar a run). Passo sem nada a fazer (stash vazio, sem pontos, sem suporte livre) conta como feito.
- **Foco no hub**: a tela escurece e só o controle certo fica iluminado, com contorno pulsando e uma etiqueta ("Abra esta aba", "Clique num item do stash", "Clique em EQUIPAR", "Clique neste nó", "Selecione o slot livre", "Escolha este", "Clique em INICIAR RUN"); o alvo acompanha o que o jogador já fez. Nas Gemas, o foco só aponta suportes que realmente encaixam (troca um engaste se estiverem cheios) ou uma gema sobrando para um slot livre.
- **Pular** abre um aviso explicando por que o tutorial ajuda ("Continuar o tutorial" / "Pular mesmo assim"; a run congela enquanto ele está aberto). Pulando, o tutorial fica marcado como concluído. **Opções › Jogo › Tutorial Primeiros Passos › REFAZER** zera e ele volta na próxima run (e depois no hub).

**Teste da árvore passiva** (`tests/test_passives.gd`, ~20 s). O poder de uma build é a média geométrica de DPS e Vida Efetiva relativos ao personagem sem árvore: o DPS sai do `calc()` real de `run/skills.gd` (com uma run falsa mínima) e a Vida Efetiva usa a mesma mitigação de `player.take_hit` (Armadura contra um golpe de 30, resistências, Esquiva, Dano recebido, ES, sustentação).
- **Funcionamento** (erros, reprovam): grafo simétrico e alcançável por todas as classes; 1.800 operações aleatórias de alocar/reembolsar/caminho sem quebrar a conectividade; `path_to` mínimo; escolha de atributo correta (e Força virando Vida); todo nó muda algum stat; todo stat e flag de keystone da árvore é lido em algum script do jogo.
- **Balanceamento** (avisos): valor de cada nó = melhor ganho entre 11 skills de referência (as 3 gemas iniciais de cada classe + uma de Caos + uma de Lacaios), cada uma numa build de meio de jogo montada para ela e sem keystones; mediana por tipo, notável ÷ pequeno (meta 2–5×), nós fortes/fracos demais, ganho por ponto de cada aglomerado; keystones em meio e fim de jogo (alguém precisa ganhar, alguém precisa perder; os de efeito situacional são só listados).
- **Satisfação** (metas → nota): build gulosa de cada classe com 71 pontos (escolhe o caminho de até 4 nós com mais ganho por ponto): 1º notável até o ponto 6, no máximo 3 pontos seguidos com ganho < 0,5%, ≥ 8% a cada 10 pontos, árvore completa entre ×1,8 e ×8 de poder, ≥ 2 escolhas boas por ponto, builds ofensiva × defensiva diferentes, ≤ 45% dos pontos em viagem, classes a ≤ 35% umas das outras. `--strict` transforma avisos em falha.

**Lista de builds** (`tools/build_list.gd`): 19 builds de referência (classe, Ascendência, skill + 5 suportes, evolução, keystone, únicos, skills de apoio), com a árvore montada pela busca gulosa do teste e medidas pelo mesmo modelo (gema nível 8, 71 pontos). `"$GODOT" --headless --path . res://tools/build_list.tscn -- --out=builds.json` grava os resultados em JSON; edite `BUILDS` para adicionar ou ajustar builds. O DPS conta acertos diretos (zonas, totens, orbes e dano ao longo do tempo saem subestimados): compare ganho da árvore e Vida Efetiva entre builds, e DPS só entre skills do mesmo tipo.

**Gemas de lacaios gerados** (Arqueiros Esqueleto, Magos Esqueleto, Espectros): medidas contra os Guerreiros Esqueleto com todas no nível 8 e sem suportes (`--cheat --noevo`, que não abre Relíquias): na horda (média de 4 sementes, 150 s) Magos 98%, Espectros 86% (+2% de dreno de vida), Arqueiros ~80%; no boneco (alvo único) Espectros 64%, Arqueiros ~55%, Magos 46% (especialistas em área). Em runs completas do bot (Tier 1, personagem novo) as builds com elas duraram tanto ou mais que as builds de referência nas mesmas sementes. Os Arqueiros têm a etiqueta Projétil: Projéteis Múltiplos e +Projéteis da árvore dão arqueiros a mais (até o limite de 12 lacaios).

**Armas na mão** (`assets/weapon_fit.json`, lido por `Visuals.weapon_fit`): cada tipo de arma (espada, adaga, cajado, foco, besta, escudo, arco, orbe) tem uma base e um deslocamento no espaço do osso da mão, calculados na pose idle a partir da direção desejada no mundo (espada à frente e um pouco para baixo, escudo com a face para fora do braço, arco na vertical, cajado inclinado à frente, fora da aba do chapéu). Vale para as armas do pacote e as geradas. Para conferir: `"$GODOT" --path . res://tools/weapon_fit.tscn -- --out=PASTA [--class=ID]` renderiza cada classe com o kit inicial e as armas padrão, em idle e corrida, de 4 ângulos.

**Ajustar no editor**: abra `tools/weapon_fit_editor.tscn` no Godot. No nó raiz, escolha Personagem, Arma, Pose e o instante da pose; a arma já vem selecionada (nó **Preview › Mão … › "ARMA (mova e gire aqui)"**): use os gizmos de mover (W) e girar (E); depois, no nó raiz, escolha em **Salvar Para** o alcance (Tipo · Esta Arma · Modelo + Tipo · Modelo + Arma) e clique em **Salvar Encaixe**. Grava em `assets/weapon_fit.json`; a prioridade é modelo+arma > arma > modelo+tipo > tipo > padrão de fábrica (`Visuals.WEAPON_FIT`). **Voltar ao Padrão** apaga o ajuste do alcance escolhido. Ao lado do personagem fica uma **cópia de perfil** que espelha a arma em tempo real — confira as duas vistas, porque de frente uma arma apontando para a frente parece certa. A pose é aplicada direto no esqueleto (no editor o AnimationPlayer não toca), igual ao idle do jogo.

Flags de diagnóstico: `--nomodels` (horda em cilindros), `--noactor` (jogador em cilindro), `--novfx` (sem VFX dos pacotes), `--nograss` (sem grama), `--oldgrass` (grama antiga em lâminas), `--nodecor` (sem enfeites do kit), `--blocky` (paredes/colunas/cristais/borda em primitivos).

O jogo abre no **menu principal** (Jogar, Trocar personagem, Opções, Créditos, Sair). Atrás do menu roda uma **gameplay simulada**: uma run de verdade em modo demo (o bot joga com o personagem ativo, sem HUD, invulnerável e sem mexer no save), que troca de bioma a cada 75 s com um fade (pântano, ruínas, deserto, catacumbas; começa no pântano); `-- --nodemo` desliga. A demo (e toda run; `--blocky` volta às caixas) usa o **modo natural** da arena: nada de primitivos sem textura — paredes, colunas e cristais viram rochas do kit, a muralha da borda vira uma fileira de árvores e rochas Só na demo, gemas de XP, feixes de loot, baús/altares e a tempestade de cinzas ficam fora. `-- --hub` pula direto para o hub; `-- --menu-shots=PASTA` salva PNGs do menu, da seleção de classe (carrossel 3D), das opções do personagem, das Opções e dos Créditos (sem `--headless`).

**Interface:** o visual "Cinza e Brasa" do design vive em `ui/ui_kit.gd` (tokens, fontes e tema). As animações ficam em `ui/ui_fx.gd`; os autoloads `Juice` (hover e clique em todo botão, sons de UI sintetizados e aplicação das Opções) e `Transition` (cortina entre telas) completam a camada. As fontes Barlow, Barlow Condensed e Cinzel são usadas se os `.ttf` estiverem em `assets/fonts/`; sem eles, o jogo usa a fonte do sistema mais parecida.

Opções do `--autorun` (nunca grava no save): `--class=vanguarda|cacadora|arcanista`, `--skills=fireball,blades`, `--sup=ricochet,mirage` (suportes extras em toda gema que aceite), `--tier=N`, `--biome=ID`, `--mods=m_life,e_dark`, `--curse=N`, `--until=SEG`, `--cheat` (skills nível 8 + Relíquias), `--dummy`, `--tohub`, `--asc=ID` (Ascendência ativa com todos os nós), `--tree=ks_a,ks_b` (aloca o caminho até cada nó), `--seed=N` (semente do nível), `--uniques=id:sup1+sup2,id2` (equipa Únicos de Habilidade), `--zoom=F`, `--stress=N` (mantém N inimigos vivos e imprime ms/FPS/triângulos; rode sem `--headless`), `--shots=PASTA` (salva PNGs; sem `--headless`).

## Números medidos (RX 580, 1600×900)

- Com modelos animados **e grama**: 300 inimigos a ~238 FPS, 2.000 a ~132 FPS, 4.000 a ~94 FPS (medir com `--disable-vsync`).
- Simulação (horda + mapa de grama): 1,7 ms com 2.000 e 3,7 ms com 4.000.
- O que mais pesou e foi resolvido: sombra direcional em 1 cascata (com 4, a horda era desenhada 4× a mais), pré-passe de profundidade desligado e `<Optimize>` ligado no C# em Debug.
- Run T1 com o bot: ~10–12 mil abates, nível da run 42–49, 8–25 itens.

O balanceamento foi calibrado só com o bot (que foge o tempo todo); precisa de playtest humano.
