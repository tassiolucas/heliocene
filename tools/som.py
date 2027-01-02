#!/usr/bin/env python3
"""Prepara os sons do jogo a partir dos MP3 gerados no ElevenLabs.

Uso: python3 tools/som.py PASTA_DOS_BRUTOS
Precisa de ffmpeg (com libvorbis) e numpy. Escreve assets/sons/*.ogg.

- Corta o silêncio do começo, para o som sair junto com o toque.
- Iguala o volume; o equilíbrio entre os sons fica em ui/som.gd.
- Nos contínuos, funde o fim com o começo, para a repetição não estalar.
- Cada música sai também em MP3 para a página web (web/musica_*.mp3), tocada por
  web/musica.js. O MP3 traz uma sobra da própria volta nas duas pontas, para o
  atraso que o formato acrescenta não aparecer na emenda.
- Faz uma versão abafada (_casco) dos sons ouvidos de dentro da nave, no vácuo.
"""
import pathlib
import re
import subprocess
import sys

import numpy as np

HZ = 44100
RAIZ = pathlib.Path(__file__).resolve().parent.parent
SAIDA = RAIZ / "assets" / "sons"
SAIDA_MUSICA = RAIZ / "assets" / "musicas"
WEB = RAIZ / "web"
MARGEM = 0.1
CONTINUOS = ["motor_termico", "motor_eletrico", "escavacao", "aerofreio", "amb_marte", "amb_venus", "amb_cabine", "amb_terra"]
CASCO = ["motor_termico", "motor_eletrico", "escavacao", "toque_solo"]
MUSICAS = ["menu", "mapa", "viagem", "vitoria"]
COMECO = {"lancamento": 0.75}   # segundos cortados: a ignição cai junto com a chama da cena
FUSAO = 0.5
# Trecho usado de cada música, em segundos: fora a entrada e a saída em silêncio, para repetir sem buraco.
TRECHO = {"menu": (0.0, 56.8), "mapa": (3.0, 111.0), "viagem": (4.0, 82.5), "vitoria": (0.0, 9.5)}


def ler(arq, canais, filtro="anull"):
    cmd = ["ffmpeg", "-v", "error", "-i", str(arq), "-af", filtro, "-ac", str(canais), "-ar", str(HZ), "-f", "f32le", "-"]
    return np.frombuffer(subprocess.run(cmd, check=True, capture_output=True).stdout, np.float32).reshape(-1, canais).astype(np.float64)


def volume(x, alvo):
    """Leva a parte audível ao volume alvo (dB RMS) sem passar de -2 dB de pico."""
    blocos = np.array([np.sqrt(np.mean(b ** 2)) for b in np.array_split(x, max(1, len(x) // 2205))])
    forte = np.sqrt(np.mean(blocos[blocos > blocos.max() * 0.2] ** 2))
    x = x * 10 ** (alvo / 20) / forte
    pico = 10 ** (-2 / 20)
    return np.tanh(x / pico) * pico if np.abs(x).max() > pico else x


def emendar(x, segundos):
    """Tira as bordas do MP3 e funde o fim com o começo."""
    borda, n = int(0.05 * HZ), int(segundos * HZ)
    x = x[borda:-borda]
    k = np.linspace(0, np.pi / 2, n)[:, None]
    inicio = x[:n] * np.sin(k) + x[-n:] * np.cos(k)
    return np.concatenate([inicio, x[n:-n]])


def cortar(x, nome):
    if nome in COMECO:
        x = x[int(COMECO[nome] * HZ):]
    else:
        alto = np.abs(x).max(axis=1)
        x = x[max(0, int(np.argmax(alto > alto.max() * 0.06)) - 200):]
    sai = min(len(x), int(0.06 * HZ))
    x[-sai:] *= np.linspace(1, 0, sai)[:, None]
    return x


def gravar(x, nome, q, pasta=SAIDA):
    cmd = ["ffmpeg", "-v", "error", "-y", "-f", "f32le", "-ar", str(HZ), "-ac", str(x.shape[1]), "-i", "-", "-c:a", "libvorbis", "-q:a", str(q),
           "-map_metadata", "-1", "-fflags", "+bitexact", "-flags:a", "+bitexact", str(pasta / f"{nome}.ogg")]
    subprocess.run(cmd, check=True, input=x.astype(np.float32).tobytes())
    print(f"{nome:22} {len(x) / HZ:6.2f} s {(pasta / f'{nome}.ogg').stat().st_size / 1024:7.0f} KB")


def musica_web(x, nome, repete):
    n = int(MARGEM * HZ)
    if repete:
        js = (WEB / "musica.js").read_text()
        antes = dict(re.findall(r"(\w+): ([\d.]+)", re.search(r"const DURA = \{(.*?)\}", js)[1]))
        antes[nome] = f"{len(x) / HZ:.6f}"
        corpo = ", ".join(f"{k}: {v}" for k, v in sorted(antes.items()))
        (WEB / "musica.js").write_text(re.sub(r"const DURA = \{.*?\}", f"const DURA = {{ {corpo} }}", js))
        x = np.concatenate([x[-n:], x, x[:n]])
    cmd = ["ffmpeg", "-v", "error", "-y", "-f", "f32le", "-ar", str(HZ), "-ac", "2", "-i", "-", "-c:a", "libmp3lame", "-b:a", "96k",
           "-map_metadata", "-1", str(WEB / f"musica_{nome}.mp3")]
    subprocess.run(cmd, check=True, input=x.astype(np.float32).tobytes())


def main():
    SAIDA.mkdir(parents=True, exist_ok=True)
    SAIDA_MUSICA.mkdir(parents=True, exist_ok=True)
    for arq in sorted(pathlib.Path(sys.argv[1]).glob("*.mp3")):
        nome = arq.stem
        if nome in MUSICAS:
            de, ate = TRECHO[nome]
            x = volume(ler(arq, 2)[int(de * HZ):int(ate * HZ)], -20)
            repete = nome != "vitoria"
            x = emendar(x, 4.0) if repete else cortar(x, nome)
            gravar(x, nome, 1, SAIDA_MUSICA)
            musica_web(x, nome, repete)
            continue
        canais = 2 if nome.startswith("amb_") else 1
        for sufixo, filtro in [("", "anull")] + ([("_casco", "lowpass=f=420:p=2,lowpass=f=700")] if nome in CASCO else []):
            x = ler(arq, canais, filtro).copy()
            x = emendar(x, FUSAO) if nome in CONTINUOS else cortar(x, nome)
            gravar(volume(x, -20), nome + sufixo, 1)


main()
