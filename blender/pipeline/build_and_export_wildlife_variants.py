#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""Combined script: build wildlife _02 variants, generate LODs, export GLBs.

This avoids CLI argument conflicts between multiple -P scripts by calling
functions directly in a single Blender Python execution.
"""

from __future__ import annotations

import sys
import os

# Add pipeline directory to path
pipeline_dir = os.path.dirname(os.path.abspath(__file__))
if pipeline_dir not in sys.path:
    sys.path.insert(0, pipeline_dir)

import build_wildlife_variants as build_mod
import lod_generator as lod_mod
import export_gltf as export_mod


def main():
    print("=" * 72)
    print("Prince Parody — Wildlife Variants: Build + LOD + Export")
    print("=" * 72)

    # Step 1: Build variants
    print("\n[1/3] Building _02 variants...")
    build_report = build_mod.build_all()
    created_names = build_report["created"]
    print(f"  Created {len(created_names)} variant objects")

    # Step 2: Generate LODs
    print("\n[2/3] Generating LODs...")
    old_argv = sys.argv
    sys.argv = ["lod_generator.py", "--ratio1", "0.5", "--ratio2", "0.25"]
    try:
        lod_rc = lod_mod.main()
    except SystemExit as exc:
        if exc.code not in (None, 0):
            raise RuntimeError(
                "LOD generation failed: SystemExit code %r" % (exc.code,)
            ) from exc
        lod_rc = 0
    finally:
        sys.argv = old_argv
    if lod_rc:
        raise RuntimeError("LOD generation failed with code %s" % (lod_rc,))
    print("  LOD generation complete")

    # Step 3: Export GLBs
    print("\n[3/3] Exporting GLBs...")
    output_dir = os.path.join(os.path.dirname(os.path.dirname(pipeline_dir)),
                              "blender", "exports", "gltf", "wildlife_kit")

    old_argv = sys.argv
    sys.argv = [
        "export_gltf.py",
        "--output-dir", output_dir,
        "--format", "GLB",
        "--tag-key", "export_group"
    ]
    try:
        export_rc = export_mod.main()
    except SystemExit as exc:
        if exc.code not in (None, 0):
            raise RuntimeError(
                "GLB export failed: SystemExit code %r" % (exc.code,)
            ) from exc
        export_rc = 0
    finally:
        sys.argv = old_argv
    if export_rc:
        raise RuntimeError("GLB export failed with code %s" % (export_rc,))

    print("\n" + "=" * 72)
    print("Done!")
    print("=" * 72)
    return created_names


if __name__ == "__main__":
    main()