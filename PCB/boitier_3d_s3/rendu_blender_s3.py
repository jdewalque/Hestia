"""Rendus des trois bijoux S3 a partir des STL produits par bijoux_s3.py.

Lancer : /Applications/Blender.app/Contents/MacOS/Blender -b -P rendu_blender_s3.py -- [echantillons]
Sorties : apercus/rendu_pendentif.png, rendu_bracelet.png, rendu_papillon.png

Les pieces sont montees comme dans le bijou ferme : la face avant (imprimee
retournee) est remise a l'endroit, la bague du bouton collee dessus.
Rendu "impression 3D mate", un materiau par piece. 1 unite Blender = 1 cm.
"""
import math
import os
import sys

import bpy
from mathutils import Vector

HERE = os.path.dirname(os.path.abspath(__file__))
argv = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
SAMPLES = int(argv[0]) if argv else 96
S = 0.1

# Empilement : doit rester egal a bijoux_s3.py
T = 10.5
SPLIT_Z, LAP_H = 8.3, 0.9

BIJOUX = {
    # nom : (dossier/prefixe, centre du bouton, couleur coque, couleur face, camera)
    "pendentif": ("pendentif/galet_s3", (0.0, 1.5), (0.16, 0.42, 0.33), (0.55, 0.78, 0.68), (-45, 40)),
    "bracelet": ("bracelet/bracelet", (0.0, 0.0), (0.12, 0.13, 0.15), (0.30, 0.32, 0.35), (-30, 50)),
    "papillon": ("papillon/papillon", (0.0, 1.5), (0.55, 0.25, 0.45), (0.92, 0.78, 0.86), (-20, 58)),
}


def clear():
    bpy.ops.wm.read_factory_settings(use_empty=True)


def material(name, rgb, rough=0.55, spec=0.35):
    m = bpy.data.materials.new(name)
    b = m.node_tree.nodes["Principled BSDF"]
    b.inputs["Base Color"].default_value = (*rgb, 1)
    b.inputs["Roughness"].default_value = rough
    if "Specular IOR Level" in b.inputs:
        b.inputs["Specular IOR Level"].default_value = spec
    return m


def load(path, mat, flip=False, dz=0.0, dx=0.0, dy=0.0):
    bpy.ops.wm.stl_import(filepath=path)
    ob = bpy.context.selected_objects[0]
    ob.scale = (S, S, S)
    if flip:
        ob.rotation_euler = (0, math.pi, 0)
    ob.location = (dx * S, dy * S, dz * S)
    ob.data.materials.append(mat)
    bpy.ops.object.shade_auto_smooth(angle=math.radians(35))
    return ob


def scene_setup(cam_az, cam_el, target, dist):
    sc = bpy.context.scene
    sc.render.engine = "CYCLES"
    sc.cycles.samples = SAMPLES
    sc.cycles.use_denoising = True
    sc.render.resolution_x, sc.render.resolution_y = 1400, 1100
    sc.view_settings.view_transform = "AgX"
    w = bpy.data.worlds.new("w")
    sc.world = w
    w.node_tree.nodes["Background"].inputs[0].default_value = (0.93, 0.93, 0.91, 1)
    w.node_tree.nodes["Background"].inputs[1].default_value = 0.6
    # sol
    bpy.ops.mesh.primitive_plane_add(size=60, location=(target.x, target.y, -0.001))
    bpy.context.object.data.materials.append(material("sol", (0.90, 0.89, 0.86), rough=0.9))
    # lumieres
    for loc, energy, size in [((-6, -6, 9), 900, 5), ((7, -3, 5), 300, 3), ((0, 8, 6), 250, 4)]:
        bpy.ops.object.light_add(type="AREA", location=loc)
        L = bpy.context.object
        L.data.energy, L.data.size = energy, size
        L.rotation_euler = (Vector(target) - Vector(loc)).to_track_quat("-Z", "Y").to_euler()
    # camera
    az, el = math.radians(cam_az), math.radians(cam_el)
    pos = Vector((dist * math.cos(el) * math.sin(az), -dist * math.cos(el) * math.cos(az), dist * math.sin(el))) + target
    bpy.ops.object.camera_add(location=pos)
    cam = bpy.context.object
    cam.rotation_euler = (target - pos).to_track_quat("-Z", "Y").to_euler()
    cam.data.lens = 85
    sc.camera = cam


def render(name):
    rel, btn, c_back, c_lid, (az, el) = BIJOUX[name]
    clear()
    m_back = material("coque", c_back)
    m_lid = material("face", c_lid)
    m_ring = material("bague", (0.80, 0.62, 0.25), rough=0.3, spec=0.6)
    back = load(os.path.join(HERE, rel + "_coque_arriere.stl"), m_back)
    lid = load(os.path.join(HERE, rel + "_face_avant.stl"), m_lid, flip=True, dz=T)
    ring = load(os.path.join(HERE, "communs/bague_bouton.stl"), m_ring, dz=T, dx=btn[0], dy=btn[1])
    # les STL sont recentres en z mais pas en x/y : la coque arriere fixe le repere
    bpy.context.view_layer.update()
    corners = [back.matrix_world @ Vector(c) for c in back.bound_box]
    lo = Vector((min(c.x for c in corners), min(c.y for c in corners), 0))
    hi = Vector((max(c.x for c in corners), max(c.y for c in corners), T * S))
    target = (lo + hi) / 2
    size = max(hi.x - lo.x, hi.y - lo.y)
    scene_setup(az, el, target, size * 3.0)
    bpy.context.scene.render.filepath = os.path.join(HERE, "apercus", "rendu_%s.png" % name)
    bpy.ops.render.render(write_still=True)
    print("rendu", name)


for n in BIJOUX:
    render(n)
