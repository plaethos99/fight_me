"""
GLB from TRELLIS.2 -> files Mixamo's auto-rigger accepts. Run with Blender (no window opens):

  "C:/Users/Admin/Downloads/3d/tools/blender-4.2.23-windows-x64/blender.exe" -b -P glb_to_mixamo.py -- <model.glb or folder> [output folder]

For each .glb it writes, in the output folder (default: next to the .glb):
  <name>.fbx          upload this to mixamo.com (textures embedded)
  <name>_obj.zip      fallback upload: OBJ + MTL + PNG textures
The model is joined into one mesh, stood on the floor (feet at 0), centred and scaled to 1.80 m.
"""
import glob
import os
import sys
import zipfile

import bpy
from mathutils import Matrix, Vector

TARGET_HEIGHT = 1.80


MAX_FACES = 0  # --faces N: reduce heavier meshes to about N faces (0 = keep all)


def args():
    global MAX_FACES
    a = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
    if "--faces" in a:
        i = a.index("--faces")
        MAX_FACES = int(a[i + 1])
        del a[i:i + 2]
    if not a:
        raise SystemExit("usage: blender -b -P glb_to_mixamo.py -- <model.glb|folder> [output folder] [--faces N]")
    src = os.path.abspath(a[0])
    files = (sorted(f for f in glob.glob(os.path.join(src, "*.glb")) if not f.endswith("_shape.glb"))
             if os.path.isdir(src) else [src])
    out = os.path.abspath(a[1]) if len(a) > 1 else (src if os.path.isdir(src) else os.path.dirname(src))
    return files, out


def _pixels(img, w, h):
    import array
    buf = array.array("f", [0.0]) * (w * h * 4)
    img.pixels.foreach_get(buf)
    return buf


def convert(glb, out_dir):
    name = os.path.splitext(os.path.basename(glb))[0]
    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.ops.import_scene.gltf(filepath=glb)

    meshes = [o for o in bpy.context.scene.objects if o.type == "MESH"]
    if not meshes:
        raise RuntimeError("no mesh in the file")
    for o in meshes:  # keep each mesh where it is, without its parent empties
        mw = o.matrix_world.copy()
        o.parent = None
        o.matrix_world = mw
    for o in list(bpy.context.scene.objects):
        if o.type != "MESH":
            bpy.data.objects.remove(o, do_unlink=True)

    bpy.ops.object.select_all(action="DESELECT")
    for o in meshes:
        o.select_set(True)
    bpy.context.view_layer.objects.active = meshes[0]
    if len(meshes) > 1:
        bpy.ops.object.join()
    obj = bpy.context.view_layer.objects.active
    obj.name = obj.data.name = name
    bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)
    # Textured GLBs split the mesh along every UV seam (glTF needs one UV per vertex), e.g. Hunyuan's
    # mma.glb = 375 loose pieces. Mixamo's auto-rigger fails on that ("Unknown error while generating
    # motion"), so weld the seams again. Blender keeps UVs per face corner, so the texture is unchanged.
    import bmesh
    bm = bmesh.new()
    bm.from_mesh(obj.data)
    before = len(bm.verts)
    bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=1e-5 * max(obj.dimensions))
    welded = before - len(bm.verts)
    bm.to_mesh(obj.data)
    bm.free()
    obj.data.update()
    print(f"welded {welded} seam vertices")
    if MAX_FACES and len(obj.data.polygons) > MAX_FACES:  # lighter mesh for the game; UVs are kept
        m = obj.modifiers.new("reduce", "DECIMATE")
        m.ratio = MAX_FACES / len(obj.data.polygons)
        bpy.ops.object.modifier_apply(modifier=m.name)

    # feet on the floor, centred, 1.80 m tall
    zs = [v.co for v in obj.data.vertices]
    lo = Vector((min(v.x for v in zs), min(v.y for v in zs), min(v.z for v in zs)))
    hi = Vector((max(v.x for v in zs), max(v.y for v in zs), max(v.z for v in zs)))
    height = hi.z - lo.z
    if height <= 0:
        raise RuntimeError("the mesh has no height")
    s = TARGET_HEIGHT / height
    obj.data.transform(Matrix.Scale(s, 4) @ Matrix.Translation(-Vector(((lo.x + hi.x) / 2, (lo.y + hi.y) / 2, lo.z))))
    obj.data.update()

    # TRELLIS exports Metallic=1, which renders skin and cloth almost black in game engines
    for m in bpy.data.materials:
        if m.use_nodes:
            for n in m.node_tree.nodes:
                if n.type == "BSDF_PRINCIPLED":
                    n.inputs["Metallic"].default_value = 0.0

    # textures packed in the GLB -> PNG files the exporters can copy/embed
    tex_dir = os.path.join(out_dir, f"{name}_textures")
    os.makedirs(tex_dir, exist_ok=True)
    for i, img in enumerate(bpy.data.images):
        if img.type != "IMAGE" or not img.packed_file:
            continue
        data = bytes(img.packed_file.data)
        ext = ".png" if data[:4] == b"\x89PNG" else ".jpg" if data[:2] == b"\xff\xd8" else ".webp" if data[8:12] == b"WEBP" else ".png"
        safe = "".join(c if c.isalnum() or c in "-_" else "_" for c in (img.name or f"tex{i}"))
        if ext == ".webp":  # the HF Space's GLBs use WebP textures; Mixamo and many FBX readers need PNG
            png = os.path.join(tex_dir, safe + ".png")
            w, h = img.size
            new = bpy.data.images.new(safe + "_png", w, h, alpha=True)
            new.colorspace_settings.name = img.colorspace_settings.name
            new.pixels.foreach_set(_pixels(img, w, h))
            new.filepath_raw = png
            new.file_format = "PNG"
            new.save()
            img.user_remap(new)  # materials now use the PNG file
            continue
        path = os.path.join(tex_dir, safe + ext)
        with open(path, "wb") as f:
            f.write(data)
        # Drop the packed copy so the image reads the file just written. Don't unpack with USE_ORIGINAL:
        # it writes to the GLB's image name (e.g. "textured.jpg") in the current folder and then REUSES
        # that file for every later model with the same image name, so all models got the first one's texture.
        img.unpack(method="REMOVE")
        img.filepath = path  # the exporters copy / embed this file
        img.reload()

    fbx = os.path.join(out_dir, f"{name}.fbx")
    bpy.ops.export_scene.fbx(filepath=fbx, use_selection=False, object_types={"MESH"},
                             path_mode="COPY", embed_textures=True, mesh_smooth_type="FACE")

    obj_dir = os.path.join(out_dir, f"{name}_obj")
    os.makedirs(obj_dir, exist_ok=True)
    obj_path = os.path.join(obj_dir, f"{name}.obj")
    bpy.ops.wm.obj_export(filepath=obj_path, export_materials=True, path_mode="COPY",
                          export_selected_objects=False)
    zpath = os.path.join(out_dir, f"{name}_obj.zip")
    with zipfile.ZipFile(zpath, "w", zipfile.ZIP_DEFLATED) as z:
        for f in os.listdir(obj_dir):
            z.write(os.path.join(obj_dir, f), f)

    return {"name": name, "fbx": fbx, "obj_zip": zpath, "faces": len(obj.data.polygons),
            "height_m": round(TARGET_HEIGHT, 2), "scaled_by": round(s, 3)}


files, out_dir = args()
os.makedirs(out_dir, exist_ok=True)
for f in files:
    try:
        r = convert(f, out_dir)
        print(f"MIXAMO_OK {r}")
    except Exception as e:
        print(f"MIXAMO_FAIL {os.path.basename(f)}: {type(e).__name__}: {e}")
