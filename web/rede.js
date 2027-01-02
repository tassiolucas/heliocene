// Sala com código: liga os aparelhos direto um ao outro (WebRTC). O servidor
// público do PeerJS só apresenta os aparelhos; as jogadas não passam por ele.
window.HelioRede = (() => {
  const PREFIXO = 'heliocene-v1-';
  let eu = null, ligados = {}, avisa = null;
  const diz = (tipo, id, dado) => avisa && avisa(tipo, String(id || ''), String(dado || ''));
  // Só para testes na própria máquina: ?sinal=localhost:9000
  const opcoes = () => {
    const s = new URLSearchParams(location.search).get('sinal') || '';
    const m = s.match(/^(localhost|127\.0\.0\.1):(\d+)$/);
    return m ? { host: m[1], port: +m[2], path: '/', secure: false } : {};
  };
  const cuida = c => {
    const dono = eu;
    let caiu = false;
    const sai = () => {
      if (caiu) return;
      caiu = true;
      if (eu !== dono) return;              // fui eu que saí da sala
      if (ligados[c.peer] === c) delete ligados[c.peer];
      diz('saiu', c.peer);
    };
    c.sai = sai;
    c.on('open', () => { c.visto = Date.now(); ligados[c.peer] = c; diz('entrou', c.peer); });
    c.on('data', d => { c.visto = Date.now(); if (d === '~') return; if (typeof d === 'string' && d.length < 600000) diz('dados', c.peer, d); });
    c.on('close', sai);
    c.on('error', sai);
    c.on('iceStateChanged', s => { if (s === 'failed' || s === 'closed') sai(); });
  };
  // Sinal de presença: quem fica calado por muito tempo caiu, mesmo sem avisar
  // (tela apagada, aba fechada). Se fui eu que dormi, a contagem recomeça.
  let batida = Date.now();
  setInterval(() => {
    const agora = Date.now(), dormi = agora - batida > 9000;
    batida = agora;
    for (const k in ligados) {
      const c = ligados[k];
      if (dormi) c.visto = agora;
      else if (agora - c.visto > 16000) { c.sai(); try { c.close(); } catch (e) {} continue; }
      try { c.send('~'); } catch (e) {}
    }
  }, 3000);
  const fechar = () => { ligados = {}; if (eu) { const p = eu; eu = null; p.destroy(); } };
  const abre = (id, quandoAbrir) => {
    fechar();
    if (!window.Peer) return diz('erro', '', 'sem-rede');
    const p = eu = id ? new Peer(id, opcoes()) : new Peer(opcoes());
    p.on('open', () => eu === p && quandoAbrir(p));
    p.on('disconnected', () => { if (eu === p && !p.destroyed) setTimeout(() => eu === p && !p.destroyed && p.disconnected && p.reconnect(), 1500); });
    p.on('error', e => { if (eu === p) diz('erro', '', e.type || 'erro'); });
    return p;
  };
  return {
    ouvir(f) { avisa = f; },
    criar(codigo) {
      const p = abre(PREFIXO + codigo, () => diz('sala', '', codigo));
      if (p) p.on('connection', cuida);
    },
    entrar(codigo) { abre('', p => cuida(p.connect(PREFIXO + codigo, { reliable: true }))); },
    enviar(id, texto) { for (const k in ligados) if (!id || id === k) ligados[k].send(texto); },
    soltar(id) { if (ligados[id]) ligados[id].close(); },
    fechar,
    chave() {
      try {
        let k = sessionStorage.getItem('heliocene-chave');
        if (!k) { k = Math.random().toString(36).slice(2, 12); sessionStorage.setItem('heliocene-chave', k); }
        return k;
      } catch (e) { return ''; }
    },
    copiar(t) { try { navigator.clipboard.writeText(t); return true; } catch (e) { return false; } },
    // Caixa de texto da própria página. A do sistema (window.prompt) congela o jogo e, no
    // iPad e no iPhone, corta o som. Responde em f; cancelar responde ''.
    perguntar(q, v, f) {
      const caixa = document.createElement('form');
      caixa.id = 'pergunta';
      caixa.innerHTML = `<style>
        #pergunta { position: fixed; inset: 0; touch-action: manipulation; z-index: 3; display: flex; justify-content: center; align-items: flex-start; padding: 12vh 16px 0; background: rgba(3,5,12,.72); font: 600 17px "Exo 2", system-ui, sans-serif; }
        #pergunta div { box-sizing: border-box; width: 100%; max-width: 380px; padding: 20px; border: 1px solid #33466f; border-radius: 16px; background: #0d1528; color: #eef3ff; }
        #pergunta label { display: block; margin-bottom: 10px; }
        #pergunta input { box-sizing: border-box; width: 100%; min-height: 48px; padding: 0 14px; border: 2px solid #5fe0c0; border-radius: 12px; outline: none; background: #05070f; color: #fff; font: inherit; font-size: 18px; }
        #pergunta p { display: flex; gap: 10px; margin: 16px 0 0; }
        #pergunta button { flex: 1; min-height: 48px; border: 1px solid #33466f; border-radius: 12px; background: none; color: inherit; font: inherit; }
        #pergunta button[type=submit] { border: 0; background: #5fe0c0; color: #06201a; }
      </style><div role="dialog" aria-modal="true" aria-labelledby="pergunta-t"><label id="pergunta-t" for="pergunta-v"></label><input id="pergunta-v" maxlength="14" autocomplete="off" autocapitalize="words" spellcheck="false" enterkeyhint="done"><p><button type="button">Cancelar</button><button type="submit">Salvar</button></p></div>`;
      const campo = caixa.querySelector('input');
      caixa.querySelector('label').textContent = q;
      campo.value = v;
      const fim = r => {
        if (!caixa.isConnected) return;
        campo.blur();
        caixa.remove();
        window.scrollTo(0, 0);   // o teclado do iPad empurra a página
        document.getElementById('canvas').focus({ preventScroll: true });
        f(r);
      };
      caixa.onsubmit = e => { e.preventDefault(); fim(campo.value); };
      caixa.querySelector('button[type=button]').onclick = () => fim('');
      caixa.onkeydown = e => { e.stopPropagation(); if (e.key === 'Escape') fim(''); };
      document.body.appendChild(caixa);
      campo.focus();
      campo.select();
    },
    codigoDoLink() { const m = location.hash.match(/sala=([A-Z0-9]{5})/i); return m ? m[1].toUpperCase() : ''; },
    link(codigo) { return location.origin + location.pathname + '#sala=' + codigo; }
  };
})();
