# Estado do projeto

Atualizado em 02/01/2027.

## Decisões em vigor

- **Nome: Heliocene, com o subtítulo "Race for the Solar System"** (até 30/12/2026, Ultracéu). A busca inicial não achou jogo com esse nome; falta a consulta oficial de marca (INPI, USPTO, EUIPO).
- **Versão própria.** Nome, mapa, tecnologias, facções, textos e arte são nossos.
- **Mecânicas fiéis ao jogo de mesa de referência**, com números próprios derivados de física e de fichas técnicas. Melhorias de regra ficam para depois.
- **Motor por pacotes de conteúdo.** O pacote `original` é o nosso; outros pacotes podem entrar depois sem mudar o motor.
- **Godot 4.8, GDScript tipado, renderizador Compatibility.**

## Feito (v0.1, 24/12)

- Gerador de mapa em Python: 97 espaços, 106 trechos, 25 sítios; pior erro contra a física 0,65 queima.
- Núcleo de regras de voo e de turno em `core/`, sem dependência de cena.
- 386 verificações em `tests/run_tests.gd`, todas passando no Godot 4.8 headless.
- Cena jogável: mapa, painel da nave, prévia de rota, explicação de recusa, diário, salvar e carregar.
- Fluxo conferido na cena real: abastecer, voar com dados, perder a nave, salvar, carregar.

## Feito (v0.2, 24/12)

- Corrida a Marte: missão guiada de cinco passos, com destaque do que clicar, vitória e aviso de nave perdida.
- Interface refeita: barra de cima, cartão de missão, cartão da nave com barra de combustível, destino só quando há seleção.
- Hangar: montagem da nave e lançamento de patentes em cartões.
- Pano de fundo do mapa: Sol, órbitas, estrelas e discos dos mundos.
- Publicação automática em https://tassiolucas.github.io/heliocene/.
- O que falta em relação ao jogo de mesa está nas issues do repositório.

## Feito (v0.3, 24/12)

- Mapa heliocêntrico em 3D: Sol no centro, mundos no raio da sua órbita (comprimido: 24 × a^0,7), zonas solares em faixas e rotas em espiral. Custos e ligações não mudaram.
- Mundos com texturas e formas públicas da NASA (ver CREDITOS.md).
- Câmera que move, gira e aproxima, com vistas prontas.
- Nave 3D feita por script no Blender; ainda não muda com os módulos montados.

## Feito (v0.4, 25/12)

- Dez peças de nave em 3D geradas com modelos abertos (FLUX.2 klein e TRELLIS), trocadas na v0.11 por peças feitas só no Blender.
- `ui/ship_model.gd` monta a nave a partir dos módulos e da água: tripulação, carga sobre treliça, tanques, geradores e propulsores.
- Hangar com a nave girando, resumo de empuxo por motor e imagem em cada cartão.
- No mapa, a nave aparece num balão próprio, que procura o lugar mais livre.

## Feito (v0.4.1, 25/12): desempenho

- Símbolos e nomes do mapa em `ui/map_symbols.gd`, redesenhados só quando algo muda; rotas comuns numa malha única.
- Medido no Chrome com o mapa parado: de 27 para 7 ms de processador por quadro e de 862 para 117 chamadas de desenho.
- A cena 3D baixa de qualidade sozinha, em até dois degraus, se ficar abaixo de 45 quadros por segundo.

## Feito (v0.5, 25/12): interface para toque

- `ui/main.gd` só controla; `ui/hud.gd` cuida do mapa, `ui/hangar.gd` da montagem e `ui/style.gd` das cores, ícones e fonte.
- Medidas em pontos, com alvo de toque de 48. Mesma interface em pé, deitada e no computador.
- Pinça aproxima no ponto dos dedos e gira; um dedo arrasta; tocar no vazio fecha o painel.
- Um painel deslizante só: destino, nave, atalhos do mapa, menu e diário. Medidor de combustível em queimas.
- A nave percorre a rota voada e a câmera acompanha.
- Hangar em tela cheia, nave que gira no dedo e cartões que viram para explicar a peça.

## Feito (v0.5.1, 25/12): conferência geral

- `tests/auditoria.gd` joga 400 partidas ao acaso a cada publicação e confere: água, peças, régua, missão e salvamento.
- Corrigido: nave desmontada escondia a água; margem de segurança podia ser ligada sem água; missão dava a nave por perdida ao desmontá-la; "1 tanque" jogava fora 1 passo; radiação não aparecia no botão da rota.
- O hangar mostra o rendimento de cada motor e explica por que as queimas mudam com o peso.
- Cápsula e tanque refeitos; tanques em volta do casco, com o bocal sempre livre.
- Conhecido: com água fracionária a bordo, trocar peças arredonda para baixo até um passo, como manda a régua.

## Feito (v0.6, 25/12): ida e volta

- Extração de água nos sítios, como operação do ano (issue 14). Cápsula, robô minerador e refinaria extraem.
- Corrida a Marte com oito passos: pousar no polo, fazer combustível e voltar à órbita da Terra (parte da issue 1).

## Feito (v0.7, 25/12): a nave voa

- A nave fica na cena 3D do mapa, sem balão, e percorre a rota acelerando, virando de popa e freando, com o jato do motor em uso.
- `ui/flight_scene.gd`: cenas de partida, aerofrenagem, pouso (motor ou paraquedas), decolagem e perda. Tocar pula; dá para desligar no menu.
- Nave pesada demais: o jogo calcula e oferece quanto de água soltar.

## Feito (v0.8, 26/12): corrida, robôs, salas e menu

- `core/race.gd`: trazer à órbita da Terra a amostra de cada mundo do objetivo; todos jogam o mesmo número de anos. Vários jogadores, um ano cada, sem interferência direta entre eles.
- `core/bot.gd` e `core/turn.gd`: robôs em três níveis, com as mesmas regras e a mesma informação das pessoas.
- `ui/menu.gd`: abertura, partidas, opções, sala, troca de mãos e resultado. `ui/partidas.gd`: salvamento automático no aparelho.
- `web/rede.js` e `ui/rede.gd`: sala com código de 5 letras. Os aparelhos falam direto entre si (WebRTC); o serviço público do PeerJS só os apresenta. Quem cria a sala guarda a partida e move os robôs.
- Cada jogada manda o estado inteiro e os acontecimentos; o outro lado confere e anima. Quem cai é notado em até 20 s, um robô joga por ele e o lugar volta quando ele retorna.
- Teste local da sala: servidor `peer` em 127.0.0.1:9000 e a página com `?sinal=localhost:9000`.
- Limite: sem servidor de retransmissão próprio, redes muito fechadas (VPN, empresa) podem impedir a ligação. O jogo confia nos participantes; não há proteção contra trapaça.

## Feito (v0.9, 26/12): viagem orbital, guia e volta para casa

- `core/orbit.gd`: transferência de Hohmann entre dois espaços do mapa (Kepler e vis-viva). `ui/transfer.gd` mostra a viagem inteira numa tomada só. Raios das órbitas e tempos em proporção real; mundos e nave ampliados; órbitas circulares e no mesmo plano. Só ilustra: as regras não mudaram com ela.
- `core/guide.gd`: o conselheiro. Diz se a volta cabe, quanto de água falta ou sobra, onde fazer escala, onde buscar água e que peças deixar. Os testes seguem o conselho em 108 situações e todas chegam em casa.
- Regra nova: deixar peças para trás (`GameRules.leave`). A patente volta para a mão. Sem ela, uma nave com duas ou mais peças ficava presa para sempre na superfície de Marte.
- Antes de pousar, o painel do destino diz se dá para voltar de lá.
- `ui/coach.gd`: cartões e seta. Os textos ficam no pacote (`intro` nos passos, `tips` nas partidas comuns). Dá para desligar nas opções.

## Feito (v0.10, 26/12): cenas novas e pilotagem

- `ui/cine.gd` é a base das cenas; `ui/space_scene.gd` faz partida, chegada, aerofrenagem e perda; `ui/ground_scene.gd`, pouso e decolagem.
- Perto dos mundos a escala é realista: o raio do mundo é 100 vezes o tamanho da nave ou mais. Asteroides pequenos ficam pequenos, como num encontro de verdade.
- Pouso em terreno 3D (`assets/solo`), com pernas, sombra, poeira e paraquedas preso ao nariz.
- Jato novo: estreito no ar, aberto em leque no vácuo.
- `ui/pilot.gd`: acertar a hora da queima ou segurar o motor no pouso rende estrelas, contadas em `PlayerState.stars`. Só enfeita: os dados já foram rolados. Quem não toca fica no piloto automático.
- Na viagem a nave ficou pequena e o tempo, mais lento; o botão Acelerar substitui o toque.

## Feito (v0.11, 28/12): animação com o Blender

- Saiu a pilotagem com estrelas (`ui/pilot.gd`), a pedido: a atenção vai para as cenas do próprio jogo.
- `tools/oficina.py` modela todas as peças no Blender, com partes móveis: painéis e radiadores que dobram, velas, rodas, braços e tambores do robô.
- `tools/paraquedas.py` simula o tecido; o jogo toca a abertura e o murchar como formas de mistura.
- `tools/gas/` simula fumaça, poeira e fogo em C e grava folhas de 64 quadros.
- Cenas novas em `ui/ground_scene.gd`: `extrair` (sonda com mangueira, ou o robô se estiver a bordo) e `lancar` (foguete da Terra).
- No hangar, a peça nova chega e se encaixa. Na partida os painéis se abrem; no ar e no solo, ficam fechados.

## Feito (v0.11.1, 28/12): tela de abertura

- `tools/pagina.html` substitui a página padrão do Godot: o carregamento é a viagem da Terra a Marte pela elipse de transferência, com dicas e aviso de erro em português.
- O jogo avisa a página (`window.jogoPronto`) quando o primeiro quadro está na tela. Imagens e fonte: `tools/abertura.py`.

## Feito (v0.11.2, 30/12): nome novo

- O jogo passou de Ultracéu para Heliocene em toda parte: abertura, menu, página, código e endereço.
- O Godot guarda as partidas numa pasta com o nome do projeto. `Partidas.trazer_do_nome_antigo` copia partidas e opções da pasta antiga na primeira abertura.

## Feito (v0.12, 01/01/2027): cartas ilustradas

- 25 cartas com arte própria em guache: tripulação, propulsor, robô, refinaria, gerador, reator e radiador. Nomes, textos e números são nossos.
- `content/packs/original/cards.json` lista as cartas e os tipos. As nove de `techs.json` já jogam; as outras 16 são só da coleção, com massa e radiação provisórias, até existirem as regras das issues 15 a 18.
- `ui/carta.gd` desenha a carta no hangar, na coleção do menu e nos cartões do guia (campo `art` em `pack.json`).
- `tools/ilustracoes.py` refaz as figuras numa placa de vídeo (feitas no Google Colab, L4).
- Três artes em todas as cartas: guache, neon e gravura de patente. `Partidas.opcoes["arte"]` guarda a escolha (padrão: gravura), e `Style.use()` troca junto as cores, os cantos e a letra dos menus.
- Telas novas usam as cores de `Style`, nunca `Color` fixa: na gravura os painéis são claros. Texto solto sobre o espaço usa `Style.SKY_INK`.
- `content/packs/original/calls.json` tem as chamadas técnicas de cada desenho; `ui/carta.gd` as desenha na carta grande.
- Trocar a arte remonta hud, hangar, guia e menu (`_restyle` em `ui/main.gd`).

## Feito (v0.14, 02/01/2027): jogo completo e robôs com estilo

- `core/industry.gd` tem todas as regras; `core/industry_bot.gd`, os cinco estilos; `core/router.gd`, as viagens de vários anos. Regras escritas em `docs/REGRAS.md`.
- `ui/rodada.gd` conduz a vez, os leilões e as negociações; `ui/mesa.gd` desenha as janelas que esperam resposta; `ui/painel.gd` preenche o painel deslizante e dá o conselho do cartão de cima.
- As 25 cartas jogam, com uma versão feita no espaço (campo `space` em `techs.json`). Falta a arte dessa versão. Dezesseis peças usam o modelo 3D de uma parente (campo `model`).
- Equilíbrio medido em 32 partidas de 36 anos: médias de 14 a 18 pontos, e todos os estilos venceram (explorador 11 de 25, corsário 7 de 23, negociante 6 de 23, prudente 4 de 21, industrial 4 de 20). Os pesos estão em `IndustryBot.LOOKS`.
- `tests/completo.gd` joga partidas inteiras apertando botões ao acaso e confere patentes, água e salvamento.

## Feito (v0.13, 02/01/2027): música e efeitos sonoros

- Quatro músicas em estilo ambiente espacial (menu, mapa, viagem, vitória), quatro sons de lugar (Terra, Marte, Vênus e o interior da nave) e 18 efeitos, gerados no ElevenLabs. Volumes separados nas opções.
- `ui/som.gd` toca tudo: `Som.toca` para um som único, `Som.continuo` e `Som.motor` a cada quadro enquanto o som dura. O volume de cada som fica na tabela `MESA`; `tests/cenas.gd` confere se cada um tem arquivo e volume.
- No vácuo, o que se ouve é abafado, como dentro do casco: são os arquivos `_casco`, já prontos, porque a versão web não aplica efeitos.
- Na web, a música sai de `web/musica.js`: o MP3 só baixa quando vai tocar e é decodificado fora da linha principal. Nas outras versões, sai de `assets/musicas/`.
- `tools/som.py PASTA` apara, nivela e emenda os arquivos brutos. Som novo: pôr o bruto na pasta, rodar e dar um volume em `MESA`.

## Limites conhecidos


- Ângulos dos mundos são de composição, não de uma data real; asteroides do cinturão ficam um pouco afastados do seu raio para dar leitura.

- Elementos orbitais dos asteroides digitados de referência; falta conferir com o JPL SBDB.
- Planetas tratados como órbitas circulares e coplanares; Mercúrio é o mais afetado.
- Bônus do sobrevoo de Vênus (+2) é valor de projeto, sem conta por trás.
- Valores de água e classe dos sítios são de projeto, informados pela literatura.
- Interface pensada para desktop 1600×900; ainda sem toque nem layout de celular.
- Sem legenda de símbolos na tela (o texto sob o cursor explica cada espaço).
- Uma nave por jogador; postos só no jogo completo.

## Ordem de ataque até 31/12

1. **Sítios vivos:** postos, carga e tanques, reabastecimento com água local, prospecção e reivindicação.
2. **Mapa:** Júpiter e luas galileanas com cinturão de radiação; conferência com o SBDB.
3. **Patentes:** baralhos, leilão e mercado com adversários simples; 20 tecnologias; reatores, geradores, radiadores e calor.
4. **Indústria:** fábrica, produção fora da Terra, mercado, pontuação; ciclo solar e eventos.
5. **Naves 3D:** kit modular em Blender, hangar e animação de voo.
6. **Ensino:** campanha em degraus, planejador de vários anos, legenda e códex.
7. **Mesa:** vários jogadores no mesmo aparelho e IA básica; primeiro APK Android.
8. **Demo:** polimento e roteiro de demonstração.
