"""Build hoodie.glb from the garment template. Usage: see ../SKILL.md (args: template.blend hoodie.glb).

Keeps the shirt's outer cloth and drops its lining and ribs. The body is gathered into a ribbed waistband, the sleeves
run on to the wrists, and the resting hood, pocket and cords are added. Each new point takes the weights and size
changes of the cloth under it; past the elbow they come from the arm bones.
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
from fit import LINING_UV, WELD, clear_skin, copy_bones, export, smooth  # noqa: E402

SRC, OUT = (os.path.abspath(a) for a in sys.argv[sys.argv.index("--") + 1:])
PUFF = .004  # fleece is thicker than the shirt's jersey
GATHER = 1.08  # the body draws in to the waistband below this height
BAND = (.900, .957)  # waistband bottom and top
ELBOW = (.225, .335)  # metres along the sleeve over which the cloth changes from upper arm to forearm
SLEEVE = [(.232, .073), (.29, .070), (.38, .065), (.45, .062), (.485, .060), (.4985, .050)]  # along, radius
CUFF = (.496, .562, .0465)  # from, to, radius
POCKET = {"bottom": .9585, "top": 1.118, "low": .132, "high": .088, "bend": .30}  # half widths; slant starts at bend
CORD = {"x": .034, "end": 1.356, "r": .0030}
# Where each new part sits in the textures: u0, v0, u1, v1. Both arms share one chart.
CHART = {"band": (.01, .005, .99, .030), "cuff": (.01, .036, .49, .060), "cord": (.51, .036, .99, .060),
         "arm": (.01, .067, .325, .187), "hood": (.34, .067, .66, .187), "pocket": (.675, .067, .99, .187)}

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
bone = {g.name: g.index for g in shirt.vertex_groups}


def sleeve(side):
    return np.array((.21 * side, 0, 1.43)), np.array((.188 * side, 0, -.207)) / math.hypot(.188, .207)


# Keep only the outer cloth: one large piece, without the lining and the ribs ----------------------
cloth_faces = {f for f in bm.faces if any((c[uv].uv - Vector(LINING_UV)).length > .02 for c in f.loops)}
keep, todo = set(), [min(cloth_faces, key=lambda f: abs(f.calc_center_median().z - 1.2))]
while todo:
    f = todo.pop()
    if f not in keep:
        keep.add(f)
        todo += [n for e in f.edges for n in e.link_faces if n in cloth_faces]
assert len(keep) > 5000
bmesh.ops.delete(bm, context="FACES", geom=[f for f in bm.faces if f not in keep])
bm.verts.ensure_lookup_table()
bm.verts.index_update()

# The shirt as it was, which new points follow -----------------------------------------------------
old_co = [v.co.copy() for v in bm.verts]
old_faces = [[v.index for v in f.verts] for f in bm.faces]
old_skin = np.zeros((len(old_co), len(bone)))
for v in bm.verts:
    for g, w in v[weights].items():
        old_skin[v.index, g] = w
near_by = [[e.other_vert(v).index for e in v.link_edges] for v in bm.verts]


def top_side(p):
    """1 on the upper side of the shoulder and the short sleeve, 0 at the armpit, the neck and the sleeve's end."""
    head, way = sleeve(1 if p[0] > 0 else -1)
    q = np.array(p) - head
    t = q @ way
    above = (q - way * t) @ (abs(way[2]) * np.sign(p[0]), 0, abs(way[0]))
    return max(smooth(1.37, 1.43, p[2]), smooth(0, .03, above) * smooth(-.05, .02, t)) \
        * smooth(.08, .14, abs(p[0])) * (1 - smooth(.19, .228, t))


blend = np.array([[.5 * top_side(v.co)] for v in bm.verts])
for _ in range(24):  # the shirt's shoulder weights change in steps, which creases thick cloth when the arms lift
    old_skin += blend * (np.array([old_skin[n].mean(0) for n in near_by]) - old_skin)
old_size = np.array([[v[shapes[k]] - v.co for k in keys] for v in bm.verts])
old = BVHTree.FromPolygons(old_co, old_faces)
skin, size = {}, {}


def take(p):
    """Weights and size changes of the shirt at the point nearest to p."""
    near, _, face, _ = old.find_nearest(Vector(p))
    corner = old_faces[face][:3]
    share = np.array(barycentric_transform(near, *(old_co[i] for i in corner), *(Vector(row) for row in np.eye(3))))
    return share @ old_skin[corner], np.tensordot(share, old_size[corner], 1)


def on_arm(p, side):
    """Like take, for any point along the arm."""
    head, way = sleeve(side)
    t = (np.array(p) - head) @ way
    w, d = take(np.array(p) - way * max(0, t - .20))
    d = d.copy()
    d[keys.index("SleeveWide")] *= 1 - .48 * smooth(.25, .50, t)  # cuffs stretch less than sleeves
    if t > ELBOW[0]:
        fore, end = smooth(*ELBOW, t), "L" if side > 0 else "R"
        w = np.zeros(len(bone))
        w[bone["UpperArm." + end]], w[bone["Forearm." + end]] = 1 - fore, fore
    return w, d


# Fuller body, gathered into the waistband ---------------------------------------------------------
bm.normal_update()
arm = [i for n, i in bone.items() if n.startswith("UpperArm")]
neck_edge = [v for v in bm.verts if v.is_boundary and v.co.z > 1.4]
assert len(neck_edge) == 64
neck = np.array([v.co for v in neck_edge])
gathered = {v for v in bm.verts if v.co.z < GATHER and old_skin[v.index, arm].sum() < .5}
for v in bm.verts:
    p = np.array(v.co)
    p += np.array(v.normal) * PUFF * smooth(0, .05, np.linalg.norm(neck - p, axis=1).min())
    if old_skin[v.index, arm].sum() > .5:  # the short sleeve flares; a long one narrows
        head, way = sleeve(1 if p[0] > 0 else -1)
        t = (p - head) @ way
        p = head + way * t + (p - head - way * t) * (1 - .10 * smooth(.10, .232, t))
    if v in gathered:
        share = (GATHER - v.co.z) / (GATHER - .90)
        z = GATHER - (GATHER - BAND[1]) * (1 - (1 - share) ** 1.35)  # rows crowd towards the band
        out = np.array((p[0] / .19 ** 2, p[1] / .14 ** 2, 0))
        out /= np.linalg.norm(out)
        p = np.array((*p[:2], z)) + out * (.010 * smooth(1.06, .99, z) - .026 * smooth(.982, .952, z) ** 1.5)
    v.co = p
for v in bm.verts:
    skin[v], size[v] = take(v.co) if v in gathered else (old_skin[v.index], old_size[v.index])


def around(v):
    return math.atan2(v.co.x, -v.co.y) % math.tau


hem = sorted((v for v in bm.verts if v.is_boundary and v.co.z < 1), key=around)
assert len(hem) == 64
cuffs = {side: [v for v in bm.verts if v.is_boundary and v.co.x * side > .25] for side in (1, -1)}
body_faces = list(bm.faces)
cloth = BVHTree.FromPolygons([v.co for v in bm.verts], [[v.index for v in f.verts] for f in bm.faces])


# Grids --------------------------------------------------------------------------------------------
def chart(name, a, b):
    u0, v0, u1, v1 = CHART[name]
    return Vector((u0 + (u1 - u0) * a, v0 + (v1 - v0) * b))


def add(name, points, a, b, out, feel, loop=False, first=None):
    """Add a grid of points (columns x rows) facing out(position); a and b place columns and rows in the chart.

    feel(i, j, p) gives weights and size changes; first is an existing row of points to grow from."""
    grid = []
    for i, column in enumerate(points):
        line = []
        for j, p in enumerate(column):
            if j == 0 and first:
                line.append(first[i])
                continue
            v = bm.verts.new(p)
            skin[v], size[v] = feel(i, j, p)
            line.append(v)
        grid.append(line)
    n, faces, facing = len(grid), [], 0
    for i in range(n if loop else n - 1):
        for j in range(len(grid[0]) - 1):
            one, two = grid[i], grid[(i + 1) % n]
            f = bm.faces.new((one[j], two[j], two[j + 1], one[j + 1]))
            faces.append(f)
            for c, (x, y) in zip(f.loops, ((i, j), (i + 1, j), (i + 1, j + 1), (i, j + 1))):
                c[uv].uv = chart(name, a[x], b[y])
            f.normal_update()
            facing += f.normal.dot(Vector(out(np.array(f.calc_center_median()))))
    if facing < 0:
        bmesh.ops.reverse_faces(bm, faces=faces)


def steps(points):
    """Distance from the first point to each point."""
    return np.r_[0, np.cumsum(np.linalg.norm(np.diff(points, axis=0), axis=1))]


def share_of(points):
    run = steps(points)
    return run / run[-1]


# Waistband ----------------------------------------------------------------------------------------
low, high = BAND
PROFILE = np.array([(-.010, high + .003), (-.002, high + .002), (.0025, high - .001), (.0040, high - .006),
                    (.0042, high - .020), (.0042, low + .022), (.0038, low + .006), (.0022, low + .001),
                    (-.001, low - .0005), (-.0045, low + .002), (-.006, low + .016)])
ring = np.array([v.co for v in hem])
way = np.roll(ring, -1, 0) - np.roll(ring, 1, 0)
outs = np.c_[way[:, 1], -way[:, 0], np.zeros(64)]
outs *= np.sign((outs * ring).sum(1))[:, None] / np.linalg.norm(outs, axis=1, keepdims=True)
add("band", [[(*(p + o * r)[:2], z) for r, z in PROFILE] for p, o in zip(ring, outs)], np.arange(65) / 64,
    1 - share_of(PROFILE), lambda c: c * (1, 1, 0), lambda i, j, p: take(p), loop=True)

# Sleeves and cuffs --------------------------------------------------------------------------------
ALONG = np.r_[np.linspace(.232, .40, 16), np.linspace(.4085, .485, 10), .4905, .4955, .4985]
for side in (1, -1):
    head, way = sleeve(side)
    flat = np.cross(way, (0, 1, 0)) * side

    def place(p):
        """Angle around the arm, distance along it and from its centre line."""
        q = np.array(p) - head
        return math.atan2(q @ flat, q[1]) % math.tau, q @ way, np.linalg.norm(q - way * (q @ way))

    def ray(angle):
        return np.array((0, 1, 0)) * math.cos(angle) + flat * math.sin(angle)

    def middle(p):
        return p - head - way * ((p - head) @ way)
    edge = sorted(cuffs[side], key=lambda v: place(v.co)[0])
    assert len(edge) == 32
    places = np.array([place(v.co) for v in edge])
    points = []
    for angle, start, wide in places:
        column = []
        for t in ALONG:
            r = np.interp(t, *zip(*SLEEVE)) + (wide - SLEEVE[0][1]) * (1 - smooth(.232, .33, t))
            stack = smooth(.40, .46, t) * (1 - smooth(.480, .494, t))  # cloth piles up above the cuff
            r += stack * .0035 * math.sin(math.tau * t / .030 + 1.1 * math.sin(angle + 1))
            bend = smooth(.23, .26, t) * (1 - smooth(.30, .35, t)) * max(0, math.sin(angle + .3))
            r += bend * .003 * math.sin(math.tau * t / .034)
            column.append(head + way * (t + (start - .232) * (1 - smooth(.232, .30, t))) + ray(angle) * r)
        points.append(column)
    add("arm", points, np.r_[places[:, 0], places[0, 0] + math.tau] / math.tau,
        1 - (ALONG - ALONG[0]) / (ALONG[-1] - ALONG[0]), middle, lambda i, j, p: on_arm(p, side), True, edge)
    a, b, r = CUFF
    PROFILE = np.array([(a - .001, r - .004), (a, r), (a + .0025, r + .0025), (a + .007, r + .0035), (a + .025, r + .0035),
                        (b - .010, r + .0033), (b - .003, r + .0024), (b, r + .0004), (b - .0005, r - .0020),
                        (b - .005, r - .0032), (b - .020, r - .0035)])
    add("cuff", [[head + way * t + ray(math.tau * i / 36) * q for t, q in PROFILE] for i in range(36)],
        np.arange(37) / 36, 1 - share_of(PROFILE), middle, lambda i, j, p: on_arm(p, side), True)

# Hood ---------------------------------------------------------------------------------------------
neck = np.array([v.co for v in sorted(neck_edge, key=around)])
first = np.abs(neck[:, 0]).argsort()[:2]
first = min(first, key=lambda i: neck[i, 1])
neck = np.roll(neck, -first, 0)
neck[0, 0] = 0
neck = np.vstack([neck, neck[:1]])
run = steps(neck)
LAP = .020 / run[-1]  # how far each front end passes the centre
# From the front centre (0) to the back centre (1), in metres: length lying on the cloth, height of the bag at its
# lower and upper part, crest out and up, and the dip inside the hood.
HOOD = np.array([(0, .018, .009, .011, .008, .012, .000), (.15, .026, .012, .015, .012, .019, .000),
                 (.35, .040, .017, .022, .020, .026, .002), (.55, .062, .022, .030, .028, .027, .006),
                 (.72, .110, .030, .038, .038, .024, .012), (.87, .178, .036, .044, .050, .018, .018),
                 (1, .205, .038, .046, .054, .016, .020)])
COLUMNS, ROWS = 109, 22


def on_neck(s):
    return np.array([np.interp(s % 1 * run[-1], run, neck[:, k]) for k in range(3)])


def ease(x, table):
    """Smooth curve through the rows of a table, level at both ends."""
    i = min(max(np.searchsorted(table[:, 0], x, "right") - 1, 0), len(table) - 2)
    slope = np.gradient(table[:, 1:], table[:, 0], axis=0)
    slope[0] = slope[-1] = 0
    h = table[i + 1, 0] - table[i, 0]
    t = (x - table[i, 0]) / h
    return ((2 * t**3 - 3 * t**2 + 1) * table[i, 1:] + (t**3 - 2 * t**2 + t) * h * slope[i]
            + (3 * t**2 - 2 * t**3) * table[i + 1, 1:] + (t**3 - t**2) * h * slope[i + 1])


def walk(p, out, reach):
    """Points on the cloth every 4 mm, from the neckline outwards and down."""
    across, path, last = np.array((-out[1], out[0], 0)), [], out
    for _ in range(int(reach / .004) + 2):
        near, normal, _, _ = cloth.find_nearest(Vector(p))
        path.append((np.array(near), np.array(normal)))
        step = np.cross(across, normal)
        last = step * (np.sign(step @ last) or 1) / np.linalg.norm(step)
        p = path[-1][0] + last * .004
    return path


def spline(points, count):
    """Curve through the points, sampled evenly."""
    points = np.array(points)
    ends = np.vstack([2 * points[0] - points[1], points, 2 * points[-1] - points[-2]])
    fine = [.5 * (2 * q + (r - p) * t + (2 * p - 5 * q + 4 * r - s) * t**2 + (3 * q - p - 3 * r + s) * t**3)
            for p, q, r, s in zip(ends, ends[1:], ends[2:], ends[3:]) for t in np.linspace(0, 1, 12, endpoint=False)]
    fine = np.array(fine + [points[-1]])
    return np.array([np.interp(np.linspace(0, 1, count), share_of(fine), fine[:, k]) for k in range(3)]).T


hood, hood_skin, hood_size, marks = [], [], [], []
for i in range(COLUMNS):
    s = i / (COLUMNS - 1)
    s = -LAP + (1 + 2 * LAP) * (s - .8 * math.sin(math.tau * s) / math.tau)  # closer together at the front ends
    marks.append((s + LAP) / (1 + 2 * LAP))
    half = max(0, 1 - abs(1 - 2 * s))
    p = on_neck(s)
    out = on_neck(s + .012) - on_neck(s - .012)
    out = np.array((out[1], -out[0], 0)) / math.hypot(out[0], out[1])
    lie, low_bag, high_bag, crest_out, crest_up, dip = ease(half, HOOD)
    tip = min(s + LAP, 1 + LAP - s) / LAP  # 0 at either front end
    full = math.sqrt(max(0, 1 - (1 - min(1, tip / 1.1)) ** 2))  # round the ends off
    full *= 1 - .45 * smooth(1 - 2.6 * LAP, 1 - .2 * LAP, s)  # the end underneath is flatter
    upper = 1 - smooth(.4 * LAP, 2.6 * LAP, s)  # the wearer's left end lies on top
    over = .0115 * upper
    lie += .003 * upper
    path = walk(p, out, lie)

    def at(d, lift):
        j = min(max(d, 0) / .004, len(path) - 1.001)
        k = int(j)
        (a, n), (b, m) = path[k], path[k + 1]
        return a + (b - a) * (j - k) + (n * (1 - j + k) + m * (j - k)) * lift
    up = np.array((0, 0, 1.0))
    crest = p + out * crest_out * full + up * (crest_up * full + over)
    inner = p + out * crest_out * .58 * full + up * ((crest_up * .45 - dip) * full + over * .5)
    shoulder = (at(lie * .20, high_bag * .9 * full + over) + crest + out * .012 * full) / 2
    hood.append(spline([at(lie, -.002 + .0015 * upper), at(lie * 1.01, low_bag * .42 * full + over), at(lie * .84, low_bag * full + over),
                        at(lie * .50, high_bag * full + over), shoulder, crest, inner, p + out * (.001 - .004 * upper) - up * .003], ROWS))
    at_neck, mixed = take(p), []
    for j in range(ROWS):
        here = j / (ROWS - 1)
        near, share = take(at(lie * (1 - here / .6), 0)), smooth(0, .62, here)
        mixed.append([(1 - share) * a + share * b for a, b in zip(near, at_neck)])
    hood_skin.append([m[0] for m in mixed])
    hood_size.append([m[1] for m in mixed])
hood, hood_skin, hood_size = np.array(hood), np.array(hood_skin), np.array(hood_size)
for table, times in ((hood, 4), (hood_skin, 5), (hood_size, 5)):
    for _ in range(times):
        table[1:-1] = .5 * table[1:-1] + .25 * (table[:-2] + table[2:])
hood_run = np.r_[0, np.cumsum(np.linalg.norm(np.diff(hood, axis=1), axis=2).mean(0))]
add("hood", hood, marks, hood_run / hood_run[-1], lambda c: (c[0], c[1] + .02, .02),
    lambda i, j, p: (hood_skin[i, j], hood_size[i, j]))

# Pocket -------------------------------------------------------------------------------------------
bottom, top = POCKET["bottom"], POCKET["top"]


def pocket_half(b):
    """Half the pocket's width at height b, 0 to 1: straight, then slanting in."""
    t = max(0, (b - POCKET["bend"]) / (1 - POCKET["bend"]))
    return POCKET["low"] - (POCKET["low"] - POCKET["high"]) * (1 - (1 - t) ** 1.25)


def front(x, z):
    near, normal, _, _ = cloth.ray_cast(Vector((x, -1, z)), Vector((0, 1, 0)))
    return np.array(near), np.array(normal)


ACROSS = [-.88, -.97, -1, -.988, -.95, *np.linspace(-.85, .85, 17), .95, .988, 1, .97, .88]
HIGH = [0, .006, .02, .04, .065, .09, .12, *np.linspace(.16, .91, 11), .97, .994, 1]
points = []
for i, a in enumerate(ACROSS):
    place = min(i, len(ACROSS) - 1 - i)  # 0 and 1 are the turned-in edge
    column = []
    for b in HIGH:
        x, z = a * pocket_half(b), bottom + (top - bottom) * b
        mouth = smooth(.26, .36, b) * (1 - smooth(.92, .97, b))  # open edge; the rest is sewn down
        rise = .0040 + .0045 * (1 - a * a) * math.sin(math.pi * min(1, b * 1.1)) + .0035 * mouth * abs(a) ** 6
        sewn_edge, open_edge = {0: (.0005, .0005), 1: (.0012, .0012), 2: (-.0015, .0045), 3: (.0022, .0068)}.get(
            place, (rise, rise))
        lift = sewn_edge + (open_edge - sewn_edge) * mouth
        held = min(1, b / .03, (1 - b) / .03)
        near, normal = front(x, z)
        column.append(near + normal * (lift * held - .002 * (1 - held)))
    points.append(column)
FACE = .92  # share of the pocket's chart for its face; the turned-in edges use the rest
marks = [.5 + a * FACE / 2 for a in ACROSS]
marks[:2], marks[-2:] = (0, .02), (.98, 1)
add("pocket", points, marks, HIGH, lambda c: (0, -1, 0), lambda i, j, p: take(p))
hidden = [f for f in body_faces if f.calc_center_median().y < 0 and all(
    bottom + .004 < v.co.z < top - .008
    and abs(v.co.x) < .86 * pocket_half((v.co.z - bottom) / (top - bottom)) for v in f.verts)]
bmesh.ops.delete(bm, context="FACES", geom=hidden)

# Cords --------------------------------------------------------------------------------------------
bm.normal_update()
dressed = BVHTree.FromBMesh(bm)
EYELET = [(.0036, -.001), (.0040, .0012), (.0052, .0018), (.0064, .0012), (.0068, -.001)]


def surface(x, z):
    return dressed.ray_cast(Vector((x, -1, z)), Vector((0, 1, 0)))


for side in (1, -1):
    r = CORD["r"]
    hole = surface(CORD["x"] * side, 1.440)
    spot, facing = np.array(hole[0]), np.array(hole[1])
    line = [spot - facing * .006, spot + facing * .004]
    for z in np.linspace(1.428, CORD["end"], 9):
        x = CORD["x"] * side * (1 + .10 * (1.428 - z) / .07)
        line.append(np.array((x, surface(x, z)[0].y - r - .0006, z)))
    line = np.array(line)
    ways = np.gradient(line, axis=0)
    line, ways = np.vstack([line, line[-1] - (0, 0, .002)]), np.vstack([ways, ways[-1:]])
    ways /= np.linalg.norm(ways, axis=1, keepdims=True)
    thick = [r] * (len(line) - 4) + [r * 1.02, r * 1.35, r * 1.35, r * .25]  # the tip is thicker
    side_way = np.array((1.0, 0, 0))
    grid = [[p + (side_way * math.cos(a) + np.cross(w, side_way) * math.sin(a)) * q for p, w, q in zip(line, ways, thick)]
            for a in math.tau * np.arange(8) / 8]
    add("cord", grid, np.arange(9) / 8, np.linspace(1, 0, len(line)),
        lambda c: c - line[np.linalg.norm(line - c, axis=1).argmin()], lambda i, j, p: take(line[j]), True)
    flat = np.cross(facing, (0, 0, 1))
    flat /= np.linalg.norm(flat)
    add("cord", [[spot + (flat * math.cos(a) + np.cross(flat, facing) * math.sin(a)) * q + facing * h for q, h in EYELET]
                 for a in math.tau * np.arange(12) / 12], np.arange(13) / 60, np.linspace(.05, .2, 5),
        lambda c: facing, lambda i, j, p: take(spot), True)

# Back to the mesh ---------------------------------------------------------------------------------
for v in bm.verts:
    best = np.argsort(skin[v])[-4:]  # glTF skins use 4 bones
    v[weights].clear()
    for g in best:
        if skin[v][g] > 1e-4:
            v[weights][int(g)] = skin[v][g] / skin[v][best].sum()
    v[shapes["Basis"]] = v.co
    for k, d in zip(keys, size[v]):
        v[shapes[k]] = v.co + Vector(d)
bmesh.ops.triangulate(bm, faces=bm.faces)
for f in bm.faces:
    f.smooth = True
bm.to_mesh(mesh)
bm.free()


# Textures -----------------------------------------------------------------------------------------
def pixels(image):
    flat = np.empty(image.size[0] * image.size[1] * 4, np.float32)
    image.pixels.foreach_get(flat)
    return flat.reshape(image.size[1], image.size[0], 4)


def box(name, pad, px):
    """Pixel slice of a chart and the position of each pixel in it, 0 to 1."""
    u0, v0, u1, v1 = CHART[name]
    y = np.arange(int(v0 * px) - pad, math.ceil(v1 * px) + pad)
    x = np.arange(int(u0 * px) - pad, math.ceil(u1 * px) + pad)
    a, b = np.meshgrid(((x + .5) / px - u0) / (u1 - u0), ((y + .5) / px - v0) / (v1 - v0))
    return (slice(y[0], y[-1] + 1), slice(x[0], x[-1] + 1)), a, b


def groove(d, width):
    return np.exp(-(d / width) ** 2)


def stitched(d, along, width=.55):
    """A stitch line: d is the distance from it and along the place on it, both in mm."""
    return groove(d, width) * (.6 + .4 * np.sign(np.sin(math.tau * along / 3.2)))


def ribs(count):
    return lambda a, b: 1.7 * np.cos(math.tau * count * a)


def arm_folds(a, b):
    rng, tall = np.random.default_rng(4), np.zeros_like(a)
    for i in range(26):  # at the elbow and above the cuff
        u, v, tilt = rng.random(), rng.normal(.80, .10) if i % 2 else rng.normal(.14, .09), rng.normal(0, .3)
        x = (a - u + .5) % 1 - .5
        tall += rng.uniform(1.5, 4) * groove(x, .16) * groove(b - v - tilt * x, .022)
    return tall


def hood_seams(a, b):
    edge = hood_run[-1] * 1000 * (b - .70)  # mm from the hem of the opening
    centre = (a - .5) * 620
    tall = -2.4 * stitched(edge, a * 620) - 1.6 * stitched(edge + 4, a * 620)
    tall -= np.clip((.66 - b) / .05, 0, 1) * (3 * groove(centre, .9) + 1.4 * stitched(np.abs(centre) - 4, b * 300))
    rng = np.random.default_rng(7)
    for _ in range(12):  # soft sags across the bag
        u, v = rng.uniform(.3, .7), rng.uniform(.18, .58)
        tall += rng.uniform(4, 9) * groove(a - u, .10) * groove(b - v - 2.5 * (a - .5) ** 2, .035)
    return tall


def pocket_seams(a, b):
    x, tall = (a - .5) * 2 / FACE, (top - bottom) * 1000
    half = np.vectorize(pocket_half)(np.clip(b, 0, 1)) * 1000
    side, down = np.abs(1 - np.abs(x)) * half, (1 - b) * tall
    lines = stitched(side - 4, down) + stitched(side - 10, down) * (b > POCKET["bend"])
    lines += (side > 2) * (stitched(down - 4, x * half) + stitched(down - 10, x * half))
    return -2.4 * np.minimum(lines, 1)


DETAIL = {"band": ribs(150), "cuff": ribs(46), "arm": arm_folds, "hood": hood_seams, "pocket": pocket_seams,
          "cord": lambda a, b: 1.2 * np.sin(math.tau * (2 * a + 26 * b))}
normal, ao = bpy.data.images["Shirt_Normal"], bpy.data.images["Shirt_AO"]
px = normal.size[0]
full = pixels(normal)
full[:int(.192 * px)] = (.5, .5, 1, 1)
# Fleece folds are softer than jersey, and the short sleeves' creases fade out where the new cloth starts.
high_up = np.arange(px) / px
fade = np.clip((high_up - .21) / .13, 0, 1)
fade = np.where(high_up < .43, .7 * fade * fade * (3 - 2 * fade), .75)[:, None, None]
full[..., :3] = (.5, .5, 1) + (full[..., :3] - (.5, .5, 1)) * fade
for name, detail in DETAIL.items():
    where, a, b = box(name, 5, px)
    tall = detail(a, b)
    n = np.dstack([-np.gradient(tall, axis=1), -np.gradient(tall, axis=0), np.ones_like(tall)])
    full[where][..., :3] = n / np.linalg.norm(n, axis=2, keepdims=True) * .5 + .5
normal.pixels.foreach_set(full.astype(np.float32).ravel())
normal.update()
normal.pack()

scene = bpy.context.scene
scene.render.engine = "CYCLES"
scene.cycles.samples = 160
scene.world = scene.world or bpy.data.worlds.new("World")
scene.world.light_settings.distance = .05
for o in bpy.data.objects:
    o.hide_render = o is not shirt
    o.select_set(o is shirt)
image = bpy.data.images.new("bake", *ao.size, float_buffer=True)
tree = mesh.materials[0].node_tree
node = tree.nodes.new("ShaderNodeTexImage")
node.image = image
tree.nodes.active = node
bpy.ops.object.bake(type="AO", margin=5)
tree.nodes.remove(node)
shade = pixels(image)[..., 0].copy()
bpy.data.images.remove(image)
for _ in range(2):  # take out the bake noise
    shade = sum(np.roll(shade, (i, j), (0, 1)) for i in (-1, 0, 1) for j in (-1, 0, 1)) / 9
full = pixels(ao)
full[..., :3] = np.clip(shade, .3, 1)[..., None]
ao.pixels.foreach_set(full.ravel())
ao.update()
ao.pack()
for o in bpy.data.objects:
    o.hide_render = False

clear_skin(shirt)
export(OUT)
copy_bones(OUT)
print("BUILT", OUT, len(mesh.vertices), "points,", os.path.getsize(OUT), "bytes")
