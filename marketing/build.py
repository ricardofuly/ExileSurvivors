# Gera as composições HyperFrames dos vídeos (shorts/index.html e reels/index.html) a partir das listas
# de cortes em cuts.py. Uso: python marketing/build.py   (depois: npx hyperframes render shorts / reels)
import html, os, sys
sys.path.insert(0, os.path.dirname(__file__))
from cuts import SHORTS, REELS

W, H = 1080, 1920
CSS = """
@font-face { font-family: Cinzel; src: url(assets/fonts/Cinzel.ttf); font-weight: 400 900; }
@font-face { font-family: BarlowC; src: url(assets/fonts/BarlowCondensed-SemiBold.ttf); }
@font-face { font-family: Barlow; src: url(assets/fonts/Barlow-SemiBold.ttf); }
:root { --ember: #f2a33c; --ember-hi: #ffd08a; --soul: #63e0d0; --ink: #fff7ea; --night: #0b0a0d; }
* { margin: 0; padding: 0; box-sizing: border-box; }
html, body { width: 1080px; height: 1920px; overflow: hidden; background: var(--night); }
#root { position: relative; width: 1080px; height: 1920px; overflow: hidden; background: var(--night); }
#cam { position: absolute; inset: 0; }
.shot { position: absolute; inset: 0; width: 1080px; height: 1920px; object-fit: cover; }
.wide { object-fit: cover; }
.vignette { position: absolute; inset: 0; pointer-events: none;
  background: radial-gradient(ellipse at 50% 46%, rgba(0,0,0,0) 52%, rgba(0,0,0,.55) 100%),
              linear-gradient(180deg, rgba(0,0,0,.42) 0%, rgba(0,0,0,0) 22%, rgba(0,0,0,0) 70%, rgba(0,0,0,.5) 100%); }
.cap { position: absolute; left: 60px; right: 60px; top: 330px; text-align: center; font-family: BarlowC, sans-serif;
  font-size: 118px; line-height: .98; letter-spacing: .01em; text-transform: uppercase; color: var(--ink);
  -webkit-text-stroke: 10px #0b0a0d; paint-order: stroke fill; text-shadow: 0 10px 0 rgba(0,0,0,.35); }
.cap.low { top: auto; bottom: 230px; }
.cap .hl { color: var(--ember); }
.cap .sm { display: block; font-size: 66px; margin-top: 14px; color: var(--ember-hi); -webkit-text-stroke: 7px #0b0a0d; }
.stamp { position: absolute; left: 0; right: 0; top: 640px; text-align: center; font-family: Cinzel, serif; font-weight: 900;
  color: var(--ember); font-size: 112px; line-height: 1.02; letter-spacing: .02em; -webkit-text-stroke: 8px #160b02; paint-order: stroke fill;
  text-shadow: 0 0 40px rgba(242,163,60,.75), 0 0 90px rgba(242,163,60,.45); }
.stamp .k { display: block; font-family: BarlowC, sans-serif; font-weight: 400; font-size: 58px; letter-spacing: .3em; color: var(--ink); text-shadow: none; -webkit-text-stroke: 6px #160b02; margin-bottom: 8px; }
.stamp.soul { color: #c49bff; text-shadow: 0 0 40px rgba(196,155,255,.75), 0 0 90px rgba(150,90,255,.4); }
.flash { position: absolute; inset: 0; background: #fff; opacity: 0; pointer-events: none; }
.bars { position: absolute; left: 0; right: 0; height: 0; background: #000; }
.logo { position: absolute; left: 0; right: 0; top: 700px; text-align: center; font-family: Cinzel, serif; font-weight: 900; color: var(--ember);
  font-size: 128px; line-height: .95; letter-spacing: .04em; -webkit-text-stroke: 6px #160b02; paint-order: stroke fill;
  text-shadow: 0 0 50px rgba(242,163,60,.6); }
.tag { position: absolute; left: 80px; right: 80px; top: 1010px; text-align: center; font-family: Barlow, sans-serif; color: var(--ink); font-size: 46px; line-height: 1.25; }
.cta { position: absolute; left: 190px; right: 190px; top: 1200px; height: 128px; border: 4px solid var(--ember); background: rgba(242,163,60,.14);
  color: var(--ember-hi); font-family: BarlowC, sans-serif; font-size: 64px; letter-spacing: .12em; text-transform: uppercase;
  display: flex; align-items: center; justify-content: center; }
.gemgrid { position: absolute; left: 40px; right: 40px; top: 470px; display: grid; grid-template-columns: repeat(6, 1fr); gap: 14px; }
.gemgrid img { width: 154px; height: 154px; }
.panel { position: absolute; inset: 0; background: rgba(8,7,10,.55); }
.chip { position: absolute; left: 50%; top: 1500px; transform: translateX(-50%); padding: 14px 34px; border: 3px solid var(--ember); background: rgba(10,8,6,.82);
  font-family: BarlowC, sans-serif; color: var(--ember-hi); font-size: 54px; letter-spacing: .12em; text-transform: uppercase; white-space: nowrap; }
"""

import subprocess, functools
@functools.lru_cache(None)
def sfx_len(f):
    p = os.path.join(os.path.dirname(os.path.abspath(__file__)), "shared", "audio", f)
    out = subprocess.run(["ffprobe", "-v", "error", "-show_entries", "format=duration", "-of", "csv=p=0", p], capture_output=True, text=True).stdout
    return min(3.0, float(out.strip() or 3.0))

def esc(s):
    return html.escape(s, quote=True)

def build(spec, out_dir):
    dur = spec["duration"]
    els, tl = [], []
    # ---- planos (vídeo mudo; o som vem da trilha e dos efeitos)
    for i, s in enumerate(spec["shots"]):
        sid = f"v{i}"
        style = f'transform-origin: {s.get("origin", "50% 46%")};'
        if s.get("wide"):
            # gravação 16:9 (hub): ocupa a altura e anda de lado (pan)
            style += f' width: {int(1920 * 1920 / 1080)}px; height: 1920px; left: {s.get("x", -1170)}px;'
        els.append(f'<video id="{sid}" class="clip shot" src="assets/footage/{s["src"]}.mp4" muted playsinline '
                   f'data-start="{s["t"]:.3f}" data-duration="{s["d"]:.3f}" data-media-start="{s["m"]:.3f}" data-track-index="0" style="{style}"></video>')
        z0, z1 = s.get("zoom", (1.0, 1.08))
        tl.append(f'tl.fromTo("#{sid}", {{scale: {z0}}}, {{scale: {z1}, duration: {s["d"]:.3f}, ease: "none"}}, {s["t"]:.3f});')
        if s.get("pan"):
            x0, x1 = s["pan"]
            tl.append(f'tl.fromTo("#{sid}", {{x: {x0}}}, {{x: {x1}, duration: {s["d"]:.3f}, ease: "power1.inOut"}}, {s["t"]:.3f});')
    els.append('<div class="vignette"></div>')
    # ---- grade de gemas (reels)
    for g in spec.get("gemgrids", []):
        imgs = "".join(f'<img src="assets/gems/{n}.png" alt="">' for n in g["icons"])
        els.append(f'<div id="{g["id"]}" class="clip" data-start="{g["t"]:.3f}" data-duration="{g["d"]:.3f}" style="position:absolute;inset:0">'
                   f'<div class="panel" style="background:rgba(8,7,10,.86)"></div><div class="gemgrid">{imgs}</div></div>')
        tl.append(f'tl.from("#{g["id"]} .gemgrid img", {{scale: 0, opacity: 0, duration: .32, ease: "back.out(2.2)", stagger: {g.get("stagger", .025)}}}, {g["t"]:.3f});')
        tl.append(f'tl.to("#{g["id"]} .gemgrid", {{y: {g.get("drift", -260)}, duration: {g["d"]:.3f}, ease: "none"}}, {g["t"]:.3f});')
    # ---- legendas
    for i, c in enumerate(spec["captions"]):
        cid = f"c{i}"
        cls = "cap" + (" low" if c.get("low") else "")
        els.append(f'<div id="{cid}" class="clip {cls}" data-start="{c["t"]:.3f}" data-duration="{c["d"]:.3f}">{c["html"]}</div>')
        tl.append(f'tl.fromTo("#{cid}", {{scale: 1.35, opacity: 0, rotation: {c.get("rot", -2)}}}, {{scale: 1, opacity: 1, rotation: 0, duration: .22, ease: "back.out(2.6)"}}, {c["t"]:.3f});')
        if c.get("pulse"):
            tl.append(f'tl.to("#{cid}", {{scale: 1.06, duration: .12, yoyo: true, repeat: 1}}, {c["t"] + c["pulse"]:.3f});')
    # ---- carimbos
    for i, s in enumerate(spec.get("stamps", [])):
        sid = f"s{i}"
        cls = "stamp" + (" soul" if s.get("soul") else "")
        els.append(f'<div id="{sid}" class="clip {cls}" data-start="{s["t"]:.3f}" data-duration="{s["d"]:.3f}"><span class="k">{esc(s["kicker"])}</span>{s["html"]}</div>')
        tl.append(f'tl.fromTo("#{sid}", {{scale: 2.6, opacity: 0}}, {{scale: 1, opacity: 1, duration: .28, ease: "power4.out"}}, {s["t"]:.3f});')
        tl.append(f'tl.to("#{sid}", {{scale: 1.08, duration: {s["d"] - .28:.3f}, ease: "none"}}, {s["t"] + .28:.3f});')
    # ---- chips (rodapé com o nome de um chefe/skill)
    for i, c in enumerate(spec.get("chips", [])):
        cid = f"k{i}"
        els.append(f'<div id="{cid}" class="clip chip" data-start="{c["t"]:.3f}" data-duration="{c["d"]:.3f}">{esc(c["text"])}</div>')
        tl.append(f'tl.fromTo("#{cid}", {{y: 60, opacity: 0}}, {{y: 0, opacity: 1, duration: .25, ease: "power3.out"}}, {c["t"]:.3f});')
    # ---- tela final
    end = spec.get("endcard")
    if end:
        els.append(f'<div id="end" class="clip" data-start="{end["t"]:.3f}" data-duration="{dur - end["t"]:.3f}" style="position:absolute;inset:0">'
                   f'<div class="panel" style="background:rgba(8,7,10,.88)"></div><div class="logo">EXILE<br>SURVIVORS</div>'
                   f'<div class="tag">{end["tag"]}</div><div class="cta">{esc(end["cta"])}</div></div>')
        tl.append(f'tl.from("#end .panel", {{opacity: 0, duration: .5}}, {end["t"]:.3f});')
        tl.append(f'tl.from("#end .logo", {{scale: 1.6, opacity: 0, duration: .6, ease: "power4.out"}}, {end["t"] + .15:.3f});')
        tl.append(f'tl.from("#end .tag", {{y: 40, opacity: 0, duration: .4}}, {end["t"] + .6:.3f});')
        tl.append(f'tl.from("#end .cta", {{scale: .7, opacity: 0, duration: .4, ease: "back.out(2)"}}, {end["t"] + .9:.3f});')
        tl.append(f'tl.to("#end .cta", {{scale: 1.05, duration: .35, yoyo: true, repeat: 5}}, {end["t"] + 1.4:.3f});')
    # ---- clarões e tremores (no #cam, que contém os vídeos)
    els.append('<div id="flash" class="flash"></div>')
    # clarões: o CSS deixa #flash em opacidade 0; nenhum fromTo pode se aplicar antes do seu tempo
    for t, a in sorted(spec.get("flashes", [])):
        tl.append(f'tl.fromTo("#flash", {{opacity: {a}}}, {{opacity: 0, duration: .35, ease: "power2.out", immediateRender: false}}, {t:.3f});')
    for t, amp in spec.get("shakes", []):
        seq = [(amp, -amp * .6), (-amp * .8, amp * .5), (amp * .5, amp * .4), (-amp * .3, -amp * .3), (0, 0)]
        for k, (x, y) in enumerate(seq):
            tl.append(f'tl.to("#cam", {{x: {x:.1f}, y: {y:.1f}, duration: .04, ease: "none"}}, {t + k * .04:.3f});')
    # ---- som: trilha (em trechos, para os silêncios dramáticos) + efeitos
    audio = []
    for i, m in enumerate(spec["music"]):
        audio.append(f'<audio id="mu{i}" src="assets/audio/{m["src"]}" data-start="{m["t"]:.3f}" data-duration="{m["d"]:.3f}" data-media-start="{m["m"]:.3f}" '
                     f'data-volume="{m.get("vol", .85)}" data-fade-in="{m.get("fi", 0)}" data-fade-out="{m.get("fo", .08)}"></audio>')
    for i, (t, f, v) in enumerate(spec["sfx"]):
        audio.append(f'<audio id="fx{i}" src="assets/audio/{f}" data-start="{t:.3f}" data-duration="{sfx_len(f):.2f}" data-volume="{v}"></audio>')
    # câmera: vídeos dentro de #cam
    videos = [e for e in els if e.startswith("<video")]
    rest = [e for e in els if not e.startswith("<video")]
    body = (f'<div id="root" data-composition-id="main" data-start="0" data-duration="{dur}" data-width="{W}" data-height="{H}">\n'
            f'<div id="cam">\n' + "\n".join(videos) + "\n</div>\n" + "\n".join(rest) + "\n" + "\n".join(audio) + "\n</div>")
    page = f"""<!doctype html>
<html lang="pt-BR" data-resolution="portrait">
<head>
<meta charset="UTF-8" />
<meta name="viewport" content="width=1080, height=1920" />
<script src="https://cdn.jsdelivr.net/npm/gsap@3.15.0/dist/gsap.min.js"></script>
<style>{CSS}</style>
</head>
<body>
{body}
<script>
const tl = gsap.timeline({{ paused: true }});
{chr(10).join(tl)}
window.__timelines = window.__timelines || {{}};
window.__timelines["main"] = tl;
tl.seek(0);
</script>
</body>
</html>
"""
    with open(os.path.join(out_dir, "index.html"), "w", encoding="utf-8") as f:
        f.write(page)
    print("ok", out_dir, dur, "s,", len(spec["shots"]), "planos")

if __name__ == "__main__":
    base = os.path.dirname(os.path.abspath(__file__))
    build(SHORTS, os.path.join(base, "shorts"))
    build(REELS, os.path.join(base, "reels"))
