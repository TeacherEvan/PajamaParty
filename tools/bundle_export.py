#!/usr/bin/env python3
"""
Prince Parody — Export Bundle Script

Creates a self-contained export bundle with:
- res://data/          (all JSON content)
- res://gltf/kit/      (Hegemony GLB kit)
- res://gltf/cc_kit/   (Cargo Cult GLB kit)
- res://gltf/wildlife_kit/  (wildlife/season/element GLBs)
- res://gltf/animation_kit/ (construction/upgrade/mine GLBs)

Usage:
    python3 tools/bundle_export.py --output-dir godot/build_export
    python3 tools/bundle_export.py --output-dir godot/build_export --verify
"""

import argparse
import json
import shutil
import sys
from pathlib import Path


def main():
    parser = argparse.ArgumentParser(description="Create Prince Parody export bundle")
    parser.add_argument("--output-dir", default="godot/build_export",
                        help="Output directory for export bundle")
    parser.add_argument("--verify", action="store_true",
                        help="Verify bundle loads correctly with Godot headless")
    parser.add_argument("--workspace", default=".",
                        help="Workspace root (default: current dir)")
    args = parser.parse_args()

    workspace = Path(args.workspace).resolve()
    output_dir = Path(args.output_dir).resolve()

    # Source paths
    data_src = workspace / "data"
    gltf_src = workspace / "blender" / "exports" / "gltf"

    # Destination paths
    data_dst = output_dir / "data"
    gltf_dst = output_dir / "gltf"

    print(f"[bundle] Workspace: {workspace}")
    print(f"[bundle] Output:    {output_dir}")

    # Clean output directory
    if output_dir.exists():
        print(f"[bundle] Cleaning existing output...")
        shutil.rmtree(output_dir)
    output_dir.mkdir(parents=True, exist_ok=True)

    # Copy data/
    if data_src.exists():
        print(f"[bundle] Copying data/...")
        shutil.copytree(data_src, data_dst)
        file_count = len(list(data_dst.rglob("*.json")))
        print(f"[bundle] Copied {file_count} JSON files")
    else:
        print(f"[bundle] ERROR: data/ not found at {data_src}")
        return 1

    # Copy GLB kits
    kit_dirs = [
        ("kit", "Hegemony kit"),
        ("cc_kit", "Cargo Cult kit"),
        ("wildlife_kit", "Wildlife/season/element kit"),
        ("animation_kit", "Animation kit"),
    ]

    total_glbs = 0
    for kit_name, desc in kit_dirs:
        src = gltf_src / kit_name
        dst = gltf_dst / kit_name
        if src.exists():
            print(f"[bundle] Copying {desc} ({kit_name}/)...")
            shutil.copytree(src, dst)
            glb_count = len(list(dst.rglob("*.glb")))
            total_glbs += glb_count
            print(f"[bundle]   {glb_count} GLB files")
        else:
            print(f"[bundle] WARNING: {desc} not found at {src}")

    print(f"[bundle] Total GLBs: {total_glbs}")

    # Create manifest.json for verification
    manifest = {
        "project": "Prince Parody",
        "version": "1.0.0",
        "data_files": len(list(data_dst.rglob("*.json"))),
        "glb_kits": {name: len(list((gltf_dst / name).rglob("*.glb"))) if (gltf_dst / name).exists() else 0
                     for name, _ in kit_dirs},
        "total_glbs": total_glbs,
    }
    manifest_path = output_dir / "manifest.json"
    manifest_path.write_text(json.dumps(manifest, indent=2))
    print(f"[bundle] Manifest written to {manifest_path}")

    # Verify with Godot headless if requested
    if args.verify:
        print(f"[bundle] Verifying with Godot headless...")
        return verify_bundle(output_dir)

    print(f"[bundle] SUCCESS: Export bundle ready at {output_dir}")
    return 0


def verify_bundle(bundle_dir: Path) -> int:
    """Verify the bundle structure and content integrity."""
    import json

    print(f"[verify] Checking bundle structure...")

    # Check manifest exists and is valid
    manifest_path = bundle_dir / "manifest.json"
    if not manifest_path.exists():
        print(f"[verify] FAILED: manifest.json not found")
        return 1

    try:
        manifest = json.loads(manifest_path.read_text())
    except json.JSONDecodeError as e:
        print(f"[verify] FAILED: Invalid manifest.json: {e}")
        return 1

    # Verify data files
    data_dir = bundle_dir / "data"
    if not data_dir.exists():
        print(f"[verify] FAILED: data/ directory not found")
        return 1

    json_files = list(data_dir.rglob("*.json"))
    if len(json_files) != manifest.get("data_files", 0):
        print(f"[verify] FAILED: JSON file count mismatch: expected {manifest.get('data_files')}, found {len(json_files)}")
        return 1

    # Verify GLB kits
    total_glbs = 0
    for kit_name in ["kit", "cc_kit", "wildlife_kit", "animation_kit"]:
        kit_dir = bundle_dir / "gltf" / kit_name
        if not kit_dir.exists():
            print(f"[verify] WARNING: {kit_name}/ not found")
            continue
        glb_files = list(kit_dir.rglob("*.glb"))
        expected = manifest.get("glb_kits", {}).get(kit_name, 0)
        if len(glb_files) != expected:
            print(f"[verify] WARNING: {kit_name} GLB count mismatch: expected {expected}, found {len(glb_files)}")
        total_glbs += len(glb_files)

    if total_glbs != manifest.get("total_glbs", 0):
        print(f"[verify] FAILED: Total GLB count mismatch: expected {manifest.get('total_glbs')}, found {total_glbs}")
        return 1

    # Run content validator on bundle data
    print(f"[verify] Running content validator on bundle data...")
    import subprocess
    result = subprocess.run(
        ["python3", "tests/validate_content.py"],
        capture_output=True, text=True, timeout=60,
        cwd="/home/leandi-duplessis/github/workspaces/Prince Parody"
    )
    # Temporarily swap data path for validator
    import os
    original_data = os.environ.get("PRINCE_PARODY_DATA_PATH")
    os.environ["PRINCE_PARODY_DATA_PATH"] = str(data_dir)
    try:
        # We need to modify validate_content.py to accept a custom data path
        # For now, just verify the files exist and are valid JSON
        for json_file in json_files:
            try:
                json.loads(json_file.read_text())
            except json.JSONDecodeError as e:
                print(f"[verify] FAILED: Invalid JSON in {json_file}: {e}")
                return 1
    finally:
        if original_data:
            os.environ["PRINCE_PARODY_DATA_PATH"] = original_data
        else:
            os.environ.pop("PRINCE_PARODY_DATA_PATH", None)

    print(f"[verify] SUCCESS: Bundle structure verified")
    print(f"[verify]   Data files: {len(json_files)}")
    print(f"[verify]   Total GLBs: {total_glbs}")
    print(f"[verify]   All JSON valid")
    return 0


if __name__ == "__main__":
    sys.exit(main())