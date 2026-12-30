"""Oficina do Heliocene: peças da nave com partes móveis, modeladas por script no Blender (bpy).

Uso: python3 tools/oficina.py [peça ...]     (sem nomes, faz todas)
Grava assets/nave/kit/<peça>.glb e, para as patentes, assets/cartas/<peça>.png.

Eixo da nave em X, proa em +X, Z para cima. Cada `parte` vira um nó com o pivô no
lugar da dobradiça; o jogo gira esses nós (ui/ship_model.gd e ui/ground_scene.gd).
A sombra de contato (AO) é calculada no Cycles e gravada na cor dos vértices.
"""
import math
import random
import sys
from contextlib import contextmanager

import bpy
from mathutils import Matrix, Vector

import pecas_torneadas as pt
from pecas_torneadas import RAIZ, barra, caixa, disco, domo, malha, radial, torno

pt.CORES.update(
    solar=((.012, .035, .16), .55, .22), celula=((.02, .06, .24), .6, .18), trama=((.55, .58, .64), .7, .3),
    radiador=((.80, .81, .82), .1, .55), cobre_rad=((.46, .17, .08), .35, .45), vela=((.80, .83, .88), .95, .16),
    verde=((.10, .26, .18), .15, .5), pneu=((.16, .165, .18), .55, .5), amarelo=((.85, .55, .06), .1, .5))
BRILHO = dict(plasma=((.42, .30, 1.0), 5.0), ciano=((.25, .85, 1.0), 3.5), brasa=((1.0, .30, .06), 1.3), luz=((1.0, .93, .75), 5.0))
PARTES = []


def limpar():
    pt.limpar()
    PARTES.clear()
    for n, (c, f) in BRILHO.items():
        m = bpy.data.materials.new(n)
        m.use_nodes = True
        b = next(x for x in m.node_tree.nodes if x.type == "BSDF_PRINCIPLED")
        b.inputs["Base Color"].default_value = (*[x * .3 for x in c], 1)
        b.inputs["Emission Color"].default_value = (*c, 1)
        b.inputs["Emission Strength"].default_value = f


def fundir(objs, nome):
    bpy.ops.object.select_all(action="DESELECT")
    for o in objs:
        o.select_set(True)
        bpy.context.view_layer.objects.active = o
    if len(objs) > 1:
        bpy.ops.object.join()
    o = bpy.context.object
    o.name = o.data.name = nome
    bpy.ops.object.mode_set(mode="EDIT")
    bpy.ops.mesh.select_all(action="SELECT")
    bpy.ops.mesh.remove_doubles(threshold=.0004)
    bpy.ops.mesh.normals_make_consistent(inside=False)
    bpy.ops.object.mode_set(mode="OBJECT")
    e = o.modifiers.new("quinas", "EDGE_SPLIT")
    e.split_angle = math.radians(32)
    bpy.ops.object.modifier_apply(modifier="quinas")
    return o


@contextmanager
def parte(nome, pivo=(0, 0, 0), pai=None):
    antes = set(bpy.data.objects)
    yield
    novos = [o for o in bpy.data.objects if o not in antes and o.type == "MESH"]
    o = fundir(novos, nome)
    p = Vector(pivo)
    o.data.transform(Matrix.Translation(-p))
    o.matrix_world = Matrix.Translation(p)
    if pai:
        pa = bpy.data.objects[pai]
        o.parent = pa
        o.location = p - pa.matrix_world.translation
        bpy.context.view_layer.update()
    PARTES.append(o)


def viga(x0, x1, l=.28, r=.036):
    q = [(l, l), (-l, l), (-l, -l), (l, -l)]
    n = max(1, round((x1 - x0) / .5))
    p = (x1 - x0) / n
    for y, z in q:
        barra((x0, y, z), (x1, y, z), r, "cinza")
    for i in range(n + 1):
        x = x0 + i * p
        for j in range(4):
            (a, b), (c, d) = q[j], q[(j + 1) % 4]
            barra((x, a, b), (x, c, d), r * .8, "cinza")
            if i < n:
                barra((x, a, b) if (i + j) % 2 else (x, c, d), (x + p, c, d) if (i + j) % 2 else (x + p, a, b), r * .6, "cinza")


def cil(a, b, r, mat, n=28):
    """Cilindro com tampas e quina chanfrada, de a até b."""
    a, b = Vector(a), Vector(b)
    d = b - a
    q = Matrix.Translation(a) @ d.to_track_quat("X", "Z").to_matrix().to_4x4()
    c = min(.03, r * .2, d.length * .2)
    return torno([(0, 0), (0, r - c), (c, r), (d.length - c, r), (d.length, r - c), (d.length, 0)][::-1], mat, n, q)


def esfera(c, r, mat, n=26):
    return torno([(r * math.cos(math.pi * i / 14), max(0, r * math.sin(math.pi * i / 14))) for i in range(15)], mat, n, Matrix.Translation(Vector(c)))


def cano(pts, r, mat):
    for a, b in zip(pts, pts[1:]):
        barra(a, b, r, mat)
    for p in pts[1:-1]:
        esfera(p, r * 1.15, mat, 10)


def asa(lado, nome, x, y0, larg, passo, n, corpo, folga=.05):
    """Painéis em sanfona: cada um preso à dobradiça do anterior."""
    pai = None
    for i in range(n):
        y = lado * (y0 + i * passo)
        with parte(f"{nome}{i}", (x, y, 0), pai):
            corpo(x, y, lado, larg, passo - folga)
            for s in (-1, 1):
                barra((x + s * larg * .36, y - lado * folga, 0), (x + s * larg * .36, y + lado * .03, 0), .03, "escuro")
        pai = f"{nome}{i}"


# ------------------------------------------------------------------ peças
def painel_fotovoltaico():
    with parte("corpo"):
        viga(-.55, .55, .26)
        caixa((0, 0, 0), (.5, .4, .4), "ouro")
        for s in (-1, 1):
            cil((0, s * .26, 0), (0, s * .46, 0), .11, "cinza")
            barra((-.42, s * .46, 0), (.42, s * .46, 0), .04, "cinza")

    def placa(x, y, l, w, c):
        m = y + l * c / 2
        caixa((x, m, 0), (w, c, .025), "trama")
        for i in range(2):
            for j in range(5):
                caixa((x + (i - .5) * w * .49, y + l * c * (j + .5) / 5, 0), (w * .455, c * .182, .036), "celula" if (i + j) % 2 else "solar")
    asa(1, "asa_d", 0, .5, 1.05, .95, 4, placa)
    asa(-1, "asa_e", 0, .5, 1.05, .95, 4, placa)


def _radiador(mat):
    def placa(x, y, l, w, c):
        caixa((x, y + l * c / 2, 0), (w, c, .03), mat)
        for i in range(6):
            barra((x + (i - 2.5) * w * .155, y + l * .03, 0), (x + (i - 2.5) * w * .155, y + l * (c - .03), 0), .024, "cinza")
        for f in (.02, .98):
            barra((x - w * .47, y + l * c * f, 0), (x + w * .47, y + l * c * f, 0), .03, "cinza")
    return placa


def motor_nuclear_termico():
    with parte("corpo"):
        viga(.62, 1.88, .28)
        # escudo de sombra: protege a tripulação da radiação do reator
        torno([(.62, 0), (.62, .50), (.56, .56), (.44, .58), (.40, .54), (.40, 0)], "escuro", 44)
        torno([(.40, .30), (.34, .48), (-.42, .48), (-.50, .40), (-.50, 0)], "branco", 44)
        for x in (.28, -.06, -.38):
            torno([(x + .03, .48), (x + .03, .505), (x - .03, .505), (x - .03, .48)], "cinza", 44)
        for g in range(0, 360, 60):   # tambores de controle do reator
            m = radial(g, 0, .50)
            caixa((.03, .1, 0), (.06, .62, .13), "laranja", m)
        for s in (-1, 1):   # turbobombas e canos de hidrogênio
            cil((-.52, 0, s * .40), (-.86, 0, s * .34), .13, "ouro", 20)
            cano([(1.0, 0, s * .30), (.70, 0, s * .66), (-.45, 0, s * .66), (-.62, 0, s * .44)], .04, "cinza")
        sino = [(-.52 - 1.36 * t, .14 + .60 * t ** .58) for t in (i / 18 for i in range(19))]
        torno([(-.44, .26), (-.56, .26), (-.56, .14)], "cinza")
        torno(sino, "escuro", 56)
        torno([(x, r - .03) for x, r in reversed(sino)], "cobre", 56)
        for i in range(36):   # canais de refrigeração do bocal
            a = math.tau * i / 36
            for (x0, r0), (x1, r1) in zip(sino[2::4], sino[6::4]):
                barra((x0, r0 * math.cos(a), r0 * math.sin(a)), (x1, r1 * math.cos(a), r1 * math.sin(a)), .013, "cinza")
        for i in (5, 10, 18):
            x, r = sino[i]
            torno([(x + .025, r), (x + .025, r + .035), (x - .02, r + .035), (x - .02, r - .02)], "cinza", 56)
        for s in (-1, 1):
            cil((1.25, s * .26, 0), (1.25, s * .42, 0), .09, "cinza", 18)
    asa(1, "rad_d", 1.25, .45, 1.0, .74, 2, _radiador("cobre_rad"))
    asa(-1, "rad_e", 1.25, .45, 1.0, .74, 2, _radiador("cobre_rad"))


def propulsor_hall():
    with parte("corpo"):
        viga(-.20, .80, .28)
        for s in (-1, 1):
            esfera((.30, s * .50, 0), .27, "ouro")
            cano([(.30, s * .50, -.26), (.0, s * .46, -.36), (-.24, s * .42, -.36)], .025, "cinza")
        torno([(-.20, 0), (-.20, .30), (-.26, .34), (-.30, .34), (-.30, 0)], "cinza", 30)
    with parte("placa", (-.30, 0, 0)):
        caixa((-.36, 0, 0), (.09, 1.56, 1.56), "branco")
        caixa((-.30, 0, 0), (.06, 1.1, 1.1), "cinza")
        for y in (-.70, .70):
            for z in (-.70, .70):
                disco(-.41, .035, .03, "cinza", 10, Matrix.Translation((0, y, z)))
        cil((-.40, 0, 0), (-.72, 0, 0), .07, "cinza", 16)   # cátodo
        disco(-.73, .035, .02, "luz", 12)
        for y in (-.42, .42):
            for z in (-.42, .42):
                m = Matrix.Translation((0, y, z))
                torno([(-.40, .37), (-.76, .37), (-.80, .34), (-.80, .29), (-.62, .29)], "cinza", 40, m)
                torno([(-.62, .29), (-.62, .17)], "plasma", 40, m)
                torno([(-.62, .17), (-.79, .17), (-.80, .15), (-.80, 0)], "escuro", 40, m)
                torno([(-.805, .06), (-.805, 0)], "cinza", 16, m)
                for g in range(0, 360, 45):   # bobinas magnéticas
                    a = math.radians(g + 22)
                    c = Vector((0, math.cos(a) * .37, math.sin(a) * .37))
                    cil(Vector((-.44, y, z)) + c, Vector((-.70, y, z)) + c, .045, "cobre", 12)


def motor_ionico():
    with parte("corpo"):
        viga(-.05, .80, .26)
        for s in (-1, 1):
            esfera((.40, s * .50, 0), .28, "ouro")
            cano([(.40, s * .50, .27), (.12, s * .5, .40), (-.10, s * .42, .40)], .025, "cinza")
        torno([(-.02, 0), (-.02, .34), (-.10, .46), (-.24, .72), (-.40, .88), (-.70, .94), (-.78, .92), (-.78, .78)], "branco", 64)
        torno([(-.30, .80), (-.30, .845), (-.38, .905), (-.38, .87)], "cinza", 64)
        for x in (-.50, -.62):
            torno([(x + .02, .90), (x + .02, .95), (x - .02, .955), (x - .02, .90)], "faixa", 64)
        torno([(-.70, .78), (-.70, 0)], "ciano", 48)
        # grades: anéis e raios bem finos sobre o plasma
        for i in range(1, 12):
            r = .066 * i
            torno([(-.755, r - .014), (-.775, r - .014), (-.775, r + .014), (-.755, r + .014)], "escuro", 56)
        for i in range(24):
            a = math.tau * i / 24
            barra((-.76, .05 * math.cos(a), .05 * math.sin(a)), (-.76, .79 * math.cos(a), .79 * math.sin(a)), .010, "escuro")
        for g in (45, 135, 225, 315):   # neutralizadores
            a = math.radians(g)
            y, z = .93 * math.cos(a), .93 * math.sin(a)
            cil((-.50, y, z), (-.80, y * .985, z * .985), .05, "cinza", 14)


def gerador_nuclear():
    with parte("corpo"):
        torno([(1.54, 0), (1.54, .22), (1.46, .34), (.98, .36), (.92, .30), (.92, 0)], "cinza", 40)
        for x in (1.36, 1.22, 1.08):
            torno([(x + .02, .35), (x + .02, .40), (x - .02, .40), (x - .02, .35)], "brasa", 40)
        torno([(.92, .28), (.88, .40), (.62, .52), (.56, .50), (.56, 0)], "escuro", 40)
        viga(-1.50, .56, .28)
        # turbina Brayton: alternador no meio, dois rotores
        cil((-.72, 0, .02), (.22, 0, .02), .23, "verde")
        for x in (-.60, -.25, .10):
            torno([(x + .03, .23), (x + .03, .27), (x - .03, .27), (x - .03, .23)], "cinza", 28, Matrix.Translation((0, 0, .02)))
        cano([(.86, .1, .36), (.40, .1, .52), (.1, .1, .52), (.1, .1, .24)], .05, "cobre")
        cano([(-.60, -.1, .24), (-.60, -.1, .52), (-1.0, -.1, .52), (-1.0, -.1, .1)], .05, "cinza")
        for s in (-1, 1):
            barra((-1.35, s * .30, 0), (.40, s * .30, 0), .055, "cinza")
            for x in (-1.0, .05):
                cil((x, s * .28, 0), (x, s * .42, 0), .08, "cinza", 16)
    asa(1, "rad_d", -.47, .46, 1.9, .98, 2, _radiador("radiador"))
    asa(-1, "rad_e", -.47, .46, 1.9, .98, 2, _radiador("radiador"))


def vela_fotonica():
    with parte("corpo"):
        cil((-.50, 0, 0), (.62, 0, 0), .24, "branco")
        torno([(.30, .24), (.30, .27), (.20, .27), (.20, .24)], "faixa", 28)
        disco(-.52, .15, .04, "escuro", 24)
        caixa((.42, 0, .28), (.24, .2, .12), "ouro")
        for g in range(0, 360, 90):
            m = radial(g, -.30, .22)
            cil(m @ Vector((0, 0, 0)), m @ Vector((.14, 0, 0)), .07, "cinza", 14)
    L = 2.72
    for k in range(4):   # quadrantes de película com mastro próprio, presos no miolo
        a0 = math.radians(90 * k)
        with parte(f"vela_{k}", (-.30, 0, 0)):
            u, v = Vector((0, math.cos(a0), math.sin(a0))), Vector((0, -math.sin(a0), math.cos(a0)))
            for i in range(9):
                barra(Vector((-.30, 0, 0)) + u * L * i / 9, Vector((-.30, 0, 0)) + u * L * (i + 1) / 9, .03 - .002 * i, "cinza")
            N, vs, fs = 16, [], []
            for i in range(N + 1):
                for j in range(N + 1 - i):
                    p, q = i / N, j / N
                    s = 1 - p - q
                    barriga = -.30 * (27 * p * q * s) ** .7 if p * q * s > 0 else 0
                    ruga = .012 * math.sin(38 * p) * math.sin(31 * q) * (1 if 0 < i and 0 < j and i + j < N else 0)
                    vs.append(Vector((-.34 + barriga + ruga, 0, 0)) + (u * p + v * q) * (L - .10) + (u + v) * .06)
            idx = lambda i, j: sum(N + 1 - n for n in range(i)) + j
            for i in range(N):
                for j in range(N - i):
                    fs.append((idx(i, j), idx(i + 1, j), idx(i, j + 1)))
                    if j < N - i - 1:
                        fs.append((idx(i + 1, j), idx(i + 1, j + 1), idx(i, j + 1)))
            malha([tuple(x) for x in vs], fs, "vela")


def refinaria_isru():
    z0 = -.98
    with parte("corpo"):
        caixa((0, 0, z0 + .14), (2.24, 1.36, .10), "cinza")
        for y in (-.62, .62):
            caixa((0, y, z0 + .05), (2.30, .14, .10), "escuro")
        for x in (-1.05, -.35, .35, 1.05):
            caixa((x, 0, z0 + .21), (.07, 1.36, .05), "cinza")
        base = z0 + .24
        for x, y, r, h, c in ((-.78, .24, .29, .86, "ouro"), (-.10, .28, .29, .86, "branco"), (.56, .28, .27, .74, "faixa")):
            m = Matrix.Translation((x, y, base)) @ Matrix.Rotation(-math.pi / 2, 4, "Y")
            torno([(0, 0), (.04, r * .8), (.12, r), (h - .16, r), (h - .04, r * .72), (h, r * .3), (h, 0)][::-1], c, 34, m)
            for t in (.2, h - .24):
                torno([(t + .025, r), (t + .025, r + .02), (t - .025, r + .02), (t - .025, r)], "cinza", 34, m)
            cil((x, y, base + h), (x, y, base + h + .10), .06, "cinza", 14)
        # coluna de destilação
        m = Matrix.Translation((.94, -.34, base)) @ Matrix.Rotation(-math.pi / 2, 4, "Y")
        torno([(0, 0), (0, .15), (1.62, .15), (1.70, .08), (1.70, 0)][::-1], "branco", 24, m)
        for t in (.3, .6, .9, 1.2, 1.5):
            torno([(t + .02, .15), (t + .02, .19), (t - .02, .19), (t - .02, .15)], "cinza", 24, m)
        cano([(.94, -.34, base + 1.70), (.94, -.34, base + 1.74), (.56, .28, base + 1.10), (.56, .28, base + .84)], .035, "cobre")
        cano([(-.78, .24, base + .96), (-.78, .24, base + 1.10), (-.10, .28, base + 1.10), (-.10, .28, base + .96)], .035, "cinza")
        cano([(-.10, .28, base + 1.10), (.30, -.1, base + 1.10), (.80, -.34, base + 1.2)], .035, "cinza")
        # eletrolisador e painel de comando
        caixa((-.62, -.40, base + .24), (.86, .42, .48), "branco")
        for i in range(8):
            caixa((-.95 + i * .095, -.62, base + .24), (.05, .03, .38), "cobre" if i % 2 else "cinza")
        caixa((.22, -.42, base + .20), (.52, .40, .40), "laranja")
        caixa((.22, -.63, base + .26), (.34, .02, .18), "escuro")
        for i, c in enumerate(("ciano", "luz", "brasa")):
            caixa((.12 + i * .10, -.645, base + .30), (.05, .01, .05), c)
        cil((1.02, .40, base), (1.02, .40, base + .36), .13, "cinza", 20)
    with parte("bomba", (1.02, .40, base + .40)):
        disco(0, .15, .06, "amarelo", 20, Matrix.Translation((1.02, .40, base + .40)) @ Matrix.Rotation(-math.pi / 2, 4, "Y"))
        caixa((1.02, .40, base + .45), (.24, .05, .04), "escuro")


def _roda(nome, x, y, z, r):
    with parte(nome, (x, y, z)):
        s = 1 if y > 0 else -1
        m = Matrix.Translation((x, y, z)) @ Matrix.Rotation(math.pi / 2, 4, "Z")
        torno([(.13, r * .62), (.13, r * .92), (.10, r), (-.10, r), (-.13, r * .92), (-.13, r * .62)], "pneu", 36, m)
        torno([(.10, r * .66), (.05, r * .28), (.05, 0)][::-1], "cinza", 24, m)
        torno([(-.10, r * .66), (-.05, r * .28), (-.05, 0)], "cinza", 24, m)
        for i in range(18):   # garras
            a = math.tau * i / 18
            q = Matrix.Translation((x, y, z)) @ Matrix.Rotation(a, 4, "Y")
            caixa((r + .008, 0, 0), (.035, .25, .03), "pneu", q)


def _braco(nome, x, sinal):
    """Braço com tambor de caçambas, que escava girando."""
    px, pz = x, .02
    tx, tz = x + sinal * .52, -.10
    with parte(f"braco_{nome}", (px, 0, pz)):
        for y in (-.42, .42):
            barra((px, y, pz), (tx, y, tz), .045, "cinza")
            disco(0, .09, .10, "escuro", 18, Matrix.Translation((px, y, pz)) @ Matrix.Rotation(math.pi / 2, 4, "Z"))
        barra((px, -.42, pz), (px, .42, pz), .05, "cinza")
    with parte(f"tambor_{nome}", (tx, 0, tz), f"braco_{nome}"):
        m = Matrix.Translation((tx, 0, tz)) @ Matrix.Rotation(math.pi / 2, 4, "Z")
        torno([(.38, 0), (.38, .20), (.36, .22), (-.36, .22), (-.38, .20), (-.38, 0)][::-1], "amarelo", 30, m)
        for x0 in (.36, .12, -.12, -.36):
            torno([(x0 + .012, .22), (x0 + .012, .275), (x0 - .012, .275), (x0 - .012, .22)], "cinza", 30, m)
        for i in range(8):   # caçambas
            for j in range(3):
                a = math.tau * (i + j / 3) / 8
                q = Matrix.Translation((tx, 0, tz)) @ Matrix.Rotation(a, 4, "Y") @ Matrix.Translation((.245, (j - 1) * .24, 0)) @ Matrix.Rotation(sinal * .6, 4, "Y")
                caixa((0, 0, 0), (.09, .20, .025), "cinza", q)


def robo_minerador():
    with parte("corpo"):
        caixa((0, 0, .02), (1.20, .74, .26), "laranja")
        caixa((0, 0, .17), (1.06, .66, .05), "branco")
        caixa((0, 0, -.13), (1.10, .56, .06), "cinza")
        for y in (-.375, .375):
            caixa((0, y, .02), (.9, .02, .14), "branco")
        cil((-.36, -.16, .30), (.08, -.16, .30), .115, "ouro", 24)
        caixa((-.14, .16, .27), (.46, .26, .16), "cinza")
        for i in range(6):
            caixa((-.32 + i * .07, .16, .365), (.03, .24, .03), "escuro")
        for x in (-.52, 0, .52):
            barra((x, -.52, -.22), (x, .52, -.22), .04, "cinza")
            for y in (-.34, .34):
                barra((x, y, -.02), (x, y, -.22), .045, "cinza")
    for i, x in enumerate((-.52, 0, .52)):
        for j, y in enumerate((-.56, .56)):
            _roda(f"roda_{i * 2 + j}", x, y, -.36, .245)
    _braco("f", .66, 1)
    _braco("t", -.66, -1)
    with parte("mastro", (.36, .0, .20)):
        barra((.36, 0, .19), (.36, 0, .56), .035, "cinza")
        caixa((.36, 0, .62), (.14, .34, .13), "branco")
        for y in (-.10, .10):
            cil((.42, y, .62), (.47, y, .62), .05, "escuro", 18)
            disco(.475, .033, .01, "ciano", 16, Matrix.Translation((0, y, .62)))


def trelica():
    with parte("corpo"):
        viga(-.93, .93, .30, .038)


def perna():
    """Perna de pouso: camisa e haste com 1 de comprimento em Z, e o pé."""
    with parte("camisa"):
        cil((0, 0, 0), (0, 0, .62), .105, "branco", 24)
        for z in (.02, .56):
            torno([(z + .04, .105), (z + .04, .135), (z - .02, .135), (z - .02, .105)], "cinza", 24, Matrix.Rotation(-math.pi / 2, 4, "Y"))
        torno([(.30, .106), (.30, .112), (.22, .112), (.22, .106)], "laranja", 24, Matrix.Rotation(-math.pi / 2, 4, "Y"))
    with parte("haste"):
        cil((0, 0, .5), (0, 0, 1.0), .068, "trama", 20)
    with parte("escora"):
        cil((0, 0, 0), (0, 0, 1.0), .045, "cinza", 14)
    with parte("pe"):
        m = Matrix.Rotation(-math.pi / 2, 4, "Y")
        torno([(.16, 0), (.16, .10), (.06, .16), (.03, .40), (-.02, .46), (-.07, .44), (-.09, .30), (-.10, 0)][::-1], "ouro", 40, m)
        torno([(.04, .30), (.05, .32), (.03, .34)], "cinza", 40, m)
        esfera((0, 0, .14), .10, "cinza", 18)
        for g in range(0, 360, 60):
            a = math.radians(g)
            barra((.08 * math.cos(a), .08 * math.sin(a), .13), (.33 * math.cos(a), .33 * math.sin(a), .03), .022, "cinza")


def perfuratriz():
    """Torre que fura o gelo quando a nave não leva robô. A cabeça desce pelo trilho."""
    with parte("corpo"):
        for g in (30, 150, 270):
            a = math.radians(g)
            p = Vector((math.cos(a), math.sin(a), 0))
            barra(p * .95, p * .16 + Vector((0, 0, 2.9)), .045, "cinza")
            torno([(.05, 0), (.05, .12), (-.02, .17), (-.02, 0)][::-1], "ouro", 20, Matrix.Translation(p * .95) @ Matrix.Rotation(-math.pi / 2, 4, "Y"))
        for z, k in ((.95, .69), (1.9, .42)):
            for g in (30, 150, 270):
                a, b = math.radians(g), math.radians(g + 120)
                barra((k * math.cos(a), k * math.sin(a), z), (k * math.cos(b), k * math.sin(b), z), .028, "cinza")
        torno([(3.0, 0), (3.0, .14), (2.86, .20), (2.80, .20), (2.80, 0)][::-1], "laranja", 24, Matrix.Rotation(-math.pi / 2, 4, "Y"))
        for y in (-.17, .17):
            barra((0, y, .25), (0, y, 2.84), .025, "trama")
        torno([(.12, .22), (.12, .34), (.0, .38), (.0, .22)][::-1], "cinza", 28, Matrix.Rotation(-math.pi / 2, 4, "Y"))
    with parte("cabeca", (0, 0, 2.45)):
        caixa((0, 0, 2.45), (.26, .50, .24), "branco")
        caixa((0, 0, 2.45), (.28, .52, .06), "faixa")
        cil((.0, 0, 2.57), (.0, 0, 2.78), .10, "cinza", 20)
        cil((.14, 0, 2.45), (.26, 0, 2.45), .05, "cobre", 14)
    with parte("trado", (0, 0, 2.33), "cabeca"):
        barra((0, 0, 2.33), (0, 0, .10), .045, "trama")
        n, voltas, vs, fs = 220, 13, [], []
        for i in range(n + 1):
            a, z = math.tau * voltas * i / n, .12 + 1.95 * i / n
            r = .15 * min(1, (i + 6) / 20)
            for q, dz in ((.045, 0), (r, 0), (r, .022), (.045, .022)):
                vs.append((q * math.cos(a), q * math.sin(a), z + dz))
        for i in range(n):
            for j in range(4):
                fs.append((i * 4 + j, i * 4 + (j + 1) % 4, i * 4 + 4 + (j + 1) % 4, i * 4 + 4 + j))
        malha(vs, fs, "trama")
        torno([(.14, .06), (.0, 0)], "amarelo", 12, Matrix.Rotation(-math.pi / 2, 4, "Y"))


def foguete():
    """Lançador que leva as peças da Terra até a órbita: corpo, torre e braço."""
    with parte("foguete"):
        torno([(0, .0), (0, .78), (.12, .82), (6.4, .82), (6.45, .78)][::-1], "branco", 56)
        for x in (.9, 3.4, 5.6):
            torno([(x + .16, .82), (x + .16, .826), (x - .16, .826), (x - .16, .82)], "faixa" if x == 5.6 else "cinza", 56)
        torno([(6.45, .78), (6.45, .80), (7.25, .80), (7.25, .78)][::-1], "escuro", 56)
        torno([(7.25, .0), (7.25, .80), (9.6, .80), (9.75, .90), (9.9, .98), (12.1, .98), (12.7, .86), (13.3, .60), (13.7, .30), (13.85, .0)][::-1], "branco", 56)
        torno([(8.6, .80), (8.6, .806), (8.2, .806), (8.2, .80)], "laranja", 56)
        for s in (-1, 1):
            caixa((11.3, 0, s * .985), (2.6, .05, .03), "cinza")
        for g in range(0, 360, 60):
            a = math.radians(g)
            m = Matrix.Translation((0, .50 * math.cos(a), .50 * math.sin(a)))
            torno([(.0, .13), (-.18, .15), (-.52, .25), (-.52, .22), (-.18, .12)], "escuro", 24, m)
        torno([(.0, .13), (-.18, .15), (-.52, .25), (-.52, .22), (-.18, .12)], "escuro", 24)
        for g in (45, 135, 225, 315):
            m = radial(g, .7, .82)
            malha([tuple(m @ Vector(v)) for v in ((0, -.55, -.03), (0, .75, -.03), (.62, -.55, -.03), (0, -.55, .03), (0, .75, .03), (.62, -.55, .03))],
                  [(0, 1, 2), (3, 5, 4), (0, 3, 4, 1), (1, 4, 5, 2), (2, 5, 3, 0)], "cinza", False)
            caixa((.05, 2.4, 0), (.10, 4.6, .10), "cinza", m)
    with parte("torre", (0, 0, 0)):
        q = [(2.6, .75), (2.6, -.75), (4.1, -.75), (4.1, .75)]
        for y, z in q:
            barra((-1.2, y, z), (12.4, y, z), .10, "laranja")
        for i in range(10):
            x = -1.2 + i * 1.511
            for j in range(4):
                (a, b), (c, d) = q[j], q[(j + 1) % 4]
                barra((x, a, b), (x, c, d), .06, "cinza")
                if i < 9:
                    barra((x, a, b), (x + 1.511, c, d), .045, "cinza")
        torno([(12.4, .0), (12.4, .07), (15.2, .02), (15.2, 0)][::-1], "cinza", 12, Matrix.Translation((0, 3.35, 0)))
        caixa((-1.35, .3, 0), (.5, 6.6, 6.0), "cinza")
        caixa((-1.06, 0, 0), (.12, 2.6, 2.6), "escuro")
    for i, x in enumerate((5.0, 9.4)):
        with parte(f"braco_{i}", (x, 2.6, 0)):
            for z in (-.28, .28):
                barra((x, 2.6, z), (x, 1.0, z), .07, "cinza")
                barra((x - .6, 2.6, z), (x, 1.2, z), .045, "cinza")
            caixa((x, 1.0, 0), (.24, .30, .80), "escuro")


def capsula():
    with parte("corpo"):
        pt.capsula_criogenica()


def tanque():
    with parte("corpo"):
        pt.tanque()


# ------------------------------------------------------------------ acabamento
def sombra():
    """AO do Cycles na cor dos vértices, com a peça inteira montada."""
    s = bpy.context.scene
    s.render.engine = "CYCLES"
    s.cycles.samples = 48
    if s.world is None:
        s.world = bpy.data.worlds.new("w")
    s.world.light_settings.distance = .9
    s.render.bake.target = "VERTEX_COLORS"
    for o in PARTES:
        a = o.data.color_attributes.new("Color", "FLOAT_COLOR", "CORNER")
        o.data.color_attributes.active_color = a
        o.data.color_attributes.render_color_index = 0
        bpy.ops.object.select_all(action="DESELECT")
        o.select_set(True)
        bpy.context.view_layer.objects.active = o
        bpy.ops.object.bake(type="AO")
        for c in a.data:
            v = .42 + .58 * min(1, c.color[0] * 1.08)
            c.color = (v, v, v, 1)


def foto(destino, vista=(.62, -.75, .42)):
    s = bpy.context.scene
    w = s.world
    w.use_nodes = True
    f = next(x for x in w.node_tree.nodes if x.type == "BACKGROUND")
    f.inputs[0].default_value = (.75, .84, 1, 1)
    f.inputs[1].default_value = .8
    for r, e in (((.7, .25, .5), 3.4), ((1.2, 0, -2.2), 1.2)):
        l = bpy.data.objects.new("l", bpy.data.lights.new("l", "SUN"))
        l.data.energy, l.data.angle, l.rotation_euler = e, .15, r
        bpy.context.collection.objects.link(l)
    c = bpy.data.objects.new("c", bpy.data.cameras.new("c"))
    bpy.context.collection.objects.link(c)
    v = Vector(vista).normalized()
    giro = (-v).to_track_quat("-Z", "Y")
    inv = giro.inverted()
    pts = [inv @ (o.matrix_world @ Vector(b)) for o in PARTES for b in o.bound_box]
    lo, hi = [min(p[i] for p in pts) for i in (0, 1)], [max(p[i] for p in pts) for i in (0, 1)]
    c.data.type = "ORTHO"
    c.data.ortho_scale = max(hi[0] - lo[0], hi[1] - lo[1]) * 1.04
    c.location = giro @ Vector(((lo[0] + hi[0]) / 2, (lo[1] + hi[1]) / 2, 20))
    c.rotation_euler = giro.to_euler()
    s.camera = c
    s.cycles.samples = 72
    s.cycles.use_denoising = True
    s.render.film_transparent = True
    s.render.resolution_x = s.render.resolution_y = 460
    s.view_settings.view_transform = "Standard"
    s.render.filepath = "/tmp/foto.png"
    bpy.ops.render.render(write_still=True)
    from PIL import Image
    im = Image.open("/tmp/foto.png")
    im.crop(im.getchannel("A").getbbox()).save(destino)


PECAS = {f.__name__: f for f in (painel_fotovoltaico, motor_nuclear_termico, propulsor_hall, motor_ionico, gerador_nuclear,
                                 vela_fotonica, refinaria_isru, robo_minerador, trelica, perna, perfuratriz, tanque, foguete)}
PECAS["capsula_criogenica"] = capsula
SEM_CARTA = {"trelica", "perna", "tanque"}

if __name__ == "__main__":
    for nome in sys.argv[1:] or PECAS:
        random.seed(4)
        limpar()
        PECAS[nome]()
        sombra()
        bpy.ops.object.select_all(action="DESELECT")
        for o in PARTES:
            o.select_set(True)
        bpy.ops.export_scene.gltf(filepath=str(RAIZ / f"assets/nave/kit/{nome}.glb"), export_format="GLB", use_selection=True,
                                  export_vertex_color="ACTIVE", export_all_vertex_colors=False)
        pts = [o.matrix_world @ Vector(b) for o in PARTES for b in o.bound_box]
        print("PEÇA", nome, sum(len(o.data.polygons) for o in PARTES), [round(max(p[i] for p in pts) - min(p[i] for p in pts), 2) for i in range(3)], flush=True)
        if nome not in SEM_CARTA:
            foto(RAIZ / (f"assets/cartas/{nome}.png" if nome not in ("perfuratriz", "foguete") else f"build/{nome}.png"))
        elif nome == "perna":
            foto(RAIZ / "build/perna.png")
