#!/usr/bin/env python3
"""Prepara a versão web para o Cloudflare, que recusa arquivos com mais de 25 MiB.

Uso: python3 tools/web_cloudflare.py build/web build/cloudflare

Copia a pasta e corta todo arquivo grande em partes (o .wasm vai antes comprimido).
Um trecho posto no começo do index.html junta as partes quando o jogo as pede.
Nada precisa ser ajustado quando o jogo cresce: o número de partes sai do tamanho.
"""
import gzip
import json
import shutil
import sys
from pathlib import Path

LIMITE = 25 * 1024 * 1024
PARTE = 20 * 1024 * 1024
TIPOS = {".wasm": "application/wasm", ".js": "text/javascript"}

JUNTAR = """<script>
// Junta os arquivos que o tools/web_cloudflare.py cortou.
(() => {
  const cortados = %s;
  const original = window.fetch.bind(window);
  async function baixar(nome) {
    for (let vez = 1; ; vez++) {
      try {
        const r = await original(nome);
        if (r.ok) return r;
        throw new Error(nome + ': ' + r.status);
      } catch (e) {
        if (vez === 3) throw e;
        await new Promise((ok) => setTimeout(ok, 1000 * vez));
      }
    }
  }
  async function juntar(info) {
    let leitor = (await baixar(info.partes[0])).body.getReader();
    let proxima = 1;
    let corpo = new ReadableStream({
      async pull(saida) {
        for (;;) {
          const { done, value } = await leitor.read();
          if (!done) { saida.enqueue(value); return; }
          if (proxima === info.partes.length) { saida.close(); return; }
          leitor = (await baixar(info.partes[proxima++])).body.getReader();
        }
      },
    });
    if (info.gzip) corpo = corpo.pipeThrough(new DecompressionStream('gzip'));
    return new Response(corpo, { headers: { 'Content-Type': info.tipo } });
  }
  window.fetch = (pedido, opcoes) => {
    const nome = String((pedido && pedido.url) || pedido).split('/').pop().split('?')[0];
    return cortados[nome] ? juntar(cortados[nome]) : original(pedido, opcoes);
  };
})();
</script>
"""


def main(origem, destino):
    origem, destino = Path(origem), Path(destino)
    shutil.rmtree(destino, ignore_errors=True)
    shutil.copytree(origem, destino, ignore=shutil.ignore_patterns(".git", ".nojekyll"))
    cortados = {}
    for arquivo in sorted(destino.iterdir()):
        if not arquivo.is_file() or arquivo.stat().st_size <= LIMITE:
            continue
        dados = arquivo.read_bytes()
        comprimir = arquivo.suffix == ".wasm"
        if comprimir:
            dados = gzip.compress(dados, 9, mtime=0)
        partes = []
        for i in range(0, len(dados), PARTE):
            parte = destino / f"{arquivo.name}.parte{len(partes)}"
            parte.write_bytes(dados[i:i + PARTE])
            partes.append(parte.name)
        cortados[arquivo.name] = {
            "partes": partes,
            "gzip": comprimir,
            "tipo": TIPOS.get(arquivo.suffix, "application/octet-stream"),
        }
        arquivo.unlink()
    pagina = destino / "index.html"
    html = pagina.read_text(encoding="utf-8")
    onde = html.index("<script")
    pagina.write_text(html[:onde] + JUNTAR % json.dumps(cortados) + html[onde:], encoding="utf-8")
    grandes = [a.name for a in destino.rglob("*") if a.is_file() and a.stat().st_size > LIMITE]
    if grandes:
        sys.exit(f"Ainda há arquivos acima do limite do Cloudflare: {grandes}")
    for nome, info in cortados.items():
        print(f"{nome}: {len(info['partes'])} parte(s)")


if __name__ == "__main__":
    main(*sys.argv[1:])
