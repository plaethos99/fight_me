"""
Procedural fighter for FIGHT ME, built from scratch in Blender with a script (no AI generator).
Stylized game character in a T-pose, 1.80 m, one mesh with colour materials, ready for Mixamo.

Body: a stick skeleton of vertices -> Skin modifier (gives each limb thickness) -> Subdivision (smooths it).
Head, ears, nose, eyes, brows: small shapes joined on. Colours: materials picked per face by body region.

Run inside Blender (MCP execute_code, or: blender -b -P build_fighter.py -- [out_dir]).
Edit FIGHTER below to change colours / build. Writes <out_dir>/<name>.fbx and .glb when out_dir is given.
"""
import math
import os
import sys

import bpy
import bmesh
from mathutils import Matrix, Vector

FIGHTER = {
    "name": "mma_fighter",
    "skin": (0.62, 0.40, 0.28),
    "hair": (0.10, 0.07, 0.05),
    "shorts": (0.03, 0.03, 0.035),
    "stripe": (0.75, 0.05, 0.04),
    "belt": (0.12, 0.12, 0.13),
    "gloves": (0.02, 0.02, 0.02),
    "build": 1.0,  # >1 bulkier, <1 leaner
}


def clear_scene():
    for o in list(bpy.data.objects):
        bpy.data.objects.remove(o, do_unlink=True)
    for coll in (bpy.data.meshes, bpy.data.materials):
        for d in list(coll):
            if d.users == 0:
                coll.remove(d)


def body_skeleton(b):
    """(name, position, (radius_x, radius_y)) and edges. Front is -Y, up is +Z, metres."""
    V = {}
    k = 1.38 * b  # subdivision shrinks the skin hull, so radii are set larger than the final half-widths

    def v(n, x, y, z, rx, ry=None):
        V[n] = ((x, y, z), (rx * k, (ry if ry is not None else rx) * k))

    # torso (V shape: broad chest and lats, narrower waist)
    v("pelvis", 0, 0.005, 0.95, 0.145, 0.100)
    v("waist", 0, 0.005, 1.10, 0.135, 0.095)
    v("chest", 0, -0.008, 1.27, 0.170, 0.118)
    v("upchest", 0, 0.0, 1.40, 0.185, 0.105)
    v("neck0", 0, 0.012, 1.50, 0.060)
    v("neck1", 0, 0.015, 1.585, 0.058)
    for s, side in ((1, "L"), (-1, "R")):
        # arms (T-pose, straight out along X)
        v("sh" + side, s * 0.20, 0.0, 1.44, 0.068)
        v("bi" + side, s * 0.31, 0.0, 1.44, 0.058, 0.060)
        v("el" + side, s * 0.45, 0.0, 1.44, 0.042)
        v("fa" + side, s * 0.54, 0.0, 1.44, 0.050, 0.046)
        v("wr" + side, s * 0.69, 0.0, 1.44, 0.034, 0.031)
        v("ha" + side, s * 0.75, 0.0, 1.44, 0.052, 0.044)  # glove
        v("hb" + side, s * 0.82, 0.0, 1.44, 0.050, 0.042)
        # legs
        v("hip" + side, s * 0.095, 0.0, 0.89, 0.095)
        v("th" + side, s * 0.100, -0.010, 0.71, 0.090)
        v("kn" + side, s * 0.105, 0.0, 0.50, 0.056)
        v("ca" + side, s * 0.105, 0.015, 0.36, 0.064, 0.062)
        v("an" + side, s * 0.105, 0.0, 0.09, 0.034)
        v("he" + side, s * 0.105, 0.015, 0.035, 0.040, 0.036)
        v("to" + side, s * 0.112, -0.150, 0.030, 0.044, 0.028)
    E = [("pelvis", "waist"), ("waist", "chest"), ("chest", "upchest"), ("upchest", "neck0"), ("neck0", "neck1")]
    for side in "LR":
        E += [("upchest", "sh" + side), ("sh" + side, "bi" + side), ("bi" + side, "el" + side),
              ("el" + side, "fa" + side), ("fa" + side, "wr" + side), ("wr" + side, "ha" + side),
              ("ha" + side, "hb" + side),
              ("pelvis", "hip" + side), ("hip" + side, "th" + side), ("th" + side, "kn" + side),
              ("kn" + side, "ca" + side), ("ca" + side, "an" + side), ("an" + side, "he" + side),
              ("he" + side, "to" + side)]
    return V, E


def make_body(b):
    V, E = body_skeleton(b)
    names = list(V)
    me = bpy.data.meshes.new("body_skel")
    me.from_pydata([V[n][0] for n in names], [(names.index(a), names.index(c)) for a, c in E], [])
    ob = bpy.data.objects.new("body_skel", me)
    bpy.context.scene.collection.objects.link(ob)
    skin = ob.modifiers.new("skin", "SKIN")
    skin.use_smooth_shade = True
    skin.branch_smoothing = 0.6
    sv = me.skin_vertices[0].data
    for i, n in enumerate(names):
        sv[i].radius = V[n][1]
        sv[i].use_root = n == "pelvis"
    sub = ob.modifiers.new("sub", "SUBSURF")
    sub.levels = sub.render_levels = 3
    return bake_object(ob, "body")


MUSCLE_GAIN = 1.9  # overall muscle definition
MUSCLES = [  # (centre, radius, push outwards in metres); mirrored left/right when x != 0
    ((0.075, -0.115, 1.30), 0.070, 0.020),   # pecs
    ((0.205, 0.000, 1.465), 0.060, 0.016),   # deltoids
    ((0.310, -0.030, 1.450), 0.050, 0.010),  # biceps
    ((0.300, 0.030, 1.440), 0.050, 0.008),   # triceps
    ((0.150, 0.040, 1.250), 0.075, 0.014),   # lats
    ((0.080, 0.045, 1.505), 0.055, 0.014),   # traps
    ((0.030, -0.105, 1.170), 0.028, 0.005),  # abs
    ((0.030, -0.103, 1.110), 0.028, 0.005),
    ((0.030, -0.100, 1.050), 0.028, 0.004),
    ((0.070, 0.105, 0.900), 0.075, 0.016),   # glutes
    ((0.105, -0.075, 0.740), 0.075, 0.012),  # quads
    ((0.105, 0.055, 0.370), 0.060, 0.013),   # calves
]


def sculpt(ob, b):
    """Push skin outwards with soft round falloff: a cheap scripted 'sculpt' of the main muscles."""
    me = ob.data
    me.update()
    normals = [v.normal.copy() for v in me.vertices]
    for (cx, cy, cz), r, amt in MUSCLES:
        centres = [Vector((cx, cy, cz))] + ([Vector((-cx, cy, cz))] if cx else [])
        for c in centres:
            for v, n in zip(me.vertices, normals):
                d2 = (v.co - c).length_squared
                if d2 < 9 * r * r:
                    v.co += n * (MUSCLE_GAIN * amt * b * math.exp(-d2 / (r * r)))
    me.update()


def bake_object(ob, name):
    """Apply all modifiers without operators (works from timers / MCP too)."""
    dg = bpy.context.evaluated_depsgraph_get()
    me = bpy.data.meshes.new_from_object(ob.evaluated_get(dg))
    new = bpy.data.objects.new(name, me)
    new.matrix_world = ob.matrix_world
    bpy.context.scene.collection.objects.link(new)
    bpy.data.objects.remove(ob, do_unlink=True)
    return new


def sphere(name, loc, scale, segs=32, rings=16):
    me = bpy.data.meshes.new(name)
    bm = bmesh.new()
    bmesh.ops.create_uvsphere(bm, u_segments=segs, v_segments=rings, radius=1.0)
    for vv in bm.verts:
        vv.co = Vector((vv.co.x * scale[0], vv.co.y * scale[1], vv.co.z * scale[2])) + Vector(loc)
    bm.to_mesh(me)
    bm.free()
    for p in me.polygons:
        p.use_smooth = True
    ob = bpy.data.objects.new(name, me)
    bpy.context.scene.collection.objects.link(ob)
    return ob


HEAD_C = Vector((0, -0.01, 1.675))
HEAD_R = (0.076, 0.092, 0.108)


def tag(ob, part):
    """Remember which material a part uses (applied after joining)."""
    ob.data["part"] = part
    for p in ob.data.polygons:
        p.material_index = PARTS.index(part)
    return ob


def make_head():
    parts = []
    head = sphere("head", HEAD_C, HEAD_R, 96, 48)
    for vv in head.data.vertices:  # squarer jaw, flatter cheeks
        d = vv.co - HEAD_C
        if d.z < -0.03:
            vv.co.x = HEAD_C.x + d.x * (0.92 + 0.6 * (d.z + 0.03))
            if d.y < -0.03:
                vv.co.y -= 0.008 * min(1.0, (-d.z - 0.03) / 0.05)
    parts.append(tag(head, "skin"))
    parts.append(tag(sphere("nose", HEAD_C + Vector((0, -0.092, -0.012)), (0.012, 0.018, 0.022), 16, 8), "skin"))
    parts.append(tag(sphere("mouth", HEAD_C + Vector((0, -0.084, -0.048)), (0.019, 0.004, 0.0035), 16, 8), "lips"))
    for s in (1, -1):
        parts.append(tag(sphere("ear", HEAD_C + Vector((s * 0.076, 0.012, 0.0)), (0.009, 0.019, 0.028), 16, 8), "skin"))
        parts.append(tag(sphere("eyewhite", HEAD_C + Vector((s * 0.030, -0.079, 0.018)), (0.013, 0.006, 0.0075), 16, 8), "eyewhite"))
        parts.append(tag(sphere("pupil", HEAD_C + Vector((s * 0.030, -0.0845, 0.018)), (0.005, 0.0025, 0.005), 12, 6), "eye"))
        parts.append(tag(sphere("brow", HEAD_C + Vector((s * 0.031, -0.083, 0.036)), (0.019, 0.006, 0.0045), 16, 8), "hair"))
    return parts


def shell(src, name, keep, snap, push, thickness):
    """Clothing/hair layer: copy the faces of `src` where keep(centre), snap the open edge to a clean line,
    push it out along the normals, give it thickness. Clean edges instead of stepped face borders."""
    bm = bmesh.new()
    bm.from_mesh(src.data)
    bmesh.ops.delete(bm, geom=[fc for fc in bm.faces if not keep(fc.calc_center_median())], context="FACES")
    bm.normal_update()
    for vv in bm.verts:
        if vv.is_boundary:
            snap(vv.co)
    bm.normal_update()
    for vv in bm.verts:
        vv.co += vv.normal * push(vv.co)
    me = bpy.data.meshes.new(name)
    bm.to_mesh(me)
    bm.free()
    ob = bpy.data.objects.new(name, me)
    bpy.context.scene.collection.objects.link(ob)
    sol = ob.modifiers.new("thick", "SOLIDIFY")
    sol.thickness = thickness
    ob = bake_object(ob, name)
    for p in ob.data.polygons:
        p.use_smooth = True
    return ob


def make_shorts(body):
    """Loose MMA shorts with side stripes, and a separate waistband."""
    def snap(co):
        co.z = 1.03 if co.z > 0.85 else 0.61
    shorts = shell(body, "shorts", lambda c: 0.60 < c.z < 1.03 and abs(c.x) < 0.24, snap,
                   lambda co: 0.010 + 0.022 * max(0.0, min(1.0, (0.95 - co.z) / 0.30)), 0.004)  # looser at the hem
    for p in shorts.data.polygons:
        c, n = p.center, p.normal
        p.material_index = PARTS.index("stripe" if abs(n.x) > 0.72 and abs(c.x) > 0.12 else "shorts")

    def snap_belt(co):
        co.z = 1.065 if co.z > 1.035 else 1.005
    belt = shell(body, "belt", lambda c: 1.0 < c.z < 1.07 and abs(c.x) < 0.24, snap_belt, lambda co: 0.016, 0.004)
    tag(belt, "belt")
    return [shorts, belt]


def hairline(d):
    """Height of the hairline above the head centre: high at the forehead, low at the back."""
    return 0.052 - 0.10 * (d.y + HEAD_R[1]) / (2 * HEAD_R[1])


def make_hair(head):
    def keep(c):
        return (c - HEAD_C).z > hairline(c - HEAD_C)

    def snap(co):
        d = co - HEAD_C
        co.z = HEAD_C.z + hairline(d)
    return tag(shell(head, "hair", keep, snap, lambda co: 0.0035, 0.003), "hair")


def mat(name, rgb, rough=0.6):
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    bsdf = m.node_tree.nodes["Principled BSDF"]
    bsdf.inputs["Base Color"].default_value = (*rgb, 1.0)
    bsdf.inputs["Roughness"].default_value = rough
    bsdf.inputs["Metallic"].default_value = 0.0
    m.diffuse_color = (*rgb, 1.0)  # viewport colour
    return m


PARTS = ["skin", "hair", "shorts", "stripe", "belt", "gloves", "eyewhite", "eye", "lips"]


def join(objs, name):
    """Merge meshes; material_index per face is kept, so each part keeps its colour."""
    bm = bmesh.new()
    for o in objs:
        me = o.data.copy()
        me.transform(o.matrix_world)
        bm.from_mesh(me)
        bpy.data.meshes.remove(me)
    me = bpy.data.meshes.new(name)
    bm.to_mesh(me)
    bm.free()
    ob = bpy.data.objects.new(name, me)
    bpy.context.scene.collection.objects.link(ob)
    for o in objs:
        bpy.data.objects.remove(o, do_unlink=True)
    return ob


def paint_body(body):
    """Gloves on the hands, hair cap on the head; everything else skin."""
    for p in body.data.polygons:
        c = p.center
        p.material_index = PARTS.index("gloves" if abs(c.x) > 0.675 and abs(c.z - 1.44) < 0.09 else "skin")


def build(f=FIGHTER):
    clear_scene()
    body = make_body(f["build"])
    sculpt(body, f["build"])
    paint_body(body)
    clothes = make_shorts(body)
    head_parts = make_head()
    hair = make_hair(head_parts[0])
    ob = join([body, *clothes, *head_parts, hair], f["name"])
    for p in ob.data.polygons:
        p.use_smooth = True
    floor = min(v.co.z for v in ob.data.vertices)  # soles exactly on the ground
    ob.data.transform(Matrix.Translation((0, 0, -floor)))
    colours = dict(f, eyewhite=(0.85, 0.83, 0.80), eye=(0.04, 0.03, 0.02), lips=(0.45, 0.24, 0.20))
    for k in PARTS:
        ob.data.materials.append(mat(f"{f['name']}_{k}", colours[k], 0.45 if k in ("shorts", "gloves", "eye") else 0.6))
    return ob


def export(ob, out_dir):
    os.makedirs(out_dir, exist_ok=True)
    bpy.ops.object.select_all(action="DESELECT")
    ob.select_set(True)
    bpy.context.view_layer.objects.active = ob
    fbx = os.path.join(out_dir, ob.name + ".fbx")
    glb = os.path.join(out_dir, ob.name + ".glb")
    bpy.ops.export_scene.fbx(filepath=fbx, use_selection=True, object_types={"MESH"}, mesh_smooth_type="FACE")
    bpy.ops.export_scene.gltf(filepath=glb, export_format="GLB", use_selection=True)
    return fbx, glb


if __name__ == "__main__":
    obj = build()
    print("FIGHTER_OK", obj.name, "faces", len(obj.data.polygons))
    if "--" in sys.argv and sys.argv[sys.argv.index("--") + 1:]:
        print("EXPORTED", export(obj, sys.argv[sys.argv.index("--") + 1]))
