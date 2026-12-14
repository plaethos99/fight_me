"""Rig a Hunyuan fighter for FIGHT ME without Mixamo.

Builds an armature whose bones carry the game's joint names (index.html JN:
hip sp ch hd ls le rs re lh lk rh rk lf rf, plus lhand/rhand), places the joints
from the T-pose mesh itself, binds the mesh with Blender's automatic (bone heat)
weights and exports a skinned .glb the game drives with its own move data.

    blender -b -P rig_for_game.py -- <fighter.fbx | folder> <out folder> [--poses <render folder>]

Input: the welded, 1.8 m, feet-on-floor FBX from kaggle/glb_to_mixamo.py
(Blender axes: Z up, the fighter faces -Y, its left side is +X).
"""
import math
import os
import sys

import bpy
from mathutils import Matrix, Vector

JOINTS = ["hip", "sp", "ch", "neck", "hd", "lclav", "rclav", "ls", "le", "lhand", "rs", "re", "rhand", "lh", "lk", "lf", "rh", "rk", "rf"]


def median(xs):
    xs = sorted(xs)
    return xs[len(xs) // 2] if xs else 0.0


def landmarks(verts, gloves=False):
    """Joint positions from a T-pose mesh (list of Vector, Z up, facing -Y)."""
    H = max(v.z for v in verts)
    J = {}

    def band(cond):
        return [v for v in verts if cond(v)]

    # Surface vertex density varies with seams, embroidery and decimation.
    # Bisect trimmed section bounds instead of taking the median surface point.
    def mid(vs, axis):
        values = sorted(v[axis] for v in vs)
        k = len(values) // 30
        return (values[k] + values[-1-k]) * 0.5

    def torso(z):
        section = band(lambda v: abs(v.x) < .068*H and abs(v.z-z) < .015*H)
        return Vector((0, mid(section, 1), z))

    tips = [max(sign*v.x for v in verts) for sign in (1,-1)]
    width = max(abs(v.x) for v in verts if .62*H < v.z < .665*H)
    shoulder = min(.128*H, max(.101*H, .56*width + .052*H))
    for (sign, L), tip in zip(((1,"l"),(-1,"r")),tips):
        def arm(x):
            section = band(lambda v: abs(sign*v.x-x)<.013*H and .71*H<v.z<.87*H)
            return Vector((sign*x, mid(section,1), mid(section,2)))
        # The boxing glove flares forward at the thumb. Fit the cuff proximal to it.
        wrist = tip - (.124 if gloves else .101)*H
        S = arm(shoulder)
        outer = arm(shoulder+.043*H)
        S.z = outer.z
        S.y = (S.y + outer.y)*.5
        J[L+"s"] = S
        J[L+"e"] = arm(shoulder+.535*(wrist-shoulder))
        W = J[L+"hand"] = arm(wrist)
        J[L+"az"] = W.z
        J[L+"tip"] = W + (W-J[L+"e"]).normalized()*(tip-wrist)
        def leg(z):
            section = band(lambda v: sign*v.x>.008*H and abs(v.z-z)<.01*H)
            return Vector((mid(section,0),mid(section,1),z))
        knee = J[L+"k"] = leg(.269*H)
        ankle = J[L+"f"] = leg(.065*H)
        ankle.z = .05*H
        toe = min(v.y for v in verts if sign*v.x>0 and v.z<.035*H)
        J[L+"toe"] = Vector((ankle.x, toe, .018*H))
        hip = torso(.497*H)
        hip.x = sign * min(.068*H, max(.051*H, abs(knee.x)*.82))
        J[L+"h"] = hip
    sz = (J["ls"].z+J["rs"].z)*.5
    J["hip"] = torso(.53*H)
    J["ch"] = torso(sz-.122*H)
    J["sp"] = J["hip"].lerp(J["ch"],.315)
    J["neck"] = torso(sz+.015*H)
    J["hd"] = torso(.868*H)
    J["top"] = Vector((0,J["hd"].y,H))
    for sign,L in ((1,"l"),(-1,"r")):
        J[L+"clav"] = J["neck"] + Vector((sign*.018*H,0,-.022*H))
    return J


FIST_KNUCKLE = 0.45     # knuckle line, as a fraction of wrist-to-fingertip
FIST_CURL = 4.6         # radians the fingers wrap toward the palm (about 265 degrees: tips tuck in)


def make_fists(mesh, J, H, palm_down=True):
    """The generated models have open hands and no finger bones, so the fingers are curled into fists in the
    mesh itself, before binding: every vertex of a hand past the knuckle line is bent progressively toward the
    palm about a line across the knuckles (a bend deformer), so the fingers wrap round like closed fingers.
    T-pose hands lie along +-X; the palm faces down (-Z) unless palm_down is False (then forward, -Y)."""
    import bmesh
    back = Vector((0, 0, 1)) if palm_down else Vector((0, 1, 0))       # back-of-hand direction
    me = mesh.data
    mw, mwi = mesh.matrix_world, mesh.matrix_world.inverted()
    moved = 0
    for s, L in ((1, "l"), (-1, "r")):
        W = J[L + "hand"]
        T = J[L + "tip"]
        u = Vector((s,0,0))
        Lh = (T - W).length
        aK = FIST_KNUCKLE * Lh
        K = W + u * aK
        r0 = (Lh - aK) / FIST_CURL
        C = K - back * r0
        az = J[L + "az"]
        for v in me.vertices:
            p = mw @ v.co
            if s * p.x < s * W.x - 0.01 * H or abs(p.z - az) > 0.09 * H or abs(p.y - T.y) > 0.09 * H:
                continue                                                  # not this hand
            a = (p - W).dot(u)
            if a <= aK:
                continue
            h = (p - K).dot(back)
            lat = (p - K) - u * (a - aK) - back * h                       # across the knuckles: unchanged
            phi = (a - aK) / r0
            rad = max(r0 + h, 0.2 * r0)
            q = C + lat + (u * math.sin(phi) + back * math.cos(phi)) * rad
            v.co = mwi @ q
            moved += 1
    me.update()
    return moved


def render_hands(mesh, J, out_png):
    """Close-up of both hands (top and front) to check the fists."""
    sc = bpy.context.scene
    sc.render.engine = "BLENDER_WORKBENCH"
    sc.display.shading.light = "STUDIO"
    sc.display.shading.color_type = "TEXTURE"
    sc.render.resolution_x, sc.render.resolution_y = 800, 400
    cam = bpy.data.objects.new("hcam", bpy.data.cameras.new("hcam"))
    sc.collection.objects.link(cam)
    sc.camera = cam
    cam.data.type = "ORTHO"
    cam.data.ortho_scale = abs(J["ltip"].x - J["rtip"].x) * 1.05
    shots = []
    for view, loc, rot in (("front", (0, -6, J["laz"]), (math.pi / 2, 0, 0)), ("top", (0, J["ltip"].y, J["laz"] + 6), (0, 0, 0))):
        cam.location = loc
        cam.rotation_euler = rot
        f = out_png.replace(".png", f"_{view}.png")
        sc.render.filepath = f
        bpy.ops.render.render(write_still=True)
        shots.append(f)
    return shots


def build_armature(J):
    arm = bpy.data.armatures.new("rig")
    ob = bpy.data.objects.new("rig", arm)
    bpy.context.scene.collection.objects.link(ob)
    bpy.context.view_layer.objects.active = ob
    bpy.ops.object.mode_set(mode="EDIT")
    eb = arm.edit_bones
    spec = {  # name: (head, tail, parent)
        "hip": (J["hip"], J["sp"], None),
        "sp": (J["sp"], J["ch"], "hip"),
        "ch": (J["ch"], J["neck"], "sp"),
        "neck": (J["neck"], J["hd"], "ch"),
        "hd": (J["hd"], J["top"], "neck"),
        "lclav": (J["lclav"], J["ls"], "ch"),
        "rclav": (J["rclav"], J["rs"], "ch"),
        "lh": (J["lh"], J["lk"], "hip"), "lk": (J["lk"], J["lf"], "lh"), "lf": (J["lf"], J["ltoe"], "lk"),
        "rh": (J["rh"], J["rk"], "hip"), "rk": (J["rk"], J["rf"], "rh"), "rf": (J["rf"], J["rtoe"], "rk"),
        "ls": (J["ls"], J["le"], "lclav"), "le": (J["le"], J["lhand"], "ls"), "lhand": (J["lhand"], J["ltip"], "le"),
        "rs": (J["rs"], J["re"], "rclav"), "re": (J["re"], J["rhand"], "rs"), "rhand": (J["rhand"], J["rtip"], "re"),
    }
    for name in JOINTS:
        h, t, p = spec[name]
        b = eb.new(name)
        b.head, b.tail = h, t
        if p:
            b.parent = eb[p]
            b.use_connect = False
    bpy.ops.object.mode_set(mode="OBJECT")
    return ob


def add_correctives(mesh, armob, J, H):
    """Half-angle bones preserve joint volume. Spread wrist roll up the forearm."""
    bpy.context.view_layer.objects.active = armob
    bpy.ops.object.mode_set(mode="EDIT")
    eb = armob.data.edit_bones
    for L in "lr":
        for suffix, src in (("elbow","e"),("knee","k"),("roll","e"),("deltoid","s"),
                            ("bicep","s"),("brachial","s"),("thigh","h")):
            base = eb[L+src]
            b = eb.new(L+suffix)
            b.head, b.tail, b.roll = base.head, base.tail, base.roll
            b.parent = base.parent
    bpy.ops.object.mode_set(mode="OBJECT")
    groups = mesh.vertex_groups
    for L in "lr":
        for suffix in ("elbow","knee","roll","deltoid","bicep","brachial","thigh"):
            groups.new(name=L+suffix)
    import numpy as np
    names = [g.name for g in groups]
    vertices = mesh.data.vertices
    xyz = np.array([mesh.matrix_world @ v.co for v in vertices])
    weights = np.zeros((len(vertices), len(groups)))
    for v in vertices:
        for g in v.groups:
            weights[v.index,g.group] = g.weight

    def smooth(a,b,x):
        t = np.clip((x-a)/(b-a),0,1)
        return t*t*(3-2*t)

    def along(a,b):
        axis = np.array(J[b]-J[a])
        return (xyz-np.array(J[a])) @ axis / (axis @ axis)

    # Restrict heat diffusion through the torso and across the groin.
    z = xyz[:,2]/H
    for L,sign in (("l",1),("r",-1)):
        x = sign*xyz[:,0]/H
        def col(suffix):
            return weights[:,names.index(L+suffix)]
        col("h")[:] *= (1-smooth(.515,.59,z))*smooth(-.065,.065,x)
        # Keep the ribs anchored when an arm swings above the head.
        height = (xyz[:,2]-J[L+"s"].z)/H
        lateral = smooth(.108,.145,x)
        col("s")[:] *= np.maximum(lateral,smooth(-.094,-.033,height))*smooth(.05,.105,x)
        col("clav")[:] *= smooth(.63,.745,z)*smooth(-.03,.055,x)
        for parent,child,helper,width in (("s","e","elbow",.058),("h","k","knee",.069)):
            t = along(L+parent,L+child)
            share = .78*np.maximum(0,1-((t-1)*(J[L+child]-J[L+parent]).length/(width*H))**2)**2
            col(helper)[:] = (col(parent)+col(child))*share
            col(parent)[:] *= 1-share
            col(child)[:] *= 1-share
        for src,tail,helper,start,end in (("h","k","thigh",.29,.80),("e","hand","roll",.16,.93)):
            share = smooth(start,end,along(L+src,L+tail))
            if helper!="roll":
                share = 1-share
            col(helper)[:] = col(src)*share
            col(src)[:] *= 1-share

    # Loose shorts and belts form a single surface between the thighs.
    # Keep the waistband on the pelvis and spread the transition across
    # both legs. Avoid a hard left/right seam down the garment centre.
    waist = smooth(.36,.52,z)*(1-smooth(.505,.59,z))
    centre = 1-smooth(.0,.085,np.abs(xyz[:,0])/H)
    pelvis = weights[:,names.index("hip")]
    for L in "lr":
        for suffix in ("h","thigh"):
            w = weights[:,names.index(L+suffix)]
            share = w*waist*(.22+.56*centre)
            pelvis += share
            w -= share
    spine = weights[:,names.index("sp")]
    share = spine*(1-smooth(.49,.56,z))
    pelvis += share
    spine -= share
    sums = weights.sum(axis=1,keepdims=True)
    if not np.all(np.isfinite(sums) & (sums > 0)):
        raise RuntimeError("Regional mask removed all influences from a vertex")
    weights /= sums

    # Smooth on the welded surface so adjacent limbs cannot transfer weights.
    edges = np.array([e.vertices[:] for e in mesh.data.edges])
    a,b = edges.T
    src,dst = np.r_[a,b],np.r_[b,a]
    coeff = 1/np.maximum(.003,np.linalg.norm(xyz[src]-xyz[dst],axis=1))
    coeff /= np.bincount(dst,coeff)[dst]
    for _ in range(8):
        for w in weights.T:
            w[:] = .5*w + .5*np.bincount(dst,coeff*w[src],minlength=len(w))
    # Split AFTER smoothing. Adjacent rings should interpolate between
    # neighbouring rotations only, never directly from zero to a half turn.
    for L in "lr":
        arm = weights[:,names.index(L+"s")].copy()
        t = along(L+"s",L+"e")
        knots = (.045,.32,.60,.88)
        rest = arm
        for i,suffix in enumerate(("deltoid","bicep","brachial")):
            u = np.clip((t-knots[i])/(knots[i+1]-knots[i]),0,1)
            share = arm*u
            weights[:,names.index(L+suffix)] = rest-share
            rest = share
        weights[:,names.index(L+"s")] = rest
    # Fade out tied influences before the four-weight glTF cutoff. Otherwise
    # two neighbouring vertices can abruptly swap a thigh for a shoulder.
    cutoff = np.partition(weights,-5,axis=1)[:, -5,None]
    weights = np.maximum(0,weights-cutoff)
    sums = weights.sum(axis=1,keepdims=True)
    if not np.all(np.isfinite(sums) & (sums > 0)):
        raise RuntimeError("Unbound vertex after regional weight filtering")
    weights /= sums
    for group in groups:
        group.remove(list(range(len(vertices))))
        for i in np.flatnonzero(weights[:,group.index]):
            group.add([int(i)],float(weights[i,group.index]),"REPLACE")


def weightless(mesh):
    return sum(1 for v in mesh.data.vertices if sum(g.weight for g in v.groups) < 1e-4)


def rig(src, out_dir):
    name = os.path.splitext(os.path.basename(src))[0]
    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.ops.import_scene.fbx(filepath=src)
    mesh = [o for o in bpy.context.scene.objects if o.type == "MESH"][0]
    verts = [mesh.matrix_world @ v.co for v in mesh.data.vertices]
    J = landmarks(verts, name == "boxing")
    H = max(v.z for v in verts)
    fist_verts = make_fists(mesh, J, H) if FISTS and name != "boxing" else 0
    if HAND_SHOTS:
        render_hands(mesh, J, os.path.join(HAND_SHOTS, f"{name}_hands.png"))
    armob = build_armature(J)
    bpy.ops.object.select_all(action="DESELECT")
    mesh.select_set(True)
    armob.select_set(True)
    bpy.context.view_layer.objects.active = armob
    bpy.ops.object.parent_set(type="ARMATURE_AUTO")
    bad = weightless(mesh)
    method = "heat"
    if bad > 0.01 * len(mesh.data.vertices):  # bone heat failed for part of the mesh: fall back to envelopes
        for g in list(mesh.vertex_groups):
            mesh.vertex_groups.remove(g)
        mesh.modifiers.clear()
        mesh.parent = None
        bpy.ops.object.select_all(action="DESELECT")
        mesh.select_set(True)
        armob.select_set(True)
        bpy.context.view_layer.objects.active = armob
        bpy.ops.object.parent_set(type="ARMATURE_ENVELOPE")
        method, bad = "envelope", weightless(mesh)
    if bad:
        raise RuntimeError(f"{bad} vertices without weights")
    add_correctives(mesh, armob, J, H)
    mesh.name = name
    os.makedirs(out_dir, exist_ok=True)
    glb = os.path.join(out_dir, f"{name}.glb")
    bpy.ops.object.select_all(action="SELECT")
    bpy.ops.export_scene.gltf(filepath=glb, export_format="GLB", use_selection=True, export_skins=True,
                              export_animations=False, export_yup=True, export_apply=False)
    info = {"name": name, "glb": glb, "weights": method, "unweighted_verts": bad, "fist_verts": fist_verts,
            "joints": {k: [round(c, 3) for c in J[k]] for k in ("hip", "ls", "le", "lhand", "lh", "lk", "lf", "hd")}}
    return info, mesh, armob


def rotate_world(armob, bone, axis, deg):
    """Rotate a pose bone about a world axis through its head (children follow)."""
    pb = armob.pose.bones[bone]
    bpy.context.view_layer.update()
    m = armob.matrix_world @ pb.matrix
    head = m.to_translation()
    R = Matrix.Translation(head) @ Matrix.Rotation(math.radians(deg), 4, axis) @ Matrix.Translation(-head)
    pb.matrix = armob.matrix_world.inverted() @ (R @ m)
    bpy.context.view_layer.update()


def render_poses(name, mesh, armob, out_dir):
    """Rest, guard and kick snapshots to eyeball the weights."""
    sc = bpy.context.scene
    sc.render.engine = "BLENDER_WORKBENCH"
    sc.display.shading.light = "FLAT"
    sc.display.shading.color_type = "TEXTURE"
    sc.render.resolution_x, sc.render.resolution_y = 600, 600
    sc.world = bpy.data.worlds.new("w")
    sc.world.color = (0.85, 0.85, 0.85)
    cam = bpy.data.objects.new("cam", bpy.data.cameras.new("cam"))
    sc.collection.objects.link(cam)
    sc.camera = cam
    cam.data.type = "ORTHO"
    cam.data.ortho_scale = 2.3
    cam.data.clip_end = 100
    X, Y, Z = Vector((1, 0, 0)), Vector((0, 1, 0)), Vector((0, 0, 1))
    poses = {
        "rest": [],
        "guard": [("ls", Z, -80), ("ls", X, 70), ("le", X, 100), ("rs", Z, 80), ("rs", X, 70), ("re", X, 100),
                  ("lh", X, 20), ("lk", X, -30), ("rh", X, -15), ("rk", X, -20), ("sp", X, 10)],
        "kick": [("ls", Z, -60), ("le", X, 90), ("rs", Z, 60), ("re", X, 90),
                 ("rh", X, 85), ("rk", X, -40), ("sp", X, -15), ("hd", Z, 20)],
    }
    for pname, ops in poses.items():
        for pb in armob.pose.bones:
            pb.matrix_basis = Matrix()
        bpy.context.view_layer.update()
        for bone, axis, deg in ops:
            rotate_world(armob, bone, axis, deg)
        for view, ang in (("front", 0), ("side", 90)):
            a = math.radians(ang)
            cam.location = (10 * math.sin(a), -10 * math.cos(a), 0.95)
            cam.rotation_euler = (math.pi / 2, 0, a)
            sc.render.filepath = os.path.join(out_dir, f"{name}_{pname}_{view}.png")
            bpy.ops.render.render(write_still=True)


FISTS = True
HAND_SHOTS = None


def main():
    global FISTS, HAND_SHOTS
    a = sys.argv[sys.argv.index("--") + 1:]
    if "--no-fists" in a:
        FISTS = False
        a.remove("--no-fists")
    if "--hand-shots" in a:
        i = a.index("--hand-shots")
        HAND_SHOTS = a[i + 1]
        os.makedirs(HAND_SHOTS, exist_ok=True)
        del a[i:i + 2]
    poses_dir = None
    if "--poses" in a:
        i = a.index("--poses")
        poses_dir = a[i + 1]
        del a[i:i + 2]
    src, out_dir = a[0], a[1]
    files = sorted(os.path.join(src, f) for f in os.listdir(src) if f.endswith(".fbx")) if os.path.isdir(src) else [src]
    for f in files:
        try:
            info, mesh, armob = rig(f, out_dir)
            print("RIG_OK", info, flush=True)
            if poses_dir:
                render_poses(info["name"], mesh, armob, poses_dir)
        except Exception as e:
            import traceback
            traceback.print_exc()
            print("RIG_FAIL", os.path.basename(f), type(e).__name__, e, flush=True)


main()
