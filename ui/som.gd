class_name Som extends Node
## Música, sons ambientes e efeitos. Tudo passa por funções estáticas, que não
## fazem nada quando não há jogo aberto (testes).
##
## toca: efeito curto. gatilho: efeito que sai uma vez quando a condição vira
## verdade. continuo: som que dura enquanto alguém pedir a cada quadro; parou de
## pedir, ele some sozinho, então pular uma cena não deixa motor ligado.

const PASTA := "res://assets/sons/%s.ogg"
const PASTA_MUSICA := "res://assets/musicas/%s.ogg"   # na web quem toca é web/musica.js
const MUSICAS := ["menu", "mapa", "viagem", "vitoria"]
## Equilíbrio entre os sons, em dB. Os arquivos saem de tools/som.py com o mesmo volume.
const MESA := {
	"toque": -11.0, "painel": -10.0, "aviso": -12.0, "alerta": -8.0, "sua_vez": -6.0, "agua": -6.0, "encaixe": -5.0, "ganho": -7.0,
	"jato": -12.0, "paineis": -9.0, "paraquedas": -3.0, "toque_solo": -1.0, "toque_solo_casco": 0.0, "explosao": 2.0, "lancamento": 2.0,
	"motor_termico": -3.0, "motor_termico_casco": 0.0, "motor_eletrico": -11.0, "motor_eletrico_casco": -7.0,
	"escavacao": -8.0, "escavacao_casco": -5.0, "aerofreio": -3.0,
	"amb_marte": -15.0, "amb_venus": -12.0, "amb_cabine": -18.0, "amb_terra": -16.0,
	"menu": -3.0, "mapa": -7.0, "viagem": -5.0, "vitoria": -2.0,
}
const DA_CENA := ["jato", "paineis", "paraquedas", "toque_solo", "toque_solo_casco", "explosao", "lancamento"]
const NIVEIS := [0.0, 0.25, 0.55, 1.0]
const VOZES := 10
const TROCA := 1.6               # segundos para uma música dar lugar a outra

static var _eu: Som

var _vozes: Array[AudioStreamPlayer] = []
var _quando: Dictionary = {}     # som -> última vez que tocou, em ms
var _armado: Dictionary = {}     # gatilhos que já dispararam
var _pedidos: Dictionary = {}    # contínuos pedidos neste quadro: som -> nível
var _lacos: Dictionary = {}      # som -> AudioStreamPlayer
var _musicas: Dictionary = {}    # música -> AudioStreamPlayer
var _tocando := ""
var _onde: Dictionary = {}       # música -> ponto em que parou
var _js_visivel: Variant


func _ready() -> void:
	_eu = self
	process_mode = Node.PROCESS_MODE_ALWAYS
	process_priority = 100       # depois das cenas, que pedem os contínuos
	for nome: String in ["Musica", "Efeitos"]:
		if AudioServer.get_bus_index(nome) < 0:
			AudioServer.add_bus()
			AudioServer.set_bus_name(AudioServer.bus_count - 1, nome)
	for i in VOZES:
		_vozes.append(_voz("Efeitos"))
	if OS.has_feature("web"):    # aba escondida fica em silêncio
		_js_visivel = JavaScriptBridge.create_callback(func(_a: Array) -> void:
			AudioServer.set_bus_mute(0, str(JavaScriptBridge.eval("document.visibilityState", true)) == "hidden"))
		JavaScriptBridge.get_interface("document").addEventListener("visibilitychange", _js_visivel)
	volumes()


func _exit_tree() -> void:
	if _eu == self:
		_eu = null


func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_PAUSED or what == NOTIFICATION_APPLICATION_RESUMED:
		AudioServer.set_bus_mute(0, what == NOTIFICATION_APPLICATION_PAUSED)


func _voz(canal: String) -> AudioStreamPlayer:
	var p := AudioStreamPlayer.new()
	p.bus = canal
	add_child(p)
	return p


static func existe(id: String) -> bool:
	return ResourceLoader.exists(_arquivo(id))


static func _arquivo(id: String) -> String:
	return (PASTA_MUSICA if id in MUSICAS else PASTA) % id


static func _som(id: String, repete: bool) -> AudioStream:
	var s := load(_arquivo(id)) as AudioStreamOggVorbis
	if s != null:
		s.loop = repete
	return s


## Aplica as opções do jogador.
static func volumes() -> void:
	for par: Array in [["Musica", "musica"], ["Efeitos", "efeitos"]]:
		var i: int = AudioServer.get_bus_index(par[0])
		if i < 0:
			continue
		var n: float = NIVEIS[clampi(int(Partidas.opcoes[par[1]]), 0, 3)]
		AudioServer.set_bus_mute(i, n <= 0.0)
		AudioServer.set_bus_volume_db(i, linear_to_db(maxf(n, 0.001)))
		if par[0] == "Musica" and OS.has_feature("web"):
			JavaScriptBridge.eval("window.HelioMusica && HelioMusica.volume(%f)" % n, true)


# ------------------------------------------------------------------ efeitos
static func toca(id: String) -> void:
	if _eu == null or int(Partidas.opcoes["efeitos"]) == 0:
		return
	var agora: int = Time.get_ticks_msec()
	if agora - int(_eu._quando.get(id, -1000)) < 90:   # vários avisos juntos contam como um
		return
	_eu._quando[id] = agora
	var voz: AudioStreamPlayer = _eu._vozes[0]
	for p in _eu._vozes:
		if not p.playing:
			voz = p
			break
	voz.stream = _som(id, false)
	voz.set_meta("som", id)
	voz.volume_db = MESA[id]
	voz.play()


static func gatilho(id: String, ligado: bool) -> void:
	if _eu == null:
		return
	if ligado and not _eu._armado.get(id, false):
		toca(id)
	_eu._armado[id] = ligado


static func continuo(id: String, nivel: float) -> void:
	if _eu != null and nivel > 0.0:
		_eu._pedidos[id] = maxf(nivel, float(_eu._pedidos.get(id, 0.0)))


## Ruído do motor em uso. No vácuo só chega o que treme pelo casco, abafado.
static func motor(peca: String, forca: float, vacuo: bool) -> void:
	if peca == "" or peca == "vela_fotonica":   # a vela não faz barulho
		return
	var id: String = "motor_eletrico" if peca in ["propulsor_hall", "motor_ionico"] else "motor_termico"
	continuo(id + ("_casco" if vacuo else ""), forca)


## A cena acabou ou foi pulada: corta os efeitos longos dela.
static func fim_da_cena() -> void:
	if _eu == null:
		return
	for p in _eu._vozes:
		if p.playing and str(p.get_meta("som", "")) in DA_CENA:
			p.stop()


# ------------------------------------------------------------------ música
static func musica(id: String) -> void:
	if _eu == null or _eu._tocando == id:
		return
	_eu._tocando = id
	if OS.has_feature("web"):
		JavaScriptBridge.eval("window.HelioMusica && HelioMusica.toca('%s')" % id, true)
		return
	if id == "" or not existe(id):
		return
	if not _eu._musicas.has(id):
		var novo: AudioStreamPlayer = _eu._voz("Musica")
		novo.stream = _som(id, id != "vitoria")
		novo.volume_db = -60.0
		_eu._musicas[id] = novo
	var p: AudioStreamPlayer = _eu._musicas[id]
	if not p.playing:
		p.play(0.0 if id == "vitoria" else float(_eu._onde.get(id, 0.0)))


func _process(delta: float) -> void:
	for id: String in _pedidos:
		if not _lacos.has(id):
			var novo: AudioStreamPlayer = _voz("Efeitos")
			novo.stream = _som(id, true)
			novo.set_meta("nivel", 0.0)
			_lacos[id] = novo
	for id: String in _lacos:
		var p: AudioStreamPlayer = _lacos[id]
		var n: float = move_toward(float(p.get_meta("nivel")), minf(1.0, float(_pedidos.get(id, 0.0))), delta * (1.2 if id.begins_with("amb_") else 5.0))
		p.set_meta("nivel", n)
		if n <= 0.0:
			if p.playing:
				p.stop()
			continue
		p.volume_db = float(MESA[id]) + linear_to_db(n)
		if not p.playing:
			p.play()
	_pedidos.clear()
	for id: String in _musicas:
		var p: AudioStreamPlayer = _musicas[id]
		if not p.playing:
			continue
		var alto: float = db_to_linear(p.volume_db - float(MESA[id]))
		alto = move_toward(alto, 1.0 if id == _tocando else 0.0, delta / TROCA)
		p.volume_db = float(MESA[id]) + linear_to_db(maxf(alto, 0.001))
		if alto <= 0.001 and id != _tocando:
			_onde[id] = p.get_playback_position()
			p.stop()
