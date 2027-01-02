# Regras implementadas (v0.14)

Texto próprio, escrito a partir do código em `core/`. Cada item cita a função que o implementa.

## Escala

| Grandeza | Valor |
| --- | --- |
| Turno | 1 ano |
| Unidade de massa | 1 tanque = 40 t |
| Queima | 2,5 km/s de delta-v |
| Empuxo | nível 1 = 0,75 kN; cada nível dobra |
| Consumo | 40 ÷ velocidade de exaustão em km/s, em passos por queima |
| Gravidade do sítio | nível 1 = 0,75 mili-g; cada nível dobra |
| Energia solar | −2 × log2(distância ao Sol em UA), arredondado |

## Massa e combustível (`FuelStrip`, `Flight.dry_mass`)

- Massa seca = soma dos módulos + tanques de carga, nunca menos que 1.
- A massa úmida anda numa régua de posições discretas. Entre a massa m e m+1 há `round(ln((m+1)/m) ÷ ln(1,0645))` passos, no mínimo 1: 11, 6, 5, 4, 3, 2, 2, 2, 2, 2 e depois 1 por tanque.
- Combustível = passos entre a posição úmida e a posição da massa seca.
- Massa úmida máxima 32; acima de massa seca 23 a nave não se move.
- Classe de peso pela massa úmida: Pluma até 2 (+2), Sonda até 4 (+1), Batedor até 8 (0), Cargueiro até 16 (−1), Rebocador até 32 (−2).

## Empuxo líquido (`Flight.thrust_report`)

Calculado antes do voo e válido para o voo inteiro, nesta ordem:

1. empuxo de base do propulsor escolhido;
2. pós-combustão, se houver: +1 por um custo em passos, pago antes de voar;
3. modificador da classe de peso, já com o combustível da pós-combustão gasto;
4. energia solar da zona onde a nave está, se o propulsor ou seu gerador depende do Sol;
5. modificadores dos suportes.

Propulsor que exige suporte (gerador) só funciona com um na mesma nave. Havendo mais de um, usa o que rende mais.

## Movimento (`Flight.plan`, `Flight.fly`)

- Cada nave voa uma vez por ano, com um propulsor para o voo todo.
- A nave anda quanto quiser pelas rotas. O limite é o número de queimas do ano, igual ao empuxo líquido, e o combustível.
- Entrar num espaço de queima custa uma queima: gasta "consumo" passos.
- Num cruzamento de Hohmann, seguir na mesma linha é grátis; trocar de linha sem parar é um pivô de 2 queimas. Quem para no cruzamento e segue no ano seguinte vira de graça.
- Entroncamentos, pontos de Lagrange, queimas e perigos permitem virar de graça.
- Não se volta pelo trecho por onde se acabou de entrar, nem se repete espaço no mesmo voo.
- Com empuxo líquido abaixo de 1 a nave só segue por inércia: nada de queima nem pivô.
- O gasto fracionário é somado e arredondado para cima no fim do voo.
- Pode-se parar em qualquer espaço, menos numa queima de pouso.

## Pouso e decolagem

- Entrar num sítio encerra o voo.
- Com motor: empuxo líquido maior que a gravidade do sítio, sem gasto além das queimas de pouso do caminho.
- Queima de pouso: sempre paga com combustível, nunca com bônus. A meia queima conta como uma queima no limite e gasta metade.
- Por seta de aerofrenagem: sem exigência de empuxo, só no sentido da seta.

## Dados no caminho

- **Perigo** (aerofrenagem): rola 1d6; com 1 a nave se perde e as patentes voltam para a mão. Pagar a margem de segurança (4 de água) dispensa a rolagem.
- **Atmosfera**: módulos marcados como frágeis (a vela) são destruídos ao entrar numa aerofrenagem.
- **Radiação**: 1d6 menos o empuxo líquido; todo módulo com resistência menor que o resultado se perde. Se o propulsor ativo ou seu gerador se perder, a nave para ali.
- **Sobrevoo**: rende queimas-bônus, que pagam queimas comuns e pivôs.

## Turno (`GameRules`)

- Uma operação por ano: **renda** (+1 de água) ou **lançamento** (uma patente da mão vira hardware na base; custa a massa em água) ou **extração** (`GameRules.extract`): pousada num sítio, a nave ganha 1 + água do sítio − índice de extração da melhor peça a bordo, em tanques de combustível.
- Ações livres, com a nave junto da base: passar módulos entre base e nave, abastecer (1 de água = 1 tanque), devolver tanques, alijar passos.
- Encerrar o ano libera nave e operação.

## Deixar peças (`GameRules.leave`)

- A qualquer momento a nave pode largar peças, menos a última. A água a bordo não muda e a patente volta para a mão.

## Corrida (`Race`)

- Vale a amostra extraída no mundo pedido e trazida até a órbita baixa da Terra. Perder a nave perde as amostras a bordo.
- A partida acaba no fim do ano em que alguém completa, ou no ano limite. Ordem: quem completou, amostras entregues, amostras a bordo, água.

## Jogo completo (`Industry`, `IndustryBot`, `Router`)

Cenário `industria`, separado da corrida. De 1 a 5 jogadores, um ano de cada vez. Vence quem tiver mais pontos no último ano (12, 24, 36 ou 48); a água desempata.

**Por ano:** uma operação e um voo. Montar, abastecer, negociar, deixar peças em posto, passar tanques, desmontar, consertar, fundar colônia e tomar território são ações livres.

**Operações**

- *Leilão:* abre a carta de cima de um dos seis baralhos, com lance zero. O dinheiro de um rival que vence vai para quem abriu; se quem abriu vence, paga ao banco. Quem abriu vence empates. Com 4 patentes na mão não se entra em leilão. Peça que pede energia traz um gerador de brinde, e reator traz um radiador. Com três ou mais jogadores há duas cópias de cada patente.
- *Venda de patente:* 3 de água. *Venda de produto* feito no espaço que esteja na órbita da Terra: 10, 8, 5 ou 4, conforme existam 0, 1, 2 ou mais fábricas do material.
- *Lançamento:* quantas peças a água pagar, 1 por unidade de massa.
- *Prospecção:* pede uma peça com índice de extração até a água do sítio. O dado precisa ficar até o tamanho do mundo. O saltador soma 2 em mundos de tamanho 1 ou 2; o laser procura sem pousar nos sítios vizinhos sem atmosfera; o rover procura em todos os sítios do mundo, com duas tentativas. Falhar esgota o sítio.
- *Fábrica:* robô e refinaria funcionando num território seu. As duas patentes voltam para a mão; a fonte de energia continua a bordo.
- *Produção:* patente do mesmo material do sítio vira a peça feita no espaço, num posto. *Tanques:* a fábrica faz 7. *Entrega:* frete de 2 tanques por zona de distância, mais 1 em mundos grandes.
- *Extração* e *renda* como na corrida.

**Território:** até 9 por jogador e 2 postos. Sem gente do dono no local, um território sem fábrica pode ser tomado por quem tem tripulação ali, durante a anarquia ou pela Frota Rasante. Nas mesmas condições dá para usar fábrica alheia; com licença negociada, sempre.

**Sol:** doze anos em três estações de quatro. Nos anos 3, 6, 9 e 12 do ciclo, um dado: 1 e 2 inspiração (gira os baralhos); 3 defeito escondido; 4 explosão na plataforma; 5 e 6 dependem da estação (azul anarquia, amarela corte de verbas, vermelha tempestade solar). Na vermelha, a radiação sobe 1.

**Pontos:** 1 por território; fábrica vale 1 mais o preço do material; colônia 1, ou 2 onde pode ter havido vida; glória 1, ou 2 se a tripulação volta; 1 por nave ou posto fora da Terra.

**Reatores** são opcionais: com radiadores que deem conta do calor, somam empuxo.

**Diferenças conscientes para o jogo de mesa de referência:** reator opcional, e não obrigatório por motor; partida mais curta por padrão; roubo de patente da mão não existe lá e ficou como variante (issue 36).

### Robôs

Veem só o que está aberto na mesa e usam as mesmas funções das pessoas. O nível muda a largura da busca e o erro nos lances; o estilo muda os pesos (`IndustryBot.LOOKS`). `Router` acha viagens de até quatro anos. A mágoa (`grudge`) sobe quando alguém toma algo deles, encarece ou impede trocas e passa com os anos.

## Ainda fora

- No jogo completo: partida em rede (issue 34), graus de combustível (13), perigos de colisão e voo assistido (22), mundos além do cinturão (7), módulos avançados (24) e espionagem opcional (36).
- Na corrida: postos, prospecção, leilão e as demais regras acima, que são só do jogo completo.
