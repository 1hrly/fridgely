"""Render Sprig's welcome expression as a static iOS icon with Blender Cycles."""

import math
from pathlib import Path
import sys
import tempfile

import bpy
from mathutils import Euler
import numpy as np
from PIL import Image, ImageFilter


def material(name, rgb, roughness=0.51):
    mat = bpy.data.materials.new(name)
    mat.use_nodes = True
    shader = mat.node_tree.nodes.get("Principled BSDF")
    color = [int(rgb[i:i+2], 16) / 255 for i in (0, 2, 4)]
    shader.inputs["Base Color"].default_value = [((v + 0.055) / 1.055) ** 2.4 for v in color] + [1]
    shader.inputs["Roughness"].default_value = roughness
    return mat


def form(name, rings, mat):
    n = len(rings[0])
    faces = [(i*n+j, i*n+(j+1)%n, (i+1)*n+(j+1)%n, (i+1)*n+j)
             for i in range(len(rings)-1) for j in range(n)]
    faces.extend([tuple(reversed(range(n))), tuple(range((len(rings)-1)*n, len(rings)*n))])
    mesh = bpy.data.meshes.new(name)
    mesh.from_pydata([v for ring in rings for v in ring], [], faces)
    obj = bpy.data.objects.new(name, mesh)
    bpy.context.collection.objects.link(obj)
    obj.parent = sprig
    mesh.materials.append(mat)
    for polygon in mesh.polygons:
        polygon.use_smooth = True
    return obj


def oval(name, position, size, mat):
    bpy.ops.mesh.primitive_uv_sphere_add(segments=80, ring_count=48, location=position)
    obj = bpy.context.object
    obj.name, obj.parent, obj.scale = name, sprig, size
    obj.data.materials.append(mat)
    bpy.ops.object.shade_smooth()
    return obj


# Offset the curved door silhouette at each depth to round the edges independently
# of the large top corners and the much smaller corners at the freezer seam.
def panel(name, x, front, back, top, bottom, width, radii, bevel, mat):
    rings = []
    for side in (1, -1):
        for i in range(13):
            angle = math.pi / 2 * (1 - i / 12 if side == 1 else i / 12)
            y = (back - bevel if side == 1 else front + bevel) + side * bevel * math.sin(angle)
            inset = bevel * (1 - math.cos(angle))
            ring = []
            for quadrant in range(4):
                radius = radii[quadrant // 2]
                cx = x + (1 if quadrant in (0, 3) else -1) * (width/2 - radius)
                cz = top - radius if quadrant < 2 else bottom + radius
                for j in range(33):
                    theta = (quadrant + j / 32) * math.pi / 2
                    ring.append((cx + (radius-inset)*math.cos(theta), y, cz + (radius-inset)*math.sin(theta)))
            rings.append(ring)
    form(name, rings, mat)


def leaf(side, length, height, width, mat):
    rings = []
    for i in range(97):
        t = (i + 0.01) / 96.02
        curve = math.sin(math.pi*t)
        w = width * curve**0.74
        ring = []
        for j in range(64):
            angle = j * math.tau / 64
            u = math.cos(angle)
            v = math.sin(angle)
            # A shallow central fold and two plump lobes catch the light differently.
            x = side*(length*t - 18*curve - w*u*0.6)
            z = 204 + height*t + 19*curve + w*u*0.8
            y = -42 + 40*t - 64*curve + w*(v*0.46 + 0.16*math.exp(-u*u*21) - u*side*0.20)
            ring.append((x, y, z))
        rings.append(ring if side < 0 else ring[::-1])
    form("Sprout", rings, mat)


def smile():
    # The grin and tongue share a curved perimeter, as in sprig.cjs.
    for name, paths, y, mat in [
        ("Smile", [((-94, 44), (-62, 32), (54, 32), (94, 44)),
                   ((94, 44), (92, -82), (-84, -94), (-94, 44))], -231, ink),
        ("Tongue", [((-61, -28), (-33, 3), (32, 5), (64, -26)),
                    ((64, -26), (30, -68), (-26, -69), (-61, -28))], -244, coral)
    ]:
        curve = bpy.data.curves.new(name, "CURVE")
        curve.dimensions = "2D"
        curve.fill_mode = "BOTH"
        curve.extrude = 6
        curve.bevel_depth = 7 if name == "Smile" else 3
        curve.bevel_resolution = 6
        spline = curve.splines.new("BEZIER")
        spline.bezier_points.add(1)
        for i, point in enumerate(spline.bezier_points):
            point.co = (*paths[i][0], 0)
            point.handle_left = (*paths[i-1][2], 0)
            point.handle_right = (*paths[i][1], 0)
        spline.use_cyclic_u = True
        spline.resolution_u = 64
        obj = bpy.data.objects.new(name, curve)
        bpy.context.collection.objects.link(obj)
        obj.parent = sprig
        obj.location = (24, y, -186)
        obj.rotation_euler = (math.pi/2, 0, 0)
        curve.materials.append(mat)


def light(name, location, size, power, color):
    bpy.ops.object.light_add(type="AREA", location=location)
    lamp = bpy.context.object
    lamp.name = name
    lamp.rotation_euler = (-lamp.location).to_track_quat("-Z", "Y").to_euler()
    lamp.data.shape = "DISK"
    lamp.data.size, lamp.data.energy, lamp.data.color = size, power, color


def render(path, size):
    scene = bpy.context.scene
    scene.render.engine = "CYCLES"
    scene.cycles.samples = 16 if size < 1024 else 72
    scene.cycles.use_denoising = True
    scene.cycles.max_bounces = 5
    scene.render.film_transparent = True
    scene.render.resolution_x = scene.render.resolution_y = size
    scene.render.resolution_percentage = 100
    scene.render.filepath = str(path)
    scene.view_settings.view_transform = "Standard"
    scene.world = bpy.data.worlds.new("Studio")
    scene.world.color = (0.29, 0.32, 0.41)
    bpy.ops.object.camera_add(location=(0, -30, 0), rotation=(math.pi/2, 0, 0))
    scene.camera = bpy.context.object
    scene.camera.data.type = "ORTHO"
    scene.camera.data.ortho_scale = 11.9
    light("Window", (-5, -8, 8), 7, 1120, (1, 0.95, 0.84))
    light("Bounce", (6, -6, 1), 6, 425, (0.73, 0.89, 1))
    light("Rim", (4, 4, 6), 5, 480, (0.88, 0.97, 1))
    bpy.ops.render.render(write_still=True)


def composite(path, output):
    foreground = Image.open(path).convert("RGBA")
    size = foreground.width
    y, x = np.mgrid[:size, :size] / size
    t = np.clip(0.7*y + 0.3*x, 0, 1)
    background = np.array([255, 236, 133]) + t[:, :, None] * np.array([0, -69, -110])
    backdrop = Image.fromarray(background.astype(np.uint8))
    shadow = foreground.getchannel("A").filter(ImageFilter.GaussianBlur(size * 0.045))
    backdrop.paste((178, 75, 10), (int(size*0.02), int(size*0.04)), shadow.point(lambda a: a * 0.38))
    backdrop.paste(foreground, mask=foreground.getchannel("A"))
    # Fridgely's signature sparkles, in cream against sunflower yellow.
    for cx, cy, radius in [(0.13, 0.246, 0.053), (0.856, 0.165, 0.069)]:
        sparkle = Image.new("RGBA", (size, size))
        yy, xx = np.mgrid[:size, :size] / size
        dx = (xx - cx) / radius
        dy = (yy - cy) / radius
        star = np.clip((1 - np.abs(dx)**0.62 - np.abs(dy)**0.62) * radius * size, 0, 1)
        rgba = np.zeros((size, size, 4), dtype=np.uint8)
        rgba[..., 0] = 255
        rgba[..., 1] = 255
        rgba[..., 2] = 231
        rgba[..., 3] = (star * 245).astype(np.uint8)
        sparkle = Image.fromarray(rgba, "RGBA")
        backdrop.paste(sparkle, mask=sparkle.getchannel("A").filter(ImageFilter.GaussianBlur(size * 0.001)))
    backdrop.resize((min(size, 1024),)*2, Image.Resampling.LANCZOS).save(output)


if __name__ == "__main__":
    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.ops.object.empty_add()
    sprig = bpy.context.object
    sprig.scale = (0.01,)*3
    sprig.rotation_euler = Euler(tuple(map(math.radians, (4, -8, -14))), "ZXY")
    sprig.location = (0.18, 0, 0.68)
    mint = material("Mint enamel", "87EDBC")
    edge = material("Cabinet", "26BC8D")
    pine = material("Grips", "008070")
    ink = material("Smile", "063732")
    cream = material("Cream", "FFFDF2")
    pupil = material("Evergreen", "033530", 0.36)
    blush = material("Apricot", "FF8966")
    coral = material("Coral", "FF594E")
    panel("Cabinet", 0, -163, 220, 225, -700, 752, (162, 100), 52, edge)
    panel("Seal", 0, -203, -127, 183, -650, 728, (155, 80), 24, pine)
    panel("Top door", 0, -225, -122, 225, -310, 752, (162, 46), 39, mint)
    panel("Bottom door", 0, -225, -122, -339, -710, 752, (46, 130), 39, mint)
    for top in [-80, -385]:
        panel("Handle", -310, -258, -210, top, top-158, 46, (22, 22), 19, pine)
    leaf(-1, 268, 174, 90, material("Green", "65D94B"))
    leaf(1, 296, 206, 107, material("Lime", "A7ED39"))
    for sign in (-1, 1):
        x = 24 + sign*118
        oval("Eye", (x, -221, -11), (99, 44, 128), cream)
        oval("Pupil", (x+16, -254, -9), (59, 31, 81), pupil)
        oval("Catchlight", (x+3, -284, 25), (17, 7, 18), cream)
        oval("Cheek", (24 + sign*226, -223, -137), (55, 12, 31), blush)
    smile()
    with tempfile.TemporaryDirectory() as folder:
        path = Path(folder) / "sprig.png"
        render(path, int(sys.argv[2]) if len(sys.argv) > 2 else 2048)
        composite(path, sys.argv[1])
