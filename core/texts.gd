class_name Texts extends RefCounted
## Frases em português para motivos de recusa e para o diário de bordo.

const REASONS := {
	"sem_propulsor": "A nave não tem um propulsor selecionado.",
	"falta_suporte": "Este propulsor precisa de {tipo} na mesma nave.",
	"ja_moveu": "Esta nave já voou neste ano.",
	"sem_rota": "Não há rota até lá: as setas de aerofrenagem só valem num sentido.",
	"so_inercia": "Com empuxo líquido {net} a nave só segue por inércia, e essa rota pede queimas: {precisa}.",
	"queimas_demais": "A rota pede {precisa} queimas e o empuxo líquido permite {limite} por ano. Pare num ponto do caminho e continue no ano seguinte.",
	"combustivel_insuficiente": "Falta combustível: a rota pede {precisa} passos e a nave tem {tem}.",
	"empuxo_abaixo_da_gravidade": "Pouso e decolagem com motor exigem empuxo líquido maior que a gravidade {tamanho} do sítio; o seu é {net}.",
	"rota_indisponivel": "Nenhuma combinação de queimas e combustível fecha essa rota neste ano.",
	"operacao_feita": "A operação deste ano já foi usada.",
	"agua_insuficiente": "Falta água: custa {custo} e a base tem {tem}.",
	"fora_da_base": "Isso só pode ser feito com a nave junto da base.",
	"massa_umida_maxima": "A massa úmida não pode passar de {max}.",
	"massa_seca_maxima": "Pesada demais para voar: massa seca {tem}, e o máximo é {max}.",
	"sem_combustivel": "A nave não tem esse tanto de combustível.",
	"nao_esta_na_mao": "Essa tecnologia não está entre as suas patentes.",
	"fora_de_sitio": "Só dá para extrair água pousado num sítio.",
	"sem_extracao": "A nave não tem como tirar água deste sítio.",
	"nave_vazia": "Monte a nave no hangar antes de abastecer.",
	"baralho_vazio": "Esse baralho acabou.",
	"mao_cheia": "Com {max} patentes ou mais na mão, não dá para entrar em leilão. Lance, venda ou descarte uma.",
	"nao_e_sua_vez": "Agora é a vez de outro jogador dar lance.",
	"lance_baixo": "O lance mínimo é {min}.",
	"nao_e_produto": "Só dá para fazer isso com uma peça fabricada no espaço.",
	"sem_prospeccao": "Nada aqui consegue prospectar: o sítio pede uma peça com índice de extração menor ou igual à água do lugar.",
	"sitio_esgotado": "Já procuraram aqui e não havia nada. Dá para tirar água, mas não para construir.",
	"sitio_tem_dono": "Este território já tem dono.",
	"limite_territorios": "Você já tem {max} territórios, o máximo.",
	"sem_territorio": "Você precisa reivindicar este sítio antes.",
	"ja_tem_fabrica": "Já há uma fábrica aqui.",
	"falta_robo": "Falta um robô funcionando aqui. Alguns pedem um gerador ou reator por perto.",
	"falta_refinaria": "Falta uma refinaria funcionando aqui. A eletrólise pede energia, e o forno solar não serve no cinturão.",
	"sem_fabrica": "Você não pode usar uma fábrica neste sítio.",
	"material_errado": "Essa peça é feita de {material}, e este sítio é de {sitio}.",
	"limite_postos": "Você já tem {max} postos, o máximo.",
	"falta_frete": "O frete até a Terra custa {custo} tanques daqui, e o posto tem {tem}. Use a fábrica para encher o posto.",
	"use_a_base": "Aqui as peças vão para a base.",
	"sem_tanques": "Não há tanques guardados neste lugar.",
	"gente_a_bordo": "Não dá para abandonar a tripulação. Leve-a para casa ou deixe-a numa colônia.",
	"ja_tem_colonia": "Já há uma colônia aqui.",
	"sem_gente": "É preciso ter tripulação no local.",
	"nada_a_tomar": "Não há território de outro jogador aqui.",
	"so_na_anarquia": "Tomar território só vale na anarquia ou para a Frota Rasante.",
	"fabrica_protege": "Território com fábrica não pode ser tomado.",
	"dono_defende": "O dono tem gente no local.",
	"sem_defeito": "Não há defeito para consertar.",
	"troca_sem_agua": "{quem} não tem essa água.",
	"troca_sem_carta": "{quem} não tem essa patente.",
	"troca_sem_fabrica": "{quem} não tem fábrica para ceder.",
	"troca_vazia": "A proposta está vazia.",
	"modulo_invalido": "Módulo não encontrado.",
}

const SUPPORTS := {"gerador": "um gerador", "energia": "um gerador ou reator"}

const SEASONS := {
	"azul": "Estação azul: pode haver anarquia, e aí qualquer um toma território sem gente.",
	"amarela": "Estação amarela: pode haver corte de verbas, e cada um perde uma patente.",
	"vermelha": "Estação vermelha: o Sol está agitado. A radiação piora e uma tempestade atinge quem voa.",
}

const KINDS := {
	"orbita": "Órbita: pode parar aqui sem custo.",
	"queima": "Queima: entrar custa o consumo do propulsor e conta no limite do ano.",
	"polo": "Entroncamento livre: muda de rota sem custo.",
	"lagrange": "Ponto de Lagrange: muda de rota sem custo.",
	"hohmann": "Cruzamento de Hohmann: seguir reto é grátis; virar sem parar custa 2 queimas.",
	"pouso": "Queima de pouso: não aceita queima-bônus e não dá para parar nela.",
	"sitio": "Sítio: pousar encerra o movimento.",
	"aerofreio": "Aerofrenagem: sem custo, mas rola um dado; com 1 a nave se perde.",
	"cinturao": "Cinturão de radiação: dado menos empuxo líquido; módulos menos resistentes que o resultado se perdem.",
	"sobrevoo": "Sobrevoo: o estilingue gravitacional rende queimas-bônus.",
	"limite": "Borda do mapa atual.",
}


static func reason(code: String, params: Dictionary) -> String:
	return str(REASONS.get(code, code)).format(params)


static func support_name(type: String) -> String:
	return str(SUPPORTS.get(type, type))


static func kind(kind_id: String) -> String:
	return str(KINDS.get(kind_id, ""))


## Linha de prévia ou de diário para um acontecimento do voo.
static func plural(n: Variant, one: String, many: String) -> String:
	return "%d %s" % [int(n), one if int(n) == 1 else many]


static func event(ev: Dictionary) -> String:
	match str(ev.get("t", "")):
		"decolagem":
			return "Decola de %s." % ev["sitio"]
		"pivo":
			return "Pivô em %s: %d queimas." % [ev["em"], ev["queimas"]]
		"queima":
			return "Queima em %s." % ev["em"]
		"bonus_usado":
			return "Usa %s do sobrevoo." % plural(ev["queimas"], "queima-bônus", "queimas-bônus")
		"queima_pouso":
			return "Meia queima de pouso." if ev["meia"] else "Queima de pouso."
		"pouso":
			return "Pouso com motor em %s." % ev["sitio"]
		"pouso_aerofreio":
			return "Desce de paraquedas em %s." % ev["sitio"]
		"sobrevoo":
			return "%s: ganha %s." % [ev["em"], plural(ev["queimas"], "queima-bônus", "queimas-bônus")]
		"pos_combustao":
			return "Pós-combustão: %d passos de combustível por +1 de empuxo." % ev["passos"]
		"seguro":
			return "%s: paga %d de água pela margem de segurança e passa sem rolar." % [ev["em"], ev["custo"]]
		"perigo":
			if not ev.has("dado"):
				return "%s: rola um dado; com 1 a nave se perde." % ev["em"]
			if ev["falhou"]:
				return "%s: tirou %d. A nave se perde; as patentes voltam para a mão." % [ev["em"], ev["dado"]]
			return "%s: tirou %d e passou." % [ev["em"], ev["dado"]]
		"radiacao":
			if not ev.has("dado"):
				return "%s: rolagem de radiação." % ev["em"]
			var lost: Array = ev["perdidos"]
			if lost.is_empty():
				return "%s: dado %d, radiação %d. Nada se perde." % [ev["em"], ev["dado"], ev["nivel"]]
			return "%s: dado %d, radiação %d. Perdeu: %s." % [ev["em"], ev["dado"], ev["nivel"], ", ".join(lost)]
		"vela_queimada":
			return "A atmosfera destrói: %s." % ", ".join(ev["perdidos"])
		"parada_forcada":
			return "Sem propulsão, a nave para em %s." % ev["em"]
		"nave_perdida":
			return "A nave deixou de existir."
		"larga":
			return "%s ficou em %s. A patente voltou para a sua mão." % [ev["peca"], ev["em"]]
		"chegada":
			return "Chegou: %s. Gastou %s; no tanque, %d." % [ev["em"], plural(ev["gasto"], "passo", "passos"), ev["resta"]]
		"renda":
			return "Renda: +%d de água na base." % ev["agua"]
		"lancamento":
			return "Lança %s à base por %d de água." % [ev["nome"], ev["custo"]]
		"abastece":
			return "Abastece %s: %d passos de combustível a bordo." % [plural(ev["tanques"], "tanque", "tanques"), ev["passos"]]
		"vez":
			return "Vez de %s." % ev["quem"]
		"fim":
			return "Fim da corrida."
		"amostra":
			return "%s recolheu uma amostra: %s." % [ev["quem"], ev["mundo"]]
		"entrega":
			return "%s entregou a amostra: %s." % [ev["quem"], ev["mundo"]]
		"completou":
			return "%s completou a corrida no ano %d!" % [ev["quem"], ev["ano"]]
		"extrai":
			return "Tira %s de água de %s: %d passos a bordo." % [plural(ev["tanques"], "tanque", "tanques"), ev["em"], ev["passos"]]
		"devolve":
			return "Devolve %s à base." % plural(ev["tanques"], "tanque", "tanques")
		"alija":
			return "Joga fora %s de combustível." % plural(ev["passos"], "passo", "passos")
		"transfere":
			return "%s vai para %s." % [ev["nome"], ev["destino"]]
		"leilao":
			return "%s abre leilão: %s." % [ev["quem"], ev["nome"]]
		"lance":
			return "%s oferece %d." % [ev["quem"], ev["valor"]]
		"passa":
			return "%s desiste." % ev["quem"]
		"arremata":
			var extra: String = "" if (ev["brinde"] as Array).is_empty() else " Leva junto: %s." % ", ".join(ev["brinde"])
			if str(ev["para"]) == "":
				return "%s fica com %s por %d.%s" % [ev["quem"], ev["nome"], ev["valor"], extra]
			return "%s fica com %s e paga %d a %s.%s" % [ev["quem"], ev["nome"], ev["valor"], ev["para"], extra]
		"vende":
			return "%s vende a patente %s por %d." % [ev["quem"], ev["nome"], ev["valor"]]
		"vende_produto":
			return "%s vende um produto do espaço, %s, por %d." % [ev["quem"], ev["nome"], ev["valor"]]
		"lanca_varias":
			return "%s lança por %d de água: %s." % [ev["quem"], ev["custo"], ", ".join(ev["nomes"])]
		"taxa":
			return "%s recebe 1 de água de taxa." % ev["quem"]
		"prospecta":
			if not ev["achou"]:
				return "%s procura em %s: tirou %d, precisava de até %d. O sítio está esgotado." % [ev["quem"], ev["em"], ev["dado"], ev["precisa"]]
			return "%s achou recursos e reivindica %s." % [ev["quem"], ev["em"]]
		"fabrica":
			return "%s ergue uma fábrica em %s (%s)." % [ev["quem"], ev["em"], ev["material"]]
		"produz":
			return "%s fabrica %s em %s." % [ev["quem"], ev["nome"], ev["em"]]
		"reabastece":
			return "%s tira %d tanques da fábrica em %s." % [ev["quem"], ev["tanques"], ev["em"]]
		"despacha":
			return "%s manda %s de %s para a órbita da Terra. Frete: %d." % [ev["quem"], ev["nome"], ev["em"], ev["custo"]]
		"posto":
			return "%s fica num posto em %s." % [ev["nome"], ev["em"]]
		"tanques":
			return "%s para %s." % [plural(ev["tanques"], "tanque vai", "tanques vão"), ev["destino"]]
		"desmonta":
			return "%s desmonta o que tinha em %s. As patentes voltam para a mão." % [ev["quem"], ev["em"]]
		"descarta":
			return "%s descarta %s." % [ev["quem"], ev["nome"]]
		"colonia":
			return "%s funda uma colônia em %s." % [ev["quem"], ev["em"]]
		"toma":
			return "%s toma %s de %s!" % [ev["quem"], ev["em"], ev["de"]]
		"conserta":
			return "%s conserta o defeito em %s." % [ev["quem"], ev["em"]]
		"defeito":
			if (ev["perdidos"] as Array).is_empty():
				return "O defeito de %s apareceu: dado %d. Nada quebrou." % [ev["quem"], ev["dado"]]
			return "O defeito de %s apareceu: dado %d. Quebrou: %s." % [ev["quem"], ev["dado"], ", ".join(ev["perdidos"])]
		"troca":
			return "%s e %s fazem negócio: %s por %s." % [ev["quem"], ev["com"], ev["da"], ev["recebe"]]
		"gloria":
			return "%s leva a primeira tripulação à zona %s: glória!" % [ev["quem"], ev["zona"]]
		"desfile":
			return "%s trouxe a tripulação de volta. A glória de %s agora vale 2." % [ev["quem"], ev["zona"]]
		"estacao":
			return str(SEASONS[ev["cor"]])
		"fim_industria":
			return "Fim da partida."
		"evento":
			return _happening(ev)
		"ano":
			return "Começa o ano %d." % ev["ano"]
	return str(ev)


static func _happening(ev: Dictionary) -> String:
	match str(ev["qual"]):
		"inspiracao":
			return "Inspiração: a patente de cima de cada baralho vai para o fundo."
		"defeito":
			return "Falha técnica: nenhuma nave sem gente para atingir." if (ev["quem"] as Array).is_empty() else "Falha técnica escondida numa pilha de: %s." % ", ".join(ev["quem"])
		"explosao":
			return "Explosão na plataforma: nada a perder." if (ev["perdidos"] as Array).is_empty() else "Explosão na plataforma. Voltam para a mão: %s." % ", ".join(ev["perdidos"])
		"anarquia":
			return "Anarquia! Até o fim da estação azul, qualquer um com gente no local toma território."
		"cortes":
			return "Corte de verbas: cada jogador descarta uma patente."
	return "Tempestade solar, força %d: %s." % [ev["dado"], "ninguém perde nada" if (ev["perdidos"] as Array).is_empty() else "perdidos " + ", ".join(ev["perdidos"])]
