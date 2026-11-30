#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""Build biome tile variants (_02, _03) for all 5 biomes in LIVE Blender.

Import-safe: importing this module only defines helpers and constants; it never
touches the scene. From the Blender console / MCP bridge either call
``build_all()`` directly, or run this file as a script (``__main__`` guard at
the bottom does the same thing).

What is created (all in the NEW collection ``PP_TERRAIN_VARIANTS_KIT``)::

    10 hex tile variants  HEX_<biome>_02 / HEX_<biome>_03
                          (6 sides, R=1.0, cap 0.2 BU, with biome-specific
                           prop variations for visual distinction)

Every mesh is a single joined object, grounded to Z=0, with rotation and scale
baked in (the hex tile's 30-degree Z rotation is baked into its vertices), and
carries ``export_group`` == its own base object name. Re-running clears ONLY
this script's own collection; existing assets are never touched.

Content ids come from ``data/reference/biomes.json`` at runtime.
"""

from __future__ import annotations

import json
import math
import os
import random

import bpy

# ---------------------------------------------------------------------------
# constants
# ---------------------------------------------------------------------------
KIT_COLLECTION = "PP_TERRAIN_VARIANTS_KIT"

HEX_TILE_NAMES = (
    "HEX_filing_wastes_01",
    "HEX_ink_marshes_01",
    "HEX_rubber_jungle_01",
    "HEX_meeting_marsh_01",
    "HEX_watercooler_oasis_01",
)

# Variant suffixes to create
VARIANT_SUFFIXES = ("_02", "_03")

# Biome-specific prop configurations for visual variety
# Each biome gets unique prop types that match its theme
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

# Fixed seed for reproducible procedural generation
SEED = 424242


# ---------------------------------------------------------------------------
# path / JSON loading
# ---------------------------------------------------------------------------
def workspace_root():
    """Walk up from this file to the repo root (the dir that contains data/)."""
    here = os.path.dirname(os.path.abspath(__file__))
    while here and not os.path.isdir(os.path.join(here, "data")):
        parent = os.path.dirname(here)
        if parent == here:
            break
        here = parent
    return here


def load_json(relative_path):
    """Load a JSON file from the workspace root."""
    path = os.path.join(workspace_root(), relative_path)
    with open(path, "r", encoding="utf-8") as handle:
        return json.load(handle)


# ---------------------------------------------------------------------------
# colour / material helpers (copied from build_first_faction_kit.py)
# ---------------------------------------------------------------------------
def _srgb_to_linear(channel):
    if channel <= 0.04045:
        return channel / 12.92
    return ((channel + 0.055) / 1.055) ** 2.4


def hex_to_linear_rgba(value):
    """Convert a ``#RRGGBB`` sRGB colour to a linear RGBA tuple for Blender."""
    text = str(value).lstrip("#")
    if len(text) != 6:
        raise ValueError("Expected #RRGGBB colour, got %r" % (value,))
    components = [int(text[i:i + 2], 16) / 255.0 for i in (0, 2, 4)]
    return tuple(_srgb_to_linear(c) for c in components) + (1.0,)


def make_material(name, hex_colour):
    """Create (or reuse) a node-based Principled material from a hex colour."""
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
    """Return ``{palette_key: Material}`` built from biome hex colours."""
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
    """Remove a trailing Blender ``.NNN`` duplication tag."""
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
        print("WARNING: build_terrain_variants._ensure_object_mode: %s: %s"
              % (type(exc).__name__, exc))


def _link_only(obj, collection):
    for existing in list(obj.users_collection):
        if existing != collection:
            existing.objects.unlink(obj)
    if collection not in obj.users_collection:
        collection.objects.link(obj)


def _prepare_collection():
    """Create the kit collection, or clear ONLY its own objects on re-run."""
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
                    print("WARNING: build_terrain_variants._prepare_collection: %s: %s"
                          % (type(exc).__name__, exc))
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
    """Join parts into one grounded, transform-baked mesh tagged for export."""
    parts = [part for part in parts if part is not None]
    if not parts:
        raise ValueError("No mesh parts supplied for %s" % name)

    _ensure_object_mode()
    bpy.ops.object.select_all(action="DESELECT")
    for part in parts:
        try:
            part.hide_set(False)
        except Exception as exc:
            print("WARNING: build_terrain_variants._finalize.hide_set: %s: %s"
                  % (type(exc).__name__, exc))
        part.select_set(True)
    bpy.context.view_layer.objects.active = parts[0]

    join_result = bpy.ops.object.join()
    if "FINISHED" not in join_result:
        raise RuntimeError("join failed for %s: %s" % (name, join_result))

    obj = parts[0]
    obj.name = name
    base = _strip_dup_suffix(obj.name)
    obj.data.name = base + "_MESH"

    # Bake rotation + scale; ground the vertices; clear object transform.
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
            print("WARNING: build_terrain_variants._finalize.limit_method: %s: %s"
                  % (type(exc).__name__, exc))
        try:
            if hasattr(modifier, "affect"):
                modifier.affect = "EDGES"
        except Exception as exc:
            print("WARNING: build_terrain_variants._finalize.affect: %s: %s"
                  % (type(exc).__name__, exc))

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
    """A small stack of paper sheets."""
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
    """A manila folder, slightly open."""
    parts = []
    # Folder base
    base = _box(
        scale * 1.2, scale * 0.8, height * 0.3,
        (location[0], location[1], location[2] + height * 0.15),
        material,
        rotation=(0, 0, rng.uniform(0, 2 * math.pi)),
    )
    parts.append(base)
    # Folder flap (slightly rotated)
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
    """A filing cabinet drawer front."""
    parts = []
    drawer = _box(
        scale * 1.5, scale * 0.4, height * 0.8,
        (location[0], location[1], location[2] + height * 0.4),
        material,
        rotation=(0, 0, rng.uniform(0, 2 * math.pi)),
    )
    parts.append(drawer)
    # Handle
    handle = _cylinder(
        scale * 0.05, scale * 0.6,
        (location[0], location[1] + scale * 0.2, location[2] + height * 0.4),
        vertices=8, material=material,
    )
    parts.append(handle)
    return parts


def _make_ink_pool(location, scale, height, material, rng):
    """A glossy ink puddle."""
    pool = _cylinder(
        scale * rng.uniform(0.8, 1.2),
        height,
        (location[0], location[1], location[2] + height * 0.5),
        vertices=16, material=material,
    )
    return [pool]


def _make_blotter(location, scale, height, material, rng):
    """A saturated ink blotter."""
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
    """A fountain pen quill."""
    parts = []
    shaft = _cylinder(
        scale * 0.3, height * 1.5,
        (location[0], location[1], location[2] + height * 0.75),
        vertices=8, material=material,
        rotation=(rng.uniform(-0.2, 0.2), rng.uniform(-0.2, 0.2), rng.uniform(0, 2 * math.pi)),
    )
    parts.append(shaft)
    # Nib
    nib = _cone(
        scale * 0.4, 0, height * 0.3,
        (location[0], location[1], location[2] + height * 0.15),
        vertices=6, material=material,
    )
    parts.append(nib)
    return parts


def _make_rubber_plant(location, scale, height, material, rng):
    """A bouncy rubber plant with broad leaves."""
    parts = []
    # Trunk
    trunk = _cylinder(
        scale * 0.15, height * 0.6,
        (location[0], location[1], location[2] + height * 0.3),
        vertices=8, material=material,
    )
    parts.append(trunk)
    # Leaves (3-5)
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
    """A coiled spring vine."""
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
    """A stamp growing like fruit."""
    parts = []
    # Stem
    stem = _cylinder(
        scale * 0.06, height * 0.5,
        (location[0], location[1], location[2] + height * 0.25),
        vertices=6, material=material,
    )
    parts.append(stem)
    # Stamp head (cube with handle)
    head = _box(
        scale * 1.2, scale * 1.2, height * 0.25,
        (location[0], location[1], location[2] + height * 0.65),
        material,
        rotation=(0, 0, rng.uniform(0, 2 * math.pi)),
    )
    parts.append(head)
    return parts


def _make_chair(location, scale, height, material, rng):
    """An ergonomic office chair."""
    parts = []
    # Seat
    seat = _box(
        scale, scale * 0.9, height * 0.08,
        (location[0], location[1], location[2] + height * 0.4),
        material,
        rotation=(0, 0, rng.uniform(0, 2 * math.pi)),
    )
    parts.append(seat)
    # Backrest
    back = _box(
        scale * 0.9, scale * 0.15, height * 0.6,
        (location[0], location[1] - scale * 0.35, location[2] + height * 0.7),
        material,
        rotation=(rng.uniform(-0.15, 0.0), 0, rng.uniform(0, 2 * math.pi)),
    )
    parts.append(back)
    # Legs (5-star base simplified to cylinder)
    base = _cylinder(
        scale * 0.6, height * 0.08,
        (location[0], location[1], location[2] + height * 0.04),
        vertices=10, material=material,
    )
    parts.append(base)
    # Gas lift
    lift = _cylinder(
        scale * 0.08, height * 0.35,
        (location[0], location[1], location[2] + height * 0.22),
        vertices=8, material=material,
    )
    parts.append(lift)
    return parts


def _make_whiteboard(location, scale, height, material, rng):
    """A whiteboard on a stand."""
    parts = []
    # Board
    board = _box(
        scale * 1.5, scale * 0.05, height * 0.8,
        (location[0], location[1], location[2] + height * 0.6),
        material,
        rotation=(0, 0, rng.uniform(0, 2 * math.pi)),
    )
    parts.append(board)
    # Stand
    stand = _cylinder(
        scale * 0.15, height * 0.4,
        (location[0], location[1], location[2] + height * 0.2),
        vertices=6, material=material,
    )
    parts.append(stand)
    # Base
    base = _box(
        scale * 0.5, scale * 0.5, height * 0.05,
        (location[0], location[1], location[2] + height * 0.025),
        material,
    )
    parts.append(base)
    return parts


def _make_projector(location, scale, height, material, rng):
    """A ceiling-mounted projector (simplified as a box on a short stalk)."""
    parts = []
    # Body
    body = _box(
        scale * 1.2, scale * 1.0, height * 0.6,
        (location[0], location[1], location[2] + height * 0.5),
        material,
        rotation=(0, 0, rng.uniform(0, 2 * math.pi)),
    )
    parts.append(body)
    # Lens
    lens = _cylinder(
        scale * 0.25, height * 0.1,
        (location[0], location[1] + scale * 0.55, location[2] + height * 0.5),
        vertices=8, material=material,
        rotation=(0, math.pi / 2, 0),
    )
    parts.append(lens)
    return parts


def _make_cooler(location, scale, height, material, rng):
    """A water cooler."""
    parts = []
    # Main body
    body = _cylinder(
        scale * 0.5, height * 0.7,
        (location[0], location[1], location[2] + height * 0.35),
        vertices=12, material=material,
    )
    parts.append(body)
    # Bottle on top
    bottle = _cylinder(
        scale * 0.25, height * 0.3,
        (location[0], location[1], location[2] + height * 0.8),
        vertices=10, material=material,
    )
    parts.append(bottle)
    # Spouts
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
    """A potted plant."""
    parts = []
    # Pot
    pot = _cylinder(
        scale * 0.4, height * 0.2,
        (location[0], location[1], location[2] + height * 0.1),
        vertices=8, material=material,
    )
    parts.append(pot)
    # Foliage (cone)
    foliage = _cone(
        scale * 0.6, 0, height * 0.7,
        (location[0], location[1], location[2] + height * 0.45),
        vertices=8, material=material,
    )
    parts.append(foliage)
    return parts


def _make_mug(location, scale, height, material, rng):
    """A coffee mug."""
    parts = []
    # Cup
    cup = _cylinder(
        scale * 0.5, height * 1.0,
        (location[0], location[1], location[2] + height * 0.5),
        vertices=10, material=material,
    )
    parts.append(cup)
    # Handle (torus-like: cylinder bent)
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
    """Build a single variant (_02 or _03) for a biome."""
    variant_name = base_name.replace("_01", variant_suffix)
    
    visuals = palette
    ground_mat = visuals.get("bio_%s_ground" % biome_id)
    accent_mat = visuals.get("bio_%s_accent" % biome_id)
    highlight_mat = visuals.get("bio_%s_highlight" % biome_id)
    hazard_mat = visuals.get("bio_%s_hazard" % biome_id)

    if ground_mat is None or accent_mat is None:
        raise ValueError("Missing materials for biome %s" % biome_id)

    angle = math.radians(30.0)
    prop_config = BIOME_PROPS.get(biome_id, {})
    ground_variance = prop_config.get("ground_variance", 0.015)
    prop_types = prop_config.get("prop_types", [])

    parts = []

    # Base hex tile (same as _01 but with slight ground height variance)
    # Variant _02: slightly taller cap, Variant _03: slightly shorter cap
    if variant_suffix == "_02":
        cap_height = 0.14 + ground_variance
        skirt_height = 0.06
    else:  # _03
        cap_height = 0.14 - ground_variance
        skirt_height = 0.06 + ground_variance * 0.5

    # Use highlight for skirt on _02, hazard for skirt on _03 for subtle variety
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

    # Add biome-specific props for visual distinction
    # Place props at random positions within the hex radius (0.85 to avoid edges)
    max_radius = 0.85
    for prop_type, config in prop_types:
        count = rng.randint(config["count"][0], config["count"][1])
        builder = PROP_BUILDERS.get(prop_type)
        if builder is None:
            if warnings is not None:
                warnings.append("Unknown prop type: %s" % prop_type)
            continue

        # Material for this prop - alternate between accent, highlight, hazard
        prop_materials = [mat for mat in [accent_mat, highlight_mat, hazard_mat] if mat is not None]
        if not prop_materials:
            prop_materials = [accent_mat]

        for i in range(count):
            # Random position within hex (using polar coordinates)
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
    """Build _02 and _03 variants for all 5 biomes."""
    kit = kit or _prepare_collection()
    palette = palette if palette is not None else build_palette()
    warnings = warnings if warnings is not None else []
    created = []

    biomes = load_json("data/reference/biomes.json")
    by_id = {entry["id"]: entry for entry in biomes.get("entries", [])}

    # Use a fixed seed for reproducibility
    rng = random.Random(SEED)

    for base_name in HEX_TILE_NAMES:
        biome_id = base_name[len("HEX_"):-len("_01")]
        for variant_suffix in VARIANT_SUFFIXES:
            obj = build_variant(base_name, biome_id, variant_suffix, palette, kit, warnings, rng)
            created.append(obj.name)

    return created


# ---------------------------------------------------------------------------
# main entry point
# ---------------------------------------------------------------------------
def build_all():
    """Main entry: build all terrain variants and print summary."""
    warnings = []
    palette = build_palette()
    kit = _prepare_collection()

    print("=" * 72)
    print("Prince Parody — Terrain Variant Builder")
    print("=" * 72)
    print("Collection      : %s" % KIT_COLLECTION)
    print("Biomes          : 5 (filing_wastes, ink_marshes, rubber_jungle, meeting_marsh, watercooler_oasis)")
    print("Variants/biome  : 2 (_02, _03)")
    print("Seed            : %d" % SEED)

    created = build_all_variants(palette=palette, kit=kit, warnings=warnings)

    print("-" * 72)
    print("Created %d variant tile(s):" % len(created))
    for name in created:
        print("  %s" % name)

    if warnings:
        print("-" * 72)
        print("Warnings (%d):" % len(warnings))
        for w in warnings:
            print("  [warn] %s" % w)

    print("=" * 72)
    return created


if __name__ == "__main__":
    build_all()