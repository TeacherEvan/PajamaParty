#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""Build the ten faction-neutral unit-role upgrade ornaments in LIVE Blender.

Import-safe: importing this module only defines helpers and constants; it never
touches the scene. Run headlessly::

    blender -b -P blender/pipeline/build_unit_role_ornaments.py -- --dry-run
    blender -b -P blender/pipeline/build_unit_role_ornaments.py

What is created (all in the collection ``PP_UNIT_ROLE_ORNAMENTS_KIT``)::

    10 ornaments    UPG_ROLE_<role>_01   for role in the ten tracks of
                    docs/plans/unit_roles_upgrade_plan.md section 3:
                    workers, civilians, miners, foragers, priests, soldiers,
                    mercenaries, vehicles, aircraft, boats

Each ornament is a SMALL stack-on top piece that sits on a single unit: origin
at its base on Z=0, footprint inside ~0.6 BU, height under ~0.8 BU.  Each has a
distinct at-a-glance silhouette (halo, lanyard badge, drill spike, basket,
paper stack, pennant, scroll, wheels, propeller disc, rudder) and is kept
low-poly (well under 600 triangles, no bevel modifier).  All five materials are
faction-neutral manila / paper / stamp-red / dark-navy / neutral-steel and carry
``MAT_`` prefixed names so they share one palette across the kit.  Every mesh
is joined into one grounded object with rotation/scale baked in and
``export_group`` equal to its own base object name, so ``export_gltf.py``
writes exactly one GLB per ornament (LOD0 unsuffixed, same pattern as
``build_upgrade_ornaments.py``).

Hard content rule: satire of bureaucracy / corporate culture / game tropes
only.  No real peoples, religions or ethnic groups appear in any silhouette.
In particular the ``priests`` track is a Ritual Auditor: a clipboard with a
red-tape sash and a stack of minutes -- no crosses, stars, crescents, temples,
robes or deities.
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
COLLECTION = "PP_UNIT_ROLE_ORNAMENTS_KIT"
EXPORT_DIR = "blender/exports/gltf/unit_role_kit"
ROLES = (
    "workers", "civilians", "miners", "foragers", "priests",
    "soldiers", "mercenaries", "vehicles", "aircraft", "boats",
)

# Faction-neutral palette.  One shared set of MAT_ materials for the whole kit.
PALETTE = {
    "manila": "#C9B48C",
    "paper": "#EFE6CE",
    "stamp_red": "#B5352B",
    "navy": "#1C2B3A",
    "steel": "#7C8792",
}

TRI_BUDGET = 600


# ---------------------------------------------------------------------------
# palette / geometry helpers
# ---------------------------------------------------------------------------
def build_palette():
    """Create (or reuse) the five shared, faction-neutral MAT_ materials."""
    return {
        key: base.make_material("MAT_role_%s_01" % key, colour)
        for key, colour in PALETTE.items()
    }


def _torus(radius, tube, loc, mat, major_segments=12, minor_segments=4,
           rot=(0.0, 0.0, 0.0)):
    """A low-poly torus (flat ring in XY unless rotated); used for halos/rims."""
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


def _plinth(p):
    """Small dark-navy seating disc grounded at Z=0 (shared visual base)."""
    return base._cylinder(0.27, 0.03, (0.0, 0.0, 0.015), vertices=12,
                          material=p["navy"])


# ---------------------------------------------------------------------------
# ROLE ORNAMENTS -- each a distinct at-a-glance silhouette
# ---------------------------------------------------------------------------
def _workers(p):
    """Clipboard halo with three floating approval stamps."""
    parts = [_plinth(p)]
    parts.append(base._box(0.30, 0.04, 0.34, (0.0, 0.0, 0.30), p["manila"]))
    parts.append(base._box(0.24, 0.05, 0.24, (0.0, -0.01, 0.30), p["paper"]))
    parts.append(base._box(0.10, 0.05, 0.03, (0.0, -0.02, 0.47), p["navy"]))
    parts.append(_torus(0.24, 0.018, (0.0, 0.0, 0.60), p["stamp_red"]))
    for i in range(3):
        a = math.radians(30.0 + i * 120.0)
        x, y = math.cos(a) * 0.22, math.sin(a) * 0.22
        parts.append(base._cylinder(0.045, 0.05, (x, y, 0.62),
                                    vertices=8, material=p["stamp_red"]))
        parts.append(base._cylinder(0.020, 0.05, (x, y, 0.67),
                                    vertices=6, material=p["navy"]))
    return parts


def _civilians(p):
    """Oversized attendance badge hanging from a V lanyard."""
    parts = [_plinth(p)]
    parts.append(base._box(0.012, 0.012, 0.30, (-0.10, 0.0, 0.58), p["navy"],
                           rotation=(0.0, 0.0, math.radians(20.0))))
    parts.append(base._box(0.012, 0.012, 0.30, (0.10, 0.0, 0.58), p["navy"],
                           rotation=(0.0, 0.0, math.radians(-20.0))))
    parts.append(base._box(0.36, 0.04, 0.30, (0.0, 0.0, 0.38), p["manila"]))
    parts.append(base._box(0.27, 0.045, 0.20, (0.0, -0.005, 0.38), p["paper"]))
    parts.append(base._box(0.09, 0.05, 0.10, (-0.08, -0.01, 0.42), p["stamp_red"]))
    parts.append(base._box(0.14, 0.05, 0.02, (0.06, -0.01, 0.42), p["navy"]))
    parts.append(base._box(0.14, 0.05, 0.02, (0.06, -0.01, 0.36), p["navy"]))
    parts.append(base._box(0.10, 0.05, 0.025, (0.0, -0.005, 0.55), p["stamp_red"]))
    return parts


def _miners(p):
    """Compact drill rig with a filing-cabinet body and a vertical drill bit."""
    parts = [_plinth(p)]
    parts.append(base._box(0.30, 0.24, 0.34, (0.0, 0.0, 0.20), p["manila"]))
    for i in range(2):
        z = 0.14 + i * 0.14
        parts.append(base._box(0.24, 0.02, 0.015, (0.0, -0.13, z), p["navy"]))
        parts.append(base._box(0.06, 0.03, 0.02, (0.0, -0.14, z + 0.04), p["steel"]))
    parts.append(base._box(0.14, 0.14, 0.10, (0.0, 0.0, 0.42), p["navy"]))
    parts.append(base._cylinder(0.045, 0.20, (0.0, 0.0, 0.57),
                                vertices=8, material=p["steel"]))
    parts.append(base._cone(0.06, 0.0, 0.12, (0.0, 0.0, 0.73),
                            vertices=8, material=p["steel"]))
    return parts


def _foragers(p):
    """Woven commissary basket with an arc handle and receipt tags."""
    parts = [_plinth(p)]
    parts.append(base._cone(0.24, 0.29, 0.26, (0.0, 0.0, 0.16),
                            vertices=10, material=p["manila"]))
    parts.append(base._cylinder(0.29, 0.02, (0.0, 0.0, 0.29),
                                vertices=12, material=p["navy"]))
    parts.append(_torus(0.20, 0.016, (0.0, 0.0, 0.44), p["manila"],
                        rot=(math.radians(90.0), 0.0, 0.0)))
    for i in range(3):
        a = math.radians(i * 120.0 + 20.0)
        x, y = math.cos(a) * 0.19, math.sin(a) * 0.19
        parts.append(base._box(0.08, 0.02, 0.13, (x, y, 0.36), p["paper"],
                               rotation=(0.0, 0.0, math.radians((i - 1) * 18.0))))
        parts.append(base._box(0.05, 0.025, 0.03, (x, y, 0.33), p["stamp_red"]))
    return parts


def _priests(p):
    """Ritual Auditor: clipboard stole (red-tape sash) + elevated minutes stack.

    Purely bureaucratic imagery -- no crosses, stars, crescents, temples, robes
    or deities of any kind.
    """
    parts = [_plinth(p)]
    parts.append(base._box(0.26, 0.04, 0.34, (0.0, 0.0, 0.28), p["manila"]))
    parts.append(base._box(0.20, 0.045, 0.24, (0.0, -0.005, 0.28), p["paper"]))
    parts.append(base._box(0.30, 0.05, 0.055, (0.0, -0.01, 0.30), p["stamp_red"],
                           rotation=(0.0, math.radians(35.0), 0.0)))
    parts.append(base._cylinder(0.03, 0.42, (0.19, 0.0, 0.24),
                                vertices=6, material=p["navy"]))
    for i in range(4):
        parts.append(base._box(0.20, 0.16, 0.025,
                               (0.19, 0.0, 0.47 + i * 0.035), p["paper"]))
    parts.append(base._cylinder(0.045, 0.02, (0.19, 0.0, 0.61),
                                vertices=10, material=p["stamp_red"]))
    return parts


def _soldiers(p):
    """Stamped shoulder plate with a chevron and a formation pennant."""
    parts = [_plinth(p)]
    parts.append(base._box(0.34, 0.28, 0.05, (0.0, 0.0, 0.12), p["manila"],
                           rotation=(math.radians(18.0), 0.0, 0.0)))
    for sign in (20.0, -20.0):
        parts.append(base._box(0.24, 0.02, 0.02, (0.0, 0.02, 0.16), p["stamp_red"],
                               rotation=(math.radians(18.0), 0.0,
                                         math.radians(sign))))
    parts.append(base._cylinder(0.05, 0.02, (0.0, -0.06, 0.16),
                                vertices=10, material=p["stamp_red"]))
    parts.append(base._cylinder(0.018, 0.58, (0.12, 0.0, 0.32),
                                vertices=6, material=p["navy"]))
    parts.append(base._box(0.18, 0.012, 0.11, (0.21, 0.0, 0.55), p["stamp_red"]))
    parts.append(base._cylinder(0.025, 0.03, (0.12, 0.0, 0.63),
                                vertices=8, material=p["steel"]))
    return parts


def _mercenaries(p):
    """Scrolled contract with a wax seal and signature lines."""
    parts = [_plinth(p)]
    parts.append(base._box(0.32, 0.02, 0.20, (0.0, 0.0, 0.20), p["paper"],
                           rotation=(math.radians(8.0), 0.0, 0.0)))
    for i in range(2):
        parts.append(base._box(0.20, 0.025, 0.015,
                               (0.0, -0.01, 0.24 - i * 0.06), p["navy"],
                               rotation=(math.radians(8.0), 0.0, 0.0)))
    for z in (0.28, 0.12):
        parts.append(base._cylinder(0.05, 0.34, (0.0, 0.0, z), vertices=10,
                                    material=p["manila"],
                                    rotation=(0.0, math.radians(90.0), 0.0)))
    for x in (-0.17, 0.17):
        parts.append(base._cylinder(0.055, 0.02, (x, 0.0, 0.28), vertices=8,
                                    material=p["stamp_red"],
                                    rotation=(0.0, math.radians(90.0), 0.0)))
    parts.append(base._cylinder(0.08, 0.03, (0.08, 0.0, 0.22),
                                vertices=12, material=p["stamp_red"]))
    parts.append(base._cylinder(0.045, 0.015, (0.08, 0.0, 0.24),
                                vertices=8, material=p["navy"]))
    return parts


def _vehicles(p):
    """Cargo crate with X-braces flanked by a wheel pair."""
    parts = [_plinth(p)]
    parts.append(base._box(0.34, 0.30, 0.30, (0.0, 0.0, 0.20), p["manila"]))
    for sign in (40.0, -40.0):
        parts.append(base._box(0.36, 0.02, 0.035, (0.0, -0.16, 0.20),
                               p["stamp_red"],
                               rotation=(0.0, 0.0, math.radians(sign))))
    for sy in (-1.0, 1.0):
        parts.append(base._cylinder(0.12, 0.05, (0.0, sy * 0.18, 0.14),
                                    vertices=10, material=p["navy"],
                                    rotation=(math.radians(90.0), 0.0, 0.0)))
        parts.append(base._cylinder(0.05, 0.055, (0.0, sy * 0.18, 0.14),
                                    vertices=8, material=p["steel"],
                                    rotation=(math.radians(90.0), 0.0, 0.0)))
    return parts


def _aircraft(p):
    """High propeller disc above a fanned pamphlet bundle."""
    parts = [_plinth(p)]
    parts.append(base._cylinder(0.05, 0.08, (0.0, 0.0, 0.64),
                                vertices=8, material=p["navy"]))
    for i in range(3):
        a = math.radians(i * 120.0)
        parts.append(base._box(0.20, 0.035, 0.015,
                               (math.cos(a) * 0.12, math.sin(a) * 0.12, 0.64),
                               p["manila"], rotation=(0.0, 0.0, a)))
    parts.append(_torus(0.24, 0.014, (0.0, 0.0, 0.64), p["steel"]))
    for i in range(3):
        parts.append(base._box(0.24, 0.18, 0.025,
                               (0.0, 0.0, 0.14 + i * 0.04), p["paper"],
                               rotation=(0.0, 0.0, math.radians((i - 1) * 8.0))))
    parts.append(base._box(0.26, 0.03, 0.03, (0.0, 0.0, 0.22), p["stamp_red"]))
    return parts


def _boats(p):
    """Rudder fin with a tiller, set behind a barge railing."""
    parts = [_plinth(p)]
    parts.append(base._box(0.05, 0.26, 0.38, (0.0, 0.0, 0.26), p["manila"],
                           rotation=(math.radians(10.0), 0.0, 0.0)))
    parts.append(base._box(0.055, 0.20, 0.05, (0.0, -0.005, 0.30), p["stamp_red"],
                           rotation=(math.radians(10.0), 0.0, 0.0)))
    parts.append(base._box(0.05, 0.05, 0.12, (0.0, 0.0, 0.49), p["navy"]))
    for sy in (-1.0, 1.0):
        parts.append(base._cylinder(0.018, 0.36, (0.16, sy * 0.20, 0.22),
                                    vertices=6, material=p["navy"]))
    for z in (0.22, 0.38):
        parts.append(base._box(0.02, 0.42, 0.02, (0.16, 0.0, z), p["navy"]))
    return parts


_PART_BUILDERS = {
    "workers": _workers,
    "civilians": _civilians,
    "miners": _miners,
    "foragers": _foragers,
    "priests": _priests,
    "soldiers": _soldiers,
    "mercenaries": _mercenaries,
    "vehicles": _vehicles,
    "aircraft": _aircraft,
    "boats": _boats,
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
                    print("WARNING: build_unit_role_ornaments._prepare_collection: "
                          "%s: %s" % (type(exc).__name__, exc))
        if scene is not None and scene.collection.children.get(COLLECTION) is None:
            scene.collection.children.link(kit)
    return kit


def _triangle_count(obj):
    return sum(max(len(poly.vertices) - 2, 0) for poly in obj.data.polygons)


def build_all():
    """Build all 10 unit-role ornaments and return a structured report dict."""
    kit = _prepare_collection()
    palette = build_palette()
    warnings = []
    created = []
    triangles = {}
    for role in ROLES:
        name = "UPG_ROLE_%s_01" % role
        parts = _PART_BUILDERS[role](palette)
        # No bevel: large, flat, low-poly facets stay well under the tri budget.
        obj = base._finalize(name, parts, kit, bevel=0.0, warnings=warnings)
        created.append(obj.name)
        count = _triangle_count(obj)
        triangles[name] = count
        if count >= TRI_BUDGET:
            warnings.append("%s has %d tris (>= %d budget)"
                            % (name, count, TRI_BUDGET))
    counts = {"ornaments": len(created), "roles": len(ROLES),
              "max_triangles": max(triangles.values()) if triangles else 0,
              "tri_budget": TRI_BUDGET}
    result = {"collection": COLLECTION, "counts": counts, "created": created,
              "triangles": triangles, "materials": sorted(bpy.data.materials.keys()),
              "warnings": warnings}
    print("[PP unit roles] %s: %d ornaments (%d role tracks)"
          % (COLLECTION, counts["ornaments"], counts["roles"]))
    for name in created:
        print("[PP unit roles]   %-26s %4d tris" % (name, triangles[name]))
    for warning in warnings[:10]:
        print("[PP unit roles][warn] %s" % warning)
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
    if result["counts"]["ornaments"] != len(ROLES):
        print("[PP unit roles][error] expected %d ornaments, got %d"
              % (len(ROLES), result["counts"]["ornaments"]))
        return 2
    argv_export = ["--output-dir", out]
    if dry_run:
        argv_export.append("--dry-run")
    print("[PP unit roles] export -> %s (dry_run=%s)" % (out, dry_run))
    return export_gltf.main(argv_export)


if __name__ == "__main__":
    sys.exit(main())
