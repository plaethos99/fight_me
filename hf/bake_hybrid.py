"""
Hunyuan3D 2.1 shape + TRELLIS v1 colours -> one textured .glb (free hybrid). Run with Blender:

  blender.exe -b -P hf/bake_hybrid.py -- <trellis_textured.glb> <hunyuan_shape.glb> <out.glb> [faces=30000] [texture=2048]

Steps: lines the two models up by their bounding boxes, reduces the Hunyuan mesh to <faces>, gives it UVs,
and bakes the TRELLIS base colour onto it (Cycles "selected to active", colour only, no lighting).
Prints HYBRID_OK with the share of texture pixels the bake could not reach (they are filled by margin bleed).
"""
import os
import sys

import bpy
from mathutils import Matrix, Vector

a = sys.argv[sys.argv.index("--") + 1:]
SRC, SHAPE, OUT = (os.path.abspath(p) for p in a[:3])
FACES = int(a[3]) if len(a) > 3 else 30000
TEX = int(a[4]) if len(a) > 4 else 2048


def import_joined(path):
    before = set(bpy.data.objects)
    bpy.ops.import_scene.gltf(filepath=path)
    new = [o for o in bpy.data.objects if o not in before]
    meshes = [o for o in new if o.type == "MESH"]
    for o in meshes:
        mw = o.matrix_world.copy()
        o.parent = None
        o.matrix_world = mw
    for o in new:
        if o.type != "MESH":
            bpy.data.objects.remove(o, do_unlink=True)
    bpy.ops.object.select_all(action="DESELECT")
    for o in meshes:
        o.select_set(True)
    bpy.context.view_layer.objects.active = meshes[0]
    if len(meshes) > 1:
        bpy.ops.object.join()
    obj = bpy.context.view_layer.objects.active
    bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)
    return obj


def bbox(obj):
    vs = [v.co for v in obj.data.vertices]
    lo = Vector([min(v[i] for v in vs) for i in range(3)])
    hi = Vector([max(v[i] for v in vs) for i in range(3)])
    return lo, hi


bpy.ops.wm.read_factory_settings(use_empty=True)
src = import_joined(SRC)
src.name = "trellis_src"
for slot in src.material_slots:  # TRELLIS exports Metallic=1, which makes a diffuse-colour bake black
    if slot.material and slot.material.use_nodes:
        for n in slot.material.node_tree.nodes:
            if n.type == "BSDF_PRINCIPLED":
                n.inputs["Metallic"].default_value = 0.0
dst = import_joined(SHAPE)
dst.name = "hybrid"

# line the shape up with the textured model: same bounding box on every axis
slo, shi = bbox(src)
dlo, dhi = bbox(dst)
scale = Vector([(shi[i] - slo[i]) / (dhi[i] - dlo[i]) for i in range(3)])
dst.data.transform(Matrix.Translation(slo) @ Matrix.Diagonal(scale.to_4d()) @ Matrix.Translation(-dlo))
dst.data.update()
height = shi.z - slo.z
print("HYBRID_ALIGN per-axis scale", tuple(round(s, 4) for s in scale), "height", round(height, 3))

# lighter mesh for the game, then UVs
bpy.ops.object.select_all(action="DESELECT")
dst.select_set(True)
bpy.context.view_layer.objects.active = dst
if len(dst.data.polygons) > FACES:
    m = dst.modifiers.new("dec", "DECIMATE")
    m.ratio = FACES / len(dst.data.polygons)
    bpy.ops.object.modifier_apply(modifier=m.name)
dst.data.materials.clear()
for uv in list(dst.data.uv_layers):
    dst.data.uv_layers.remove(uv)
dst.data.uv_layers.new(name="UVMap")
bpy.ops.object.mode_set(mode="EDIT")
bpy.ops.mesh.select_all(action="SELECT")
bpy.ops.uv.smart_project(angle_limit=1.15, island_margin=0.004)
bpy.ops.object.mode_set(mode="OBJECT")
bpy.ops.object.shade_smooth()

# target material: base colour from the baked image
img = bpy.data.images.new("hybrid_basecolor", TEX, TEX, alpha=False)
mat = bpy.data.materials.new("hybrid")
mat.use_nodes = True
nt = mat.node_tree
bsdf = nt.nodes["Principled BSDF"]
bsdf.inputs["Roughness"].default_value = 0.7
tex = nt.nodes.new("ShaderNodeTexImage")
tex.image = img
nt.links.new(tex.outputs["Color"], bsdf.inputs["Base Color"])
nt.nodes.active = tex
dst.data.materials.append(mat)

# bake colour only, from the TRELLIS model onto the new shape
sc = bpy.context.scene
sc.render.engine = "CYCLES"
sc.cycles.device = "CPU"
sc.cycles.samples = 4
bk = sc.render.bake
bk.use_selected_to_active = True
bk.cage_extrusion = 0.02 * height
bk.max_ray_distance = 0.06 * height
bk.margin = 16
bk.use_pass_direct = False
bk.use_pass_indirect = False
bk.use_pass_color = True
bpy.ops.object.select_all(action="DESELECT")
src.select_set(True)
dst.select_set(True)
bpy.context.view_layer.objects.active = dst
bpy.ops.object.bake(type="DIFFUSE", pass_filter={"COLOR"}, use_selected_to_active=True,
                    cage_extrusion=bk.cage_extrusion, max_ray_distance=bk.max_ray_distance, margin=16)

png = os.path.splitext(OUT)[0] + "_basecolor.png"
img.filepath_raw = png
img.file_format = "PNG"
img.save()
img.pack()

# report pixels the bake could not reach (still pure black after margin)
import array
px = array.array("f", [0.0]) * (TEX * TEX * 4)
img.pixels.foreach_get(px)
black = sum(1 for i in range(0, len(px), 4) if px[i] + px[i + 1] + px[i + 2] < 0.004)  # includes unused UV space

bpy.data.objects.remove(src, do_unlink=True)
bpy.ops.object.select_all(action="DESELECT")
dst.select_set(True)
bpy.ops.export_scene.gltf(filepath=OUT, export_format="GLB", use_selection=True, export_image_format="AUTO")
print(f"HYBRID_OK {OUT} faces={len(dst.data.polygons)} texture={png} black_pixels={black / (TEX * TEX):.1%}")
