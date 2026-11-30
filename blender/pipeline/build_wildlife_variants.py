#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""Build wildlife variant _02 for all 10 creatures in LIVE Blender.

Import-safe: importing this module only defines helpers and constants; it never
touches the scene. From the Blender console / MCP bridge call ``build_all()``.

What is created (all in the NEW collection ``PP_WILDLIFE_VARIANTS_KIT``)::

    10 wildlife variants  WILD_<token>_02
                          (different pose/scale/prop arrangement from _01)

Every mesh is a single joined object, grounded to Z=0, with rotation and scale
baked in, and carries ``export_group`` == its own base object name.
Re-running clears ONLY this script's own collection; existing assets are never touched.

Creature tokens come from ``data/reference/wildlife.json`` at runtime.
"""

from __future__ import annotations

import math
import os
import random

import bpy

# ---------------------------------------------------------------------------
# constants
# ---------------------------------------------------------------------------
KIT_COLLECTION = "PP_WILDLIFE_VARIANTS_KIT"

WILDLIFE_TOKENS = (
    "stamp_golem_herd",
    "fax_swarm",
    "meeting_minotaur",
    "coffee_machine_beast",
    "paper_moth",
    "ink_slug",
    "rubber_chicken",
    "filing_cabinet_crawler",
    "tuesday_ghost",
    "approval_hound",
)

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

# Fixed seed for reproducible procedural generation
SEED = 424242


# ---------------------------------------------------------------------------
# path / JSON loading
# ---------------------------------------------------------------------------
def workspace_root() -> str:
    here = os.path.dirname(os.path.abspath(__file__))
    return os.path.dirname(os.path.dirname(here))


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
        mat = bpy.data.materials.get("MAT_wild_var_%s" % name)
        if mat is None:
            mat = bpy.data.materials.new("MAT_wild_var_%s" % name)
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
    return primitive("cube", kit, material, centre,
                     (size[0] / 2.0, size[1] / 2.0, size[2] / 2.0), rotation)


def finalize(name, parts, kit):
    bpy.ops.object.select_all(action="DESELECT")
    for part in parts:
        part.select_set(True)
    bpy.context.view_layer.objects.active = parts[0]
    bpy.ops.object.join()
    obj = bpy.context.object
    obj.name = name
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
# Variant creature builders — each returns a list of primitive parts
# These are visually distinct from the _01 versions
# ---------------------------------------------------------------------------

def stamp_golem_herd_v02(kit, m, rng):
    """Variant: Herd in a defensive circle, stamps facing outward."""
    parts = []
    # Central stack of forms
    parts.append(box(kit, m["paper"], (0, 0, 0.30), (0.70, 0.50, 0.60)))
    # 6 golems in a circle, facing outward
    for i in range(6):
        angle = i * (2 * math.pi / 6)
        x, y = 0.60 * math.cos(angle), 0.60 * math.sin(angle)
        # Body rotated to face outward
        rot_z = angle + math.pi  # face away from center
        parts.append(box(kit, m["stamp"], (x, y, 0.46), (0.80, 0.55, 0.82),
                         (0, 0, rot_z)))
        # Stamp head on top
        parts.append(primitive("cylinder", kit, m["stamp"],
                               (x, y, 1.02), (0.18, 0.18, 0.12), (0, 0, rot_z), segments=10))
        # Metal band
        parts.append(box(kit, m["metal"], (x, y, 0.68), (0.08, 0.08, 0.38),
                         (0, 0, rot_z)))
    # Ink well in center
    parts.append(box(kit, m["ink"], (0, 0, 0.18), (0.40, 0.40, 0.36)))
    return parts


def fax_swarm_v02(kit, m, rng):
    """Variant: Swarm in a tight spiral formation descending."""
    parts = []
    for i in range(10):
        # Spiral pattern
        angle = i * (2 * math.pi / 5)
        radius = 0.15 + i * 0.04
        z = 0.30 + i * 0.08
        x, y = radius * math.cos(angle), radius * math.sin(angle)
        # Fax machine body
        parts.append(box(kit, m["metal"], (x, y, z),
                         (0.22, 0.18, 0.10), (0, 0, angle + math.pi/2)))
        # Paper sheet trailing behind
        sheet_angle = angle + math.pi * 0.7
        parts.append(box(kit, m["paper"],
                         (x + 0.35 * math.cos(sheet_angle), y + 0.35 * math.sin(sheet_angle), z + 0.12),
                         (0.28, 0.16, 0.02), (0, 0, sheet_angle)))
    return parts


def meeting_minotaur_v02(kit, m, rng):
    """Variant: Minotaur mid-charge, whiteboard shield raised."""
    parts = []
    # Body leaning forward in charge
    parts.append(box(kit, m["meat"], (0.15, 0, 0.58), (0.65, 0.85, 0.92),
                     (0.15, 0, 0)))
    # Head lowered
    parts.append(box(kit, m["ink"], (0.35, -0.50, 1.02), (0.42, 0.28, 0.38),
                     (0.20, 0, 0)))
    # Horns more aggressive
    for sx in (-1, 1):
        parts.append(primitive("cone", kit, m["bone"],
                               (0.15 + sx * 0.28, -0.68, 1.38), (0.10, 0.10, 0.40),
                               (sx * 0.60, 0.15, 0), segments=8))
    # Whiteboard as shield on left arm
    parts.append(box(kit, m["resin"], (-0.40, 0.20, 0.80), (0.60, 0.06, 0.80),
                     (0, 0.15, -0.30)))
    # Floating action item papers around
    for i in range(4):
        angle = i * (math.pi / 2)
        parts.append(box(kit, m["paper"],
                         (0.50 * math.cos(angle), 0.50 * math.sin(angle), 0.70 + i * 0.12),
                         (0.24, 0.18, 0.02), (0, 0, angle)))
    return parts


def coffee_machine_beast_v02(kit, m, rng):
    """Variant: Dispensing coffee, steam rising, following a unit."""
    parts = []
    # Body slightly tilted forward
    parts.append(box(kit, m["metal"], (0.05, 0, 0.50), (0.68, 0.54, 0.98),
                     (0.10, 0, 0)))
    # Carafe/dispenser extended
    parts.append(box(kit, m["ink"], (0.05, -0.35, 0.85), (0.40, 0.06, 0.28),
                     (0.10, 0, 0)))
    # Coffee pot on side
    parts.append(primitive("cylinder", kit, m["paper"],
                           (-0.32, -0.20, 0.28), (0.16, 0.16, 0.22), segments=10))
    # Steam puffs (glow cones)
    for i in range(4):
        angle = i * (math.pi / 2) + rng.uniform(-0.2, 0.2)
        parts.append(primitive("cone", kit, m["glow"],
                               (0.10 * math.cos(angle), -0.38 + 0.10 * math.sin(angle), 1.18 + i * 0.10),
                               (0.07, 0.07, 0.22), (rng.uniform(-0.3, 0.3), 0, angle), segments=8))
    # Mug being offered
    parts.append(primitive("cylinder", kit, m["warning"],
                           (0.40, 0.10, 0.30), (0.10, 0.10, 0.18), segments=10))
    return parts


def paper_moth_v02(kit, m, rng):
    """Variant: Wings spread wide, landing on a form."""
    parts = []
    # Body
    parts.append(box(kit, m["metal"], (0, 0, 0.40), (0.12, 0.48, 0.12)))
    # Wings fully spread, flat
    for sx in (-1, 1):
        parts.append(box(kit, m["paper"], (sx * 0.50, 0, 0.44),
                         (0.80, 0.48, 0.02), (0, 0, sx * 0.05)))
    # Antennae
    for sx in (-1, 1):
        parts.append(primitive("cylinder", kit, m["warning"],
                               (sx * 0.06, -0.26, 0.48), (0.02, 0.02, 0.14),
                               (0, sx * 0.20, 0), segments=6))
    # Landing on a floating form
    parts.append(box(kit, m["paper"], (0, 0.60, 0.36), (0.60, 0.44, 0.02),
                     (0, 0, rng.uniform(-0.1, 0.1))))
    return parts


def ink_slug_v02(kit, m, rng):
    """Variant: Swollen with swallowed cabinet, about to burst."""
    parts = []
    # Main body - larger, swollen
    parts.append(primitive("sphere", kit, m["ink"],
                           (0, 0, 0.32), (0.82, 0.40, 0.32), segments=16))
    # Visible cabinet shape pressing against side
    parts.append(box(kit, m["metal"], (0.48, 0.05, 0.30), (0.30, 0.22, 0.40),
                     (0.15, 0, 0.10)))
    # Head/mouth area
    parts.append(primitive("sphere", kit, m["ink"],
                           (-0.52, 0, 0.38), (0.30, 0.30, 0.28), segments=12))
    # Bone spikes along back (more pronounced)
    for i in range(5):
        parts.append(primitive("cone", kit, m["bone"],
                               (-0.20 + i * 0.20, 0, 0.62),
                               (0.06, 0.06, 0.28), (rng.uniform(-0.2, 0.2), 0, 0), segments=8))
    # Ink droplets splashing
    for i in range(3):
        angle = i * (2 * math.pi / 3) + rng.uniform(-0.3, 0.3)
        parts.append(primitive("sphere", kit, m["ink"],
                               (0.60 * math.cos(angle), 0.60 * math.sin(angle), 0.20 + i * 0.05),
                               (0.08, 0.08, 0.08), segments=8))
    return parts


def rubber_chicken_v02(kit, m, rng):
    """Variant: Coiled to strike, stamp ready."""
    parts = []
    # Body coiled (S-shape using two spheres)
    parts.append(primitive("sphere", kit, m["resin"],
                           (-0.15, 0, 0.48), (0.38, 0.32, 0.36), segments=12))
    parts.append(primitive("sphere", kit, m["resin"],
                           (0.22, 0, 0.56), (0.36, 0.30, 0.34), segments=12))
    # Head raised, beak open (warning cone)
    parts.append(primitive("cone", kit, m["warning"],
                           (0.38, -0.38, 0.62), (0.14, 0.14, 0.32),
                           (math.pi / 2, 0, -0.30), segments=8))
    # Metal eyes
    for sx in (-1, 1):
        parts.append(box(kit, m["metal"], (0.30 + sx * 0.08, 0.08, 0.20), (0.05, 0.05, 0.24)))
    # Stamp paper in beak/mouth area
    parts.append(box(kit, m["paper"], (0.30, 0.30, 0.58), (0.16, 0.05, 0.20),
                     (0.20, 0, 0)))
    # Coiled spring tail
    for i in range(3):
        z = 0.18 + i * 0.08
        parts.append(primitive("torus", kit, m["metal"],
                               (-0.45, 0, z), (0.12, 0.12, 0.12), segments=10))
    return parts


def filing_cabinet_crawler_v02(kit, m, rng):
    """Variant: Rearing up on back legs, drawers open."""
    parts = []
    # Body tilted back
    parts.append(box(kit, m["metal"], (-0.10, 0, 0.52), (0.58, 0.48, 0.88),
                     (-0.20, 0, 0)))
    # Drawers extended (paper)
    for i in range(4):
        z = 0.18 + i * 0.22
        parts.append(box(kit, m["paper"], (-0.10, -0.32, z), (0.44, 0.02, 0.16),
                         (-0.15, 0, 0)))
    # Front legs (ink boxes) raised
    for sx in (-1, 1):
        for sy in (-1, 1):
            parts.append(box(kit, m["ink"],
                             (sx * 0.20, sy * 0.22 + 0.10, 0.15),
                             (0.07, 0.07, 0.22)))
    # Back legs on ground
    for sx in (-1, 1):
        for sy in (-1, 1):
            parts.append(box(kit, m["ink"],
                             (sx * 0.20 - 0.15, sy * 0.18, 0.09),
                             (0.07, 0.07, 0.18)))
    return parts


def tuesday_ghost_v02(kit, m, rng):
    """Variant: Phasing through a calendar, dates floating."""
    parts = []
    # Main form - more ethereal, tilted
    parts.append(primitive("sphere", kit, m["frost"],
                           (0, 0, 0.68), (0.30, 0.28, 0.30), segments=14))
    parts.append(primitive("cone", kit, m["frost"],
                           (0, 0, 0.24), (0.28, 0.28, 0.50),
                           (math.pi, 0, 0.15), segments=10))
    # Calendar page phasing through
    parts.append(box(kit, m["paper"], (0.10, -0.26, 0.72), (0.32, 0.02, 0.32),
                     (0.10, 0, 0.05)))
    parts.append(box(kit, m["ink"], (0.12, -0.28, 0.72), (0.20, 0.02, 0.03),
                     (0.10, 0, 0.05)))
    # Floating date numbers around
    for i in range(6):
        angle = i * (math.pi / 3)
        r = 0.45
        parts.append(box(kit, m["warning"],
                         (r * math.cos(angle), r * math.sin(angle), 0.55 + i * 0.06),
                         (0.08, 0.08, 0.02), (0, 0, angle + rng.uniform(-0.2, 0.2))))
    # Glow core
    parts.append(primitive("sphere", kit, m["glow"],
                           (0, 0, 0.55), (0.12, 0.12, 0.12), segments=8))
    return parts


def approval_hound_v02(kit, m, rng):
    """Variant: Sniffing a paper trail, tail raised."""
    parts = []
    # Body low, nose to ground
    parts.append(box(kit, m["meat"], (0.10, 0.12, 0.38), (0.32, 0.62, 0.32),
                     (0, 0, 0)))
    # Head extended forward, low
    parts.append(box(kit, m["meat"], (0.10, -0.42, 0.40), (0.28, 0.26, 0.28),
                     (0.10, 0, 0)))
    # Stamp on nose
    parts.append(primitive("cylinder", kit, m["stamp"],
                           (0.10, -0.28, 0.52), (0.17, 0.17, 0.08), segments=10))
    # Legs - front stretched, back coiled
    for sx in (-1, 1):
        # Front legs extended
        parts.append(box(kit, m["ink"],
                         (sx * 0.10, -0.10, 0.10), (0.06, 0.06, 0.24)))
        # Back legs coiled
        parts.append(box(kit, m["ink"],
                         (sx * 0.10, 0.34, 0.16), (0.06, 0.06, 0.20)))
    # Tail raised (bone)
    parts.append(box(kit, m["bone"], (0, 0.56, 0.52), (0.07, 0.30, 0.07),
                     (-0.8, 0, 0)))
    # Paper trail being sniffed
    for i in range(3):
        parts.append(box(kit, m["paper"],
                         (0.10 + i * 0.18, -0.55, 0.03), (0.14, 0.10, 0.02),
                         (0, 0, rng.uniform(-0.15, 0.15))))
    return parts


VARIANT_BUILDERS = {
    "stamp_golem_herd": stamp_golem_herd_v02,
    "fax_swarm": fax_swarm_v02,
    "meeting_minotaur": meeting_minotaur_v02,
    "coffee_machine_beast": coffee_machine_beast_v02,
    "paper_moth": paper_moth_v02,
    "ink_slug": ink_slug_v02,
    "rubber_chicken": rubber_chicken_v02,
    "filing_cabinet_crawler": filing_cabinet_crawler_v02,
    "tuesday_ghost": tuesday_ghost_v02,
    "approval_hound": approval_hound_v02,
}


# ---------------------------------------------------------------------------
# entry point
# ---------------------------------------------------------------------------
def build_all():
    kit = ensure_collection()
    palette = make_palette()
    created = []
    warnings = []

    rng = random.Random(SEED)

    for token in WILDLIFE_TOKENS:
        builder = VARIANT_BUILDERS[token]
        parts = builder(kit, palette, rng)
        obj = finalize("WILD_%s_02" % token, parts, kit)
        created.append(obj.name)

    print("=" * 72)
    print("Prince Parody — Wildlife Variant Builder (_02)")
    print("=" * 72)
    print("Collection      : %s" % KIT_COLLECTION)
    print("Creatures       : 10")
    print("Seed            : %d" % SEED)
    print("-" * 72)
    print("Created %d variant(s):" % len(created))
    for name in created:
        print("  %s" % name)

    if warnings:
        print("-" * 72)
        print("Warnings (%d):" % len(warnings))
        for w in warnings:
            print("  [warn] %s" % w)

    print("=" * 72)
    return {"created": created, "warnings": warnings}


if __name__ == "__main__":
    build_all()