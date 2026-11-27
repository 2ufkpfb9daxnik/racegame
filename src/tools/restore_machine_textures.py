"""Extract embedded GLB color textures to external files Godot expects."""
from __future__ import annotations

import json
import pathlib
import struct
import sys


ROOT = pathlib.Path(__file__).resolve().parents[1]
MACHINES = ROOT / "machines"


def parse_glb(path: pathlib.Path) -> tuple[dict, bytes | None]:
    data = path.read_bytes()
    if len(data) < 12 or data[:4] != b"glTF":
        raise ValueError(f"Not a GLB: {path}")
    offset = 12
    json_chunk: dict | None = None
    bin_chunk: bytes | None = None
    while offset < len(data):
        length, chunk_type = struct.unpack_from("<I4s", data, offset)
        offset += 8
        chunk = data[offset : offset + length]
        offset += length
        if chunk_type == b"JSON":
            json_chunk = json.loads(chunk)
        elif chunk_type == b"BIN\x00":
            bin_chunk = chunk
    if json_chunk is None:
        raise ValueError(f"Missing JSON chunk: {path}")
    return json_chunk, bin_chunk


def external_texture_name(machine_id: str, image_name: str) -> str:
    # Tripo / Godot: res://machines/balloon/balloon_Color_<uuid>.jpg
    if image_name.endswith(".jpg") or image_name.endswith(".png"):
        return f"{machine_id}_{image_name}"
    return f"{machine_id}_{image_name}.jpg"


def extract_textures(glb_path: pathlib.Path, machine_id: str) -> list[pathlib.Path]:
    gltf, bin_chunk = parse_glb(glb_path)
    images = gltf.get("images", [])
    buffer_views = gltf.get("bufferViews", [])
    if not images:
        return []

    written: list[pathlib.Path] = []
    out_dir = glb_path.parent

    for image in images:
        name = image.get("name", "")
        if "bufferView" not in image:
            continue
        if bin_chunk is None:
            raise ValueError(f"GLB has no BIN chunk: {glb_path}")
        bv = buffer_views[image["bufferView"]]
        start = bv.get("byteOffset", 0)
        end = start + bv["byteLength"]
        blob = bin_chunk[start:end]
        if not blob:
            continue

        file_name = external_texture_name(machine_id, name)
        dest = out_dir / file_name
        dest.write_bytes(blob)
        written.append(dest)

    return written


def main() -> int:
    restored = 0
    skipped = 0
    failed = 0

    for folder in sorted(MACHINES.iterdir()):
        if not folder.is_dir():
            continue
        machine_id = folder.name
        glb_path = folder / f"{machine_id}.glb"
        if not glb_path.exists():
            continue
        try:
            paths = extract_textures(glb_path, machine_id)
        except ValueError as exc:
            print(f"FAIL {machine_id}: {exc}")
            failed += 1
            continue
        if not paths:
            print(f"SKIP {machine_id}: no embedded images")
            skipped += 1
            continue
        for path in paths:
            print(f"Wrote {path.relative_to(ROOT)} ({path.stat().st_size} bytes)")
            restored += 1

    print(f"done: files_written={restored} skipped={skipped} failed={failed}")
    return 1 if failed else 0


if __name__ == "__main__":
    sys.exit(main())