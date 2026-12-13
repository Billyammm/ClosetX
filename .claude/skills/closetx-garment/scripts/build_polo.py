"""Build polo.glb or button_down_polo.glb from the garment template.
Usage: see ../SKILL.md (args: template.blend polo.glb, or button_down_polo.glb).

The shirt's collar and cuff ribs are separate pieces. They are swapped for a fold-down collar, ribbed cuffs and a
placket with three buttons, or one that runs to the hem with the top button undone. Each new point takes the weights
and size changes of the cloth under it.
"""
import math
import os
import sys

import bmesh
import bpy
import numpy as np
from mathutils import Vector
from mathutils.bvhtree import BVHTree
from mathutils.geometry import barycentric_transform

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from fit import LINING_PATCH, LINING_UV, WELD, clear_skin, copy_bones, export, smooth  # noqa: E402

SRC, OUT = (os.path.abspath(a) for a in sys.argv[sys.argv.index("--") + 1:])
FULL = {"polo.glb": False, "button_down_polo.glb": True}[os.path.basename(OUT)]  # buttons to the hem
THICK = .0022
UP = np.array([0, 0, 1.0])
# Collar leaf edge from the front point to the centre back, as (share of the half collar, x, y, z).
LEAF = np.array([(0, .047, -.119, 1.406), (.18, .083, -.098, 1.434), (.40, .112, -.048, 1.468),
                 (.60, .109, .014, 1.487), (.80, .072, .071, 1.497), (1, 0, .0935, 1.500)])
COLUMNS = 97
PLACKET = {"half": .016, "top": 1.4475, "bottom": .8975 if FULL else 1.306}
BUTTONS = [(0, z) for z in (np.linspace(1.372, .955, 6) if FULL else (1.4535, 1.404, 1.354))]
SIDES = 16 if FULL else 20  # of a button; seven round ones would pass 2 MB
OPEN = (1.386, 1.448, .027)  # button-down: V neck from, to (heights) and half its width at the top
if FULL:
    LEAF[:2] = (0, .066, -.1145, 1.402), (.18, .096, -.091, 1.434)
    BUTTONS.append((-.0245, 1.424))  # the undone one, on the wearer's right
SLIM, CUFF = .05, (.206, .2385)  # sleeve taper at the cuff; cuff from and to, metres along the sleeve
# Where each new part sits in the textures: u0, v0, u1, v1. Both collar halves share one strip, and so do the
# cuffs: ribs need 12 pixels each, or JPEG bends them.
CHART = {"collar": (.02, .010, .98, .062), "cuff": (.02, .118, .98, .160),
         "placket": (.4755, .205 if FULL else .50, .5245, .89 if FULL else .73), "button": (.47, .905, .53, .965)}

bpy.ops.wm.open_mainfile(filepath=SRC)
shirt = bpy.data.objects["Shirt_Blank"]
mesh = shirt.data
bpy.context.view_layer.objects.active = shirt
if mesh.has_custom_normals:
    bpy.ops.mesh.customdata_custom_splitnormals_clear()
bm = bmesh.new()
bm.from_mesh(mesh)
bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=WELD)
shapes = bm.verts.layers.shape
keys = [k for k in shapes.keys() if k != "Basis"]
weights = bm.verts.layers.deform.active
uv = bm.loops.layers.uv.active


def island(v):
    found, todo = {v}, [v]
    while todo:
        for e in todo.pop().link_edges:
            for other in e.verts:
                if other not in found:
                    found.add(other)
                    todo.append(other)
    return found


def rib_row(v):
    """Points of the collar rib on one texture row, starting at the centre front."""
    found = {c.vert for f in bm.faces for c in f.loops if abs(c[uv].uv.y - v) < .002}
    ring = np.array(sorted((tuple(p.co) for p in found), key=lambda c: math.atan2(c[0], -c[1]) % math.tau))
    assert len(ring) == 64
    ring[0] = ring[0] * (0, 1, 1)
    return np.vstack([ring, ring[:1]])


rim, rib_top, rim_inside = rib_row(.02), rib_row(.04), rib_row(.06)
bm.verts.ensure_lookup_table()
rest, old_ribs = set(bm.verts), []
while rest:
    part = island(next(iter(rest)))
    rest -= part
    if len(part) < 1000 and max(v.co.z for v in part) > 1.0:  # keep the body and the hem band
        old_ribs += part


def sleeve(side):
    return np.array((.21 * side, 0, 1.43)), np.array((.188 * side, 0, -.207)) / math.hypot(.188, .207)


# Slimmer sleeve ends ------------------------------------------------------------------------------
arm = [g.index for g in shirt.vertex_groups if g.name.startswith(("UpperArm", "Forearm"))]
for v in bm.verts:
    share = sum(v[weights].get(i, 0) for i in arm)
    if share > .5:
        head, way = sleeve(1 if v.co.x > 0 else -1)
        p = np.array(v.co)
        t = (p - head) @ way
        middle = head + way * t
        v.co = middle + (p - middle) * (1 - SLIM * smooth(.15, .21, t))

# What the new parts follow and rest on ------------------------------------------------------------
deltas = {v: {k: v[shapes[k]] - v[shapes["Basis"]] for k in keys} for v in bm.verts}
under_co = [v.co.copy() for v in bm.verts]
bm.verts.index_update()
under_faces = [[v.index for v in f.verts] for f in bm.faces]
under_weights = [dict(v[weights].items()) for v in bm.verts]
under_delta = [deltas[v] for v in bm.verts]
under = BVHTree.FromPolygons(under_co, under_faces)
bmesh.ops.delete(bm, context="VERTS", geom=old_ribs)
bm.verts.index_update()
plain = shirt.copy()  # the body alone, to bake only the shadows the new parts add
plain.data = mesh.copy()
bpy.context.scene.collection.objects.link(plain)
plain.shape_key_clear()
bm.to_mesh(plain.data)
new_faces = []
# Outer layer only: the lining is 2.5 mm behind it and faces the other way.
outer = [f for f in bm.faces if any((c[uv].uv - Vector(LINING_UV)).length > .02 for c in f.loops)]
lining = set(bm.verts) - {v for f in outer for v in f.verts}
cloth = BVHTree.FromPolygons([v.co for v in bm.verts], [[v.index for v in f.verts] for f in outer])


def follow(v, p):
    """Give v the weights and size changes of the original shirt nearest to p."""
    near, _, face, _ = under.find_nearest(Vector(p))
    corner = under_faces[face]
    a, b, c = (under_co[i] for i in corner)
    share = barycentric_transform(near, a, b, c, *(Vector(row) for row in np.eye(3)))
    mixed = {}
    for i, s in zip(corner, share):
        for g, w in under_weights[i].items():
            mixed[g] = mixed.get(g, 0) + w * s
    best = sorted(mixed.items(), key=lambda item: -item[1])[:4]
    total = sum(w for _, w in best)
    for g, w in best:
        v[weights][g] = w / total
    deltas[v] = {k: sum((under_delta[i][k] * s for i, s in zip(corner, share)), Vector()) for k in keys}


# In shirt.glb one lining point comes through the shoulder when the arms lift: its weights differ from the cloth's.
for v in lining:
    if v.co.z > 1.3:
        near = cloth.find_nearest(v.co)[0]
        v[weights].clear()
        mine = deltas[v]
        follow(v, near)
        deltas[v] = mine


def add(points, coords, loop=False, at=None):
    """Add a grid of points (columns x rows) and return them; `at` makes the grid follow one spot."""
    grid = [[bm.verts.new(p) for p in column] for column in points]
    for i, column in enumerate(grid):
        for j, v in enumerate(column):
            follow(v, points[i][j] if at is None else at)
    count = len(grid)
    for i in range(count if loop else count - 1):
        for j in range(len(grid[0]) - 1):
            a, b = grid[i], grid[(i + 1) % count]
            face(a[j], b[j], b[j + 1], a[j + 1],
                 coords=(coords[i][j], coords[i + 1][j], coords[i + 1][j + 1], coords[i][j + 1]))
    return grid


def face(*corners, coords):
    f = bm.faces.new(corners)
    new_faces.append(f)
    for c, place in zip(f.loops, coords):
        c[uv].uv = place


def plain_cloth(a, b):
    return Vector(LINING_UV) + Vector((a - .5, b - .5)) * LINING_PATCH


def chart(name, a, b):
    """Texture position of a, b (0 to 1) inside a part's box."""
    u0, v0, u1, v1 = CHART[name]
    return Vector((u0 + (u1 - u0) * a, v0 + (v1 - v0) * b))


def lift(sheet, gaps):
    """Move a columns x rows sheet out to at least gaps from the cloth, as one smooth surface."""
    for _ in range(5):
        push = np.zeros_like(sheet)
        for at in np.ndindex(sheet.shape[:2]):
            near, normal, _, _ = cloth.find_nearest(Vector(sheet[at]))
            push[at] = np.array(normal) * max(0, gaps[at] - (Vector(sheet[at]) - near).dot(normal))
        for _ in range(6):  # neighbours come along, so no dents or ripples
            wide = np.pad(push, ((1, 1), (1, 1), (0, 0)), "edge")
            soft = .4 * push + .2 * (wide[:-2, 1:-1] + wide[2:, 1:-1]) + .1 * (wide[1:-1, :-2] + wide[1:-1, 2:])
            bigger = np.linalg.norm(soft, axis=2) > np.linalg.norm(push, axis=2)
            push[bigger] = soft[bigger]
        sheet = sheet + push
    start = sheet[:, 0].copy()
    for _ in range(4):  # the cloth's own facets would show as a ragged collar edge
        sheet[1:-1] = .5 * sheet[1:-1] + .25 * (sheet[:-2] + sheet[2:])
    sheet[:, 0] = start
    return sheet


def v_neck(z):
    """Half the width of the V at height z."""
    return max(0, z - OPEN[0]) / (OPEN[1] - OPEN[0]) * OPEN[2]


def front(x, z):
    return cloth.ray_cast(Vector((x, -1, min(max(z, .902), 1.4455))), Vector((0, 1, 0)))[0].y


if FULL:  # slide the front neckline down the chest into a V; the cloth below closes up
    low, wide = 1.30, OPEN[2] + .003  # a little wider than the V: the placket hides the cut edge
    curve = rim[np.argsort(rim[:, 0])]
    curve = curve[curve[:, 1] < -.05]
    hidden = [v for v in lining if v.co.y < -.05 and abs(v.co.x) < .036 and v.co.z > 1.425]
    bmesh.ops.delete(bm, context="VERTS", geom=hidden)  # the lining's edge would fold over itself there
    for v in bm.verts:
        x, y, z = v.co
        if y > -.05 or z < low or abs(x) > wide:
            continue
        neck = np.interp(x, curve[:, 0], curve[:, 2])
        column = abs(x) * (1 - 1.3 * max(0, OPEN[1] - z))  # its x at the neckline, so a column moves as one
        deep = OPEN[0] + column / wide * (OPEN[1] - OPEN[0])
        new = low + (z - low) * min(1, (deep - low) / (neck - low))
        v.co = (x, y + front(x, new) - front(x, z), new)
        v[weights].clear()
        follow(v, v.co)

# Collar -------------------------------------------------------------------------------------------
def along(ring, s):
    step = np.r_[0, np.cumsum(np.linalg.norm(np.diff(rim, axis=0), axis=1))]
    return np.array([np.interp(s * step[-1], step, ring[:, k]) for k in range(3)])


def leaf_edge(half, side):
    x = LEAF[:, 0]
    slope = np.gradient(LEAF[:, 1:], x, axis=0)
    slope[-1] = (slope[-1][0], 0, 0)  # level across the centre back
    i = min(np.searchsorted(x, half, "right") - 1, len(x) - 2)
    h = x[i + 1] - x[i]
    t = (half - x[i]) / h
    p = ((2 * t**3 - 3 * t**2 + 1) * LEAF[i, 1:] + (t**3 - 2 * t**2 + t) * h * slope[i]
         + (3 * t**2 - 2 * t**3) * LEAF[i + 1, 1:] + (t**3 - t**2) * h * slope[i + 1])
    return p * (side, 1, 1)


PLAIN = [plain_cloth(a, b) for a, b in ((0, 0), (1, 0), (1, 1), (0, 1))]
DROPS = (.08, .2, .35, .5, .65, .8, .92, .98, 1)
outside, inside, gaps = [], [], []
start = 0
if FULL:
    start = next(s for s in np.linspace(0, .2, 401) if along(rim, s)[0] >= OPEN[2])
for i in range(COLUMNS):
    s = .0012 + .9976 * i / (COLUMNS - 1)
    s = start + (1 - 2 * start) * s
    half = (1 - abs(1 - 2 * s) - 2 * start) / (1 - 2 * start)
    out = along(rim, min(1, s + .004)) - along(rim, max(0, s - .004))
    out = np.array((out[1], -out[0], 0)) / math.hypot(out[0], out[1])
    if half < .02 and not FULL:
        out = np.array((0, -1.0, 0))
    fold = along(rib_top, s) + UP * (.002 + .010 * smooth(0, 1, half)) + out * .0012
    low_in, low_out = along(rim_inside, s) - UP * .002, along(rim, s) - UP * .001
    a = [low_in + (fold - low_in) * t for t in (0, .35, .7, 1)]
    b = [low_out + (fold + out * THICK - low_out) * t for t in (0, .35, .7, 1)]
    a += [fold + out * x + UP * z for x, z in ((.0010, .0022), (.0034, .0034), (.0058, .0020))]
    b += [fold + out * x + UP * z for x, z in ((.0028, .0003), (.0034, .0008), (.0040, .0003))]
    near, normal, _, _ = cloth.find_nearest(Vector(leaf_edge(half, 1 if s <= .5 else -1)))
    edge = np.array(near + normal * (.003 + THICK))
    for t in DROPS:
        line = fold + out * .0058 + (edge - fold - out * .0058) * t + out * .003 * math.sin(math.pi * t)
        a.append(line)
    outside.append(a)
    inside.append(b)
    over = .0026 if FULL else .0012  # the front points clear the placket
    gaps.append([.0028 + over * (1 - smooth(0, .25, half))] * len(DROPS))
outside, gaps, leaf = np.array(outside), np.array(gaps), -len(DROPS)
outside[:, leaf:] = lift(outside[:, leaf:], gaps + THICK)
across = np.gradient(outside, axis=0)
down = np.gradient(outside, axis=1)
facing = np.cross(down, across)[:, leaf:]
facing /= np.linalg.norm(facing, axis=2, keepdims=True)
inside = np.concatenate([inside, outside[:, leaf:] - facing * THICK], 1)
outside[:, -1] -= facing[:, -1] * THICK * .4  # rounder edge
rows = np.r_[0, np.cumsum(np.linalg.norm(np.diff(outside, axis=1), axis=2).mean(0))]
rows /= rows[-1]
coords = [[chart("collar", 1 - abs(1 - 2 * i / (COLUMNS - 1)), 1 - r) for r in rows] for i in range(COLUMNS)]
top = add(outside[:, ::-1], [c[::-1] for c in coords])
low = add(inside, [[plain_cloth(i / COLUMNS, j / len(rows)) for j in range(len(rows))] for i in range(COLUMNS)])
top = [c[::-1] for c in top]
for i in range(COLUMNS - 1):
    for j in (0, -1):
        ring = (top[i][j], top[i + 1][j], low[i + 1][j], low[i][j])
        face(*(ring if j else ring[::-1]), coords=PLAIN)
for i, turn in ((0, -1), (-1, 1)):
    for j in range(0 if FULL else 6, len(rows) - 1):  # a buttoned stand's ends touch, so they need no caps
        face(*(top[i][j], top[i][j + 1], low[i][j + 1], low[i][j])[::turn], coords=PLAIN)

# A strip inside the stand closes the slit where its two ends meet.
middle = (outside[:, :4] + inside[:, :4]) / 2
middle[:, 3] = .2 * middle[:, 2] + .8 * middle[:, 3]
if not FULL:
    add([middle[i] for i in (2, 0, -1, -3)], [[plain_cloth(i / 9, j / 9) for j in range(4)] for i in range(4)])

# The shoulder's weights change in steps; blend them along the collar so its edge stays smooth when arms lift.
for part in (top, low):
    table = np.zeros((COLUMNS, len(rows), len(shirt.vertex_groups)))
    for (i, j) in np.ndindex(table.shape[:2]):
        for g, share in part[i][j][weights].items():
            table[i, j, g] = share
    for _ in range(10):
        table[1:-1] = .5 * table[1:-1] + .25 * (table[:-2] + table[2:])
    for (i, j) in np.ndindex(table.shape[:2]):
        v, best = part[i][j], np.argsort(table[i, j])[-4:]
        v[weights].clear()
        for g in best:
            if table[i, j, g] > 0:
                v[weights][int(g)] = table[i, j, g] / table[i, j, best].sum()

# Placket ------------------------------------------------------------------------------------------
w, high, bottom = PLACKET["half"], PLACKET["top"], PLACKET["bottom"]
ACROSS = [(-1, -.0020), (-.985, .0009), (-.94, .0015), (-.5, .0016), (0, .0016), (.5, .0016), (.94, .0015),
          (.985, .0009), (1, -.0020)]
DOWN = [(0, -.0020), (.0004, .0009), (.0012, .0015)] + \
    [(d, .0016) for d in np.linspace(.006, high - bottom - .003, 22)] + [(high - bottom, .0016)]
if FULL:
    levels = (*np.linspace(bottom + .006, OPEN[0], 46), *np.linspace(1.392, high, 8))
    DOWN = DOWN[:3] + [(z - bottom, .0016) for z in levels]


def placket_side(columns, side=0):
    """One sheet of the placket. Above the V's point, side (1 or -1) moves it out along the V."""
    grid, coords = [], []
    for x, hx in columns:
        spots = [(x * w + side * v_neck(bottom + d), bottom + d) for d, _ in DOWN]
        at = [front(*spot) for spot in spots]
        if FULL:  # lie flat over the step of the hem band instead of following it
            for j, (d, _) in enumerate(DOWN):
                at[j] -= max(0, at[j] - at[3]) * smooth(.10, .03, d)
        column = [(px, y - min(hx, hz) - .0006, z) for (px, z), y, (_, hz) in zip(spots, at, DOWN)]
        mark = [chart("placket", (x + 1) / 2, d / (high - bottom)) for d, _ in DOWN]
        back = column[-1]
        grid.append(column + [(back[0], back[1] + .004, back[2] + .0004)])
        coords.append(mark + [chart("placket", (x + 1) / 2, 1.01)])
    return add(grid, coords)


if FULL:
    left, right = placket_side(ACROSS[4:], 1), placket_side(ACROSS[:5], -1)
    split = next(j for j, (d, _) in enumerate(DOWN) if bottom + d > OPEN[0] + 1e-6)
    for edge, side in ((left[0], 1), (right[-1], -1)):  # turn the V's edges in, over the cut cloth
        edge = [np.array(v.co) for v in edge[split - 1:]]
        turned = [edge, [p + (side * .0004, .0022, 0) for p in edge], [p + (side * .0010, .0046, 0) for p in edge]]
        add(turned, [[chart("placket", .5 + side * (.01 + .02 * i), .9 + .1 * j / len(edge)) for j in range(len(edge))]
                     for i in range(3)])
    bmesh.ops.remove_doubles(bm, verts=left[0] + right[-1], dist=1e-6)
    new_faces = [f for f in new_faces if f.is_valid]
else:
    placket_side(ACROSS)

# Cuffs --------------------------------------------------------------------------------------------
start, end = CUFF
PROFILE = [(start - .0012, -.0012), (start, .0010), (start + .0012, .0019), (start + .006, .0021), (start + .012, .0021),
           (start + .018, .0021), (end - .004, .0019), (end - .0012, .0013), (end, -.0002), (end - .0002, -.0022),
           (end - .003, -.0036), (end - .010, -.0040), (end - .017, -.0040)]
AROUND = 48
for side in (1, -1):
    head, way = sleeve(side)
    flat = np.cross(way, (0, 1, 0))
    outs, size, coords = [], [], []
    run = np.r_[0, np.cumsum(np.linalg.norm(np.diff(PROFILE, axis=0), axis=1))]
    run /= run[-1]
    for i in range(AROUND + 1):
        a = math.tau * i / AROUND * side
        out = np.array((0, 1, 0)) * math.cos(a) + flat * math.sin(a)
        outs.append(out)
        size.append([np.linalg.norm(np.array(cloth.ray_cast(Vector(m + out * .2), Vector(-out))[0]) - m)
                     for m in (head + way * t for t in (start, .222))])
        coords.append([chart("cuff", i / AROUND, 1 - r) for r in run])
    size = np.array(size[:-1])
    for _ in range(4):
        size = .5 * size + .25 * (np.roll(size, 1, 0) + np.roll(size, -1, 0))
    add([[head + way * t + out * (np.interp(t, (start, .222), r) + lift_by) for t, lift_by in PROFILE]
         for out, r in zip(outs, size)], coords, loop=True)

# Buttons ------------------------------------------------------------------------------------------
bm.normal_update()
bm.faces.ensure_lookup_table()
dressed = BVHTree.FromBMesh(bm)
DISC = [(.0054, -.0012), (.0056, .0008), (.0053, .0016), (.0046, .0021), (.0039, .0019), (.0033, .0012), (.0012, .0012)]
for x, z in BUTTONS:
    hit = dressed.ray_cast(Vector((x + .0035, -1, z)), Vector((0, 1, 0)))
    centre = Vector((x, hit[0].y, z))
    out = Vector((0, hit[1].y, hit[1].z)).normalized()
    across, high_way = Vector((1, 0, 0)), out.cross(Vector((1, 0, 0)))
    high_way *= 1 if high_way.z > 0 else -1
    grid, coords = [], []
    for i in range(SIDES + 1):
        a = math.tau * i / SIDES
        ring = across * math.cos(a) + high_way * math.sin(a)
        grid.append([centre + ring * r + out * h for r, h in DISC])
        coords.append([chart("button", .5 + .5 * math.cos(a) * r / .0056 * .95, .5 + .5 * math.sin(a) * r / .0056 * .95)
                       for r, _ in DISC])
    ring = add(grid[:-1], coords, loop=True, at=centre)
    face(*(c[-1] for c in ring), coords=[c[-1] for c in coords[:-1]])

bmesh.ops.recalc_face_normals(bm, faces=new_faces)
for v in bm.verts:
    v[shapes["Basis"]] = v.co
    for k in keys:
        v[shapes[k]] = v.co + deltas[v][k]
bmesh.ops.triangulate(bm, faces=new_faces)
for f in bm.faces:
    f.smooth = True
bm.to_mesh(mesh)
bm.free()


# Textures -----------------------------------------------------------------------------------------
def pixels(image):
    flat = np.empty(image.size[0] * image.size[1] * 4, np.float32)
    image.pixels.foreach_get(flat)
    return flat.reshape(image.size[1], image.size[0], 4)


def box(name, size, pad=0):
    """Pixel slice of a chart and the position of each pixel in it, 0 to 1."""
    u0, v0, u1, v1 = CHART[name]
    y = np.arange(int(v0 * size) - pad, math.ceil(v1 * size) + pad)
    x = np.arange(int(u0 * size) - pad, math.ceil(u1 * size) + pad)
    a, b = np.meshgrid(((x + .5) / size - u0) / (u1 - u0), ((y + .5) / size - v0) / (v1 - v0))
    return (slice(y[0], y[-1] + 1), slice(x[0], x[-1] + 1)), a, b


def groove(d, width):
    return np.exp(-(d / width) ** 2)


def ribs(a, count):
    return 1.5 * np.cos(math.tau * count * a)


def placket(a, b):
    x, y = (a - .5) * 2 * w * 1000, b * (high - bottom) * 1000  # mm
    stitch = .65 + .35 * np.sign(np.sin(math.tau * y / 2.6))
    dash = .65 + .35 * np.sign(np.sin(math.tau * x / 2.6))
    lines = sum(groove(np.abs(x) - d, .45) for d in (12.8,)) * stitch
    lines += (groove(y - 3.0, .45) + (0 if FULL else groove(y - 17, .45))) * dash * (np.abs(x) < 13)
    return -2.2 * np.minimum(lines, 1)


def holes(a, b):
    x, y = (a - .5) * 2 / .95 * 5.6, (b - .5) * 2 / .95 * 5.6
    return sum(groove(np.hypot(x - i, y - j), .55) for i in (-1, 1) for j in (-1, 1))


DETAIL = {"collar": lambda a, b: ribs(a, 85), "cuff": lambda a, b: ribs(a, 120),
          "placket": placket, "button": lambda a, b: -3 * holes(a, b)}
normal, ao = bpy.data.images["Shirt_Normal"], bpy.data.images["Shirt_AO"]
full = pixels(normal)
full[: int(.065 * normal.size[1])] = full[int(.115 * normal.size[1]): int(.17 * normal.size[1])] = (.5, .5, 1, 1)
for name, detail in DETAIL.items():
    where, a, b = box(name, normal.size[0], 8)
    tall = detail(a, b)
    n = np.dstack([-np.gradient(tall, axis=1), -np.gradient(tall, axis=0), np.ones_like(tall)])
    n /= np.linalg.norm(n, axis=2, keepdims=True)
    full[where][..., :3] = n * .5 + .5
normal.pixels.foreach_set(full.ravel())
normal.update()
normal.pack()


def bake(o):
    """Ambient shadow of one mesh on itself, 4 cm reach."""
    for other in bpy.data.objects:
        other.hide_render = other is not o
        other.select_set(other is o)
    bpy.context.view_layer.objects.active = o
    image = bpy.data.images.new("bake", *ao.size, float_buffer=True)
    tree = mesh.materials[0].node_tree
    node = tree.nodes.new("ShaderNodeTexImage")
    node.image = image
    tree.nodes.active = node
    bpy.ops.object.bake(type="AO", margin=6)
    tree.nodes.remove(node)
    shade = pixels(image)[..., 0].copy()
    bpy.data.images.remove(image)
    for _ in range(2):  # take out the bake noise
        shade = sum(np.roll(shade, (i, j), (0, 1)) for i in (-1, 0, 1) for j in (-1, 0, 1)) / 9
    return shade


scene = bpy.context.scene
scene.render.engine = "CYCLES"
scene.cycles.samples = 128
scene.world = scene.world or bpy.data.worlds.new("World")
scene.world.light_settings.distance = .04
before, after = bake(plain), bake(shirt)
bpy.data.objects.remove(plain)
for o in bpy.data.objects:
    o.hide_render = False
full, size = pixels(ao), ao.size[0]
added = np.where(before > .05, np.clip(after / np.maximum(before, .05), .45, 1), 1)
added[:int(.2 * size)] = 1  # trim strips and the lining patch
full[..., :3] *= added[..., None]
# The shirt's map is black under its old cuffs; the polo's cuffs start lower.
ends = slice(int(.2 * size), int(.228 * size))
full[ends][..., :3] = np.maximum(full[ends][..., :3], np.clip(after[ends], .3, 1)[..., None])
for name in DETAIL:
    where, a, b = box(name, size, 4)
    full[where][..., :3] = np.clip(after[where], .3, 1)[..., None]
    if name == "button":
        full[where][..., :3] *= 1 - .8 * np.clip(holes(a, b), 0, 1)[..., None]
ao.pixels.foreach_set(full.ravel())
ao.update()
ao.pack()

clear_skin(shirt)
export(OUT)
copy_bones(OUT)
print("BUILT", OUT, len(mesh.vertices), "points,", os.path.getsize(OUT), "bytes")
