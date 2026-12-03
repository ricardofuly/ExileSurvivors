# Listas de cortes dos vídeos (lidas por build.py). Tempos em segundos.
# shots: src (marketing/footage/<src>.mp4), t (início no vídeo), d (duração), m (ponto da cena), zoom (de, até)
# A trilha (113,5 BPM, uma batida a cada ~0,528 s) entra no trecho forte (11,3 s) e os cortes caem na batida.
B = 60.0 / 113.5          # uma batida
M0 = 11.305               # primeira batida forte da faixa do chefe

def beats(n):
    return round(n * B, 3)

# ================================================================== SHORTS (30 s, loop)
SHORTS = {
    "duration": 30.0,
    "shots": [
        {"src": "hook_horda", "t": 0.0, "d": beats(4), "m": 1.2, "zoom": (1.18, 1.05)},
        {"src": "bola_cresce", "t": beats(4), "d": beats(5), "m": 0.2, "zoom": (1.25, 1.32)},
        {"src": "bola_cresce", "t": beats(9), "d": beats(5), "m": 3.95, "zoom": (1.5, 1.58), "origin": "50% 36%"},
        {"src": "evo_meteoro", "t": beats(14), "d": beats(4), "m": 2.4, "zoom": (1.12, 1.04)},
        {"src": "evo_meteoro", "t": beats(18), "d": beats(5), "m": 5.4, "zoom": (1.0, 1.06)},
        {"src": "evo_meteoro", "t": beats(23), "d": beats(4), "m": 13.0, "zoom": (1.12, 1.0)},
        {"src": "evo_meteoro", "t": beats(27), "d": beats(4), "m": 24.0, "zoom": (1.0, 1.1)},
        {"src": "hook_horda", "t": beats(31), "d": beats(4), "m": 8.0, "zoom": (1.1, 1.0)},
        {"src": "chefe_vigia_morte", "t": beats(35), "d": beats(5), "m": 16.2, "zoom": (1.0, 1.06)},
        {"src": "chefe_vigia_morte", "t": beats(40), "d": beats(8.5), "m": 22.9, "zoom": (1.06, 1.16)},
        {"src": "hook_horda", "t": beats(48.5), "d": 30.0 - beats(48.5), "m": 1.2, "zoom": (1.18, 1.05)},
    ],
    "captions": [
        {"t": 0.0, "d": beats(4), "html": '1 contra <span class="hl">1.500</span>'},
        {"t": beats(4), "d": beats(5), "html": 'Ela só tem <span class="hl">isso…</span>'},
        {"t": beats(9), "d": beats(5), "html": 'Escolha <span class="hl">1 de 3</span>'},
        {"t": beats(14), "d": beats(4), "html": 'Nível <span class="hl">8</span>'},
        {"t": beats(23), "d": beats(8), "html": 'A tela <span class="hl">inteira</span>', "pulse": beats(4)},
        {"t": beats(35), "d": beats(5), "html": 'O chefe chega<span class="sm">aos 10:00</span>'},
        {"t": beats(48.5), "d": 30.0 - beats(48.5), "html": 'De <span class="hl">novo?</span>'},
    ],
    "stamps": [
        {"t": beats(19), "d": beats(4), "kicker": "Evolução", "html": "Chuva de<br>Meteoros", "soul": True},
        {"t": beats(45), "d": beats(3.5), "kicker": "Vigia das Cinzas", "html": "Chefe<br>derrotado"},
    ],
    "flashes": [(beats(19), .9), (beats(23), .5), (beats(45), .8)],
    "shakes": [(beats(4), 14), (beats(19), 26), (beats(23), 22), (beats(27), 18), (beats(31), 18), (beats(35), 14), (beats(45), 26)],
    "music": [
        {"src": "music_boss.ogg", "t": 0.0, "d": beats(18.5), "m": M0, "fo": .15},
        {"src": "music_boss.ogg", "t": beats(19), "d": 30.0 - beats(19), "m": M0 + beats(19), "fo": .6},
    ],
    "sfx": [
        (0.0, "roar.wav", .55), (beats(4), "whoosh.wav", .6), (beats(9), "levelup.ogg", .8), (beats(14), "boom.wav", .55),
        (beats(18.6), "evolve.wav", 1.0), (beats(19), "boom_big.wav", .9), (beats(23), "boom_big.wav", .7), (beats(27), "boom.wav", .7),
        (beats(35), "roar.wav", .8), (beats(45), "stamp.wav", 1.0), (beats(45.3), "coins.wav", .7), (beats(48.5), "whoosh.wav", .6),
    ],
}

# ================================================================== REELS (45 s, showcase)
GEMS = ["gem_fireball", "gem_ice_lance", "gem_chain_lightning", "gem_seismic", "gem_blades", "gem_quake", "gem_dagger_fan", "gem_arrow_rain",
        "gem_spike_trap", "gem_ancestral_totem", "gem_ballista", "gem_banner", "gem_boomerang", "gem_cyclone", "gem_frost_nova", "gem_golem",
        "gem_hammers", "gem_skeletons", "gem_skeleton_archers", "gem_skeleton_mages", "gem_spectres", "gem_storm_orb", "gem_tornado_shot", "gem_toxic_rain",
        "sup_multi", "sup_pierce", "sup_chain", "sup_area", "sup_echo", "sup_fork", "sup_cooldown", "sup_crit_focus", "sup_leech", "sup_poison",
        "sup_proj_nova", "sup_ricochet"]
REELS = {
    "duration": 45.0,
    "shots": [
        {"src": "pantano_horda", "t": 0.0, "d": beats(6), "m": 0.3, "zoom": (1.9, 1.0), "origin": "50% 22%"},
        {"src": "vanguarda_evo", "t": beats(6), "d": beats(5), "m": 0.6, "zoom": (1.0, 1.08)},
        {"src": "vanguarda_evo", "t": beats(11), "d": beats(4), "m": 13.0, "zoom": (1.08, 1.0)},
        {"src": "hub", "t": beats(15), "d": beats(8), "m": 0.6, "wide": True, "x": -260, "pan": (0, -720), "zoom": (1.0, 1.0)},
        {"src": "hub", "t": beats(23), "d": beats(8), "m": 6.0, "wide": True, "x": -700, "pan": (120, -260), "zoom": (1.0, 1.08)},
        {"src": "cacadora_evo", "t": beats(31), "d": beats(4), "m": 9.5, "zoom": (1.0, 1.08)},
        {"src": "arcanista_raio", "t": beats(35), "d": beats(4), "m": 6.5, "zoom": (1.08, 1.0)},
        {"src": "lacaios", "t": beats(39), "d": beats(4), "m": 2.0, "zoom": (1.0, 1.08)},
        {"src": "evo_meteoro", "t": beats(43), "d": beats(4), "m": 5.4, "zoom": (1.0, 1.06)},
        {"src": "chefe_ruinas", "t": beats(47), "d": beats(4), "m": 16.8, "zoom": (1.1, 1.0)},
        {"src": "chefe_pantano", "t": beats(51), "d": beats(4), "m": 15.4, "zoom": (1.1, 1.0)},
        {"src": "chefe_catacumbas", "t": beats(55), "d": beats(4), "m": 12.2, "zoom": (1.1, 1.0)},
        {"src": "chefe_vigia_morte", "t": beats(59), "d": beats(4), "m": 16.4, "zoom": (1.1, 1.0)},
        {"src": "chefe_abismo", "t": beats(63), "d": beats(4), "m": 15.5, "zoom": (1.0, 1.0), "origin": "30% 40%"},
        {"src": "hub", "t": beats(67), "d": beats(7), "m": 11.2, "wide": True, "x": -700, "pan": (300, -300), "zoom": (1.0, 1.04)},
        {"src": "hub", "t": beats(74), "d": 45.0 - beats(74), "m": 16.6, "wide": True, "x": -760, "pan": (0, -260), "zoom": (1.0, 1.04)},
    ],
    "gemgrids": [{"id": "gg", "t": beats(19), "d": beats(4), "icons": GEMS, "stagger": .02, "drift": -120}],
    "captions": [
        {"t": 0.3, "d": beats(6) - .3, "html": 'Mil inimigos.<span class="sm">Você não mira.</span>'},
        {"t": beats(6), "d": beats(9), "html": 'Suas skills<br>atacam <span class="hl">sozinhas</span>'},
        {"t": beats(15), "d": beats(4), "html": '<span class="hl">39</span> gemas<span class="sm">46 suportes</span>'},
        {"t": beats(19), "d": beats(4), "html": 'Cada uma<br>com <span class="hl">um desenho</span>', "low": True},
        {"t": beats(23), "d": beats(8), "html": '<span class="hl">183</span> nós<span class="sm">11 keystones</span>'},
        {"t": beats(31), "d": beats(12), "html": '3 classes<span class="sm">6 Ascendências</span>'},
        {"t": beats(47), "d": beats(20), "html": '<span class="hl">5</span> chefes<span class="sm">cada um com o seu jogo</span>'},
        {"t": beats(67), "d": beats(7), "html": 'Chaves, mapas<br>e <span class="hl">crafting</span>'},
    ],
    "chips": [
        {"t": beats(31), "d": beats(4), "text": "Caçadora · Tormenta de Lâminas"},
        {"t": beats(35), "d": beats(4), "text": "Arcanista · Tempestade Viva"},
        {"t": beats(39), "d": beats(4), "text": "Invocador · Espectros e Magos"},
        {"t": beats(47), "d": beats(4), "text": "Guardião das Ruínas"},
        {"t": beats(51), "d": beats(4), "text": "Mãe do Lodo"},
        {"t": beats(55), "d": beats(4), "text": "Arquivista Morto"},
        {"t": beats(59), "d": beats(4), "text": "Vigia das Cinzas"},
        {"t": beats(63), "d": beats(4), "text": "O Sem-Rosto"},
    ],
    "stamps": [
        {"t": beats(43), "d": beats(4), "kicker": "12 evoluções secretas", "html": "Evolução", "soul": True},
    ],
    "endcard": {"t": beats(77), "tag": "Sobreviva à horda. Monte a build.<br>Evolua a skill até ela tomar a tela.", "cta": "Lista de desejos"},
    "flashes": [(beats(6), .6), (beats(43), .9), (beats(47), .5), (beats(77), .4)],
    "shakes": [(beats(6), 18), (beats(11), 14), (beats(43), 24), (beats(47), 16), (beats(51), 16), (beats(55), 16), (beats(59), 20), (beats(63), 20)],
    "music": [
        {"src": "music_boss.ogg", "t": 0.0, "d": beats(42.6), "m": M0, "fo": .15},
        {"src": "music_boss.ogg", "t": beats(43), "d": 45.0 - beats(43), "m": M0 + beats(43), "fo": 1.2},
    ],
    "sfx": [
        (0.0, "roar.wav", .5), (beats(6), "boom_big.wav", .8), (beats(11), "boom.wav", .6), (beats(15), "whoosh.wav", .6),
        (beats(19), "levelup.ogg", .7), (beats(23), "whoosh.wav", .5), (beats(31), "boom.wav", .55), (beats(35), "boom.wav", .55),
        (beats(39), "boom.wav", .55), (beats(42.6), "evolve.wav", 1.0), (beats(43), "boom_big.wav", .9), (beats(47), "roar.wav", .7),
        (beats(51), "boom.wav", .6), (beats(55), "boom.wav", .6), (beats(59), "roar.wav", .6), (beats(63), "boom_big.wav", .7),
        (beats(67), "coins.wav", .7), (beats(70), "rare.wav", .6), (beats(77), "stamp.wav", .9),
    ],
}
