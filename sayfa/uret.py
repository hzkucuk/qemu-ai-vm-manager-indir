#!/usr/bin/env python3
"""Tanıtım sayfasını altı dilde docs/ içine yazar. Kullanım: uret.py <uygulama sürümü>"""
import html, json, pathlib, re, sys
from guncellemeler import DILLER, GUNCELLEMELER, SAYFA
from metin import FIYAT, METIN, METIN_SURUMU, OZ
surum = sys.argv[1]
assert re.fullmatch(r"\d+\.\d+\.\d+", surum), "sürüm X.Y.Z olmalı"
assert surum == METIN_SURUMU, "önce metin.py yeni sürüme göre gözden geçirilmeli"
def sayi(v): return tuple(map(int, v.split(".")))
GUNCEL = [g for g in GUNCELLEMELER if sayi(g[0]) <= sayi(surum)]
assert GUNCEL and GUNCEL[0][0] == surum, f"önce guncellemeler.py'ye {surum} yazılmalı"
for v, _, m in GUNCELLEMELER: assert m.keys() == set(DILLER) == METIN.keys() and len({len(x) for x in m.values()}) == 1, v
docs = pathlib.Path(__file__).resolve().parent.parent / "docs"
depo = "https://github.com/hzkucuk/qemu-ai-vm-manager-indir"
site = "https://hzkucuk.github.io/qemu-ai-vm-manager-indir/"
e = html.escape
def yol(d): return "" if d == "en" else d + "/"
def dosya(son): return f"{depo}/releases/download/v{surum}/QEMU-AI-VM-Manager-{surum}-{son}"
DOSYA = {"Mac": [("dmg", "macos-arm64.dmg")], "Windows": [("exe", "windows-x64-setup.exe"), ("exe (ARM)", "windows-arm64-setup.exe")], "Linux": [("deb", "linux-x64.deb"), ("AppImage", "linux-x64.AppImage"), ("deb (ARM)", "linux-arm64.deb"), ("AppImage (ARM)", "linux-arm64.AppImage")]}
BOY = json.loads((docs.parent / "sayfa" / "boy.json").read_text())   # yeni-<dil>.webp yükseklikleri
AL = {"Lite": "https://buy.polar.sh/polar_cl_48W6K8FkdpQVdAKVw5t75DwjFnOaSzlyrqmPn1lv34T", "Pro": "https://buy.polar.sh/polar_cl_ZUQ4Co7XR1RzrKXoGbdQzUWB41PCAVrllnTLS0Y2JU6"}   # Polar ödeme sayfaları
PRO = {"pencere", "usb", "ekip"}
# Satır başına Mac, Windows, Linux
VAR = ["111", "111", "111", "101", "100", "100"]
for d, m in METIN.items():
    assert m.keys() == METIN["en"].keys() and all(len(m[k]) == len(METIN["en"][k]) for k in ("satir", "kosul", "gerek", "soru")), d
    kok = "" if d == "en" else "../"
    f = FIYAT[d]
    diller = "".join(f'<a href="{(kok + yol(x)) or "./"}" lang="{x}" hreflang="{x}" data-dil="{x}"{" aria-current=page" if x == d else ""}>{y["ad"]}</a>' for x, y in METIN.items())
    ozellik = "".join(f'<div><h3>{e(m[k][0])}{"<span class=pro>Pro</span>" if k in PRO else ""}</h3><p>{e(m[k][1])}</p></div>' for k in OZ)
    ikiz = "".join(f"<li><h3>{e(a)}</h3><p>{e(b)}</p></li>" for a, b in m["ikiz"][2])
    tablo = "".join(f'<tr><th scope="row">{e(s)}</th>' + "".join(f'<td>{m["var"]}</td>' if v == "1" else f'<td class="yok">{m["yok"]}</td>' for v in VAR[i]) + "</tr>" for i, s in enumerate(m["satir"]))
    dosyalar = "".join(f'<tr><th scope="row"><strong>{s}</strong><br><span class="soluk kucuk">{e(m["gerek"][i])}</span></th><td class="dosyalar">' + "".join(f'<a href="{dosya(b)}">.{a}</a>' for a, b in l) + "</td></tr>" for i, (s, l) in enumerate(DOSYA.items()))
    sss = "".join(f"<details><summary>{e(a)}</summary><p>{e(b)}</p></details>" for a, b in m["soru"])
    def plan(ad, ay, yil, ne): return f'<div><h3>{ad}</h3><p class="tutar">{e(m["ay"].format(ay))}</p><p class="soluk">{e(m["yil"].format(yil))}</p><p>{e(ne)}</p><p><a class="dugme" href="{AL[ad]}">{e(m["al"].format(ad))}</a></p></div>'
    indir = {s: [dosya(l[0][1]), m["indir"].format(s)] for s, l in DOSYA.items()}
    s = f"""<!DOCTYPE html>
<html lang="{d}">
<head>
<meta charset="utf-8">
<meta name="viewport" content="width=device-width, initial-scale=1">
<title>QEMU AI VM Manager: {e(m["baslik"])}</title>
<meta name="description" content="{e(m["giris"])}">
<link rel="canonical" href="{site}{yol(d)}">
{"".join(f'<link rel="alternate" hreflang="{x}" href="{site}{yol(x)}">' for x in METIN)}
<link rel="alternate" hreflang="x-default" href="{site}">
<meta property="og:title" content="{e(m["baslik"])}">
<meta property="og:description" content="{e(m["giris"])}">
<meta property="og:image" content="{site}resim/ayar-{d}.webp">
<link rel="icon" href="{kok}resim/simge.png">
<link rel="stylesheet" href="{kok}stil.css">
{'''<script>
// Kök adrese gelen, tarayıcısının diline gider; dil seçtiyse seçtiği kalır.
try { const D = ["en", "tr", "de", "es", "fr", "pt"], s = localStorage.getItem("dil") || navigator.languages.map((x) => x.slice(0, 2).toLowerCase()).find((x) => D.includes(x)); if (D.includes(s) && s !== "en") location.replace(s + "/" + location.hash); } catch {}
</script>''' if d == "en" else ""}
</head>
<body>
<header class="en"><img src="{kok}resim/simge.png" width="34" height="34" alt=""><strong>QEMU AI VM Manager</strong><nav aria-label="Language">{diller}</nav></header>
<main class="en">
<section class="giris">
<h1>{e(m["baslik"])}</h1>
<p>{e(m["giris"])}</p>
<div class="eylem"><a class="dugme" id="indir" href="{indir["Mac"][0]}">{e(indir["Mac"][1])}</a><a href="#dosya">{e(m["obur"])}</a></div>
<p class="soluk kucuk">{e(m["surum"].format(surum))} <a href="guncellemeler.html">{e(SAYFA[d][2])}</a></p>
<figure><div class="ikili"><img src="{kok}resim/ayar-{d}.webp" width="1600" height="1126" alt="{e(m["resim1"])}"><img src="{kok}resim/yeni-{d}.webp" width="900" height="{BOY[d]}" alt="{e(m["resim2"])}"></div></figure>
</section>
<section><div class="bas"><h2>{e(m["ikiz"][0])}<span class="pro">Pro</span></h2><p class="on">{e(m["ikiz"][1])}</p><ol>{ikiz}</ol><p class="soluk kucuk">{e(m["ikiz"][3])}</p></div></section>
<section><h2>{e(m["ozellik"])}</h2><div class="liste">{ozellik}</div></section>
<section><h2>{e(m["nerede"])}</h2><div class="kaydir"><table><thead><tr><td></td><th scope="col">Mac</th><th scope="col">Windows</th><th scope="col">Linux</th></tr></thead><tbody>{tablo}</tbody></table></div></section>
<section><h2>{e(m["fiyat"])}</h2>
<div class="fiyatlar">{plan("Lite", f[0], f[1], m["lite"])}{plan("Pro", f[2], f[3], m["prom"])}</div>
<p class="soluk">{e(m["vergi"])}</p>
<ul class="kosul">{"".join(f"<li>{e(k)}</li>" for k in m["kosul"])}</ul></section>
<section id="dosya"><h2>{e(m["dosya"])}</h2><div class="kaydir"><table><tbody>{dosyalar}</tbody></table></div></section>
<section><h2 style="margin-bottom:24px">{e(m["bil"])}</h2>{sss}</section>
</main>
<footer class="en"><p><a href="guncellemeler.html">{e(SAYFA[d][2])}</a><a href="{depo}/tree/main/kaynak">{e(m["kaynak"])}</a><a href="{depo}/issues">{e(m["sorun"])}</a></p><p class="soluk kucuk">{e(m["marka"])}</p></footer>
<script>
const p = navigator.userAgent, s = /Android|iPhone|iPad/.test(p) ? "" : /Windows/.test(p) ? "Windows" : /Linux/.test(p) ? "Linux" : "";
const L = {({k: v for k, v in indir.items() if k != "Mac"})!r};
if (s) {{ const a = document.getElementById("indir"); [a.href, a.textContent] = L[s];
  // Tarayıcı ARM bilgisayarı kendiliğinden söylemez, sorulunca söyler.
  const A = {{ Windows: {dosya("windows-arm64-setup.exe")!r}, Linux: {dosya("linux-arm64.deb")!r} }};
  if (/aarch64|arm64/i.test(p)) a.href = A[s];
  else navigator.userAgentData?.getHighEntropyValues(["architecture"]).then((b) => {{ if (b.architecture === "arm") a.href = A[s]; }}); }}
document.querySelectorAll("[data-dil]").forEach((a) => a.addEventListener("click", () => {{ try {{ localStorage.setItem("dil", a.dataset.dil); }} catch {{}} }}));
</script>
</body>
</html>
"""
    (docs / d).mkdir(exist_ok=True) if d != "en" else None
    (docs / yol(d) / "index.html").write_text(s)
    g = SAYFA[d]
    diller = "".join(f'<a href="{kok}{yol(x)}guncellemeler.html" lang="{x}" hreflang="{x}"{" aria-current=page" if x == d else ""}>{y["ad"]}</a>' for x, y in METIN.items())
    # İlk iki sürümün dosyaları indirme deposunda yoktur.
    liste = "".join(f'''<section class="guncel" id="v{v}"><div><h2><a href="#v{v}">{v}</a>{f'<span class="pro">{e(g[4])}</span>' if v == surum else ""}</h2><p class="soluk kucuk"><time datetime="{t}">{t}</time></p></div><div><ul>{"".join(f"<li>{e(x)}</li>" for x in l[d])}</ul>{f'<p class="kucuk"><a href="{depo}/releases/tag/v{v}">{e(g[5])}</a></p>' if sayi(v) > (0, 6, 0) else ""}</div></section>''' for v, t, l in GUNCEL)
    (docs / yol(d) / "guncellemeler.html").write_text(f"""<!DOCTYPE html>
<html lang="{d}">
<head>
<meta charset="utf-8">
<meta name="viewport" content="width=device-width, initial-scale=1">
<title>{e(g[0])}: QEMU AI VM Manager</title>
<meta name="description" content="{e(g[1])}">
<link rel="canonical" href="{site}{yol(d)}guncellemeler.html">
{"".join(f'<link rel="alternate" hreflang="{x}" href="{site}{yol(x)}guncellemeler.html">' for x in METIN)}
<link rel="icon" href="{kok}resim/simge.png">
<link rel="stylesheet" href="{kok}stil.css">
</head>
<body>
<header class="en"><img src="{kok}resim/simge.png" width="34" height="34" alt=""><strong><a class="ev" href="./">QEMU AI VM Manager</a></strong><nav aria-label="Language">{diller}</nav></header>
<main class="en">
<section class="giris"><h1>{e(g[0])}</h1><p>{e(g[1])}</p></section>
{liste}
</main>
<footer class="en"><p><a href="./">{e(g[3])}</a><a href="{depo}/issues">{e(m["sorun"])}</a></p></footer>
<script>
document.querySelectorAll("time").forEach((t) => (t.textContent = new Date(t.dateTime + "T12:00").toLocaleDateString(document.documentElement.lang, {{ day: "numeric", month: "long", year: "numeric" }})));
</script>
</body>
</html>
""")
print("tamam", surum)
