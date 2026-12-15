# Builds simplified 3D models of NASA's SMAP satellite and Curiosity (MSL) rover and renders
# turntables for the Spacecraft AI app. Run from Blender's Python console:
#   F=[0,9]; exec(open(p+'/b.py').read())        # test frames
#   F=range(36); exec(open(p+'/b.py').read())    # full turntables (+ saves SpacecraftAI_models.blend)
import bpy, bmesh, math, os, time, traceback
from mathutils import Matrix, Vector

OUT = os.path.expanduser('~/SpacecraftAI_3D')
REN = os.path.join(OUT, 'renders')
os.makedirs(REN, exist_ok=True)
LOG = os.path.join(OUT, 'log.txt')
N = 36
FRAMES = list(range(N))
open(LOG, 'w').write(f'start {time.ctime()} frames={FRAMES}\n')


def log(*a):
    with open(LOG, 'a') as f:
        f.write(' '.join(str(x) for x in a) + '\n')


try:
    scene = bpy.context.scene
    # ------------------------------------------------------------------ clean scene
    for o in list(bpy.data.objects):
        bpy.data.objects.remove(o, do_unlink=True)
    for c in list(bpy.data.collections):
        bpy.data.collections.remove(c)
    for blocks in (bpy.data.meshes, bpy.data.materials, bpy.data.lights, bpy.data.cameras):
        for b in list(blocks):
            if b.users == 0:
                blocks.remove(b)

    # ------------------------------------------------------------------ render settings
    for eng in ('BLENDER_EEVEE_NEXT', 'BLENDER_EEVEE'):
        try:
            scene.render.engine = eng
            break
        except TypeError:
            pass
    scene.render.resolution_x = scene.render.resolution_y = 520
    scene.render.resolution_percentage = 100
    scene.render.film_transparent = False
    scene.render.image_settings.file_format = 'JPEG'
    scene.render.image_settings.quality = 88
    scene.render.image_settings.color_mode = 'RGB'
    scene.view_settings.view_transform = 'Standard'
    try:
        scene.view_settings.look = 'None'
    except TypeError:
        pass
    try:
        scene.eevee.taa_render_samples = 48
    except AttributeError:
        pass
    world = bpy.data.worlds.get('Console') or bpy.data.worlds.new('Console')
    world.use_nodes = True
    bg = world.node_tree.nodes.get('Background')
    bg.inputs['Color'].default_value = (0.0030, 0.0044, 0.0070, 1)   # the app's panel colour, #0A0E14
    bg.inputs['Strength'].default_value = 1.0
    scene.world = world

    # ------------------------------------------------------------------ helpers
    def mat(name, color, metal=0.0, rough=0.5, alpha=1.0, emit=None):
        m = bpy.data.materials.new(name)
        m.use_nodes = True
        b = m.node_tree.nodes.get('Principled BSDF')
        b.inputs['Base Color'].default_value = (*color, 1)
        b.inputs['Metallic'].default_value = metal
        b.inputs['Roughness'].default_value = rough
        if emit:
            b.inputs['Emission Color'].default_value = (*emit, 1)
            b.inputs['Emission Strength'].default_value = 3.0
        if alpha < 1:
            b.inputs['Alpha'].default_value = alpha
            for attr, val in (('surface_render_method', 'BLENDED'), ('blend_method', 'BLEND')):
                try:
                    setattr(m, attr, val)
                except (AttributeError, TypeError):
                    pass
        return m

    def new_coll(name):
        c = bpy.data.collections.new(name)
        scene.collection.children.link(c)
        bpy.context.view_layer.active_layer_collection = bpy.context.view_layer.layer_collection.children[name]
        root = bpy.data.objects.new(name + '_root', None)
        c.objects.link(root)
        return c, root

    def finish(o, name, m, parent, bevel=0.0, smooth=False):
        o.name = name
        if m:
            o.data.materials.append(m)
        o.parent = parent
        if bevel:
            mod = o.modifiers.new('bevel', 'BEVEL')
            mod.width = bevel
            mod.segments = 2
        if smooth:
            for poly in o.data.polygons:
                poly.use_smooth = True
        return o

    def box(name, loc, half, m, parent, rot=(0, 0, 0), bevel=0.02):
        bpy.ops.mesh.primitive_cube_add(location=loc, rotation=rot)
        o = bpy.context.active_object
        o.scale = half
        return finish(o, name, m, parent, bevel)

    def cyl(name, loc, r, depth, m, parent, rot=(0, 0, 0), verts=32):
        bpy.ops.mesh.primitive_cylinder_add(radius=r, depth=depth, location=loc, rotation=rot, vertices=verts)
        return finish(bpy.context.active_object, name, m, parent, smooth=True)

    def beam(name, p1, p2, r, m, parent):
        p1, p2 = Vector(p1), Vector(p2)
        d = p2 - p1
        bpy.ops.mesh.primitive_cylinder_add(radius=r, depth=d.length, location=(p1 + p2) / 2, vertices=16)
        o = bpy.context.active_object
        o.rotation_mode = 'QUATERNION'
        o.rotation_quaternion = Vector((0, 0, 1)).rotation_difference(d.normalized())
        return finish(o, name, m, parent, smooth=True)

    def sphere(name, loc, r, m, parent):
        bpy.ops.mesh.primitive_uv_sphere_add(radius=r, location=loc, segments=24, ring_count=12)
        return finish(bpy.context.active_object, name, m, parent, smooth=True)

    def dish_mesh(name, R, f, rings=10, segs=48):
        me = bpy.data.meshes.new(name)
        bm = bmesh.new()
        c = bm.verts.new((0, 0, 0))
        ringv = []
        for i in range(1, rings + 1):
            r = R * i / rings
            z = r * r / (4 * f)
            ringv.append([bm.verts.new((r * math.cos(2 * math.pi * j / segs), r * math.sin(2 * math.pi * j / segs), z))
                          for j in range(segs)])
        for j in range(segs):
            bm.faces.new((c, ringv[0][j], ringv[0][(j + 1) % segs]))
        for a, b in zip(ringv, ringv[1:]):
            for j in range(segs):
                bm.faces.new((a[j], b[j], b[(j + 1) % segs], a[(j + 1) % segs]))
        bm.to_mesh(me)
        bm.free()
        return me

    # ------------------------------------------------------------------ materials
    gold = mat('MLI gold foil', (0.95, 0.66, 0.20), metal=0.85, rough=0.45)
    silver = mat('Aluminium', (0.78, 0.78, 0.80), metal=0.7, rough=0.5)
    white = mat('Thermal white', (0.86, 0.86, 0.83), rough=0.55)
    cells = mat('Solar cells', (0.03, 0.07, 0.28), metal=0.5, rough=0.22)
    dark = mat('Dark grey', (0.10, 0.10, 0.11), metal=0.5, rough=0.45)
    mesh_gold = mat('Reflector mesh', (0.95, 0.70, 0.25), metal=1.0, rough=0.3)
    membrane = mat('Reflector membrane', (0.95, 0.72, 0.30), metal=0.6, rough=0.4, alpha=0.18)
    lens = mat('Lens', (0.02, 0.02, 0.03), metal=0.2, rough=0.1)
    mars = mat('Mars ground', (0.20, 0.08, 0.035), rough=0.95)
    rtg_mat = mat('RTG', (0.16, 0.16, 0.17), metal=0.7, rough=0.4)

    # ================================================================== SMAP satellite
    smap_c, smap = new_coll('SMAP')
    box('bus', (0, 0, 0), (0.55, 0.55, 0.75), gold, smap)
    cyl('spun platform', (0, 0, 0.92), 0.48, 0.25, silver, smap)
    cyl('feed horn', (0.15, 0, 1.25), 0.16, 0.45, white, smap)
    R, f = 3.0, 2.4
    me = dish_mesh('reflector', R, f)
    net = bpy.data.objects.new('reflector net', me)
    smap_c.objects.link(net)
    net.location = (2.2, 0, 3.4)
    net.rotation_euler = (0, math.radians(180 - 38), 0)
    net.parent = smap
    net.data.materials.append(mesh_gold)
    wf = net.modifiers.new('net', 'WIREFRAME')
    wf.thickness = 0.022
    skin = bpy.data.objects.new('reflector membrane', me.copy())
    smap_c.objects.link(skin)
    skin.location, skin.rotation_euler, skin.parent = net.location, net.rotation_euler, smap
    skin.data.materials.clear()
    skin.data.materials.append(membrane)
    bpy.context.view_layer.update()
    rim_z = R * R / (4 * f)
    bpy.ops.mesh.primitive_torus_add(major_radius=R, minor_radius=0.05, major_segments=64, minor_segments=8)
    rim = finish(bpy.context.active_object, 'reflector rim', gold, smap, smooth=True)
    rim.matrix_world = net.matrix_world @ Matrix.Translation((0, 0, rim_z))
    near = min((net.matrix_world @ Vector((s * R, 0, rim_z)) for s in (-1, 1)), key=lambda v: (v - Vector((0, 0, 1))).length)
    beam('boom', (0.25, 0, 1.05), near, 0.045, silver, smap)
    beam('array yoke', (-0.55, 0, 0.1), (-1.3, 0, 0.1), 0.04, silver, smap)
    for k in range(3):
        x = -1.45 - k * 1.05
        box(f'solar panel {k + 1}', (x, 0, 0.1), (0.5, 0.75, 0.018), cells, smap, bevel=0.005)
        box(f'panel frame {k + 1}', (x, 0, 0.085), (0.51, 0.76, 0.006), silver, smap, bevel=0)
    box('star tracker', (0.4, 0.45, 0.5), (0.1, 0.08, 0.1), dark, smap)

    # ================================================================== Curiosity rover
    msl_c, msl = new_coll('Curiosity')
    ground = cyl('Mars ground', (0, 0, -0.03), 2.4, 0.06, mars, None, verts=96)
    for side in (-1, 1):
        y = 0.95 * side
        for k, x in enumerate((0.85, 0.0, -0.85)):
            cyl(f'wheel {k}{side}', (x, y, 0.25), 0.25, 0.4, silver, msl, rot=(math.radians(90), 0, 0))
            cyl(f'hub {k}{side}', (x, y + 0.21 * side, 0.25), 0.09, 0.04, dark, msl, rot=(math.radians(90), 0, 0))
        beam(f'rocker {side}', (-0.15, y, 0.78), (0.85, y, 0.5), 0.045, silver, msl)
        beam(f'rocker rear {side}', (-0.15, y, 0.78), (-0.45, y, 0.62), 0.045, silver, msl)
        beam(f'bogie mid {side}', (-0.45, y, 0.62), (0.0, y, 0.5), 0.04, silver, msl)
        beam(f'bogie rear {side}', (-0.45, y, 0.62), (-0.85, y, 0.5), 0.04, silver, msl)
        for x in (0.85, 0.0, -0.85):
            beam(f'leg {x}{side}', (x, y, 0.52), (x, y, 0.3), 0.035, silver, msl)
    box('body', (0, 0, 0.98), (0.9, 0.65, 0.28), white, msl, bevel=0.03)
    box('deck', (0, 0, 1.27), (0.93, 0.68, 0.015), silver, msl, bevel=0)
    beam('mast', (0.62, 0.42, 1.27), (0.62, 0.42, 2.0), 0.055, white, msl)
    box('mast head', (0.66, 0.42, 2.1), (0.13, 0.27, 0.11), white, msl)
    cyl('ChemCam', (0.82, 0.42, 2.16), 0.075, 0.12, lens, msl, rot=(0, math.radians(90), 0))
    for yy in (0.25, 0.59):
        cyl(f'Mastcam {yy}', (0.80, yy, 2.06), 0.04, 0.08, lens, msl, rot=(0, math.radians(90), 0))
    rtg = cyl('RTG', (-1.12, 0, 1.15), 0.24, 0.85, rtg_mat, msl, rot=(0, math.radians(-35), 0))
    for k in range(4):
        box(f'RTG fin {k}', (-1.12, 0, 1.15), (0.02, 0.36, 0.40), rtg_mat, msl,
            rot=(0, math.radians(-35), math.radians(45 * k)), bevel=0)
    beam('antenna post', (-0.45, -0.38, 1.27), (-0.45, -0.38, 1.42), 0.03, silver, msl)
    cyl('high-gain antenna', (-0.45, -0.38, 1.47), 0.27, 0.05, white, msl, rot=(math.radians(20), 0, 0))
    beam('UHF antenna', (-0.75, 0.4, 1.27), (-0.75, 0.4, 1.55), 0.05, white, msl)
    beam('arm 1', (0.92, -0.35, 1.0), (1.25, -0.35, 1.05), 0.05, silver, msl)
    beam('arm 2', (1.25, -0.35, 1.05), (1.30, 0.15, 0.85), 0.045, silver, msl)
    box('arm turret', (1.30, 0.2, 0.75), (0.13, 0.13, 0.13), dark, msl, bevel=0.03)

    # ------------------------------------------------------------------ lights + cameras
    def light(name, kind, loc, rot, energy, size=1.0):
        d = bpy.data.lights.new(name, kind)
        d.energy = energy
        if kind == 'AREA':
            d.size = size
        if kind == 'SUN':
            d.angle = math.radians(2)
        o = bpy.data.objects.new(name, d)
        scene.collection.objects.link(o)
        o.location, o.rotation_euler = loc, rot
        return o

    light('Sun', 'SUN', (0, 0, 10), (math.radians(45), math.radians(10), math.radians(40)), 4.0)
    light('Fill', 'AREA', (9, -9, 6), (math.radians(60), 0, math.radians(45)), 3500, size=8)
    light('Rim', 'AREA', (-8, 7, 7), (math.radians(-55), 0, math.radians(-40)), 1800, size=6)

    def camera(name, target, dist, elev, lens_mm=50):
        tgt = bpy.data.objects.new(name + ' target', None)
        scene.collection.objects.link(tgt)
        tgt.location = target
        d = bpy.data.cameras.new(name)
        d.lens = lens_mm
        cam = bpy.data.objects.new(name, d)
        scene.collection.objects.link(cam)
        az = math.radians(-35)
        cam.location = (target[0] + dist * math.cos(math.radians(elev)) * math.cos(az),
                        target[1] + dist * math.cos(math.radians(elev)) * math.sin(az),
                        target[2] + dist * math.sin(math.radians(elev)))
        c = cam.constraints.new('TRACK_TO')
        c.target = tgt
        c.track_axis, c.up_axis = 'TRACK_NEGATIVE_Z', 'UP_Y'
        return cam

    cam_smap = camera('SMAP camera', (0.6, 0, 1.6), 14.0, 18)
    cam_msl = camera('Curiosity camera', (0, 0, 0.95), 8.3, 20)

    def show_only(c):
        for other in (smap_c, msl_c):
            other.hide_render = other is not c

    def turntable(c, root, cam, prefix):
        show_only(c)
        scene.camera = cam
        for i in FRAMES:
            root.rotation_euler = (0, 0, 2 * math.pi * i / N)
            scene.render.filepath = os.path.join(REN, f'{prefix}_{i:02d}.jpg')
            t0 = time.time()
            bpy.ops.render.render(write_still=True)
            log(prefix, i, f'{time.time() - t0:.1f}s')
        root.rotation_euler = (0, 0, 0)

    turntable(smap_c, smap, cam_smap, 'smap')
    turntable(msl_c, msl, cam_msl, 'msl')
    for c in (smap_c, msl_c):
        c.hide_render = False
    if len(FRAMES) > 2:
        bpy.ops.wm.save_as_mainfile(filepath=os.path.join(OUT, 'SpacecraftAI_models.blend'), copy=True)
        log('saved blend')
    log('done', time.ctime())
except Exception:
    log('ERROR\n' + traceback.format_exc())
