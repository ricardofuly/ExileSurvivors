# Vídeos curtos (Shorts e Reels)

Os vídeos são montados com [HyperFrames](https://hyperframes.heygen.com) (HTML + GSAP renderizado com Chrome headless e FFmpeg) a partir de gameplay real gravado pelo próprio jogo. A pasta tem `.gdignore`: o Godot não importa nada daqui.

| Arquivo | O que é |
|---|---|
| `record.sh` | Grava as cenas com o Movie Maker do Godot, em pé (1080×1920, 60 fps), e converte para MP4 em `footage/` |
| `../tools/showcase_hub.tscn` | Passeio automático pelo hub (Gemas, Árvore, Atlas, Bancada) com um personagem de demonstração; grava `footage/hub.mp4` em 16:9 |
| `cuts.py` | Lista de cortes dos dois vídeos: trecho de cada cena, legendas, carimbos, etiquetas, clarões, tremores, trilha e efeitos sonoros (cortes na batida da faixa, 113,5 BPM) |
| `build.py` | Gera `shorts/index.html` e `reels/index.html` a partir de `cuts.py` |
| `shared/` | Fontes do jogo (Cinzel, Barlow), trilha e efeitos sonoros do jogo, ícones das gemas |
| `out/` | Vídeos finais |

## Refazer do zero

```bash
bash marketing/record.sh                       # todas as cenas (~35 min); ou: bash marketing/record.sh chefe_vigia_morte
GODOT=... "$GODOT" --path . --write-movie marketing/footage/hub.avi --fixed-fps 60 res://tools/showcase_hub.tscn
python marketing/build.py                      # depois de mudar cuts.py
cd marketing/shorts && npx hyperframes@0.9.67 check && npx hyperframes@0.9.67 render --fps 30 -o ../out/exile_survivors_shorts.mp4
cd marketing/reels  && npx hyperframes@0.9.67 render --fps 30 -o ../out/exile_survivors_reels.mp4
```

As cenas novas precisam estar em `shorts/assets/footage` e `reels/assets/footage` (hard links de `footage/`).

## Como o jogo grava

- `--write-movie` liga o modo cinema (`Run.cinematic`): o bot joga em tempo real (nos testes ele roda 8× mais rápido) e mostra a tela de cartas por 1,5 s a cada nível (`--nocards` desliga).
- O tamanho do vídeo vem da janela do projeto; o `record.sh` cria um `override.cfg` temporário de 1080×1920 e apaga no fim.
- `--stress=N` mantém N inimigos vivos (horda cheia sem esperar minutos), `--cheat` deixa as skills no nível 8 e abre Relíquias, `--noevo` não abre Relíquias, `--godmode` deixa invulnerável, `--zoom` aproxima a câmera.
- O áudio gravado não entra nos vídeos: a música recomeçaria a cada corte. A trilha ("God of darkness", DavidKBD, Eternity Pack) e os efeitos do jogo entram pela composição. Conferir a licença do Eternity Pack para uso promocional antes de publicar.
