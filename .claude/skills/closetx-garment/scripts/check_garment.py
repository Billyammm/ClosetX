"""Fit check and renders for a try-on garment. Usage: see ../SKILL.md (args: garment.glb output_dir)."""
import math
import os
import re
import sys

import bpy
import numpy as np
from mathutils import Matrix, Vector
from mathutils.bvhtree import BVHTree

GARMENT, OUT = (os.path.abspath(a) for a in sys.argv[sys.argv.index("--") + 1:])
ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), *[".."] * 4))
TRYON = os.path.join(ROOT, "web", "tryon")
KEYS = ("ChestWide", "WaistWide", "SleeveWide", "Longer")
MAX_BYTES = 2_000_000
RAY_STEP = .004  # m between the rays of skin_showing
INSIDE_LIMIT = 5  # cloth points touching the skin, except with arms down
SKIN_LIMIT = 20  # stray rays at the collar edge; a visible patch is 30 or more
LOWER_TORSO = 1.28  # rest height (m) below the armpits
POSES = {"rest": None, "out": (1, 0, 0), "raised": (.6, 0, .8), "overhead": (.2, 0, .98),
         "forward": (.3, -.95, 0), "down": (.15, 0, -.99)}
BENT = {"elbows": ((.35, 0, -.94), (.05, -.95, .30)), "elbows up": ((1, 0, 0), (.05, -.10, 1))}  # upper arm, forearm; long sleeves only

SKIRT = .80  # a hem below this hangs free of the body and gets the sway check
JITTER_LIMIT = 4  # mm of hem movement (RMS) for 1 degree of tracking noise at the hips
SWING = {"lean": ((1, 0, 0), 8), "lean back": ((1, 0, 0), -8), "tilt": ((0, 1, 0), 8), "turn": ((0, 0, 1), 15)}


def read_sizes():
    """Shape-key values per size, as the try-on page computes them."""
    page = open(os.path.join(TRYON, "index.html"), encoding="utf-8").read()
    values = r":\s*\{ ?" + ", ".join(rf"{k}: (-?[\d.]+)" for k in KEYS) + r" ?\}"
    base = [float(x) for x in re.search(r"\bfit" + values, page).groups()]
    sizes = {}
    for size in ("S", "M", "L", "XL"):
        offset = re.search(rf"\b{size}" + values, page).groups()
        sizes[size] = [max(0, min(1, b + float(o))) for b, o in zip(base, offset)]
    return sizes


def read_hem_follow(garment):
    """Share of the turn the hem bones catch up per tracked frame: the garment's own hemFollow, or HEM_FOLLOW."""
    page = open(os.path.join(TRYON, "index.html"), encoding="utf-8").read()
    entry = re.search(rf"'{re.escape(garment)}': \{{(.*?)\n  \}}", page, re.S)
    own = entry and re.search(r"hemFollow: ([\d.]+)", entry[1])
    return float((own or re.search(r"const HEM_FOLLOW = ([\d.]+)", page))[1])


SIZES = read_sizes()


class Garment:
    def __init__(self, path=None):
        """Load path, or wrap the garment already in the scene."""
        if path:
            bpy.ops.wm.read_factory_settings(use_empty=True)
            bpy.ops.import_scene.gltf(filepath=path)
        skinned = [o for o in bpy.data.objects if o.type == "MESH" and o.find_armature()]
        self.body = next((o for o in skinned if o.name == "Body_Occluder"), None)
        self.cloth = next((o for o in skinned if o is not self.body), None)
        self.rig = next(o for o in bpy.data.objects if o.type == "ARMATURE")
        self.bones = {b.name: self.rig.matrix_world @ b.head_local for b in self.rig.data.bones}
        for o in bpy.data.objects:
            o.hide_render = o not in (self.body, self.cloth)

    def keys(self, o):
        return set(o.data.shape_keys.key_blocks.keys()) if o.data.shape_keys else set()

    def arm_weight(self, o, parts=("UpperArm", "Forearm", "Hand")):
        arms = {g.index for g in o.vertex_groups if g.name.split(".")[0] in parts}
        return [sum(g.weight for g in v.groups if g.group in arms) for v in o.data.vertices]

    def set_size(self, size):
        for o in (self.body, self.cloth):
            for k, value in zip(KEYS, SIZES[size]):
                if k in self.keys(o):
                    o.data.shape_keys.key_blocks[k].value = value

    def set_pose(self, name):
        upper, fore = BENT.get(name) or (POSES[name], None)
        for side, sign, limb, aim in (("L", 1, "UpperArm", upper), ("R", -1, "UpperArm", upper),
                                      ("L", 1, "Forearm", fore), ("R", -1, "Forearm", fore)):
            bone = self.rig.pose.bones[f"{limb}.{side}"]
            bone.matrix_basis = Matrix()
            bpy.context.view_layer.update()
            if aim:
                start = Vector((.188 * sign, 0, -.207)) if limb == "UpperArm" else bone.tail - bone.head
                turn = start.rotation_difference(Vector((aim[0] * sign, *aim[1:])))
                head = Matrix.Translation(bone.matrix.translation)
                bone.matrix = head @ turn.to_matrix().to_4x4() @ head.inverted() @ bone.matrix
        bpy.context.view_layer.update()

    def swing(self, axis, hips, hem):
        """Turn the hips and the hem bones by degrees about a world axis, as solve() does."""
        self.set_pose("rest")
        pose = self.rig.pose.bones
        for name, degrees in (("Hips", hips), *((n, hem) for n in ("Hem.F", "Hem.B", "Hem.L", "Hem.R"))):
            head = Matrix.Translation(pose[name].matrix.translation)
            turn = Matrix.Rotation(math.radians(degrees), 4, Vector(axis))
            pose[name].matrix = head @ turn @ self.rig.data.bones[name].matrix_local.to_3x3().to_4x4()
            bpy.context.view_layer.update()

    def skirt_errors(self):
        """Hem steadiness under noisy tracking, and clearance while the hem lags behind the hips."""
        errors = []
        self.set_size("XL")
        for axis_name, axis in (("lean", (1, 0, 0)), ("tilt", (0, 1, 0))):
            def moved(hips, hem):
                self.swing(axis, hips, hem)
                return np.array(self.posed(self.cloth)[0])
            rest = moved(0, 0)
            low = rest[:, 2] < rest[:, 2].min() + .02
            # Movement for 1 degree at the hips alone and at the hem bones alone; they add up.
            by_hips, by_hem = moved(1, 0)[low] - rest[low], moved(0, 1)[low] - rest[low]
            stiff = np.linalg.norm(by_hips + by_hem, axis=1).mean() * 1000
            # Random noise on each tracked frame, with the hem bones following it through HEM_FOLLOW.
            a = read_hem_follow(os.path.basename(GARMENT))
            square = (by_hips ** 2 + a / (2 - a) * by_hem ** 2 + 2 * a * by_hips * by_hem).sum(1)
            jitter = np.sqrt(square).mean() * 1000
            print(f"CHECK hem jitter per degree, {axis_name:5} {jitter:4.1f} mm  (following the hips only: {stiff:.1f} mm)")
            if jitter > JITTER_LIMIT:
                errors.append(f"hem jitters {jitter:.1f} mm per degree of {axis_name} (limit {JITTER_LIMIT})")
        for name, (axis, lag) in SWING.items():
            for size in SIZES:
                self.set_size(size)
                self.swing(axis, lag, 0)
                points, faces = self.posed(self.body)
                tree = BVHTree.FromPolygons(points, faces)
                inside, floor = 0, min(p.z for p in points)
                for p in self.posed(self.cloth)[0]:
                    if p.z < floor:  # below the mannequin's flat end there is no body to touch
                        continue
                    q, normal, _, d = tree.find_nearest(p)
                    inside += d > .0005 and (p - q).dot(normal) < 0
                skin = self.skin_showing()
                print(f"CHECK hem lags {name:10}{abs(lag):3} deg {size:3} inside {inside:4}  skin {skin:4}")
                if inside > INSIDE_LIMIT or skin > SKIN_LIMIT:
                    errors.append(f"hem lagging a {name}, {size}: {inside} points inside the body, {skin} skin rays")
        return errors

    def posed(self, o):
        e = o.evaluated_get(bpy.context.evaluated_depsgraph_get())
        m = e.to_mesh()
        points = [e.matrix_world @ v.co for v in m.vertices]
        faces = [tuple(p.vertices) for p in m.polygons]
        e.to_mesh_clear()
        return points, faces

    def skin_showing(self):
        """Rays from 16 directions where skin covers cloth that should be just outside it."""
        points, faces = self.posed(self.body)
        cloth, cloth_faces = self.posed(self.cloth)
        body_tree = BVHTree.FromPolygons(points, faces)
        cloth_tree = BVHTree.FromPolygons(cloth, cloth_faces)
        low, high = (Vector([f(p[k] for p in cloth) for k in range(3)]) for f in (min, max))
        middle, reach = (low + high) / 2, int((high - low).length / 2 / RAY_STEP)
        count = 0
        for tilt in (0, 25):
            for turn in range(0, 360, 45):
                t, a = math.radians(tilt), math.radians(turn)
                view = Vector((math.cos(t) * math.sin(a), -math.cos(t) * math.cos(a), math.sin(t)))
                right = view.cross(Vector((0, 0, 1))).normalized()
                up = right.cross(view)
                for i in range(-reach, reach + 1):
                    for j in range(-reach, reach + 1):
                        start = middle + (right * i + up * j) * RAY_STEP + view * 2
                        skin = body_tree.ray_cast(start, -view)[3]
                        if skin is None:
                            continue
                        hit, normal, _, d = cloth_tree.ray_cast(start, -view)
                        if d is None or not 0 < d - skin < .025 or normal.dot(view) <= .1:
                            continue
                        # The inside of a cuff faces the wrist that comes out of it; that is no fault.
                        near, out, _, _ = body_tree.find_nearest(hit)
                        count += (hit - near).dot(out) < 0 or normal.dot(near - hit) <= 0
        return count

    def measure(self):
        """{(pose, size): (cloth points inside the body, smallest lower-torso gap in mm, skin rays)}"""
        body_arm, cloth_arm = self.arm_weight(self.body), self.arm_weight(self.cloth)
        rest = [self.cloth.matrix_world @ v.co for v in self.cloth.data.vertices]
        torso = [i for i, p in enumerate(rest) if p.z < LOWER_TORSO and cloth_arm[i] < .05]
        assert torso, "no lower-torso cloth found; is the garment at the shirt's position?"

        def distance(tree, p):
            q, normal, _, d = tree.find_nearest(p)
            return d if (p - q).dot(normal) >= 0 else -d

        result = {}
        long = max(self.arm_weight(self.cloth, ("Forearm",))) > .9
        for pose in (*POSES, *(BENT if long else ())):
            self.set_pose(pose)
            for size in SIZES:
                self.set_size(size)
                points, faces = self.posed(self.body)
                cloth, _ = self.posed(self.cloth)
                whole = BVHTree.FromPolygons(points, faces)
                # Arms resting on the sides are normal, so the torso rule ignores them.
                trunk = BVHTree.FromPolygons(points, [f for f in faces if all(body_arm[i] < .5 for i in f)])
                floor = min(p.z for p in points)  # below the mannequin's flat end there is no body to touch
                result[pose, size] = (sum(distance(whole, p) < -.0005 for p in cloth if p.z >= floor),
                                      min(distance(trunk, cloth[i]) for i in torso if cloth[i].z >= floor) * 1000,
                                      self.skin_showing())
        return result

    def render(self):
        sc = bpy.context.scene
        px = sc.render.resolution_x = sc.render.resolution_y = 560
        # EEVEE shows the wrinkle textures, where strips and seams appear.
        sc.render.engine = "BLENDER_EEVEE"
        sc.view_settings.view_transform = "Standard"
        for o, colour in ((self.body, (.42, .2, .12, 1)), (self.cloth, (.75, .78, .82, 1))):
            for node in o.data.materials[0].node_tree.nodes:
                if node.type == "BSDF_PRINCIPLED":
                    node.inputs["Base Color"].default_value = colour
        sc.world = bpy.data.worlds.new("w")
        sc.world.use_nodes = True
        for node in sc.world.node_tree.nodes:
            if node.type == "BACKGROUND":
                node.inputs[0].default_value = (.35, .37, .4, 1)
        for energy, angle in ((2.2, (50, 0, 35)), (1.2, (60, 0, -140))):
            light = bpy.data.lights.new("l", "SUN")
            light.energy = energy
            o = bpy.data.objects.new("l", light)
            o.rotation_euler = [math.radians(a) for a in angle]
            sc.collection.objects.link(o)
        hem = min(v.co.z for v in self.cloth.data.vertices)
        cam = bpy.data.cameras.new("c")
        height, frame = (1.27, 1.35) if hem > SKIRT else (1.18, 1.45) if hem > .4 else (.89, 1.9)
        cam.type, cam.ortho_scale = "ORTHO", frame
        camera = sc.camera = bpy.data.objects.new("c", cam)
        sc.collection.objects.link(camera)
        shot = os.path.join(OUT, "_shot.png")
        for name, pose in (("sizes", "rest"), ("raised", "raised"), ("down", "down")):
            self.set_pose(pose)
            rows = []
            for size in ("XL", "S"):  # image rows start at the bottom
                self.set_size(size)
                row = []
                for view in ((0, -1, .05), (.75, -.75, .15), (1, 0, .02), (0, 1, .05)):
                    d = Vector(view).normalized()
                    camera.location = Vector((0, 0, height)) + d * 4
                    camera.rotation_euler = (-d).to_track_quat("-Z", "Y").to_euler()
                    sc.render.filepath = shot
                    bpy.ops.render.render(write_still=True)
                    image = bpy.data.images.load(shot, check_existing=False)
                    row.append(np.array(image.pixels[:]).reshape(px, px, 4))
                    bpy.data.images.remove(image)
                rows.append(np.concatenate(row, 1))
            sheet = np.concatenate(rows, 0)
            image = bpy.data.images.new(name, sheet.shape[1], sheet.shape[0])
            image.pixels = sheet.ravel().tolist()
            image.filepath_raw, image.file_format = os.path.join(OUT, name + ".png"), "PNG"
            image.save()
        os.remove(shot)


def main():
    os.makedirs(OUT, exist_ok=True)
    errors = []
    shirt_bones = Garment(os.path.join(TRYON, "shirt.glb")).bones

    g = Garment(GARMENT)
    size = os.path.getsize(GARMENT)
    if set(g.bones) != set(shirt_bones):
        errors.append(f"bones differ from shirt.glb: {sorted(set(g.bones) ^ set(shirt_bones))}")
    elif any((g.bones[b] - shirt_bones[b]).length > .001 for b in shirt_bones):
        errors.append("bones are not at the shirt.glb positions")
    if not g.body or not g.cloth:
        errors.append("needs a skinned garment mesh and a skinned Body_Occluder")
    else:
        if not g.cloth.name.startswith("Shirt"):
            errors.append(f"garment mesh name must start with 'Shirt', found {g.cloth.name!r}")
        for o, needed in ((g.cloth, KEYS), (g.body, KEYS[:3])):
            missing = set(needed) - g.keys(o)
            if missing:
                errors.append(f"{o.name} is missing shape keys {sorted(missing)}")
    if not errors:
        for (pose, s), (inside, gap, skin) in g.measure().items():
            print(f"CHECK {pose:10}{s:3} inside {inside:4}  lower-torso gap {gap:6.1f} mm  skin {skin:4}")
            if gap < 0:
                errors.append(f"{pose} {s}: lower torso is {-gap:.1f} mm inside the body")
            # Cloth rests on the sides with arms down, and folds into the crook of a bent elbow.
            if pose != "down" and pose not in BENT and inside > INSIDE_LIMIT:
                errors.append(f"{pose} {s}: {inside} points inside the body (limit {INSIDE_LIMIT})")
            if skin > SKIN_LIMIT:
                errors.append(f"{pose} {s}: skin shows over the cloth ({skin} rays, limit {SKIN_LIMIT})")
        if min(v.co.z for v in g.cloth.data.vertices) < SKIRT:
            errors += g.skirt_errors()
        g.render()
        print("CHECK renders in", OUT)
    if size > MAX_BYTES:
        errors.append(f"file is {size / 1e6:.1f} MB (limit {MAX_BYTES / 1e6:.0f} MB)")
    for e in errors:
        print("CHECK FAIL:", e)
    print("CHECK", "FAIL" if errors else "PASS", f"{size / 1e6:.2f} MB")
    sys.stdout.flush()
    sys.exit(1 if errors else 0)


if __name__ == "__main__":
    main()
