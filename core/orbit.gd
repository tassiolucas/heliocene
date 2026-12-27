class_name Orbit extends RefCounted
## Transferência de Hohmann entre dois espaços do mapa: qual é o corpo central,
## de que raio a que raio a nave vai e as contas da elipse. Só serve para mostrar
## a viagem; as regras do jogo não dependem daqui.

const AU := 149.6e6
## Raio médio da órbita em torno do Sol, em unidades astronômicas.
const SUN_ORBIT := {"mercurio": 0.387, "venus": 0.723, "terra": 1.0, "marte": 1.524, "jupiter": 5.203,
	"apofis": 0.922, "bennu": 1.126, "ryugu": 1.19, "itokawa": 1.324, "eros": 1.458, "nereu": 1.489, "vesta": 2.362,
	"hebe": 2.426, "lutecia": 2.435, "juno": 2.67, "ceres": 2.766, "palas": 2.77, "psique": 2.924, "temis": 3.13, "higia": 3.14}
const MOONS := {"lua": ["terra", 384400.0], "fobos": ["marte", 9376.0], "deimos": ["marte", 23463.0]}
## Parâmetro gravitacional (km³/s²) e raio de uma órbita baixa (km).
const MU := {"sol": 1.32712e11, "terra": 398600.0, "marte": 42828.0, "venus": 324859.0, "mercurio": 22032.0}
const LOW := {"terra": 6778.0, "marte": 3690.0, "venus": 6350.0, "mercurio": 2640.0}
const FAR := {"terra": 850000.0, "marte": 520000.0, "venus": 550000.0, "mercurio": 100000.0}


static func _body(db: ContentDB, node: String) -> String:
	var n: Dictionary = db.map.nodes[node]
	if str(n["body"]) != "":
		return n["body"]
	var head: String = node.get_slice("_", 0)
	return head if SUN_ORBIT.has(head) else ""


static func _system(db: ContentDB, node: String) -> String:
	if str(db.map.nodes[node]["kind"]) == "lagrange":
		return "terra"
	var b: String = _body(db, node)
	return MOONS[b][0] if MOONS.has(b) else b


## Extremo da viagem. tipo: "mundo" (chega ou sai de um corpo que orbita o centro),
## "baixa" (órbita baixa do próprio corpo central) ou "ponto" (só um raio).
static func _end(db: ContentDB, node: String, center: String) -> Dictionary:
	var n: Dictionary = db.map.nodes[node]
	var b: String = _body(db, node)
	if center == "sol":
		if b != "":
			var around: String = _system(db, node)
			return {"tipo": "mundo", "id": b, "r": float(SUN_ORBIT[around]) * AU, "perto": around if around != b else ""}
		var p: Vector3 = n["pos"]
		return {"tipo": "ponto", "id": "", "r": pow(Vector2(p.x, p.z).length() / 24.0, 1.0 / 0.7) * AU, "perto": ""}
	if str(n["kind"]) == "lagrange":
		return {"tipo": "ponto", "id": "", "r": 326000.0, "perto": ""}
	if MOONS.has(b):
		return {"tipo": "mundo", "id": b, "r": float(MOONS[b][1]), "perto": ""}
	if str(n["kind"]) == "polo":
		return {"tipo": "ponto", "id": "", "r": float(FAR.get(center, 500000.0)), "perto": ""}
	if node.ends_with("_alta"):
		return {"tipo": "ponto", "id": "", "r": float(LOW.get(center, 6000.0)) * 5.0, "perto": ""}
	return {"tipo": "baixa", "id": center, "r": float(LOW.get(center, 6000.0)), "perto": ""}


## Descrição da viagem, ou {} quando não há transferência a mostrar
## (subir e descer no mesmo mundo já tem cena própria).
static func between(db: ContentDB, from: String, to: String) -> Dictionary:
	var sa: String = _system(db, from)
	var sb: String = _system(db, to)
	var center: String = sa if sa == sb and MU.has(sa) else "sol"
	var a: Dictionary = _end(db, from, center)
	var b: Dictionary = _end(db, to, center)
	if a["tipo"] == b["tipo"] and a["id"] == b["id"] and absf(float(a["r"]) - float(b["r"])) < 0.05 * float(a["r"]):
		return {}
	var axis: float = (float(a["r"]) + float(b["r"])) * 0.5
	return {"centro": center, "a": a, "b": b, "eixo": axis, "sobe": float(b["r"]) >= float(a["r"]),
		"dias": PI * sqrt(axis * axis * axis / float(MU[center])) / 86400.0}


## Anomalia excêntrica: resolve M = E − e·sen E.
static func kepler(m: float, e: float) -> float:
	var x: float = m if e < 0.8 else PI
	for _i in 12:
		x -= (x - e * sin(x) - m) / (1.0 - e * cos(x))
	return x


## Meia elipse de r0 a r1 na fração de tempo f (0 a 1): [raio, ângulo percorrido].
static func at(r0: float, r1: float, f: float) -> Vector2:
	var a: float = (r0 + r1) * 0.5
	var e: float = absf(r1 - r0) / (r0 + r1)
	var up: bool = r1 >= r0
	var ec: float = kepler(PI * f if up else PI * (1.0 + f), e)
	var r: float = a * (1.0 - e * cos(ec))
	var nu: float = atan2(sqrt(1.0 - e * e) * sin(ec), cos(ec) - e)
	if nu < -0.000001 or (nu < 0.000001 and f > 0.5):
		nu += TAU
	return Vector2(r, nu if up else nu - PI)


## Velocidade (km/s) em torno do centro, pela equação vis-viva.
static func speed(center: String, r: float, axis: float) -> float:
	return sqrt(maxf(0.0, float(MU[center]) * (2.0 / r - 1.0 / axis)))
