"""Assemble the source-verified room overrides for the current map batch."""

import argparse
import json
from pathlib import Path
from struct import pack
from zipfile import ZipFile


ROOMS = {
    "S01A0200": "data/map/S01M02.amdj/S01M0200.bmdj",
    "M08A0100": "data/map/M08M01.amdj/M08M0100.bmdj",
    "H08A0100": "data/map/H08.amdj/H08M0100.bmdj",
}
FIXED_PARTS = {
    "S01A0200": ("S01A0200", "S14A0100"),
    "M08A0100": ("M08A0100",),
    "H08A0100": ("M08A0100",),
}


def assemble(archive, index, name):
    scene = index["scenes"][ROOMS[name]]
    resources = scene["resources"]
    placements = {p["instance"]: p for p in scene["placements"]}
    expected = FIXED_PARTS[name]
    parts = []
    for stem in expected:
        resource_id, = (int(i) for i, r in resources.items() if r["stem"] == stem)
        placement, = (p for p in placements.values() if p["resource"] == resource_id)
        parent = placements.get(placement["parent"])
        for pose in (placement, parent):
            if pose and (any(pose["translation"]) or pose["fields"][1:7] != [0x3F800000] * 3 + [0] * 3
                         or pose["fields"][-1] != 63):
                raise ValueError(f"{name} needs a transformed or conditional component")
        if parent and parent["parent"] is not None:
            raise ValueError(f"{name} needs a nested component transform")
        locator = resources[str(resource_id)]["collision"]
        mesh = index["meshes"][locator]
        data = archive.read(f"collision/{locator}.bin")
        if len(data) != mesh["triangles"] * 24:
            raise ValueError(f"Invalid collision length for {name}")
        # Preserve each component's native fixed-point scale. Converting a
        # large barrier to the finer floor scale can overflow its coordinates.
        parts.append((mesh["shift"], mesh["triangles"], data))
    return tuple(parts)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("components", type=Path)
    parser.add_argument("output", type=Path)
    args = parser.parse_args()
    path = args.output.resolve()
    if any((parent / ".git").exists() for parent in path.parents):
        parser.error("Cartridge-derived bakes belong outside Git checkouts")
    with ZipFile(args.components) as archive:
        index = json.loads(archive.read("scene-index.json"))
        offset = 8 + 16 * len(ROOMS)
        header, payload = [], []
        for name in ROOMS:
            parts = assemble(archive, index, name)
            data = b"".join(pack("<HH", shift, count) + triangles for shift, count, triangles in parts)
            header.append(pack("<8sII", name.encode("ascii"), offset, len(data)))
            payload.append(data)
            offset += len(data)
            print(f"{name}: {sum(count for _, count, _ in parts)} triangles across {len(parts)} components")
    with path.open("xb") as output:
        output.write(b"DQ9C" + pack("<I", len(ROOMS)) + b"".join(header + payload))


if __name__ == "__main__":
    main()
