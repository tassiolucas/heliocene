"""Folhas de poeira e fogo: compila gas.c, simula e grava assets/efeitos/<nome>.png."""
import subprocess
from pathlib import Path

from PIL import Image

AQUI = Path(__file__).resolve().parent
subprocess.run(["gcc", "-O3", "-march=native", "-ffast-math", "-fopenmp", str(AQUI / "gas.c"), "-lm", "-o", "/tmp/gas"], check=True)
for nome in ("poeira", "fogo"):
    subprocess.run(["/tmp/gas", nome, f"/tmp/{nome}.rgba"], check=True)
    Image.frombytes("RGBA", (1536, 1536), Path(f"/tmp/{nome}.rgba").read_bytes()).save(AQUI.parents[1] / f"assets/efeitos/{nome}.png")
