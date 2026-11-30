#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""Build the five-rank upgrade ornaments for all five factions in LIVE Blender.

Import-safe: importing this module only defines helpers and constants; it never
touches the scene. Run headlessly::

    blender -b -P blender/pipeline/build_upgrade_ornaments.py -- --dry-run
    blender -b -P blender/pipeline/build_upgrade_ornaments.py

What is created (all in the collection ``PP_UPGRADE_ORNAMENTS_KIT``)::

    25 ornaments    UPG_<token>_rank_<01..05>   for
                    token in hegemony, cargo_cult, synergy, aesthetic, revisionist

Each ornament is a SMALL stack-on top piece (base on Z=0, footprint inside one
hex, height ~0.45..1.45 BU) with a faction-specific palette and a silhouette
that escalates in height and detail from rank 1 to rank 5.  It is joined into a
single grounded mesh with rotation/scale baked in and ``export_group`` equal to
its own base object name, so ``export_gltf.py`` writes exactly one GLB per
ornament.

Hard content rule: satire of bureaucracy / corporate culture / game tropes
only.  No real peoples, religions or ethnic groups appear in any silhouette.
"""

from __future__ import annotations

import math
import os
import sys

import bpy

# Import-safe reuse of the proven geometry/finalise helpers from the first kit.
_PIPELINE_DIR = os.path.dirname(os.path.abspath(__file__))
if _PIPELINE_DIR not in sys.path:
    sys.path.insert(0, _PIPELINE_DIR)

import build_first_faction_kit as base  # noqa: E402
import export_gltf  # noqa: E402


# ---------------------------------------------------------------------------
# constants
# ---------------------------------------------------------------------------
COLLECTION = "PP_UPGRADE_ORNAMENTS_KIT"
EXPORT_DIR = "blender/exports/gltf/upgrade_kit"
TOKENS = ("hegemony", "cargo_cult", "synergy", "aesthetic", "revisionist")

# Escalating physical height per rank (BU above the building roof).
HEIGHTS = (0.46, 0.68, 0.92, 1.18, 1.46)

RANK_NAMES = {
    "hegemony": (
        "stamp_halo", "red_tape_ribbon", "approval_seal",
        "filing_crown", "obelisk_crown",
    ),
    "cargo_cult": (
        "copy_badge", "invisible_document_ring", "blank_ruling",
        "facsimile_crown", "replica_aura",
    ),
    "synergy": (
        "one_pod", "three_pods", "matrix_ring", "fused_corona",
        "stakeholder_constellation",
    ),
    "aesthetic": (
        "approved_swatch", "gilded_frame", "palette_halo",
        "applause_placard", "gilded_crown",
    ),
    "revisionist": (
        "erratum_slip", "redaction_band", "amendment_seal",
        "revised_halos", "current_edition_crown",
    ),
}

# Distinct faction palettes; material names are prefixed so five palettes can
# coexist in one Blender session without datablock collisions.
PALETTES = {
    "hegemony": {
        "steel": "#7C8A94", "dark": "#39434B", "tape": "#C0392B",
        "wax": "#7E2020", "gold": "#D4AF37", "paper": "#F5EFD9",
    },
    "cargo_cult": {
        "foil": "#B8C4C9", "blank": "#F7F5EC", "ink": "#2A2622",
        "gold": "#D4AF37", "red": "#B23A3A", "frame": "#9AA4A8",
    },
    "synergy": {
        "shell": "#2F8F8A", "light": "#E4F2EE", "accent": "#5AD1C4",
        "metal": "#88939C", "dark": "#173B3B", "glow": "#C8F56A",
    },
    "aesthetic": {
        "ivory": "#F0E6D2", "white": "#FFF8E7", "gold": "#C9A227",
        "brass": "#B8932E", "plum": "#3A2E46", "halo": "#F6D365",
    },
    "revisionist": {
        "amber": "#B08A4A", "paper": "#E8DCC0", "accent": "#E0B341",
        "metal": "#8A7350", "dark": "#2A2622", "glow": "#F2E86B",
    },
}


# ---------------------------------------------------------------------------
# palette / geometry helpers
# ---------------------------------------------------------------------------
def build_palette(token):
    """Create (or reuse) the six faction-prefixed ornament materials."""
    palette = {}
    for key, colour in PALETTES[token].items():
        name = "MAT_upg_%s_%s_01" % (token, key)
        palette[key] = base.make_material(name, colour)
    return palette


def _torus(radius, tube, loc, mat, major_segments=24, minor_segments=6,
           rot=(0.0, 0.0, 0.0)):
    """A flat ring lying in the XY plane; used for halos and fusion rings."""
    try:
        bpy.ops.mesh.primitive_torus_add(
            major_radius=radius, minor_radius=tube,
            major_segments=major_segments, minor_segments=minor_segments,
            location=loc, rotation=rot,
        )
    except TypeError:  # older RNA without the segment kwargs
        bpy.ops.mesh.primitive_torus_add(
            major_radius=radius, minor_radius=tube, location=loc, rotation=rot,
        )
    obj = bpy.context.object
    if hasattr(obj.data, "materials"):
        obj.data.materials.clear()
        obj.data.materials.append(mat)
    return obj


def _plinth(radius, palette, token):
    """Small round seating disc, grounded at Z=0."""
    key = "dark"
    if token == "aesthetic":
        key = "plum"
    elif token == "cargo_cult":
        key = "ink"
    elif token == "revisionist":
        key = "dark"
    return [
        base._cylinder(radius, 0.05, (0.0, 0.0, 0.025), vertices=12,
                       material=palette[key]),
    ]


def _cargo_shadow(radius, palette):
    """Cargo Cult's painted-on load-bearing shadow (signature tell)."""
    return base._cylinder(radius + 0.08, 0.006, (0.0, 0.0, 0.003),
                          vertices=12, material=palette["ink"])


# ---------------------------------------------------------------------------
# HEGEMONY -- stamps, red tape, filing crowns, obelisks
# ---------------------------------------------------------------------------
def _hegemony_parts(rank, p):
    h = HEIGHTS[rank - 1]
    parts = _plinth(0.34, p, "hegemony")
    if rank == 1:  # stamp halo
        parts.append(base._cylinder(0.13, 0.16, (0.0, 0.0, 0.13),
                                    vertices=12, material=p["wax"]))
        parts.append(base._cylinder(0.08, 0.17, (0.0, 0.0, 0.13),
                                    vertices=10, material=p["gold"]))
        parts.append(_torus(0.27, 0.025, (0.0, 0.0, h * 0.72), p["gold"]))
        for side in (-1.0, 1.0):
            parts.append(base._box(
                0.30, 0.03, 0.04, (side * 0.10, 0.0, h * 0.40), p["tape"],
                rotation=(0.0, 0.0, math.radians(side * 8.0)),
            ))
    elif rank == 2:  # red-tape ribbon
        parts.append(base._box(0.30, 0.28, h * 0.46,
                                (0.0, 0.0, 0.05 + h * 0.23), p["steel"]))
        for i in range(3):
            parts.append(base._box(
                0.34, 0.03, 0.045,
                (0.0, -0.15 - i * 0.01, 0.14 + i * h * 0.16), p["tape"],
                rotation=(0.0, 0.0, math.radians(7.0 - i * 7.0)),
            ))
        parts.append(base._cylinder(0.09, 0.05, (0.0, -0.18, h * 0.44),
                                    vertices=12, material=p["wax"],
                                    rotation=(math.radians(90.0), 0.0, 0.0)))
        parts.append(_torus(0.24, 0.022, (0.0, 0.0, h * 0.86), p["gold"]))
    elif rank == 3:  # approval seal
        parts.append(base._cylinder(0.10, h * 0.42,
                                    (0.0, 0.0, 0.05 + h * 0.21),
                                    vertices=8, material=p["dark"]))
        parts.append(base._cylinder(0.27, 0.09, (0.0, 0.0, h * 0.62),
                                    vertices=12, material=p["wax"]))
        parts.append(base._cylinder(0.20, 0.10, (0.0, 0.0, h * 0.62),
                                    vertices=12, material=p["gold"]))
        for i in range(8):
            a = 2.0 * math.pi * i / 8.0
            parts.append(base._cone(
                0.035, 0.0, 0.12,
                (math.cos(a) * 0.26, math.sin(a) * 0.26, h * 0.62),
                vertices=6, material=p["tape"],
            ))
        parts.append(_torus(0.30, 0.025, (0.0, 0.0, h * 0.92), p["gold"]))
    elif rank == 4:  # filing crown
        parts.append(base._cylinder(0.30, 0.18, (0.0, 0.0, h * 0.32),
                                    vertices=12, material=p["steel"]))
        for i in range(4):
            a = math.radians(i * 90.0)
            cx, cy = math.cos(a) * 0.24, math.sin(a) * 0.24
            parts.append(base._box(
                0.15, 0.13, h * 0.40, (cx, cy, h * 0.62), p["paper"],
                rotation=(0.0, 0.0, a),
            ))
            parts.append(base._box(
                0.07, 0.02, 0.03, (cx, cy - 0.06, h * 0.52), p["dark"],
                rotation=(0.0, 0.0, a),
            ))
        parts.append(_torus(0.32, 0.028, (0.0, 0.0, h * 0.86), p["tape"]))
    else:  # rank 5 -- obelisk crown
        parts.append(base._cylinder(0.33, 0.14, (0.0, 0.0, h * 0.20),
                                    vertices=12, material=p["steel"]))
        for i in range(3):
            parts.append(base._box(
                0.22, 0.20, 0.11, (0.0, 0.0, 0.14 + i * 0.13), p["paper"]))
        shaft_base = 0.14 + 3 * 0.13
        parts.append(base._box(0.24, 0.24, h * 0.46,
                                (0.0, 0.0, shaft_base + h * 0.23), p["dark"]))
        parts.append(base._cone(0.18, 0.0, h * 0.24,
                                 (0.0, 0.0, shaft_base + h * 0.58),
                                 vertices=4, material=p["tape"]))
        parts.append(_torus(0.28, 0.025,
                             (0.0, 0.0, shaft_base + h * 0.36), p["gold"]))
        parts.append(base._cylinder(0.07, 0.04, (0.0, -0.13, shaft_base + h * 0.24),
                                    vertices=10, material=p["wax"],
                                    rotation=(math.radians(90.0), 0.0, 0.0)))
    return parts


# ---------------------------------------------------------------------------
# CARGO CULT -- badges, invisible documents, blank rulings, facsimiles
# ---------------------------------------------------------------------------
def _cargo_cult_parts(rank, p):
    h = HEIGHTS[rank - 1]
    parts = _plinth(0.32, p, "cargo_cult")
    parts.append(_cargo_shadow(0.32, p))  # amplified signature tell
    if rank == 1:  # convincing copy badge
        parts.append(base._cylinder(0.05, h * 0.34,
                                    (0.0, 0.0, 0.05 + h * 0.17),
                                    vertices=8, material=p["frame"]))
        parts.append(base._box(0.34, 0.03, 0.24,
                                (0.0, 0.0, h * 0.62), p["foil"]))
        parts.append(base._box(0.26, 0.035, 0.16,
                                (0.0, -0.02, h * 0.62), p["blank"]))
        parts.append(base._box(0.08, 0.02, 0.06,
                                (0.0, -0.03, h * 0.62), p["red"]))
    elif rank == 2:  # invisible-document ring
        parts.append(_torus(0.27, 0.026, (0.0, 0.0, h * 0.60), p["foil"]))
        for i in range(3):
            a = math.radians(i * 60.0)
            parts.append(base._box(
                0.20, 0.012, 0.15,
                (math.cos(a) * 0.10, math.sin(a) * 0.10, h * 0.60),
                p["blank"], rotation=(0.0, 0.0, a),
            ))
        parts.append(base._box(0.22, 0.10, 0.06, (0.0, 0.0, h * 0.18), p["frame"]))
    elif rank == 3:  # blank ruling
        parts.append(base._box(0.26, 0.22, h * 0.40,
                                (0.0, 0.0, 0.05 + h * 0.20), p["frame"]))
        parts.append(base._box(0.34, 0.015, 0.26,
                                (0.0, 0.0, h * 0.52), p["blank"],
                                rotation=(math.radians(6.0), 0.0, 0.0)))
        parts.append(base._cylinder(0.11, 0.07, (0.0, 0.0, h * 0.82),
                                    vertices=12, material=p["red"]))
        parts.append(_torus(0.25, 0.022, (0.0, 0.0, h * 0.78), p["gold"]))
    elif rank == 4:  # facsimile crown
        parts.append(base._cylinder(0.30, 0.16, (0.0, 0.0, h * 0.30),
                                    vertices=12, material=p["foil"]))
        for i in range(4):
            a = math.radians(i * 90.0)
            parts.append(base._box(
                0.18, 0.03, h * 0.42,
                (math.cos(a) * 0.24, math.sin(a) * 0.24, h * 0.60),
                p["blank"], rotation=(0.0, 0.0, a),
            ))
        parts.append(base._box(0.36, 0.03, 0.08,
                                (0.0, -0.28, h * 0.30), p["gold"]))
        parts.append(_torus(0.32, 0.025, (0.0, 0.0, h * 0.90), p["foil"]))
    else:  # rank 5 -- replica aura
        for i in range(3):
            parts.append(_torus(
                0.36 - i * 0.06, 0.022,
                (0.0, 0.0, h * (0.40 + i * 0.22)), p["foil"] if i != 1 else p["gold"],
            ))
        parts.append(base._cylinder(0.18, 0.12, (0.0, 0.0, h * 0.30),
                                    vertices=12, material=p["frame"]))
        parts.append(base._box(0.30, 0.014, 0.24,
                                (0.0, 0.0, h * 0.66), p["blank"],
                                rotation=(math.radians(7.0), 0.0, math.radians(4.0))))
        parts.append(base._cylinder(0.09, 0.05, (0.0, 0.0, h * 0.94),
                                    vertices=10, material=p["red"]))
    return parts


# ---------------------------------------------------------------------------
# SYNERGY -- pods, fusion rings, matrix, corona, constellation
# ---------------------------------------------------------------------------
def _synergy_parts(rank, p):
    h = HEIGHTS[rank - 1]
    parts = _plinth(0.34, p, "synergy")
    cores = {1: 1, 2: 3, 3: 4, 4: 6, 5: 8}[rank]
    parts.append(base._cylinder(0.11, h * 0.52,
                                (0.0, 0.0, 0.05 + h * 0.26),
                                vertices=8, material=p["shell"]))
    rings = {1: 1, 2: 1, 3: 2, 4: 2, 5: 3}[rank]
    for i in range(rings):
        parts.append(_torus(0.32 - i * 0.04, 0.024,
                             (0.0, 0.0, h * (0.32 + i * 0.26)),
                             p["glow"] if i % 2 == 0 else p["accent"]))
    for i in range(cores):
        a = 2.0 * math.pi * i / cores
        # Stakeholder constellation staggers pod height for a spiral silhouette.
        pod_z = h * (0.20 + (0.48 * i / max(cores - 1, 1))) if rank == 5 \
            else h * (0.22 + 0.06 * (i % 2))
        px, py = math.cos(a) * 0.27, math.sin(a) * 0.27
        parts.append(base._cylinder(0.075, 0.20, (px, py, pod_z),
                                    vertices=8, material=p["light"]))
        parts.append(base._box(
            abs(px) * 0.9 + 0.03, abs(py) * 0.9 + 0.03, 0.035,
            (px * 0.5, py * 0.5, pod_z), p["metal"],
        ))
        parts.append(base._cylinder(0.05, 0.04, (px, py, pod_z + 0.12),
                                    vertices=8, material=p["accent"]))
    if rank >= 4:  # fused corona apex
        parts.append(base._cone(0.12, 0.0, h * 0.26,
                                 (0.0, 0.0, h * 0.86),
                                 vertices=8, material=p["glow"]))
        parts.append(base._cylinder(0.16, 0.05, (0.0, 0.0, h * 0.72),
                                    vertices=12, material=p["shell"]))
    return parts


# ---------------------------------------------------------------------------
# AESTHETIC -- swatches, gilded frames, halo, placard, crown
# ---------------------------------------------------------------------------
def _aesthetic_parts(rank, p):
    h = HEIGHTS[rank - 1]
    parts = _plinth(0.34, p, "aesthetic")
    parts.append(base._box(0.44, 0.40, 0.07, (0.0, 0.0, 0.085), p["brass"]))
    if rank == 1:  # approved swatch
        parts.append(base._box(0.30, 0.03, 0.24,
                                (0.0, 0.0, h * 0.42), p["white"]))
        for i in range(3):
            parts.append(base._box(0.07, 0.02, 0.16,
                                    ((i - 1) * 0.09, -0.02, h * 0.42),
                                    (p["gold"], p["brass"], p["halo"])[i]))
    elif rank == 2:  # gilded frame
        parts.append(base._cylinder(0.06, h * 0.32,
                                    (0.0, 0.0, 0.12 + h * 0.16),
                                    vertices=8, material=p["ivory"]))
        fz = h * 0.64
        parts.append(base._box(0.30, 0.02, 0.34, (0.0, 0.0, fz), p["white"]))
        for sz in (-1.0, 1.0):
            parts.append(base._box(0.36, 0.03, 0.035, (0.0, 0.0, fz + sz * 0.19),
                                    p["gold"]))
        for sx in (-1.0, 1.0):
            parts.append(base._box(0.035, 0.03, 0.40, (sx * 0.18, 0.0, fz),
                                    p["gold"]))
    elif rank == 3:  # palette halo
        for i in range(3):
            parts.append(base._box(
                0.10, 0.02, 0.26,
                ((i - 1) * 0.13, 0.0, h * 0.44),
                (p["gold"], p["brass"], p["halo"])[i],
                rotation=(0.0, 0.0, math.radians((i - 1) * 12.0)),
            ))
        parts.append(_torus(0.30, 0.028, (0.0, 0.0, h * 0.78), p["halo"]))
    elif rank == 4:  # applause placard
        parts.append(base._cylinder(0.06, h * 0.38,
                                    (0.0, 0.0, 0.12 + h * 0.19),
                                    vertices=8, material=p["ivory"]))
        parts.append(base._box(0.40, 0.03, 0.30, (0.0, 0.0, h * 0.72), p["white"]))
        for sx in (-1.0, 1.0):
            parts.append(base._box(0.44, 0.04, 0.035,
                                    (0.0, 0.0, h * 0.72 + sx * 0.17), p["gold"]))
            parts.append(base._box(
                0.12, 0.03, 0.20,
                (sx * 0.30, -0.04, h * 0.56),
                p["halo"], rotation=(0.0, 0.0, math.radians(sx * 22.0)),
            ))
        parts.append(_torus(0.29, 0.025, (0.0, 0.0, h * 0.92), p["halo"]))
    else:  # rank 5 -- gilded crown
        parts.append(base._cylinder(0.32, 0.18, (0.0, 0.0, h * 0.30),
                                    vertices=12, material=p["brass"]))
        for i in range(5):
            a = 2.0 * math.pi * i / 5.0
            parts.append(base._cone(
                0.055, 0.0, h * 0.40,
                (math.cos(a) * 0.25, math.sin(a) * 0.25, h * 0.60),
                vertices=6, material=p["gold"],
            ))
        parts.append(base._cylinder(0.18, 0.05, (0.0, 0.0, h * 0.62),
                                    vertices=12, material=p["white"]))
        parts.append(_torus(0.34, 0.03, (0.0, 0.0, h * 0.90), p["halo"]))
        parts.append(base._cone(0.10, 0.0, h * 0.22,
                                 (0.0, 0.0, h * 1.02),
                                 vertices=8, material=p["gold"]))
    return parts


# ---------------------------------------------------------------------------
# REVISIONIST -- errata, redaction, amendment seals, revised halos
# ---------------------------------------------------------------------------
def _revisionist_parts(rank, p):
    h = HEIGHTS[rank - 1]
    parts = _plinth(0.34, p, "revisionist")
    if rank == 1:  # erratum slip
        parts.append(base._box(0.34, 0.26, h * 0.40,
                                (0.0, 0.0, 0.05 + h * 0.20), p["amber"]))
        parts.append(base._box(
            0.30, 0.02, 0.22, (0.0, 0.0, h * 0.62), p["paper"],
            rotation=(math.radians(7.0), 0.0, math.radians(5.0)),
        ))
        parts.append(base._box(0.24, 0.03, 0.06,
                                (0.0, -0.02, h * 0.62), p["dark"]))
    elif rank == 2:  # redaction band
        parts.append(base._box(0.26, 0.24, h * 0.62,
                                (0.0, 0.0, 0.05 + h * 0.31), p["amber"]))
        for i in range(2):
            parts.append(base._box(0.30, 0.03, 0.10,
                                    (0.0, -0.13, h * (0.32 + i * 0.26)), p["dark"]))
        parts.append(base._box(
            0.26, 0.02, 0.18, (0.04, 0.0, h * 0.84), p["paper"],
            rotation=(0.0, math.radians(9.0), 0.0),
        ))
    elif rank == 3:  # amendment seal
        parts.append(base._cylinder(0.09, h * 0.38,
                                    (0.0, 0.0, 0.05 + h * 0.19),
                                    vertices=8, material=p["metal"]))
        parts.append(base._cylinder(0.25, 0.09, (0.0, 0.0, h * 0.60),
                                    vertices=12, material=p["accent"]))
        parts.append(base._cylinder(0.16, 0.10, (0.0, 0.0, h * 0.60),
                                    vertices=12, material=p["glow"]))
        parts.append(base._box(
            0.30, 0.03, 0.22, (0.06, 0.0, h * 0.88), p["paper"],
            rotation=(0.0, math.radians(10.0), math.radians(6.0)),
        ))
    elif rank == 4:  # revised halos
        for i in range(2):
            parts.append(base._box(0.36 - i * 0.06, 0.30 - i * 0.04, 0.12,
                                    (0.02 * (-1 if i else 1), 0.0,
                                     0.12 + i * 0.16), p["amber"] if not i else p["paper"]))
        parts.append(_torus(0.30, 0.026, (0.0, 0.0, h * 0.62), p["glow"]))
        parts.append(_torus(0.24, 0.024, (0.04, 0.0, h * 0.78), p["accent"]))
        parts.append(base._box(0.32, 0.03, 0.10,
                                (0.0, -0.16, h * 0.40), p["dark"]))
    else:  # rank 5 -- current-edition crown
        parts.append(base._cylinder(0.32, 0.16, (0.0, 0.0, h * 0.26),
                                    vertices=12, material=p["metal"]))
        for i in range(4):
            parts.append(base._box(
                0.30 - i * 0.05, 0.26 - i * 0.04, h * 0.16,
                (0.02 * (-1 if i % 2 else 1), 0.0, 0.14 + i * h * 0.16),
                p["amber"] if i % 2 == 0 else p["paper"],
            ))
        top = 0.14 + 4 * h * 0.16
        parts.append(base._cylinder(0.16, 0.06, (0.0, 0.0, top + 0.03),
                                    vertices=12, material=p["accent"]))
        parts.append(base._box(
            0.34, 0.03, 0.26, (0.04, 0.0, top + 0.24), p["paper"],
            rotation=(0.0, math.radians(9.0), math.radians(6.0)),
        ))
        parts.append(_torus(0.31, 0.028, (0.0, 0.0, top + 0.18), p["glow"]))
    return parts


_PART_BUILDERS = {
    "hegemony": _hegemony_parts,
    "cargo_cult": _cargo_cult_parts,
    "synergy": _synergy_parts,
    "aesthetic": _aesthetic_parts,
    "revisionist": _revisionist_parts,
}


# ---------------------------------------------------------------------------
# orchestration
# ---------------------------------------------------------------------------
def _prepare_collection():
    scene = bpy.context.scene
    kit = bpy.data.collections.get(COLLECTION)
    if kit is None:
        kit = bpy.data.collections.new(COLLECTION)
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
                    print("WARNING: build_upgrade_ornaments._prepare_collection: %s: %s"
                          % (type(exc).__name__, exc))
        if scene is not None and scene.collection.children.get(COLLECTION) is None:
            scene.collection.children.link(kit)
    return kit


def build_all():
    """Build all 25 ornaments and return a structured report dict."""
    kit = _prepare_collection()
    warnings = []
    created = []
    for token in TOKENS:
        palette = build_palette(token)
        for rank in range(1, 6):
            name = "UPG_%s_rank_%02d" % (token, rank)
            parts = _PART_BUILDERS[token](rank, palette)
            obj = base._finalize(name, parts, kit, bevel=0.018,
                                  warnings=warnings)
            created.append(obj.name)
    counts = {"ornaments": len(created), "tokens": len(TOKENS),
              "ranks": len(HEIGHTS)}
    result = {"collection": COLLECTION, "counts": counts,
              "created": created, "warnings": warnings}
    print("[PP upgrades] %s: %d ornaments (%d factions x %d ranks)"
          % (COLLECTION, counts["ornaments"], counts["tokens"], counts["ranks"]))
    for warning in warnings[:10]:
        print("[PP upgrades][warn] %s" % warning)
    return result


def main(argv=None):
    args = argv if argv is not None else export_gltf.script_args()
    dry_run = "--dry-run" in args
    out_override = None
    for arg in args:
        if arg.startswith("--output-dir="):
            out_override = arg.split("=", 1)[1]
    out = out_override or os.path.join(base.workspace_root(), EXPORT_DIR)
    result = build_all()
    if result["counts"]["ornaments"] != 25:
        print("[PP upgrades][error] expected 25 ornaments, got %d"
              % result["counts"]["ornaments"])
        return 2
    argv_export = ["--output-dir", out]
    if dry_run:
        argv_export.append("--dry-run")
    print("[PP upgrades] export -> %s (dry_run=%s)" % (out, dry_run))
    return export_gltf.main(argv_export)


if __name__ == "__main__":
    sys.exit(main())
