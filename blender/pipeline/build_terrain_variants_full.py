#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""Build biome tile variants (_02, _03), generate LODs, and export to GLB in one Blender session.

This script combines:
1. build_terrain_variants.py - creates HEX_<biome>_02/_03 variants
2. lod_generator.py - generates LOD1/LOD2 for all mesh objects
3. export_gltf.py - exports all tagged objects to GLB files
"""

from __future__ import annotations

import json
import logging
import math
import os
import random
import sys

import bpy

# Configure logging for Blender pipeline
logging.basicConfig(
    level=logging.INFO,
    format="[%(levelname)s] %(message)s"
)
log = logging.getLogger("blender.pipeline")

# ---------------------------------------------------------------------------
# constants (from build_terrain_variants.py)
# ---------------------------------------------------------------------------
KIT_COLLECTION = "PP_TERRAIN_VARIANTS_KIT"

HEX_TILE_NAMES = (
    "HEX_filing_wastes_01",
    "HEX_ink_marshes_01",
    "HEX_rubber_jungle_01",
    "HEX_meeting_marsh_01",
    "HEX_watercooler_oasis_01",
)

VARIANT_SUFFIXES = ("_02", "_03")

BIOME_PROPS = {
    "filing_wastes": {
        "prop_types": [
            ("paper_stack", {"count": (2, 5), "scale": (0.12, 0.18), "height": (0.05, 0.25)}),
            ("folder", {"count": (1, 3), "scale": (0.15, 0.20), "height": (0.02, 0.08)}),
            ("cabinet_drawer", {"count": (1, 2), "scale": (0.20, 0.30), "height": (0.08, 0.15)}),
        ],
        "ground_variance": 0.02,
    },
    "ink_marshes": {
        "prop_types": [
            ("ink_pool", {"count": (2, 5), "scale": (0.15, 0.30), "height": 0.01}),
            ("blotter", {"count": (1, 3), "scale": (0.10, 0.18), "height": 0.015}),
            ("quill", {"count": (1, 2), "scale": (0.05, 0.08), "height": (0.10, 0.20)}),
        ],
        "ground_variance": 0.015,
    },
    "rubber_jungle": {
        "prop_types": [
            ("rubber_plant", {"count": (2, 4), "scale": (0.12, 0.20), "height": (0.20, 0.45)}),
            ("spring_vine", {"count": (1, 3), "scale": (0.08, 0.12), "height": (0.15, 0.35)}),
            ("stamp_fruit", {"count": (1, 2), "scale": (0.10, 0.15), "height": (0.05, 0.12)}),
        ],
        "ground_variance": 0.02,
    },
    "meeting_marsh": {
        "prop_types": [
            ("chair", {"count": (2, 4), "scale": (0.18, 0.25), "height": (0.25, 0.40)}),
            ("whiteboard", {"count": (0, 1), "scale": (0.30, 0.40), "height": (0.50, 0.70)}),
            ("projector", {"count": (0, 1), "scale": (0.12, 0.18), "height": (0.10, 0.15)}),
        ],
        "ground_variance": 0.015,
    },
    "watercooler_oasis": {
        "prop_types": [
            ("cooler", {"count": (1, 1), "scale": (0.18, 0.22), "height": (0.40, 0.50)}),
            ("plant", {"count": (1, 2), "scale": (0.15, 0.22), "height": (0.30, 0.50)}),
            ("mug", {"count": (1, 3), "scale": (0.06, 0.09), "height": 0.02}),
        ],
        "ground_variance": 0.01,
    },
}

SEED = 424242

# ---------------------------------------------------------------------------
# LOD generator constants (from lod_generator.py)
# ---------------------------------------------------------------------------
DEFAULT_LOD1_SUFFIX = "_LOD1"
DEFAULT_LOD2_SUFFIX = "_LOD2"
DEFAULT_RATIO1 = 0.50
DEFAULT_RATIO2 = 0.25
LOD_SUFFIXES = ("_LOD0", "_LOD1", "_LOD2", "_LOD3")
DUP_SUFFIX_RE = __import__("re").compile(r"\.\d{3}$")

# ---------------------------------------------------------------------------
# Export constants (from export_gltf.py)
# ---------------------------------------------------------------------------
DEFAULT_TAG_KEY = "export_group"
EXPORTABLE_TYPES = {"MESH", "ARMATURE", "EMPTY", "CURVE", "FONT", "SURFACE", "META"}

ARG_ALIASES = {
    "use_selection": ("use_selection", "export_selected"),
    "use_visible": ("use_visible", "export_visible"),
    "use_renderable": ("use_renderable", "export_renderable"),
    "use_active_collection": ("use_active_collection", "export_active_collection"),
}


# ---------------------------------------------------------------------------
# path / JSON loading
# ---------------------------------------------------------------------------
def workspace_root():
    here = os.path.dirname(os.path.abspath(__file__))
    while here and not os.path.isdir(os.path.join(here, "data")):
        parent = os.path.dirname(here)
        if parent == here:
            break
        here = parent
    return here


def load_json(relative_path):
    path = os.path.join(workspace_root(), relative_path)
    with open(path, "r", encoding="utf-8") as handle:
        return json.load(handle)


# ---------------------------------------------------------------------------
# colour / material helpers
# ---------------------------------------------------------------------------
def _srgb_to_linear(channel):
    if channel <= 0.04045:
        return channel / 12.92
    return ((channel + 0.055) / 1.055) ** 2.4


def hex_to_linear_rgba(value):
    text = str(value).lstrip("#")
    if len(text) != 6:
        raise ValueError("Expected #RRGGBB colour, got %r" % (value,))
    components = [int(text[i:i + 2], 16) / 255.0 for i in (0, 2, 4)]
    return tuple(_srgb_to_linear(c) for c in components) + (1.0,)


def make_material(name, hex_colour):
    material = bpy.data.materials.get(name)
    if material is None:
        material = bpy.data.materials.new(name=name)

    colour = hex_to_linear_rgba(hex_colour)
    material.diffuse_color = colour
    material.use_nodes = True

    nodes = material.node_tree.nodes
    bsdf = next((node for node in nodes if node.type == "BSDF_PRINCIPLED"), None)
    if bsdf is None:
        bsdf = nodes.new("ShaderNodeBsdfPrincipled")
    bsdf.inputs["Base Color"].default_value = colour
    if "Roughness" in bsdf.inputs:
        bsdf.inputs["Roughness"].default_value = 0.85
    if "Metallic" in bsdf.inputs:
        bsdf.inputs["Metallic"].default_value = 0.0
    return material


def build_palette():
    palette = {}
    biomes = load_json("data/reference/biomes.json")
    for entry in biomes.get("entries", []):
        biome_id = entry["id"]
        visual = entry.get("visual_palette", {})
        for role in ("ground", "accent", "highlight", "hazard"):
            if role in visual:
                key = "bio_%s_%s" % (biome_id, role)
                palette[key] = make_material("MAT_%s_01" % key, visual[role])
    return palette


# ---------------------------------------------------------------------------
# scene / object helpers
# ---------------------------------------------------------------------------
def _strip_dup_suffix(name):
    result = str(name)
    if len(result) > 4 and result[-4] == "." and result[-3:].isdigit():
        return result[:-4]
    return result


def _ensure_object_mode():
    try:
        active = bpy.context.object
        if active is not None and active.mode != "OBJECT":
            bpy.ops.object.mode_set(mode="OBJECT")
    except Exception as exc:
        log.warning("_ensure_object_mode failed: %s", exc)


def _link_only(obj, collection):
    for existing in list(obj.users_collection):
        if existing != collection:
            existing.objects.unlink(obj)
    if collection not in obj.users_collection:
        collection.objects.link(obj)


def _prepare_collection():
    scene = bpy.context.scene
    kit = bpy.data.collections.get(KIT_COLLECTION)
    if kit is None:
        kit = bpy.data.collections.new(KIT_COLLECTION)
        if scene is not None:
            scene.collection.children.link(kit)
    else:
        for obj in list(kit.objects):
            mesh = obj.data if obj.type == "MESH" else None
            bpy.data.objects.remove(obj, do_unlink=True)
            if mesh is not None and mesh.users == 0:
                try:
                    bpy.data.meshes.remove(mesh)
                except Exception as exc:
                    log.warning("Failed to remove mesh %s: %s", mesh.name, exc)
        if scene is not None and scene.collection.children.get(KIT_COLLECTION) is None:
            scene.collection.children.link(kit)
    return kit


def _assign_material(obj, material):
    if material is None or obj.data is None:
        return
    if not hasattr(obj.data, "materials"):
        return
    obj.data.materials.clear()
    obj.data.materials.append(material)


def _box(width, depth, height, location, material, rotation=(0.0, 0.0, 0.0)):
    bpy.ops.mesh.primitive_cube_add(size=1.0, location=location, rotation=rotation)
    obj = bpy.context.object
    obj.scale = (width, depth, height)
    _assign_material(obj, material)
    return obj


def _cylinder(radius, depth, location, vertices=12, material=None,
              rotation=(0.0, 0.0, 0.0)):
    bpy.ops.mesh.primitive_cylinder_add(
        vertices=vertices, radius=radius, depth=depth,
        location=location, rotation=rotation,
    )
    obj = bpy.context.object
    _assign_material(obj, material)
    return obj


def _cone(radius_bottom, radius_top, depth, location, vertices=8, material=None, rotation=(0.0, 0.0, 0.0)):
    bpy.ops.mesh.primitive_cone_add(
        vertices=vertices, radius1=radius_bottom, radius2=radius_top,
        depth=depth, location=location, rotation=rotation,
    )
    obj = bpy.context.object
    _assign_material(obj, material)
    return obj


def _sphere(radius, location, material=None):
    bpy.ops.mesh.primitive_uv_sphere_add(
        segments=12, ring_count=6, radius=radius, location=location,
    )
    obj = bpy.context.object
    _assign_material(obj, material)
    return obj


def _finalize(name, parts, kit, bevel=0.0, warnings=None):
    parts = [part for part in parts if part is not None]
    if not parts:
        raise ValueError("No mesh parts supplied for %s" % name)

    _ensure_object_mode()
    bpy.ops.object.select_all(action="DESELECT")
    for part in parts:
        try:
            part.hide_set(False)
        except Exception as exc:
            log.warning("Failed to unhide part %s: %s", part.name, exc)
        part.select_set(True)
    bpy.context.view_layer.objects.active = parts[0]

    join_result = bpy.ops.object.join()
    if "FINISHED" not in join_result:
        raise RuntimeError("join failed for %s: %s" % (name, join_result))

    obj = parts[0]
    obj.name = name
    base = _strip_dup_suffix(obj.name)
    obj.data.name = base + "_MESH"

    obj.select_set(True)
    bpy.context.view_layer.objects.active = obj
    bpy.ops.object.transform_apply(location=False, rotation=True, scale=True)
    mesh = obj.data
    if mesh.vertices:
        min_z = min(vertex.co.z for vertex in mesh.vertices)
        for vertex in mesh.vertices:
            vertex.co.z -= min_z
    obj.location = (0.0, 0.0, 0.0)
    _link_only(obj, kit)

    if bevel > 0.0:
        modifier = obj.modifiers.new(name="Bevel", type="BEVEL")
        modifier.width = bevel
        modifier.segments = 2
        try:
            modifier.limit_method = "ANGLE"
        except Exception as exc:
            log.warning("Failed to set bevel limit_method: %s", exc)
        try:
            if hasattr(modifier, "affect"):
                modifier.affect = "EDGES"
        except Exception as exc:
            log.warning("Failed to set bevel affect: %s", exc)

    obj["export_group"] = base
    if base != name and warnings is not None:
        warnings.append(
            "name collision for %s -> %s; export_group kept as %s"
            % (name, obj.name, base)
        )
    return obj


# ---------------------------------------------------------------------------
# biome-specific prop builders
# ---------------------------------------------------------------------------
def _make_paper_stack(location, scale, height, material, rng):
    parts = []
    sheet_count = rng.randint(3, 6)
    for i in range(sheet_count):
        z = location[2] + (i * height / sheet_count) + rng.uniform(-0.005, 0.005)
        sheet = _box(
            scale * rng.uniform(0.9, 1.1),
            scale * rng.uniform(0.9, 1.1),
            height / sheet_count * 0.8,
            (location[0] + rng.uniform(-0.02, 0.02),
             location[1] + rng.uniform(-0.02, 0.02),
             z),
            material,
            rotation=(rng.uniform(-0.05, 0.05), rng.uniform(-0.05, 0.05), rng.uniform(0, 2 * math.pi)),
        )
        parts.append(sheet)
    return parts


def _make_folder(location, scale, height, material, rng):
    parts = []
    base = _box(
        scale * 1.2, scale * 0.8, height * 0.3,
        (location[0], location[1], location[2] + height * 0.15),
        material,
        rotation=(0, 0, rng.uniform(0, 2 * math.pi)),
    )
    parts.append(base)
    flap = _box(
        scale * 1.15, scale * 0.75, height * 0.15,
        (location[0] + rng.uniform(-0.02, 0.02),
         location[1] + rng.uniform(-0.02, 0.02),
         location[2] + height * 0.45),
        material,
        rotation=(rng.uniform(-0.15, 0.15), rng.uniform(-0.15, 0.15), rng.uniform(0, 2 * math.pi)),
    )
    parts.append(flap)
    return parts


def _make_cabinet_drawer(location, scale, height, material, rng):
    parts = []
    drawer = _box(
        scale * 1.5, scale * 0.4, height * 0.8,
        (location[0], location[1], location[2] + height * 0.4),
        material,
        rotation=(0, 0, rng.uniform(0, 2 * math.pi)),
    )
    parts.append(drawer)
    handle = _cylinder(
        scale * 0.05, scale * 0.6,
        (location[0], location[1] + scale * 0.2, location[2] + height * 0.4),
        vertices=8, material=material,
    )
    parts.append(handle)
    return parts


def _make_ink_pool(location, scale, height, material, rng):
    pool = _cylinder(
        scale * rng.uniform(0.8, 1.2),
        height,
        (location[0], location[1], location[2] + height * 0.5),
        vertices=16, material=material,
    )
    return [pool]


def _make_blotter(location, scale, height, material, rng):
    blotter = _box(
        scale * rng.uniform(0.9, 1.1),
        scale * rng.uniform(0.7, 1.0),
        height * 0.5,
        (location[0], location[1], location[2] + height * 0.25),
        material,
        rotation=(0, 0, rng.uniform(0, 2 * math.pi)),
    )
    return [blotter]


def _make_quill(location, scale, height, material, rng):
    parts = []
    shaft = _cylinder(
        scale * 0.3, height * 1.5,
        (location[0], location[1], location[2] + height * 0.75),
        vertices=8, material=material,
        rotation=(rng.uniform(-0.2, 0.2), rng.uniform(-0.2, 0.2), rng.uniform(0, 2 * math.pi)),
    )
    parts.append(shaft)
    nib = _cone(
        scale * 0.4, 0, height * 0.3,
        (location[0], location[1], location[2] + height * 0.15),
        vertices=6, material=material,
    )
    parts.append(nib)
    return parts


def _make_rubber_plant(location, scale, height, material, rng):
    parts = []
    trunk = _cylinder(
        scale * 0.15, height * 0.6,
        (location[0], location[1], location[2] + height * 0.3),
        vertices=8, material=material,
    )
    parts.append(trunk)
    leaf_count = rng.randint(3, 5)
    for i in range(leaf_count):
        angle = (i / leaf_count) * 2 * math.pi + rng.uniform(-0.2, 0.2)
        leaf_radius = scale * rng.uniform(0.5, 0.8)
        leaf_height = height * rng.uniform(0.15, 0.25)
        leaf_z = location[2] + height * 0.5 + rng.uniform(-0.05, 0.05)
        leaf = _cone(
            leaf_radius, 0, leaf_height,
            (location[0] + math.cos(angle) * leaf_radius * 0.3,
             location[1] + math.sin(angle) * leaf_radius * 0.3,
             leaf_z),
            vertices=6, material=material,
            rotation=(rng.uniform(-0.3, 0.3), rng.uniform(-0.3, 0.3), angle),
        )
        parts.append(leaf)
    return parts


def _make_spring_vine(location, scale, height, material, rng):
    parts = []
    coils = rng.randint(3, 5)
    for i in range(coils):
        coil_z = location[2] + (i / coils) * height
        coil = _cylinder(
            scale * rng.uniform(0.8, 1.0),
            height / coils * 0.8,
            (location[0] + rng.uniform(-0.05, 0.05),
             location[1] + rng.uniform(-0.05, 0.05),
             coil_z),
            vertices=8, material=material,
            rotation=(rng.uniform(-0.1, 0.1), rng.uniform(-0.1, 0.1), rng.uniform(0, 2 * math.pi)),
        )
        parts.append(coil)
    return parts


def _make_stamp_fruit(location, scale, height, material, rng):
    parts = []
    stem = _cylinder(
        scale * 0.06, height * 0.5,
        (location[0], location[1], location[2] + height * 0.25),
        vertices=6, material=material,
    )
    parts.append(stem)
    head = _box(
        scale * 1.2, scale * 1.2, height * 0.25,
        (location[0], location[1], location[2] + height * 0.65),
        material,
        rotation=(0, 0, rng.uniform(0, 2 * math.pi)),
    )
    parts.append(head)
    return parts


def _make_chair(location, scale, height, material, rng):
    parts = []
    seat = _box(
        scale, scale * 0.9, height * 0.08,
        (location[0], location[1], location[2] + height * 0.4),
        material,
        rotation=(0, 0, rng.uniform(0, 2 * math.pi)),
    )
    parts.append(seat)
    back = _box(
        scale * 0.9, scale * 0.15, height * 0.6,
        (location[0], location[1] - scale * 0.35, location[2] + height * 0.7),
        material,
        rotation=(rng.uniform(-0.15, 0.0), 0, rng.uniform(0, 2 * math.pi)),
    )
    parts.append(back)
    base = _cylinder(
        scale * 0.6, height * 0.08,
        (location[0], location[1], location[2] + height * 0.04),
        vertices=10, material=material,
    )
    parts.append(base)
    lift = _cylinder(
        scale * 0.08, height * 0.35,
        (location[0], location[1], location[2] + height * 0.22),
        vertices=8, material=material,
    )
    parts.append(lift)
    return parts


def _make_whiteboard(location, scale, height, material, rng):
    parts = []
    board = _box(
        scale * 1.5, scale * 0.05, height * 0.8,
        (location[0], location[1], location[2] + height * 0.6),
        material,
        rotation=(0, 0, rng.uniform(0, 2 * math.pi)),
    )
    parts.append(board)
    stand = _cylinder(
        scale * 0.15, height * 0.4,
        (location[0], location[1], location[2] + height * 0.2),
        vertices=6, material=material,
    )
    parts.append(stand)
    base = _box(
        scale * 0.5, scale * 0.5, height * 0.05,
        (location[0], location[1], location[2] + height * 0.025),
        material,
    )
    parts.append(base)
    return parts


def _make_projector(location, scale, height, material, rng):
    parts = []
    body = _box(
        scale * 1.2, scale * 1.0, height * 0.6,
        (location[0], location[1], location[2] + height * 0.5),
        material,
        rotation=(0, 0, rng.uniform(0, 2 * math.pi)),
    )
    parts.append(body)
    lens = _cylinder(
        scale * 0.25, height * 0.1,
        (location[0], location[1] + scale * 0.55, location[2] + height * 0.5),
        vertices=8, material=material,
        rotation=(0, math.pi / 2, 0),
    )
    parts.append(lens)
    return parts


def _make_cooler(location, scale, height, material, rng):
    parts = []
    body = _cylinder(
        scale * 0.5, height * 0.7,
        (location[0], location[1], location[2] + height * 0.35),
        vertices=12, material=material,
    )
    parts.append(body)
    bottle = _cylinder(
        scale * 0.25, height * 0.3,
        (location[0], location[1], location[2] + height * 0.8),
        vertices=10, material=material,
    )
    parts.append(bottle)
    for side in (-1, 1):
        spout = _cylinder(
            scale * 0.06, scale * 0.25,
            (location[0] + side * scale * 0.35, location[1], location[2] + height * 0.4),
            vertices=6, material=material,
            rotation=(0, side * math.pi / 2, 0),
        )
        parts.append(spout)
    return parts


def _make_plant(location, scale, height, material, rng):
    parts = []
    pot = _cylinder(
        scale * 0.4, height * 0.2,
        (location[0], location[1], location[2] + height * 0.1),
        vertices=8, material=material,
    )
    parts.append(pot)
    foliage = _cone(
        scale * 0.6, 0, height * 0.7,
        (location[0], location[1], location[2] + height * 0.45),
        vertices=8, material=material,
    )
    parts.append(foliage)
    return parts


def _make_mug(location, scale, height, material, rng):
    parts = []
    cup = _cylinder(
        scale * 0.5, height * 1.0,
        (location[0], location[1], location[2] + height * 0.5),
        vertices=10, material=material,
    )
    parts.append(cup)
    handle = _cylinder(
        scale * 0.08, scale * 0.4,
        (location[0] + scale * 0.45, location[1], location[2] + height * 0.5),
        vertices=6, material=material,
        rotation=(0, 0, math.pi / 2),
    )
    parts.append(handle)
    return parts


PROP_BUILDERS = {
    "paper_stack": _make_paper_stack,
    "folder": _make_folder,
    "cabinet_drawer": _make_cabinet_drawer,
    "ink_pool": _make_ink_pool,
    "blotter": _make_blotter,
    "quill": _make_quill,
    "rubber_plant": _make_rubber_plant,
    "spring_vine": _make_spring_vine,
    "stamp_fruit": _make_stamp_fruit,
    "chair": _make_chair,
    "whiteboard": _make_whiteboard,
    "projector": _make_projector,
    "cooler": _make_cooler,
    "plant": _make_plant,
    "mug": _make_mug,
}


# ---------------------------------------------------------------------------
# variant builder
# ---------------------------------------------------------------------------
def build_variant(base_name, biome_id, variant_suffix, palette, kit, warnings, rng):
    variant_name = base_name.replace("_01", variant_suffix)
    
    ground_mat = palette.get("bio_%s_ground" % biome_id)
    accent_mat = palette.get("bio_%s_accent" % biome_id)
    highlight_mat = palette.get("bio_%s_highlight" % biome_id)
    hazard_mat = palette.get("bio_%s_hazard" % biome_id)

    if ground_mat is None or accent_mat is None:
        raise ValueError("Missing materials for biome %s" % biome_id)

    angle = math.radians(30.0)
    prop_config = BIOME_PROPS.get(biome_id, {})
    ground_variance = prop_config.get("ground_variance", 0.015)
    prop_types = prop_config.get("prop_types", [])

    parts = []

    if variant_suffix == "_02":
        cap_height = 0.14 + ground_variance
        skirt_height = 0.06
    else:
        cap_height = 0.14 - ground_variance
        skirt_height = 0.06 + ground_variance * 0.5

    skirt_mat = highlight_mat if variant_suffix == "_02" else (hazard_mat or accent_mat)

    skirt = _cylinder(
        1.00, skirt_height, (0.0, 0.0, skirt_height * 0.5), vertices=6,
        material=skirt_mat, rotation=(0.0, 0.0, angle),
    )
    cap = _cylinder(
        0.98, cap_height, (0.0, 0.0, skirt_height + cap_height * 0.5), vertices=6,
        material=ground_mat, rotation=(0.0, 0.0, angle),
    )
    parts.extend([skirt, cap])

    max_radius = 0.85
    for prop_type, config in prop_types:
        count = rng.randint(config["count"][0], config["count"][1])
        builder = PROP_BUILDERS.get(prop_type)
        if builder is None:
            if warnings is not None:
                warnings.append("Unknown prop type: %s" % prop_type)
            continue

        prop_materials = [mat for mat in [accent_mat, highlight_mat, hazard_mat] if mat is not None]
        if not prop_materials:
            prop_materials = [accent_mat]

        for i in range(count):
            r = rng.uniform(0.15, max_radius)
            theta = rng.uniform(0, 2 * math.pi)
            x = r * math.cos(theta)
            y = r * math.sin(theta)

            scale = rng.uniform(config["scale"][0], config["scale"][1])
            if isinstance(config["height"], tuple):
                height = rng.uniform(config["height"][0], config["height"][1])
            else:
                height = config["height"]

            prop_mat = rng.choice(prop_materials)
            prop_parts = builder((x, y, 0), scale, height, prop_mat, rng)
            parts.extend(prop_parts)

    return _finalize(variant_name, parts, kit, bevel=0.012, warnings=warnings)


def build_all_variants(palette=None, kit=None, warnings=None):
    kit = kit or _prepare_collection()
    palette = palette if palette is not None else build_palette()
    warnings = warnings if warnings is not None else []
    created = []

    biomes = load_json("data/reference/biomes.json")
    by_id = {entry["id"]: entry for entry in biomes.get("entries", [])}

    rng = random.Random(SEED)

    for base_name in HEX_TILE_NAMES:
        biome_id = base_name[len("HEX_"):-len("_01")]
        for variant_suffix in VARIANT_SUFFIXES:
            obj = build_variant(base_name, biome_id, variant_suffix, palette, kit, warnings, rng)
            created.append(obj.name)

    return created


# ---------------------------------------------------------------------------
# LOD Generator (adapted from lod_generator.py)
# ---------------------------------------------------------------------------
def is_lod_object(obj):
    return any(obj.name.endswith(suffix) for suffix in LOD_SUFFIXES)


def base_name(obj):
    name = DUP_SUFFIX_RE.sub("", obj.name)
    for suffix in LOD_SUFFIXES:
        if name.endswith(suffix):
            return name[: -len(suffix)]
    return name


def is_visible(obj):
    for attr in ("hide_viewport", "hide_render"):
        if getattr(obj, attr, False):
            return False
    try:
        if obj.hide_get():
            return False
    except Exception as exc:
        log.warning("obj.hide_get() failed for %s: %s", obj.name, exc)
    try:
        if not obj.visible_get():
            return False
    except Exception as exc:
        log.warning("obj.visible_get() failed for %s: %s", obj.name, exc)
    return True


def copy_custom_properties(source, target):
    for key in source.keys():
        if key in ("_RNA_UI", "cycles"):
            continue
        try:
            target[key] = source[key]
        except Exception as exc:
            log.warning("Failed to copy custom property %s: %s", key, exc)


def link_to_collections(source, target):
    linked = False
    for collection in source.users_collection:
        try:
            collection.objects.link(target)
            linked = True
        except RuntimeError as exc:
            log.warning("Failed to link to collection %s: %s", collection.name, exc)
    if not linked and bpy.context.scene is not None:
        try:
            bpy.context.scene.collection.objects.link(target)
        except RuntimeError as exc:
            log.warning("Failed to link to scene collection: %s", exc)


def poly_count(obj):
    try:
        return len(obj.data.polygons)
    except Exception as exc:
        log.warning("poly_count failed for %s: %s", obj.name, exc)
        return 0


def activate(obj):
    _ensure_object_mode()
    try:
        bpy.ops.object.select_all(action="DESELECT")
    except Exception as exc:
        log.warning("select_all failed: %s", exc)
    try:
        obj.hide_set(False)
    except Exception as exc:
        log.warning("hide_set failed for %s: %s", obj.name, exc)
    try:
        obj.select_set(True)
        bpy.context.view_layer.objects.active = obj
    except Exception as exc:
        log.warning("select_set failed for %s: %s", obj.name, exc)


def create_lod(source, suffix, ratio, replace=False):
    target_name = base_name(source) + suffix
    existing = bpy.data.objects.get(target_name)

    if existing is not None and not replace:
        return "skipped (exists)", poly_count(existing), poly_count(existing)

    if existing is not None:
        try:
            bpy.data.objects.remove(existing, do_unlink=True)
        except Exception as exc:
            return "error removing old LOD: %s" % exc, 0, 0

    try:
        target = source.copy()
        target.data = source.data.copy()
    except Exception as exc:
        return "error copying object: %s" % exc, 0, 0

    target.name = target_name
    try:
        target.data.name = target_name + "_MESH"
    except Exception as exc:
        log.warning("Failed to set mesh name for %s: %s", target_name, exc)

    link_to_collections(source, target)
    try:
        target.matrix_world = source.matrix_world.copy()
    except Exception as exc:
        log.warning("Failed to copy matrix_world: %s", exc)
    copy_custom_properties(source, target)

    if not target.data.materials:
        materials = list(source.data.materials) or [
            slot.material for slot in source.material_slots if slot.material
        ]
        for material in materials:
            try:
                target.data.materials.append(material)
            except Exception as exc:
                log.warning("Failed to append material: %s", exc)

    before = poly_count(target)
    activate(target)

    try:
        bpy.ops.object.modifier_add(type="DECIMATE")
        modifier = None
        for candidate in target.modifiers:
            if candidate.type == "DECIMATE":
                modifier = candidate
        if modifier is None:
            raise RuntimeError("DECIMATE modifier was not added")
        modifier.ratio = min(1.0, max(0.0, ratio))
        if hasattr(modifier, "use_collapse_triangulate"):
            modifier.use_collapse_triangulate = True
        result = bpy.ops.object.modifier_apply(modifier=modifier.name)
        if "FINISHED" not in result:
            raise RuntimeError("modifier_apply returned %s" % result)
    except Exception as exc:
        return "error decimating: %s" % exc, before, poly_count(target)

    return "created", before, poly_count(target)


def generate_lods(replace=True):
    ratios = ((DEFAULT_LOD1_SUFFIX, DEFAULT_RATIO1), (DEFAULT_LOD2_SUFFIX, DEFAULT_RATIO2))

    print("=" * 72)
    print("Prince Parody — LOD generator")
    print("=" * 72)

    scene = bpy.context.scene
    sources = []
    if scene is not None:
        for obj in scene.objects:
            if obj.type != "MESH" or is_lod_object(obj) or not is_visible(obj):
                continue
            if poly_count(obj) < 0:  # no min-polys filter
                continue
            sources.append(obj)

    created = skipped = errors = 0
    print("-" * 72)
    for obj in sources:
        for suffix, ratio in ratios:
            status, before, after = create_lod(obj, suffix, ratio, replace=replace)
            print("%s%s: %s -> %s tris [%s]" % (base_name(obj), suffix, before, after, status))
            if status == "created":
                created += 1
            elif status.startswith("error"):
                errors += 1
                print("    [error] %s" % status)
            else:
                skipped += 1

    print("-" * 72)
    print("Sources considered : %d" % len(sources))
    print("LODs created       : %d" % created)
    print("LODs skipped       : %d" % skipped)
    print("Errors             : %d" % errors)
    print("=" * 72)
    return errors == 0


# ---------------------------------------------------------------------------
# GLTF Exporter (adapted from export_gltf.py)
# ---------------------------------------------------------------------------
def is_exportable(obj):
    if obj is None or obj.type not in EXPORTABLE_TYPES:
        return False
    for attr in ("hide_viewport", "hide_render"):
        if getattr(obj, attr, False):
            return False
    try:
        if obj.hide_get():
            return False
    except Exception as exc:
        log.warning("obj.hide_get() failed for %s: %s", obj.name if obj else "None", exc)
    try:
        if not obj.visible_get():
            return False
    except Exception as exc:
        log.warning("obj.visible_get() failed for %s: %s", obj.name if obj else "None", exc)
    return True


def scene_objects():
    scene = bpy.context.scene
    return list(scene.objects) if scene is not None else []


def sanitize_stem(name):
    import re
    stem = re.sub(r"[^A-Za-z0-9_-]+", "_", (name or "").strip()).strip("_")
    return stem or "export"


def lod_level(name):
    for suffix in LOD_SUFFIXES:
        if name.endswith(suffix):
            return suffix
    return "_LOD0"


def collect_tag_groups(objects, tag_key):
    from collections import OrderedDict
    groups = OrderedDict()
    untagged = []
    for obj in objects:
        if tag_key not in obj:
            untagged.append(obj)
            continue
        value = obj.get(tag_key)
        key = "" if value is None else str(value).strip()
        if not key:
            untagged.append(obj)
            continue
        groups.setdefault(key, []).append(obj)
    return groups, untagged


def gltf_operator_props():
    try:
        return {
            prop.identifier: prop
            for prop in bpy.ops.export_scene.gltf.get_rna_type().properties
        }
    except Exception as exc:
        log.warning("Failed to get glTF operator props: %s", exc)
        return {}


def build_gltf_kwargs(filepath, fmt, props):
    kwargs = {"filepath": filepath}

    fmt_prop = props.get("export_format")
    if fmt_prop is not None and fmt_prop.type == "ENUM":
        valid = [item.identifier for item in fmt_prop.enum_items]
        if valid and fmt not in valid:
            fmt = "GLB" if "GLB" in valid else valid[0]
    kwargs["export_format"] = fmt

    def put(key, value):
        candidates = ARG_ALIASES.get(key, (key,))
        for candidate in candidates:
            if not props or candidate in props:
                kwargs[candidate] = value
                return

    put("use_selection", True)
    put("export_apply", True)
    put("export_yup", True)
    put("export_extras", True)
    put("export_animations", True)
    put("export_cameras", False)
    put("export_lights", False)
    put("use_visible", False)
    put("use_renderable", False)
    put("use_active_collection", False)

    mat_prop = props.get("export_materials")
    if mat_prop is not None:
        if mat_prop.type == "ENUM":
            valid = [item.identifier for item in mat_prop.enum_items]
            kwargs["export_materials"] = "EXPORT" if "EXPORT" in valid else (
                valid[0] if valid else "EXPORT"
            )
        elif mat_prop.type == "BOOLEAN":
            kwargs["export_materials"] = True
    else:
        kwargs["export_materials"] = "EXPORT"

    return kwargs


def ensure_object_mode():
    try:
        active = bpy.context.object
        if active is not None and active.mode != "OBJECT":
            bpy.ops.object.mode_set(mode="OBJECT")
    except Exception as exc:
        print("  [warn] could not enforce Object mode: %s" % exc)


def select_only(objects):
    ensure_object_mode()
    try:
        bpy.ops.object.select_all(action="DESELECT")
    except Exception as exc:
        log.warning("select_all failed: %s", exc)
    for obj in objects:
        try:
            obj.select_set(True)
        except Exception as exc:
            log.warning("select_set failed for %s: %s", obj.name, exc)
    if objects:
        try:
            bpy.context.view_layer.objects.active = objects[0]
        except Exception as exc:
            log.warning("view_layer.objects.active failed: %s", exc)


def resolve_output_dir():
    env_value = os.environ.get("PRINCE_PARODY_EXPORT_DIR")
    if env_value:
        return os.path.abspath(os.path.expanduser(env_value))
    blend_dir = os.path.dirname(bpy.data.filepath)
    if not blend_dir:
        blend_dir = os.getcwd()
    return os.path.join(blend_dir, "exports", "gltf")


def extension_for(fmt):
    return ".glb" if fmt == "GLB" else ".gltf"


def export_gltf(output_dir=None, fmt="GLB", tag_key=DEFAULT_TAG_KEY, dry_run=False):
    if output_dir is None:
        output_dir = resolve_output_dir()

    props = gltf_operator_props()
    objects = [obj for obj in scene_objects() if is_exportable(obj)]

    print("=" * 72)
    print("Prince Parody — glTF batch export")
    print("=" * 72)
    print("Blender version : %s" % bpy.app.version_string)
    print("Scene           : %s" % (bpy.context.scene.name if bpy.context.scene else "<none>"))
    print("Output dir      : %s" % output_dir)
    print("Format          : %s" % fmt)
    print("Dry run         : %s" % dry_run)

    if not objects:
        print("[warn] no exportable objects found in the scene")

    pool = objects
    groups, untagged = collect_tag_groups(pool, tag_key)
    print("Mode            : tag (%s)" % tag_key)
    if untagged:
        print("[info] %d object(s) without '%s' skipped" % (len(untagged), tag_key))
    if not groups and pool:
        print("[warn] no tagged groups; exporting all eligible objects as one file")
        groups = {"scene_export": pool}

    if not groups:
        print("[warn] nothing to export")
        return True

    if not dry_run:
        try:
            os.makedirs(output_dir, exist_ok=True)
        except OSError as exc:
            print("[error] cannot create output dir: %s" % exc)
            return False

    ext = extension_for(fmt)
    failures = 0
    print("-" * 72)
    for group_name, group_objects in groups.items():
        file_name = sanitize_stem(group_name) + ext
        file_path = os.path.join(output_dir, file_name)
        from collections import OrderedDict
        lods = OrderedDict()
        for obj in group_objects:
            level = lod_level(obj.name)
            lods[level] = lods.get(level, 0) + 1
        lod_text = ", ".join("%sx%s" % (key, count) for key, count in lods.items())
        print("%s  <- %d object(s) [%s]" % (file_name, len(group_objects), lod_text))
        if dry_run:
            continue
        select_only(group_objects)
        kwargs = build_gltf_kwargs(file_path, fmt, props)
        try:
            result = bpy.ops.export_scene.gltf(**kwargs)
            if "FINISHED" not in result:
                raise RuntimeError("operator returned %s" % result)
            size = os.path.getsize(file_path) if os.path.exists(file_path) else 0
            print("    ok (%d bytes)" % size)
        except Exception as exc:
            failures += 1
            print("    [error] export failed: %s" % exc)

    print("-" * 72)
    print("Files planned/written: %d" % len(groups))
    print("Failures: %d" % failures)
    print("=" * 72)
    return failures == 0


# ---------------------------------------------------------------------------
# main entry point
# ---------------------------------------------------------------------------
def main():
    warnings = []
    
    print("=" * 72)
    print("Prince Parody — Terrain Variants Full Pipeline")
    print("=" * 72)

    # Step 1: Build variants
    print("\n[STEP 1/3] Building terrain variants...")
    palette = build_palette()
    kit = _prepare_collection()
    created = build_all_variants(palette=palette, kit=kit, warnings=warnings)
    print("Created %d variant tile(s)" % len(created))

    # Step 2: Generate LODs
    print("\n[STEP 2/3] Generating LODs...")
    lod_ok = generate_lods(replace=True)
    if not lod_ok:
        print("[error] LOD generation failed")
        return 1

    # Step 3: Export GLB
    print("\n[STEP 3/3] Exporting to GLB...")
    export_ok = export_gltf(fmt="GLB", dry_run=False)
    if not export_ok:
        print("[error] GLTF export failed")
        return 1

    print("\n" + "=" * 72)
    print("ALL STEPS COMPLETED SUCCESSFULLY")
    print("=" * 72)
    return 0


if __name__ == "__main__":
    sys.exit(main())