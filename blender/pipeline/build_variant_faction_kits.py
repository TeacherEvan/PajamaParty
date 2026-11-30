#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""Build the three art-less faction kits (Synergy / Aesthetic / Revisionist).

Import-safe: importing only defines helpers. Run inside Blender::

    blender -b -P blender/pipeline/build_variant_faction_kits.py -- --all
    blender -b -P blender/pipeline/build_variant_faction_kits.py -- --faction synergy --dry-run

Per faction the full 28-piece kit is authored: 10 buildings, 10 units, 2
heroes, 1 faction boss and the 5 shared office props. Tiles are deliberately
NOT regenerated here (they are faction-agnostic).

The proven geometry helpers of ``build_first_faction_kit`` are reused (box,
cylinder, cone, sphere, capsule, _finalize, _prepare_collection, load_json,
make_material); per-variant material names are prefixed with the faction token
so three palettes can coexist in one Blender session without collisions.
The boss is themed per faction; the five shared props reuse the base prop part
builders with a faction-colour palette adapter. Re-running clears ONLY the
collection for the faction being rebuilt.

Hard content rule: satire of bureaucracy / corporate culture / game tropes
only. No real peoples, religions or ethnic groups appear in any silhouette.
"""

from __future__ import annotations

import math
import os
import sys

import bpy

# Import the proven base builder from the same pipeline directory.
_PIPELINE_DIR = os.path.dirname(os.path.abspath(__file__))
if _PIPELINE_DIR not in sys.path:
    sys.path.insert(0, _PIPELINE_DIR)

import build_first_faction_kit as base  # noqa: E402
import export_gltf  # noqa: E402


# ---------------------------------------------------------------------------
# variant configuration
# ---------------------------------------------------------------------------
VARIANTS = {
    "synergy": {
        "faction_id": "synergy_syndicate",
        "collection": "PP_SYNERGY_KIT",
        "export_dir": "blender/exports/gltf/synergy_kit",
        "style": "synergy",
    },
    "aesthetic": {
        "faction_id": "aesthetic_imperium",
        "collection": "PP_AESTHETIC_KIT",
        "export_dir": "blender/exports/gltf/aesthetic_kit",
        "style": "aesthetic",
    },
    "revisionist": {
        "faction_id": "revisionist_collective",
        "collection": "PP_REVISIONIST_KIT",
        "export_dir": "blender/exports/gltf/revisionist_kit",
        "style": "revisionist",
    },
}

# Palettes derived from each bureaucracy's theme. Biome accent colours from
# data/reference/biomes.json are used as grounding tones where they fit.
PALETTES = {
    "synergy": {
        "shell": "#2F8F8A",     # modular teal node
        "light": "#E4F2EE",     # clean module face
        "accent": "#5AD1C4",    # consensus cyan
        "metal": "#88939C",     # neutral connector
        "dark": "#173B3B",      # link shadow
        "glow": "#C8F56A",      # synergy highlight (meeting_marsh highlighter)
    },
    "aesthetic": {
        "shell": "#F0E6D2",     # approved ivory
        "light": "#FFF8E7",     # gallery white
        "accent": "#C9A227",    # gilded trim
        "metal": "#B8932E",     # brass frame
        "dark": "#3A2E46",      # deep plum shadow
        "glow": "#F6D365",      # halo gold
    },
    "revisionist": {
        "shell": "#B08A4A",     # aged archive amber
        "light": "#E8DCC0",     # filing_wastes paper
        "accent": "#E0B341",    # rubber_jungle highlight amber
        "metal": "#8A7350",     # filing_wastes accent
        "dark": "#2A2622",      # redaction black
        "glow": "#F2E86B",      # erratum yellow
    },
}

# Hand-socket prop tokens (unique per faction namespace).
SOCKET_TOKENS = {"synergy": "badge", "aesthetic": "palette", "revisionist": "erratum"}

# Boss ids from godot/scenes/map.gd::BOSS_IDS. The GLB filename intentionally
# has NO faction token: BOSS_<boss_id>_01.glb (same convention as map.gd).
BOSS_IDS = {
    "synergy": "synergy_nexus",
    "aesthetic": "aesthetic_arbiter",
    "revisionist": "revisionist_archivist",
}


# ---------------------------------------------------------------------------
# palette helpers
# ---------------------------------------------------------------------------
def build_palette(token):
    """Create faction-prefixed materials so palettes never collide."""
    palette = {}
    for key, colour in PALETTES[token].items():
        name = "MAT_%s_%s_01" % (token, key)
        material = base.make_material(name, colour)
        if token == "aesthetic" and key in ("accent", "metal"):
            _set_metallic(material, 0.45)   # gilded, not plastic
        palette[key] = material
    return palette


def _set_metallic(material, value):
    try:
        bsdf = next(
            node for node in material.node_tree.nodes if node.type == "BSDF_PRINCIPLED"
        )
        bsdf.inputs["Metallic"].default_value = value
        bsdf.inputs["Roughness"].default_value = 0.55
    except Exception as exc:
        print("WARNING: build_variant_faction_kits._set_metallic: %s: %s"
              % (type(exc).__name__, exc))


# The proven base prop builders expect the Hegemony "office" material keys.
# Map them onto the variant palette so the shared props keep their geometry but
# pick up each bureaucracy's colours (no new material datablocks needed).
_BASE_PROP_PALETTE_KEYS = {
    "charcoal": "dark",
    "office_grey": "metal",
    "card_manuscript": "shell",
    "paper_cream": "light",
    "stamp_red": "accent",
    "ink_blue": "dark",
    "highlighter": "glow",
    "rubber_yellow": "glow",
}


def variant_as_base_palette(palette):
    """Adapt a variant palette to the keys base.build_props() expects."""
    return {
        base_key: palette[variant_key]
        for base_key, variant_key in _BASE_PROP_PALETTE_KEYS.items()
    }


def _socket(token, parent, location, kit):
    """Add a namespace-safe hand socket empty to a finished rig."""
    prop = SOCKET_TOKENS[token]
    name = "SOCKET_%s_%s" % (token, prop)
    empty = bpy.data.objects.new(name, None)
    kit.objects.link(empty)
    empty.empty_display_type = "PLAIN_AXES"
    empty.empty_display_size = 0.12
    empty.parent = parent
    empty.location = location
    empty["export_group"] = base._strip_dup_suffix(parent.name)
    return empty


# ---------------------------------------------------------------------------
# shared size tables
# ---------------------------------------------------------------------------
_WIDTH_BY_FOOTPRINT = {1: 1.30, 2: 2.20, 3: 3.00, 4: 3.40}
_HEIGHT_BY_TIER = {1: 1.20, 2: 1.65, 3: 2.10, 4: 2.60}


def _dims(entry):
    w = _WIDTH_BY_FOOTPRINT.get(int(entry.get("hex_footprint", 1)), 1.30)
    h = _HEIGHT_BY_TIER.get(int(entry.get("tier", 1)), 1.20)
    return w, h, int(entry.get("tier", 1))


def _box(w, d, h, loc, mat, rot=(0.0, 0.0, 0.0)):
    return base._box(w, d, h, loc, mat, rot)


def _cyl(r, depth, loc, mat, verts=8, rot=(0.0, 0.0, 0.0)):
    return base._cylinder(r, depth, loc, verts, mat, rot)


def _cone(rb, rt, depth, loc, mat, verts=8):
    return base._cone(rb, rt, depth, loc, verts, mat)


def _sphere(r, loc, mat):
    return base._sphere(r, loc, mat)


def _torus(radius, tube, loc, mat, major_segments=24, minor_segments=6,
           rot=(0.0, 0.0, 0.0)):
    """A flat ring (halo/fusion ring) lying in the XY plane, Z-up."""
    try:
        bpy.ops.mesh.primitive_torus_add(
            major_radius=radius, minor_radius=tube,
            major_segments=major_segments, minor_segments=minor_segments,
            location=loc, rotation=rot,
        )
    except TypeError:  # older RNA without segment kwargs
        bpy.ops.mesh.primitive_torus_add(
            major_radius=radius, minor_radius=tube, location=loc, rotation=rot,
        )
    obj = bpy.context.object
    if hasattr(obj.data, "materials"):
        obj.data.materials.clear()
        obj.data.materials.append(mat)
    return obj


def _role_index(token, building_id):
    """Stable 0..9 index of a building inside its faction dossier."""
    ids = [
        b["id"] for b in base.load_json(
            "data/factions/%s.json" % VARIANTS[token]["faction_id"]
        ).get("buildings", [])
    ]
    return ids.index(building_id) if building_id in ids else 0


# ---------------------------------------------------------------------------
# SYNERGY — modular teal nodes + rings (cross-functional corporate satire)
# ---------------------------------------------------------------------------
def synergy_building(entry, p):
    """Modular stakeholder pods around a fusion core and consensus rings."""
    w, h, tier = _dims(entry)
    idx = _role_index("synergy", entry["id"])
    z0 = 0.12
    front = -w * 0.46
    parts = [
        _box(w, w * 0.9, 0.12, (0.0, 0.0, 0.06), p["dark"]),
        _cyl(w * 0.26, h * 0.58, (0.0, 0.0, z0 + h * 0.29), p["shell"], 8),
        _cyl(w * 0.16, h * 0.40, (0.0, 0.0, z0 + h * 0.68), p["light"], 8),
        _torus(w * 0.33, 0.035, (0.0, 0.0, z0 + h * 0.30), p["glow"]),
        _torus(w * 0.27, 0.030, (0.0, 0.0, z0 + h * 0.72), p["accent"]),
        _cone(w * 0.10, 0.0, 0.34, (0.0, 0.0, z0 + h * 0.94 + 0.10),
              p["accent"], 6),
    ]
    # Stakeholder matrix: a 3x2 grid of consensus nodes on the front face.
    for row in range(2):
        for col in range(3):
            parts.append(_box(
                0.09, 0.03, 0.09,
                ((col - 1) * w * 0.18, front, z0 + h * (0.22 + row * 0.24)),
                p["glow"] if (row + col) % 2 == 0 else p["accent"],
            ))
    # Connected stakeholder pods, one more link per tier.
    pods = 2 + tier
    for i in range(pods):
        a = 2.0 * math.pi * i / pods
        px, py = math.cos(a) * w * 0.40, math.sin(a) * w * 0.40
        pod_z = z0 + h * (0.15 + 0.03 * (i % 2))
        parts.append(_cyl(w * 0.10, h * 0.34, (px, py, pod_z), p["light"], 8))
        parts.append(_box(abs(px) * 0.9 + 0.08, abs(py) * 0.9 + 0.08, 0.05,
                           (px * 0.5, py * 0.5, pod_z + 0.04), p["metal"]))
        parts.append(_cyl(w * 0.07, 0.05, (px, py, pod_z + h * 0.19),
                           p["accent"], 8))
    parts.append(_box(w * 0.20, 0.02, h * 0.30,
                       (0.0, front - 0.02, z0 + h * 0.15), p["dark"]))

    # Per-role variation: each dossier entry gets its own corporate prop.
    crown = z0 + h * 0.94
    if idx in (0, 1):  # ideation hub / alignment chapel -- sticky-note circle
        for i in range(6):
            a = 2.0 * math.pi * i / 6.0
            parts.append(_box(
                0.10, 0.10, 0.02,
                (math.cos(a) * w * 0.30, math.sin(a) * w * 0.30, crown + 0.02),
                p["glow"] if i % 2 else p["accent"],
            ))
    elif idx == 2:  # consensus watercooler -- barrel + two cups
        parts.append(_cyl(0.11, 0.30, (0.0, 0.0, crown + 0.15), p["light"], 10))
        for ox in (-0.09, 0.09):
            parts.append(_cyl(0.04, 0.07, (ox, -0.13, crown + 0.04), p["glow"], 8))
    elif idx == 3:  # deliverables foundry -- pressing plate
        parts.append(_box(w * 0.44, w * 0.34, 0.12,
                           (0.0, 0.0, crown + 0.06), p["metal"]))
        parts.append(_cyl(0.06, 0.28, (0.0, 0.0, crown + 0.26), p["accent"], 8))
    elif idx == 4:  # rightsizing shredder -- slotted mouth
        parts.append(_box(w * 0.40, 0.10, 0.30, (0.0, front, crown + 0.16), p["dark"]))
        for i in range(3):
            parts.append(_box(w * 0.32, 0.02, 0.03,
                              (0.0, front - 0.06, crown + 0.10 + i * 0.07),
                              p["glow"]))
    elif idx == 5:  # stakeholder silo -- sealed tall container
        parts.append(_cyl(w * 0.20, h * 0.44, (0.0, 0.0, crown + h * 0.22),
                           p["shell"], 10))
        parts.append(_cyl(w * 0.23, 0.05, (0.0, 0.0, crown + h * 0.44),
                           p["metal"], 10))
    elif idx == 6:  # paradigm incubator -- glass chamber
        parts.append(_box(w * 0.42, w * 0.34, h * 0.36,
                           (0.0, 0.0, crown + h * 0.18), p["light"]))
        parts.append(_torus(w * 0.24, 0.025,
                             (0.0, 0.0, crown + h * 0.18), p["glow"]))
    elif idx == 7:  # vertical integration stack -- floor plates
        for i in range(3):
            parts.append(_box(w * (0.42 - i * 0.06), w * 0.32, 0.08,
                               (0.0, 0.0, crown + 0.06 + i * 0.14), p["metal"]))
    elif idx == 8:  # synergy matrix lab -- crossed rings
        parts.append(_torus(w * 0.26, 0.025, (0.0, 0.0, crown + 0.12),
                             p["glow"], rot=(math.radians(70.0), 0.0, 0.0)))
    else:  # quarterly offsite -- a field of chairs
        for i in range(5):
            a = 2.0 * math.pi * i / 5.0
            parts.append(_box(
                0.10, 0.10, 0.10,
                (math.cos(a) * w * 0.34, math.sin(a) * w * 0.34, crown + 0.05),
                p["accent"],
            ))
    return parts
def synergy_unit(entry, p):
    role = entry.get("role", "infantry")
    scale = {"heavy": 1.15, "siege": 1.12, "leader": 1.18, "airborne": 0.9}.get(role, 1.0)
    bh = 1.15 * scale
    z = 0.12
    parts = [
        _cyl(0.20 * scale, bh * 0.34, (0.0, 0.0, z + bh * 0.17), p["shell"], 8),
        _cyl(0.16 * scale, bh * 0.33, (0.0, 0.0, z + bh * 0.51), p["light"], 8),
        _cyl(0.11 * scale, bh * 0.30, (0.0, 0.0, z + bh * 0.82), p["shell"], 8),
        _cyl(0.17 * scale, 0.05, (0.0, 0.0, z + bh + 0.10), p["glow"], 10),
        _box(0.46 * scale, 0.10, 0.08, (0.0, 0.0, z + bh * 0.86), p["accent"]),
    ]
    for side in (-1.0, 1.0):
        parts.append(_cyl(0.05 * scale, 0.30 * scale,
                          (side * 0.09 * scale, 0.0, 0.15 * scale), p["dark"], 8))
    if role in ("heavy", "siege"):
        parts.append(_box(0.44 * scale, 0.10, 0.30 * scale,
                          (0.0, -0.20 * scale, z + bh * 0.50), p["metal"]))
    if role == "airborne":
        parts.append(_cyl(0.26 * scale, 0.03, (0.0, 0.0, z + bh + 0.20), p["accent"], 10))
    return parts, (0.26 * scale, -0.06, z + bh * 0.60), bh


def synergy_hero(entry, p):
    bh = 1.45
    z = 0.12
    parts = [
        _cyl(0.23, bh * 0.34, (0.0, 0.0, z + bh * 0.17), p["shell"], 8),
        _cyl(0.19, bh * 0.33, (0.0, 0.0, z + bh * 0.51), p["light"], 8),
        _cyl(0.14, bh * 0.30, (0.0, 0.0, z + bh * 0.82), p["shell"], 8),
        _box(0.70, 0.24, 0.12, (0.0, 0.0, z + bh * 0.86), p["accent"]),
        _cyl(0.21, 0.05, (0.0, 0.0, z + bh + 0.08), p["glow"], 12),
        _cyl(0.15, 0.04, (0.0, 0.0, z + bh + 0.19), p["accent"], 12),
        _cyl(0.09, 0.04, (0.0, 0.0, z + bh + 0.30), p["glow"], 10),
    ]
    for side in (-1.0, 1.0):
        parts.append(_cyl(0.06, 0.34, (side * 0.11, 0.0, 0.17), p["dark"], 8))
        parts.append(_cyl(0.11, 0.18, (side * 0.30, 0.0, z + bh * 0.78),
                          p["light"], 8))
    return parts, (0.32, -0.06, z + bh * 0.62)


# ---------------------------------------------------------------------------
# AESTHETIC — gilded ornate tall silhouettes (brand/design satire)
# ---------------------------------------------------------------------------
def aesthetic_building(entry, p):
    """Gilded fluted showroom columns with mood boards and palette swatches."""
    w, h, tier = _dims(entry)
    idx = _role_index("aesthetic", entry["id"])
    narrow = w * 0.72
    tall = h * 1.35
    z0 = 0.14
    front = -narrow * 0.48
    parts = [
        # Two-step showroom plinth: the building presents itself on a dais.
        _box(narrow * 1.18, narrow * 1.10, 0.08, (0.0, 0.0, 0.04), p["dark"]),
        _box(narrow, narrow * 0.92, 0.10, (0.0, 0.0, 0.13), p["metal"]),
        _cyl(narrow * 0.34, tall * 0.66, (0.0, 0.0, z0 + tall * 0.33),
             p["shell"], 6),
    ]
    # Vertical gilded flutes around the shaft (the dossier's signature column).
    for a in (0.0, 90.0, 180.0, 270.0):
        rad = math.radians(a)
        parts.append(_box(
            0.05, 0.05, tall * 0.62,
            (math.cos(rad) * narrow * 0.32, math.sin(rad) * narrow * 0.32,
             z0 + tall * 0.33), p["metal"],
        ))
    crown = z0 + tall * 0.66
    for i in range(3):
        parts.append(_cyl(narrow * (0.36 - i * 0.08), 0.07,
                           (0.0, 0.0, crown + 0.04 + i * 0.10), p["accent"], 8))
    # Approval halo above the capital, plus a slim gilded finial.
    parts.append(_torus(narrow * 0.40, 0.028, (0.0, 0.0, crown + 0.40), p["glow"]))
    parts.append(_cone(narrow * 0.12, 0.0, 0.52,
                        (0.0, 0.0, crown + 0.42), p["glow"], 8))

    # Central mood-board frame with a lit panel and gilded rails.
    fz = z0 + tall * 0.32
    fx = narrow * 0.30
    parts.append(_box(0.34, 0.02, 0.38, (0.0, front, fz), p["light"]))
    parts.append(_box(0.38, 0.03, 0.03, (0.0, front - 0.01, fz + 0.20), p["metal"]))
    parts.append(_box(0.38, 0.03, 0.03, (0.0, front - 0.01, fz - 0.20), p["metal"]))
    parts.append(_box(0.03, 0.03, 0.42, (-fx, front - 0.01, fz), p["metal"]))
    parts.append(_box(0.03, 0.03, 0.42, (fx, front - 0.01, fz), p["metal"]))
    # Two flanking approved panels (the unapproved ones stay under a cloth).
    for side in (-1.0, 1.0):
        cx = side * narrow * 0.58
        parts.append(_box(0.22, 0.02, 0.30, (cx, front + 0.04, fz), p["light"]))
        for sz in (-1.0, 1.0):
            parts.append(_box(0.24, 0.03, 0.025,
                               (cx, front + 0.02, fz + sz * 0.16), p["metal"]))
    # Approved palette swatches: three chips in a row.
    for i, mat in enumerate((p["accent"], p["metal"], p["glow"])):
        parts.append(_box(0.10, 0.02, 0.14,
                           ((i - 1) * 0.13, front - 0.03, z0 + tall * 0.54), mat))
    parts.append(_box(0.16, 0.02, 0.30, (0.0, front - 0.01, z0 + 0.15), p["dark"]))

    # Per-role variation: each showroom entry curates a different object.
    top = crown + 0.55
    if idx == 0:  # Ministry of Mood Boards -- forty panels (shown as three)
        for i in range(3):
            parts.append(_box(0.26, 0.03, 0.20,
                               ((i - 1) * 0.28, 0.0, top + i * 0.04),
                               p["light"], (0.0, 0.0, math.radians(3 * (i - 1)))))
    elif idx == 1:  # Focus Group Booth -- eight chairs in a ring
        for i in range(8):
            a = 2.0 * math.pi * i / 8.0
            parts.append(_box(0.07, 0.07, 0.09,
                               (math.cos(a) * narrow * 0.55,
                                math.sin(a) * narrow * 0.55, top),
                               p["accent"]))
    elif idx == 2:  # Brand Guidelines Vault -- heavy lid / locked pages
        parts.append(_box(0.44, 0.36, 0.24, (0.0, 0.0, top + 0.12), p["shell"]))
        parts.append(_box(0.48, 0.40, 0.05, (0.0, 0.0, top + 0.28), p["metal"]))
    elif idx == 3:  # Font Foundry -- freshly cast glyph blocks
        for i in range(5):
            parts.append(_box(0.09, 0.09, 0.16 + 0.04 * (i % 2),
                               ((i - 2) * 0.12, 0.0, top + 0.08), p["light"]))
    elif idx == 4:  # Negative Space Plaza -- an entirely empty frame
        for sz in (-1.0, 1.0):
            parts.append(_box(0.44, 0.03, 0.025, (0.0, 0.0, top + sz * 0.20),
                               p["metal"]))
        for sx in (-1.0, 1.0):
            parts.append(_box(0.025, 0.03, 0.42, (sx * 0.22, 0.0, top), p["metal"]))
    elif idx == 5:  # Pantone Refinery -- still, a shade
        parts.append(_cyl(0.16, 0.30, (0.0, 0.0, top + 0.15), p["accent"], 10))
        parts.append(_cone(0.16, 0.0, 0.26, (0.0, 0.0, top + 0.43), p["glow"], 8))
    elif idx == 6:  # Apology Cathedral -- an apologetic arch
        for sx in (-1.0, 1.0):
            parts.append(_box(0.07, 0.07, 0.34, (sx * 0.20, 0.0, top + 0.17),
                               p["shell"]))
        parts.append(_box(0.46, 0.08, 0.06, (0.0, 0.0, top + 0.36), p["metal"]))
    elif idx == 7:  # Critique Labyrinth -- low walls, no exit
        for i in range(4):
            parts.append(_box(0.30, 0.05, 0.10,
                               ((i % 2) * 0.16 - 0.08, (i // 2) * 0.16 - 0.08,
                                top + 0.05), p["dark"],
                               (0.0, 0.0, math.radians(90.0 * i))))
    elif idx == 8:  # Render Farm of the Gods -- same sunrise, many times
        for row in range(2):
            for col in range(3):
                parts.append(_box(0.11, 0.02, 0.08,
                                   ((col - 1) * 0.14, 0.0, top + 0.04 + row * 0.11),
                                   p["glow"] if (row + col) % 2 else p["accent"]))
    else:  # Gallery of Unanimous Approval -- a row of small frames
        for i in range(3):
            cx = (i - 1) * 0.17
            parts.append(_box(0.14, 0.02, 0.16, (cx, 0.0, top + 0.08), p["light"]))
            parts.append(_box(0.17, 0.03, 0.02, (cx, 0.0, top + 0.17), p["metal"]))
    return parts
def aesthetic_unit(entry, p):
    role = entry.get("role", "infantry")
    scale = {"heavy": 1.10, "siege": 1.12, "leader": 1.16, "airborne": 0.92}.get(role, 1.0)
    bh = 1.30 * scale
    z = 0.12
    parts = [
        base._capsule(0.15 * scale, bh, (0.0, 0.0, z + bh * 0.5), p["shell"]),
        _sphere(0.15 * scale, (0.0, 0.0, z + bh + 0.14 * scale), p["light"]),
        _box(0.52 * scale, 0.20, 0.10, (0.0, 0.0, z + bh * 0.80), p["metal"]),
        _cone(0.06 * scale, 0.0, 0.42 * scale,
              (0.0, 0.0, z + bh + 0.38 * scale), p["accent"], 6),
    ]
    for side in (-1.0, 1.0):
        parts.append(_cyl(0.04 * scale, 0.30 * scale,
                          (side * 0.07 * scale, 0.0, 0.15 * scale), p["dark"], 8))
    # Approved-palette shield on the off hand.
    parts.append(_box(0.30 * scale, 0.04, 0.36 * scale,
                      (0.26 * scale, -0.14, z + bh * 0.52), p["light"]))
    parts.append(_box(0.10 * scale, 0.05, 0.12 * scale,
                      (0.26 * scale, -0.17, z + bh * 0.58), p["glow"]))
    if role in ("heavy", "siege"):
        parts.append(_box(0.42 * scale, 0.12, 0.22 * scale,
                          (0.0, 0.18 * scale, z + bh * 0.56), p["accent"]))
    return parts, (0.30 * scale, -0.06, z + bh * 0.62), bh


def aesthetic_hero(entry, p):
    bh = 1.62
    z = 0.12
    parts = [
        base._capsule(0.19, bh, (0.0, 0.0, z + bh * 0.5), p["shell"]),
        _sphere(0.18, (0.0, 0.0, z + bh + 0.16), p["light"]),
        _box(0.70, 0.26, 0.14, (0.0, 0.0, z + bh * 0.80), p["metal"]),
        _box(0.56, 0.06, 0.72, (0.0, 0.14, z + bh * 0.52), p["dark"]),  # cape yoke
    ]
    for side in (-1.0, 1.0):
        parts.append(_cyl(0.05, 0.34, (side * 0.10, 0.0, 0.17), p["dark"], 8))
    crown = z + bh + 0.34
    parts.append(_cyl(0.22, 0.09, (0.0, 0.0, crown), p["accent"], 8))
    for i, off in enumerate((-0.16, 0.0, 0.16)):
        parts.append(_cone(0.05, 0.0, 0.34 + (0.12 if i == 1 else 0.0),
                           (off, 0.0, crown + 0.22), p["glow"], 6))
    parts.append(_cone(0.05, 0.0, 0.54, (0.0, 0.0, crown + 0.52), p["accent"], 6))
    return parts, (0.34, -0.06, z + bh * 0.64)


# ---------------------------------------------------------------------------
# REVISIONIST — blocky amber / redacted archive forms (history satire)
# ---------------------------------------------------------------------------
def revisionist_building(entry, p):
    """Stacked redacted slabs with overwritten edges and amendment seals."""
    w, h, tier = _dims(entry)
    idx = _role_index("revisionist", entry["id"])
    depth = w * 0.86
    z0 = 0.12
    parts = [_box(w, depth, 0.12, (0.0, 0.0, 0.06), p["dark"])]
    slabs = 2 if tier <= 2 else 3
    z = z0
    for i in range(slabs):
        sh = h * (0.42 if i == 0 else 0.28)
        off = 0.06 * (-1 if i % 2 else 1)
        sw = w * (0.92 - i * 0.10)
        sd = depth * (0.92 - i * 0.08)
        parts.append(_box(sw, sd, sh, (off * w, 0.0, z + sh * 0.5),
                           p["shell"] if i % 2 == 0 else p["light"]))
        # Overwritten edge: an offset thin slab showing the superseded text.
        parts.append(_box(
            sw * 0.84, 0.04, sh * 0.70,
            (off * w + 0.03, -sd * 0.5 - 0.02, z + sh * 0.55), p["accent"],
        ))
        # Redaction bar across the front of each slab.
        parts.append(_box(sw * 0.55, 0.03, 0.10,
                           (off * w, -sd * 0.5 - 0.04, z + sh * 0.52), p["dark"]))
        z += sh
    # Amendment seal pressed into the front face.
    seal_z = z0 + h * 0.42
    parts.append(_cyl(0.14, 0.05, (w * 0.28, -depth * 0.48, seal_z),
                       p["accent"], 12, (math.radians(90.0), 0.0, 0.0)))
    parts.append(_cyl(0.08, 0.055, (w * 0.28, -depth * 0.51, seal_z),
                       p["glow"], 10, (math.radians(90.0), 0.0, 0.0)))
    # Tilted erratum tablet on top of the stack.
    parts.append(_box(w * 0.52, 0.06, 0.44, (w * 0.08, 0.0, z + 0.12),
                       p["accent"], (0.0, math.radians(9.0), math.radians(5.0))))
    # Archiving spines on one side.
    for i in range(3):
        parts.append(_box(0.06, depth * 0.80, h * 0.16,
                           (-w * 0.40, 0.0, 0.20 + i * h * 0.24), p["metal"]))
    parts.append(_box(w * 0.18, 0.02, h * 0.28,
                       (0.0, -depth * 0.48, z0 + h * 0.14), p["dark"]))

    # Per-role variation: every edition is a different kind of correction.
    top = z + 0.30
    if idx == 0:  # Ministry of Current Editions -- daily replacement stack
        for i in range(4):
            parts.append(_box(0.34, 0.26, 0.04,
                               (0.0, 0.0, top + i * 0.06),
                               p["light"] if i % 2 else p["accent"]))
    elif idx == 1:  # Archive of Revised Yesterdays -- withdrawn days
        for i in range(5):
            parts.append(_box(0.40 - i * 0.03, 0.28, 0.03,
                               ((i % 2) * 0.04, 0.0, top + i * 0.045), p["light"]))
    elif idx == 2:  # Correction Press -- rollers running before the ink dries
        for ox in (-0.20, 0.20):
            parts.append(_cyl(0.08, 0.42, (ox, 0.0, top + 0.10), p["metal"], 10,
                               (math.radians(90.0), 0.0, 0.0)))
    elif idx == 3:  # Footnote Foundry -- perfectly argued small batches
        for i in range(5):
            parts.append(_box(0.07, 0.07, 0.12 + 0.03 * (i % 2),
                               ((i - 2) * 0.10, 0.0, top + 0.06), p["glow"]))
    elif idx == 4:  # Chronology Court -- columns adjourned to last week
        for sx in (-1.0, 1.0):
            parts.append(_cyl(0.06, 0.36, (sx * 0.20, 0.0, top + 0.18),
                               p["shell"], 8))
        parts.append(_box(0.48, 0.06, 0.06, (0.0, 0.0, top + 0.38), p["dark"]))
    elif idx == 5:  # Museum of Things That Never Happened -- a late diorama
        parts.append(_box(0.46, 0.36, 0.20, (0.0, 0.0, top + 0.10), p["shell"]))
        parts.append(_box(0.36, 0.04, 0.24, (0.0, -0.20, top + 0.16), p["accent"]))
    elif idx == 6:  # Retroactive Barracks -- medals for future campaigns
        for i in range(3):
            parts.append(_cyl(0.06, 0.02, ((i - 1) * 0.14, 0.0, top + 0.04 + i * 0.03),
                               p["glow"], 10, (math.radians(90.0), 0.0, 0.0)))
    elif idx == 7:  # Index of Forgotten Tuesdays -- identical withdrawn slabs
        for i in range(4):
            parts.append(_box(0.30, 0.05, 0.09,
                               ((i - 1.5) * 0.16, 0.0, top + 0.05), p["light"]))
    elif idx == 8:  # Department of Preemptive Apologies -- unopened notes
        for i in range(3):
            parts.append(_box(0.26, 0.18, 0.02,
                               ((i - 1) * 0.12, 0.0, top + 0.02 + i * 0.025),
                               p["light"], (0.0, 0.0, math.radians(4 * (i - 1)))))
    else:  # Perpetual Erratum -- a seal correcting its own correction
        parts.append(_torus(0.22, 0.025, (0.0, 0.0, top + 0.16), p["glow"]))
        parts.append(_cyl(0.14, 0.05, (0.0, 0.0, top + 0.16), p["accent"], 12))
    return parts
def revisionist_unit(entry, p):
    role = entry.get("role", "infantry")
    scale = {"heavy": 1.14, "siege": 1.16, "leader": 1.18, "airborne": 0.90}.get(role, 1.0)
    bh = 1.20 * scale
    z = 0.12
    parts = [
        _box(0.34 * scale, 0.24 * scale, bh * 0.62, (0.0, 0.0, z + bh * 0.31), p["shell"]),
        _box(0.28 * scale, 0.26 * scale, 0.28 * scale,
             (0.0, 0.0, z + bh + 0.12 * scale), p["light"]),
        _box(0.30 * scale, 0.04, 0.09 * scale,
             (0.0, -0.14 * scale, z + bh + 0.12 * scale), p["dark"]),  # redacted eyes
    ]
    for side in (-1.0, 1.0):
        parts.append(_box(0.10 * scale, 0.12 * scale, 0.30 * scale,
                          (side * 0.10 * scale, 0.0, 0.15 * scale), p["dark"]))
    # Stack of amended files on the back (count scales with role weight).
    files = 3 if role in ("heavy", "siege", "leader") else 2
    for i in range(files):
        parts.append(_box(0.32 * scale, 0.10, 0.10 * scale,
                          (0.0, 0.20 * scale, z + bh * (0.45 + i * 0.16)),
                          p["accent"] if i % 2 == 0 else p["metal"],
                          (0.0, 0.0, math.radians(3.0 * (i - 1)))))
    return parts, (0.26 * scale, -0.06, z + bh * 0.58), bh


def revisionist_hero(entry, p):
    bh = 1.50
    z = 0.12
    parts = [
        _box(0.42, 0.30, bh * 0.64, (0.0, 0.0, z + bh * 0.32), p["shell"]),
        _box(0.34, 0.30, 0.30, (0.0, 0.0, z + bh + 0.12), p["light"]),
        _box(0.36, 0.04, 0.10, (0.0, -0.16, z + bh + 0.12), p["dark"]),
        _box(0.62, 0.16, 0.14, (0.0, 0.0, z + bh * 0.78), p["metal"]),
    ]
    for side in (-1.0, 1.0):
        parts.append(_box(0.12, 0.14, 0.34, (side * 0.13, 0.0, 0.17), p["dark"]))
    # File-stack crown + tall redaction banner.
    for i in range(3):
        parts.append(_box(0.40 - i * 0.06, 0.12, 0.10,
                          (0.0, 0.0, z + bh + 0.32 + i * 0.12),
                          p["accent"] if i % 2 == 0 else p["metal"]))
    parts.append(_box(0.34, 0.04, 1.10, (0.0, 0.24, z + bh + 0.30), p["dark"]))
    parts.append(_box(0.18, 0.05, 0.20, (0.0, 0.27, z + bh + 0.78), p["glow"]))
    return parts, (0.34, -0.06, z + bh * 0.60)


# ---------------------------------------------------------------------------
# bosses — ~6 BU themed silhouettes, named BOSS_<boss_id>_01 (no faction token)
# ---------------------------------------------------------------------------
def synergy_boss(p):
    """The Nexus: modular consensus core with orbiting stakeholder pods."""
    parts = [
        _box(2.60, 1.80, 0.30, (0.0, 0.0, 0.15), p["dark"]),
        _cyl(1.05, 4.70, (0.0, 0.0, 2.65), p["shell"], 8),
        _cyl(1.16, 0.16, (0.0, 0.0, 2.10), p["metal"], 12),
        _cyl(1.16, 0.16, (0.0, 0.0, 3.60), p["metal"], 12),
        _cyl(0.90, 0.10, (0.0, 0.0, 5.06), p["glow"], 12),
        _cone(0.55, 0.0, 0.60, (0.0, 0.0, 5.40), p["accent"], 8),
    ]
    # Six linked pods around the core (cross-functional meeting ring).
    for i in range(6):
        angle = 2.0 * math.pi * i / 6.0
        px, py = math.cos(angle) * 1.55, math.sin(angle) * 1.55
        parts.append(_cyl(0.28, 0.95, (px, py, 2.65), p["light"], 8))
        parts.append(_box(abs(px) * 0.75 + 0.10, abs(py) * 0.75 + 0.10, 0.10,
                          (px * 0.5, py * 0.5, 2.65), p["metal"]))
        parts.append(_cyl(0.20, 0.06, (px, py, 3.17), p["glow"], 10))
    for i in range(4):
        angle = math.radians(45.0 + i * 90.0)
        px, py = math.cos(angle) * 1.05, math.sin(angle) * 0.72
        parts.append(_cyl(0.18, 1.40, (px, py, 0.95), p["accent"], 8))
    return parts


def aesthetic_boss(p):
    """The Arbiter: gilded ivory column, framed verdict and halo of approval."""
    parts = [
        _box(2.30, 1.60, 0.30, (0.0, 0.0, 0.15), p["dark"]),
        _cyl(0.95, 4.80, (0.0, 0.0, 2.70), p["shell"], 6),
    ]
    for i in range(6):
        angle = 2.0 * math.pi * i / 6.0
        parts.append(_box(0.07, 0.07, 4.55,
                          (math.cos(angle) * 0.88, math.sin(angle) * 0.88, 2.70),
                          p["metal"]))
    # Oversized picture frame on the front face.
    fz = 3.10
    parts.append(_box(0.80, 0.03, 1.10, (0.0, -0.94, fz), p["glow"]))
    parts.append(_box(0.92, 0.05, 0.06, (0.0, -0.96, fz + 0.58), p["metal"]))
    parts.append(_box(0.92, 0.05, 0.06, (0.0, -0.96, fz - 0.58), p["metal"]))
    for side in (-1.0, 1.0):
        parts.append(_box(0.06, 0.05, 1.22, (side * 0.46, -0.96, fz), p["metal"]))
    crown_z = 5.16
    for i, radius in enumerate((1.05, 0.82, 0.58)):
        parts.append(_cyl(radius, 0.10, (0.0, 0.0, crown_z + i * 0.13), p["accent"], 8))
    for i, offset in enumerate((-0.34, 0.0, 0.34)):
        parts.append(_cone(0.09, 0.0, 0.50 + (0.16 if i == 1 else 0.0),
                           (offset, 0.0, crown_z + 0.42), p["glow"], 6))
    for i in range(8):
        angle = 2.0 * math.pi * i / 8.0
        parts.append(_box(0.22, 0.05, 0.06,
                          (math.cos(angle) * 1.35, math.sin(angle) * 1.35, 5.62),
                          p["glow"], (0.0, 0.0, angle)))
    return parts


def revisionist_boss(p):
    """The Archivist: stacked amended_record slabs with redaction bars."""
    parts = [
        _box(2.60, 1.70, 0.30, (0.0, 0.0, 0.15), p["dark"]),
    ]
    z = 0.30
    for i in range(4):
        height = 1.05
        width = 2.40 - i * 0.22
        depth = 1.50 - i * 0.12
        offset = 0.07 if i % 2 else -0.07
        parts.append(_box(width, depth, height, (offset, 0.0, z + height * 0.5),
                          p["shell"] if i % 2 == 0 else p["light"]))
        parts.append(_box(width * 0.62, 0.04, 0.16,
                          (offset, -depth * 0.5 - 0.02, z + height * 0.55), p["dark"]))
        z += height
    # Tilted erratum tablet and a tall redaction banner on the back.
    parts.append(_box(1.50, 0.12, 1.05, (0.20, 0.0, z + 0.60), p["accent"],
                      (0.0, math.radians(9.0), math.radians(6.0))))
    parts.append(_box(0.70, 0.06, 1.80, (0.0, 0.82, z + 0.45), p["dark"]))
    parts.append(_box(0.34, 0.07, 0.34, (0.0, 0.86, z + 1.02), p["glow"]))
    for i in range(4):
        parts.append(_box(0.10, 1.20, 0.22,
                          (-1.05, 0.0, 0.60 + i * 0.92), p["metal"]))
    parts.append(_cone(0.24, 0.0, 0.42, (0.0, 0.0, z + 1.40), p["glow"], 8))
    return parts


# ---------------------------------------------------------------------------
# orchestration
# ---------------------------------------------------------------------------
_STYLE_BUILDERS = {
    "synergy": (synergy_building, synergy_unit, synergy_hero, synergy_boss),
    "aesthetic": (aesthetic_building, aesthetic_unit, aesthetic_hero, aesthetic_boss),
    "revisionist": (revisionist_building, revisionist_unit, revisionist_hero,
                    revisionist_boss),
}


def build_variant(token, warnings):
    """Build one faction's 28 meshes in its own collection; return created map."""
    cfg = VARIANTS[token]
    style = cfg["style"]
    base.KIT_COLLECTION = cfg["collection"]       # base._prepare_collection uses this
    kit = base._prepare_collection()               # clears ONLY this collection
    palette = build_palette(token)
    faction = base.load_json("data/factions/%s.json" % cfg["faction_id"])
    bld_fn, unit_fn, hero_fn, boss_fn = _STYLE_BUILDERS[style]

    created = {"buildings": [], "units": [], "heroes": [], "boss": [], "props": []}
    for entry in faction.get("buildings", []):
        name = "BLD_%s_%s_01" % (token, entry["id"])
        parts = bld_fn(entry, palette)
        created["buildings"].append(
            base._finalize(name, parts, kit, bevel=0.028, warnings=warnings).name
        )
    for entry in faction.get("units", []):
        name = "UNIT_%s_%s_01" % (token, entry["id"])
        parts, socket_loc, _bh = unit_fn(entry, palette)
        obj = base._finalize(name, parts, kit, bevel=0.018, warnings=warnings)
        _socket(token, obj, socket_loc, kit)
        created["units"].append(obj.name)
    for entry in faction.get("heroes", []):
        name = "HERO_%s_%s_01" % (token, entry["id"])
        parts, socket_loc = hero_fn(entry, palette)
        obj = base._finalize(name, parts, kit, bevel=0.020, warnings=warnings)
        _socket(token, obj, socket_loc, kit)
        created["heroes"].append(obj.name)

    # Boss: themed per faction, but named with the plain boss id (map.gd looks
    # up BOSS_<boss_id>_01.glb with no faction token in the filename).
    boss_name = "BOSS_%s_01" % BOSS_IDS[token]
    boss = base._finalize(boss_name, boss_fn(palette), kit,
                          bevel=0.035, warnings=warnings)
    created["boss"].append(boss.name)

    # Shared props: reuse the proven base prop part builders, recoloured with
    # this faction's palette. Names are intentionally faction-agnostic.
    created["props"].extend(
        base.build_props(variant_as_base_palette(palette), kit, warnings)
    )

    counts = {k: len(v) for k, v in created.items()}
    counts["meshes"] = sum(counts.values())
    counts["sockets"] = len([o for o in kit.objects if o.type == "EMPTY"])
    print("[PP variant] %s: %d meshes (%d buildings, %d units, %d heroes, "
          "%d boss, %d props), %d sockets"
          % (cfg["collection"], counts["meshes"], counts["buildings"],
             counts["units"], counts["heroes"], counts["boss"],
             counts["props"], counts["sockets"]))
    return created


def clear_variant(token):
    """Remove this faction's objects before building another in the same session."""
    base.KIT_COLLECTION = VARIANTS[token]["collection"]
    base._prepare_collection()


def export_variant(token, dry_run=False):
    """Export exactly the current faction's tagged groups to its own dir."""
    out = os.path.join(base.workspace_root(), VARIANTS[token]["export_dir"])
    argv = ["--output-dir", out]
    if dry_run:
        argv.append("--dry-run")
    print("[PP variant] export %s -> %s (dry_run=%s)" % (token, out, dry_run))
    return export_gltf.main(argv)


def build_and_export(token, dry_run=False):
    warnings = []
    created = build_variant(token, warnings)
    for warning in warnings[:10]:
        print("[PP variant][warn] %s" % warning)
    rc = export_variant(token, dry_run)
    clear_variant(token)       # keep the scene clean for the next faction
    return rc, created


def main(argv=None):
    args = argv if argv is not None else export_gltf.script_args()
    dry_run = "--dry-run" in args
    tokens = []
    for arg in args:
        if arg.startswith("--faction="):
            tokens.append(arg.split("=", 1)[1])
        elif arg == "--faction" and args.index(arg) + 1 < len(args):
            tokens.append(args[args.index(arg) + 1])
    if not tokens or "all" in tokens:
        tokens = list(VARIANTS.keys())
    unknown = [t for t in tokens if t not in VARIANTS]
    if unknown:
        print("[PP variant][error] unknown faction(s): %s" % ", ".join(unknown))
        return 2

    failures = 0
    for token in tokens:
        rc, _created = build_and_export(token, dry_run)
        if rc:
            failures += 1
    print("[PP variant] done: %d faction(s), %d failure(s)" % (len(tokens), failures))
    return 1 if failures else 0


if __name__ == "__main__":
    sys.exit(main())
