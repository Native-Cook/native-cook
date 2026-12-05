"""Blender-made 2D art for Tixora's RPG screens.

Run headless:
  /Applications/Blender.app/Contents/MacOS/Blender -b -P tools/blender/ui2d.py -- <out_dir> [tabs] [backdrop] [seal]

- tabs:     tab bar glyphs as thin bevelled plaques, a white and an azure lit set (tab-<name>[-on].png).
- backdrop: the room behind every screen: deep navy, a lamp-lit haze from above, slow light shafts
            and out-of-focus motes (backdrop.png, 2x of a 402x874 pt phone).
- seal:     a glowing rune circle that sits faintly behind the chapter text (seal.png).
"""

import math
import os
import random
import sys

import bpy

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import icons  # noqa: E402  (helpers only; icons.main() runs only as a script)

from icons import chaikin, glossy, material, outline, pose  # noqa: E402

ARGS = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
OUT = os.path.abspath(ARGS[0] if ARGS else "ui2d-out")
ONLY = set(ARGS[1:]) or {"tabs", "backdrop", "seal"}


def cycles(width, height, samples):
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
    scene.cycles.samples = samples
    scene.cycles.use_denoising = True
    scene.render.resolution_x, scene.render.resolution_y = width, height
    scene.render.image_settings.file_format = "PNG"
    scene.render.image_settings.color_mode = "RGBA"
    scene.view_settings.view_transform = "Standard"
    return scene


def ortho(scale, aspect_y=1.0):
    cam_data = bpy.data.cameras.new("camera")
    cam_data.type = "ORTHO"
    cam_data.ortho_scale = scale
    cam = bpy.data.objects.new("camera", cam_data)
    cam.location = (0, -10, 0)
    cam.rotation_euler = (math.pi / 2, 0, 0)
    bpy.context.collection.objects.link(cam)
    bpy.context.scene.camera = cam
    return cam


# ---------------------------------------------------------------- tab glyphs

def helmet():
    # A great helm: a domed cap over the visor slit, cheek plates split by the nose gap.
    cap = [(0.8 * math.cos(math.pi * i / 24), 0.08 + 0.84 * math.sin(math.pi * i / 24)) for i in range(25)]
    cheek = [(-0.8, -0.06), (-0.09, -0.06), (-0.09, -0.92), (-0.4, -0.88), (-0.62, -0.8), (-0.76, -0.66),
             (-0.8, -0.5)]
    return [chaikin(list(reversed(cap)), 1), list(reversed(cheek)), [(-x, y) for x, y in cheek]]


def flame():
    pts = [(0.0, -0.95), (0.52, -0.84), (0.8, -0.5), (0.8, -0.08), (0.6, 0.32), (0.4, 0.66), (0.22, 1.02),
           (0.06, 0.6), (-0.06, 0.4), (-0.22, 0.7), (-0.4, 0.3), (-0.68, 0.0), (-0.8, -0.38), (-0.66, -0.74),
           (-0.38, -0.9)]
    return [chaikin(pts, 3)]


def swords():
    blade = [(0.0, 1.0), (0.1, 0.78), (0.1, -0.32), (0.3, -0.32), (0.3, -0.44), (0.08, -0.44), (0.08, -0.78),
             (0.14, -0.86), (0.0, -0.98), (-0.14, -0.86), (-0.08, -0.78), (-0.08, -0.44), (-0.3, -0.44),
             (-0.3, -0.32), (-0.1, -0.32), (-0.1, 0.78)]
    out = []
    for angle in (math.radians(42), math.radians(-42)):
        c, s = math.cos(angle), math.sin(angle)
        out.append([(0.92 * (x * c - y * s), 0.92 * (x * s + y * c)) for x, y in blade])
    return out


def flag():
    pole = [(-0.72, -0.96), (-0.58, -0.96), (-0.58, 0.94), (-0.72, 0.94)]
    cloth = []
    for i in range(17):
        u = i / 16
        cloth.append((-0.58 + 1.36 * u, 0.9 - 0.08 * math.sin(u * math.pi * 2)))
    for i in range(16, -1, -1):
        u = i / 16
        cloth.append((-0.58 + 1.36 * u, 0.04 - 0.08 * math.sin(u * math.pi * 2) - 0.06 * u))
    return [pole, cloth]


def rrect(x0, y0, x1, y1, r, steps=6):
    pts = []
    for cx, cy, a0 in ((x1 - r, y0 + r, -90), (x1 - r, y1 - r, 0), (x0 + r, y1 - r, 90), (x0 + r, y0 + r, 180)):
        for i in range(steps + 1):
            a = math.radians(a0 + 90 * i / steps)
            pts.append((cx + r * math.cos(a), cy + r * math.sin(a)))
    return pts


def book():
    # A closed journal: cover, a spine band and a bookmark ribbon hanging out of the pages.
    cover = rrect(-0.5, -0.86, 0.68, 0.86, 0.12)
    spine = rrect(-0.76, -0.86, -0.58, 0.86, 0.06)
    ribbon = [(0.22, -0.7), (0.4, -0.7), (0.4, -1.0), (0.31, -0.9), (0.22, -1.0)]
    return [cover, spine, ribbon]


GLYPHS = {"you": helmet, "talents": flame, "history": swords, "voyage": flag, "diary": book}


def tabs():
    for on in (False, True):
        for name, shape in GLYPHS.items():
            bpy.ops.wm.read_factory_settings(use_empty=True)
            scene = cycles(128, 128, 64)
            scene.render.film_transparent = True
            ortho(2.35)
            icons.softbox("key", (3, 3), (-1.5, -4, 3), (math.radians(55), 0, math.radians(-20)), 9.0)
            icons.softbox("fill", (3, 3), (2, -4, -1), (math.radians(100), 0, math.radians(25)), 2.5)
            color = (0.06, 0.42, 1.0) if on else (0.78, 0.84, 0.9)
            mat = material(name, glossy(color, 0.32, coat=0.6, emission=0.4 if on else 0.3))
            parts = [outline(f"{name}{i}", pts, 0.05, 0.035, mat) for i, pts in enumerate(shape())]
            pose(parts, tilt=0, turn=0)
            scene.render.filepath = os.path.join(OUT, f"tab-{name}{'-on' if on else ''}.png")
            bpy.ops.render.render(write_still=True)


# ---------------------------------------------------------------- backdrop

def emission_plane(name, size, location, build):
    bpy.ops.mesh.primitive_plane_add(size=1, location=location, rotation=(math.pi / 2, 0, 0))
    obj = bpy.context.active_object
    obj.name = name
    obj.scale = (size[0], size[1], 1)
    obj.data.materials.append(material(name, build))
    return obj


def backdrop():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    scene = cycles(804, 1748, 48)
    scene.render.film_transparent = False
    w, h = 4.02, 8.74
    ortho(h)

    def room(nodes, links):
        # Local plane coordinates: x across, y up, both in -0.5..0.5.
        coord = nodes.new("ShaderNodeTexCoord")
        sep = nodes.new("ShaderNodeSeparateXYZ")
        links.new(coord.outputs["Generated"], sep.inputs[0])
        # Vertical wash: lamp-lit navy at the top sinking to abyss.
        ramp = nodes.new("ShaderNodeValToRGB")
        ramp.color_ramp.elements[0].color = (0.0012, 0.004, 0.008, 1)
        ramp.color_ramp.elements[1].color = (0.009, 0.03, 0.055, 1)
        ramp.color_ramp.elements.new(0.62).color = (0.005, 0.017, 0.032, 1)
        links.new(sep.outputs["Y"], ramp.inputs["Fac"])
        # A haze from a lamp above the top edge.
        lamp = nodes.new("ShaderNodeVectorMath")
        lamp.operation = "DISTANCE"
        lamp.inputs[1].default_value = (0.5, 1.08, 0)
        links.new(coord.outputs["Generated"], lamp.inputs[0])
        halo = nodes.new("ShaderNodeValToRGB")
        halo.color_ramp.elements[0].color = (0.05, 0.2, 0.42, 1)
        halo.color_ramp.elements[1].position = 0.55
        halo.color_ramp.elements[1].color = (0, 0, 0, 1)
        links.new(lamp.outputs["Value"], halo.inputs["Fac"])
        # Shafts: stripes in the angle around the lamp, broken up by noise.
        dx = nodes.new("ShaderNodeMath")
        dx.operation = "SUBTRACT"
        dx.inputs[1].default_value = 0.5
        links.new(sep.outputs["X"], dx.inputs[0])
        dy = nodes.new("ShaderNodeMath")
        dy.operation = "SUBTRACT"
        dy.inputs[0].default_value = 1.08
        links.new(sep.outputs["Y"], dy.inputs[1])
        angle = nodes.new("ShaderNodeMath")
        angle.operation = "ARCTAN2"
        links.new(dx.outputs[0], angle.inputs[0])
        links.new(dy.outputs[0], angle.inputs[1])
        stripes = nodes.new("ShaderNodeMath")
        stripes.operation = "SINE"
        mul = nodes.new("ShaderNodeMath")
        mul.operation = "MULTIPLY"
        mul.inputs[1].default_value = 17.0
        links.new(angle.outputs[0], mul.inputs[0])
        noise = nodes.new("ShaderNodeTexNoise")
        noise.inputs["Scale"].default_value = 3.0
        links.new(coord.outputs["Generated"], noise.inputs["Vector"])
        warp = nodes.new("ShaderNodeMath")
        warp.operation = "MULTIPLY_ADD"
        warp.inputs[1].default_value = 4.0
        links.new(noise.outputs["Fac"], warp.inputs[0])
        links.new(mul.outputs[0], warp.inputs[2])
        links.new(warp.outputs[0], stripes.inputs[0])
        shaft = nodes.new("ShaderNodeMapRange")
        shaft.inputs["From Min"].default_value = 0.55
        shaft.inputs["From Max"].default_value = 1.0
        links.new(stripes.outputs[0], shaft.inputs["Value"])
        fade = nodes.new("ShaderNodeMapRange")
        fade.inputs["From Min"].default_value = 0.95
        fade.inputs["From Max"].default_value = 0.0
        links.new(lamp.outputs["Value"], fade.inputs["Value"])
        beam = nodes.new("ShaderNodeMath")
        beam.operation = "MULTIPLY"
        links.new(shaft.outputs[0], beam.inputs[0])
        links.new(fade.outputs[0], beam.inputs[1])
        beam_col = nodes.new("ShaderNodeMix")
        beam_col.data_type = "RGBA"
        beam_col.blend_type = "ADD"
        beam_col.inputs["B"].default_value = (0.011, 0.038, 0.08, 1)
        links.new(beam.outputs[0], beam_col.inputs["Factor"])
        links.new(halo.outputs["Color"], beam_col.inputs["A"])
        total = nodes.new("ShaderNodeMix")
        total.data_type = "RGBA"
        total.blend_type = "ADD"
        total.inputs["Factor"].default_value = 1.0
        links.new(ramp.outputs["Color"], total.inputs["A"])
        links.new(beam_col.outputs["Result"], total.inputs["B"])
        em = nodes.new("ShaderNodeEmission")
        links.new(total.outputs["Result"], em.inputs["Color"])
        return em.outputs["Emission"]

    emission_plane("room", (w, h), (0, 1, 0), room)

    # Out-of-focus motes: soft discs that brighten toward their centres.
    def mote(strength, color):
        def build(nodes, links):
            weight = nodes.new("ShaderNodeLayerWeight")
            weight.inputs["Blend"].default_value = 0.5
            power = nodes.new("ShaderNodeMath")
            power.operation = "POWER"
            power.inputs[1].default_value = 1.6
            inv = nodes.new("ShaderNodeMath")
            inv.operation = "SUBTRACT"
            inv.inputs[0].default_value = 1.0
            links.new(weight.outputs["Facing"], inv.inputs[1])
            links.new(inv.outputs[0], power.inputs[0])
            em = nodes.new("ShaderNodeEmission")
            em.inputs["Color"].default_value = (*color, 1)
            strength_node = nodes.new("ShaderNodeMath")
            strength_node.operation = "MULTIPLY"
            strength_node.inputs[1].default_value = strength
            links.new(power.outputs[0], strength_node.inputs[0])
            links.new(strength_node.outputs[0], em.inputs["Strength"])
            transparent = nodes.new("ShaderNodeBsdfTransparent")
            add = nodes.new("ShaderNodeAddShader")
            links.new(transparent.outputs[0], add.inputs[0])
            links.new(em.outputs[0], add.inputs[1])
            return add.outputs[0]
        return build

    random.seed(7)
    for i in range(26):
        r = random.uniform(0.025, 0.08) * (1.5 if random.random() < 0.15 else 1)
        x, y = random.uniform(-w / 2, w / 2), random.uniform(-h / 2, h / 2)
        top = (y + h / 2) / h
        bpy.ops.mesh.primitive_uv_sphere_add(radius=r, location=(x, 0, y), segments=24, ring_count=12)
        sphere = bpy.context.active_object
        for poly in sphere.data.polygons:
            poly.use_smooth = True
        tint = (0.35, 0.7, 1.0) if random.random() < 0.8 else (0.6, 0.5, 1.0)
        sphere.data.materials.append(material(f"mote{i}", mote(random.uniform(0.08, 0.3) * (0.4 + top), tint)))
    scene.render.filepath = os.path.join(OUT, "backdrop.png")
    bpy.ops.render.render(write_still=True)


# ---------------------------------------------------------------- seal

def seal():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    scene = cycles(512, 512, 48)
    scene.render.film_transparent = True
    ortho(2.3)
    glow = material("seal", icons.emission(3.0, (0.25, 0.68, 1.0)))
    faint = material("seal-faint", icons.emission(1.6, (0.3, 0.6, 1.0)))

    def ring(name, radius, width, mat, n=160):
        pts = [(radius * math.cos(math.tau * i / n), radius * math.sin(math.tau * i / n)) for i in range(n)]
        return outline(name, pts, 0.0, width, mat, fill=False)

    ring("outer", 1.0, 0.012, glow)
    ring("outer2", 0.93, 0.006, faint)
    ring("inner", 0.62, 0.008, glow)
    # Runes: small notched marks between the outer rings.
    for i in range(24):
        a = math.tau * i / 24
        c, s = math.cos(a), math.sin(a)
        k = i % 3
        local = [[(-0.02, -0.025), (0.02, -0.025), (0.0, 0.03)],
                 [(-0.025, 0.0), (0.0, -0.028), (0.025, 0.0), (0.0, 0.028)],
                 [(-0.012, -0.03), (0.012, -0.03), (0.012, 0.03), (-0.012, 0.03)]][k]
        pts = [(0.965 * c + (x * -s + y * c) * 1.0, 0.965 * s + (x * c + y * s) * 1.0) for x, y in local]
        outline(f"rune{i}", pts, 0.0, 0.0, glow)
    # Two squares turned against each other inside the inner ring, and a small core ring.
    for t in range(2):
        sq = [(0.6 * math.cos(math.pi / 4 * t + math.tau * j / 4), 0.6 * math.sin(math.pi / 4 * t + math.tau * j / 4))
              for j in range(4)]
        outline(f"square{t}", sq, 0.0, 0.006, faint, fill=False)
    ring("core", 0.24, 0.006, faint)
    scene.render.filepath = os.path.join(OUT, "seal.png")
    bpy.ops.render.render(write_still=True)


os.makedirs(OUT, exist_ok=True)
if "tabs" in ONLY:
    tabs()
if "backdrop" in ONLY:
    backdrop()
if "seal" in ONLY:
    seal()
