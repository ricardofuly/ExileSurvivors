#!/usr/bin/env bash
# Grava as cenas de gameplay dos vídeos (Shorts/Reels) com o Movie Maker do Godot, em pé (1080x1920),
# e converte cada uma para MP4 (H.264) em marketing/footage/. Uso: bash marketing/record.sh [cena ...]
# O override.cfg temporário muda só o tamanho da janela de gravação; é apagado no fim (mesmo com erro).
set -u
cd "$(dirname "$0")/.."
GODOT="${GODOT:-F:/Dev/Godot_v4.7.2/Godot_v4.7.2-stable_mono_win64_console.exe}"
OUT=marketing/footage
mkdir -p "$OUT"
trap 'rm -f override.cfg' EXIT
printf '[display]\nwindow/size/viewport_width=1080\nwindow/size/viewport_height=1920\nwindow/size/window_width_override=1080\nwindow/size/window_height_override=1920\n' > override.cfg

rec() {  # rec <nome> <segundos> <opções do jogo...>
  local name=$1 secs=$2; shift 2
  if [ "${ONLY:-}" != "" ] && [[ " $ONLY " != *" $name "* ]]; then return; fi
  echo "== $name (${secs}s)"
  "$GODOT" --path . --write-movie "$OUT/$name.avi" --fixed-fps 60 --quit-after $((secs * 60)) -- --autorun "$@" 2>&1 \
    | grep -E "Done recording|recorded in|SCRIPT ERROR|BOSS_ATK|RUN_RESULT" | sort | uniq -c | head -20
  ffmpeg -y -loglevel error -i "$OUT/$name.avi" -c:v libx264 -preset medium -crf 17 -pix_fmt yuv420p -c:a aac -b:a 192k "$OUT/$name.mp4" && rm -f "$OUT/$name.avi"
}

ONLY="${*:-}"
# ---- Shorts
rec hook_horda   15 --class=arcanista --skills=fireball --biome=ruinas --stress=900 --godmode --nohud --nocards --zoom=0.95 --seed=3
rec bola_cresce  50 --class=arcanista --skills=fireball --biome=ruinas --godmode --zoom=0.75 --seed=5
rec evo_meteoro  45 --class=arcanista --skills=fireball --biome=ruinas --cheat --godmode --stress=700 --nocards --zoom=0.9 --seed=8
rec chefe_vigia  60 --class=arcanista --skills=fireball --biome=deserto --bossat=5 --cheat --noevo --godmode --nocards --zoom=0.95 --seed=4
# ---- Reels
rec pantano_horda 15 --class=vanguarda --skills=seismic --biome=pantano --stress=900 --godmode --nohud --nocards --zoom=1.1 --seed=11
rec vanguarda_evo 30 --class=vanguarda --skills=seismic --biome=ruinas --cheat --godmode --stress=500 --nocards --zoom=0.85 --seed=2
rec cacadora_evo  25 --class=cacadora --skills=dagger_fan --biome=pantano --cheat --godmode --stress=500 --nocards --zoom=0.9 --seed=6
rec arcanista_raio 25 --class=arcanista --skills=chain_lightning --biome=catacumbas --cheat --godmode --stress=500 --nocards --zoom=0.9 --seed=9
rec lacaios       25 --class=arcanista --skills=spectres,skeleton_mages --biome=ruinas --cheat --noevo --godmode --stress=400 --nocards --zoom=0.85 --seed=12
rec chefe_ruinas  28 --class=arcanista --skills=ice_lance --biome=ruinas --bossat=4 --godmode --nohud --nocards --zoom=1.0 --seed=21
rec chefe_pantano 28 --class=arcanista --skills=ice_lance --biome=pantano --bossat=4 --godmode --nohud --nocards --zoom=1.0 --seed=22
rec chefe_catacumbas 28 --class=arcanista --skills=ice_lance --biome=catacumbas --bossat=4 --godmode --nohud --nocards --zoom=1.0 --seed=23
rec chefe_abismo  28 --class=arcanista --skills=ice_lance --biome=abismo --bossat=4 --godmode --nohud --nocards --zoom=1.0 --seed=24
# luta do Vigia com a Chuva de Meteoros (o chefe cai na tela)
rec chefe_vigia_morte 55 --class=arcanista --skills=fireball --biome=deserto --bossat=12 --cheat --godmode --nocards --zoom=0.95 --seed=4
echo "GRAVACAO OK"
