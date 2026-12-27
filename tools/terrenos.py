#!/usr/bin/env python3
"""Terrenos 3D dos pousos: relevo com crateras e rochas, numa malha só por lugar.

Uso: python3 tools/terrenos.py <pasta com as texturas e rochas do Poly Haven>
A malha é um disco com anéis cada vez mais largos: fina onde a nave pousa, larga
no horizonte. O centro é plano. A cor do vértice varia o tom do solo.
"""
import sys
from pathlib import Path
import numpy as np, trimesh, fast_simplification
from PIL import Image
from scipy.ndimage import gaussian_filter, map_coordinates
fonte = Path(sys.argv[1]); raiz = Path(__file__).resolve().parents[1] / "assets" / "solo"

def ruido(n, exp, g):
    f = np.fft.fftfreq(n)[:, None]**2 + np.fft.fftfreq(n)[None]**2; f[0, 0] = 1
    a = np.fft.ifft2(np.fft.fft2(g.normal(size=(n, n))) * f**(-exp / 2)).real
    return (a - a.mean()) / a.std()

def rochas():
    out = []
    for p in sorted((fonte / "rochas").glob("*/*.gltf")):
        m = trimesh.load(p, force="mesh"); m = trimesh.Trimesh(m.vertices, m.faces); m.merge_vertices()
        v, f = fast_simplification.simplify(m.vertices.astype("float32"), m.faces, 1 - min(1, 260 / len(m.faces)))
        m = trimesh.Trimesh(v, f); m.apply_translation(-m.bounding_box.centroid); m.apply_scale(1 / np.abs(m.vertices).max()); out.append(m)
    return out
R = rochas()

def cratera(d, r, prof):
    x = d / r
    taca = prof * (np.clip(x, 0, 1)**2 - 1) * 1.0
    borda = 0.32 * prof * np.exp(-((x - 1.0) / 0.22)**2)
    return np.where(x < 1, taca + borda, borda * np.exp(-(x - 1) * 1.2)) * (x < 3)

def terreno(nome, g, morro, onda, ncrat, prof, nroc, curva, tom, degrau=0.0):
    aneis = np.concatenate([[0], np.geomspace(1.2, 1500, 118)]); seg = 168
    th = np.arange(seg) * 2 * np.pi / seg
    r, a = np.meshgrid(aneis, th, indexing="ij"); a = a + (np.arange(len(aneis)) % 2)[:, None] * np.pi / seg
    x, z = r * np.cos(a), r * np.sin(a)
    grande, medio = ruido(512, 2.6, g), ruido(512, 2.0, g)
    pega = lambda m, X, Z, s: map_coordinates(m, [(X / s * 512) % 512, (Z / s * 512) % 512], order=3, mode="grid-wrap")
    C = []
    for _ in range(ncrat):
        rr = float(np.clip(2.5 * (1 - g.uniform())**-0.75, 2.5, 110)); dist = g.uniform(rr * 1.35 + 9, 90 + rr * 7); an = g.uniform(0, 2 * np.pi)
        C.append((dist * np.cos(an), dist * np.sin(an), rr))
    def alt(X, Z):
        d = np.hypot(X, Z)
        h = morro * np.clip((d - 90) / 700, 0, 1)**1.3 * (pega(grande, X, Z, 1900) * 0.5 + 0.75 + 0.18 * pega(medio, X, Z, 640))
        if degrau: h = h * 0.55 + degrau * np.round(h / degrau * 1.0) * 0.45
        h = h + onda * np.clip((d - 7) / 40, 0, 1) * pega(medio, X, Z, 120) * 0.5
        for cx, cz, rr in C: h = h + cratera(np.hypot(X - cx, Z - cz), rr, prof * rr)
        return h * np.clip((d - 5) / 7, 0, 1) - d**2 / (2 * curva)
    y = alt(x, z)
    V = np.stack([x, y, z], -1).reshape(-1, 3); F = []
    n = len(aneis)
    i, j = np.meshgrid(np.arange(n - 1), np.arange(seg), indexing="ij"); j2 = (j + 1) % seg
    p = lambda I, J: I * seg + J
    par = (i % 2 == 0)
    A = np.where(par[..., None], np.stack([p(i, j), p(i + 1, j), p(i, j2)], -1), np.stack([p(i, j), p(i + 1, j), p(i + 1, j2)], -1))
    B = np.where(par[..., None], np.stack([p(i, j2), p(i + 1, j), p(i + 1, j2)], -1), np.stack([p(i, j), p(i + 1, j2), p(i, j2)], -1))
    F = np.concatenate([A.reshape(-1, 3), B.reshape(-1, 3)])[:, ::-1]
    m = trimesh.Trimesh(V, F, process=False)
    c = 0.86 + 0.09 * pega(medio, x, z, 300) + 0.05 * pega(medio, x, z, 46)
    for cx, cz, rr in C: c = c + 0.10 * np.exp(-((np.hypot(x - cx, z - cz) / rr - 1) / 0.35)**2)
    partes = [(V, m.faces, m.vertex_normals, np.repeat(np.clip(c, .45, 1.12).reshape(-1, 1), 3, 1))]
    for k in range(nroc):
        s = float(np.clip(0.16 * (1 - g.uniform())**-0.62, 0.16, 5)); d = g.uniform(6.5 + s * 3, 26 + s * 60); an = g.uniform(0, 2 * np.pi)
        q = R[g.integers(len(R))].copy(); q.apply_transform(trimesh.transformations.random_rotation_matrix(g.uniform(size=3)))
        q.apply_scale([s, s * g.uniform(.55, .9), s]); X, Z = d * np.cos(an), d * np.sin(an)
        q.apply_translation([X, float(alt(np.array([X]), np.array([Z]))[0]) + s * 0.16, Z])
        partes.append((q.vertices, q.faces, q.vertex_normals, np.full((len(q.vertices), 3), g.uniform(.62, .95))))
    vs, fs, ns, cs, o = [], [], [], [], 0
    for v, f, nn, cc in partes: vs.append(v); fs.append(f + o); ns.append(nn); cs.append(cc); o += len(v)
    vs, ns, cs = np.concatenate(vs), np.concatenate(ns), np.concatenate(cs)
    cs = np.clip(cs / 1.12, 0, 1)
    t = trimesh.Trimesh(vs, np.concatenate(fs), vertex_normals=ns, process=False, vertex_colors=(np.c_[cs, np.ones(len(cs))] * 255).astype("uint8"))
    t.export(raiz / f"{nome}.glb"); print(nome, len(t.faces), (raiz / f"{nome}.glb").stat().st_size // 1024, "KB")

G = np.random.default_rng
terreno("lua", G(3), 95, 1.6, 70, 0.20, 90, 9000, None)
terreno("marte", G(8), 70, 1.1, 16, 0.13, 150, 26000, None, degrau=26)
terreno("polo", G(21), 60, 0.9, 5, 0.10, 34, 26000, None, degrau=30)
terreno("asteroide", G(5), 60, 3.2, 40, 0.16, 220, 700, None)

def textura(origem, nome, contraste=1.0):
    for s in ("cor", "nor"):
        im = Image.open(fonte / f"t_{origem}_{s}.jpg").convert("RGB").resize((1024, 1024), Image.LANCZOS)
        if s == "cor":   # só a variação de tom; a cor do lugar vem do jogo
            a = np.asarray(im.convert("L"), float); a = (a - gaussian_filter(a, 90, mode="wrap")) * contraste + 150
            im = Image.fromarray(np.clip(a, 0, 255).astype("uint8"))
        im.save(raiz / f"{nome}_{s}.jpg", quality=84)
textura("moon_01", "po", 2.2); textura("red_laterite_soil_stones", "cascalho", 1.6); textura("snow_02", "gelo", 1.3)
