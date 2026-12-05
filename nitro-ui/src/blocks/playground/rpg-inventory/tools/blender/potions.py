"""Render the potion bottles used by Tixora's inventory.

Run headless:
  /Applications/Blender.app/Contents/MacOS/Blender -b -P tools/blender/potions.py -- <out_dir> [kind ...]

For each bottle it writes two aligned PNGs and one metadata entry:
  <kind>-glass.png  empty glass, cork and twine, rendered with Cycles "transparent glass",
                    so only reflections, rims and caustic edges carry alpha. The app draws
                    the liquid (tgfx) underneath this layer.
  <kind>-mask.png   white silhouette of the cavity the liquid may fill.
  potions.json      per kind, in normalized image coordinates (0..1, y down): the cavity
                    bounds and the y of an empty and a full liquid level.
"""

import json
import math
import os
import sys

import bmesh
import bpy
from bpy_extras.object_utils import world_to_camera_view
from mathutils import Vector

ARGS = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
OUT = os.path.abspath(ARGS[0] if ARGS else "potions-out")
ONLY = set(ARGS[1:])
WIDTH, HEIGHT = 640, 768
ORTHO = 3.4
CENTER_Z = 1.5
TILT = math.radians(7)


def lip(neck, top):
    # A thick, rounded glass lip: half a torus rolled outward, like candy glass.
    cx, cz, r = neck + 0.03, top - 0.1, 0.1
    pts = [(neck, top - 0.22)]
    for i in range(0, 11):
        a = -math.pi / 2 + math.pi * i / 10
        pts.append((cx + r * math.cos(a), cz + r * math.sin(a)))
    return pts + [(neck - 0.03, top)]


def round_profile():
    # A squat flask: a flattened sphere with a short neck.
    pts = [(0.0, 0.0)]
    end = math.acos(0.3 / 1.04)
    for i in range(1, 49):
        t = -math.pi / 2 + (end + math.pi / 2) * i / 48
        pts.append((1.04 * math.cos(t), 0.84 + 0.84 * math.sin(t)))
    top = pts[-1][1]
    return pts + [(0.3, top + 0.14)] + lip(0.3, top + 0.36)


def cone_profile():
    return [(0.0, 0.0), (0.9, 0.0), (1.0, 0.06), (1.02, 0.14), (0.34, 1.66), (0.3, 1.8),
            (0.3, 1.96)] + lip(0.3, 2.18)


def drop_profile():
    # A slender vial: a rounded foot, straight walls, soft shoulders, a short neck.
    pts = [(0.0, 0.0)]
    for i in range(1, 17):
        a = -math.pi / 2 + (math.pi / 2) * i / 16
        pts.append((0.6 * math.cos(a), 0.5 + 0.5 * math.sin(a)))
    pts += [(0.6, 1.45)]
    for i in range(1, 17):
        u = i / 16
        pts.append((0.26 + 0.34 * math.cos(math.pi / 2 * u), 1.45 + 0.36 * math.sin(math.pi / 2 * u)))
    return pts + [(0.26, 2.0)] + lip(0.26, 2.22)


def onion_profile():
    # A teardrop: a round belly low down narrowing smoothly into the neck.
    pts = [(0.0, 0.0)]
    for i in range(1, 25):
        z = 0.7 * i / 24
        pts.append((0.78 * math.sqrt(max(0.0, 1 - ((0.7 - z) / 0.7) ** 2)), z))
    for i in range(1, 33):
        u = i / 32
        z = 0.7 + 1.05 * u
        pts.append((0.24 + 0.54 * math.cos(math.pi / 2 * u) ** 1.4, z))
    return pts + [(0.24, 1.95)] + lip(0.24, 2.17)


def hex_profile():
    return [(0.0, 0.0), (0.86, 0.0), (0.94, 0.08), (0.94, 1.3), (0.7, 1.54), (0.3, 1.7),
            (0.3, 1.86)] + lip(0.3, 2.08)


# kind: (profile, segments, smooth, full liquid z, empty liquid z, cork style)
KINDS = {
    "round": (round_profile, 72, True, 1.36, 0.1, "dome"),
    "hex": (hex_profile, 6, False, 1.36, 0.1, "dome"),
    "cone": (cone_profile, 72, True, 1.3, 0.1, "dome"),
    "drop": (drop_profile, 72, True, 1.62, 0.1, "point"),
    "onion": (onion_profile, 72, True, 1.4, 0.1, "point"),
}


def clear():
    bpy.ops.wm.read_factory_settings(use_empty=True)


def lathe(name, profile, steps, smooth, scale=1.0, z_from=None, z_to=None):
    mesh = bpy.data.meshes.new(name)
    bm = bmesh.new()
    pts = [(r * scale, z) for r, z in profile]
    if z_from is not None:
        pts = [(r, max(z, z_from)) for r, z in pts]
    if z_to is not None:
        pts = [(r, min(z, z_to)) for r, z in pts]
    verts = [bm.verts.new((r, 0.0, z)) for r, z in pts]
    for a, b in zip(verts, verts[1:]):
        bm.edges.new((a, b))
    geom = list(bm.verts) + list(bm.edges)
    bmesh.ops.spin(bm, geom=geom, cent=(0, 0, 0), axis=(0, 0, 1), angle=math.tau, steps=steps,
                   use_duplicate=False)
    bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=1e-4)
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    bm.to_mesh(mesh)
    bm.free()
    obj = bpy.data.objects.new(name, mesh)
    bpy.context.collection.objects.link(obj)
    if smooth:
        for poly in mesh.polygons:
            poly.use_smooth = True
        mod = obj.modifiers.new("subsurf", "SUBSURF")
        mod.levels = mod.render_levels = 2
    else:
        bevel = obj.modifiers.new("bevel", "BEVEL")
        bevel.width = 0.035
        bevel.segments = 3
        obj.modifiers.new("subsurf", "SUBSURF").render_levels = 1
        for poly in mesh.polygons:
            poly.use_smooth = True
    return obj


def material(name, build):
    mat = bpy.data.materials.new(name)
    mat.use_nodes = True
    nodes, links = mat.node_tree.nodes, mat.node_tree.links
    nodes.clear()
    out = nodes.new("ShaderNodeOutputMaterial")
    links.new(build(nodes, links), out.inputs["Surface"])
    return mat


def glass_shader(nodes, links):
    bsdf = nodes.new("ShaderNodeBsdfPrincipled")
    # A faint lavender tint, as in candy glass.
    bsdf.inputs["Base Color"].default_value = (0.86, 0.86, 1.0, 1)
    bsdf.inputs["Roughness"].default_value = 0.03
    bsdf.inputs["IOR"].default_value = 1.47
    bsdf.inputs["Transmission Weight"].default_value = 1.0
    bsdf.inputs["Coat Weight"].default_value = 0.6
    bsdf.inputs["Coat Roughness"].default_value = 0.02
    return bsdf.outputs["BSDF"]


def cork_shader(nodes, links):
    bsdf = nodes.new("ShaderNodeBsdfPrincipled")
    noise = nodes.new("ShaderNodeTexNoise")
    noise.inputs["Scale"].default_value = 38.0
    noise.inputs["Detail"].default_value = 8.0
    ramp = nodes.new("ShaderNodeValToRGB")
    # Candy-shop maroon cork, like a lacquered stopper.
    ramp.color_ramp.elements[0].color = (0.045, 0.007, 0.005, 1)
    ramp.color_ramp.elements[1].color = (0.19, 0.032, 0.022, 1)
    links.new(noise.outputs["Fac"], ramp.inputs["Fac"])
    links.new(ramp.outputs["Color"], bsdf.inputs["Base Color"])
    bump = nodes.new("ShaderNodeBump")
    bump.inputs["Strength"].default_value = 0.6
    links.new(noise.outputs["Fac"], bump.inputs["Height"])
    links.new(bump.outputs["Normal"], bsdf.inputs["Normal"])
    bsdf.inputs["Roughness"].default_value = 0.6
    bsdf.inputs["Coat Weight"].default_value = 0.15
    bsdf.inputs["Coat Roughness"].default_value = 0.35
    return bsdf.outputs["BSDF"]


def twine_shader(nodes, links):
    bsdf = nodes.new("ShaderNodeBsdfPrincipled")
    bsdf.inputs["Base Color"].default_value = (0.78, 0.55, 0.28, 1)
    bsdf.inputs["Roughness"].default_value = 0.6
    return bsdf.outputs["BSDF"]


def emission_shader(strength, color=(1, 1, 1, 1)):
    def build(nodes, links):
        em = nodes.new("ShaderNodeEmission")
        em.inputs["Color"].default_value = color
        em.inputs["Strength"].default_value = strength
        return em.outputs["Emission"]
    return build


def softbox(name, size, location, rotation, strength, color=(1, 1, 1, 1)):
    bpy.ops.mesh.primitive_plane_add(size=1, location=location, rotation=rotation)
    obj = bpy.context.active_object
    obj.name = name
    obj.scale = (size[0], size[1], 1)
    obj.data.materials.append(material(name, emission_shader(strength, color)))
    # Seen only in reflections: refraction through the bottle must show the (transparent)
    # background, otherwise a lens-flipped light panel fills the body.
    obj.visible_camera = False
    obj.visible_shadow = False
    obj.visible_transmission = False
    return obj


def neck_and_top(profile):
    neck = min(r for r, z in profile if z > profile[-1][1] - 0.6)
    top = max(z for r, z in profile)
    return neck, top


def build_bottle(kind):
    make, steps, smooth, full_z, empty_z, cork_style = KINDS[kind]
    profile = make()
    glass = lathe(f"{kind}-glass", profile, steps, smooth)
    # A thin wall, not a solid lens: light crosses two near-parallel surfaces, so the
    # empty bottle stays clear instead of showing dark total-internal-reflection wedges.
    shell = glass.modifiers.new("shell", "SOLIDIFY")
    shell.thickness = 0.06
    shell.offset = -1.0
    bpy.context.view_layer.objects.active = glass
    while glass.modifiers[0].name != "shell":
        bpy.ops.object.modifier_move_up(modifier="shell")
    glass.data.materials.append(material("glass", glass_shader))
    neck, top = neck_and_top(profile)
    # A chunky stopper: a rounded dome, or a pointed flame-like knob.
    if cork_style == "point":
        cork_profile = [(0.0, top + 0.56), (neck * 0.35, top + 0.5), (neck * 0.95, top + 0.3),
                        (neck * 1.3, top + 0.14), (neck * 1.25, top + 0.04), (neck * 1.02, top - 0.04),
                        (neck * 0.9, top - 0.2), (0.0, top - 0.2)]
    else:
        cork_profile = [(0.0, top + 0.36), (neck * 0.95, top + 0.35), (neck * 1.3, top + 0.27),
                        (neck * 1.36, top + 0.12), (neck * 1.25, top + 0.03), (neck * 1.02, top - 0.04),
                        (neck * 0.9, top - 0.2), (0.0, top - 0.2)]
    cork = lathe(f"{kind}-cork", cork_profile, 48, True)
    cork.data.materials.append(material("cork", cork_shader))
    twine = None
    # The cavity is the inner wall: the same profile pulled in by the glass thickness,
    # stopping at the neck so the liquid never fills the cork.
    # Stop at the neck: the lip bulges outward, and clamping it would flare the cavity.
    cut = top - 0.3
    inner = [p for p in profile if p[1] < cut] + [(neck, cut)]
    cavity = lathe(f"{kind}-cavity", inner, steps, smooth, scale=0.92, z_from=0.07)
    cavity.data.materials.append(material("mask", emission_shader(1.0)))
    return glass, [cork], cavity, full_z, empty_z


def camera():
    cam_data = bpy.data.cameras.new("camera")
    cam_data.type = "ORTHO"
    cam_data.ortho_scale = ORTHO
    cam = bpy.data.objects.new("camera", cam_data)
    distance = 12
    cam.location = (0, -distance * math.cos(TILT), CENTER_Z + distance * math.sin(TILT))
    cam.rotation_euler = (math.pi / 2 - TILT, 0, 0)
    bpy.context.collection.objects.link(cam)
    bpy.context.scene.camera = cam
    return cam


def lights():
    # Tall strips left and right give the vertical streaks of studio glass; a top box
    # lights the cork; a cool back rim separates the silhouette from a dark card.
    softbox("strip-left", (1.2, 5.0), (-3.0, -2.8, 1.6), (math.radians(90), 0, math.radians(-47)), 22.0)
    # A small bright window up and to the left: the crisp specular "sparkle" of candy glass.
    softbox("window", (1.1, 0.8), (-2.0, -3.6, 3.6), (math.radians(62), 0, math.radians(-30)), 40.0)
    softbox("strip-right", (0.35, 5.0), (3.4, -2.2, 1.6), (math.radians(90), 0, math.radians(55)), 11.0,
            (0.75, 0.9, 1.0, 1))
    softbox("top", (3.0, 3.0), (0, -0.8, 5.0), (math.radians(-12), 0, 0), 5.0)
    softbox("rim", (4.0, 5.0), (0, 4.0, 1.6), (math.radians(90), 0, 0), 5.0, (0.6, 0.85, 1.0, 1))
    world = bpy.data.worlds.new("world")
    world.use_nodes = True
    # A dim lavender sky: glass picks it up as a Fresnel rim, the camera never sees it.
    world.node_tree.nodes["Background"].inputs["Color"].default_value = (0.62, 0.6, 1.0, 1)
    world.node_tree.nodes["Background"].inputs["Strength"].default_value = 0.32
    bpy.context.scene.world = world


def setup_render():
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
    scene.cycles.use_denoising = True
    scene.cycles.max_bounces = 16
    scene.cycles.transmission_bounces = 16
    scene.cycles.glossy_bounces = 8
    scene.render.resolution_x = WIDTH
    scene.render.resolution_y = HEIGHT
    scene.render.film_transparent = True
    scene.cycles.film_transparent_glass = True
    scene.cycles.film_transparent_roughness = 0.1
    scene.render.image_settings.file_format = "PNG"
    scene.render.image_settings.color_mode = "RGBA"
    scene.view_settings.view_transform = "Standard"
    scene.view_settings.look = "None"


def render(path, samples):
    scene = bpy.context.scene
    scene.cycles.samples = samples
    scene.render.filepath = path
    bpy.ops.render.render(write_still=True)


def project(cam, point):
    co = world_to_camera_view(bpy.context.scene, cam, Vector(point))
    return co.x, 1.0 - co.y


def bounds(cam, obj):
    deps = bpy.context.evaluated_depsgraph_get()
    mesh = obj.evaluated_get(deps).to_mesh()
    pts = [project(cam, obj.matrix_world @ v.co) for v in mesh.vertices]
    xs, ys = [p[0] for p in pts], [p[1] for p in pts]
    return {"left": min(xs), "right": max(xs), "top": min(ys), "bottom": max(ys)}


def main():
    os.makedirs(OUT, exist_ok=True)
    meta_path = os.path.join(OUT, "potions.json")
    meta = json.load(open(meta_path)) if os.path.exists(meta_path) else {}
    for kind in KINDS:
        if ONLY and kind not in ONLY:
            continue
        clear()
        setup_render()
        cam = camera()
        lights()
        glass, extras, cavity, full_z, empty_z = build_bottle(kind)
        cavity.hide_render = True
        render(os.path.join(OUT, f"{kind}-glass.png"), 160)
        for obj in [glass] + extras:
            obj.hide_render = True
        cavity.hide_render = False
        render(os.path.join(OUT, f"{kind}-mask.png"), 24)
        box = bounds(cam, cavity)
        # The liquid surface is drawn at the front edge of the cavity, so project the
        # level at the front-most point of the cavity (y = -radius).
        meta[kind] = {
            "cavity": box,
            "full": project(cam, (0, 0, full_z))[1],
            "empty": project(cam, (0, 0, empty_z))[1],
            "size": [WIDTH, HEIGHT],
        }
    json.dump(meta, open(meta_path, "w"), indent=2)


main()
