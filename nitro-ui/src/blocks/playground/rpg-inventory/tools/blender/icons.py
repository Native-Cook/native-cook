"""Render the small 3D game icons used across Tixora's RPG screens.

Run headless:
  /Applications/Blender.app/Contents/MacOS/Blender -b -P tools/blender/icons.py -- <out_dir> [name ...]

Each icon is a chunky, glossy toy-like object lit by studio softboxes and written as a
transparent 256x256 PNG: heart, coin, flame, drop, shield, bolt, star.
"""

import math
import os
import sys

import bpy

ARGS = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
OUT = os.path.abspath(ARGS[0] if ARGS else "icons-out")
ONLY = set(ARGS[1:])
SIZE = 256


def clear():
    bpy.ops.wm.read_factory_settings(use_empty=True)


def material(name, build):
    mat = bpy.data.materials.new(name)
    mat.use_nodes = True
    nodes, links = mat.node_tree.nodes, mat.node_tree.links
    nodes.clear()
    out = nodes.new("ShaderNodeOutputMaterial")
    links.new(build(nodes, links), out.inputs["Surface"])
    return mat


def glossy(color, roughness=0.22, metallic=0.0, coat=1.0, emission=0.0, subsurface=0.0):
    def build(nodes, links):
        bsdf = nodes.new("ShaderNodeBsdfPrincipled")
        bsdf.inputs["Base Color"].default_value = (*color, 1)
        bsdf.inputs["Roughness"].default_value = roughness
        bsdf.inputs["Metallic"].default_value = metallic
        bsdf.inputs["Coat Weight"].default_value = coat
        bsdf.inputs["Coat Roughness"].default_value = 0.05
        if subsurface:
            bsdf.inputs["Subsurface Weight"].default_value = subsurface
            bsdf.inputs["Subsurface Radius"].default_value = (0.6, 0.3, 0.3)
        if emission:
            bsdf.inputs["Emission Color"].default_value = (*color, 1)
            bsdf.inputs["Emission Strength"].default_value = emission
        return bsdf.outputs["BSDF"]
    return build


def emission(strength, color):
    def build(nodes, links):
        em = nodes.new("ShaderNodeEmission")
        em.inputs["Color"].default_value = (*color, 1)
        em.inputs["Strength"].default_value = strength
        return em.outputs["Emission"]
    return build


def softbox(name, size, location, rotation, strength, color=(1, 1, 1)):
    bpy.ops.mesh.primitive_plane_add(size=1, location=location, rotation=rotation)
    obj = bpy.context.active_object
    obj.name = name
    obj.scale = (size[0], size[1], 1)
    obj.data.materials.append(material(name, emission(strength, color)))
    obj.visible_camera = False
    obj.visible_shadow = False
    return obj


def stage():
    scene = bpy.context.scene
    scene.render.engine = "CYCLES"
    prefs = bpy.context.preferences.addons["cycles"].preferences
    try:
        prefs.compute_device_type = "METAL"
        prefs.get_devices()
        for device in prefs.devices:
            device.use = True
        scene.cycles.device = "GPU"
    except Exception:
        scene.cycles.device = "CPU"
    scene.cycles.samples = 96
    scene.cycles.use_denoising = True
    scene.render.resolution_x = scene.render.resolution_y = SIZE
    scene.render.film_transparent = True
    scene.render.image_settings.file_format = "PNG"
    scene.render.image_settings.color_mode = "RGBA"
    scene.view_settings.view_transform = "Standard"

    cam_data = bpy.data.cameras.new("camera")
    cam_data.type = "ORTHO"
    cam_data.ortho_scale = 2.7
    cam = bpy.data.objects.new("camera", cam_data)
    cam.location = (0, -10, 0)
    cam.rotation_euler = (math.pi / 2, 0, 0)
    bpy.context.collection.objects.link(cam)
    scene.camera = cam

    # Key from the upper left gives the candy highlight; a cool rim lifts the silhouette
    # off a dark navy card; a warm fill keeps the shadow side saturated.
    softbox("key", (1.6, 1.2), (-2.4, -3.2, 2.4), (math.radians(55), 0, math.radians(-35)), 24)
    softbox("fill", (3, 3), (2.8, -2.6, -0.6), (math.radians(100), 0, math.radians(45)), 4, (1.0, 0.92, 0.85))
    softbox("rim", (3, 4), (0.8, 3.0, 1.8), (math.radians(-60), 0, math.radians(170)), 16, (0.6, 0.85, 1.0))
    softbox("top", (2, 2), (0, -0.5, 4), (0, 0, 0), 4)
    world = bpy.data.worlds.new("world")
    world.use_nodes = True
    bg = world.node_tree.nodes["Background"]
    bg.inputs["Color"].default_value = (0.25, 0.32, 0.42, 1)
    bg.inputs["Strength"].default_value = 0.22
    scene.world = world


def outline(name, points, extrude, bevel, mat, z=0.0, fill=True):
    curve = bpy.data.curves.new(name, "CURVE")
    curve.dimensions = "2D"
    curve.fill_mode = "BOTH" if fill else "NONE"
    curve.extrude = extrude
    curve.bevel_depth = bevel
    curve.bevel_resolution = 8
    spline = curve.splines.new("POLY")
    spline.points.add(len(points) - 1)
    for p, (x, y) in zip(spline.points, points):
        p.co = (x, y, 0, 1)
    spline.use_cyclic_u = True
    obj = bpy.data.objects.new(name, curve)
    bpy.context.collection.objects.link(obj)
    obj.data.materials.append(mat)
    obj.location = (0, z, 0)
    obj.rotation_euler = (math.pi / 2, 0, 0)
    return obj


def chaikin(points, rounds=3):
    # Corner cutting rounds the cusps; a bevel on a zero-angle cusp would spike.
    for _ in range(rounds):
        out = []
        for i, (ax, ay) in enumerate(points):
            bx, by = points[(i + 1) % len(points)]
            out += [(0.75 * ax + 0.25 * bx, 0.75 * ay + 0.25 * by), (0.25 * ax + 0.75 * bx, 0.25 * ay + 0.75 * by)]
        points = out
    return points


def pose(objects, tilt=10, turn=-16):
    # A three-quarter turn reads as an object, not a flat sticker.
    root = bpy.data.objects.new("root", None)
    bpy.context.collection.objects.link(root)
    for obj in objects:
        obj.parent = root
    root.rotation_euler = (math.radians(tilt), 0, math.radians(turn))
    return root


def heart():
    pts = []
    for i in range(160):
        t = math.tau * i / 160
        x = 16 * math.sin(t) ** 3
        y = 13 * math.cos(t) - 5 * math.cos(2 * t) - 2 * math.cos(3 * t) - math.cos(4 * t)
        pts.append((x / 17.5, y / 17.5 + 0.1))
    pts = chaikin(pts[::2], 4)
    body = outline("heart", pts, 0.22, 0.07, material("heart", glossy((0.95, 0.08, 0.28), 0.16, subsurface=0.2)))
    pose([body])


def coin():
    gold = material("gold", glossy((1.0, 0.68, 0.16), 0.34, metallic=0.72, coat=0.8, emission=0.16))
    bpy.ops.mesh.primitive_cylinder_add(vertices=96, radius=1.0, depth=0.26, rotation=(math.pi / 2, 0, 0))
    disc = bpy.context.active_object
    disc.data.materials.append(gold)
    bevel = disc.modifiers.new("bevel", "BEVEL")
    bevel.width = 0.07
    bevel.segments = 5
    for poly in disc.data.polygons:
        poly.use_smooth = True
    bpy.ops.mesh.primitive_torus_add(major_radius=0.78, minor_radius=0.05, rotation=(math.pi / 2, 0, 0),
                                     location=(0, -0.13, 0))
    ring = bpy.context.active_object
    ring.data.materials.append(gold)
    star_pts = []
    for i in range(10):
        a = math.pi / 2 + math.tau * i / 10
        r = 0.5 if i % 2 == 0 else 0.22
        star_pts.append((r * math.cos(a), r * math.sin(a)))
    star = outline("star", star_pts, 0.03, 0.025, material("gold2", glossy((1.0, 0.86, 0.4), 0.22, metallic=0.6, coat=1.0, emission=0.3)),
                   z=-0.14)
    pose([disc, ring, star], tilt=8, turn=-22)


def flame():
    def shape(scale, lean):
        pts = []
        for i in range(140):
            t = math.tau * i / 140
            x = 0.82 * math.sin(t) * abs(math.sin(t / 2)) ** 1.25
            y = math.cos(t)
            # Tongues near the tip, leaning so the flame feels alive.
            x += lean * (1 + y) ** 2 * 0.12 + 0.07 * math.sin(3 * t) * (1 + y) * 0.5
            pts.append((x * scale, y * scale * 1.08 - 0.05))
        return pts
    outer = outline("flame", shape(1.0, 0.6), 0.2, 0.06,
                    material("flame", glossy((1.0, 0.2, 0.05), 0.3, coat=0.6, emission=0.7)))
    inner = outline("core", [(x, y - 0.38) for x, y in shape(0.5, 0.4)], 0.06, 0.04,
                    material("core", glossy((1.0, 0.75, 0.15), 0.3, coat=0.4, emission=1.4)), z=-0.24)
    pose([outer, inner], tilt=6, turn=-10)


def drop():
    import bmesh
    profile = []
    for i in range(0, 33):
        a = -math.pi / 2 + math.pi * 0.62 * i / 32
        profile.append((0.82 * math.cos(a), 0.82 * math.sin(a)))
    top = 1.45
    last = profile[-1]
    for i in range(1, 25):
        u = i / 24
        profile.append((last[0] * (1 - u) ** 1.35, last[1] + (top - last[1]) * u))
    mesh = bpy.data.meshes.new("drop")
    bm = bmesh.new()
    verts = [bm.verts.new((r, 0, z)) for r, z in profile]
    for a, b in zip(verts, verts[1:]):
        bm.edges.new((a, b))
    bmesh.ops.spin(bm, geom=list(bm.verts) + list(bm.edges), cent=(0, 0, 0), axis=(0, 0, 1),
                   angle=math.tau, steps=64)
    bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=1e-4)
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    bm.to_mesh(mesh)
    bm.free()
    obj = bpy.data.objects.new("drop", mesh)
    bpy.context.collection.objects.link(obj)
    for poly in mesh.polygons:
        poly.use_smooth = True
    obj.modifiers.new("subsurf", "SUBSURF").render_levels = 2
    obj.location = (0, 0, -0.3)
    obj.data.materials.append(material("drop", glossy((0.56, 0.48, 1.0), 0.06, coat=1.0, emission=0.3,
                                                      subsurface=0.35)))
    pose([obj], tilt=4, turn=0)


def shield():
    def heater(scale):
        pts = []
        for i in range(24):  # top edge, gently arched
            x = -0.86 + 1.72 * i / 23
            pts.append((x, 0.95 + 0.08 * math.cos(math.pi * x / 1.72)))
        for i in range(1, 49):  # right side sweeping to the point
            u = i / 48
            pts.append((0.86 * math.cos(u * math.pi / 2) ** 0.85, 0.95 - 2.05 * u ** 1.15))
        for i in range(1, 48):
            u = 1 - i / 48
            pts.append((-0.86 * math.cos(u * math.pi / 2) ** 0.85, 0.95 - 2.05 * u ** 1.15))
        return [(x * scale * 0.9, y * scale * 0.9) for x, y in pts]
    gold = material("rim", glossy((1.0, 0.66, 0.16), 0.3, metallic=0.7, coat=0.8, emission=0.12))
    face = outline("shield", heater(1.0), 0.12, 0.05,
                   material("shield", glossy((0.78, 0.07, 0.05), 0.2, coat=1.0, emission=0.05)))
    rim = outline("rim", heater(1.0), 0.0, 0.075, gold, z=-0.12, fill=False)
    inner = outline("inner", [(x * 0.74, y * 0.74 + 0.04) for x, y in heater(1.0)], 0.03, 0.025,
                    material("inner", glossy((0.5, 0.03, 0.04), 0.25, coat=1.0)), z=-0.14)
    emblem = outline("emblem", [(x * 0.42, y * 0.42 + 0.1) for x, y in star4_points(1.0)], 0.04, 0.03, gold,
                     z=-0.17)
    pose([face, rim, inner, emblem], tilt=8, turn=-6)


def bolt():
    bpy.ops.mesh.primitive_cylinder_add(vertices=96, radius=1.0, depth=0.3, rotation=(math.pi / 2, 0, 0))
    disc = bpy.context.active_object
    bevel = disc.modifiers.new("bevel", "BEVEL")
    bevel.width = 0.12
    bevel.segments = 6
    for poly in disc.data.polygons:
        poly.use_smooth = True
    disc.data.materials.append(material("disc", glossy((0.05, 0.42, 1.0), 0.2, coat=1.0, emission=0.08)))
    pts = [(0.12, 0.72), (-0.42, -0.08), (-0.04, -0.08), (-0.16, -0.74), (0.42, 0.1), (0.04, 0.1), (0.2, 0.72)]
    mark = outline("bolt", pts, 0.05, 0.03, material("bolt", glossy((1.0, 1.0, 1.0), 0.2, emission=0.5)), z=-0.18)
    pose([disc, mark], tilt=6, turn=-14)


def star():
    pts = []
    for i in range(10):
        a = math.pi / 2 + math.tau * i / 10
        r = 1.0 if i % 2 == 0 else 0.46
        pts.append((r * math.cos(a), r * math.sin(a) - 0.05))
    body = outline("star", pts, 0.14, 0.12, material("star", glossy((0.5, 0.2, 1.0), 0.2, emission=0.15)))
    pose([body], tilt=8, turn=-16)


def badge(name, color, glyph, glyph_color=(1.0, 1.0, 1.0)):
    # A glossy candy disc carrying a white glyph: the stat badges of the reference UI.
    bpy.ops.mesh.primitive_cylinder_add(vertices=96, radius=1.0, depth=0.34, rotation=(math.pi / 2, 0, 0))
    disc = bpy.context.active_object
    bevel = disc.modifiers.new("bevel", "BEVEL")
    bevel.width = 0.16
    bevel.segments = 8
    for poly in disc.data.polygons:
        poly.use_smooth = True
    disc.data.materials.append(material(name, glossy(color, 0.16, coat=1.0, emission=0.18, subsurface=0.1)))
    mark = outline(name + "-glyph", glyph, 0.05, 0.035, material(name + "-glyph", glossy(glyph_color, 0.2,
                                                                                           emission=0.35)),
                   z=-0.2)
    pose([disc, mark], tilt=6, turn=-12)


def heart_points(scale, dy=0.0):
    pts = []
    for i in range(120):
        t = math.tau * i / 120
        x = 16 * math.sin(t) ** 3
        y = 13 * math.cos(t) - 5 * math.cos(2 * t) - 2 * math.cos(3 * t) - math.cos(4 * t)
        pts.append((x / 17.5 * scale, (y / 17.5 + 0.1) * scale + dy))
    return chaikin(pts[::2], 3)


def drop_points(scale, dy=0.0):
    # Round belly with straight flanks meeting at a softened tip.
    r, cy, tip = 0.5, -0.26, 0.9
    d = tip - cy
    a0 = math.acos(r / d)  # angle at the centre between the tip and the tangent point
    pts = []
    start, end = math.pi / 2 - a0, math.pi / 2 + a0 - math.tau
    for i in range(48):
        a = start + (end - start) * i / 47
        pts.append((r * math.cos(a), cy + r * math.sin(a)))
    pts.append((0.0, tip))
    return [(x * scale, y * scale + dy) for x, y in chaikin(pts, 1)]


def flame_points(scale, dy=0.0):
    # A main tongue leaning right and a small one on the left, rounded by corner cutting.
    pts = [(0.0, -0.95), (0.5, -0.86), (0.78, -0.52), (0.8, -0.1), (0.62, 0.3), (0.42, 0.64), (0.26, 1.02),
           (0.08, 0.6), (-0.04, 0.4), (-0.2, 0.68), (-0.38, 0.3), (-0.66, 0.0), (-0.8, -0.36), (-0.66, -0.72),
           (-0.38, -0.9)]
    return [(x * scale, y * scale + dy) for x, y in chaikin(pts, 3)]


def star4_points(scale):
    pts = []
    for i in range(8):
        a = math.pi / 2 + math.tau * i / 8
        r = 1.0 if i % 2 == 0 else 0.3
        pts.append((r * math.cos(a) * scale, r * math.sin(a) * scale))
    return chaikin(pts, 1)


def shield_points(scale):
    pts = []
    for i in range(16):
        x = -0.8 + 1.6 * i / 15
        pts.append((x * scale, 0.85 * scale))
    for i in range(1, 33):
        u = i / 32
        pts.append((0.8 * math.cos(u * math.pi / 2) ** 0.8 * scale, (0.85 - 1.85 * u ** 1.2) * scale))
    for i in range(1, 32):
        u = 1 - i / 32
        pts.append((-0.8 * math.cos(u * math.pi / 2) ** 0.8 * scale, (0.85 - 1.85 * u ** 1.2) * scale))
    return pts


def swords_points(scale):
    # A bold X: two rounded bars.
    w, l = 0.17, 0.78
    pts = [(-w, 0), (-l - w * 0.4, l - w * 0.6), (-l + w * 0.6, l + w * 0.4), (0, w), (l - w * 0.6, l + w * 0.4),
           (l + w * 0.4, l - w * 0.6), (w, 0), (l + w * 0.4, -l + w * 0.6), (l - w * 0.6, -l - w * 0.4),
           (0, -w), (-l + w * 0.6, -l - w * 0.4), (-l - w * 0.4, -l + w * 0.6)]
    return [(x * scale, y * scale) for x, y in pts]


def orb_heart():
    badge("orb-heart", (1.0, 0.12, 0.42), heart_points(0.56, -0.02))


def orb_flame():
    badge("orb-flame", (1.0, 0.28, 0.06), flame_points(0.52, 0.04))


def orb_drop():
    badge("orb-drop", (0.04, 0.48, 1.0), drop_points(0.56, 0.06))


def orb_coin():
    badge("orb-coin", (1.0, 0.74, 0.08), star4_points(0.58), glyph_color=(1.0, 0.42, 0.04))


def orb_attack():
    badge("orb-attack", (0.95, 0.16, 0.1), swords_points(0.5))


def orb_defense():
    badge("orb-defense", (0.1, 0.78, 0.32), shield_points(0.5))


def orb_magic():
    badge("orb-magic", (0.5, 0.2, 1.0), star4_points(0.6))


ICONS = {"heart": heart, "coin": coin, "flame": flame, "drop": drop, "shield": shield, "bolt": bolt,
         "star": star, "orb-heart": orb_heart, "orb-coin": orb_coin, "orb-flame": orb_flame, "orb-drop": orb_drop,
         "orb-attack": orb_attack, "orb-defense": orb_defense, "orb-magic": orb_magic}


def main():
    os.makedirs(OUT, exist_ok=True)
    for name, build in ICONS.items():
        if ONLY and name not in ONLY:
            continue
        clear()
        stage()
        build()
        bpy.context.scene.render.filepath = os.path.join(OUT, f"{name}.png")
        bpy.ops.render.render(write_still=True)


if __name__ == "__main__":
    main()
