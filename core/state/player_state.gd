class_name PlayerState extends RefCounted
## Um jogador: água na base (moeda e propelente), patentes na mão e pilhas no mapa.

var name: String = ""
var water: int = 0
var hand: Array[String] = []       # ids de tecnologia: ideias, abertas a todos
var stacks: Array[StackState] = []
var kind: String = "humano"        # "humano" ou "robo"
var level: int = 1                 # nível do robô: 0, 1 ou 2
var aboard: Array[String] = []     # amostras na nave
var delivered: Array[String] = []  # amostras entregues
var finished: int = 0              # ano em que completou a corrida
var losses: int = 0
var operation_done: bool = false   # uma operação por ano

var faction: String = ""           # consórcio: dá uma vantagem
var style: String = ""             # jeito de jogar do robô
var glories: Dictionary = {}       # zona -> pontos (1, ou 2 com a volta para casa)
var glory_aboard: String = ""      # zona da glória que a tripulação carrega
var passes: Dictionary = {}        # dono -> último ano em que posso usar as fábricas dele
var grudge: Dictionary = {}        # jogador -> mágoa: o robô lembra de quem tomou algo dele
var mission: Dictionary = {}       # plano em andamento do robô


func base() -> StackState:
	return _first("base")


func ship() -> StackState:
	return _first("nave")


func posts() -> Array[StackState]:
	var out: Array[StackState] = []
	for s in stacks:
		if s.kind == "posto":
			out.append(s)
	return out


func _first(kind: String) -> StackState:
	for s in stacks:
		if s.kind == kind:
			return s
	return null


func to_dict() -> Dictionary:
	var st: Array = []
	for s in stacks:
		st.append(s.to_dict())
	return {"name": name, "water": water, "hand": hand.duplicate(), "stacks": st,
		"operation_done": operation_done, "kind": kind, "level": level, "aboard": aboard.duplicate(),
		"delivered": delivered.duplicate(), "finished": finished, "losses": losses,
		"faction": faction, "style": style, "glories": glories.duplicate(), "glory_aboard": glory_aboard,
		"passes": passes.duplicate(), "grudge": grudge.duplicate(), "mission": mission.duplicate(true)}


static func from_dict(d: Dictionary) -> PlayerState:
	var p := PlayerState.new()
	p.name = str(d.get("name", ""))
	p.water = int(d.get("water", 0))
	for t in d.get("hand", []):
		p.hand.append(str(t))
	for s: Dictionary in d.get("stacks", []):
		p.stacks.append(StackState.from_dict(s))
	p.kind = str(d.get("kind", "humano"))
	p.level = clampi(int(d.get("level", 1)), 0, 2)
	for t in d.get("aboard", []):
		p.aboard.append(str(t))
	for t in d.get("delivered", []):
		p.delivered.append(str(t))
	p.finished = int(d.get("finished", 0))
	p.losses = int(d.get("losses", 0))
	p.operation_done = bool(d.get("operation_done", false))
	p.faction = str(d.get("faction", ""))
	p.style = str(d.get("style", ""))
	p.glory_aboard = str(d.get("glory_aboard", ""))
	for k: String in ["glories", "passes", "grudge", "mission"]:
		if d.get(k) is Dictionary:
			p.set(k, GameState._whole(d[k]))
	return p
