"""Imagens da tela de carregamento da página: nave de perfil (Blender), Terra, Marte e fonte.

Uso (dentro de tools/): python3 abertura.py   (grava em web/)
"""
import subprocess

import numpy as np
from PIL import Image

import oficina as of
from pecas_torneadas import RAIZ

WEB = RAIZ / "web"


def globo(nome, lon, lat=18, n=300, luz=1., ar=(0, 0, 0)):
    tex = np.asarray(Image.open(RAIZ / f"assets/mundos/{nome}.jpg").convert("RGB")).astype(np.float32)
    h, w = tex.shape[:2]
    g = 3 * n
    y, x = np.mgrid[0:g, 0:g]
    x, y = (x + .5) / g * 2 - 1, 1 - (y + .5) / g * 2
    r2 = x * x + y * y
    z = np.sqrt(np.clip(1 - r2, 0, 1))
    a = np.radians(lat)
    v, f = y * np.cos(a) + z * np.sin(a), z * np.cos(a) - y * np.sin(a)
    la, lo = np.arcsin(np.clip(v, -1, 1)), np.arctan2(x, f) + np.radians(lon)
    cor = tex[np.clip(((.5 - la / np.pi) * h).astype(int), 0, h - 1), ((lo / (2 * np.pi) + .5) % 1 * w).astype(int) % w]
    cor = 255 * (cor / 255) ** luz + np.array(ar, np.float32) * (.35 + .65 * (1 - z[..., None]) ** 2)
    im = np.dstack([cor * (.55 + .45 * z[..., None]) * 1.12, (r2 <= 1) * 255]).clip(0, 255).astype(np.uint8)
    Image.fromarray(im, "RGBA").resize((n, n), Image.LANCZOS).save(WEB / f"{nome}.webp", quality=84)


if __name__ == "__main__":
    globo("terra", -50, luz=.62, ar=(50, 105, 190))
    globo("marte", -70, luz=.85)
    of.limpar()
    of.PECAS["capsula_criogenica"]()
    of.sombra()
    of.foto("/tmp/nave.png", (0, -1, .16))
    im = Image.open("/tmp/nave.png")
    im.resize((320, round(320 * im.height / im.width)), Image.LANCZOS).save(WEB / "nave.webp", quality=88)
    subprocess.run(["pyftsubset", str(RAIZ / "assets/fontes/Exo2.ttf"), "--unicodes=U+0020-007E,U+00A0-00FF,U+2013,U+2014,U+2026",
                    "--flavor=woff2", f"--output-file={WEB / 'exo2.woff2'}"], check=True)
