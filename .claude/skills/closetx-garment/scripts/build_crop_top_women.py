"""Build crop_top_women.glb: the short shirt from build_crop_top.py, shrunk onto the woman mannequin.
Usage: see ../SKILL.md (args: crop_top_step.glb output.glb)."""
import os
import sys

import bmesh
import bpy
import numpy as np
from mathutils import Vector
from mathutils.bvhtree import BVHTree
from mathutils.geometry import convex_hull_2d
from mathutils.kdtree import KDTree

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from check_garment import KEYS, ROOT, SIZES  # noqa: E402
from fit import WELD, clear_skin, copy_bones, export  # noqa: E402

SRC, OUT = sys.argv[sys.argv.index("--") + 1:]
MANNEQUIN = os.path.join(ROOT, "blender", "woman_mannequin.glb")
TARGET = {"bust": (1.284, 100), "waist": (1.124, 88)}  # height m, size M outside girth cm
M = dict(zip(KEYS, SIZES["M"]))
ARM_HEAD = np.array((.21, 0, 1.43))
ARM_WAY = np.array((.188, 0, -.207)) / np.hypot(.188, .207)


def ease(a, b, x):
    t = np.clip((np.asarray(x, float) - a) / (b - a), 0, 1)
    return t * t * (3 - 2 * t)


def shapes(o):
    """Shape with every key at 0, and each key's movement."""
    def points(k):
        return np.array([p.co for p in k.data])
    blocks = o.data.shape_keys.key_blocks
    base = points(blocks["Basis"])
    return base, {k.name: points(k) - base for k in blocks if k.name != "Basis"}


def weld(o):
    bpy.context.view_layer.objects.active = o
    if o.data.has_custom_normals:
        bpy.ops.mesh.customdata_custom_splitnormals_clear()
    bm = bmesh.new()
    bm.from_mesh(o.data)
    bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=WELD)
    for f in bm.faces:
        f.smooth = True
    bm.to_mesh(o.data)
    bm.free()


def girth(points, faces, z):
    tri = points[faces]
    a, b = tri.reshape(-1, 3), np.roll(tri, -1, 1).reshape(-1, 3)
    hit = ((a[:, 2] - z) * (b[:, 2] - z) < 0) & (np.abs(a[:, 0]) < .19)
    a, b = a[hit], b[hit]
    ring = (a + (b - a) * ((z - a[:, 2]) / (b[:, 2] - a[:, 2]))[:, None])[:, :2]
    ring = np.unique(ring.round(5), axis=0)  # the hull fails on repeated points
    ring = ring[convex_hull_2d([tuple(p) for p in ring])]
    return np.linalg.norm(ring - np.roll(ring, 1, 0), axis=1).sum() * 100


# 1. Put the mannequin in the crop top's place for the body ------------------------------------
bpy.ops.wm.read_factory_settings(use_empty=True)
bpy.ops.import_scene.gltf(filepath=SRC)
shirt, rig = bpy.data.objects["Shirt_Blank"], bpy.data.objects["ShirtRig"]
bpy.data.objects.remove(bpy.data.objects["Body_Occluder"])
bpy.ops.import_scene.gltf(filepath=MANNEQUIN)
body = bpy.data.objects["Woman_Mannequin"]
second = body.parent
body.parent = rig
for modifier in body.modifiers:
    modifier.object = rig
bpy.data.objects.remove(second)
body.name = body.data.name = "Body_Occluder"
weld(shirt)
weld(body)

cloth_base, cloth_move = shapes(shirt)
body_base, body_move = shapes(body)
cloth = cloth_base + sum(M[k] * v for k, v in cloth_move.items())
skin = body_base + sum(M[k] * v for k, v in body_move.items())
body_faces = [tuple(f.vertices) for f in body.data.polygons]
tree = BVHTree.FromPolygons(skin.tolist(), body_faces)
shirt.data.calc_loop_triangles()
faces = np.array([t.vertices for t in shirt.data.loop_triangles])

# Links along the cloth, and between its two layers so they always move together.
links = [tuple(e.vertices) for e in shirt.data.edges]
near = KDTree(len(cloth))
for i, p in enumerate(cloth):
    near.insert(p, i)
near.balance()
links += [(i, j) for i, p in enumerate(cloth) for _, j, d in near.find_range(p, .005) if j > i]
links = np.array(sorted(set(map(tuple, map(sorted, links)))))
degree = np.bincount(links.ravel(), minlength=len(cloth))[:, None]


def spread(field, rounds):
    for _ in range(rounds):
        total = np.zeros_like(field)
        np.add.at(total, links[:, 0], field[links[:, 1]])
        np.add.at(total, links[:, 1], field[links[:, 0]])
        field = .5 * (field + total / degree)
    return field


def to_skin(points):
    """Signed distance to the skin, outward direction, and the nearest face and point."""
    gap, way, where = np.empty(len(points)), np.empty((len(points), 3)), []
    for i, p in enumerate(points):
        q, normal, face, d = tree.find_nearest(Vector(p))
        outside = (Vector(p) - q).dot(normal) >= 0
        gap[i] = d if outside else -d
        way[i] = (Vector(p) - q) / d * (1 if outside else -1) if d > .002 else normal
        where.append((face, np.array(q)))
    return gap, way, where


# 2. Shrink size M onto her ---------------------------------------------------------------------
gap, _, _ = to_skin(cloth)
layer = np.empty(len(cloth))  # how far each point sits inside the outer layer, kept as it is
for i, p in enumerate(cloth):
    layer[i] = max(0, max(gap[j] for _, j, _ in near.find_range(p, .006)) - gap[i])
side = np.sign(cloth[:, 0])
along = (np.abs(cloth[:, 0]) - ARM_HEAD[0]) * ARM_WAY[0] + (cloth[:, 2] - ARM_HEAD[2]) * ARM_WAY[2]
names = [g.name for g in shirt.vertex_groups]
arm_groups = {i for i, n in enumerate(names) if n.split(".")[0] in ("UpperArm", "Forearm", "Hand")}
is_sleeve = np.array([sum(g.weight for g in v.groups if g.group in arm_groups) for v in shirt.data.vertices])
is_sleeve = spread(ease(.3, .8, is_sleeve)[:, None], 4)[:, 0]
ease_at = {"bust": .0127, "waist": .0223}


def wanted(points):
    z = points[:, 2]
    trunk = np.interp(z, [TARGET["waist"][0], TARGET["bust"][0], 1.36, 1.43, 1.48],
                      [ease_at["waist"], ease_at["bust"], .013, .011, .009])
    sleeve = np.interp(along, [0, .08, .22], [.011, .013, .016])
    return trunk * (1 - is_sleeve) + sleeve * is_sleeve


start = cloth.copy()
collar = np.hypot(start[:, 0], start[:, 1] - .01)
collar = (1 - ease(.105, .150, collar)) * ease(1.40, 1.44, start[:, 2])
cuffs = [ease(.14, .18, along) * is_sleeve * (side == s) for s in (1, -1)]
for attempt in range(4):
    cloth = start.copy()
    for _ in range(60):
        gap, way, _ = to_skin(cloth)
        push = (wanted(cloth) - layer - gap)[:, None] * way
        push[:, 2] *= ease(1.26, 1.38, cloth[:, 2])  # the hem stays level
        push *= np.minimum(1, .006 / np.maximum(np.linalg.norm(push, axis=1), 1e-9))[:, None]
        cloth += .5 * spread(push, 14)
    moved = spread(cloth - start, 6)  # both layers move alike, or the hem folds touch
    frame = np.column_stack([np.ones(len(start)), spread(start, 8)])  # layers share it, so folds keep their thickness
    for part in (collar, *cuffs):  # the rib and the cuffs each move as one piece
        rigid = frame @ np.linalg.lstsq(frame[part > .99], moved[part > .99], rcond=None)[0]
        moved += part[:, None] * (rigid - moved)
    cloth = start + moved
    now = {k: girth(cloth, faces, z) for k, (z, _) in TARGET.items()}
    print("SIZE pass", attempt, {k: round(float(v), 1) for k, v in now.items()})
    for k, (_, goal) in TARGET.items():
        ease_at[k] += (goal - now[k]) / 100 / (2 * np.pi)

# 3. Follow her body: same growth and same weights as the skin under each point ----------------
_, _, where = to_skin(cloth)
table = np.zeros((len(skin), len(names)))
index = {n: i for i, n in enumerate(names)}
for v in body.data.vertices:
    for g in v.groups:
        table[v.index, index[body.vertex_groups[g.group].name]] = g.weight
move = {k: np.zeros_like(cloth) for k in body_move}
weights = np.zeros((len(cloth), len(names)))
for i, (face, q) in enumerate(where):
    corner = list(body_faces[face])
    share = 1 / (np.linalg.norm(skin[corner] - q, axis=1) + 1e-4)
    share /= share.sum()
    for k in move:
        move[k][i] = share @ body_move[k][corner]
    weights[i] = share @ table[corner]
move = {k: spread(v, 6) for k, v in move.items()}
move["Longer"] = cloth_move["Longer"]
weights = spread(weights, 1)  # more than 3 opens the armpits when the arms hang down
weights[weights < np.sort(weights, 1)[:, -4:-3]] = 0  # glTF skins use 4 bones
weights[weights < .01] = 0
weights /= weights.sum(1, keepdims=True)

base = cloth - sum(M[k] * v for k, v in move.items())
for name, shape in (("Basis", base), *((k, base + v) for k, v in move.items())):
    shirt.data.shape_keys.key_blocks[name].data.foreach_set("co", shape.ravel())
shirt.data.vertices.foreach_set("co", base.ravel())
for g in shirt.vertex_groups:
    g.remove(range(len(cloth)))
    for i in np.nonzero(weights[:, g.index])[0]:
        g.add([int(i)], weights[i, g.index], "REPLACE")
for o in (shirt, body):
    for k in o.data.shape_keys.key_blocks:
        k.value = 0
shirt.data.update()
clear_skin(shirt, 1.15)
base, move = shapes(shirt)
for size, values in SIZES.items():
    shown = base + sum(v * move[k] for k, v in zip(KEYS, values))
    print("SIZE", size, {k: round(float(girth(shown, faces, z)), 1) for k, (z, _) in TARGET.items()})
body.data.uv_layers.remove(body.data.uv_layers[0])  # invisible in the app
export(OUT)
copy_bones(OUT)
print("BUILT", OUT, len(cloth), "points,", os.path.getsize(OUT), "bytes")
