// Música na versão web. O navegador baixa e decodifica fora da linha principal, então
// trocar de música não trava o jogo, e o arquivo só desce quando vai tocar.
window.HelioMusica = (() => {
  const TROCA = 1.6;            // segundos para uma dar lugar a outra
  const MARGEM = 0.1;           // sobra no começo do MP3; ver musica_web em tools/som.py
  const MESA = { menu: 0.7, mapa: 0.45, viagem: 0.56, vitoria: 0.8 };
  const DURA = { mapa: 103.900000, menu: 52.700000, viagem: 74.400000 };              // segundos de cada volta, escritos por tools/som.py
  let ctx = null, geral = null, volume = 0, atual = '', viva = null;
  const onde = {};              // música -> ponto em que parou
  const baixando = new Set();
  let falhas = 0;

  // Saídas de som da página: a da música e a do Godot (efeitos). O iPad e o iPhone param as
  // duas quando algo interrompe (ligação, Siri, outro app, caixa do sistema) e nem sempre
  // religam; às vezes dizem "running" com o relógio parado. A vigia religa todas.
  const C = window.AudioContext || window.webkitAudioContext;
  const saidas = [];            // {c, t: relógio na última olhada, parado: olhadas sem andar, tocou}
  if (C) {
    window.AudioContext = class extends C {
      constructor(...a) { super(...a); saidas.push({ c: this, t: -1, parado: 0, tocou: false }); }
    };
    ctx = new window.AudioContext();   // já na abertura, para um toque durante o carregamento valer
    geral = ctx.createGain();
    geral.gain.value = 0;
    geral.connect(ctx.destination);
  }
  const religa = s => {
    if (s.c.state === 'closed' || document.hidden) return;
    if (s.c.state !== 'running') s.c.resume().catch(() => {});
    else if (s.parado >= 2) { s.parado = 0; s.c.suspend().then(() => s.c.resume()).catch(() => {}); }
  };
  const acorda = () => saidas.forEach(religa);
  for (const e of ['pointerdown', 'pointerup', 'touchstart', 'touchend', 'click', 'keydown']) window.addEventListener(e, acorda, { capture: true, passive: true });
  for (const e of ['pageshow', 'focus']) window.addEventListener(e, () => saidas.forEach(s => s.tocou && religa(s)));
  document.addEventListener('visibilitychange', () => { if (!ctx) return; if (document.hidden) ctx.suspend().catch(() => {}); else acorda(); });
  setInterval(() => {
    if (document.hidden) return;
    for (const s of saidas) {
      const anda = s.c.currentTime !== s.t;
      s.t = s.c.currentTime;
      s.parado = s.c.state === 'running' && !anda ? s.parado + 1 : 0;
      if (s.c.state === 'running' && anda) s.tocou = true;
      else if (s.tocou) religa(s);   // antes do primeiro toque o navegador não deixa
    }
  }, 1000);

  const apaga = v => {
    if (!v) return;
    const t = ctx.currentTime;
    if (v.repete) onde[v.id] = (v.inicio + t - v.t0) % v.repete;
    v.ganho.gain.cancelScheduledValues(t);
    v.ganho.gain.setTargetAtTime(0, t, TROCA / 4);
    v.fonte.stop(t + TROCA);
  };
  const comeca = async id => {
    const r = await fetch(`musica_${id}.mp3`);
    if (!r.ok) throw new Error(`musica ${id}: ${r.status}`);
    const dados = await r.arrayBuffer();
    const som = await new Promise((ok, ruim) => ctx.decodeAudioData(dados, ok, ruim));
    if (atual !== id || volume <= 0 || viva && viva.id === id) return;   // mudou enquanto baixava
    const fonte = ctx.createBufferSource(), ganho = ctx.createGain(), repete = DURA[id] || 0;
    fonte.buffer = som;
    if (repete) { fonte.loop = true; fonte.loopStart = MARGEM; fonte.loopEnd = MARGEM + repete; }
    const t = ctx.currentTime, inicio = repete ? onde[id] || 0 : 0;
    ganho.gain.value = 0;
    ganho.gain.setTargetAtTime(MESA[id], t, repete ? TROCA / 4 : 0.05);
    fonte.connect(ganho).connect(geral);
    fonte.start(t, MARGEM * (repete ? 1 : 0) + inicio);
    viva = { id, fonte, ganho, repete, inicio, t0: t };
  };
  const confere = () => {
    if (viva && (viva.id !== atual || volume <= 0)) { apaga(viva); viva = null; }
    if (volume <= 0 || !atual || viva) return;
    if (!ctx || baixando.has(atual)) return;
    const id = atual;
    baixando.add(id);
    comeca(id).then(() => { falhas = 0; }, e => {   // rede ruim: tenta de novo, cada vez mais espaçado
      console.warn('Sem música:', e.message);
      setTimeout(confere, Math.min(30000, 1000 * 2 ** falhas++));
    }).finally(() => baixando.delete(id));
  };
  return {
    toca(id) { if (id !== atual) { atual = id; confere(); } },
    volume(v) { if (v === volume) return; volume = v; if (geral && v > 0) geral.gain.setTargetAtTime(v, ctx.currentTime, 0.05); confere(); },
    // Há música para tocar, mas o navegador ainda espera um toque?
    presa() { return !!ctx && volume > 0 && ctx.state !== 'running'; },
  };
})();
