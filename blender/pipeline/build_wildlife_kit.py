#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""Build the wildlife / season / element asset kit in LIVE Blender.

Import-safe: importing only defines helpers; ``build_all()`` touches the scene.
Everything lands in ONE new collection, ``PP_WILDLIFE_KIT``. Re-running clears
only that collection — the default Cube/Light/Camera and the two existing kits
are never touched.

Objects (one joined, grounded mesh each, export_group == object name):

    10 creatures   WILD_<token>_01
     4 seasons     SEASON_<token>_01
     5 elements    ELEM_<token>_01

Run via the Blender MCP bridge: execute this file's contents, then build_all().
Exports go to blender/exports/gltf/wildlife_kit/ via export_gltf.py.
"""

from __future__ import annotations

import math
import os

import bpy

KIT_COLLECTION = "PP_WILDLIFE_KIT"

WILDLIFE = (
    "stamp_golem_herd", "fax_swarm", "meeting_minotaur", "coffee_machine_beast",
    "paper_moth", "ink_slug", "rubber_chicken", "filing_cabinet_crawler",
    "tuesday_ghost", "approval_hound",
)

SEASONS = (
    "internship_thaw", "audit_bloom", "filing_drought", "eternal_review_frost",
)

ELEMENTS = ("paper", "ink", "stamp_resin", "fax", "tuesday")

PALETTE = {
    "paper": "#E8D9B5",
    "ink": "#2E2440",
    "stamp": "#B5402F",
    "resin": "#C98A3A",
    "metal": "#8A939B",
    "bone": "#D8D2BC",
    "meat": "#7C5C4A",
    "glow": "#6FD6C2",
    "frost": "#BBD9E8",
    "warning": "#E0B23C",
}


# ---------------------------------------------------------------------------
# scene helpers
# ---------------------------------------------------------------------------

def workspace_root() -> str:
    here = os.path.dirname(os.path.abspath(__file__))
    return os.path.dirname(os.path.dirname(here))


def strip_dup_suffix(name: str) -> str:
    while name.endswith(".001"):
        name = name[:-4]
    return name


def srgb_to_linear(channel: float) -> float:
    return channel / 12.92 if channel <= 0.04045 else ((channel + 0.055) / 1.055) ** 2.4


def hex_to_linear_rgba(value: str):
    value = value.lstrip("#")
    r = srgb_to_linear(int(value[0:2], 16) / 255.0)
    g = srgb_to_linear(int(value[2:4], 16) / 255.0)
    b = srgb_to_linear(int(value[4:6], 16) / 255.0)
    return (r, g, b, 1.0)


def make_palette():
    materials = {}
    for name, colour in PALETTE.items():
        mat = bpy.data.materials.new("MAT_wild_%s" % name)
        mat.diffuse_color = hex_to_linear_rgba(colour)
        mat.use_nodes = True
        shader = next(
            (n for n in mat.node_tree.nodes if n.type == "BSDF_PRINCIPLED"), None
        )
        if shader is not None:
            shader.inputs["Base Color"].default_value = mat.diffuse_color
            shader.inputs["Roughness"].default_value = 0.72
        materials[name] = mat
    return materials


def ensure_collection():
    existing = bpy.data.collections.get(KIT_COLLECTION)
    if existing is not None:
        for obj in list(existing.objects):
            bpy.data.objects.remove(obj, do_unlink=True)
        bpy.data.collections.remove(existing)
    kit = bpy.data.collections.new(KIT_COLLECTION)
    bpy.context.scene.collection.children.link(kit)
    return kit


def link_only(obj, kit):
    for collection in list(obj.users_collection):
        collection.objects.unlink(obj)
    kit.objects.link(obj)
    return obj


def primitive(kind, kit, material, location=(0, 0, 0), scale=(1, 1, 1),
              rotation=(0, 0, 0), segments=12):
    # Blender 5.x exposes UV spheres, not the legacy primitive_sphere_add.
    operator_kind = {"sphere": "uv_sphere"}.get(kind, kind)
    add = getattr(bpy.ops.mesh, "primitive_%s_add" % operator_kind)
    kwargs = {"location": location, "rotation": rotation}
    if kind == "sphere":
        kwargs["segments"] = segments
        kwargs["ring_count"] = max(6, segments // 2)
    elif kind == "cylinder":
        kwargs["vertices"] = segments
    elif kind == "cone":
        kwargs["vertices"] = segments
    elif kind == "torus":
        kwargs["major_segments"] = segments
        kwargs["minor_segments"] = 8
    add(**kwargs)
    obj = bpy.context.object
    obj.scale = scale
    bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)
    link_only(obj, kit)
    obj.data.materials.append(material)
    return obj


def box(kit, material, centre, size, rotation=(0, 0, 0)):
    # primitive_cube_add makes a 2x2x2 cube; bake the desired extents.
    return primitive("cube", kit, material, centre,
                     (size[0] / 2.0, size[1] / 2.0, size[2] / 2.0), rotation)


def finalize(name, parts, kit):
    bpy.ops.object.select_all(action="DESELECT")
    for part in parts:
        part.select_set(True)
    bpy.context.view_layer.objects.active = parts[0]
    bpy.ops.object.join()
    obj = bpy.context.object
    obj.name = strip_dup_suffix(name)
    # Ground the joined mesh: origin at base, Z=0, scale (1,1,1).
    min_z = min((obj.matrix_world @ v.co).z for v in obj.data.vertices)
    for vertex in obj.data.vertices:
        vertex.co.z -= min_z
    obj.location = (0.0, 0.0, 0.0)
    obj.rotation_euler = (0.0, 0.0, 0.0)
    obj.scale = (1.0, 1.0, 1.0)
    obj["export_group"] = obj.name
    return obj


# ---------------------------------------------------------------------------
# creature builders — each returns a list of primitive parts
# ---------------------------------------------------------------------------

def stamp_golem_herd(kit, m):
    parts = [box(kit, m["stamp"], (0, 0, 0.46), (0.94, 0.70, 0.92))]
    for dx in (-0.48, 0.0, 0.48):
        parts.append(primitive("cylinder", kit, m["stamp"],
                               (dx, 0.28, 1.02), (0.21, 0.21, 0.13), segments=10))
        parts.append(box(kit, m["metal"], (dx, 0.28, 0.68), (0.10, 0.10, 0.42)))
    parts.append(box(kit, m["ink"], (0, -0.40, 0.30), (0.62, 0.16, 0.44)))
    return parts


def fax_swarm(kit, m):
    parts = []
    for i in range(7):
        angle = i * (2 * math.pi / 7)
        x, y = 0.42 * math.cos(angle), 0.42 * math.sin(angle)
        parts.append(box(kit, m["metal"], (x, y, 0.34 + 0.06 * (i % 3)),
                         (0.26, 0.20, 0.12), (0, 0, angle)))
        parts.append(box(kit, m["paper"], (x * 1.5, y * 1.5, 0.52),
                         (0.30, 0.18, 0.02), (0, 0, angle)))
    return parts


def meeting_minotaur(kit, m):
    parts = [box(kit, m["meat"], (0, 0, 0.62), (0.70, 0.92, 1.00))]
    parts.append(box(kit, m["ink"], (0, -0.48, 1.06), (0.46, 0.30, 0.42)))
    for sx in (-1, 1):
        parts.append(primitive("cone", kit, m["bone"],
                               (sx * 0.30, -0.62, 1.34), (0.08, 0.08, 0.34),
                               (sx * 0.42, 0, 0), segments=8))
    parts.append(primitive("torus", kit, m["resin"],
                           (0, 0, 0.86), (0.5, 0.5, 0.5), segments=12))
    return parts


def coffee_machine_beast(kit, m):
    parts = [box(kit, m["metal"], (0, 0, 0.52), (0.72, 0.58, 1.04))]
    parts.append(box(kit, m["ink"], (0, -0.32, 0.80), (0.44, 0.08, 0.30)))
    parts.append(primitive("cylinder", kit, m["paper"],
                           (0, -0.36, 0.22), (0.20, 0.20, 0.26), segments=10))
    for i in range(3):
        parts.append(primitive("cone", kit, m["glow"],
                               (0.12 * (i - 1), -0.36, 1.26 + 0.12 * i),
                               (0.09, 0.09, 0.26), segments=8))
    return parts


def paper_moth(kit, m):
    parts = [box(kit, m["metal"], (0, 0, 0.42), (0.14, 0.52, 0.14))]
    for sx in (-1, 1):
        parts.append(box(kit, m["paper"], (sx * 0.42, 0, 0.48),
                         (0.72, 0.44, 0.03), (0, sx * 0.22, 0)))
    parts.append(primitive("sphere", kit, m["warning"],
                           (0, -0.30, 0.46), (0.12, 0.12, 0.12)))
    return parts


def ink_slug(kit, m):
    parts = [primitive("sphere", kit, m["ink"],
                       (0, 0, 0.28), (0.72, 0.34, 0.28), segments=14)]
    parts.append(primitive("sphere", kit, m["ink"],
                           (0.56, 0, 0.30), (0.26, 0.26, 0.24), segments=12))
    for i in range(4):
        parts.append(primitive("cone", kit, m["bone"],
                               (-0.42 + i * 0.24, 0, 0.58),
                               (0.05, 0.05, 0.22), segments=8))
    return parts


def rubber_chicken(kit, m):
    parts = [primitive("sphere", kit, m["resin"],
                       (0, 0, 0.50), (0.40, 0.34, 0.38), segments=12)]
    parts.append(primitive("cone", kit, m["warning"],
                           (0, -0.40, 0.56), (0.12, 0.12, 0.26),
                           (math.pi / 2, 0, 0), segments=8))
    for sx in (-1, 1):
        parts.append(box(kit, m["metal"], (sx * 0.16, 0, 0.14), (0.06, 0.06, 0.28)))
    parts.append(box(kit, m["paper"], (0, 0.32, 0.62), (0.18, 0.06, 0.22)))
    return parts


def filing_cabinet_crawler(kit, m):
    parts = [box(kit, m["metal"], (0, 0, 0.46), (0.64, 0.52, 0.92))]
    for i in range(3):
        parts.append(box(kit, m["paper"], (0, -0.28, 0.24 + i * 0.28),
                         (0.48, 0.03, 0.18)))
    for sx in (-1, 1):
        for sy in (-1, 1):
            parts.append(box(kit, m["ink"], (sx * 0.24, sy * 0.18, 0.09),
                             (0.08, 0.08, 0.18)))
    return parts


def tuesday_ghost(kit, m):
    parts = [primitive("sphere", kit, m["frost"],
                       (0, 0, 0.66), (0.32, 0.30, 0.32), segments=14)]
    parts.append(primitive("cone", kit, m["frost"],
                           (0, 0, 0.28), (0.30, 0.30, 0.54),
                           (math.pi, 0, 0), segments=10))
    parts.append(box(kit, m["paper"], (0, -0.28, 0.70), (0.34, 0.02, 0.34)))
    parts.append(box(kit, m["ink"], (0, -0.30, 0.70), (0.22, 0.02, 0.04)))
    return parts


def approval_hound(kit, m):
    parts = [box(kit, m["meat"], (0, 0.10, 0.44), (0.34, 0.66, 0.34))]
    parts.append(box(kit, m["meat"], (0, -0.34, 0.56), (0.30, 0.28, 0.30)))
    parts.append(primitive("cylinder", kit, m["stamp"],
                           (0, -0.20, 0.60), (0.19, 0.19, 0.10), segments=10))
    for sx in (-1, 1):
        for sy in (-1, 1):
            parts.append(box(kit, m["ink"], (sx * 0.12, 0.10 + sy * 0.22, 0.13),
                             (0.07, 0.07, 0.26)))
    parts.append(box(kit, m["bone"], (0, 0.50, 0.50), (0.08, 0.28, 0.08),
                     (0.6, 0, 0)))
    return parts


# ---------------------------------------------------------------------------
# season emblems + element totems
# ---------------------------------------------------------------------------

def season_emblems(kit, m):
    out = {}
    out["internship_thaw"] = [
        primitive("cylinder", kit, m["warning"], (0, 0, 0.12), (0.46, 0.46, 0.06), segments=12),
        primitive("sphere", kit, m["glow"], (0, 0, 0.52), (0.24, 0.24, 0.24)),
    ]
    out["audit_bloom"] = [
        primitive("cylinder", kit, m["resin"], (0, 0, 0.10), (0.38, 0.38, 0.05), segments=12),
        primitive("sphere", kit, m["paper"], (0, 0, 0.36), (0.18, 0.18, 0.18)),
        box(kit, m["stamp"], (0.34, 0, 0.36), (0.36, 0.10, 0.05)),
        box(kit, m["stamp"], (-0.34, 0, 0.36), (0.36, 0.10, 0.05)),
    ]
    out["filing_drought"] = [
        primitive("cylinder", kit, m["metal"], (0, 0, 0.34), (0.34, 0.34, 0.18), segments=12),
        box(kit, m["warning"], (0, 0, 0.34), (0.80, 0.10, 0.10)),
        box(kit, m["warning"], (0, 0, 0.34), (0.10, 0.80, 0.10)),
    ]
    out["eternal_review_frost"] = [
        primitive("cone", kit, m["frost"], (0, 0, 0.42), (0.36, 0.36, 0.84), segments=8),
        primitive("cone", kit, m["frost"], (0.34, 0, 0.30), (0.18, 0.18, 0.60), segments=8),
        primitive("cone", kit, m["frost"], (-0.34, 0, 0.30), (0.18, 0.18, 0.60), segments=8),
    ]
    return out


def element_totems(kit, m):
    out = {}
    out["paper"] = [box(kit, m["paper"], (0, 0, 0.30 + i * 0.10),
                        (0.52, 0.40, 0.03), (0, 0, i * 0.06)) for i in range(5)]
    out["ink"] = [primitive("sphere", kit, m["ink"], (0, 0, 0.30), (0.34, 0.34, 0.34)),
                  primitive("cone", kit, m["ink"], (0, 0, 0.66), (0.20, 0.20, 0.50), segments=10)]
    out["stamp_resin"] = [primitive("cylinder", kit, m["resin"], (0, 0, 0.14), (0.34, 0.34, 0.08), segments=12),
                          box(kit, m["metal"], (0, 0, 0.44), (0.12, 0.12, 0.60)),
                          primitive("cylinder", kit, m["stamp"], (0, 0, 0.78), (0.24, 0.24, 0.12), segments=12)]
    out["fax"] = [box(kit, m["metal"], (0, 0, 0.30), (0.60, 0.44, 0.24)),
                  box(kit, m["paper"], (0, -0.26, 0.46), (0.44, 0.02, 0.30)),
                  box(kit, m["ink"], (0, -0.28, 0.46), (0.28, 0.02, 0.04))]
    out["tuesday"] = [box(kit, m["paper"], (0, 0, 0.40), (0.52, 0.10, 0.52)),
                      primitive("sphere", kit, m["glow"], (0, 0, 0.78), (0.14, 0.14, 0.14))]
    return out


# ---------------------------------------------------------------------------
# entry point
# ---------------------------------------------------------------------------

CREATURE_BUILDERS = {
    "stamp_golem_herd": stamp_golem_herd,
    "fax_swarm": fax_swarm,
    "meeting_minotaur": meeting_minotaur,
    "coffee_machine_beast": coffee_machine_beast,
    "paper_moth": paper_moth,
    "ink_slug": ink_slug,
    "rubber_chicken": rubber_chicken,
    "filing_cabinet_crawler": filing_cabinet_crawler,
    "tuesday_ghost": tuesday_ghost,
    "approval_hound": approval_hound,
}


def build_all():
    kit = ensure_collection()
    palette = make_palette()
    created = {"wildlife": [], "seasons": [], "elements": []}

    for token in WILDLIFE:
        parts = CREATURE_BUILDERS[token](kit, palette)
        obj = finalize("WILD_%s_01" % token, parts, kit)
        created["wildlife"].append(obj.name)

    for token, parts in season_emblems(kit, palette).items():
        created["seasons"].append(finalize("SEASON_%s_01" % token, parts, kit).name)

    for token, parts in element_totems(kit, palette).items():
        created["elements"].append(finalize("ELEM_%s_01" % token, parts, kit).name)

    names = [n for group in created.values() for n in group]
    report = {
        "collection": KIT_COLLECTION,
        "counts": {
            "wildlife": len(created["wildlife"]),
            "seasons": len(created["seasons"]),
            "elements": len(created["elements"]),
            "meshes": len(names),
            "materials": len(palette),
        },
        "created": created,
    }
    print("WILDLIFE_KIT: %d wildlife / %d seasons / %d elements / %d meshes / %d materials" % (
        report["counts"]["wildlife"], report["counts"]["seasons"],
        report["counts"]["elements"], report["counts"]["meshes"],
        report["counts"]["materials"],
    ))
    return report


if __name__ == "__main__":
    build_all()
