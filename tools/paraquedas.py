"""Paraquedas: abertura simulada como tecido no Blender (bpy) e gravada em
formas-chave. Uso: python3 tools/paraquedas.py   (grava assets/nave/kit/paraquedas.glb)

Raio do velame aberto perto de 1; o nó das cordas fica na origem e o velame acima (+Z).
"""
import math
import random
import sys

import bpy
import numpy as np
from mathutils import Vector

from pecas_torneadas import RAIZ

GOMOS, SUB, ANEIS, CORDA, FUROS = 20, 3, 15, 5, (11, 12)   # a fenda fica entre dois anéis
SEG = GOMOS * SUB
POSES = [2, 6, 10, 14, 18, 22, 26, 30, 34, 38] + [46, 50, 55, 60, 66, 73, 81, 90]   # 10 abrindo, 8 murchando
QUADROS = POSES[-1]
L = 1.85
bpy.ops.wm.read_factory_settings(use_empty=True)
s = bpy.context.scene
s.frame_start, s.frame_end = 1, QUADROS
s.gravity = (0, 0, -1.0)

# forma cortada: calota rasa, com gomos um pouco mais largos que a corda entre as costuras
vs, fs, uv = [], [], []
R = 1.18
for i in range(ANEIS + 1):
    t = .06 + (math.radians(74) - .06) * i / ANEIS
    for k in range(SEG):
        a = math.tau * k / SEG
        vs.append((R * math.sin(t) * math.cos(a), R * math.sin(t) * math.sin(a), L + R * math.cos(t) - R * math.cos(math.radians(74))))
for i in range(ANEIS):
    if i == FUROS[0]:
        continue
    for k in range(SEG):
        j = (k + 1) % SEG
        fs.append((i * SEG + k, i * SEG + j, (i + 1) * SEG + j, (i + 1) * SEG + k))
arestas, cordas = [], []
for g in range(GOMOS):   # fitas que atravessam a fenda e cordas até o nó
    k = g * SUB
    arestas.append((FUROS[0] * SEG + k, FUROS[1] * SEG + k))
    linha = [ANEIS * SEG + k]
    a = Vector(vs[linha[0]])
    for m in range(1, CORDA + 1):
        vs.append(tuple(a.lerp(Vector((0, 0, 0)), m / CORDA)))
        arestas.append((linha[-1], len(vs) - 1))
        linha.append(len(vs) - 1)
    cordas.append(linha)
me = bpy.data.meshes.new("velame")
me.from_pydata(vs, arestas, fs)
if me.polygons[SEG * 5].normal.z < 0:
    me.flip_normals()
o = bpy.data.objects.new("velame", me)
bpy.context.collection.objects.link(o)
bpy.context.view_layer.objects.active = o
o.select_set(True)
# começa fechado, comprido e amarrotado, mas com o corte aberto como repouso
fechado = []
rnd = random.Random(3)
for i, v in enumerate(vs):
    r = math.hypot(v[0], v[1])
    k = .15 + .03 * math.sin(math.atan2(v[1], v[0]) * 7)
    alto = v[2] + (R - r) * .42 if i < (ANEIS + 1) * SEG else v[2]
    fechado.append((v[0] * k + rnd.uniform(-.004, .004), v[1] * k + rnd.uniform(-.004, .004), alto))
# o pano "cresce" do pacote até o corte: o repouso do tecido segue esta forma-chave
o.shape_key_add(name="corte")
f = o.shape_key_add(name="fechado")
f.data.foreach_set("co", np.array(fechado, "float32").ravel())
for quadro, valor in ((1, 1.0), (4, 1.0), (12, .80), (24, .28), (32, 0.0)):
    f.value = valor
    f.keyframe_insert("value", frame=quadro)
pino = o.vertex_groups.new(name="pino")
pino.add([l[-1] for l in cordas], 1.0, "REPLACE")
c = o.modifiers.new("t", "CLOTH")
q = c.settings
q.vertex_group_mass = "pino"
q.use_dynamic_mesh = True
q.quality = 12
q.mass = .05
q.air_damping = .35
q.use_pressure = True   # o ar que entra pela boca empurra o tecido para fora
q.uniform_pressure_force = 1.6
q.keyframe_insert("uniform_pressure_force", frame=4)
q.uniform_pressure_force = 9.0
q.keyframe_insert("uniform_pressure_force", frame=30)
q.keyframe_insert("uniform_pressure_force", frame=42)
q.uniform_pressure_force = 0.0
q.keyframe_insert("uniform_pressure_force", frame=48)
q.tension_stiffness = q.compression_stiffness = 28
q.shear_stiffness = 6
q.bending_stiffness = .02
q.tension_damping = q.compression_damping = 12
c.collision_settings.use_self_collision = False
c.point_cache.frame_start, c.point_cache.frame_end = 1, QUADROS
bpy.ops.object.effector_add(type="WIND", location=(0, 0, -1))
w = bpy.context.object.field
w.strength, w.flow, w.noise, w.seed = 120, .6, 6, 4
w.keyframe_insert("strength", frame=42)
w.strength = -25
w.keyframe_insert("strength", frame=50)
pose = []
for i in range(1, QUADROS + 1):
    s.frame_set(i)
    if i in POSES:
        e = o.evaluated_get(bpy.context.evaluated_depsgraph_get()).data
        p = np.array([v.co[:] for v in e.vertices])
        pose.append(p)
        print("POSE", i, "raio", round(float(np.hypot(p[ANEIS * SEG:(ANEIS + 1) * SEG, 0], p[ANEIS * SEG:(ANEIS + 1) * SEG, 1]).mean()), 3), "topo", round(float(p[:SEG, 2].mean()), 3), flush=True)

# malha final: tecido liso mais cordas com espessura, uma forma-chave por pose
def montar(p):
    out = [tuple(x) for x in p[:(ANEIS + 1) * SEG]]
    tubos = [(l[m], l[m + 1], .0045) for l in cordas for m in range(CORDA)] + [(FUROS[0] * SEG + g * SUB, FUROS[1] * SEG + g * SUB, .009) for g in range(GOMOS)]
    for a, b, r in tubos:
        a, b = Vector(p[a]), Vector(p[b])
        d = (b - a).normalized()
        x = d.cross(Vector((.3, .2, 1))).normalized()
        y = d.cross(x)
        for z in (a, b):
            for t in range(3):
                out.append(tuple(z + (x * math.cos(t * 2.094) + y * math.sin(t * 2.094)) * r))
    return out, len(tubos)
base, nt = montar(pose[-1])
n0 = (ANEIS + 1) * SEG
f2 = list(fs)
for t in range(nt):
    b = n0 + t * 6
    f2 += [(b + i, b + (i + 1) % 3, b + 3 + (i + 1) % 3, b + 3 + i) for i in range(3)]
m2 = bpy.data.meshes.new("paraquedas")
m2.from_pydata(base, [], f2)
for n_, cor in (("branco", (.86, .84, .80)), ("laranja", (.84, .22, .05)), ("corda", (.82, .83, .86))):
    ma = bpy.data.materials.new(n_)
    ma.use_nodes = True
    ma.use_backface_culling = False
    b = next(x for x in ma.node_tree.nodes if x.type == "BSDF_PRINCIPLED")
    b.inputs["Base Color"].default_value = (*cor, 1)
    b.inputs["Roughness"].default_value = .9
    m2.materials.append(ma)
nq = len(fs)
for i, p in enumerate(m2.polygons):
    p.use_smooth = i < nq
    if i >= nq:
        p.material_index = 2
    else:
        anel, k = fs[i][0] // SEG, (fs[i][0] % SEG) // SUB
        p.material_index = 1 if (k % 2 == 0) != (anel > FUROS[0]) else 0
fim = bpy.data.objects.new("paraquedas", m2)
bpy.context.collection.objects.link(fim)
fim.shape_key_add(name="Basis")
for i, p in enumerate(pose):
    k = fim.shape_key_add(name=f"p{i:02d}")
    k.data.foreach_set("co", np.array(montar(p)[0], "float32").ravel())
for x in list(bpy.data.objects):
    if x != fim:
        bpy.data.objects.remove(x)
fim.select_set(True)
bpy.ops.export_scene.gltf(filepath=str(RAIZ / "assets/nave/kit/paraquedas.glb"), export_format="GLB", use_selection=True, export_morph_normal=True)
print("FORMAS", len(pose), "pontos", len(base))
if "ver" in sys.argv:
    for i in range(len(pose)):
        for j, k in enumerate(fim.data.shape_keys.key_blocks[1:]):
            k.value = 1.0 if i == j else 0.0
        d = fim.copy()
        d.data = fim.data.copy()
        d.location = (2.5 * (i % 6), 0, -3.4 * (i // 6))
        bpy.context.collection.objects.link(d)
    fim.hide_render = True
    s.world = bpy.data.worlds.new("w")
    s.world.use_nodes = True
    s.world.node_tree.nodes["Background"].inputs[0].default_value = (.3, .35, .45, 1)
    l = bpy.data.objects.new("l", bpy.data.lights.new("l", "SUN")); l.data.energy = 3.5; l.rotation_euler = (.7, .5, 0); bpy.context.collection.objects.link(l)
    k = bpy.data.objects.new("k", bpy.data.cameras.new("k")); bpy.context.collection.objects.link(k)
    k.data.type, k.data.ortho_scale, k.location, k.rotation_euler = "ORTHO", 15.5, (6.2, -20, -1.9), (math.pi / 2 - .0, 0, 0)
    s.camera, s.render.engine, s.cycles.samples = k, "CYCLES", 16
    s.render.resolution_x, s.render.resolution_y, s.render.filepath = 1500, 960, "/tmp/shots/n.png"
    bpy.ops.render.render(write_still=True)
