"""Prepara as artes em neon e gravura para o jogo.

    python3 tools/cartas_tecnicas.py PASTA

PASTA tem as figuras de 1024x1024 com o nome <carta>_<neon|gravura>_<semente>.webp,
feitas com os pedidos de cartas_tecnicas.json. O papel da gravura fica da cor das
folhas dos menus (Style.RAISED) e as bordas somem nela; as do neon somem no preto.
"""
import sys
from pathlib import Path

import numpy as np
from PIL import Image

SAIDA = Path(__file__).resolve().parent.parent / "assets/ilustracoes"
PAPEL = np.array([0xEF, 0xE8, 0xD6], float)
LADO = 768


def borda(fracao: float) -> np.ndarray:
    t = np.linspace(0, 1, LADO)
    return np.clip(np.minimum(t, 1 - t) / fracao, 0, 1)


for arq in sorted(Path(sys.argv[1]).glob("*.webp")):
    carta, estilo, _ = arq.stem.rsplit("_", 2)
    a = np.asarray(Image.open(arq).convert("RGB").resize((LADO, LADO), Image.LANCZOS), float)
    if estilo == "gravura":
        faixas = np.concatenate([a[60:90].reshape(-1, 3), a[-90:-60].reshape(-1, 3)])
        a = np.clip(a * 255 / np.percentile(faixas, 60, axis=0), 0, 255)
        a = PAPEL + (PAPEL * a / 255 - PAPEL) * (borda(.09)[:, None] * borda(.04)[None])[..., None]
    else:
        a = a * (borda(.03)[:, None] * borda(.03)[None])[..., None]
    destino = SAIDA / estilo / f"{carta}.webp"
    destino.parent.mkdir(exist_ok=True)
    Image.fromarray(a.round().clip(0, 255).astype("uint8")).save(destino, quality=88, method=6)
    print(destino.name, estilo)
