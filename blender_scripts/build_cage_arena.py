"""Build the FIGHT ME MMA cage arena in Blender and export it as a GLB for Godot.

Run (Blender 5.2 portable):
  blender.exe -b --factory-startup -P build_cage_arena.py -- <out.glb> [preview.png]

Sizes follow the web game (index.html, ARENA section): octagon radius 6.6 m, fence 1.8 m,
8 tiers of stands from 9.6 m, crowd of ~760, overhead truss at 10.5 m.
Coordinates: helper G(x, y, z) takes game/Godot coordinates (Y up, fighters face +-X, camera on +Z)
and returns Blender coordinates (Z up); the glTF exporter converts back (Blender Y -> -Z).
Object names matter: Godot fades FencePanel_i / Rail_i / Post_i / Pad_i near the camera
and gives Crowd a bobbing shader (vertex colour RGB = shirt/skin colour, alpha = phase).
"""
import bpy, bmesh, math, random, sys, os
import numpy as np
from mathutils import Vector, Matrix

argv = sys.argv[sys.argv.index('--') + 1:] if '--' in sys.argv else []
OUT = argv[0] if argv else os.path.join(os.path.dirname(__file__), '..', 'godot', 'arena', 'cage_arena.glb')
PREVIEW = argv[1] if len(argv) > 1 else ''
os.makedirs(os.path.dirname(os.path.abspath(OUT)), exist_ok=True)
TEXDIR = os.path.join(os.path.dirname(os.path.abspath(OUT)), 'textures')
os.makedirs(TEXDIR, exist_ok=True)

R_OCT = 6.6
random.seed(7)
rng = np.random.default_rng(7)

def G(x, y, z):
    return Vector((x, -z, y))

# ---------------------------------------------------------------- scene reset
bpy.ops.wm.read_factory_settings(use_empty=True)
scene = bpy.context.scene

def link(obj):
    scene.collection.objects.link(obj)
    return obj

def mesh_obj(name, bm, mat=None):
    me = bpy.data.meshes.new(name)
    bm.to_mesh(me)
    bm.free()
    ob = bpy.data.objects.new(name, me)
    if mat:
        me.materials.append(mat)
    return link(ob)

def shade_smooth(ob, on=True):
    for p in ob.data.polygons:
        p.use_smooth = on

# ---------------------------------------------------------------- materials
def principled(mat):
    return next(n for n in mat.node_tree.nodes if n.type == 'BSDF_PRINCIPLED')

def mat_basic(name, rgb, rough=.6, metal=0., emit=None, emit_strength=1., alpha=None):
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    b = principled(m)
    b.inputs['Base Color'].default_value = (*rgb, 1)
    b.inputs['Roughness'].default_value = rough
    b.inputs['Metallic'].default_value = metal
    if emit:
        b.inputs['Emission Color'].default_value = (*emit, 1)
        b.inputs['Emission Strength'].default_value = emit_strength
    if alpha is not None:
        b.inputs['Alpha'].default_value = alpha
        try:
            m.surface_render_method = 'BLENDED'
        except Exception:
            pass
    return m

def srgb(h):
    """hex 0xRRGGBB -> linear rgb tuple"""
    c = [((h >> s) & 255) / 255 for s in (16, 8, 0)]
    return tuple(v / 12.92 if v <= .04045 else ((v + .055) / 1.055) ** 2.4 for v in c)

def mat_image(name, img, rough=.85, alpha_clip=False):
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    nt = m.node_tree
    b = principled(m)
    b.inputs['Roughness'].default_value = rough
    tex = nt.nodes.new('ShaderNodeTexImage')
    tex.image = img
    nt.links.new(tex.outputs['Color'], b.inputs['Base Color'])
    if alpha_clip:
        # Math "Round" on alpha makes the glTF exporter write alphaMode MASK
        rnd = nt.nodes.new('ShaderNodeMath')
        rnd.operation = 'ROUND'
        nt.links.new(tex.outputs['Alpha'], rnd.inputs[0])
        nt.links.new(rnd.outputs[0], b.inputs['Alpha'])
        try:
            m.surface_render_method = 'DITHERED'
        except Exception:
            pass
    return m

def save_image(name, rgba, w, h):
    img = bpy.data.images.new(name, w, h, alpha=True)
    img.pixels.foreach_set(rgba.astype(np.float32).ravel())
    path = os.path.join(TEXDIR, name + '.png')
    img.filepath_raw = path
    img.file_format = 'PNG'
    img.save()
    return img

# ---------------------------------------------------------------- mat texture (painted with numpy)
def paint_mat(N=2048):
    s = N / 1024                                    # web canvas was 1024
    yy, xx = np.mgrid[0:N, 0:N].astype(np.float32)
    px, py = xx - N / 2, (N / 2 - yy)               # canvas coords, y up (= Blender +Y)
    r = np.hypot(px, py)
    t = np.clip((r - 40 * s) / (N / 2 - 40 * s), 0, 1)[..., None]
    c0, c1 = np.array(srgb(0x33405a)), np.array(srgb(0x141a28))
    img = c0 * (1 - t) + c1 * t
    img = img + rng.random((N, N, 1)) * .012        # canvas speckle
    def over(mask, rgb, a=1.):
        nonlocal img
        m = (mask.astype(np.float32) * a)[..., None]
        img = img * (1 - m) + np.array(rgb) * m
    # octagon outline distance: vertices at PI/8 + k*PI/4, edge normals at k*PI/4
    dots = np.max(np.stack([px * math.cos(k * math.pi / 4) + py * math.sin(k * math.pi / 4) for k in range(8)]), 0)
    ap = lambda rad: rad * s * math.cos(math.pi / 8)
    over(np.abs(dots - ap(490)) < 13 * s, srgb(0xb71c1c))
    over(np.abs(dots - ap(455)) < 2 * s, (1, 1, 1), .33)
    over(np.abs(r - 165 * s) < 2.5 * s, (1, 1, 1), .67)
    over(np.abs(r - 185 * s) < 1 * s, (1, 1, 1), .25)
    over(np.hypot(px + 330 * s, py) < 26 * s, srgb(0x2979ff), .67)   # blue corner (P1 side, -X)
    over(np.hypot(px - 330 * s, py) < 26 * s, srgb(0xff1744), .67)   # red corner (+X)
    rgba = np.concatenate([img, np.ones((N, N, 1), np.float32)], -1)
    return save_image('mat', rgba[::-1], N, N)      # Blender pixel rows start at the bottom

def paint_fence(N=128):
    yy, xx = np.mgrid[0:N, 0:N].astype(np.float32)
    # diamond (chain-link) lines: |x-64| + |y-64| == 64 ring, plus the wrap of the tile
    d = np.abs(np.abs(xx - N / 2) + np.abs(yy - N / 2) - N / 2)
    a = (d < 2.2).astype(np.float32)
    rgba = np.zeros((N, N, 4), np.float32)
    rgba[..., :3] = np.array(srgb(0xc8cdd7))
    rgba[..., 3] = a
    return save_image('fence', rgba, N, N)

# ---------------------------------------------------------------- geometry helpers
def octagon_verts(rad, z=0.):
    return [Vector((math.cos(math.pi / 8 + i * math.pi / 4) * rad, math.sin(math.pi / 8 + i * math.pi / 4) * rad, z)) for i in range(8)]

def prism(name, r_top, r_bot, y_top, y_bot, mat, sides=8, start=math.pi / 8, cap_top=True):
    bm = bmesh.new()
    top = [bm.verts.new((math.cos(start + i * 2 * math.pi / sides) * r_top, math.sin(start + i * 2 * math.pi / sides) * r_top, y_top)) for i in range(sides)]
    bot = [bm.verts.new((math.cos(start + i * 2 * math.pi / sides) * r_bot, math.sin(start + i * 2 * math.pi / sides) * r_bot, y_bot)) for i in range(sides)]
    for i in range(sides):
        j = (i + 1) % sides
        bm.faces.new((bot[i], bot[j], top[j], top[i]))
    if cap_top:
        bm.faces.new(top)
    return mesh_obj(name, bm, mat)

def cylinder(name, rad, h, center, mat, segs=12, axis=None):
    bm = bmesh.new()
    bmesh.ops.create_cone(bm, cap_ends=True, segments=segs, radius1=rad, radius2=rad, depth=h)
    ob = mesh_obj(name, bm, mat)
    if axis is not None:
        ob.rotation_mode = 'QUATERNION'
        ob.rotation_quaternion = Vector((0, 0, 1)).rotation_difference(axis)
    ob.location = center
    shade_smooth(ob)
    return ob

def box(name, size, center, mat, rot_z=0.):
    bm = bmesh.new()
    bmesh.ops.create_cube(bm, size=1)
    bmesh.ops.scale(bm, vec=size, verts=bm.verts)
    ob = mesh_obj(name, bm, mat)
    ob.location = center
    ob.rotation_euler = (0, 0, rot_z)
    return ob

# ---------------------------------------------------------------- arena
M = {
    'base': mat_basic('Base', srgb(0x111111), .6),
    'apron': mat_basic('Apron', srgb(0x0c0d12), .7),
    'floor': mat_basic('Floor', srgb(0x08090d), .35, .3),
    'post': mat_basic('Post', srgb(0x151515), .4, .4),
    'pad': mat_basic('Pad', srgb(0xb71c1c), .7),
    'rail': mat_basic('Rail', srgb(0x222222), .4, .5),
    'truss': mat_basic('Truss', srgb(0x1a1a1a), .4, .6),
    'lamp': mat_basic('Lamp', srgb(0xfff3d6), .5, 0, emit=srgb(0xfff3d6), emit_strength=8),
    'cone': mat_basic('LightCone', srgb(0xffe6b0), 1., 0, emit=srgb(0xffe6b0), emit_strength=.6, alpha=.05),
    'stand': mat_basic('Stand', srgb(0x0f1017), .8),
    'logo': mat_basic('LogoText', (0.9, 0.9, 0.9), .7, 0, emit=(1, 1, 1), emit_strength=.25),
    'logo_sub': mat_basic('LogoSub', srgb(0xffd23f), .7, 0, emit=srgb(0xffd23f), emit_strength=.2),
}
mat_img = paint_mat()
fence_img = paint_fence()
M['mat'] = mat_image('Mat', mat_img, .85)
M['fence'] = mat_image('Fence', fence_img, .5, alpha_clip=True)

# mat top: octagon with planar UVs matching the painted texture
bm = bmesh.new()
rad = R_OCT + .25
vs = [bm.verts.new(v) for v in octagon_verts(rad, 0.001)]
f = bm.faces.new(vs)
uv = bm.loops.layers.uv.new('UVMap')
for loop in f.loops:
    loop[uv].uv = (loop.vert.co.x / rad * .5 + .5, loop.vert.co.y / rad * .5 + .5)
mesh_obj('Mat', bm, M['mat'])

prism('MatBase', R_OCT + .3, R_OCT + .5, 0, -.9, M['base'], cap_top=False)
prism('Apron', R_OCT + 1.6, R_OCT + 1.8, -.055, -.905, M['apron'])
bm = bmesh.new()
bmesh.ops.create_grid(bm, x_segments=1, y_segments=1, size=60)
fl = mesh_obj('ArenaFloor', bm, M['floor'])
fl.location = (0, 0, -.9)

# logo text on the mat ("FIGHT ME" + subtitle), readable from the default camera side (+Z in game)
def text_mesh(name, body, size, y_game_z, mat, bold_offset=0.):
    cu = bpy.data.curves.new(name, 'FONT')
    cu.body = body
    cu.size = size
    cu.align_x = 'CENTER'
    cu.align_y = 'CENTER'
    cu.shear = .2
    cu.offset = bold_offset
    cu.extrude = 0.
    tmp = bpy.data.objects.new(name + '_tmp', cu)
    link(tmp)
    dg = bpy.context.evaluated_depsgraph_get()
    me = bpy.data.meshes.new_from_object(tmp.evaluated_get(dg))
    bpy.data.objects.remove(tmp)
    me.materials.append(mat)
    ob = link(bpy.data.objects.new(name, me))
    ob.location = G(0, .004, y_game_z)
    return ob

S_CANVAS = (R_OCT + .25) * 2 / 1024         # metres per web-canvas pixel
text_mesh('LogoText', 'FIGHT ME', 104 * S_CANVAS * 1.05, 6 * S_CANVAS, M['logo'], bold_offset=.012)
text_mesh('LogoSub', 'M A R T I A L   A R T S   S H O W D O W N', 24 * S_CANVAS * 1.1, 62 * S_CANVAS, M['logo_sub'])

# cage
verts = [G(math.cos(a) * R_OCT, 0, -math.sin(a) * R_OCT) for a in (math.pi / 8 + i * math.pi / 4 for i in range(8))]
for i in range(8):
    a, b = verts[i], verts[(i + 1) % 8]
    cylinder(f'Post_{i}', .07, 2.1, a + Vector((0, 0, 1.05)), M['post'], 10)
    cylinder(f'Pad_{i}', .14, 1.5, a + Vector((0, 0, .85)), M['pad'], 12)
    mid = (a + b) / 2
    ln = (b - a).length
    # fence panel: plane facing the centre, UV repeat like the web (len*5 x 9)
    bm = bmesh.new()
    d = (b - a).normalized()
    p = [a + Vector((0, 0, .1)), b + Vector((0, 0, .1)), b + Vector((0, 0, 1.9)), a + Vector((0, 0, 1.9))]
    vv = [bm.verts.new(x) for x in p]
    fc = bm.faces.new(vv)
    uvl = bm.loops.layers.uv.new('UVMap')
    for lp, uvv in zip(fc.loops, [(0, 0), (ln * 5, 0), (ln * 5, 9), (0, 9)]):
        lp[uvl].uv = uvv
    pan = mesh_obj(f'FencePanel_{i}', bm, M['fence'])
    cylinder(f'Rail_{i}', .045, ln, mid + Vector((0, 0, 1.92)), M['rail'], 8, axis=d)

# overhead truss, lamps, light cones
for i in range(8):
    a = i * math.pi / 4
    box(f'Lamp_{i}', (.7, .7, .12), G(math.cos(a) * 4.2, 10.5, math.sin(a) * 4.2), M['lamp'])
    ab = a + math.pi / 8
    box(f'Truss_{i}', (3.4, .18, .18), G(math.cos(ab) * 4.4, 10.7, math.sin(ab) * 4.4), M['truss'], rot_z=math.pi / 2 - ab)
for i in range(4):
    a = i * math.pi / 2 + math.pi / 4
    bm = bmesh.new()
    bmesh.ops.create_cone(bm, cap_ends=False, segments=24, radius1=3.2, radius2=.3, depth=10.4)
    ob = mesh_obj(f'LightCone_{i}', bm, M['cone'])
    ob.location = G(math.cos(a) * 2.4, 5.3, math.sin(a) * 2.4)
    shade_smooth(ob)

# stands: stepped tiers (top annulus + riser per row)
bm = bmesh.new()
SEG = 64
for row in range(8):
    r = 9.6 + row * 1.15
    y = -.92 + row * .62
    r0, r1 = r - .55, r + .6
    ring_in = [bm.verts.new((math.cos(k * 2 * math.pi / SEG) * r0, math.sin(k * 2 * math.pi / SEG) * r0, y)) for k in range(SEG)]
    ring_out = [bm.verts.new((math.cos(k * 2 * math.pi / SEG) * r1, math.sin(k * 2 * math.pi / SEG) * r1, y)) for k in range(SEG)]
    ring_low = [bm.verts.new((math.cos(k * 2 * math.pi / SEG) * r0, math.sin(k * 2 * math.pi / SEG) * r0, y - .62)) for k in range(SEG)]
    for k in range(SEG):
        j = (k + 1) % SEG
        bm.faces.new((ring_in[k], ring_out[k], ring_out[j], ring_in[j]))
        bm.faces.new((ring_low[k], ring_in[k], ring_in[j], ring_low[j]))
bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
mesh_obj('Stands', bm, M['stand'])

# crowd: one mesh, per-vertex colour (RGB) and bob phase (A)
crowd_mat = bpy.data.materials.new('Crowd')
crowd_mat.use_nodes = True
nt = crowd_mat.node_tree
cb = principled(crowd_mat)
cb.inputs['Roughness'].default_value = .9
ca = nt.nodes.new('ShaderNodeVertexColor')
ca.layer_name = 'Col'
nt.links.new(ca.outputs['Color'], cb.inputs['Base Color'])

bm = bmesh.new()
col = bm.loops.layers.color.new('Col')
skins = [0x8d5524, 0xc68642, 0xe0ac69, 0xf1c27d, 0x5c3a21, 0xffdbac]
import colorsys
n = 0
for row in range(8):
    if n >= 760:
        break
    r = 9.6 + row * 1.15
    yb = -.7 + row * .62
    count = int(2 * math.pi * r / .62)
    for k in range(count):
        if n >= 760:
            break
        a = k / count * math.pi * 2 + row * .2
        if random.random() < .12:
            continue
        x = math.cos(a) * r + random.uniform(-.1, .1)
        z = math.sin(a) * r + random.uniform(-.1, .1)
        phase = random.random()
        shirt = colorsys.hls_to_rgb(random.random(), random.uniform(.18, .45), random.uniform(.3, .8))
        skin = srgb(random.choice(skins))
        shirt = tuple(v ** 2.2 for v in shirt)
        # body
        res = bmesh.ops.create_uvsphere(bm, u_segments=8, v_segments=6, radius=.24)
        bv = res['verts']
        bmesh.ops.scale(bm, vec=(1.0, .8, 1.75), verts=bv)
        bmesh.ops.translate(bm, vec=G(x, yb + .43, z), verts=bv)
        # head
        res2 = bmesh.ops.create_uvsphere(bm, u_segments=8, v_segments=6, radius=.14)
        hv = res2['verts']
        bmesh.ops.translate(bm, vec=G(x, yb + .85, z), verts=hv)
        bset, hset = set(bv), set(hv)
        for fc in bm.faces:
            vs0 = fc.verts[0]
            if vs0 in bset:
                c = (*shirt, phase)
            elif vs0 in hset:
                c = (*skin, phase)
            else:
                continue
            for lp in fc.loops:
                lp[col] = c
        n += 1
crowd = mesh_obj('Crowd', bm, crowd_mat)
shade_smooth(crowd)
print('CROWD', n)

# ---------------------------------------------------------------- export
for ob in scene.objects:
    ob.select_set(False)
kw = dict(filepath=os.path.abspath(OUT), export_format='GLB', export_yup=True, export_apply=True,
          export_lights=False, export_cameras=False, export_image_format='AUTO')
try:
    bpy.ops.export_scene.gltf(export_vertex_color='MATERIAL', **kw)
except TypeError:
    bpy.ops.export_scene.gltf(**kw)
print('ARENA_OK', os.path.abspath(OUT), os.path.getsize(OUT))

# ---------------------------------------------------------------- preview render (not exported)
if PREVIEW:
    w = bpy.data.worlds.new('W')
    w.use_nodes = True
    bg = next(nd for nd in w.node_tree.nodes if nd.type == 'BACKGROUND')
    bg.inputs['Color'].default_value = (*srgb(0x06070b), 1)
    bg.inputs['Strength'].default_value = 1
    scene.world = w
    def light(name, kind, loc, energy, rgb, rot=None):
        ld = bpy.data.lights.new(name, kind)
        ld.energy = energy
        ld.color = rgb
        ob = link(bpy.data.objects.new(name, ld))
        ob.location = loc
        if rot is not None:
            ob.rotation_euler = rot
        return ob
    key = light('Key', 'SUN', G(3, 12, 5), 3.5, srgb(0xfff0dc))
    key.rotation_euler = (G(3, 12, 5)).to_track_quat('Z', 'Y').to_euler()
    for i in range(4):
        a = i * math.pi / 2 + math.pi / 4
        sp = light(f'Spot{i}', 'SPOT', G(math.cos(a) * 2.4, 10.4, math.sin(a) * 2.4), 2500, srgb(0xffe6b0))
        sp.data.spot_size = math.radians(40)
        sp.rotation_euler = (0, 0, 0)
    light('Fill', 'POINT', G(0, 5, 0), 800, srgb(0xffd9a8))
    light('RimA', 'SUN', G(-7, 5, -6), 1.2, srgb(0x5f9dff)).rotation_euler = G(-7, 5, -6).to_track_quat('Z', 'Y').to_euler()
    cam_d = bpy.data.cameras.new('Cam')
    cam_d.lens_unit = 'FOV'
    cam_d.angle = math.radians(55)
    cam = link(bpy.data.objects.new('Cam', cam_d))
    cam.location = G(0, 2.6, 9.0)
    cam.rotation_euler = (G(0, 1.0, 0) - cam.location).to_track_quat('-Z', 'Y').to_euler()
    scene.camera = cam
    try:
        scene.render.engine = 'BLENDER_EEVEE_NEXT'
    except TypeError:
        try:
            scene.render.engine = 'BLENDER_EEVEE'
        except TypeError as e:
            print('engines:', e)
    scene.render.resolution_x, scene.render.resolution_y = 1280, 720
    scene.render.filepath = os.path.abspath(PREVIEW)
    for vt in ('AgX', 'Filmic'):
        try:
            scene.view_settings.view_transform = vt
            break
        except TypeError:
            pass
    bpy.ops.render.render(write_still=True)
    print('PREVIEW_OK', PREVIEW)
