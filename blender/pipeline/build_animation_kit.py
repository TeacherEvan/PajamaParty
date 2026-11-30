#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""Build the construction / upgrade / active-machinery / loading kit in LIVE Blender.

Import-safe: importing only defines helpers; call ``build_all()`` to touch the
scene. Everything lands in ONE new collection, ``PP_ANIMATION_KIT``; re-running
clears only that collection. Default Cube/Light/Camera and the other three kits
are never touched.

Objects (one joined, grounded mesh each; export_group == object name):

    3 construction scaffolds   CONSTRUCT_<role>_01
    6 upgrade add-on tiers     UPGRADE_<role>_<02|03>
    4 active-mine parts        MINE_base_01 / GEAR_mine_01 / PRESS_mine_01 / CONVEYOR_mine_01
    3 loading emblems          LOAD_<token>_01

The mine's moving parts are deliberately SEPARATE objects so Godot can rotate /
bob them procedurally. Naming contract: GEAR_* / PRESS_* / CONVEYOR_*.
Exports go to blender/exports/gltf/animation_kit/ via export_gltf.py (tag mode).
"""

from __future__ import annotations

import math
import os

import bpy

KIT_COLLECTION = "PP_ANIMATION_KIT"

ROLES = ("paper_mill", "committee", "ministry_seat")

PALETTE = {
    "paper": "#E8D9B5",
    "ink": "#2E2440",
    "stamp": "#B5402F",
    "resin": "#C98A3A",
    "metal": "#8A939B",
    "wood": "#8B6A46",
    "bone": "#D8D2BC",
    "glow": "#6FD6C2",
    "gold": "#E0B23C",
}


def strip_dup_suffix(name):
    while name.endswith(".001"):
        name = name[:-4]
    return name


def linear(channel):
    return channel / 12.92 if channel <= 0.04045 else ((channel + 0.055) / 1.055) ** 2.4


def rgba(value):
    value = value.lstrip("#")
    return (linear(int(value[0:2], 16) / 255.0),
            linear(int(value[2:4], 16) / 255.0),
            linear(int(value[4:6], 16) / 255.0), 1.0)


def make_palette():
    out = {}
    for name, colour in PALETTE.items():
        mat = bpy.data.materials.new("MAT_anim_%s" % name)
        mat.diffuse_color = rgba(colour)
        mat.use_nodes = True
        shader = next((n for n in mat.node_tree.nodes if n.type == "BSDF_PRINCIPLED"), None)
        if shader is not None:
            shader.inputs["Base Color"].default_value = mat.diffuse_color
            shader.inputs["Roughness"].default_value = 0.7
        out[name] = mat
    return out


def ensure_collection():
    old = bpy.data.collections.get(KIT_COLLECTION)
    if old is not None:
        for obj in list(old.objects):
            bpy.data.objects.remove(obj, do_unlink=True)
        bpy.data.collections.remove(old)
    kit = bpy.data.collections.new(KIT_COLLECTION)
    bpy.context.scene.collection.children.link(kit)
    return kit


def primitive(kind, kit, material, location=(0, 0, 0), scale=(1, 1, 1),
              rotation=(0, 0, 0), segments=12):
    # Blender 5.x: uv_sphere, not the legacy sphere operator.
    op = {"sphere": "uv_sphere"}.get(kind, kind)
    getattr(bpy.ops.mesh, "primitive_%s_add" % op)(
        location=location, rotation=rotation,
        **({"vertices": segments} if kind in ("cylinder", "cone") else {}),
        **({"segments": segments, "ring_count": max(6, segments // 2)}
           if kind == "sphere" else {}),
        **({"major_segments": segments, "minor_segments": 8}
           if kind == "torus" else {}),
    )
    obj = bpy.context.object
    obj.scale = scale
    bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)
    for c in list(obj.users_collection):
        c.objects.unlink(obj)
    kit.objects.link(obj)
    obj.data.materials.append(material)
    return obj


def box(kit, m, centre, size, rotation=(0, 0, 0)):
    return primitive("cube", kit, m, centre,
                     (size[0] / 2.0, size[1] / 2.0, size[2] / 2.0), rotation)


def finalize(name, parts, kit):
    bpy.ops.object.select_all(action="DESELECT")
    for p in parts:
        p.select_set(True)
    bpy.context.view_layer.objects.active = parts[0]
    bpy.ops.object.join()
    obj = bpy.context.object
    obj.name = strip_dup_suffix(name)
    min_z = min((obj.matrix_world @ v.co).z for v in obj.data.vertices)
    for v in obj.data.vertices:
        v.co.z -= min_z
    obj.location = (0.0, 0.0, 0.0)
    obj.rotation_euler = (0.0, 0.0, 0.0)
    obj.scale = (1.0, 1.0, 1.0)
    obj["export_group"] = obj.name
    return obj


# ---------------------------------------------------------------------------
# construction scaffolds — an unfinished building inside a wooden frame
# ---------------------------------------------------------------------------

def scaffold(role, kit, m):
    parts = []
    for sx in (-1, 1):
        for sy in (-1, 1):
            parts.append(box(kit, m["wood"], (sx * 0.44, sy * 0.36, 0.60),
                             (0.08, 0.08, 1.20)))
    for z in (0.30, 0.90, 1.20):
        parts.append(box(kit, m["wood"], (0, -0.36, z), (0.92, 0.08, 0.06)))
        parts.append(box(kit, m["wood"], (0, 0.36, z), (0.92, 0.08, 0.06)))
    if role == "paper_mill":
        parts.append(box(kit, m["paper"], (0, 0, 0.28), (0.62, 0.50, 0.50)))
        parts.append(primitive("cylinder", kit, m["metal"],
                               (0.46, 0, 0.70), (0.20, 0.20, 0.12), segments=10))
    elif role == "committee":
        parts.append(primitive("cylinder", kit, m["ink"],
                               (0, 0, 0.46), (0.36, 0.36, 0.22), segments=12))
        parts.append(box(kit, m["stamp"], (0, -0.42, 0.62), (0.50, 0.06, 0.08)))
    else:
        parts.append(box(kit, m["bone"], (0, 0, 0.50), (0.56, 0.52, 0.96)))
        parts.append(box(kit, m["gold"], (0, -0.30, 1.02), (0.26, 0.05, 0.10)))
    # crane arm and hanging hook
    parts.append(box(kit, m["metal"], (0.62, 0, 1.30), (0.80, 0.08, 0.08)))
    parts.append(box(kit, m["ink"], (0.96, 0, 1.02), (0.04, 0.04, 0.52)))
    return parts


# ---------------------------------------------------------------------------
# upgrade add-ons: snap-on tiers that visually enlarge an existing building
# ---------------------------------------------------------------------------

def upgrade(role, tier, kit, m):
    parts = []
    levels = 1 if tier == 2 else 2
    for i in range(levels):
        z = 1.18 + i * 0.52
        parts.append(box(kit, m["paper"], (0, 0, z), (0.66, 0.56, 0.44)))
        parts.append(box(kit, m["metal"], (0, -0.30, z), (0.70, 0.04, 0.06)))
    parts.append(primitive("cylinder", kit, m["gold"] if tier == 3 else m["resin"],
                           (0.30, 0.26, 1.90 if levels == 2 else 1.48),
                           (0.06, 0.06, 0.30), segments=8))
    if tier == 3:
        parts.append(primitive("torus", kit, m["glow"],
                               (0, 0, 2.02 if levels == 2 else 1.60),
                               (0.30, 0.30, 0.30), segments=10))
    if role == "paper_mill":
        parts.append(primitive("cylinder", kit, m["metal"],
                               (-0.40, 0, 0.90), (0.16, 0.16, 0.24), segments=10))
    elif role == "committee":
        parts.append(box(kit, m["stamp"], (0, -0.36, 0.90), (0.34, 0.05, 0.18)))
    else:
        parts.append(box(kit, m["gold"], (0, -0.34, 0.90), (0.30, 0.04, 0.12)))
    return parts


# ---------------------------------------------------------------------------
# active mine: base + three SEPARATE moving parts
# ---------------------------------------------------------------------------

def mine_parts(kit, m):
    parts = {}

    parts["MINE_base_01"] = [
        box(kit, m["ink"], (0, 0, 0.36), (1.00, 0.84, 0.72)),
        box(kit, m["metal"], (0, -0.48, 0.22), (0.44, 0.06, 0.30)),
        box(kit, m["resin"], (-0.40, 0, 0.82), (0.14, 0.14, 0.60)),
    ]

    gear = [primitive("cylinder", kit, m["gold"], (0, 0, 0.16),
                      (0.32, 0.32, 0.10), segments=12)]
    for i in range(8):
        a = i * (2 * math.pi / 8)
        gear.append(box(kit, m["gold"],
                        (0.34 * math.cos(a), 0.34 * math.sin(a), 0.16),
                        (0.10, 0.10, 0.10), (0, 0, a)))
    parts["GEAR_mine_01"] = gear

    parts["PRESS_mine_01"] = [
        box(kit, m["metal"], (0, 0, 0.62), (0.10, 0.10, 0.72)),
        primitive("cylinder", kit, m["stamp"], (0, 0, 0.24),
                  (0.20, 0.20, 0.12), segments=10),
    ]

    conveyor = [box(kit, m["metal"], (0, 0, 0.10), (1.10, 0.34, 0.06))]
    for i in range(4):
        conveyor.append(box(kit, m["paper"],
                            (-0.36 + i * 0.24, 0, 0.16), (0.16, 0.22, 0.02)))
    parts["CONVEYOR_mine_01"] = conveyor
    return parts


# ---------------------------------------------------------------------------
# loading emblems
# ---------------------------------------------------------------------------

def loading_emblems(kit, m):
    parts = {}
    parts["LOAD_stamp_01"] = [
        primitive("cylinder", kit, m["stamp"], (0, 0, 0.12), (0.34, 0.34, 0.08), segments=12),
        box(kit, m["metal"], (0, 0, 0.42), (0.10, 0.10, 0.58)),
        primitive("cylinder", kit, m["gold"], (0, 0, 0.76), (0.22, 0.22, 0.10), segments=12),
    ]
    parts["LOAD_form_01"] = [
        box(kit, m["paper"], (0, 0, 0.36), (0.46, 0.02, 0.64), (0.18, 0, 0)),
        box(kit, m["ink"], (0, -0.02, 0.44), (0.28, 0.01, 0.03), (0.18, 0, 0)),
        box(kit, m["ink"], (0, -0.02, 0.30), (0.28, 0.01, 0.03), (0.18, 0, 0)),
    ]
    parts["LOAD_calendar_01"] = [
        box(kit, m["paper"], (0, 0, 0.38), (0.54, 0.06, 0.54)),
        primitive("sphere", kit, m["glow"], (0, 0, 0.82), (0.12, 0.12, 0.12)),
        box(kit, m["ink"], (0, -0.05, 0.52), (0.30, 0.02, 0.04)),
    ]
    return parts


def build_all():
    kit = ensure_collection()
    m = make_palette()
    created = {"construct": [], "upgrade": [], "mine": [], "loading": []}

    for role in ROLES:
        created["construct"].append(
            finalize("CONSTRUCT_%s_01" % role, scaffold(role, kit, m), kit).name
        )
        for tier in (2, 3):
            created["upgrade"].append(
                finalize("UPGRADE_%s_%02d" % (role, tier),
                         upgrade(role, tier, kit, m), kit).name
            )

    for name, part_list in mine_parts(kit, m).items():
        created["mine"].append(finalize(name, part_list, kit).name)

    for name, part_list in loading_emblems(kit, m).items():
        created["loading"].append(finalize(name, part_list, kit).name)

    meshes = sum(len(v) for v in created.values())
    print("ANIMATION_KIT: %d construct / %d upgrade / %d mine / %d loading / %d meshes / %d materials" % (
        len(created["construct"]), len(created["upgrade"]), len(created["mine"]),
        len(created["loading"]), meshes, len(m),
    ))
    return {"collection": KIT_COLLECTION, "counts": {
        "construct": len(created["construct"]), "upgrade": len(created["upgrade"]),
        "mine": len(created["mine"]), "loading": len(created["loading"]),
        "meshes": meshes, "materials": len(m),
    }, "created": created}


if __name__ == "__main__":
    build_all()
