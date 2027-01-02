# Créditos dos mundos em 3D

- **Texturas de Vênus, Marte, Fobos, Deimos e Júpiter, e formas de Vesta, Eros, Itokawa e Bennu:** [NASA 3D Resources](https://github.com/nasa/NASA-3D-Resources).
- **Terra:** Blue Marble Next Generation, NASA Earth Observatory.
- **Lua:** CGI Moon Kit, NASA Scientific Visualization Studio (dados da LRO).
- **Mercúrio e Ceres:** aparência provisória, feita com o relevo da Lua recolorido. Não são mapas reais.
- **Ryugu e os demais asteroides:** formas ilustrativas; Ryugu usa a forma de Bennu.
- **Peças da nave, foguete, sonda, robô, pernas e imagens dos cartões:** desenho próprio, modelado por script no Blender (`tools/oficina.py`).
- **Paraquedas:** simulação de tecido do Blender (`tools/paraquedas.py`).
- **Fumaça, poeira e fogo** (`assets/efeitos/`): simulação de gás própria (`tools/gas/`).
- **Mapas de perto dos mundos** (`assets/mundos/perto_*`): [Solar System Scope](https://www.solarsystemscope.com/textures/), licença [CC BY 4.0](https://creativecommons.org/licenses/by/4.0/), reduzidos. O de Ceres é fictício, segundo os próprios autores.
- **Solos e rochas dos pousos** (`assets/solo/`): texturas e rochas do [Poly Haven](https://polyhaven.com) (CC0). O relevo é gerado por `tools/terrenos.py` e não reproduz os lugares reais.
- **Céu das cenas de voo** (`assets/cenas/`): imagem gerada para o projeto com FLUX.2 klein 4B (Apache-2.0). É uma ilustração.
- **Músicas, efeitos e sons ambientes** (`assets/musicas/`, `assets/sons/`, `web/musica_*.mp3`): gerados para o projeto no [ElevenLabs](https://elevenlabs.io) (Music v2.5 e Sound Effects v3) e preparados por `tools/som.py`.
- **Ilustrações das cartas** (`assets/ilustracoes/`): geradas para o projeto com FLUX.2 klein 4B (Apache-2.0) por `tools/ilustracoes.py`. As das peças que voam partem dos nossos modelos 3D; nenhuma usa imagem de outro jogo.
- **Cartas em neon e gravura** (`assets/ilustracoes/neon/` e `gravura/`): também geradas para o projeto com FLUX.2 klein 4B (Apache-2.0), só a partir de texto (`tools/cartas_tecnicas.json`).
- **Share Tech Mono** (`assets/fontes/ShareTechMono.woff2`): letra de prancheta, de Ralph du Carrois (Carrois Type Design), licença SIL OFL 1.1 (`assets/fontes/OFL-ShareTechMono.txt`).
- **Fonte:** [Exo 2](https://github.com/googlefonts/Exo-2.0), licença SIL OFL (`assets/fontes/OFL.txt`).

O uso deste material não significa endosso da NASA. As imagens são preparadas por `tools/mundos.py`.

## Conexão entre aparelhos

- [PeerJS](https://peerjs.com) 1.5.5, licença MIT (`web/peerjs-LICENSE.txt`).
