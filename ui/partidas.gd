class_name Partidas extends RefCounted
## Partidas gravadas neste aparelho e as opções do jogador.

const PASTA := "user://partidas"
const OPCOES := "user://opcoes.cfg"
const MAXIMO := 20

## cenas: 0 todas, 1 só as minhas, 2 nenhuma. qualidade: 0 automática, 1 alta, 2 leve.
## musica e efeitos: 0 desligado, 1 baixo, 2 médio, 3 alto.
## arte: 0 guache, 1 neon, 2 gravura; vale para as cartas e para os menus.
static var opcoes := {"nome": "Você", "cenas": 1, "qualidade": 0, "ritmo": 1, "texto": 1, "margem": false, "dicas": true, "vistas": "", "arte": 2, "musica": 2, "efeitos": 2}


## O Godot põe user:// numa pasta com o nome do projeto. Na primeira abertura com o
## nome novo, copia o que estava na pasta do nome antigo (que fica intacta).
static func trazer_do_nome_antigo(antiga: String = "", nova: String = "user://") -> void:
	if antiga == "":
		antiga = OS.get_user_data_dir().get_base_dir().path_join("Ultracéu")
	var opcoes_nova: String = nova.path_join(OPCOES.get_file())
	var pasta_nova: String = nova.path_join(PASTA.get_file())
	if not DirAccess.dir_exists_absolute(antiga) or DirAccess.dir_exists_absolute(pasta_nova) or FileAccess.file_exists(opcoes_nova):
		return
	DirAccess.make_dir_recursive_absolute(pasta_nova)
	var pasta_antiga: String = antiga.path_join(PASTA.get_file())
	if DirAccess.dir_exists_absolute(pasta_antiga):
		for nome in DirAccess.get_files_at(pasta_antiga):
			DirAccess.copy_absolute(pasta_antiga.path_join(nome), pasta_nova.path_join(nome))
	if FileAccess.file_exists(antiga.path_join(OPCOES.get_file())):
		DirAccess.copy_absolute(antiga.path_join(OPCOES.get_file()), opcoes_nova)


static func ler_opcoes() -> void:
	trazer_do_nome_antigo()
	var f := ConfigFile.new()
	if f.load(OPCOES) == OK:
		for k: String in opcoes:
			var v: Variant = f.get_value("jogo", k, opcoes[k])
			if typeof(v) == typeof(opcoes[k]):
				opcoes[k] = v


static func gravar_opcoes() -> void:
	var f := ConfigFile.new()
	for k: String in opcoes:
		f.set_value("jogo", k, opcoes[k])
	f.save(OPCOES)


static func novo_id() -> String:
	return "%d-%04d" % [int(Time.get_unix_time_from_system()), randi() % 10000]


static func gravar(id: String, titulo: String, estado: GameState, extra: Dictionary = {}) -> bool:
	DirAccess.make_dir_recursive_absolute(PASTA)
	var f := FileAccess.open("%s/%s.json" % [PASTA, id], FileAccess.WRITE)
	if f == null:
		return false
	f.store_string(JSON.stringify({"titulo": titulo, "quando": int(Time.get_unix_time_from_system()), "extra": extra, "estado": estado.to_dict()}))
	f.close()
	return true


## Da mais recente para a mais antiga: {"id", "titulo", "quando", "ano", "nomes", "fim"}.
static func lista() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	if not DirAccess.dir_exists_absolute(PASTA):
		return out
	for nome in DirAccess.get_files_at(PASTA):
		if not nome.ends_with(".json"):
			continue
		var d: Dictionary = ler(nome.trim_suffix(".json"))
		if d.is_empty():
			continue
		var e: Dictionary = d["estado"]
		out.append({"id": nome.trim_suffix(".json"), "titulo": str(d.get("titulo", "Partida")), "quando": int(d.get("quando", 0)),
			"ano": int(e.get("year", 1)), "fim": bool(e.get("over", false)),
			"nomes": (e.get("players", []) as Array).map(func(p: Dictionary) -> String: return str(p.get("name", "")))})
	out.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a["quando"] > b["quando"])
	for velho in out.slice(MAXIMO):
		apagar(velho["id"])
	return out.slice(0, MAXIMO)


static func ler(id: String) -> Dictionary:
	var v: Variant = JSON.parse_string(FileAccess.get_file_as_string("%s/%s.json" % [PASTA, id]))
	return v if v is Dictionary and v.get("estado") is Dictionary else {}


static func apagar(id: String) -> void:
	DirAccess.remove_absolute("%s/%s.json" % [PASTA, id])
