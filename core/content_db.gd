class_name ContentDB extends RefCounted
## Pacote de conteúdo carregado: constantes de regra, tecnologias e mapa.
## O motor só conhece este formato; trocar de pacote não mexe em código.

var dir: String = ""
var pack: Dictionary = {}
var rules: Dictionary = {}
var techs: Dictionary = {}   # id -> Dictionary
var space: Dictionary = {}   # id -> a versão fabricada fora da Terra
var kinds: Array = []        # tipos de carta, na ordem da coleção
var cards: Array = []        # todas as cartas ilustradas; "playable" nas que já entram nas partidas
var calls: Dictionary = {}   # id da carta -> chamadas técnicas de cada arte
var map: MapGraph
var strip: FuelStrip


static func load_pack(pack_dir: String) -> ContentDB:
	var db := ContentDB.new()
	db.dir = pack_dir
	db.pack = read_json(pack_dir.path_join("pack.json"))
	db.rules = db.pack["rules"]
	var files: Dictionary = db.pack["files"]
	for t: Dictionary in read_json(pack_dir.path_join(str(files["techs"])))["techs"]:
		db.techs[str(t["id"])] = t
		var made: Dictionary = t.duplicate()
		made.merge(t.get("space", {}), true)
		db.space[str(t["id"])] = made
	if files.has("cards"):
		var book: Dictionary = read_json(pack_dir.path_join(str(files["cards"])))
		db.kinds = book["kinds"]
		for c: Dictionary in book["cards"]:
			var card: Dictionary = (db.techs.get(str(c["id"]), {}) as Dictionary).duplicate()
			card.merge(c, true)
			card["playable"] = db.techs.has(str(c["id"]))
			db.cards.append(card)
	if files.has("calls"):
		db.calls = read_json(pack_dir.path_join(str(files["calls"])))["calls"]
	db.map = MapGraph.from_data(read_json(pack_dir.path_join(str(files["map"]))))
	db.strip = FuelStrip.new()
	db.strip.setup(db.rules)
	return db


static func read_json(path: String) -> Dictionary:
	var data: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	assert(data is Dictionary, "JSON inválido: " + path)
	return data


func tech(id: String) -> Dictionary:
	return techs.get(id, {})


## Números de uma peça de verdade: os da versão feita na Terra ou no espaço.
func of(m: ModuleState) -> Dictionary:
	return (space if m.built == "espaco" else techs).get(m.tech_id, {})


func tech_name(id: String) -> String:
	return str(tech(id).get("name", id))


## Nome do tipo de carta.
func kind_name(kind: String) -> String:
	for k: Dictionary in kinds:
		if str(k["id"]) == kind:
			return str(k["name"])
	return kind.capitalize()


## Tipo da carta de uma tecnologia: mais fino que o "type" das regras.
func kind_of(tech_id: String) -> String:
	for c: Dictionary in cards:
		if str(c["id"]) == tech_id:
			return str(c["kind"])
	return str(tech(tech_id).get("type", "carga"))
