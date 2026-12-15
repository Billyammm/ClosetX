"""Build dress.glb: a women's short-sleeve A-line dress. Usage: see ../SKILL.md (args: shirt.glb dress.glb).

build_crop_top_women.py fits the whole shirt to the woman mannequin. Then the cloth below the waist is drawn down into
a flared skirt, keeping its side seams, textures and finished hem. A second UV set ("Pattern", in metres) lays each
panel flat, so an all-over fabric pattern is not smeared at the sides.
"""
import os
import runpy
import sys
import tempfile

import bmesh
import bpy
import numpy as np
from mathutils import Vector
from mathutils.bvhtree import BVHTree
from mathutils.geometry import barycentric_transform

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
from check_garment import KEYS, SIZES  # noqa: E402
from fit import LINING_UV, copy_bones, export, smooth  # noqa: E402

SRC, OUT = (os.path.abspath(a) for a in sys.argv[sys.argv.index("--") + 1:])
SLEEVE = .042  # m off the shirt's sleeves, as on the crop top
WAIST_LOOP = 1.1105  # shirt loop where the skirt starts
NIP, NIP_AT, NIP_REACH = .085, 1.118, .15  # draws the waist in: share, height, reach
HEM = .62  # bottom edge at size M
LINING_FROM = 1.32  # the lining is kept above this, where the neck shows it
HEM_BAND = .94  # top loop of the shirt's finished hem; everything below it keeps its shape
FLARE = (.275, .215, .035)  # hem half width, half depth, and how far back it is centred
FOLD, FOLDS = .013, 8  # fold depth at the hem, folds around it
HIP_ROOM, BLEND = .006, .010  # extra room over the hips, and how softly the skirt leaves them
LONGER = .16  # length added by the Longer shape key from 0 to 1
SWAY = (.94, .70)  # below the first height cloth starts to follow the hem bones; at the second it only follows them
M = dict(zip(KEYS, SIZES["M"]))

# 1. Shirt with shorter sleeves, fitted to the mannequin ---------------------------------------
bpy.ops.wm.read_factory_settings(use_empty=True)
bpy.ops.import_scene.gltf(filepath=SRC)
shirt = bpy.data.objects["Shirt_Blank"]
arms = {g.index for g in shirt.vertex_groups if g.name.startswith("UpperArm")}
for v in shirt.data.vertices:
    arm = sum(g.weight for g in v.groups if g.group in arms)
    side = 1 if v.co.x > 0 else -1
    along = Vector((.188 * side, 0, -.207)).normalized()
    t = (v.co - Vector((.21 * side, 0, 1.43))).dot(along)
    move = along * SLEEVE * smooth(.05, .20, t) * smooth(.25, .85, arm)
    for k in shirt.data.shape_keys.key_blocks:
        k.data[v.index].co -= move
    v.co -= move
with tempfile.TemporaryDirectory() as folder:
    step, fitted = (os.path.join(folder, n) for n in ("step.glb", "fitted.glb"))
    export(step)
    sys.argv[sys.argv.index("--") + 1:] = [step, fitted]
    runpy.run_path(os.path.join(HERE, "build_crop_top_women.py"))

# 2. Skirt ---------------------------------------------------------------------------------------
shirt = bpy.data.objects["Shirt_Blank"]
mesh = shirt.data
bm = bmesh.new()
bm.from_mesh(mesh)
shapes, weights, uv = bm.verts.layers.shape, bm.verts.layers.deform.active, bm.loops.layers.uv.active
names = [g.name for g in shirt.vertex_groups]


def is_lining(f):
    return all((l[uv].uv - Vector(LINING_UV)).length < .02 for l in f.loops)


# One layer up to the chest: the lining is never seen there, and the file has to stay under 2 MB.
bmesh.ops.delete(bm, context="FACES", geom=[
    f for f in bm.faces if is_lining(f) and all(HEM_BAND - .001 < v.co.z < LINING_FROM and abs(v.co.x) < .17 for v in f.verts)])
loops = sorted({round(v.co.z, 3) for v in bm.verts if HEM_BAND - .002 < v.co.z < WAIST_LOOP + .001})
loops = [z for i, z in enumerate(loops) if not i or z - loops[i - 1] > .004]
for low, high in zip(loops, loops[1:]):
    part = [f for f in bm.faces if all(low - .002 < v.co.z < high + .002 for v in f.verts) and not is_lining(f)]
    part += list({e for f in part for e in f.edges}) + list({v for f in part for v in f.verts})
    bmesh.ops.bisect_plane(bm, geom=part, plane_co=(0, 0, (low + high) / 2), plane_no=(0, 0, 1))
bmesh.ops.triangulate(bm, faces=[f for f in bm.faces if len(f.verts) > 3])
bm.verts.ensure_lookup_table()

basis = np.array([v[shapes["Basis"]] for v in bm.verts])
move = {k: np.array([v[shapes[k]] for v in bm.verts]) - basis for k in KEYS}
cloth = basis + sum(M[k] * move[k] for k in KEYS)
weight = np.zeros((len(cloth), len(names)))
for v in bm.verts:
    for g, w in v[weights].items():
        weight[v.index, g] = w
outer = np.zeros(len(cloth), bool)
for f in bm.faces:
    if not is_lining(f):
        outer[[v.index for v in f.verts]] = True
arm = weight[:, [i for i, n in enumerate(names) if n.startswith(("UpperArm", "Forearm"))]].sum(1)
trunk = arm < .05

nip = 1 - NIP * np.exp(-((cloth[:, 2] - NIP_AT) / (NIP_REACH / 2)) ** 2)
middle = cloth[outer & trunk & (np.abs(basis[:, 2] - WAIST_LOOP) < .003)]
middle = (middle[:, 1].min() + middle[:, 1].max()) / 2
cloth[trunk, 0] *= nip[trunk]
cloth[trunk, 1] = middle + (cloth[trunk, 1] - middle) * nip[trunk]


def polar(p):
    return np.arctan2(p[:, 1] - middle, p[:, 0]), np.hypot(p[:, 0], p[:, 1] - middle)


turn, radius = polar(cloth)
level, rings = [], []  # size M hangs lower than the stored shape, so loops are found in that one
for z in loops:
    at = np.nonzero(outer & trunk & (np.abs(basis[:, 2] - z) < .002))[0]
    level.append(np.median(cloth[at, 2]))
    rings.append(at[np.argsort(turn[at])])
    assert len(at) == 64, f"no full loop at {z}: {len(at)}"


def around(ring, values, angle):
    """values of the ring's points, read at other angles."""
    t = turn[ring]
    return np.stack([np.interp(angle, t, c, period=2 * np.pi) for c in values[ring].reshape(len(ring), -1).T], 1)


WAIST, top = level[-1], level[0]
skirt = np.nonzero(basis[:, 2] < WAIST_LOOP - .003)[0]
z0, angle = cloth[skirt, 2], turn[skirt]
# The finished hem is 10 rows of cloth folded over each other. They share one set of columns and one offset per row,
# or they cut through each other in the skirt's folds.
column = turn[rings[0]]
folded = np.nonzero(z0 < top - .001)[0]
own = np.abs((angle[folded, None] - column + np.pi) % (2 * np.pi) - np.pi).argmin(1)
grid = folded[np.lexsort((basis[skirt[folded], 2], own))].reshape(len(column), -1)
thick = np.where(outer[skirt], 0, -.003)  # the top edge of the hem's inner flap
thick[grid] = np.median(radius[skirt[grid]] - around(rings[0], radius, angle[grid.ravel()]).reshape(grid.shape), 0)
angle[grid] = column[:, None]
drop = HEM - cloth[skirt, 2].min()
z = np.where(z0 < top, z0 + drop, WAIST + (z0 - WAIST) * (WAIST - top - drop) / (WAIST - top))
down = np.clip((WAIST - z) / (WAIST - HEM), 0, 1)
out = down ** 2 / (down + .12) * 1.12  # eases into the flare at the waist
waist_r = around(rings[-1], radius, angle)[:, 0]
wide, deep, back = FLARE
hem_r = 1 / np.hypot(np.cos(angle) / wide, np.sin(angle) / deep)
fold = FOLD * out ** 1.5 * np.cos(FOLDS * angle + .9 * np.sin(2 * angle + .6) + .5 * np.sin(angle))
r = waist_r * (1 - out) + hem_r * out
xy = np.stack([r * np.cos(angle), back * out + r * np.sin(angle)], 1)


def on_body(values):
    """Values of the fitted cloth at each skirt point's new height; its lowest loop holds below that."""
    table = np.stack([around(ring, values, angle) for ring in rings])
    spot = np.interp(z, level, np.arange(len(level)))
    low = np.minimum(spot.astype(int), len(level) - 2)
    share, i = (spot - low)[:, None], np.arange(len(skirt))
    return table[low, i] * (1 - share) + table[low + 1, i] * share


# Never closer to her than the fitted cloth was: over the seat the skirt hangs from the hips.
snug = on_body(radius[:, None])[:, 0] + HIP_ROOM * np.clip(down / .3, 0, 1)
r = np.hypot(*xy.T)
grown = snug + BLEND * np.logaddexp(0, (r - snug) / BLEND)
xy *= ((grown + fold + thick) / r)[:, None]
cloth[skirt] = np.column_stack([xy[:, 0], middle + xy[:, 1], z])

for k in ("ChestWide", "WaistWide", "SleeveWide"):
    move[k][skirt] = on_body(move[k]) * (1, 1, 0)
move["Longer"][:] = 0
move["Longer"][skirt, 2] = -LONGER * down

new = on_body(weight)
new /= new.sum(1, keepdims=True)
sway = np.array([smooth(*SWAY[::-1], h) for h in z])[:, None]
hems = np.zeros_like(new)
for name, value in (("Hem.L", np.cos(angle)), ("Hem.R", -np.cos(angle)), ("Hem.B", np.sin(angle)), ("Hem.F", -np.sin(angle))):
    hems[:, names.index(name)] = np.maximum(value, 0) ** 2
new = new * sway + hems * (1 - sway)
new[new < np.sort(new, 1)[:, -4:-3]] = 0  # glTF skins use 4 bones
new[new < .01] = 0
weight[skirt] = new / new.sum(1, keepdims=True)

base = cloth - sum(M[k] * move[k] for k in KEYS)
for v in bm.verts:
    v.co = v[shapes["Basis"]] = base[v.index]
    for k in KEYS:
        v[shapes[k]] = base[v.index] + move[k][v.index]
    v[weights].clear()
    for g in np.nonzero(weight[v.index])[0]:
        v[weights][int(g)] = weight[v.index, g]

# 3. Pattern coordinates: every panel laid flat, in metres at size M ------------------------------
pattern = bm.loops.layers.uv.new("Pattern")
bm.faces.ensure_lookup_table()
bm.faces.index_update()


def panel(f):
    if is_lining(f):
        return "lining"
    c, u = f.calc_center_median(), sum((l[uv].uv for l in f.loops), Vector((0, 0))) / 3
    if u.y > .43:
        return "back" if u.x > .5 else "front"
    if .065 < u.y < .115:
        return "hem"  # a separate strip lying on both panels
    return ("sleeve " if u.y > .19 else "cuff " if u.y > .115 else "collar ") + ("L" if c.x > 0 or u.y < .065 else "R")


part = [panel(f) for f in bm.faces]
for e in bm.edges:
    if len(e.link_faces) != 2:
        continue
    a, b = e.link_faces
    ends = [{(l.vert.index, round(l[uv].uv.x, 3), round(l[uv].uv.y, 3)) for l in f.loops if l.vert in e.verts} for f in (a, b)]
    tube = part[a.index].split()[0] in ("sleeve", "cuff", "collar")
    e.seam = part[a.index] != part[b.index] or (tube and ends[0] != ends[1])
keep = [v.co.copy() for v in bm.verts]
for v in bm.verts:  # lay the size M shape flat
    v.co = cloth[v.index]
flat = bpy.data.meshes.new("flat")
bm.to_mesh(flat)
for v, co in zip(bm.verts, keep):
    v.co = co
helper = bpy.data.objects.new("flat", flat)
bpy.context.scene.collection.objects.link(helper)
if flat.shape_keys:
    helper.shape_key_clear()
flat.uv_layers.active = flat.uv_layers["Pattern"]
bpy.ops.object.select_all(action="DESELECT")
helper.select_set(True)
bpy.context.view_layer.objects.active = helper
bpy.ops.object.mode_set(mode="EDIT")
bpy.ops.mesh.select_all(action="SELECT")
bpy.ops.uv.unwrap(method="MINIMUM_STRETCH", iterations=80, fill_holes=False, correct_aspect=False)
bpy.ops.object.mode_set(mode="OBJECT")
coords = np.empty(len(flat.loops) * 2)
flat.uv_layers["Pattern"].data.foreach_get("uv", coords)
coords = coords.reshape(-1, 2)
corner = np.array([f.loop_indices[:] for f in flat.polygons])
points = cloth[np.array([f.vertices[:] for f in flat.polygons])]
bpy.data.objects.remove(helper)
ARM = np.array((.188, 0, -.207)) / np.hypot(.188, .207)
seams = [v.index for v in bm.verts if {"front", "back"} <= {part[f.index] for f in v.link_faces} and cloth[v.index, 2] < .7]
side_seam = cloth[seams, 1].mean()
for name in sorted(set(part), key=lambda n: (n == "hem", n)):  # the hem copies the panels, so it comes last
    mine = np.array([p == name for p in part])
    loop, at = corner[mine].ravel(), points[mine].reshape(-1, 3)
    sign = -1 if name.endswith("R") else 1
    if name in ("front", "back"):
        aim = at[:, [0, 2]] * ((1, 1) if name == "front" else (-1, 1))
    elif name.startswith(("sleeve", "cuff")):  # grain along the arm, read from its outer side
        aim = np.stack([at[:, 1] * sign, -at @ (ARM * (sign, 1, 1))], 1)
    else:
        aim = at[:, [0, 2]]
    if name == "lining":
        coords[loop] = aim
        continue
    if name == "hem":  # printed as one with the panel under it
        for side in ("front", "back"):
            under = np.nonzero([p == side for p in part])[0]
            tree = BVHTree.FromPolygons(points[under].reshape(-1, 3).tolist(), np.arange(len(under) * 3).reshape(-1, 3).tolist())
            centre = points[mine].mean(1)
            for f in np.nonzero(mine)[0][(centre[:, 1] < side_seam) == (side == "front")]:
                for l, p in zip(corner[f], points[f]):
                    q, _, i, _ = tree.find_nearest(Vector(p))
                    a, b = (w[under[i]] for w in (points, coords[corner]))
                    coords[l] = barycentric_transform(q, *map(Vector, a), *(Vector((*w, 0)) for w in b))[:2]
        continue
    p = coords[loop]
    cut = p.reshape(-1, 3, 2)
    e1, e2 = cut[:, 1] - cut[:, 0], cut[:, 2] - cut[:, 0]
    solid = np.linalg.norm(np.cross(points[mine][:, 1] - points[mine][:, 0], points[mine][:, 2] - points[mine][:, 0]), axis=1)
    signed = e1[:, 0] * e2[:, 1] - e1[:, 1] * e2[:, 0]
    p = (p - p.mean(0)) * np.sqrt(solid.sum() / np.abs(signed).sum())
    if signed.sum() < 0:
        p[:, 0] *= -1
    goal = aim - aim.mean(0)
    a, b = (p * goal).sum(), (p[:, 0] * goal[:, 1] - p[:, 1] * goal[:, 0]).sum()
    c, s = np.array((a, b)) / np.hypot(a, b)
    coords[loop] = p @ np.array(((c, s), (-s, c))) + aim.mean(0)
    # How far the cloth stretches the pattern: 1 is true to scale.
    p = coords[corner[mine]]
    e = np.stack([points[mine][:, 1] - points[mine][:, 0], points[mine][:, 2] - points[mine][:, 0]], 2)
    d = np.stack([p[:, 1] - p[:, 0], p[:, 2] - p[:, 0]], 2)
    ok = np.abs(np.linalg.det(d)) > 1e-9
    scale = np.linalg.svd(e[ok] @ np.linalg.inv(d[ok]), compute_uv=False)
    order = np.sort(scale.ravel())
    print(f"PATTERN {name:9} faces {mine.sum():5}  flipped or flat {(~ok).sum()}  stretch 2%..98%: "
          f"{order[int(.02 * len(order))]:.2f}..{order[int(.98 * len(order))]:.2f}")
i = 0
for f in bm.faces:
    for l in f.loops:
        l[pattern].uv = coords[i]
        i += 1
for e in bm.edges:
    e.seam = False
for f in bm.faces:
    f.smooth = True
bm.to_mesh(mesh)
bm.free()
mesh.uv_layers.active_index = 0
mesh.uv_layers[0].active_render = True

export(OUT)
copy_bones(OUT)
for size, values in SIZES.items():
    shown = base + sum(v * move[k] for k, v in zip(KEYS, values))
    length = shown[trunk & (shown[:, 2] > 1.4), 2].max() - shown[:, 2].min()

    def girth(z):
        at = np.nonzero(outer & trunk & (np.abs(cloth[:, 2] - z) < .012))[0]
        rows = at[np.abs(cloth[at, 2] - cloth[at[np.abs(cloth[at, 2] - z).argmin()], 2]) < .002]
        p = shown[rows[np.argsort(polar(cloth[rows])[0])], :2]
        return np.linalg.norm(p - np.roll(p, 1, 0), axis=1).sum() * 100
    print(f"SIZE {size:2} hem height {shown[:, 2].min():.3f}  collar to hem {length * 100:.0f} cm  "
          + "  ".join(f"{n} {girth(h):.0f}" for n, h in (("waist", WAIST), ("hips", .86), ("hem", .668))))
print("BUILT", OUT, len(cloth), "points,", os.path.getsize(OUT), "bytes")
