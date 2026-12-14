"""Build a DQ9N batch from qualifying cartridge scene placements."""

import argparse
from collections import Counter, defaultdict
import json
from pathlib import Path, PurePosixPath
import re
from struct import pack
from zipfile import ZipFile

from bake_formats import read_bake


SCENE = re.compile(r"[A-Z][0-9]{2}M[0-9]{4}")
IDENTITY = (0x3F800000, 0x3F800000, 0x3F800000, 0, 0, 0)


def qualified_roots(archive):
    index = json.loads(archive.read("scene-index.json"))
    candidates = defaultdict(list)
    excluded = Counter()
    for manifest, scene in index["scenes"].items():
        name = PurePosixPath(manifest).stem
        if not SCENE.fullmatch(name):
            excluded["nonstandard scene key"] += 1
            continue
        key = name[:3] + "A" + name[4:]
        matching = []
        for placement in scene["placements"]:
            resource = scene["resources"][str(placement["resource"])]
            if resource["stem"] == key and "collision" in resource:
                matching.append((placement, resource["collision"]))
        if not matching:
            candidates[key].append(None)
            excluded["no matching primary placement"] += 1
        elif len(matching) != 1:
            candidates[key].append(None)
            excluded["multiple matching placements"] += 1
        else:
            placement, mesh = matching[0]
            fields = placement["fields"]
            if (placement["parent"] is not None or placement["translation"] != [0, 0, 0]
                    or len(fields) != 8 or fields[0] != 0xFFFFFFFF
                    or tuple(fields[1:7]) != IDENTITY or fields[7] != 63):
                candidates[key].append(None)
                excluded["unqualified pose or selector"] += 1
                continue
            proof = index["meshes"][mesh]
            packed = archive.read(f"collision/{mesh}.bin")
            shift, count = proof["shift"], proof["triangles"]
            if not 0 <= shift <= 12 or not 0 < count <= 65535 or len(packed) != count * 24:
                raise ValueError(f"Invalid collision data for {mesh}")
            candidates[key].append(((shift, count, packed), manifest, mesh))

    batch, provenance = {}, {}
    for key, matches in sorted(candidates.items()):
        if all(match is None for match in matches):
            continue
        if None in matches or len({match[0] for match in matches}) != 1:
            excluded["unqualified or conflicting scene variants"] += 1
            continue
        batch[key] = matches[0][0]
        provenance[key] = [{"scene": manifest, "mesh": mesh} for _, manifest, mesh in matches]
    return batch, provenance, excluded


def encode_bake(batch):
    table, payload = [], []
    offset = 8 + 16 * len(batch)
    for name, (shift, count, triangles) in sorted(batch.items()):
        table.append(pack("<8sIHH", name.encode("ascii"), offset, count, shift))
        payload.append(triangles)
        offset += len(triangles)
    return b"".join([pack("<4sI", b"DQ9N", len(batch)), *table, *payload])


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("components", type=Path)
    parser.add_argument("output", type=Path)
    parser.add_argument("--provenance", type=Path, required=True)
    parser.add_argument("--compare", type=Path,
                        help="Report differences against an installed or known-good bake")
    args = parser.parse_args()

    for path in (args.output, args.provenance):
        if any((directory / ".git").exists() for directory in path.resolve().parents):
            raise ValueError("Write cartridge-derived outputs to the local analysis directory outside Git")
    with ZipFile(args.components) as archive:
        batch, provenance, excluded = qualified_roots(archive)
    if not batch:
        raise ValueError("No cartridge scene qualified")

    encoded = encode_bake(batch)
    if read_bake(encoded) != batch:
        raise ValueError("The generated bake did not round-trip")
    if args.compare:
        baseline = read_bake(args.compare.read_bytes())
        common = set(baseline) & set(batch)
        changed = sorted(key for key in common if baseline[key] != batch[key])
        print(f"{len(common) - len(changed)} identical, {len(changed)} different, "
              f"{len(set(batch) - common)} new, {len(set(baseline) - common)} baseline-only")
        if changed:
            print("Changed meshes:", ", ".join(changed))
    with args.output.open("xb") as output:
        output.write(encoded)
    with args.provenance.open("x", encoding="utf-8") as output:
        json.dump({"scene_sources": provenance, "excluded": excluded}, output, indent=2)
        output.write("\n")
    print(f"Generated {len(batch)} root meshes from cartridge placements")


if __name__ == "__main__":
    main()
