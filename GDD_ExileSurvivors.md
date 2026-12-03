# EXILE SURVIVORS — Game Design Document

> **Título provisório.** "Path of Exile" é marca registrada de terceiros; o título e todos os nomes de itens/moedas neste documento são originais ou genéricos de propósito. Verificar disponibilidade de marca antes de anunciar.

| | |
|---|---|
| **Gênero** | Survivors-like / bullet heaven 3D + ARPG de itemização profunda |
| **Engine** | Godot 4.6+ (3D, Jolt, GDScript + GDExtension C++ para a simulação da horda) |
| **Plataformas** | PC (Windows/Linux, Steam), alvo Steam Deck Verified |
| **Jogadores** | 1 (co-op fica como pós-lançamento, ver §16) |
| **Duração da run** | 12 min (+ "Prolongamento" opcional) |
| **Câmera** | Terceira pessoa, top-down inclinada (estilo ARPG) |
| **Estilo visual** | Dark fantasy low-poly com shader PSX (vertex snap, dithering) |
| **Versão do documento** | 0.2 — 15/11/2026 (Apêndice D: catálogo de habilidades) |

---

## Índice

1. Visão geral
2. Pesquisa: o que tirar de cada jogo
3. Loop de jogo
4. Estrutura de uma run
5. Controles e câmera
6. Combate e atributos
7. Skills: Gemas, Suportes e Evoluções
8. Progressão do personagem: classes, árvore passiva, ascendências
9. Itens, afixos e crafting
10. Camada da run: level-up, Boons, relíquias, Maldição
11. Inimigos e Diretor de Ondas
12. Campanha, Atlas e endgame
13. Economia e números iniciais de balanceamento
14. Mundo, arte e áudio
15. UI/UX e acessibilidade
16. Arquitetura técnica no Godot
17. Escopo, marcos e roadmap
18. Riscos e mitigações
19. Playtests e métricas
20. Decisões em aberto
21. Apêndices (exemplos de conteúdo, glossário, fontes, catálogo de habilidades)

---

## 1. Visão geral

### 1.1 High concept

Você é um **Exilado** largado nas Terras Cinzentas. Entre as runs, monta o build como num ARPG de itens e gemas: equipa gemas de skill, liga **gemas de suporte** que mudam o comportamento da skill, aloca pontos numa **árvore passiva** e crafta equipamento com afixos. Dentro da run, joga como em *Vampire Survivors*: só se move, as skills disparam sozinhas, hordas de milhares de inimigos convergem, cada level-up oferece três cartas e, no minuto 10, um chefe solta o baú que **evolui** sua skill.

> **Em uma frase:** *Vampire Survivors* como minigame de combate e *Path of Exile* como o jogo em volta dele.

### 1.2 Fantasia do jogador

"Montei uma máquina de destruição que só eu entendo, e ver ela limpar a tela inteira é a recompensa."

Dois prazeres que raramente coexistem:
- **Antes da run:** teorizar, achar um item perfeito, crafta, planejar um build (prazer de ARPG).
- **Durante a run:** estar sob pressão, desviar, ver o poder explodir (prazer de survivors-like).

### 1.3 Pilares de design

1. **O VS é intocável.** Durante a run o jogador só controla movimento, esquiva e um frasco. Nenhuma decisão de inventário, nenhuma tela de crafting, nenhum menu longo. Toda a complexidade do PoE vive *fora* da run.
2. **Builds têm identidade, não só números.** Skill + suportes devem mudar *como* o ataque funciona (ricocheteia, orbita, deixa zona, ecoa), não só dar +10%.
3. **Poder vem de loot e escolhas, nunca de grind de moeda meta.** Sem moeda de conta que trava o progresso. Itens, árvore e gemas são o progresso permanente.
4. **Toda run é diferente.** Mods de mapa, eventos de horda, afixos de elites e cartas de level-up impedem os "mesmos 20 minutos".
5. **Respeito pelo tempo.** Run curta (12 min), morte barata, sem busywork.
6. **Profundidade opcional.** Quem só quer jogar usa presets e o *Artesão* (crafting determinístico). Quem quer teorizar tem a árvore e o crafting completos.

### 1.4 Público-alvo

- Fãs de *Vampire Survivors*, *Halls of Torment*, *Brotato*, *Megabonk* que querem mais profundidade de build.
- Fãs de ARPG (PoE, Diablo, Last Epoch) que querem sessões de 10–15 min.
- Streamers: runs curtas, telas cheias de efeitos e itens raros com feedback visual/sonoro forte.

### 1.5 Diferenciais frente à concorrência

| Concorrente | O que ele faz | O que fazemos diferente |
|---|---|---|
| Vampire Survivors | Run de 30 min, build 100% in-run | Build montado fora da run + camada in-run; run de 12 min |
| Halls of Torment | Visual Diablo II, meta com buffs passivos | Itemização real com afixos, crafting e árvore passiva |
| Brotato | Loja entre ondas | Sem loja na run; loot e crafting no hub |
| Megabonk | 3D, mapas com verticalidade, humor | 3D também, mas tom dark fantasy e profundidade de ARPG |
| Tower of Babel: Survivors of Chaos | Híbrido Diablo × VS (loot + roguelite) | Gemas+suportes, árvore passiva e Atlas como sistemas centrais |

---

## 2. Pesquisa: o que tirar de cada jogo

Resumo da pesquisa feita para este GDD (fontes no Apêndice C).

### 2.1 Vampire Survivors — o que faz funcionar

- **Agência mínima, decisão máxima.** O jogador só controla o movimento e as escolhas ao subir de nível. Inimigos dropam gemas de XP; ao encher a barra aparecem opções de arma ou item passivo.
- **Três opções por level-up** (quatro com Luck), com armas indo até o nível 8 e passivos até o 5 em geral.
- **Evoluções = pareamento.** Arma no nível máximo + passivo específico + baú de chefe → versão evoluída muito mais forte. É "o jogo todo": o que carrega a run passado dos 20 min.
- **Curse** como botão de dificuldade/risco; itens grátis por fase que dão slots extras; muito conteúdo desbloqueável sem loja nem DLC.
- **Jogar focado vence:** uma arma maxada vale mais que quatro no nível 1. O jogador aprende a *planejar* a evolução.

### 2.2 Onde o gênero falha (e o que isso nos ensina)

| Reclamação recorrente | Evidência | Nossa resposta |
|---|---|---|
| Inimigos e fases monótonos (20 min com os mesmos inimigos) | Análise dos clones: nenhum corrige isso | Diretor de Ondas com eventos, afixos de elites, mods de mapa (§11) |
| Armas desbalanceadas / "armadilhas" | Mesma análise | Gemas com papéis claros; simulação automatizada de balance (§16.9) |
| Personagens parecidos | Brotato corrige com dezenas bem distintos | Classes definidas por posição na árvore + ascendência (§8) |
| Run de 30 min arrasta (Halls of Torment) | Resumo de reviews de Halls of Torment | Run de 12 min |
| Meta-grind e moedas de conta | Artigo do Vital Shell: jogos "feitos para te prender 200 horas" | Sem moeda meta; progresso por loot |
| Meta que trivializa o jogo | Reviews de survivors-likes com meta pesada | Progressão por itens com *soft caps* e Atlas escalando a dificuldade |
| Visual de sprite 2D lido como "reskin" | Artigo do Vital Shell | 3D low-poly com identidade própria |
| Tela vira caleidoscópio ilegível | Reviews do VS | Opções de densidade de VFX, cores por tipo de dano, contraste de inimigos |

### 2.3 Path of Exile — o que faz funcionar

- **Skills como itens.** Skills vêm de gemas; **gemas de suporte** ligadas a elas modificam o comportamento (mais projéteis, corrente, bifurcação). Uma mesma skill se comporta de forma totalmente diferente conforme as ligações.
- **Árvore passiva compartilhada e gigante.** Todas as classes usam a mesma árvore; a classe define só o ponto de partida e a ascendência. O prazer está em achar caminhos eficientes — e quem odeia decidir odeia a árvore.
- **PoE 2 simplificou o sistema:** as skills ficam num painel próprio com 9 slots de skill ativa e as gemas de suporte entram *dentro* da skill (começa com 2 sockets e vai até 5). Menos fricção, mesma profundidade. Há centenas de gemas ativas e de suporte.
- **Itemização por afixos:** raridades Normal/Mágico/Raro/Único; Mágico tem até 1 prefixo + 1 sufixo, Raro até 3 + 3.
- **Moeda = ferramenta de crafting.** Os orbs transformam raridade, adicionam, removem e rerrolam afixos; não há ouro como moeda principal no PoE 1.
- **Endgame por mapas:** itens-mapa consumidos num dispositivo, com afixos próprios que aumentam dificuldade e recompensa (quantidade/raridade/tamanho dos packs), mais a árvore passiva do Atlas.

### 2.4 Lições de gêneros híbridos e do mercado

- **Megabonk** (3D, um dev, 1M+ cópias em 2 semanas) misturou VS com a movimentação e a exploração de *Risk of Rain 2*. Mapas procedurais com gargalos e recompensas fora de alcance justificam o salto para 3D. A crítica aponta o risco de falhas "injustas" (um chefe com instakill surpresa).
- **Tower of Babel: Survivors of Chaos** foi elogiado como híbrido Diablo × VS, o que prova demanda por loot + survivors.
- **Vital Shell (artigo de marketing):** o gênero está saturado; o que se destaca é a versão mais polida de uma fórmula conhecida, com identidade visual forte e um guia de estratégia acessível durante o jogo (inclusive nos menus de level-up). Também recomenda **não misturar gêneros demais**.

### 2.5 Conclusão de design: a "mistura perfeita"

O risco de misturar VS com PoE é sair com o pior dos dois: complexidade que sufoca ou fluxo que quebra. A decisão central é **separar as camadas pelo momento de jogo**:

```
        PoE (profundidade)                      VS (fluxo)
 ┌───────────────────────────────┐   ┌──────────────────────────────────┐
 │ HUB / PRÉ-RUN                 │   │ RUN                              │
 │ gemas + suportes (loadout)    │   │ só movimento + esquiva + frasco  │
 │ árvore passiva                │──▶│ skills automáticas               │
 │ itens, afixos, crafting       │   │ level-up: 3 cartas               │
 │ Atlas + mods de mapa          │   │ evolução no baú do chefe         │
 └───────────────────────────────┘   └──────────────────────────────────┘
        ▲                                         │
        └──────── loot, moeda, XP, chaves ◀───────┘
```

| Elemento | Origem | Adaptação |
|---|---|---|
| Auto-ataque, movimento como única agência | VS | Mantido; adicionada esquiva (dodge) e 1 frasco |
| Level-up com 3 cartas | VS | Cartas puxam do *seu* loadout e da afinidade da árvore (build coerente) |
| Evolução de arma | VS | Gema nível 8 + **2 suportes específicos** (o par "arma + passivo" do VS vira "skill + suportes" do PoE) |
| Curse | VS | "Maldição" voluntária e Prolongamento |
| Gemas + suportes | PoE | 4 slots de skill, 2–5 sockets de suporte por skill (modelo PoE 2) |
| Árvore passiva | PoE | ~300 nós (não 1.300), 3 regiões de atributo, keystones |
| Afixos, raridades, crafting | PoE | Conjunto reduzido de ~10 moedas + bancada determinística |
| Mapas com mods | PoE | Chaves de mapa craftáveis; Atlas em nós |
| Troca entre jogadores | PoE | **Descartada** (single-player); mercador fixo |
| Resistências e múltiplas camadas de defesa | PoE | Simplificadas (§6) |

---

## 3. Loop de jogo

### 3.1 Microloop (segundos)

Mover → desviar de ataques e posicionar → skills disparam sozinhas → inimigos morrem e dropam gemas de XP/loot → coletar (ímã) → repetir. Esquiva (dodge) tem cooldown e i-frames.

### 3.2 Mesoloop (uma run, ~12 min)

```mermaid
flowchart LR
  A[Entrar no mapa com a Chave] --> B[Hordas + eventos]
  B --> C[Level-up: escolher 1 de 3 cartas]
  C --> B
  B --> D[5:00 Baú de Altar: Boon grande]
  D --> B
  B --> E[10:00 Chefe]
  E --> F[Baú de Relíquia: EVOLUÇÃO]
  F --> G{Portal de saída}
  G -->|Sair| H[Tela de loot e XP]
  G -->|Prolongar| I[Maldição sobe, loot não selado]
  I --> H
```

### 3.3 Macroloop (sessão e conta)

```mermaid
flowchart TD
  H[Hub: stash, bancada, gemas, árvore] --> P[Montar loadout]
  P --> M[Escolher mapa / Chave no Atlas]
  M --> R[Run 12 min]
  R --> L[Loot: itens, gemas brutas, moeda, novas Chaves]
  L --> C[Crafting e melhoria de equipamento]
  C --> T[Level de personagem: pontos de árvore]
  T --> H
  L --> K[Chaves mais fortes / mods de mapa]
  K --> M
```

Cada volta ao hub deve dar **pelo menos uma coisa para fazer** (um item para avaliar, um ponto de árvore, uma gema para gravar, um mod para craftar na Chave). Meta de design: o jogador sempre sai do hub com um "só mais uma run" claro.

---

## 4. Estrutura de uma run

### 4.1 Linha do tempo padrão (mapa Tier 1)

| Tempo | Evento |
|---|---|
| 0:00 | Spawn no centro da arena. ~40 inimigos. Skills iniciais já ativas. |
| 0:30 | Primeiro level-up (alvo: ≤ 25 s de jogo) |
| 1:30 | Primeiro **Evento** (ver §11.3) |
| 3:00 | Primeiro grupo de **Raros** (elites com afixos) |
| **5:00** | **Baú de Altar:** escolha 1 de 3 Boons grandes |
| 7:00 | Evento "Cerco" (inimigos à distância + caçadores) |
| 9:00 | Aviso: "O Guardião desperta" (a arena fecha ligeiramente) |
| **10:00** | **Chefe** do mapa |
| Morte do chefe | **Baú de Relíquia** (evolução) + Portal de saída |
| 12:00 | Se o chefe ainda vive, "Anoitecer": dano global cresce até o fim da run (anti-stall) |

### 4.2 Fim da run

- **Sair pelo portal:** tudo que foi coletado é seu.
- **Prolongar ("Descer mais fundo"):** a run continua, a **Maldição** sobe ~10%/min (inimigos mais fortes e rápidos, mais loot e raridade). O loot coletado durante o prolongamento é **não selado**: se você morrer, perde só ele. Sair pelo portal sela tudo.
- **Morrer antes do chefe:** a run falha. Mantém moeda, XP de personagem e itens já coletados; **perde a Chave** de mapa. (Dissuade suicídio, mas evita punição brutal.)
- **Modo Hardcore:** personagem apagado ao morrer e vai para o histórico (opcional, §12.6).

### 4.3 Recompensas de uma run Tier 1 (meta inicial, a calibrar)

- XP de personagem proporcional a tempo + kills + chefe
- ~4–8 itens Mágicos, ~1–2 Raros, chance baixa de Único
- ~20–40 moedas básicas, ~3–6 moedas intermediárias
- 1–2 gemas brutas (ver §7.5)
- 1–3 Chaves de mapa (Normal/Mágica; raras são incomuns)

---

## 5. Controles e câmera

### 5.1 Controles

| Ação | Teclado/Mouse | Controle |
|---|---|---|
| Mover | WASD | Analógico esquerdo |
| Esquiva (dodge) | Espaço | A / Cross |
| Frasco de vida | Q | LB |
| Frasco utilitário | E | RB |
| Direção de mira (opcional) | Mouse | Analógico direito |
| Pausar / abrir guia | Esc / F1 | Start / Select |

- **Mira:** o padrão é **automático** (alvo mais próximo / mais denso / na frente do movimento, conforme o modo de mira de cada gema, §7.3). Mira manual é um *toggle* de acessibilidade/maestria que dá bônus pequeno a skills de projétil (como em Halls of Torment, onde a mira ativa diferencia).
- **Entrada simples:** o jogo inteiro é jogável com uma mão no teclado ou um analógico no controle.

### 5.2 Câmera

- Perspectiva com FOV baixo (≈35°), inclinação 55–60°, distância ~22 m (ajustável).
- Zoom dinâmico leve com a densidade da horda; **nunca** esconder o jogador atrás de obstáculos (obstáculos altos usam *dither fade*).
- Sem verticalidade jogável no v1.0 (simplifica pathfinding e horda; ver §16 e §18).

---

## 6. Combate e atributos

### 6.1 Atributos base

| Atributo | Efeito inicial (para tunar) | Requisito de gemas |
|---|---|---|
| **Força** | +2 Vida por ponto; +0,2% dano físico | Gemas vermelhas |
| **Destreza** | +0,5% velocidade de projétil/ataque; +0,3% Esquiva | Gemas verdes |
| **Inteligência** | +1 Escudo de Energia por ponto; +0,2% dano elemental | Gemas azuis |

Gemas têm requisito de atributo (como no PoE). Isso força o jogador a pensar em itens + árvore, e cria o espaço para builds híbridos.

### 6.2 Dano

```
Dano final = (Base da gema × Eficácia do nível + Dano Adicionado)
           × (1 + Σ Aumentado)          ← pool aditivo
           × Π (1 + Mais_i)             ← multiplicadores independentes
           × (Crítico? Multiplicador : 1)
           × (1 − mitigação do inimigo)
```

- **Aumentado** (additive) vs **Mais** (multiplicative) é o coração da teorização do PoE. A UI deve mostrar o *tooltip de cálculo* e dizer quando algo é "Mais".
- Tipos de dano: Físico, Fogo, Gelo, Raio, Caos.
- Crítico: chance base 5%, multiplicador base 150%.

### 6.3 Defesa

| Camada | Descrição |
|---|---|
| **Vida** | Pool principal. Morre em 0. |
| **Escudo de Energia** | Absorve dano antes da Vida; recarrega após alguns segundos sem tomar dano |
| **Armadura** | Reduz dano físico com retornos decrescentes |
| **Esquiva** | Chance de evitar completamente um acerto |
| **Resistências** | Fogo/Gelo/Raio/Caos, com teto de 75% (penalidade de mapa/maldição pode reduzir) |
| **Esquiva ativa (dodge)** | Rolamento com i-frames de 0,25 s, cooldown 3 s (reduzível) |

### 6.4 Ailments (ficam 4 no v1.0)

| Ailment | Gatilho | Efeito |
|---|---|---|
| **Queimadura** | Dano de fogo | Dano ao longo do tempo |
| **Congelamento/Lentidão** | Dano de gelo | Lentidão; congela com acúmulo |
| **Choque** | Dano de raio | Alvo recebe mais dano |
| **Sangramento** | Físico | DoT que causa mais dano se o alvo está se movendo |

*(Veneno e outros ficam para pós-lançamento.)*

### 6.5 Frascos

- **Frasco de Vida:** cura rápida; recarga por kills (não é infinito), 3 cargas base. É o "botão de pânico".
- **Frasco utilitário:** efeito temporário (velocidade, resistências, dano). Modificável por itens.
- Frascos são itens com afixos (alvo para crafting).

### 6.6 Leitura e justiça

Lição de Megabonk: instakills surpresa são irritantes. Regra: **nenhum ataque causa mais de 60% da Vida máxima sem telegrafar por ≥ 0,8 s** (marcação no chão). Todos os ataques de chefe têm telegrafia visual e sonora.

---

## 7. Skills: Gemas, Suportes e Evoluções

### 7.1 Visão geral

```
Personagem
 ├── 4 slots de Skill Ativa (até 6 via árvore/ascendência/únicos)
 │     ├── Gema Ativa (ex.: Bola de Fogo)
 │     └── 2–5 sockets de Suporte (ex.: Projéteis Múltiplos, Corrente, Fogo Adicionado…)
 ├── até 2 Habilidades de Item (vindas de Únicos de Habilidade, §9.8)
 │     └── 2–4 engastes de Suporte
 ├── Espírito (recurso para Auras/Presenças permanentes)
 └── Bolsa de Gemas (até 6 gemas extras que podem aparecer como cartas na run)
```

Modelo inspirado no PoE 2: suportes ficam **dentro** da skill (nada de links de cor em equipamento), reduzindo fricção.

### 7.2 Tipos de gema ativa

| Tipo | Exemplos de comportamento |
|---|---|
| **Projétil** | Dispara em linha, ricocheteia, perfura |
| **Área / Nova** | Explosão ao redor ou em alvo |
| **Orbital** | Lâminas/esferas que giram ao redor do jogador |
| **Zona** | Chão que causa dano contínuo |
| **Golpe corpo a corpo** | Arco à frente, onda de choque |
| **Armadilha / Totem** | Fixos no mapa, disparam sozinhos |
| **Invocação** | Lacaios (limite de 8–12 para custo de performance) |
| **Marca / Maldição** | Debuff em inimigos selecionados |
| **Presença (Aura)** | Efeito permanente, custa Espírito |

### 7.3 Modos de mira (por gema)

`Mais próximo` · `Mais denso (maior cluster)` · `Em frente ao movimento` · `Aleatório na tela` · `Inimigo mais forte` · `Ao redor` · `No cursor (mira manual)`.

O modo de mira é parte da identidade da gema e pode ser alterado por suportes (ex.: "Caçador" muda o alvo para o mais forte).

### 7.4 Gemas de suporte

Cada suporte modifica *como* a skill funciona. Tem **Custo de Ciclo** (multiplicador de cooldown) — substitui o "custo de mana" do PoE, mantendo o trade-off: mais efeitos = skill mais lenta.

| Categoria | Exemplos |
|---|---|
| **Quantidade** | Projéteis Múltiplos, Eco (repete), Cascata |
| **Trajetória** | Corrente, Bifurcação, Perfuração, Ricochete |
| **Dano** | Fogo/Gelo/Raio Adicionado, Potência Brutal (+dano, +lento), Cadência (−dano, +rápido) |
| **Área** | Área Ampliada, Concentração (área menor, mais dano) |
| **Crítico** | Foco Crítico, Golpe Letal |
| **Utilidade** | Sanguessuga, Gatilho em Morte, Lentidão em Acerto |
| **Conversão** | Físico→Fogo, Fogo→Gelo… |

Regras:
- Cada suporte tem **etiquetas** que definem em quais skills ele funciona (ex.: Perfuração só em Projétil).
- Um suporte só pode estar uma vez por skill.
- Alvo de conteúdo v1.0: **36 gemas ativas (12 por atributo), 40 suportes** (PoE 1 tem ~250 ativas e ~270 suportes; PoE 2, ~240 e ~550; escopo para 1 dev/equipe pequena é bem menor). O catálogo completo dos dois jogos, o critério de corte e a lista proposta estão no **Apêndice D**.

### 7.5 Obtenção de gemas

- **Gemas Brutas** (como as "uncut gems" do PoE 2): dropam em runs e o jogador as grava no hub, escolhendo *qual* skill/suporte vira. Reduz frustração de RNG sem eliminar a caça.
- **Qualidade (0–20%)**: moeda específica melhora; dá bônus pequeno na gema.
- **Gemas específicas** podem dropar de chefes/Atlas e de recompensas de Codex.

### 7.6 Nível de gema (na run)

- Cada gema começa no nível 1 da run e vai até o **8** via cartas de level-up (modelo VS), com bônus de +1~+3 vindo de itens/árvore.
- Os níveis mudam números *e* destravam marcos (ex.: nível 4 = +1 projétil base, nível 8 = elegível para Evolução).

### 7.7 Evoluções

> **Regra:** Gema ativa no **nível 8** + os **2 suportes da receita** equipados nela + abrir o **Baú de Relíquia** (chefe de 10:00, ou Relíquia de elites em mapas avançados) → a skill evolui.

- A skill evoluída **absorve** os 2 suportes da receita (o efeito vira permanente na gema), **liberando 2 sockets**. É o equivalente ao "libera slot" do VS e mantém a curva de poder crescendo.
- Receitas são **descobertas** (Codex): ficam como "???" até a primeira evolução. Guia em jogo dá pistas (lição do Vital Shell: guia sempre acessível, inclusive nos menus).
- Exemplos no Apêndice A.

### 7.8 Sinergias entre skills

Etiquetas e gatilhos conectam skills entre si (ex.: "Congelar" + "Estilhaçar", "Marca" + "Dano em marcados"), seguindo a filosofia do VS de que builds coerentes são mais fortes que coleções.

---

## 8. Progressão do personagem

### 8.1 Níveis

- **Nível de personagem:** 1–60. XP vem do fim da run (tempo, kills, chefe). Cada nível dá **1 ponto passivo** (59 total) + **12 pontos** de desafios de campanha/Atlas = ~71 pontos no v1.0.
- **Nível da run (ephemeral):** 1–~40, reseta a cada run (§10).

### 8.2 Classes (v1.0: 3)

| Classe | Atributo | Identidade | Ascendências |
|---|---|---|---|
| **Vanguarda** | Força | Corpo a corpo, vida alta, golpes em área | **Colosso** (armadura/regen), **Carniceiro** (sangramento, execução) |
| **Caçadora** | Destreza | Projéteis, armadilhas, mobilidade | **Atiradora Fantasma** (múltiplos projéteis), **Mestra das Armadilhas** |
| **Arcanista** | Inteligência | Magias elementais, escudo de energia | **Tempestuário** (raio/choque), **Invocador** (lacaios) |

Classe = **ponto de partida na árvore + ascendência + gema inicial**. Qualquer classe pode usar qualquer gema, desde que cumpra os requisitos de atributo (caminho aberto para híbridos).

### 8.3 Árvore passiva

- **~300 nós** no v1.0 (o PoE tem mais de mil; o escopo é reduzido de propósito para ser legível e fazível). O protótipo tem 183 nós em 19 aglomerados.
- **Molde PoE 1 e PoE 2 (pesquisa de 15/11/2026).** O que trouxemos de cada um:
  - *PoE 2:* "estradas de atributo" — nós de viagem em que o jogador escolhe +Força, +Destreza ou +Inteligência. Aqui o nó de atributo é alocado com o atributo da região e trocado de graça com um clique (`chr.tree_attr`).
  - *PoE 1 e 2:* aglomerados de nós pequenos que levam a notáveis, com mais de uma entrada; keystones nas pontas, cada uma mudando uma regra com uma contrapartida clara.
  - *Ficou de fora:* Masteries do PoE 1 (seleção de bônus por aglomerado), Weapon Set Points do PoE 2 (não temos troca de arma), joias de aglomerado e Timeless. São bons candidatos para o pós-v1.0.
- **Layout:** três regiões (Força 150°, Destreza 30°, Inteligência 270°) em volta de um núcleo. Cada região tem tronco, 2 aglomerados internos, 2 externos e 1 **distante** no fim do eixo (Comando, Peste, Saber Arcano). Entre as regiões ficam 3 pontes (Chamas, Maestria, Engenhos).
- **Tipos de nó:** atributo (estrada, não conta para Afinidade), pequeno (+stat), notável (efeito maior), **keystone** (muda regra do jogo, com contrapartida), **soquete de joia** (pós-protótipo).
- **Keystones (11), adaptadas para skills automáticas:**
  - *Pacto de Sangue* (sem regen, só sanguessuga) e *Alma de Vidro* (50% Mais dano, 50% Menos vida).
  - *Tempestade Perpétua* (skills trocam de elemento ciclicamente) e *Imortal Frágil* (1º dano negado, depois 15% Mais dano recebido).
  - *Técnica Resoluta* (nunca crítico, 30% Mais dano). Do Resolute Technique.
  - *Reflexos de Ferro* (esquiva vira armadura). Do Iron Reflexes.
  - *Inoculação do Caos* (vida 1, imune a Caos, 30% Mais escudo). Do Chaos Inoculation.
  - *Avatar do Fogo* (todo dano não-Caos vira Fogo, 20% Mais dano de fogo). Do Avatar of Fire.
  - *Postura Inabalável* (sem esquiva, 25% Menos dano recebido). Do Unwavering Stance do PoE 2, que proíbe o dodge roll.
  - *Pacto da Chama Negra* (Fogo vira Caos, 20% Mais dano de Caos). Do Blackflame Covenant.
  - *Oásis* (sem frasco utilitário, frascos de vida mais fortes). Do Oasis do PoE 2.
- **Afinidade:** cada aglomerado alocado empurra os Boons e cartas da run para aquele tema (§10.2). A árvore influencia o jogo *dentro da run* mesmo sem número. Etiquetas: Fogo, Gelo, Raio, Caos, Físico, Crítico, Projétil, Área, Lacaios, Defesa, Escudo, Mobilidade, Genérico.
- **Respec:** gratuito até o nível 20; depois custa uma moeda barata ("Lágrima de Arrependimento"). Evita o problema do PoE de ter *builds ruins sem retorno* sem eliminar a decisão. Trocar o atributo de um nó de estrada é sempre grátis.
- **Ferramentas obrigatórias:** busca de nós, destaque de caminho, simulação de "o que muda no meu DPS?" antes de confirmar, e planejador de build.

### 8.4 Ascendência

Cada classe tem duas Ascendências, e **cada uma tem sua própria árvore pequena**, no molde das árvores de Ascendência do PoE: um nó menor abre cada notável e os notáveis mais fortes ficam no fim dos ramos.

- **Pontos:** 2 por chefe de bioma derrotado, até 8 (o PoE também usa 8 pontos, ganhos em 4 Provações de 2 pontos).
- **Forma:** raiz → dois ramos. Em cada ramo: nó menor → notável → notável → nó menor → **ápice**. São 10 nós e 8 pontos, então os dois ramos nunca cabem inteiros: fechar um ramo custa 5 pontos e sobram 3 para o outro.
- **Troca:** as duas Ascendências da classe guardam nós separados; trocar a ativa é grátis e só a ativa vale na run. Reembolsar um nó segue a regra da árvore (grátis até o nível 20, depois 1 Lágrima) e só vale para nós sem filho alocado.
- **UI:** botão "Abrir árvore de Ascendência" no painel da Árvore abre uma janela com abas das duas Ascendências, a árvore desenhada, o nó em foco e os botões de ativar e reembolsar.

| Ascendência | Ramo A (ápice) | Ramo B (ápice) |
|---|---|---|
| Colosso | Pele de Pedra → Muralha Viva → **Inabalável** (15% Menos dano recebido, +1 carga de frasco) | Sangue Antigo → Titã → **Passos Sísmicos** (onda de choque a cada 3 s andando) |
| Carniceiro | Lâmina Serrilhada → Execução → **Massacre** (acúmulos por abate, 3% Mais dano cada, máx. 10) | Festim → Frenesi de Sangue → **Banquete** (abates curam 1% da vida) |
| Atiradora Fantasma | Mãos Rápidas → Salva Fantasma → **Chuva Fantasma** (salva extra a cada 6 s) | Olho Morto → Vento nas Costas → **Tiro na Nuca** (+40% multiplicador, 20% Mais dano de projétil) |
| Mestra das Armadilhas | Pólvora Fina → Engenhos Encadeados → **Arsenal Completo** (25% Mais dano de armadilha/totem) | Passo Leve → Campo Minado → **Rastro de Minas** (3 minas na esquiva) |
| Tempestuário | Condutor → Sobrecarga → **Céu Partido** (raio a cada 4 s) | Olho da Tempestade → Arco Voltaico → **Tempestade Encarnada** (nova de raio na esquiva) |
| Invocador | Mestre dos Mortos → Vínculo Sombrio → **Exército sem Fim** (+1 lacaio, 20% Mais dano de lacaios) | Égide das Almas → Legião de Ossos → **Pacto Sombrio** (30% Mais dano por 4 s a cada 10 s com lacaios) |

### 8.5 Joias

Itens que ocupam soquetes de joia da árvore, com afixos de "pequenas árvores" (ex.: "+X% de dano de projétil para nós alocados perto desta joia"). Alvo de crafting avançado.

---

## 9. Itens, afixos e crafting

### 9.1 Slots de equipamento (8)

Arma · Mão secundária (escudo/foco/aljava) · Capacete · Armadura · Botas · Amuleto · Anel × 2 — mais **Frasco ×2** e **Joias** (nos soquetes da árvore).

### 9.2 Raridades

| Raridade | Afixos | Observação |
|---|---|---|
| **Normal** | 0 | Só implícito |
| **Mágico** | até 1 prefixo + 1 sufixo | |
| **Raro** | até 3 prefixos + 3 sufixos | Alvo principal de crafting |
| **Único** | Fixos e especiais | Alteram regras do build. Os **Únicos de Habilidade** (§9.8) também dão uma skill com engastes de suporte |

### 9.3 Afixos

- **Prefixos:** geralmente ofensivos/de pool (dano, vida, escudo, armadura).
- **Sufixos:** utilitários/atributos (resistências, atributos, velocidade, crítico).
- **Tiers T1–T5** por nível do item; peso de aparição definido em dados.
- ~60 afixos no v1.0; ~40 únicos com efeitos de build, dos quais **~10 são Únicos de Habilidade** (§9.8; os 5 primeiros, um por chefe de bioma).
- **Base de item** determina implícito e tags. O tipo de arma define o "tipo" do ataque (Cajado, Arco, Espada, Adaga, Foco).

### 9.4 Moedas de crafting (original, ~10)

| Moeda | Efeito |
|---|---|
| **Centelha** | Normal → Mágico |
| **Brasa** | Mágico → Raro (adiciona afixo) |
| **Lapidar** | Adiciona afixo aleatório a Mágico/Raro com espaço |
| **Ruptura** | Rerrola todos os afixos de um Raro |
| **Anulação** | Remove um afixo aleatório |
| **Divindade** | Rerrola os valores numéricos dos afixos |
| **Selo** | Trava um afixo contra a próxima Ruptura/Anulação (reduz RNG ruim) |
| **Vínculo** | +1 socket de suporte em uma gema ativa (máx. 5) |
| **Cinzel** | +Qualidade em uma gema |
| **Fortuna** | Aposta: Normal → Único ou destruído |
| **Lágrima de Arrependimento** | Reembolsa 1 ponto da árvore |

### 9.5 Bancada do Artesão (determinística)

Crafting garantido, mas caro e limitado: pagar moeda para **adicionar um afixo escolhido** (1 por item, tiers baixos) ou **remover** um afixo. Garante um piso de qualidade e cumpre o pilar "profundidade opcional": jogador casual melhora itens sem decorar o sistema.

### 9.6 Loot na run (sem interromper o fluxo)

- Itens aparecem no chão com **cor e feixe de luz por raridade** e som por raridade (feedback PoE).
- **Auto-coleta** por ímã (raio base + bônus). Nada de abrir inventário na run.
- **Filtro de loot** integrado e configurável: itens Normais e moedas baixas não aparecem.
- Tudo cai numa **Bolsa da Run** (capacidade grande); a triagem acontece na tela de loot após a run.
- Chefes e Raros soltam **"fontes de loot"** com explosão visual forte (momento de streamer).

### 9.7 Loja e venda

- **Mercador do hub:** compra/vende por Fragmentos (moeda de venda, rende de itens inúteis); câmbio fixo de moedas. Sem mercado entre jogadores.
- Venda em lote com regras de filtro ("vender todos os Normais e Mágicos sem afixos úteis").

### 9.8 Únicos de Habilidade

Uma família de Únicos que, além dos mods fixos, dá ao jogador uma **Habilidade de Item**: uma skill própria do item, com **engastes** onde se encaixam gemas de suporte. É a resposta do jogo às gemas de "linhagem" do PoE 2 (Apêndice D.5): o item vira um pedaço do loadout, e não só um pacote de números.

**Princípio:** cada Habilidade de Item transforma em ataque **uma ação que o jogador já faz** na run: levar dano, coletar XP, matar perto, o tempo passar ou esquivar. Nenhum botão novo, nenhuma decisão dentro da run (pilar 1: o VS é intocável). O jogador continua só andando e esquivando; o item lê o que ele faz e responde.

#### 9.8.1 Regras

| Regra | Definição |
|---|---|
| **Slot** | A Habilidade de Item não ocupa nenhum dos 4 slots de gema. Ela entra numa faixa própria, "Habilidades de Item", e conta para o teto de **6 skills** do §7.1 (4 gemas + até 2 itens). |
| **Limite** | No máximo **2 Únicos de Habilidade equipados** ao mesmo tempo. O terceiro não pode ser equipado (aviso na tela Personagem). |
| **Engastes** | Cada item vem com **2 engastes** de suporte. **Vínculo** acrescenta +1 (máximo **4**, um a menos que numa gema). |
| **Suportes** | Saem da mesma coleção das gemas: um suporte encaixado num item conta como "em uso", igual a um encaixado numa gema. Tirar é grátis no hub. **Tirar o item do corpo** (desequipar, trocar ou vender) devolve os suportes à coleção automaticamente; nada se perde. |
| **Etiquetas** | Cada habilidade tem etiquetas (projétil, área, nova, lacaio…), e os suportes seguem a mesma regra de etiqueta das gemas (§7.4). |
| **Gatilhos proibidos** | **Gatilho em Morte**, **Gatilho na Esquiva** e **Gatilho em Crítico** não entram: a habilidade já tem gatilho próprio, e dois gatilhos encadeados viram laço difícil de balancear e de ler. |
| **Nível** | Começa no 1 a cada run e sobe sozinho, **+1 a cada 5 níveis da run** (nível 8 no nível 35). Não usa cartas de level-up, para não diluir o baralho das gemas. Afixos "+nível de gemas de <etiqueta>" valem se a etiqueta bater (mesmo teto das gemas). |
| **Dano** | Cresce **+22% por nível**, como as gemas (`GEM_LEVEL_DMG`). **Qualidade** e **Cinzel** funcionam como numa gema (máx. 20%). |
| **Marco do nível 8** | Habilidades de Item **não evoluem**. No nível 8 destravam um **Despertar** fixo, descrito em cada item. |
| **Na run** | A carta **Fragmento de Suporte** (§10.1) também pode ir num engaste livre do item (só naquela run), respeitando as etiquetas e sem suportes de gatilho. |
| **Obtenção** | Os 5 primeiros são **um por chefe de bioma**. A primeira vitória sobre o chefe de um bioma em **Tier 3 ou mais** garante o Único dele; depois, 4% por chefe. **Fortuna nunca cria** Únicos de Habilidade, e moedas de afixo não funcionam neles. |
| **Contrapartida** | Todo Único de Habilidade tem um mod negativo ligado ao próprio gatilho, para que montar o build em volta dele custe alguma coisa. |
| **Alvo de poder** | No nível 8, com 2 suportes, a habilidade deve render **15–25% do dano** de um build médio: complementa as gemas, não substitui. |

#### 9.8.2 Os 5 primeiros

Cada um tem um gatilho diferente, e eles se espalham por slots e atributos diferentes, para que nenhum build precise de todos.

| Único | Base / slot | Chefe | Gatilho | Habilidade | Etiquetas |
|---|---|---|---|---|---|
| **Couraça do Guardião** | Couraça · Armadura | Guardião das Ruínas | Levar dano | Represália de Pedra | nova, projétil, área, ataque, físico |
| **Ventre da Mãe do Lodo** | Amuleto de Jade · Amuleto | Mãe do Lodo | Coletar XP | Ninhada | lacaio, caos, área, magia |
| **Lanterna do Arquivista** | Orbe Focal · Mão secundária | Arquivista Morto | Matar perto | Almas Arquivadas | orbital, projétil, caos, magia |
| **Elmo do Vigia** | Elmo de Ferro · Capacete | Vigia das Cinzas | Tempo (contínuo) | Farol das Cinzas | feixe, área, fogo, magia |
| **Passos do Sem-Rosto** | Botas de Couro · Botas | O Sem-Rosto | Esquivar | Fenda do Vazio | nova, área, caos, magia |

---

**1. Couraça do Guardião** — *"Cada golpe que a pedra aguenta, ela devolve."*

- **Mods fixos:** +250 de Armadura · +12% de Vida máxima · **Regeneração de Vida 50% menor** (contrapartida: o combustível é apanhar, e a cura precisa vir de outro lugar).
- **Represália de Pedra:** todo dano recebido (antes da Armadura) enche o **Rancor**. Quando o Rancor chega a **15% da Vida máxima**, ele esvazia e solta um anel de **10 lascas de pedra** em todas as direções. Cada lasca causa **8 de dano físico + 1 por cada 25 de Armadura** e empurra quem acerta. Intervalo mínimo de 1,5 s entre duas Represálias.
- **Despertar (nível 8):** *Represália Dupla*: 0,4 s depois do primeiro, sai um segundo anel com o dobro do alcance.
- **Suportes que combinam:** Projéteis Múltiplos (+2 lascas), Perfuração, Eco, Cascata, Repulsão, Potência Brutal e **Sanguessuga** (fecha o laço: o tanque se cura apanhando, o que compensa a contrapartida).
- **Para quem:** Vanguarda Colosso, builds de Armadura que preferem ficar no meio da horda a fugir dela.

**2. Ventre da Mãe do Lodo** — *"Ela nunca esteve sozinha. Agora você também não."*

- **Mods fixos:** +20 de Destreza · +15% de dano de Caos · **30% menos raio de coleta** (contrapartida: o ímã encolhe justamente no que alimenta o item, e o jogador precisa ir buscar o XP).
- **Ninhada:** cada orbe de XP coletado enche o Ventre. A cada **12 orbes**, nascem **3 sanguessugas do lodo**: lacaios minúsculos e rápidos (30 de vida, duram 8 s) que grudam no inimigo mais próximo e causam **4 de Caos por segundo** e 20% de lentidão. Ao morrer ou expirar, estouram em área pequena (1,5 m, 10 de Caos). Máximo de 12 vivas.
- **Despertar (nível 8):** *Ninhada Real*: a cada 3ª ninhada nasce também uma **Sanguessuga-Mãe** (150 de vida) que provoca a horda por 4 s e solta 3 filhotes ao morrer.
- **Suportes que combinam:** Lacaios Robustos, **Instabilidade** (o estouro fica maior), Caos Adicionado, Veneno, Definhar, Proliferação, Lentidão em Acerto.
- **Para quem:** Caçadora de veneno/caos e Invocador. A Ninhada é a única fonte de lacaios fora da árvore de Inteligência.

**3. Lanterna do Arquivista** — *"Nenhum nome se perde. Só muda de prateleira."*

- **Mods fixos:** +40 de Escudo de Energia · +20% de dano de Caos · **15% menos Vida máxima**.
- **Almas Arquivadas:** inimigos que morrem a até **7 m** de você deixam uma alma que passa a orbitar em volta (máximo de 10). A cada **5 s**, todas as almas disparam juntas como projéteis teleguiados que buscam o **inimigo mais forte** (chefe e elites primeiro), causando **6 de Caos** cada. Com as 10 almas, a salva vira **Página Final**: as almas perfuram tudo e causam 50% mais dano.
- **Despertar (nível 8):** *Índice dos Mortos*: as almas em órbita também causam dano por contato (30% do dano) e o limite sobe para 16.
- **Suportes que combinam:** Projéteis Múltiplos, Corrente, Bifurcação, **Ricochete**, Retorno, Caos Adicionado, Definhar, Foco Crítico.
- **Para quem:** quem fica perto da horda e precisa de dano em alvo único contra chefes. É o oposto do bot que só foge: recompensa lutar de perto.

**4. Elmo do Vigia** — *"No deserto de cinzas, só enxerga quem carrega a luz."*

- **Mods fixos:** +60 de Armadura · +25% de dano de Fogo · **−25% de Resistência a Fogo**.
- **Farol das Cinzas:** uma lanterna no elmo projeta um **feixe** de 8 m de comprimento e 1 m de largura que gira em volta de você, uma volta a cada **4 s**. Quem o feixe toca recebe **6 de Fogo** e fica **Exposto** por 3 s (+10% de dano recebido). O feixe também **ilumina**: no Deserto e com o mod *Escuridão*, a área varrida fica visível.
- **Despertar (nível 8):** *Dois Faróis*: um segundo feixe, oposto ao primeiro.
- **Suportes que combinam:** Área Ampliada (feixe mais longo e largo), Concentração (mais estreito, mais dano), Cadência (gira mais rápido), Duração Prolongada (Exposto dura mais), Penetração Elemental, **Conversão Elemental** (farol de gelo que lentifica) e Proliferação.
- **Para quem:** qualquer classe. Etiqueta nova, **feixe**: Eco não entra (não teria efeito), e os suportes de área entram pela etiqueta *área*.

**5. Passos do Sem-Rosto** — *"Ele não anda. Ele chega."*

- **Mods fixos:** +15% de velocidade de movimento · +25% de Recuperação da Esquiva (20% menos recarga) · **−100% de Invulnerabilidade da Esquiva** (contrapartida: o teleporte tira você do lugar, mas não protege no caminho).
- **Fenda do Vazio:** a esquiva vira um **salto de 4 m** (teleporte) e abre uma fenda no **ponto de partida**. A fenda puxa os inimigos num raio de 4 m para o centro durante 1,5 s e então colapsa, causando **20 de Caos** em área.
- **Despertar (nível 8):** *Duas Portas*: uma fenda menor (metade do raio e do dano) também se abre no ponto de chegada.
- **Suportes que combinam:** Área Ampliada, **Cascata** (três fendas menores em linha), Eco (colapsa duas vezes), **Duração Prolongada** (puxa por mais tempo), Caos Adicionado, Definhar, Maldição em Acerto, Execução.
- **Para quem:** builds de área que precisam da horda agrupada. A fenda junta os inimigos para Chuva de Flechas, Bomba de Gelo e Terremoto, e essa sinergia entre skills é o que o §7.8 pede.

#### 9.8.3 UI e implementação

- **Hub, tela Gemas:** uma faixa "Habilidades de Item" abaixo dos 4 slots, com o ícone do item, as etiquetas, o gatilho, o Despertar e os engastes (mesmo seletor de suporte das gemas).
- **Hub, tela Personagem:** o tooltip do Único mostra a habilidade. Equipar um terceiro Único de Habilidade é bloqueado com aviso.
- **HUD:** os slots de item ficam com borda dourada. A barra inferior mostra a **carga do gatilho** (Rancor, Ventre, almas, posição do feixe, fenda pronta), no lugar do cooldown.
- **Codex:** uma página por Único de Habilidade, com o chefe que o solta.
- **Ícones e malhas:** pelo criador de equipamento (`tools/character_maker.tscn`, aba Equipamentos), com receitas próprias por único (variações das bases).
- **Dados:** em `ItemDB.UNIQUES`, a entrada ganha `"skill": "<id>"`. Uma tabela nova, `DB.ITEM_SKILLS`, guarda etiquetas, gatilho, parâmetros e Despertar no mesmo formato de `DB.GEMS`. O item salvo guarda `sockets` e `supports`.
- **Run:** `run/skills.gd` cria um slot com origem "item". Os gatilhos vêm de eventos que a simulação já produz ou precisa expor: dano recebido pelo jogador, coleta de XP, morte de inimigo com posição (o mesmo evento que os cadáveres do Apêndice D usam), esquiva e um relógio contínuo para o feixe.
- **Mecânicas novas que estes 5 exigem:** projétil teleguiado ao inimigo mais forte, feixe giratório, puxão em área (*pull*), teleporte na esquiva e lacaio que gruda no alvo.

> **Status (15/11/2026): implementado no protótipo.**
> - **Dados:** `ItemDB.UNIQUES` (com `skill` e `boss`) e `ItemDB.ITEM_SKILLS` (`items/item_db.gd`).
> - **Regras:** `GameState` (engastes, limite de 2, suportes em uso, loadout).
> - **Comportamento:** `run/item_skills.gd`, ligado a `skills.gd`, `run.gd` e `player.gd`.
> - **Interface:** faixa na tela de Gemas, slots dourados no HUD, tooltip e ícone/malha próprios (`uniq_<id>` no criador de equipamento).
> - **Drop:** o chefe solta o Único do bioma (primeira vitória em Tier 3+, depois 4%).
>
> Simplificações do protótipo:
> - O "teleguiado" das almas mira a posição do inimigo mais forte no disparo.
> - O "puxão" da fenda e a provocação da Sanguessuga-Mãe usam o chamariz da simulação, que é um só e também é usado pelo Golem: o mais recente vence.
> - O feixe acerta a fatia varrida a cada 0,1 s, então cada inimigo leva um acerto por volta.
>
> Medido com o bot (60 s, nível 1–2 das habilidades): Almas e Ninhada ficaram em 12–30% do dano e o Farol em ~40–50% (já reduzido de 12 para 6). Represália e Fenda dependem de apanhar e de esquivar, que o bot quase não faz: ~25% e ~10% em Tier 6, perto de 0 em Tier 1–3. O equilíbrio continua pendente de playtest humano.

---

## 10. Camada da run: level-up, Boons, relíquias, Maldição

### 10.1 Level-up (cartas)

- Cada nível pausa e oferece **3 cartas** (4 com Sorte). Opções de **Reroll** (2/run), **Banir** (2/run) e **Pular** (ganha ouro/XP bônus) — as ferramentas que o VS usa para dar controle.
- **Tipos de carta:**
  - **Nível de Gema:** sobe uma gema equipada (peso alto se estiver perto do nível 8 e com receita montada).
  - **Nova Skill:** uma gema da **Bolsa de Gemas** entra num slot livre.
  - **Fragmento de Suporte:** um suporte *temporário* (só nesta run), encaixável num socket livre. Dá variedade fora do loadout.
  - **Boon:** efeito passivo da run (ver abaixo).
  - **Consumível:** cura, ímã de gemas, explosão, etc.
- **Peso das cartas:** 60% do loadout, 30% pela **Afinidade** da árvore, 10% "coringa".

### 10.2 Boons

Passivos de run (+Área, +Dano Crítico, Regen etc.), com **níveis 1–5** como os passivos do VS, e raridades (Comum/Raro/Épico). O conjunto muda por Afinidade.

### 10.3 Altar de 5:00 e Baú de Relíquia de 10:00

- **Altar (5:00):** escolher 1 de 3 Boons grandes (ex.: "todas as skills de fogo disparam um projétil extra a cada 10 s").
- **Relíquia (10:00):** evolução (§7.7).

### 10.4 Maldição

Escala de risco voluntária, como o Curse do VS, mas em múltiplos níveis. Antes da run, o jogador escolhe 0–5 níveis de Maldição (inimigos mais fortes/rápidos, mais loot e raridade). No Prolongamento ela sobe automaticamente.

### 10.5 Evitar o "mesmo build sempre"

Proibido para o design de cartas: sempre-ótimas (sem trade-off). Auditar com a simulação de balance (§16.9). Cada carta forte deve ter custo (ex.: "+40% dano, −20% velocidade de movimento").

---

## 11. Inimigos e Diretor de Ondas

### 11.1 Arquétipos

| Arquétipo | Papel | Custo no Diretor |
|---|---|---|
| **Enxame** | Corpo fraco, aos milhares | 1 |
| **Brutamontes** | Lento, resistente, derruba o jogador | 8 |
| **Atirador** | Ataque à distância, telegrafado | 6 |
| **Xamã** | Buffa/cura aliados, prioridade de alvo | 12 |
| **Explosivo** | Corre e detona | 4 |
| **Invocador** | Gera enxames | 15 |
| **Raro** | Elite com 1–3 afixos (§11.2) | 40 |
| **Chefe** | Encontro com fases | — |

~25 tipos no v1.0 distribuídos em 5 bioma-famílias.

### 11.2 Afixos de Raro (elites)

Cada Raro tem 1–3 afixos de uma lista, e eles são **a principal forma de variar runs** sem criar mais modelos:
`Veloz` · `Escudado` · `Explosivo ao morrer` · `Invocador` · `Teleporte` · `Aura de Lentidão` · `Rastro Ardente` · `Reflexo` · `Regenerador` · `Chamador de Tempestades`.

### 11.3 Diretor de Ondas e eventos

Um **orçamento de ameaça** por segundo é gasto escolhendo arquétipos. Além disso, o Diretor agenda **Eventos** (~1 a cada 90 s):

| Evento | Descrição |
|---|---|
| **Cerco** | Anel de inimigos que se fecha |
| **Estouro** | Estouro de boiada em linha reta, telegrafado |
| **Chuva de Dardos** | Atiradores em toda a borda |
| **Emboscada** | Spawn atrás do jogador após um ruído |
| **Pacto** | Raro + enxame protegido por totem que precisa ser destruído |
| **Maré** | Onda contínua de uma só direção |

Eventos têm **cooldown de repetição** (não repetir o mesmo seguidamente) e são ponderados pelo bioma e mods do mapa.

### 11.4 Chefes

- 5 chefes no v1.0 (um por bioma) + 1 chefe de pináculo.
- Cada chefe de bioma solta o seu **Único de Habilidade** (§9.8.2): garantido na primeira vitória em Tier 3 ou mais, depois 4%.
- 2–3 fases, ataques telegrafados no chão, arena com mecânica própria.
- Anti-instakill (regra §6.6).
- Chefe de 10:00 tem barra de vida grande e "Anoitecer" no fim de 12:00 para evitar kitar para sempre.

### 11.5 Escala e orçamento de horda

Alvo de inimigos vivos (Tier 1), tetos para perfomance:

| Tempo | Vivos (alvo) |
|---|---|
| 0:00 | 40 |
| 2:00 | 250 |
| 4:00 | 600 |
| 6:00 | 1.100 |
| 8:00 | 1.800 |
| 10:00 | 2.200 + chefe |
| Teto duro (v1.0) | 4.000 |
| Meta estendida | 10.000 (mapas altos / hardware recomendado) |

---

## 12. Campanha, Atlas e endgame

### 12.1 Campanha "A Descida" (tutorial longo, ~90–120 min)

- 3 atos × 3 mapas (~10–12 min cada), cada ato com chefe.
- Ensina gradualmente: movimento → level-up → gemas → suportes → loot → crafting → árvore → Atlas.
- Recompensas fixas: gemas iniciais, 12 pontos de árvore, desbloqueio da bancada e da ascendência.
- Narrativa leve: textos curtos, sem cutscenes.

### 12.2 Atlas (endgame)

- Grafo de nós em **5 biomas**, cada nó um mapa com **Tier 1–10** (v1.0).
- Cada run consome uma **Chave de Mapa**. Se o jogador ficar sem, o Cartógrafo vende Chaves T1 baratas (impede soft-lock).
- **Atlas passivo** (~30 nós): especializa o que dropa e o que aparece (mais Chaves de um bioma, mais gemas, mais Raros…).

### 12.3 Chaves de Mapa

| Raridade | Mods | Efeito |
|---|---|---|
| Normal | 0 | Base |
| Mágica | 1–2 | Pequeno bônus |
| Rara | até 6 | Grande aumento de risco e recompensa |

**Estatísticas da chave:** Quantidade de loot, Raridade de loot, Tamanho dos packs. Craftáveis com as mesmas moedas (Ruptura, Selo etc.), reaproveitando o conhecimento de crafting de itens.

### 12.4 Mods de mapa (~40 no v1.0)

| Categoria | Exemplos |
|---|---|
| **Monstros** | Mais vida, +1 afixo nos Raros, mais Atiradores |
| **Ambiente** | Chão em chamas, escuridão (visão menor), arena que encolhe |
| **Jogador** | Resistências −15%, sem frasco, dodge com cooldown maior |
| **Recompensa** | Baús extras, chance de Relíquia extra |

Mods **mudam como a run é jogada**, não só números: foi a principal reclamação do gênero (mesma coisa por 20 min).

### 12.5 Pináculo

Chefe final (*O Trono Cinzento*) acessado com 4 fragmentos de chefes de bioma. Primeiro desafio real de build.

### 12.6 Modos extras (pós-v1.0)

- **Hardcore:** morte apaga o personagem.
- **Ligas sazonais:** regras alteradas por ~3 meses (modelo de PoE) — fonte de retenção barata se o jogo pegar.
- **Desafio diário:** semente fixa, ranking.
- **Co-op local/online** (a comunidade pede; ver §20).

---

## 13. Economia e números iniciais de balanceamento

> **Todos os números abaixo são pontos de partida para tuning.** O objetivo é ter uma curva coerente desde o dia 1 para testar.

### 13.1 Curva de XP da run

```
XP para o próximo nível (n) = 6 + 5·n + 0,4·n²
Total até nível 40 ≈ 12.350 XP
XP por kill: Enxame 1,5 · Brutamontes 6 · Raro 30 · Chefe 400
Meta: nível 38–42 ao fim de uma run T1 com ~7.000–9.000 kills
```

### 13.2 Escala de inimigos

```
Vida(t, tier) = Vida_base × (1 + 0,15 · t_min) × 1,35^(tier − 1)
Dano(t, tier) = Dano_base × (1 + 0,10 · t_min) × 1,25^(tier − 1)
```

Enxame base 8 de Vida: uma Bola de Fogo nível 1 (≈10 de dano) mata de uma vez. Tier 10 ≈ 20× mais vida que Tier 1.

### 13.3 Curva de poder alvo

| Fase | Sensação desejada |
|---|---|
| 0–2 min | Sobrevivência apertada; cada carta importa |
| 2–6 min | Poder explode; primeira "limpeza de tela" |
| 6–10 min | Pressão cresce junto; build testado por eventos e Raros |
| 10–12 min | Chefe como exame final do build |

**Regra de design:** persistente (itens/árvore) ≈ **30–40% do poder** no fim da run; **camada da run (cartas/evolução) ≈ 60–70%**. Se o item virar 90% do poder, o jogo perde o fluxo de VS; se virar 10%, o crafting deixa de importar.

### 13.4 Orçamento de loot (por run T1)

Ver §4.3. A raridade e quantidade sobem com Tier, Chave e Maldição. Chance de Único: ~1 em 20 runs T1 (tunar).

### 13.5 Proteções contra "inflação"

- Soft caps em resistências (75%), crítico, redução de cooldown (máx. −60%).
- Mods de mapa de Tier alto escalam mais depressa que o ganho médio de poder.
- Sem moedas de conta de crescimento infinito.

---

## 14. Mundo, arte e áudio

### 14.1 Mundo

**As Terras Cinzentas:** um reino devastado onde condenados são lançados para morrer. O jogador é um Exilado que descobre que a cada morte os ecos voltam mais fortes. Tom sombrio, humor seco opcional (Megabonk provou que humor ajuda a ter identidade, mas aqui o foco é atmosfera).

**Biomas (v1.0):**
1. Ruínas Cinzentas (tutorial; ruínas e névoa)
2. Pântano Podre (lentidão no chão, gás)
3. Catacumbas (corredores, armadilhas)
4. Deserto de Cinzas (tempestades, visão reduzida)
5. O Abismo (arena que encolhe, vazio)

### 14.2 Direção visual

- **Low-poly com shader PSX** (jitter de vértices, texturas sem filtro, dithering). Diferencia de "sprite 2D reskin" (lição do Vital Shell) e é barato de produzir.
- **Legibilidade em primeiro lugar:** silhuetas fortes por arquétipo; cor = tipo de dano (Fogo laranja, Gelo ciano, Raio amarelo, Físico branco, Caos roxo); inimigos em paleta mais fria/escura que os efeitos do jogador.
- **Orçamento de VFX:** efeitos grandes em *shader* e MultiMesh; partículas GPU limitadas por skill; slider de densidade.

### 14.3 Áudio

- **Música dinâmica** em camadas pelo nível de ameaça (ambiente → percussão → coral no chefe).
- **Sons por raridade de item** (identificáveis de olhos fechados), como PoE.
- **Limite de vozes simultâneas** e ducking; sons de hit agrupados (milhares de mortes não podem virar ruído).
- Feedback de level-up e evolução como "momentos de música".

---

## 15. UI/UX e acessibilidade

### 15.1 HUD da run

- **Globo de Vida** (esquerda) e **Escudo/Frascos** (direita), estilo ARPG.
- Barra de XP no topo, timer e indicador do próximo evento/chefe.
- **Dica de evolução:** ícone sutil quando uma gema está perto do nível 8 com a receita possível.
- **Habilidades de Item** (§9.8): slots com borda dourada ao lado dos de gema; a barra mostra a carga do gatilho (Rancor, almas, fenda pronta…) no lugar do cooldown.
- Números de dano agregados (limite por segundo), opção desligável.

### 15.2 Telas do hub

| Tela | Função |
|---|---|
| **Stash** | Abas compartilhadas, filtro e ordenação |
| **Personagem** | Equipamento + estatísticas detalhadas com tooltip de cálculo |
| **Gemas** | Estilo PoE 2: slots de skill, sockets de suporte, bolsa, faixa de **Habilidades de Item** com engastes (§9.8) |
| **Árvore passiva** | Pan/zoom, busca, simulação de DPS, desfazer |
| **Bancada do Artesão** | Crafting determinístico |
| **Mesa do Atlas** | Escolha de mapa, craft de Chave |
| **Codex** | Receitas descobertas, inimigos, mods, conquistas |
| **Boneco de treino** | Testar DPS (essencial para teorizar) |

### 15.3 Onboarding

- Campanha ensina um sistema por vez.
- **Guia interno** acessível (F1) em qualquer tela, inclusive no level-up.
- **Builds predefinidos** por classe ("Iniciante") para quem não quer decidir.

### 15.4 Acessibilidade

Modos para daltonismo, densidade de VFX, redução de flash, escala de UI, remapeamento completo, suporte a controle, opção de pausa em level-up automática, legendas visuais para sons importantes (telegrafia de chefe).

---

## 16. Arquitetura técnica no Godot

### 16.1 Versão e configuração

- **Godot 4.6 ou mais recente** (conferir a *stable* vigente ao iniciar). A 4.6 tornou o **Jolt** a física padrão de novos projetos 3D e o **Direct3D 12** o padrão no Windows.
- Renderizador **Forward+** como padrão; testar o **Mobile** como alternativa mais leve para hardware fraco/Steam Deck.
- **Linguagens:** GDScript para gameplay, UI e dados; **GDExtension em C++** para a simulação da horda (hot path). C# é alternativa viável se preferir; manter a fronteira de dados via arrays compactos em qualquer caso.

### 16.2 Princípio central: inimigos **não são nós**

Instanciar milhares de nós com `CharacterBody3D` não escala. A documentação oficial recomenda usar os **servidores** diretamente para milhares de instâncias e **MultiMesh** quando chegam a centenas de milhares; MultiMesh desenha tudo numa única chamada, com a ressalva de que não há culling por instância (usa visibilidade tudo-ou-nada). Relatos da comunidade mostram que `NavigationAgent3D` com avoidance por inimigo cai abaixo de 60 FPS na casa de ~350 inimigos.

**Arquitetura da horda (Structure of Arrays):**

```cpp
// sim/horde_state.h  (GDExtension C++)
struct HordeState {
    PackedFloat32Array pos_x, pos_z;     // posição 2D no plano
    PackedFloat32Array vel_x, vel_z;
    PackedFloat32Array hp, max_hp;
    PackedByteArray    type, state, flags; // tipo de inimigo, FSM, ailments
    PackedInt32Array   free_list;         // pool de índices livres
    int alive_count = 0;
};
```

- **Render:** um `MultiMeshInstance3D` por tipo de inimigo; transforms enviados com `RenderingServer.multimesh_set_buffer()` em uma chamada por frame (buffer linear).
- **Animação:** vertex shader com `INSTANCE_CUSTOM` (fase de animação, flash de dano, dissolve de morte); animação procedural/bobbing combina com o estilo PSX, evitando custo de skeletal.
- **Spatial hash:** grade de 1,5 m para (a) separação entre inimigos, (b) acerto de projéteis, (c) consultas de área das skills.
- **Movimento:** **flow field** em grade de 2 m recalculado a ~10 Hz ou ao jogador mudar de célula (BFS/Dijkstra multi-origem); inimigos só leem a direção da célula. Longe da tela, movimento barato em linha reta. Mais separação local via spatial hash.
- **Threads:** `WorkerThreadPool` para dividir o array em blocos (sem tocar a árvore de cenas).
- **Elites/Chefes:** poucos, podem ser `Node3D`/`CharacterBody3D` com `AnimationTree`.
- **Projéteis, gemas de XP, loot, números de dano:** mesmos princípios (arrays + MultiMesh, pools).

### 16.3 Física

- **Jolt** para jogador, cenário estático e chefes.
- Horda **fora do Jolt** (grade espacial própria). Hit-detection de skills com testes círculo/cone/linha contra a grade.

### 16.4 Arena e navegação

- **Arenas 2D-ish** (96×96 m) montadas de **chunks** modulares de 8 m com obstáculos, garantindo conectividade por flood-fill.
- A grade caminhável é gerada a partir dos chunks (sem baking de NavMesh em runtime); o flow field usa essa grade.
- Seeds por run para reprodutibilidade (`RandomNumberGenerator`).

### 16.5 Stats e modificadores

- `StatBlock` com pilha de modificadores: `flat`, `increased`, `more`, por tag; recalculado com **dirty flag**.
- Skills tiram um **snapshot** de stats ao disparar (comportamento previsível).
- O mesmo sistema atende itens, árvore, Boons, mods de mapa e suportes.

### 16.6 Dados

Tudo *data-driven* com `Resource` (.tres) e/ou JSON recarregável a quente:

`GemDef` · `SupportDef` · `EvolutionRecipe` · `AffixDef` (tiers, pesos, tags) · `ItemBaseDef` · `PassiveNodeDef` · `AscendancyDef` · `EnemyDef` · `RareAffixDef` · `MapModDef` · `BoonDef` · `EventDef`.

Validação automática (script) ao exportar: tags consistentes, receitas apontando para gemas existentes, pesos > 0.

### 16.7 Estrutura de pastas

```
res://
  core/        # autoloads: GameState, SaveSystem, EventBus, Rng, Settings
  sim/         # GDExtension: horda, projéteis, spatial hash, flow field
  combat/      # dano, stats, ailments, esquiva
  skills/      # gemas, suportes, evoluções, targeting
  items/       # itens, afixos, crafting, loot, filtro
  passives/    # árvore, ascendências, joias
  atlas/       # mapas, chaves, mods, geração de arena
  run/         # diretor, level-up, boons, chefes, eventos
  hub/         # cenas do hub e telas
  ui/          # HUD, menus, temas
  data/        # .tres / .json de conteúdo
  art/  audio/  shaders/
  tests/       # gdUnit4 / GUT
```

### 16.8 Save

- JSON versionado (`schema_version`) com migrações; itens como dicionários compactos (base, raridade, lista de (afixo, tier, valor, travado)).
- Backups rotativos (3 últimos). Auto-save ao voltar ao hub e ao fim da run.

### 16.9 Ferramentas de balanceamento

- **Cena Sandbox:** spawn de N inimigos, HP/dano editáveis, tempo acelerado.
- **Simulador headless** (`godot --headless`): roda builds pré-definidos contra a curva de runs, 1.000+ vezes, e gera CSV (tempo de sobrevivência, nível final, kills). Esta é a principal defesa contra as "armas-armadilha" do gênero.
- Overlay de debug: inimigos vivos, ms por sistema, drawcalls.

### 16.10 Orçamento de performance (60 FPS = 16,6 ms)

| Sistema | ms |
|---|---|
| Simulação da horda (multi-thread) | ≤ 4,0 |
| Render (MultiMesh, sombras limitadas) | ≤ 6,0 |
| Skills / projéteis | ≤ 2,0 |
| Física (Jolt) | ≤ 1,5 |
| UI + áudio | ≤ 1,5 |
| Folga | ≥ 1,6 |

Alvos: **4.000 inimigos vivos** em GPU de entrada (classe GTX 1060 / RX 580) a 60 FPS; **10.000** como meta no hardware recomendado (referência: o dev de Megabonk mirou 10.000 inimigos simultâneos, contra os ~300 do VS).

### 16.11 Build e CI

Exportação automatizada (GitHub Actions + export templates) para Windows/Linux; testes unitários nos sistemas de stats/loot/crafting (puros, sem cena).

---

## 17. Escopo, marcos e roadmap

### 17.1 Conteúdo do v1.0 (Early Access → 1.0)

| Conteúdo | Meta |
|---|---|
| Classes / ascendências | 3 / 6 |
| Gemas ativas / suportes | 39 / 40 (lista no Apêndice D; 3 de lacaio acrescentadas em 17/11) |
| Receitas de evolução | 12 |
| Nós de árvore passiva | ~300 |
| Afixos / Únicos | ~60 / ~40 (~10 Únicos de Habilidade) |
| Moedas de crafting | ~10 |
| Biomas | 5 |
| Tipos de inimigo / afixos de Raro | ~25 / 10 |
| Chefes (+ pináculo) | 5 (+1) |
| Mods de mapa | ~40 |
| Níveis de Tier | 10 |

### 17.2 Marcos

| Marco | Entrega | Critério de saída |
|---|---|---|
| **M0 — Protótipo técnico** | Jogador, câmera, 1.000+ inimigos em MultiMesh, 1 skill, flow field | 4.000 inimigos a 60 FPS no hardware mínimo |
| **M1 — Fatia vertical da run** | Run de 12 min: Diretor, level-up com cartas, 6 gemas, 8 suportes, 1 evolução, 1 chefe | Run divertida e legível em playtest cego |
| **M2 — Itemização** | Itens, afixos, loot e filtro, crafting, bancada, stash | Loop run → loot → craft → run funciona |
| **M3 — Árvore e classes** | Árvore completa, 3 classes, ascendência, Afinidade | Builds distintos entre classes |
| **M4 — Atlas** | Chaves, mods, Tier 1–10, Atlas passivo, Pináculo | Endgame com progressão clara |
| **M5 — Campanha e conteúdo** | Campanha, 5 biomas, chefes, conteúdo completo | Conteúdo v1.0 completo |
| **M6 — Polimento e EA** | Visual/áudio, UX, acessibilidade, balance, Steam | Lançamento em Early Access |

**Regra:** só avançar de marco se o anterior for divertido por si só. O M1 é o ponto de decisão go/no-go do projeto — se a run de 12 min não for boa sozinha, nenhum sistema PoE vai salvar.

### 17.3 Pós-lançamento

Co-op, Hardcore, ligas sazonais, desafio diário, novas classes/biomas, suporte a mods.

---

## 18. Riscos e mitigações

| Risco | Prob. | Impacto | Mitigação |
|---|---|---|---|
| **Complexidade sufoca o jogador** | Alta | Alto | Camadas separadas por momento; presets; guia interno; Artesão determinístico |
| **Perda do fluxo do VS** | Média | Alto | Nada de gestão de inventário na run; go/no-go em M1 |
| **Performance da horda em 3D** | Média | Alto | Arquitetura SoA + MultiMesh desde M0; sem nós por inimigo |
| **Poder dos itens trivializa ou irrelevante** | Média | Médio | Meta 30–40% / 60–70% (§13.3); simulador headless |
| **Gemas-armadilha / meta única** | Alta | Médio | Simulação automática; auditoria de cartas |
| **Mesmos 12 minutos repetitivos** | Alta | Alto | Eventos, afixos de Raros, mods de mapa, 5 biomas |
| **Mercado saturado** | Alta | Alto | Identidade visual própria + profundidade como diferencial; demo e festivais |
| **Escopo de conteúdo** | Alta | Alto | Metas reduzidas (§17.1); sistemas data-driven; cortar Atlas passivo antes de cortar classes |
| **Marca/IP (PoE)** | Baixa | Alto | Nomes originais; título e termos checados |
| **Grind e economia sem trade** | Média | Médio | Bancada determinística, Selos, mercador com câmbio fixo |
| **Legibilidade da tela cheia** | Média | Alto | Cores por tipo, opções de densidade e flash |

---

## 19. Playtests e métricas

### 19.1 Perguntas por marco

- M0: a horda segura 60 FPS?
- M1: o jogador entende o que fazer sem texto? Quer fazer outra run? A evolução dá "wow"?
- M2: o jogador sente que o loot importa sem ficar sobrecarregado?
- M3: dois jogadores montam builds diferentes na mesma classe?
- M4: o endgame tem objetivo claro?

### 19.2 Métricas-alvo

| Métrica | Meta |
|---|---|
| Primeiro level-up | ≤ 25 s |
| Taxa de conclusão de run em T1 (novos) | 50–65% |
| Runs por sessão | ≥ 3 |
| Tempo até 1ª evolução (novato) | ≤ 3 runs |
| % de jogadores que usam Artesão | alto (indica caminho casual saudável) |
| Pick-rate de gemas | nenhuma > 2× a média, nenhuma < 0,3× |
| FPS mínimo (1% low) em 4.000 inimigos | ≥ 50 |

---

## 20. Decisões em aberto

1. **Co-op:** local, online ou nenhum no v1.0? (A estrutura de simulação ideal para co-op é determinística; decidir antes do M1 se isso importa.)
2. **Verticalidade:** manter arenas planas (recomendado) ou mapas com verticalidade estilo Megabonk?
3. **Persistência da Bolsa de Gemas:** 6 gemas é o ponto de partida; testar 4 vs 8.
4. **Hardcore no lançamento?**
5. **Preço e modelo:** premium (sugestão ~US$ 10–15), sem microtransações.
6. **Idiomas:** PT-BR + EN no lançamento?
7. **Nome final** e verificação de marca.
8. **Linguagem da simulação:** C++ (GDExtension) ou C#?
9. **Linha de tempo da evolução:** fixar em 10:00 ou ajustar por Tier?
10. **Únicos de Habilidade (§9.8):** limite de 2 equipados ou 1? Nível automático pela run (proposta) ou por cartas próprias? Testar no M2 se 2 engastes bastam para o item parecer "montável".

---

## 21. Apêndices

### Apêndice A — Exemplos de conteúdo

**Gemas ativas**

| Gema | Tipo | Mira | Comportamento base |
|---|---|---|---|
| Bola de Fogo | Projétil | Mais próximo | Projétil que explode em área pequena |
| Lança de Gelo | Projétil | Em frente | Perfura em linha, congela |
| Corrente de Raios | Projétil | Mais denso | Salta entre 3 inimigos |
| Golpe Sísmico | Corpo a corpo | Em frente | Onda de choque em cone |
| Lâminas Giratórias | Orbital | Ao redor | 2 lâminas orbitam |
| Chuva de Flechas | Zona | Mais denso | Área no chão que dispara |
| Nova Gélida | Área | Ao redor | Pulso periódico que lentifica |
| Armadilha de Espinhos | Armadilha | Aleatório | Planta armadilhas no caminho |
| Totem Sentinela | Totem | Mais próximo | Totem atira por 8 s |
| Presença Ardente | Aura | — | Queima inimigos próximos |
| Marca da Caça | Marca | Mais forte | Marcados recebem mais dano |
| Guerreiros Esqueleto | Invocação | — | Lacaios corpo a corpo |

**Suportes**

`Projéteis Múltiplos` (+2 projéteis, −dano por projétil, ciclo ×1,15) · `Corrente` · `Perfuração` · `Bifurcação` · `Área Ampliada` · `Fogo Adicionado` · `Gelo Adicionado` · `Foco Crítico` · `Eco` · `Cadência` · `Potência Brutal` · `Sanguessuga` · `Gatilho em Morte` · `Conversão Elemental`.

**Evoluções (receita: gema nível 8 + 2 suportes)**

| Gema | Suportes | Resultado |
|---|---|---|
| Bola de Fogo | Projéteis Múltiplos + Área Ampliada | **Chuva de Meteoros** — meteoros caem pelo mapa e deixam chão em chamas |
| Lança de Gelo | Perfuração + Bifurcação | **Tempestade de Estilhaços** — a lança se divide e estilhaça ao atravessar |
| Lâminas Giratórias | Foco Crítico + Área Ampliada | **Ceifador Orbital** — lâminas grandes que ceifam e ricocheteiam |
| Corrente de Raios | Eco + Corrente | **Tempestade Viva** — a corrente persiste e salta por toda a tela |
| Golpe Sísmico | Potência Brutal + Eco | **Abalo Eterno** — ondas consecutivas que quebram o chão |

**Afixos de exemplo**

| Tipo | Afixo | T1 |
|---|---|---|
| Prefixo | +% Dano de Fogo | 45–60% |
| Prefixo | +Vida | 80–95 |
| Prefixo | Dano Físico Adicionado | 18–26 |
| Sufixo | +% Resistência a Gelo | 36–42% |
| Sufixo | +% Chance de Crítico | 30–38% |
| Sufixo | +Nível de todas as Gemas de Projétil | +2 |

### Apêndice B — Glossário

| Termo | Significado |
|---|---|
| **Aumentado (Increased)** | Bônus que entra no pool aditivo |
| **Mais (More)** | Multiplicador independente |
| **Afinidade** | Aglomerado da árvore que direciona cartas/Boons |
| **Chave de Mapa** | Item consumido para abrir uma run |
| **Ciclo** | Tempo de recarga da skill |
| **Espírito** | Recurso para skills permanentes (Presenças) |
| **Evolução** | Transformação de uma gema no nível 8 com 2 suportes |
| **Habilidade de Item** | Skill dada por um Único de Habilidade, disparada por uma ação do jogador (apanhar, coletar, matar, esquivar), com engastes de suporte |
| **Despertar** | Efeito extra de uma Habilidade de Item no nível 8 (o equivalente da Evolução para itens) |
| **Maldição** | Nível de risco voluntário |
| **Selado** | Loot garantido ao sair pelo portal |

### Apêndice C — Fontes da pesquisa

**Vampire Survivors e survivors-likes**
- The Outerhaven — review do VS (loop, 3–4 opções, evoluções): https://www.theouterhaven.net/2022/10/game-review-vampire-survivors/ e https://www.theouterhaven.net/2022/10/vampire-survivors-review/
- Rogue Ranker — guia do VS: https://rogueranker.com/vampire-survivors-guide/
- Twinfinite — tabela de evoluções do VS: https://twinfinite.net/2022/10/vampire-survivors-evolution-chart/
- Epic Games Store — "How Vampire Survivors built its own genre": https://store.epicgames.com/news/vampire-survivors-built-genre-autoshooter-bullet-heaven
- Bottomfeeder — falhas de design do VS e dos clones: https://bottomfeeder.substack.com/p/the-fast-life-and-fiery-death-of
- How To Market A Game — lições do Vital Shell: https://howtomarketagame.com/?p=6246
- How To Market A Game — Deep Rock Galactic: Survivor: https://howtomarketagame.com/2024/04/08/how-creating-a-spinoff-for-a-hot-genre-lead-to-success-for-deep-rock-galactic-survivor/
- Vaporlens — Halls of Torment: https://vaporlens.app/app/2218750/halls_of_torment
- Vaporlens — Tower of Babel: Survivors of Chaos: https://vaporlens.app/app/2665680/tower_of_babel_survivors_of_chaos.md
- Vaporlens — Pickle Pete (meta que trivializa): https://vaporlens.app/app/3963030/pickle_pete.md
- Vaporlens — Deep Rock Galactic: Survivor: https://vaporlens.app/app/2321470/deep_rock_galactic_survivor
- PC Gamer — review do Megabonk: https://pcgamer.com/games/roguelike/megabonk-review
- Spilled.gg — Megabonk (VS + Risk of Rain 2): https://spilled.gg/indie-auto-shooter-megabonk-crosses-1-million-copies-sold-steam
- Multiplayer.it — Megabonk (meta de 10.000 inimigos): https://multiplayer.it/articoli/megabonk-il-vampire-survivors-3d-che-ha-travolto-steam.html

**Path of Exile**
- Site oficial: https://pathofexile.com/game
- PoE Wiki — mecânicas: https://www.poewiki.net/wiki/Mechanics
- PoE Wiki — mapas: https://poewiki.net/wiki/Map
- Mobalytics — sistema de gemas do PoE 2: https://mobalytics.gg/poe-2/guides/skill-gem-system
- Maxroll — crafting do PoE 2: https://maxroll.gg/poe2/resources/path-of-exile-2-crafting-overview
- Maxroll — Atlas explicado: https://maxroll.gg/poe/getting-started/atlas-explained
- Pro Game Guides — gemas do PoE 2 (patch 0.5): https://progameguides.com/path-of-exile-2/all-skill-and-support-gems-in-poe-2/
- Slashdot — review do PoE (árvore e gemas): https://games.slashdot.org/story/13/11/20/1924251/game-review-path-of-exile-video

**Godot**
- Docs — MultiMesh: https://docs.godotengine.org/en/stable/tutorials/performance/using_multimesh.html
- Godot 4.6 — lançamento (Jolt padrão): https://godotengine.org/releases/4.6/
- Fórum Godot — performance de pathfinding com muitos inimigos: https://forum.godotengine.org/t/how-to-optimize-pathfinding-to-the-player/49428

**Catálogo de habilidades (Apêndice D, pesquisado em 15/11/2026)**
- PoEDB — gemas ativas do PoE 1: https://poedb.tw/us/Skill_Gems
- PoEDB — gemas de suporte do PoE 1: https://poedb.tw/us/Support_Gems
- PoE2DB — gemas ativas do PoE 2: https://poe2db.tw/us/Skill_Gems
- PoE2DB — gemas de suporte do PoE 2: https://poe2db.tw/us/Support_Gems

> **Nota sobre as fontes:** parte dos dados do PoE 2 vem de guias de terceiros e o jogo está em Early Access (muda a cada patch). Os números de balanceamento deste GDD são hipóteses de design a validar em protótipo, não dados pesquisados.

### Apêndice D — Catálogo de habilidades: o que temos, o que PoE 1 e PoE 2 têm, e o que entra

> **Para que serve:** mapear todo o espaço de habilidades dos dois jogos de referência e decidir, com um critério único, o que vira gema no nosso jogo, o que vira outra coisa (suporte, Boon, evolução, item) e o que fica de fora. Os nomes do PoE aparecem só como referência de pesquisa; no jogo, toda habilidade usa nome próprio em português (ver a nota de marca no topo).
>
> **Contagem pesquisada:** PoE 1 tem ~250 gemas ativas base (fora versões Vaal e "transfiguradas") e ~270 suportes. PoE 2 (0.4) tem ~240 gemas ativas e ~550 suportes contando tiers e suportes de Linhagem. As listas abaixo cobrem as gemas base; variantes Vaal, transfiguradas, tiers II/III e suportes de Linhagem (únicos com nome de personagem do lore) não foram listados um a um.

#### D.1 O que o jogo tem hoje (protótipo)

| Gema | Tipo | Elemento | Inspiração |
|---|---|---|---|
| Bola de Fogo | Projétil + explosão | Fogo | Fireball |
| Lança de Gelo | Projétil perfurante | Gelo | Ice Spear / Glacial Lance |
| Corrente de Raios | Corrente instantânea | Raio | Arc |
| Golpe Sísmico | Cone corpo a corpo | Físico | Ground Slam / Sunder |
| Lâminas Giratórias | Orbital | Físico | Blade Vortex |
| Leque de Adagas | Projéteis em leque | Físico | Ethereal Knives |
| Chuva de Flechas | Zona | Físico | Rain of Arrows |
| Nova Gélida | Nova | Gelo | Ice Nova / Frost Nova |
| Armadilha de Espinhos | Armadilha | Físico | Blade Trap / Bear Trap |
| Totem Sentinela | Totem | Fogo | Holy Flame Totem / Spell Totem |
| Presença Ardente | Aura | Fogo | Righteous Fire / Anger |
| Marca da Caça | Marca | Caos | Sniper's Mark / Poacher's Mark |
| Ciclone | Zona móvel | Físico | Tornado |
| Guerreiros Esqueleto | Lacaio | Físico | Summon Skeletons |

**Suportes (16):** Projéteis Múltiplos, Corrente, Perfuração, Bifurcação, Área Ampliada, Concentração, Fogo Adicionado, Gelo Adicionado, Foco Crítico, Eco, Cadência, Potência Brutal, Sanguessuga, Gatilho em Morte, Conversão Elemental, Lentidão em Acerto.

**Evoluções (6):** Chuva de Meteoros (Bola de Fogo + Múltiplos + Área), Tempestade de Estilhaços (Lança de Gelo + Perfuração + Bifurcação), Ceifador Orbital (Lâminas + Foco Crítico + Área), Tempestade Viva (Corrente de Raios + Eco + Corrente), Abalo Eterno (Golpe Sísmico + Potência Brutal + Eco), Tormenta de Lâminas (Leque de Adagas + Múltiplos + Corrente).

#### D.2 Critério de corte

O pilar 1 (§1.3) manda: na run o jogador só se move, esquiva e usa frascos. Toda habilidade dispara sozinha. Então uma habilidade do PoE entra como **gema** só se passar nos quatro testes:

1. **Dispara sozinha** com um modo de mira claro (§7.3). Nada que dependa de segurar botão, mirar uma ação manual ou escolher o momento.
2. **Tem identidade de comportamento** (forma, trajetória, tempo), não só número. Duas gemas não podem ser a mesma coisa com elemento trocado.
3. **Lê bem com milhares de inimigos**: efeito visível, área clara, custo de simulação previsível (o hot path da horda é C#).
4. **Abre pelo menos uma sinergia** com suportes, Boons ou outra gema (§7.8).

O que falha num teste não é descartado de cara; costuma virar outra peça do jogo:

| Família do PoE | Por que não é gema | Vira |
|---|---|---|
| Canalizadas (Blade Flurry, Incinerate, Flameblast, Winter Orb, Scourge Arrow…) | Exigem segurar o botão | Versões automáticas quando o conceito é forte (ex.: Orbe de Inverno vira orbe que acumula sozinho) ou nada |
| Movimento e teleporte (Leap Slam, Flame Dash, Frostblink, Whirling Blades, Shield Charge, Blink…) | O jogador controla o movimento; a esquiva já existe | **Variantes de esquiva** em Únicos e Ascendências (esquiva que deixa fogo, que congela, que teleporta) |
| Auras de stat (Hatred, Wrath, Anger, Grace, Determination, Purities, Discipline, Haste…) | Só número, sem comportamento | **Boons** da run e afixos de item; as que agem (queimar em volta) ficam como **Presença** com Espírito |
| Maldições (Hexes) e Marcas | Lançadas à mão no PoE | **Marcas automáticas** (mira "mais forte") e suporte "Maldição em Acerto" |
| Gritos de guerra (Warcries) | Uso manual, buff temporário | 1 gema "Grito" em pulso periódico + suportes de grito; o resto vira Boon |
| Estandartes (Banners) | Plantados manualmente | 1 gema "Estandarte" que crava onde você está parado |
| Links, Portal, Animus, Parry, Raise Shield, Mount | Co-op, utilidade ou input manual | Fora |
| Minas e detonação manual | Detonar é input | Fundidas em **Armadilhas** |
| Meta/gatilhos (Cast on Crit, Cast when Damage Taken, Cast on Dodge, Spellslinger, Invocations) | São regras de disparo, não habilidades | **Suportes de gatilho** |
| Transfiguradas, Vaal, "X of Y" | Variações de uma gema base | **Evoluções** e efeitos de **Únicos** |
| Golpes básicos de arma (Sword Slash, Bow Shot, Crossbow Shot…) e munições do PoE 2 | Dependem do tipo de arma | A arma vira afixo de **Ataque** nas gemas de corpo a corpo e projétil |
| Transformação (Shapeshift: urso, lobo, wyvern) | Troca o conjunto de skills do personagem | Ascendência futura (pós-v1.0) |
| Cadáveres (Detonate Dead, Volatile Dead, Unearth, Spectres) | Precisam de cadáveres: na horda, sobram milhares | **Entram**: são perfeitas para survivors-like |

Legenda das tabelas D.3 e D.4: **✔** vira gema · **↺** vira outra peça (suporte, Boon, evolução, Único, esquiva) · **✘** fora · **★** ideia já coberta por uma gema nossa.

#### D.3 PoE 1 — gemas ativas, por família, com veredito

**Corpo a corpo (golpes e slams)**
- ✔ Earthquake, Volcanic Fissure, Holy Hammers, Ice Crash, Tectonic Slam, Earthshatter, Infernal Blow, Static Strike, Molten Strike, Frost Blades, Lightning Strike, Boneshatter, Bladestorm, Divine Blast
- ★ Ground Slam, Sunder, Cleave, Perforate (Golpe Sísmico); Cyclone, Rage Vortex (Ciclone)
- ↺ Heavy Strike, Double Strike, Dual Strike, Glacial Hammer, Vigilant Strike, Viper Strike, Pestilent Strike, Smite, Holy Strike, Holy Sweep, Lacerate, Reave, Wild Strike, Elemental Hit, Crushing Fist, Eviscerate, Swordstorm, Shield Crush, Shield of Light, Glacial Shield Swipe, Consecrated Path, Frozen Legion, Dominating Blow (variações de "golpe na frente": viram suportes de elemento, Ancestral, Multistrike e Retaliação)
- ✘ Flicker Strike, Charged Dash, Blade Flurry, Chain Hook, Leap Slam, Shield Charge, Whirling Blades (movimento ou canalização)

**Projéteis e arcos**
- ✔ Explosive Arrow, Toxic Rain, Caustic Arrow, Tornado Shot, Lightning Arrow, Galvanic Arrow, Spectral Throw, Spectral Helix, Shattering Steel, Ice Shot, Kinetic Blast, Power Siphon, Venom Gyre
- ★ Rain of Arrows, Storm Rain, Blast Rain (Chuva de Flechas); Ethereal Knives, Split Arrow, Barrage (Leque de Adagas); Puncture (Leque + Sangramento)
- ↺ Burning Arrow, Frenzy, Kinetic Bolt, Kinetic Rain, Splitting Steel, Lancing Steel, Cobra Lash, Ensnaring Arrow, Poisonous Concoction, Explosive Concoction, Conflagration, Thunderstorm (viram suportes: Conversão, Bifurcação, Retorno, Veneno; ou evoluções)
- ✘ Snipe, Scourge Arrow (canalização); Blink Arrow, Mirror Arrow (movimento; Mirror vira suporte "Pós-imagem")

**Feitiços de projétil e área**
- ✔ Spark, Ball Lightning, Freezing Pulse, Frostbolt, Orb of Storms, Frost Bomb, Flame Wall, Firestorm, Bladefall, Glacial Cascade, Vortex, Shock Nova, Storm Call, Essence Drain, Contagion, Soulrend, Hexblast, Cremation, Rolling Magma, Creeping Frost, Kinetic Fusillade, Void Sphere, Hydrosphere, Absolution, Exsanguinate, Reap
- ★ Fireball (Bola de Fogo); Ice Spear (Lança de Gelo); Arc (Corrente de Raios); Ice Nova (Nova Gélida); Tornado (Ciclone); Blade Vortex (Lâminas Giratórias)
- ↺ Magma Orb, Fire Trap/Ice Trap (armadilhas elementais viram suporte de elemento sobre Armadilha), Cold Snap, Discharge, Voltaxic Burst, Crackling Lance, Lightning Conduit, Galvanic Field, Wave of Conviction, Purifying Flame, Flame Surge, Forbidden Rite, Dark Bargain, Manabond, Energy Blade, Somatic Shell, Blazing Salvo, Eye of Winter, Divine Ire, Storm Burst, Stormbind (variações ou evoluções das gemas ✔)
- ✘ Incinerate, Flameblast, Scorching Ray, Winter Orb, Lightning Tendrils, Blight, Wither (canalização; Wither vira suporte "Definhar")

**Lacaios**
- ✔ Summon Raging Spirit, Raise Zombie, Raise Spectre (como "convocar o último Raro morto"), Summon Stone/Flame/Ice/Lightning/Chaos/Carrion Golem (uma gema "Golem" de elemento variável), Animate Weapon, Summon Holy Relic, Summon Reaper, Herald of Purity
- ★ Summon Skeletons (Guerreiros Esqueleto)
- ↺ Bone/Flesh/Spirit Offering (Boons de lacaio), Convocation (suporte "Reunir"), Summon Phantasm (suporte), Summon Skitterbots (aura de lacaio → Boon), Animate Guardian, Dominating Blow, Herald of Agony
- ✘ Absolution como lacaio (fica como feitiço)

**Totens, armadilhas e minas**
- ✔ Siege/Artillery/Shrapnel Ballista (uma gema "Balista"), Ancestral Warchief/Protector (totem corpo a corpo), Shockwave Totem, Seismic Trap, Lightning Spire Trap, Flamethrower Trap, Explosive Trap
- ★ Bear Trap, Blade Trap (Armadilha de Espinhos); Holy Flame Totem (Totem Sentinela)
- ↺ Icicle/Pyroclast/Stormblast Mine (fundidas em armadilhas), Siphoning Trap, Conversion Trap, Decoy Totem (Boon "Isca"), Devouring Totem, Rejuvenation Totem (Boon), Searing Bond, Detonate Mines
- ✘ Smoke Mine (movimento)

**Auras, Heralds, Marcas, Maldições, Gritos, Estandartes, Guardas**
- ✔ Herald of Ash, Herald of Ice, Herald of Thunder (gema "Arauto": mortes de um elemento explodem/disparam), Righteous Fire ★ (Presença Ardente), Death Aura/Vitality como Presença
- ★ Sniper's/Poacher's/Assassin's/Warlord's Mark (Marca da Caça)
- ↺ Anger, Wrath, Hatred, Zealotry, Pride, Malevolence, Grace, Determination, Discipline, Haste, Clarity, Precision, Vitality, Purity of Elements/Fire/Ice/Lightning, Flesh and Stone, Blood and Sand (→ Boons); Vulnerability, Elemental Weakness, Temporal Chains, Enfeeble, Despair, Punishment, Flammability, Frostbite, Conductivity, Bane (→ suporte "Maldição em Acerto" + afixos); Enduring/Intimidating/Rallying/Ancestral/General's/Seismic/Infernal/Vengeful/Battlemage's Cry (→ 1 gema "Grito" + Boons); War/Dread/Defiance Banner (→ 1 gema "Estandarte"); Steelskin, Molten Shell, Immortal Call, Arcane Cloak, Frost Shield, Tempest Shield, Arctic Armour, Berserk, Blood Rage, Petrified Blood (→ Boons defensivos e afixos de frasco)
- ✘ Autoexertion, Automation, Spellslinger, Intuitive/Arcane/Destructive/Flame/Protective/Soul/Vampiric Link, Portal, Brand Recall, Temporal Rift, Wall of Force, Plague Bearer (input manual, co-op ou utilidade)

**Movimento e outros**
- ↺ Dash, Flame Dash, Frostblink, Lightning Warp, Withering Step, Phase Run, Quickstep, Bodyswap, Ambush (→ variantes de esquiva)
- ✔ Storm Brand, Armageddon Brand, Wintertide Brand, Penance Brand (uma gema "Selo": se prende sozinho a um inimigo e pulsa); Detonate Dead, Volatile Dead, Unearth (cadáveres)
- ✘ Pacts (Beidat, Ghorr, K'Tash, Lycia: conteúdo excepcional de liga)

#### D.4 PoE 2 — gemas ativas, por família, com veredito

O PoE 2 organiza as gemas por arma. O que importa para nós são os **mecanismos novos** que ele trouxe: remanescentes, granadas, plantas, combo/payoff, comando de lacaio, transformação.

**Ocultismo (lacaios e caos)**
- ✔ Skeletal Sniper/Arsonist/Frost Mage/Storm Mage/Reaver/Brute/Cleric (uma família "Esqueletos" por elemento, via suporte), Bone Cage, Dark Effigy, Profane Ritual, Hexblast, Detonate Dead, Unearth, Essence Drain, Contagion, Bonestorm (automático: rajada a cada ciclo), Bind Spectre
- ↺ Grim Feast, Ravenous Swarm, Withering Presence, Convalescence, Pain/Bone/Soul Offering, Sacrifice (→ Boons e Presenças); Enfeeble, Vulnerability, Despair (→ Maldição em Acerto); Blasphemy, Cast on Minion Death, Barrier Invocation, Cast on Critical (→ suportes de gatilho)

**Arco**
- ✔ Lightning Arrow, Lightning Rod, Poisonburst Arrow, Freezing Salvo, Stormcaller Arrow, Vine Arrow, Electrocuting Arrow, Toxic Growth, Gas Arrow, Detonating Arrow, Tornado Shot, Shockchain Arrow, Magnetic Salvo, Spiral Volley
- ★ Rain of Arrows (Chuva de Flechas); Sniper's/Voltaic/Freezing Mark (Marca)
- ↺ Escape Shot (esquiva), Ice-Tipped Arrows, Barrage, Herald of Thunder/Plague, Mirage Archer (suporte), Combat Frenzy, Wind Dancer, Plague Bearer, Toxic Domain, Alchemist's Boon (Boons)
- ✘ Snipe (canalização), Rhoa Mount

**Maça (força bruta)**
- ✔ Earthquake, Rolling Slam, Earthshatter, Volcanic Fissure, Forge Hammer, Stampede, Hammer of the Gods, Molten Blast, Shockwave Totem, Ancestral Warrior Totem, Infernal Cry, Seismic Cry, Fortifying Cry (todos os gritos viram a gema "Grito" com variante de elemento)
- ★ Boneshatter, Sunder, Armour Breaker (Golpe Sísmico + suportes)
- ↺ Iron Ward, Magma Barrier, Scavenged Plating, Herald of Ash, Time of Need, Overwhelming Presence, Berserk, Dread Banner (Boons/Presenças); Supercharged Slam, Perfect Strike (evoluções de carga)
- ✘ Shield Charge, Leap Slam, Shield Wall, Resonating Shield (movimento ou canalização)

**Elemental (feiticeira)**
- ✔ Flame Wall, Frost Bomb, Ice Nova, Spark, Fireball, Frost Darts, Living Bomb, Orb of Storms, Arc, Ember Fusillade, Frostbolt, Snap, Frost Wall, Ball Lightning, Comet, Firestorm, Eye of Winter, Lightning Conduit, Solar Orb, Frostflame Nova
- ↺ Arctic Armour, Mana Remnants, Raging Spirits, Siphon Elements, Elemental Conflux, Archmage, Elemental Invocation, Cast on Elemental Ailment, Blink, Mana Tempest (Boons, gatilhos e esquiva); Elemental Weakness, Temporal Chains (Maldição em Acerto); Lightning Warp (esquiva)
- ✘ Incinerate, Flameblast (canalização)

**Lança (caçadora)**
- ✔ Explosive Spear, Twister, Whirlwind Lance, Lightning Spear, Storm Lance, Glacial Lance, Spearfield, Spear of Solaris, Elemental Sundering, Bloodhound's Mark
- ↺ Whirling Slash, Cull the Weak, Fangs of Frost, Rake, Rapid Assault, Blood Hunt, Primal Strikes (golpes com payoff → suportes "Golpe Final" e "Execução"); Herald of Blood, Trail of Caltrops, Trinity (Boons); Tame Beast (lacaio companheiro → Ascendência)
- ✘ Disengage, Thunderous Leap, Wind Serpent's Fury (movimento)

**Besta (mercenário)**
- ✔ Explosive Grenade, Gas Grenade, Oil Grenade, Voltaic Grenade, Flash Grenade, Cluster Grenade (uma família "Granadas" com variante por suporte), Artillery Ballista, Siege Ballista, Mortar Cannon, Galvanic Shards, Ice Shards, Hailstorm Rounds, Siege Cascade, Plasma Blast
- ↺ Armour Piercing/Fragmentation/Permafrost/High Velocity/Incendiary/Shockburst/Stormblast Rounds, Rapid Shot, Glacial Bolt, Explosive Shot (munições → suportes de projétil e de elemento); War/Defiance Banner (Estandarte), Attrition, Shard Scavenger, Emergency Reload, Charge Regulation (Boons)

**Bastão (monge)**
- ✔ Falling Thunder, Frozen Locus, Glacial Cascade, Tempest Bell, Wind Blast, Storm Wave, Wave of Frost, Shattering Palm, Gathering Storm (automático: acumula carga parado e solta)
- ↺ Killing Palm, Staggering Palm, Ice Strike, Tempest Flurry, Siphoning Strike, Whirling Assault, Hand of Chayula (golpes de combo → suporte "Golpe Final"); Ghost Dance, Lingering Illusion, Mantra of Destruction, Charged Staff, Herald of Ice (Boons); Cast on Dodge, Reaper's Invocation (gatilhos)
- ✘ Flicker Strike, Vaulting Impact (movimento)

**Primal (druida) e itens**
- ✔ Entangle, Volcano, Thunderstorm, Thrashing Vines, Briarpatch, Tornado ★, Wolf Pack (lacaio), Solar Orb, Bone Blast, Chaos Bolt, Enervating Nova, Consecrate, Galvanic Field
- ↺ Furious Slam, Lunar Assault, Rolling Magma, Wing Blast, Pounce, Fury of the Mountain, Arctic Howl, Devour, Ferocious Roar, Cross Slash, Oil Barrage, Rampage, Walking Calamity, Lunar Blessing, Flame Breath, Maul, Shred, Rend (transformação → Ascendência pós-v1.0); Barkskin, Savage Fury, Eternal Rage, Feral Invocation, Spell Totem (Boons e suporte "Totem de Feitiço"); Discipline, Fulmination, Heart of Ice, Impurity, Malice, Purities (Boons)
- ✘ Parry, Raise Shield, Mana Drain, golpes básicos de arma, gemas Kalguuran de liga

#### D.5 Suportes do PoE 1 e PoE 2 que fazem sentido

Separados pelo que fazem com a gema. **Negrito** = já temos.

| Família | Entram (nossos nomes entre parênteses quando diferem) | Ficam de fora |
|---|---|---|
| Quantidade | **Multiple Projectiles**, Greater MP, Volley (Salva Paralela), Barrage (Rajada), **Spell Echo** (Eco), Unleash (Carga Acumulada), Spell Cascade (Cascata), Multistrike (Golpe Múltiplo), Ancestral Call (Chamado Ancestral), Cluster Traps / Multiple Traps / Multiple Totems (Mais Armadilhas, Mais Totens), Arrow Nova / Nova Projectiles (Nova de Projéteis), Mirage Archer (Pós-imagem), Salvo, Multishot | Greater Spell Echo (redundante) |
| Trajetória | **Chain**, **Fork**, **Pierce**, Returning Projectiles (Retorno), Ricochet (Ricochete), Faster/Slower Projectiles (Aceleração, Desaceleração), Point Blank (Queima-roupa), Longshot (Longo Alcance), Gambleshot | Pinpoint, Gluttony (dependem de self-cast) |
| Área | **Increased Area of Effect**, **Concentrated Effect**, Melee Splash (Respingo), Pulverise, Impact Shockwave / Shockwave (Onda de Choque), Aftershock (Abalo Secundário), Fissure (Fendas), Wildfire, Crater | Intensify, Annihilation (mecânicas de carga manual) |
| Dano e conversão | **Added Fire**, **Added Cold**, Added Lightning, Added Chaos, Elemental Damage with Attacks, **Brutality** (Potência Brutal), Controlled Destruction (Destruição Controlada), Elemental Focus (Foco Elemental), Cold to Fire, Physical to Lightning, Fire/Cold/Lightning Penetration, Elemental Armament, Heavy Swing, Close Combat | Iron Will, Iron Grip (stats de atributo) |
| Crítico | **Increased Critical Strikes** (Foco Crítico), Increased Critical Damage, Power Charge on Critical, Pinpoint Critical, Nightblade | Controlled Blaze |
| Ailments | Chance to Bleed, Chance to Poison, Combustion, Immolate, Ignite/Elemental Proliferation (Proliferação), Deadly Ailments, Swift Affliction (Aflição Rápida), Unbound Ailments, Bonechill, Hypothermia, Ice Bite, Overcharge, Electrocute, Freeze, Deep Freeze, Lasting Shock, Corrosion, Withering Touch (Definhar), Decay, Vile Toxins, Escalating Poison | — |
| Duração e ciclo | More/Less Duration (Duração Prolongada, Duração Comprimida), Cooldown Recovery (Recarga), Faster Attacks/Casting (**Cadência**), Second Wind (Segundo Fôlego), Efficacy, Momentum (Ímpeto: mais dano andando) | Inspiration, Lifetap, Enlighten, Efficiency (custo de mana; não há mana) |
| Gatilhos | **Cast on Death** (Gatilho em Morte), Cast on Critical, Cast when Damage Taken, Cast on Dodge (Gatilho na Esquiva), Cast on Minion Death, Impending Doom, Fiery Death, Bursting Plague, Bone Shrapnel, Static Shocks, Fluke | Cast while Channelling (canalização) |
| Utilidade e sobrevivência | **Life Leech** (Sanguessuga), Life Gain on Hit, Culling Strike / Cull the Weak / Execute (Execução), Knockback (Repulsão), Blind (Cegueira), Maim, Stun, **slow** (Lentidão em Acerto), Hextouch (Maldição em Acerto), Mark on Hit, Item Rarity (Pilhagem), Fortify | Generosity, Divine Blessing, Arrogance (auras de grupo e reserva) |
| Lacaios | Minion Damage, Minion Life (Lacaios Robustos), Minion Speed, Elemental Army, Infernal Legion (Legião Infernal), Meat Shield, Feeding Frenzy, Minion Instability (Instabilidade), Last Gasp, Hulking Minions, Commandment | Predator, Congregation |
| Totens e armadilhas | Spell Totem (Totem de Feitiço), Ballista Totem, Trap (Armadilha: transforma a skill em armadilha), Charged Traps, Advanced Traps, Trap and Mine Damage, Hardy/Urgent/Reinforced Totems | Minefield, Blastchain/High-Impact Mine, Detonate Mines (minas) |
| Combo / payoff (PoE 2) | Combo Finisher (Golpe Final), Exploit Weakness, Crescendo, Window of Opportunity | Payoff que exige input do jogador |
| Remanescentes (PoE 2) | Harmonic Remnants, Remnant Potency (orbes de recompensa que você atravessa: combinam com o ímã) | Selfless Remnants |
| Linhagem (PoE 2) | — | Todos: são "suportes únicos" de lore; no nosso jogo esse papel é dos **Únicos** |

#### D.6 Lista proposta para o v1.0

Meta revista: **36 gemas ativas** (12 por atributo), **40 suportes** e **12 evoluções**. As 14 atuais ficam (marcadas "atual"). Os nomes são nossos.

**Força (vermelho)**

| Gema | Tipo / mira | O que faz | Inspiração |
|---|---|---|---|
| Golpe Sísmico (atual) | Corpo a corpo · em frente | Onda de choque em cone | Ground Slam |
| Lâminas Giratórias (atual) | Orbital · ao redor | Lâminas orbitam o personagem | Blade Vortex |
| Totem Sentinela (atual) | Totem · mais próximo | Totem que atira por 8 s | Holy Flame Totem |
| Presença Ardente (atual) | Presença · ao redor | Queima quem chega perto (Espírito) | Righteous Fire |
| Terremoto | Corpo a corpo · em frente | Pancada que deixa uma rachadura; a rachadura explode 1,2 s depois | Earthquake |
| Fenda Vulcânica | Área · em frente | Fissura de lava que viaja em linha e entra em erupção a cada inimigo que toca | Volcanic Fissure |
| Martelos do Céu | Área · mais denso | 3–5 martelos caem em volta do alvo, com raio no impacto | Holy Hammers / Falling Thunder |
| Grito de Guerra | Grito · ao redor | Pulso periódico que empurra a horda e dá +dano ao próximo golpe; variante de elemento por suporte | Seismic / Infernal Cry |
| Estandarte | Zona · onde você para | Crava um estandarte ao ficar 1 s parado; dentro dele, +dano e +armadura | War Banner |
| Golem | Lacaio · mais próximo | Um golem que atrai a horda (provoca); o elemento vem do suporte encaixado | Summon Golems |
| Escudo Ricochete | Projétil · mais próximo | Escudo arremessado que ricocheteia entre inimigos e volta | Spectral Shield Throw |
| Totem Ancestral | Totem · mais denso | Totem que golpeia em área em volta de si | Ancestral Warchief |

**Destreza (verde)**

| Gema | Tipo / mira | O que faz | Inspiração |
|---|---|---|---|
| Leque de Adagas (atual) | Projétil · mais próximo | Adagas em leque que perfuram | Ethereal Knives |
| Chuva de Flechas (atual) | Zona · mais denso | Área que dispara flechas continuamente | Rain of Arrows |
| Armadilha de Espinhos (atual) | Armadilha · aleatório | Armadilhas que detonam ao pisar | Bear Trap |
| Marca da Caça (atual) | Marca · mais forte | Marcados recebem mais dano | Sniper's Mark |
| Ciclone (atual) | Zona móvel · mais denso | Tornado que persegue a horda | Tornado |
| Flecha Explosiva | Projétil · mais denso | Flechas grudam no inimigo e explodem juntas depois de 1 s; mais flechas, explosão maior | Explosive Arrow |
| Chuva Tóxica | Zona · aleatório | Sementes caem e viram poças de caos que lentificam | Toxic Rain / Toxic Growth |
| Disparo Tornado | Projétil · mais denso | Flecha voa até o ponto alvo e se divide em 4 | Tornado Shot |
| Lança Relampejante | Projétil · em frente | Lança que, ao acertar, solta raios em 3 inimigos próximos | Lightning Spear / Arrow |
| Balista | Totem · mais próximo | Balista que lança morteiros de fogo em arco | Siege / Artillery Ballista |
| Granada de Gás | Projétil · mais denso | Nuvem venenosa; se um dano de fogo a tocar, explode | Gas Grenade |
| Lâmina Bumerangue | Projétil · em frente | Lâmina que vai, para e volta, acertando duas vezes | Spectral Throw |

**Inteligência (azul)**

| Gema | Tipo / mira | O que faz | Inspiração |
|---|---|---|---|
| Bola de Fogo (atual) | Projétil · mais próximo | Projétil que explode | Fireball |
| Lança de Gelo (atual) | Projétil · em frente | Perfura em linha e congela | Ice Spear |
| Corrente de Raios (atual) | Corrente · mais denso | Salta entre inimigos | Arc |
| Nova Gélida (atual) | Nova · ao redor | Pulso que lentifica | Ice Nova |
| Guerreiros Esqueleto (atual) | Lacaio · mais próximo | Esqueletos corpo a corpo | Summon Skeletons |
| Faísca | Projétil · aleatório | Faíscas que vagam em zigue-zague até acertar | Spark |
| Orbe de Tempestade | Zona · mais denso | Orbe parado que dispara raios em quem estiver por perto | Orb of Storms |
| Bomba de Gelo | Área · mais denso | Bomba que pulsa depois de 1,5 s e reduz a resistência a gelo | Frost Bomb |
| Muralha de Chamas | Zona · em frente | Parede de fogo; projéteis seus que a atravessam ganham dano de fogo | Flame Wall |
| Contágio | Marca/DoT · mais denso | Caos ao longo do tempo que se espalha quando o alvo morre | Contagion / Essence Drain |
| Detonar Mortos | Área · mais denso | Explode o cadáver mais próximo de um grupo | Detonate Dead |
| Espíritos Furiosos | Lacaio · mais próximo | Caveiras em chamas que duram 4 s e se atiram na horda | Summon Raging Spirit |

**Suportes novos (24, somando 40) — escolher 24 destes 30 candidatos depois do primeiro playtest do M1:** Ricochete, Retorno, Nova de Projéteis, Salva Paralela, Cascata, Golpe Múltiplo, Chamado Ancestral, Abalo Secundário, Onda de Choque, Raio Adicionado, Caos Adicionado, Penetração Elemental, Proliferação, Aflição Rápida, Definhar, Sangramento, Veneno, Duração Prolongada, Recarga, Ímpeto, Execução, Repulsão, Gatilho na Esquiva, Gatilho em Crítico, Lacaios Robustos, Instabilidade, Mais Armadilhas, Mais Totens, Pós-imagem, Maldição em Acerto. Os que exigem mecânica nova (Retorno, Gatilho na Esquiva, Instabilidade, Maldição em Acerto) entram primeiro, porque mudam o comportamento; os de número puro (Raio/Caos Adicionado, Recarga) são os primeiros a cortar.

**Evoluções novas (6, somando 12):**

| Evolução | Receita (gema nível 8 + 2 suportes) | Resultado |
|---|---|---|
| Falha Tectônica | Terremoto + Abalo Secundário + Área Ampliada | A rachadura se ramifica em três e cada ramo explode duas vezes |
| Enxame de Centelhas | Faísca + Projéteis Múltiplos + Ricochete | Faíscas saltam de inimigo em inimigo sem limite de tempo enquanto acertarem |
| Pira em Cadeia | Detonar Mortos + Proliferação + Área Ampliada | Cada cadáver explodido incendeia e detona os cadáveres próximos |
| Olho do Furacão | Orbe de Tempestade + Eco + Duração Prolongada | O orbe segue o jogador e cresce a cada inimigo morto |
| Nuvem Incendiária | Granada de Gás + Fogo Adicionado + Proliferação | As nuvens se acendem sozinhas e deixam chão em chamas |
| Legião Ossuária | Guerreiros Esqueleto + Lacaios Robustos + Instabilidade | Esqueletos gigantes que, ao morrer, renascem como dois menores |

> **Status (15/11/2026):** as 22 gemas novas, os **30** suportes candidatos (não só 24) e as 6 evoluções novas estão implementados no protótipo; o total ficou em 36 gemas, 46 suportes e 12 evoluções. O corte para 40 suportes continua previsto para depois do playtest do M1.

**Lacaios novos (3, somando 39 gemas ativas):** gerados pelo criador de personagens (receitas `lacaio_*`) e implementados no protótipo em 17/11/2026.

| Gema | Atributo / tipo | O que faz |
|---|---|---|
| Arqueiros Esqueleto | Destreza · lacaio à distância | Esqueletos de capuz que guardam distância (9 m) e atiram flechas; aceitam suportes de projétil (Perfuração, Corrente, Bifurcação…) |
| Magos Esqueleto | Inteligência · lacaio à distância | Esqueletos de chapéu que disparam raios arcanos que explodem em área pequena |
| Espectros | Inteligência · lacaio corpo a corpo | Fantasmas rápidos de Caos que drenam vida (2% do dano) |

Junto com eles, a gema **Golem** passou a usar um golem gerado por elemento (pedra, fogo, gelo, raio, caos), escolhido pelo tipo de dano da skill.

**Mecânicas novas que a lista exige no código (para o M1/M2):** cadáveres na simulação (posição de morte por alguns segundos, já existe o evento de morte), projétil que volta e que gruda, zona que segue um alvo, lacaio que provoca (os inimigos priorizam o golem), interação entre skills (Muralha de Chamas converte projéteis; fogo acende Gás).
