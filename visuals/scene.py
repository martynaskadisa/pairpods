"""Renders the PairPods film and stills.

Blender -b -P visuals/scene.py -- OUT_DIR SHOT [key=value ...]
SHOT is film, hero, blue or macro. Keys: width, samples, start, end, step.
"""
import math
import os
import sys

import bmesh
import bpy
from mathutils import Matrix, Vector

FPS = 60
SECONDS = 11.1
FRAMES = round(FPS * SECONDS)
R = 1.8  # headband radius
PAIR = 2.12  # distance between the two when they interlock, as in the app icon

args = sys.argv[sys.argv.index("--") + 1:]
out, shot = args[0], args[1]
options = dict(a.split("=") for a in args[2:])

bpy.ops.wm.read_factory_settings(use_empty=True)
scene = bpy.context.scene


# Materials

def principled(name, **inputs):
    material = bpy.data.materials.new(name)
    material.use_nodes = True
    node = material.node_tree.nodes["Principled BSDF"]
    for key, value in inputs.items():
        node.inputs[key.replace("_", " ")].default_value = value
    return material


def knit(name, color):
    material = principled(name, Base_Color=(*color, 1), Roughness=0.85, Sheen_Weight=0.35)
    nodes, links = material.node_tree.nodes, material.node_tree.links
    coords = nodes.new("ShaderNodeTexCoord")
    cells = nodes.new("ShaderNodeTexVoronoi")
    cells.inputs["Scale"].default_value = 46
    bump = nodes.new("ShaderNodeBump")
    bump.inputs["Strength"].default_value = 0.5
    bump.inputs["Distance"].default_value = 0.012
    links.new(coords.outputs["Object"], cells.inputs["Vector"])
    links.new(cells.outputs["Distance"], bump.inputs["Height"])
    links.new(bump.outputs["Normal"], nodes["Principled BSDF"].inputs["Normal"])
    return material


def glow(name):
    material = principled(name, Base_Color=(0.02, 0.03, 0.05, 1), Roughness=0.3,
                          Emission_Color=(0.015, 0.2, 1.0, 1), Emission_Strength=0)
    return material, material.node_tree.nodes["Principled BSDF"].inputs["Emission Strength"]


steel = principled("steel", Base_Color=(0.75, 0.77, 0.8, 1), Metallic=1, Roughness=0.16)
black = principled("black", Base_Color=(0.012, 0.012, 0.014, 1), Roughness=0.6)


# Geometry

def mesh(name, rings, material, parent, closed=False, cap=False):
    """Skins a list of equally long point loops."""
    n, m = len(rings[0]), len(rings)
    points = [p for ring in rings for p in ring]
    faces = [(i * n + j, i * n + (j + 1) % n, (i + 1) % m * n + (j + 1) % n, (i + 1) % m * n + j)
             for i in range(m if closed else m - 1) for j in range(n)]
    if cap:
        faces += [tuple(reversed(range(n))), tuple(range((m - 1) * n, m * n))]
    data = bpy.data.meshes.new(name)
    data.from_pydata(points, [], faces)
    data.shade_smooth()
    data.materials.append(material)
    thing = bpy.data.objects.new(name, data)
    scene.collection.objects.link(thing)
    thing.parent = parent
    b = bmesh.new()
    b.from_mesh(data)
    bmesh.ops.recalc_face_normals(b, faces=b.faces)
    b.to_mesh(data)
    b.free()
    return thing


def oval(x, inset, a=0.80, b=1.04, power=2.5, n=160):
    """A squircle-like outline in the y-z plane, inset from the edge of the cup."""
    keep = 1 - max(inset - 0.45, 0) / 0.35
    a, b = (a - min(inset, 0.45)) * keep, (b - min(inset, 0.45)) * keep
    points = []
    for i in range(n):
        t = 2 * math.pi * i / n
        c, s = math.cos(t), math.sin(t)
        points.append(Vector((x, math.copysign(abs(c) ** (2 / power), c) * a,
                              math.copysign(abs(s) ** (2 / power), s) * b)))
    return points


def arc(cx, ci, rx, ri, start, end, n=14):
    return [(cx + rx * math.cos(math.radians(start + (end - start) * i / n)),
             ci + ri * math.sin(math.radians(start + (end - start) * i / n))) for i in range(n + 1)]


def cup(side, body, cushion, light, parent):
    pivot = bpy.data.objects.new("cup", None)
    scene.collection.objects.link(pivot)
    pivot.parent = parent
    pivot.location = (side * R, 0, -1.28)
    pivot.scale = (side, 1, 1)

    # Outer shell: straight wall, generous fillet, one gently domed face.
    shell = [(0.03, 0.3), (0.03, 0.035)] + arc(0.055, 0.025, 0.025, 0.025, 180, 270, 6)
    shell += [(0.2, 0.0)] + arc(0.2, 0.24, 0.24, 0.24, -90, 0, 24)[1:]
    for k in range(1, 25):
        u = k / 24
        shell.append((0.44 + 0.022 * u * u * (3 - 2 * u), 0.24 + 0.5595 * u))
    mesh("shell", [oval(x, i) for x, i in shell], body, pivot)

    seam = [(-0.02, 0.2), (-0.02, 0.06)] + arc(0.0, 0.06, 0.02, 0.015, 180, 360, 10) + [(0.02, 0.2)]
    mesh("seam", [oval(x, i) for x, i in seam], light, pivot)

    pad = arc(-0.235, 0.24, 0.222, 0.225, -10, -350, 48)
    mesh("cushion", [oval(x, i) for x, i in pad], cushion, pivot, closed=True)
    mesh("driver", [oval(-0.1, i) for i in (0.2, 0.5, 0.7995)], black, pivot)

    # Telescoping arm
    for radius, low, high, material in ((0.062, 0.98, 1.32, steel), (0.1, 0.96, 1.06, steel)):
        rings = []
        for z, r in ((low, radius), (high - 0.02, radius), (high, radius - 0.02)):
            rings.append([Vector((r * math.cos(k * math.pi / 24), r * math.sin(k * math.pi / 24), z)) for k in range(48)])
        mesh("arm", rings, material, pivot, cap=True)


def band(radius, half_width, half_thickness, start, end, material, parent, straight=0.0, taper=0.0):
    path = []
    if straight:
        path += [(Vector((radius, 0, -straight + straight * i / 8)), Vector((1, 0, 0)), 0.0) for i in range(8)]
    steps = 120
    for i in range(steps + 1):
        t = math.radians(start + (end - start) * i / steps)
        path.append((Vector((radius * math.cos(t), 0, radius * math.sin(t))), Vector((math.cos(t), 0, math.sin(t))), math.sin(t)))
    if straight:
        path += [(Vector((-radius, 0, -straight * (i + 1) / 8)), Vector((-1, 0, 0)), 0.0) for i in range(8)]
    # Rounded ends
    rings, total = [], len(path)
    for i, (centre, normal, rise) in enumerate(path):
        edge = min(i, total - 1 - i) / 4
        close = math.sqrt(max(0.0, 1 - (1 - min(edge, 1)) ** 2)) * 0.98 + 0.02
        width = (half_width - taper * (1 - rise) ** 1.6) * close
        thick = half_thickness * close
        ring = []
        for k in range(40):
            a = 2 * math.pi * k / 40
            c, s = math.cos(a), math.sin(a)
            ring.append(centre + Vector((0, 1, 0)) * math.copysign(abs(c) ** 0.7, c) * width
                        + normal * math.copysign(abs(s) ** 0.8, s) * thick)
        rings.append(ring)
    mesh("band", rings, material, parent, cap=True)


def headphones(name, body, cushion):
    root = bpy.data.objects.new(name, None)
    scene.collection.objects.link(root)
    light, strength = glow(name + " light")
    band(R, 0.27, 0.085, 0, 180, body, root, straight=0.16, taper=0.12)
    band(R - 0.13, 0.21, 0.095, 28, 152, cushion, root)
    for side in (1, -1):
        cup(side, body, cushion, light, root)
    return root, strength


white = principled("white", Base_Color=(0.95, 0.95, 0.96, 1), Roughness=0.27, Coat_Weight=0.5, Coat_Roughness=0.08)
blue = principled("blue", Base_Color=(0.015, 0.17, 0.92, 1), Metallic=0.85, Roughness=0.27, Coat_Weight=0.4, Coat_Roughness=0.1)
first, first_light = headphones("first", white, knit("pale knit", (0.62, 0.64, 0.68)))
second, second_light = headphones("second", blue, knit("navy knit", (0.02, 0.055, 0.2)))


# Movement

def ease(t, start, end):
    t = min(max((t - start) / (end - start), 0), 1)
    return t * t * t * (t * (6 * t - 15) + 10)


def bump(t, centre, width):
    return math.exp(-((t - centre) / width) ** 2)


APART = 5.3
BEAT = 0.6
LOCK = 3.3
# From here to LEAVE the pair plays, and the site repeats it for as long as it likes. The pair is at rest at
# LOOP, halfway and at LEAVE, always at the start of a beat, so the film can jump between those three unseen.
LOOP = LOCK + BEAT
LEAVE = LOOP + 8 * BEAT


def pose(t):
    """Where everything is at t seconds. t = 0 and t = SECONDS are the same."""
    together = ease(t, 1.5, LOCK + 0.1) - ease(t, LEAVE, SECONDS)
    playing = ease(t, LOCK - 0.25, LOCK + 0.15) - ease(t, LEAVE, LEAVE + 0.8)
    since = (t - LOCK) % BEAT
    beat = (ease(since, 0, 0.12) - ease(since, 0.08, BEAT)) * playing  # starts and ends every beat at rest
    float_ = math.sin(2 * math.pi * (t if t < SECONDS / 2 else t - SECONDS) / 4.5)  # restarts unseen, while together
    x = min(max((t - LOOP) / (LEAVE - LOOP), 0), 1) * 2
    sway = (1 - math.cos(2 * math.pi * x)) / 2 * (1 if x < 1 else -1)  # to one side and back, then the other

    swing = 0.95 * math.sin(math.pi * together) ** 0.8  # room for the cups to pass each other
    gap = APART + (PAIR - APART) * together
    for root, side, light, call in ((first, -1, first_light, 0.7), (second, 1, second_light, 1.25)):
        lift = 0.05 * float_ * side * (1 - together)
        yaw = -side * math.radians(38) * (1 - together) + math.radians(-16) * together + math.radians(9) * sway
        root.matrix_world = (Matrix.Translation((side * gap / 2, side * (0.36 * together + swing), lift))
                             @ Matrix.Rotation(yaw, 4, "Z")
                             @ Matrix.Rotation(math.radians(-2.5) * (1 - together) * side, 4, "Y"))
        calling = bump(t, call, 0.2) + bump(t, call + 0.95, 0.2)
        light.default_value = 6 * calling * (1 - playing) + playing * (3 + 11 * beat) + 8 * bump(t, LOCK, 0.12)


# Studio

def softbox(name, location, target, size, power, color=(1, 1, 1)):
    data = bpy.data.lights.new(name, "AREA")
    data.shape = "RECTANGLE"
    data.size, data.size_y = size
    data.energy = power
    data.color = color
    thing = bpy.data.objects.new(name, data)
    scene.collection.objects.link(thing)
    thing.location = location
    thing.rotation_euler = (Vector(target) - Vector(location)).to_track_quat("-Z", "Y").to_euler()
    return thing


def camera(location, target, lens, fstop=None):
    data = bpy.data.cameras.new("camera")
    data.lens = lens
    thing = bpy.data.objects.new("camera", data)
    scene.collection.objects.link(thing)
    thing.location = location
    thing.rotation_euler = (Vector(target) - Vector(location)).to_track_quat("-Z", "Y").to_euler()
    if fstop:
        data.dof.use_dof = True
        data.dof.focus_distance = (Vector(target) - Vector(location)).length
        data.dof.aperture_fstop = fstop
    scene.camera = thing


world = bpy.data.worlds.new("world")
world.use_nodes = True
scene.world = world
background = world.node_tree.nodes["Background"].inputs

bpy.ops.mesh.primitive_plane_add(size=200, location=(0, 0, -2.62))
floor = bpy.context.object

is_blue = shot == "blue"
if is_blue:
    # A seamless paper sweep: floor, curve and wall in one.
    bpy.data.objects.remove(floor)
    sweep = [(-30, -2.62), (4, -2.62)] + [(4 + 7 * math.sin(math.radians(k * 5)), 4.38 - 7 * math.cos(math.radians(k * 5)))
                                          for k in range(1, 19)] + [(11, 40)]
    data = bpy.data.meshes.new("sweep")
    data.from_pydata([(x, y, z) for y, z in sweep for x in (-60, 60)], [],
                     [(2 * i, 2 * i + 1, 2 * i + 3, 2 * i + 2) for i in range(len(sweep) - 1)])
    data.shade_smooth()
    data.materials.append(principled("paper", Base_Color=(0.004, 0.11, 0.85, 1), Roughness=0.7, Specular_IOR_Level=0.2))
    scene.collection.objects.link(bpy.data.objects.new("sweep", data))
    background["Color"].default_value = (0.75, 0.86, 1, 1)
    background["Strength"].default_value = 0.35
    softbox("top", (-3, -3, 9), (0, 0, -1), (5, 4), 1000)
    softbox("rim", (7, 3, 4), (0, 0, 0), (1.5, 5), 500)
else:
    background["Color"].default_value = (0, 0, 0, 1)
    background["Strength"].default_value = 0
    floor.data.materials.append(principled("floor", Base_Color=(0, 0, 0, 1), Roughness=0.22, Specular_IOR_Level=0.35))
    studio = bpy.data.collections.new("lit by studio")
    for thing in list(scene.collection.objects):
        if thing.type == "MESH" and thing is not floor:
            studio.objects.link(thing)
    for light in (softbox("top", (0, 1.2, 7), (0, 0, 0), (9, 2.2), 900),
                  softbox("left rim", (-8, 3.2, 1.5), (0, 0, -0.3), (1.2, 6), 520, (0.9, 0.95, 1)),
                  softbox("right rim", (8, 3.2, 1.5), (0, 0, -0.3), (1.2, 6), 620, (0.75, 0.86, 1)),
                  softbox("fill", (-3.5, -9, 3.5), (0, 0, -0.4), (6, 4), 620)):
        light.light_linking.receiver_collection = studio

if shot == "macro":
    camera((-4.6, -5.2, 0.1), (-0.35, -0.3, -0.75), 85, 1.6)
elif shot in ("hero", "blue"):
    camera((0, -15, 1.0), (0, 0, -0.55), 56)
else:
    camera((0, -15, 0.9), (0, 0, -0.62), 48)


# Output

scene.render.engine = "CYCLES"
preferences = bpy.context.preferences.addons["cycles"].preferences
preferences.compute_device_type = "METAL"
preferences.get_devices()
for device in preferences.devices:
    device.use = device.type == "METAL"
scene.cycles.device = "GPU"
scene.cycles.samples = int(options.get("samples", 32))
scene.cycles.use_adaptive_sampling = True
scene.cycles.adaptive_threshold = 0.02
scene.cycles.use_denoising = True
scene.cycles.denoiser = "OPENIMAGEDENOISE"
scene.cycles.denoising_use_gpu = True
scene.cycles.max_bounces = 6
scene.render.use_persistent_data = True
width = int(options.get("width", 1920))
scene.render.resolution_x = width
scene.render.resolution_y = width * 9 // 16
scene.render.image_settings.file_format = "PNG"
scene.view_settings.view_transform = "AgX"
scene.view_settings.look = "AgX - Medium High Contrast"
scene.view_settings.exposure = 0.45

if shot == "film":
    frames = range(int(options.get("start", 0)), int(options.get("end", FRAMES)), int(options.get("step", 1)))
else:
    frames = [round((LOOP + 0.1) * FPS)]
for frame in frames:
    name = f"{frame:04d}" if shot == "film" else shot
    path = os.path.abspath(os.path.join(out, name + ".png"))
    if shot == "film" and os.path.exists(path):
        continue
    pose(frame / FPS)
    scene.render.filepath = path
    bpy.ops.render.render(write_still=True)
