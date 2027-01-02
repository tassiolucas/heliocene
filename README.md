<div align="center">

<img src="icon.svg" width="96" alt="Ícone do Heliocene">

# Heliocene

### Race for the Solar System

**Exploração e indústria no Sistema Solar, com física de verdade e as contas à mostra.**

[![testes e página](https://github.com/tassiolucas/heliocene/actions/workflows/pagina.yml/badge.svg)](https://github.com/tassiolucas/heliocene/actions/workflows/pagina.yml)
![Godot 4.8](https://img.shields.io/badge/Godot-4.8-478cbf?logo=godotengine&logoColor=white)
![versão 0.14](https://img.shields.io/badge/vers%C3%A3o-0.14-7df9c4)

### [▶ Jogar no navegador](https://tassiolucas.github.io/heliocene/)

</div>

Esta é a versão 0.14: o jogo completo contra robôs, a Corrida a Marte guiada, o hangar onde a nave 3D muda com cada peça montada e as regras de voo sobre um mapa 3D do Sistema Solar, com o Sol no centro. Funciona no computador e no celular, em pé ou deitado: um dedo move o mapa, dois dedos aproximam e giram.

![Protótipo de voo](docs/captura.png)

## O que já funciona

- **Mapa próprio**, gerado de dados orbitais reais: 97 espaços, 25 sítios, de Mercúrio ao cinturão principal.
- **Regras de voo**: empuxo líquido, classe de peso, energia solar, limite de queimas por ano, pivô em cruzamento de Hohmann, queimas de pouso, aerofrenagem, sobrevoo com queimas-bônus, cinturão de radiação e voo por inércia.
- **Régua de combustível** discreta, derivada da equação do foguete.
- **Planejador de rota**: mostra tudo o que está ao alcance no ano, com a rota mais econômica e a mais segura.
- **Explicação de recusa**: clicar num destino fora de alcance diz o que falta (queimas, combustível ou empuxo).
- **Turno**: renda, lançamento de patentes à base, montagem da nave, abastecimento, passagem de ano.
- **Salvar e carregar**, com semente de dados gravada.
- **386 verificações automáticas** das regras, sem interface.

- **Jogo completo**, de 1 a 5 jogadores no mesmo aparelho, sem internet: leilão e venda de patentes, prospecção, território, fábricas, peças fabricadas no espaço, colônias, glórias, ciclo do Sol, acontecimentos e pontos.
- **Cinco estilos de robô** (industrial, negociante, explorador, corsário e prudente), em três níveis. Eles dão lances, propõem e respondem a trocas, tomam território e lembram de quem os prejudicou.
- Corrida de 1 a 4 jogadores: seis destinos, robôs em três níveis, amigos no mesmo aparelho ou em aparelhos diferentes com um código de sala.
- Viagem orbital animada: órbita de espera, queima, elipse de transferência com os mundos em movimento e captura, com velocidade e distância de verdade.
- Partida, chegada e pouso em 3D, com os mundos em escala perto da nave. Painéis que se abrem, pernas com amortecedor, paraquedas e fumaça simulados.
- Extração de água, lançamento da Terra e encaixe de peças no hangar, também animados.
- Guia na tela: cartões que explicam e uma seta que mostra onde tocar; um cartão calcula o que falta para voltar à Terra.
- 25 cartas de tecnologia ilustradas, em sete tipos: aparecem no hangar e no guia, e a coleção completa abre em "Cartas", no menu. Todas entram no jogo completo.
- Três artes para todas as cartas (guache, neon e gravura de patente), com escolha em "Opções". Os menus e painéis acompanham a arte escolhida.
- Partidas salvas sozinhas no aparelho, com "Continuar" no menu; opções de cenas, ritmo, tamanho e qualidade.

## Como abrir

1. Instale o [Godot 4.8](https://godotengine.org/download) (versão padrão, sem .NET).
2. Abra o Godot, clique em **Importar** e escolha o `project.godot` desta pasta.
3. Aperte F5.

## Como jogar

O jogo abre na **Corrida a Marte**, uma missão guiada de cinco passos: abastecer, escolher o destino, voar, passar o ano e descer à superfície. O cartão da esquerda diz o que fazer e por quê; o botão ou o espaço do mapa a usar fica destacado em amarelo.

- **Hangar** (barra de cima): monta a nave com cartões de tecnologia.
- **Ir para o voo livre**: mesma nave e mesmo mapa, sem roteiro.
- Arrastar move o mapa, o botão direito (ou Shift) gira e a roda do mouse aproxima. Os botões de baixo levam às vistas prontas.

## Testes

```
godot --headless --path . --import
godot --headless --path . -s tests/run_tests.gd
```

O mesmo roda no GitHub Actions (`.github/workflows/pagina.yml`), que também publica a página a cada push na `main`.

`tests/cenas.gd` roda todas as cenas em todos os mundos. `tests/guia.gd` joga a missão guiada tocando só onde a seta aponta. `tests/arte.gd` troca a arte no meio da partida. `tests/regras_industria.gd` confere as regras do jogo completo, `tests/industria.gd` joga partidas entre os cinco estilos e `tests/completo.gd` joga apertando os botões da interface. `tests/robos.gd` joga partidas inteiras entre robôs em cada destino.

## Mapa

`python3 tools/mapgen/mapgen.py` recalcula `content/packs/original/map.json` e imprime a tabela de conferência (delta-v físico contra queimas no mapa). Detalhes em `tools/mapgen/README.md`.

## Estrutura

```
core/      regras puras: estado, régua, mapa, voo, ações de turno (sem nós de cena)
content/   packs/original: constantes de regra, tecnologias, mapa e cenários
ui/        cena principal: mapa 2D, painel da nave, rota em prévia, diário
tools/     gerador de mapa
tests/     testes de regra
docs/      regras implementadas e estado do projeto
```

O motor só lê pacotes de conteúdo. Trocar `content/packs/original` por outro pacote muda mapa, tecnologias e números sem tocar em código.

## Conteúdo e direitos

Créditos das texturas e formas dos mundos em [CREDITOS.md](CREDITOS.md).

O pacote `original` não traz nome, mapa, cartas, textos nem arte de jogos de terceiros. As mecânicas são regras de jogo; os números saem de fichas técnicas e de mecânica orbital (ver `docs/REGRAS.md`). Livros de regras usados como referência de estudo não ficam neste repositório.
