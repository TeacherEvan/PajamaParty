#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""Build the Cargo Cult Confederacy facsimile asset kit in LIVE Blender.

Import-safe: importing this module only defines helpers and constants; it never
touches the scene. From the Blender console / MCP bridge either call
``build_all()`` directly, or run this file as a script (``__main__`` guard at
the bottom does the same thing).

What is created (all in the NEW collection ``PP_CARGO_CULT_KIT``)::

    5 hex tiles       HEX_<biome>_01               (6 sides, R=1.0, cap 0.2 BU)
   10 buildings      BLD_hegemony_<json_id>_01     (tier/footprint silhouettes)
   10 unit rigs      UNIT_hegemony_<json_id>_01    (body + head + SOCKET_* empty)
    2 hero rigs      HERO_hegemony_<json_id>_01    (taller, crowned, socketed)
    1 boss           BOSS_replica_cabinet_01   (~6 BU, drawer grid)
    5 props          PROP_<name>_01

Every mesh is a single joined object, grounded to Z=0, with rotation and scale
baked in (the hex tile's 30-degree Z rotation is baked into its vertices), and
carries ``export_group`` == its own base object name. Re-running clears ONLY
this script's own collection; ``PP_HEX_PROTOTYPE``, Cube, Light and Camera are
never touched.

Content ids come from the faction JSON at runtime (no hardcoded token list for
buildings/units/heroes); tile colours come from ``data/reference/biomes.json``.
"""

from __future__ import annotations

import json
import math
import os

import bpy

# ---------------------------------------------------------------------------
# constants
# ---------------------------------------------------------------------------
KIT_COLLECTION = "PP_CARGO_CULT_KIT"
FACTION_TOKEN = "cargo_cult"
FACTION_ID = "cargo_cult_confederacy"

HEX_TILE_NAMES = (
    "HEX_cc_filing_wastes_01",
    "HEX_cc_ink_marshes_01",
    "HEX_cc_rubber_jungle_01",
    "HEX_cc_meeting_marsh_01",
    "HEX_cc_watercooler_oasis_01",
)

PROP_NAMES = (
    "PROP_cc_clipboard_01",
    "PROP_cc_stamp_01",
    "PROP_cc_fax_machine_01",
    "PROP_cc_rubber_chicken_01",
    "PROP_cc_document_chute_01",
)

# Signature prop for each unit's hand socket (derived from the faction lore).
UNIT_PROP_TOKENS = {
    "clerk_militia": "cc_clipboard",
    "field_notary": "cc_stamp",
    "stamp_golem": "cc_stamp",
    "retroactive_auditor": "cc_clipboard",
    "meeting_minotaur": "cc_clipboard",
    "permit_drone": "cc_document_chute",
    "fax_knight": "cc_fax_machine",
    "compliance_hound": "cc_rubber_chicken",
    "temp_worker": "cc_clipboard",
    "undersecretary_of_eternal_deferral": "cc_stamp",
}

HERO_PROP_TOKENS = {
    "hero_chief_audit_officer": "cc_stamp",
    "hero_undersecretary_deferral": "cc_clipboard",
}

# Office palette. Most values are lifted from biomes.json; stamp red is the one
# style-bible colour that has no biome equivalent.
OFFICE_COLOURS = {
    "paper_cream": "#E8DCC0",
    "card_manuscript": "#C9BFA6",
    "office_grey": "#6B7A85",
    "charcoal": "#4A3B2A",
    "ink_blue": "#3B2C5A",
    "violet": "#6D4AA7",
    "stamp_red": "#B23A3A",
    "highlighter": "#F2E86B",
    "rubber_yellow": "#E0B341",
    "jungle_green": "#2F6B4F",
    "teal": "#5AB4AC",
    "mist": "#D9E4DA",
    # Cargo Cult signature palette: foil facsimiles, blank panels, painted dark.
    "foil_silver": "#B8C4C9",
    "absent_white": "#F7F5EC",
    "shadow_ink": "#2A2622",
    "empty_frame": "#9AA4A8",
}


# ---------------------------------------------------------------------------
# path / JSON loading
# ---------------------------------------------------------------------------
def workspace_root():
    """Find the workspace root (the dir holding ``data/factions``)."""
    starts = []
    if "__file__" in globals():
        starts.append(os.path.dirname(os.path.abspath(__file__)))
    try:
        if getattr(bpy.data, "filepath", ""):
            starts.append(os.path.dirname(os.path.abspath(bpy.data.filepath)))
    except Exception as exc:
        print("WARNING: build_cargo_cult_kit.workspace_root: %s: %s"
              % (type(exc).__name__, exc))
    starts.append(os.getcwd())

    for start in starts:
        current = os.path.abspath(start)
        for _ in range(6):
            if os.path.isdir(os.path.join(current, "data", "factions")):
                return current
            parent = os.path.dirname(current)
            if parent == current:
                break
            current = parent
    raise RuntimeError(
        "Could not locate workspace root (a directory containing data/factions). "
        "Set the Blender working directory to the Prince Parody workspace."
    )


def load_json(relative_path):
    """Load a JSON file from the workspace, e.g. ``data/reference/biomes.json``."""
    path = os.path.join(workspace_root(), relative_path)
    with open(path, "r", encoding="utf-8") as handle:
        return json.load(handle)


def load_faction():
    """Load ``data/factions/paperwork_hegemony.json``."""
    return load_json("data/factions/%s.json" % FACTION_ID)


# ---------------------------------------------------------------------------
# colour / material helpers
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
    material.diffuse_color = colour          # viewport / style consistency
    material.use_nodes = True

    nodes = material.node_tree.nodes
    bsdf = next((node for node in nodes if node.type == "BSDF_PRINCIPLED"), None)
    if bsdf is None:
        bsdf = nodes.new("ShaderNodeBsdfPrincipled")
    bsdf.inputs["Base Color"].default_value = colour
    if "Roughness" in bsdf.inputs:
        bsdf.inputs["Roughness"].default_value = 0.85   # papercraft matte
    if "Metallic" in bsdf.inputs:
        bsdf.inputs["Metallic"].default_value = 0.0
    return material


def build_palette():
    """Return ``{palette_key: Material}`` built from biome hex colours + office accents."""
    palette = {}
    biomes = load_json("data/reference/biomes.json")
    for entry in biomes.get("entries", []):
        biome_id = entry["id"]
        visual = entry.get("visual_palette", {})
        for role in ("ground", "accent"):
            if role in visual:
                key = "bio_%s_%s" % (biome_id, role)
                palette[key] = make_material("MAT_%s_01" % key, visual[role])

    for key, colour in OFFICE_COLOURS.items():
        palette[key] = make_material("MAT_%s_01" % key, colour)
    return palette


# ---------------------------------------------------------------------------
# scene / object helpers (private)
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
        print("WARNING: build_cargo_cult_kit._ensure_object_mode: %s: %s"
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
                    print("WARNING: build_cargo_cult_kit._prepare_collection: %s: %s"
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


def _cone(radius_bottom, radius_top, depth, location, vertices=8, material=None):
    bpy.ops.mesh.primitive_cone_add(
        vertices=vertices, radius1=radius_bottom, radius2=radius_top,
        depth=depth, location=location,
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


def _capsule(radius, depth, location, material=None):
    add_capsule = getattr(bpy.ops.mesh, "primitive_capsule_add", None)
    if add_capsule is not None:
        try:
            add_capsule(radius=radius, depth=depth, location=location)
            obj = bpy.context.object
            _assign_material(obj, material)
            return obj
        except Exception as exc:
            print("WARNING: build_cargo_cult_kit._capsule: %s: %s"
                  % (type(exc).__name__, exc))
    return _cylinder(radius, depth, location, 12, material)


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
            print("WARNING: build_cargo_cult_kit._finalize.hide_set: %s: %s"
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
            print("WARNING: build_cargo_cult_kit._finalize.limit_method: %s: %s"
                  % (type(exc).__name__, exc))
        try:
            if hasattr(modifier, "affect"):
                modifier.affect = "EDGES"
        except Exception as exc:
            print("WARNING: build_cargo_cult_kit._finalize.affect: %s: %s"
                  % (type(exc).__name__, exc))

    obj["export_group"] = base
    if base != name and warnings is not None:
        warnings.append(
            "name collision for %s -> %s; export_group kept as %s"
            % (name, obj.name, base)
        )
    return obj


def _make_socket(token, parent, location, kit):
    """Add a non-mesh prop socket empty parented to a finished rig body."""
    name = "SOCKET_%s_%s" % (token, _strip_dup_suffix(parent.name))
    empty = bpy.data.objects.new(name, None)
    kit.objects.link(empty)
    empty.empty_display_type = "PLAIN_AXES"
    empty.empty_display_size = 0.12
    empty.parent = parent
    empty.location = location
    empty["export_group"] = _strip_dup_suffix(parent.name)
    return empty


# ---------------------------------------------------------------------------
# builders (public helpers)
# ---------------------------------------------------------------------------
def build_hex_tiles(palette=None, kit=None, warnings=None):
    """Five flat-top hex tiles; 30-degree Z rotation is baked into the mesh."""
    kit = kit or _prepare_collection()
    palette = palette if palette is not None else build_palette()
    warnings = warnings if warnings is not None else []
    created = []
    angle = math.radians(30.0)

    biomes = load_json("data/reference/biomes.json")
    by_id = {entry["id"]: entry for entry in biomes.get("entries", [])}
    for name in HEX_TILE_NAMES:
        biome_id = name[len("HEX_"):-len("_01")]
        visuals = by_id.get(biome_id, {}).get("visual_palette", {})
        ground = palette.get("bio_%s_ground" % biome_id)
        accent = palette.get("bio_%s_accent" % biome_id)
        if ground is None and "ground" in visuals:
            ground = make_material("MAT_bio_%s_ground_01" % biome_id, visuals["ground"])
        if accent is None and "accent" in visuals:
            accent = make_material("MAT_bio_%s_accent_01" % biome_id, visuals["accent"])

        # Shallow darker skirt + three-quarter-height cap = readable layered tile.
        skirt = _cylinder(
            1.00, 0.06, (0.0, 0.0, 0.03), vertices=6,
            material=accent, rotation=(0.0, 0.0, angle),
        )
        cap = _cylinder(
            0.98, 0.14, (0.0, 0.0, 0.13), vertices=6,
            material=ground, rotation=(0.0, 0.0, angle),
        )
        obj = _finalize(name, [skirt, cap], kit, bevel=0.012, warnings=warnings)
        created.append(obj.name)
    return created


def _cargo_role_motif(index, width, depth, top_z, palette):
    """Convincing-but-empty roof prop, one per facsimile role."""
    cw = width * 0.86
    pick = index % 10
    parts = []
    if pick == 0:  # Replica Paper Mill -- rollers that turn to no output
        for ox in (-cw * 0.26, cw * 0.26):
            parts.append(_cylinder(
                0.11, depth * 0.56, (ox, 0.0, top_z + 0.14), vertices=12,
                material=palette["foil_silver"],
                rotation=(math.radians(90.0), 0.0, 0.0),
            ))
    elif pick == 1:  # Discarded Form Scavenger -- a frame on the ground
        parts.append(_box(cw * 0.70, 0.03, depth * 0.52,
                          (0.0, 0.0, top_z + 0.03), palette["empty_frame"]))
        parts.append(_box(cw * 0.52, 0.04, depth * 0.34,
                          (0.0, 0.0, top_z + 0.055), palette["absent_white"]))
    elif pick == 2:  # Chute of Faith -- mouth of a chute nothing enters
        parts.append(_cylinder(0.14, depth * 0.50, (0.0, 0.0, top_z + 0.14),
                               vertices=12, material=palette["office_grey"],
                               rotation=(math.radians(90.0), 0.0, 0.0)))
        parts.append(_cylinder(0.17, 0.05, (0.0, -depth * 0.26, top_z + 0.14),
                               vertices=12, material=palette["highlighter"],
                               rotation=(math.radians(90.0), 0.0, 0.0)))
    elif pick == 3:  # Fake Registry -- stamp descending onto an empty desk
        parts.append(_box(cw * 0.52, depth * 0.42, 0.06,
                          (0.0, 0.0, top_z + 0.03), palette["card_manuscript"]))
        parts.append(_cylinder(0.05, 0.28, (0.0, 0.0, top_z + 0.23),
                               vertices=8, material=palette["foil_silver"]))
        parts.append(_cylinder(0.13, 0.08, (0.0, 0.0, top_z + 0.42),
                               vertices=12, material=palette["stamp_red"]))
    elif pick == 4:  # Clipboard Shrine -- held at the standardised angle
        parts.append(_box(0.32, 0.26, 0.02, (0.0, 0.0, top_z + 0.05),
                          palette["card_manuscript"],
                          rotation=(math.radians(7.0), 0.0, math.radians(3.0))))
        parts.append(_box(0.26, 0.18, 0.008, (0.0, 0.0, top_z + 0.07),
                          palette["absent_white"]))
    elif pick == 5:  # Fax Oracle -- a plinth and an unconnected machine
        parts.append(_box(0.44, 0.36, 0.18, (0.0, 0.0, top_z + 0.09),
                          palette["office_grey"]))
        parts.append(_box(0.42, 0.34, 0.04, (0.0, 0.0, top_z + 0.20),
                          palette["shadow_ink"]))
        parts.append(_box(0.30, 0.02, 0.28, (0.0, -0.22, top_z + 0.24),
                          palette["absent_white"],
                          rotation=(math.radians(9.0), 0.0, 0.0)))
    elif pick == 6:  # Replica Committee -- six identical chairs
        for i in range(6):
            angle = 2.0 * math.pi * i / 6.0
            parts.append(_box(
                0.12, 0.12, 0.16,
                (math.cos(angle) * cw * 0.42, math.sin(angle) * cw * 0.42,
                 top_z + 0.08), palette["foil_silver"],
            ))
    elif pick == 7:  # Fake Ministry -- brass lettering plate + empty crown
        parts.append(_box(cw * 0.66, 0.03, 0.11,
                          (0.0, -depth * 0.40, top_z + 0.07), palette["highlighter"]))
        parts.append(_box(cw * 0.40, depth * 0.34, 0.08,
                          (0.0, 0.0, top_z + 0.20), palette["foil_silver"]))
    elif pick == 8:  # Replica Stamp Mill -- one miracle stamp per cycle
        parts.append(_box(0.40, 0.32, 0.10, (0.0, 0.0, top_z + 0.05),
                          palette["shadow_ink"]))
        parts.append(_cylinder(0.05, 0.30, (0.0, 0.0, top_z + 0.24),
                               vertices=8, material=palette["foil_silver"]))
        parts.append(_box(0.18, 0.18, 0.05, (0.0, 0.0, top_z + 0.42),
                          palette["stamp_red"]))
    else:  # Airstrip of Intent -- painted stripes for absent aircraft
        for i in range(4):
            parts.append(_box(
                0.09, depth * 0.72, 0.015,
                ((i - 1.5) * cw * 0.22, 0.0, top_z + 0.01 + i * 0.004),
                palette["absent_white"],
            ))
    return parts


def build_buildings(faction=None, palette=None, kit=None, warnings=None):
    """Ten convincing-but-empty facsimiles -- hollow frames, absent documents.

    Each shell is an open cubic frame (four corner posts + rails + a single
    back panel) instead of a solid body, with floating blank-document frames
    and foil/absent panels inside.  The painted-shadow pass in
    :func:`add_signature_details` is applied afterwards, as before.
    """
    kit = kit or _prepare_collection()
    palette = palette if palette is not None else build_palette()
    warnings = warnings if warnings is not None else []
    faction = faction if faction is not None else load_faction()
    created = []

    width_by_footprint = {1: 1.30, 2: 2.20, 3: 3.00, 4: 3.40}
    height_by_tier = {1: 1.10, 2: 1.50, 3: 1.90, 4: 2.30}

    for index, entry in enumerate(faction.get("buildings", [])):
        building_id = entry["id"]
        tier = int(entry.get("tier", 1))
        footprint = int(entry.get("hex_footprint", 1))
        width = width_by_footprint.get(footprint, 1.30)
        depth = width * 0.90
        height = height_by_tier.get(tier, 1.10)
        name = "BLD_%s_%s_01" % (FACTION_TOKEN, building_id)
        parts = []

        # Amplified signature tell: a painted dark drop-shadow disc spreading
        # past the plinth (the cult believes paint makes a structure bear load).
        parts.append(_cylinder(
            width * 0.62, 0.006, (0.0, 0.0, 0.003), vertices=12,
            material=palette["shadow_ink"],
        ))
        # Plinth with a painted dark skirt.
        parts.append(_box(width, depth, 0.12, (0.0, 0.0, 0.06),
                          palette["shadow_ink"]))

        # Hollow frame: corner posts + top/bottom rails + one filled back face.
        frame_h = height * 0.78
        post = 0.06
        for sx in (-1.0, 1.0):
            for sy in (-1.0, 1.0):
                parts.append(_box(
                    post, post, frame_h,
                    (sx * width * 0.43, sy * depth * 0.43,
                     0.12 + frame_h * 0.5), palette["empty_frame"],
                ))
        for rail_z in (0.12 + 0.02, 0.12 + frame_h - 0.02):
            for sy in (-1.0, 1.0):
                parts.append(_box(width * 0.88, post, 0.05,
                                  (0.0, sy * depth * 0.43, rail_z),
                                  palette["foil_silver"]))
            for sx in (-1.0, 1.0):
                parts.append(_box(post, depth * 0.88, 0.05,
                                  (sx * width * 0.43, 0.0, rail_z),
                                  palette["foil_silver"]))
        parts.append(_box(width * 0.84, 0.025, frame_h * 0.88,
                          (0.0, depth * 0.43, 0.12 + frame_h * 0.5),
                          palette["card_manuscript"]))

        # Invisible-document frames: blank near-white panels floating in the shell.
        for i in range(2 + min(tier, 2)):
            doc_z = 0.12 + frame_h * (0.20 + 0.22 * i)
            panel_w = width * (0.58 - i * 0.06)
            panel_d = depth * 0.55
            parts.append(_box(panel_w, 0.015, panel_d,
                              (0.0, 0.0, doc_z), palette["absent_white"],
                              rotation=(math.radians(4.0 * (-1 if i % 2 else 1)),
                                        0.0, math.radians(2.0 * i))))
            # Thin frame bars make the absence read as a framed document.
            for off in (-1.0, 1.0):
                parts.append(_box(panel_w + 0.04, 0.025, 0.03,
                                  (0.0, 0.0, doc_z + off * panel_d * 0.5),
                                  palette["foil_silver"]))
                parts.append(_box(0.03, 0.025, panel_d + 0.04,
                                  (off * panel_w * 0.5, 0.0, doc_z),
                                  palette["foil_silver"]))

        # Foil/absent side panels: two slivers with a deliberate gap between.
        for sx in (-1.0, 1.0):
            parts.append(_box(0.02, depth * 0.80, frame_h * 0.40,
                              (sx * width * 0.43, 0.0, 0.12 + frame_h * 0.30),
                              palette["foil_silver"]))
            parts.append(_box(0.02, depth * 0.80, frame_h * 0.22,
                              (sx * width * 0.43, 0.0, 0.12 + frame_h * 0.78),
                              palette["paper_cream"]))

        roof_z = 0.12 + frame_h
        parts.append(_box(width * 0.90, depth * 0.90, 0.07,
                          (0.0, 0.0, roof_z + 0.035), palette["foil_silver"]))
        parts.extend(_cargo_role_motif(index, width, depth, roof_z + 0.07, palette))

        obj = _finalize(name, parts, kit, bevel=0.022, warnings=warnings)
        created.append(obj.name)
    return created


def build_units(faction=None, palette=None, kit=None, warnings=None):
    """Ten unit proxy rigs: capsule body, sphere head, legs, role gag, socket."""
    kit = kit or _prepare_collection()
    palette = palette if palette is not None else build_palette()
    warnings = warnings if warnings is not None else []
    faction = faction if faction is not None else load_faction()
    created = []

    for entry in faction.get("units", []):
        unit_id = entry["id"]
        role = entry.get("role", "infantry")
        scale = {"airborne": 0.85, "heavy": 1.15, "leader": 1.20}.get(role, 1.0)
        body_height = 1.25 * scale
        body_radius = 0.17 * scale
        head_radius = 0.17 * scale
        name = "UNIT_%s_%s_01" % (FACTION_TOKEN, unit_id)

        parts = [
            _capsule(body_radius, body_height,
                     (0.0, 0.0, 0.12 + body_height * 0.5), palette["office_grey"]),
            _sphere(head_radius,
                    (0.0, 0.0, 0.12 + body_height + 0.16 * scale),
                    palette["paper_cream"]),
        ]
        for side in (-1.0, 1.0):
            parts.append(_cylinder(
                0.05 * scale, 0.30 * scale,
                (side * 0.08 * scale, 0.0, 0.15 * scale),
                vertices=8, material=palette["charcoal"],
            ))

        chest_z = 0.12 + body_height * 0.72
        if role == "heavy":
            parts.append(_box(0.50 * scale, 0.24, 0.18,
                              (0.0, 0.0, chest_z), palette["card_manuscript"]))
        elif role == "airborne":
            parts.append(_box(0.56 * scale, 0.12, 0.03,
                              (0.0, 0.0, chest_z), palette["highlighter"]))
        elif role == "support":
            parts.append(_box(0.08, 0.02, 0.08,
                              (0.18 * scale, -0.16, chest_z), palette["stamp_red"]))
        else:
            parts.append(_box(0.05, 0.02, 0.30 * scale,
                              (0.0, -0.17 * scale, chest_z), palette["stamp_red"]))

        obj = _finalize(name, parts, kit, bevel=0.018, warnings=warnings)
        prop_token = UNIT_PROP_TOKENS.get(unit_id, "cc_clipboard")
        _make_socket(prop_token, obj,
                     (0.24 * scale, -0.06, chest_z), kit)
        created.append(obj.name)
    return created


def build_heroes(faction=None, palette=None, kit=None, warnings=None):
    """Two hero proxies: taller bodies, crowns and hand prop sockets."""
    kit = kit or _prepare_collection()
    palette = palette if palette is not None else build_palette()
    warnings = warnings if warnings is not None else []
    faction = faction if faction is not None else load_faction()
    created = []

    for entry in faction.get("heroes", []):
        hero_id = entry["id"]
        name = "HERO_%s_%s_01" % (FACTION_TOKEN, hero_id)
        body_height = 1.55
        parts = [
            _capsule(0.21, body_height, (0.0, 0.0, 0.12 + body_height * 0.5),
                     palette["office_grey"]),
            _sphere(0.20, (0.0, 0.0, 0.12 + body_height + 0.18),
                    palette["paper_cream"]),
            _box(0.62, 0.28, 0.20, (0.0, 0.0, 0.12 + body_height * 0.78),
                 palette["card_manuscript"]),  # shoulders / cloak yoke
        ]
        for side in (-1.0, 1.0):
            parts.append(_cylinder(
                0.06, 0.34, (side * 0.10, 0.0, 0.17),
                vertices=8, material=palette["charcoal"],
            ))
        # Crown: a band plus three short spikes.
        crown_z = 0.12 + body_height + 0.34
        parts.append(_cylinder(0.22, 0.08, (0.0, 0.0, crown_z),
                               vertices=8, material=palette["stamp_red"]))
        for index, offset in enumerate((-0.14, 0.0, 0.14)):
            parts.append(_cone(
                0.05, 0.0, 0.22 + (0.06 if index == 1 else 0.0),
                (offset, 0.0, crown_z + 0.16),
                vertices=6, material=palette["highlighter"],
            ))

        obj = _finalize(name, parts, kit, bevel=0.022, warnings=warnings)
        prop_token = HERO_PROP_TOKENS.get(hero_id, "cc_stamp")
        _make_socket(prop_token, obj, (0.30, -0.06, 0.12 + body_height * 0.72), kit)
        created.append(obj.name)
    return created


def build_boss(palette=None, kit=None, warnings=None):
    """The Great Filing Cabinet: ~6 BU tall cabinet with a 6x3 drawer grid."""
    kit = kit or _prepare_collection()
    palette = palette if palette is not None else build_palette()
    warnings = warnings if warnings is not None else []

    parts = [
        _box(2.30, 1.30, 0.30, (0.0, 0.0, 0.15), palette["charcoal"]),
        _box(2.10, 1.15, 5.00, (0.0, 0.0, 0.30 + 2.50), palette["office_grey"]),
        _box(2.25, 1.28, 0.32, (0.0, 0.0, 5.30 + 0.16), palette["card_manuscript"]),
        _cone(0.60, 0.0, 0.38, (0.0, 0.0, 5.62 + 0.19),
              vertices=8, material=palette["stamp_red"]),
    ]
    # Visible drawer grid: 6 rows x 3 columns of faces + handles.
    front_y = -1.15 * 0.5 - 0.02
    for row in range(6):
        drawer_z = 0.72 + row * 0.74
        for column in range(3):
            drawer_x = (column - 1) * 0.66
            parts.append(_box(
                0.60, 0.05, 0.56,
                (drawer_x, front_y, drawer_z), palette["paper_cream"],
            ))
            parts.append(_box(
                0.20, 0.04, 0.05,
                (drawer_x, front_y - 0.04, drawer_z), palette["charcoal"],
            ))
    # Stamp arm on one side.
    parts.append(_cylinder(
        0.07, 1.20, (1.18, 0.0, 4.60), vertices=8,
        material=palette["stamp_red"],
    ))
    parts.append(_box(0.30, 0.30, 0.16, (1.18, 0.0, 4.02), palette["ink_blue"]))

    obj = _finalize("BOSS_replica_cabinet_01", parts, kit,
                    bevel=0.035, warnings=warnings)
    return [obj.name]


def build_props(palette=None, kit=None, warnings=None):
    """Five office props: clipboard, stamp, fax machine, rubber chicken, chute."""
    kit = kit or _prepare_collection()
    palette = palette if palette is not None else build_palette()
    warnings = warnings if warnings is not None else []
    created = []

    # PROP_clipboard_01 -- board, paper, metal clip.
    clipboard = [
        _box(0.30, 0.22, 0.025, (0.0, 0.0, 0.0125), palette["card_manuscript"]),
        _box(0.26, 0.18, 0.006, (0.0, 0.0, 0.028), palette["paper_cream"]),
        _box(0.08, 0.03, 0.012, (0.0, 0.09, 0.037), palette["office_grey"]),
    ]
    created.append(_finalize(PROP_NAMES[0], clipboard, kit, bevel=0.006,
                             warnings=warnings).name)

    # PROP_stamp_01 -- rubber base, shaft, knob.
    stamp = [
        _box(0.16, 0.16, 0.06, (0.0, 0.0, 0.03), palette["charcoal"]),
        _cylinder(0.05, 0.16, (0.0, 0.0, 0.14), vertices=8,
                  material=palette["card_manuscript"]),
        _sphere(0.07, (0.0, 0.0, 0.24), palette["stamp_red"]),
    ]
    created.append(_finalize(PROP_NAMES[1], stamp, kit, bevel=0.008,
                             warnings=warnings).name)

    # PROP_fax_machine_01 -- body, lid, curling paper sheet.
    fax = [
        _box(0.50, 0.40, 0.24, (0.0, 0.0, 0.12), palette["office_grey"]),
        _box(0.44, 0.34, 0.07, (0.0, 0.0, 0.275), palette["charcoal"]),
        _box(0.30, 0.18, 0.008, (0.0, 0.24, 0.30), palette["paper_cream"],
             rotation=(math.radians(12.0), 0.0, 0.0)),
    ]
    created.append(_finalize(PROP_NAMES[2], fax, kit, bevel=0.014,
                             warnings=warnings).name)

    # PROP_rubber_chicken_01 -- squashed body, head, beak, tail.
    chicken = [
        _sphere(0.13, (0.0, 0.0, 0.13), palette["rubber_yellow"]),
        _sphere(0.07, (0.0, -0.10, 0.26), palette["rubber_yellow"]),
        _cone(0.04, 0.0, 0.09, (0.0, -0.17, 0.26), vertices=6,
              material=palette["highlighter"]),
        _cone(0.05, 0.0, 0.12, (0.0, 0.12, 0.15), vertices=6,
              material=palette["rubber_yellow"]),
    ]
    created.append(_finalize(PROP_NAMES[3], chicken, kit, bevel=0.006,
                             warnings=warnings).name)

    # PROP_document_chute_01 -- horizontal pneumatic tube (rotation baked in).
    chute = [
        _cylinder(0.11, 0.90, (0.0, 0.0, 0.11), vertices=12,
                  material=palette["office_grey"],
                  rotation=(math.radians(90.0), 0.0, 0.0)),
        _cylinder(0.14, 0.06, (0.0, -0.45, 0.11), vertices=12,
                  material=palette["stamp_red"],
                  rotation=(math.radians(90.0), 0.0, 0.0)),
        _cylinder(0.14, 0.06, (0.0, 0.45, 0.11), vertices=12,
                  material=palette["stamp_red"],
                  rotation=(math.radians(90.0), 0.0, 0.0)),
    ]
    created.append(_finalize(PROP_NAMES[4], chute, kit, bevel=0.010,
                             warnings=warnings).name)
    return created



# ---------------------------------------------------------------------------
# cargo-cult signature pass
# ---------------------------------------------------------------------------
def _join_parts(target, parts):
    """Bake additional detail meshes into an already-finalized kit object."""
    parts = [part for part in parts if part is not None]
    if not parts or target is None:
        return
    _ensure_object_mode()
    bpy.ops.object.select_all(action="DESELECT")
    for part in parts:
        part.select_set(True)
    target.select_set(True)
    bpy.context.view_layer.objects.active = target
    bpy.ops.object.join()


def add_signature_details(created, kit, palette):
    """Give the facsimiles their cargo-cult tells.

    Every replica gets a painted shadow (the cult believes paint makes a
    structure load-bearing); the shrine gets a clipboard held at precisely the
    correct angle; the oracle gets a blank ruling; the fake ministry gets brass
    lettering. All details are joined into the existing export objects, so the
    mesh count, naming and export groups stay unchanged.
    """
    shadow = palette.get("charcoal")
    brass = palette.get("highlighter")
    paper = palette.get("paper_cream")

    for group in ("buildings", "units", "heroes"):
        for name in created.get(group, []):
            obj = bpy.data.objects.get(name)
            if obj is None:
                continue
            radius = 0.34 if group == "buildings" else 0.22
            disc = _cylinder(radius, 0.006, (0.0, 0.0, 0.004),
                             vertices=12, material=shadow)
            _join_parts(obj, [disc])

    shrine = bpy.data.objects.get("BLD_cargo_cult_clipboard_shrine_01")
    if shrine is not None:
        board = _box(0.30, 0.24, 0.02, (0.0, -0.20, 0.86), paper,
                     rotation=(math.radians(7.0), 0.0, math.radians(3.0)))
        clip = _box(0.10, 0.04, 0.02, (0.0, -0.20, 0.90), brass)
        _join_parts(shrine, [board, clip])

    oracle = bpy.data.objects.get("BLD_cargo_cult_fax_oracle_tower_01")
    if oracle is not None:
        blank = _box(0.26, 0.02, 0.34, (0.30, -0.18, 0.72), paper,
                     rotation=(math.radians(4.0), 0.0, 0.0))
        _join_parts(oracle, [blank])

    ministry = bpy.data.objects.get("BLD_cargo_cult_fake_ministry_01")
    if ministry is not None:
        plate = _box(0.62, 0.02, 0.10, (0.0, -0.62, 0.46), brass)
        _join_parts(ministry, [plate])

    return True


# ---------------------------------------------------------------------------
# orchestration
# ---------------------------------------------------------------------------
def _print_summary(result, warnings):
    counts = result["counts"]
    print(
        "[PP kit] {collection}: {meshes} meshes "
        "(tiles {hex_tiles}, buildings {buildings}, units {units}, heroes {heroes}, "
        "boss {boss}, props {props}), {sockets} sockets, {materials} materials"
        .format(collection=result["collection"], **counts)
    )
    for warning in warnings[:10]:
        print("[PP kit][warn] %s" % warning)
    if len(warnings) > 10:
        print("[PP kit][warn] ... and %d more" % (len(warnings) - 10))


def build_all():
    """Build the whole first-faction kit and return a structured report dict."""
    warnings = []
    kit = _prepare_collection()
    palette = build_palette()
    faction = load_faction()

    created = {}
    created["hex_tiles"] = build_hex_tiles(palette, kit, warnings)
    created["buildings"] = build_buildings(faction, palette, kit, warnings)
    created["units"] = build_units(faction, palette, kit, warnings)
    created["heroes"] = build_heroes(faction, palette, kit, warnings)
    created["boss"] = build_boss(palette, kit, warnings)
    created["props"] = build_props(palette, kit, warnings)
    add_signature_details(created, kit, palette)

    counts = {group: len(names) for group, names in created.items()}
    counts["meshes"] = sum(counts.values())
    counts["sockets"] = len([obj for obj in kit.objects if obj.type == "EMPTY"])
    counts["materials"] = len(palette)

    result = {
        "collection": KIT_COLLECTION,
        "counts": counts,
        "created": created,
        "materials": sorted(palette.keys()),
        "warnings": warnings,
    }
    _print_summary(result, warnings)
    return result


if __name__ == "__main__":
    build_all()
