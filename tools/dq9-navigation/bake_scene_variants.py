"""Add locally sourced, individually selectable collision components to DQ9C."""

import argparse
import json
from pathlib import Path, PurePosixPath
import re
from struct import pack, unpack_from
from zipfile import ZipFile

from bake_formats import qualified_meshes, read_bake, registered_scene


VARIANT = 1 << 31
SCENE = re.compile(r"[A-Z][0-9]{2}M[0-9]{4}")
LEGACY_ENTRY = "<8sII"
PART_HEADER = "<HHH"
MAX_COMPONENTS = 128


def collision_placements(scene):
    for instance in scene["placements"]:
        resource = scene["resources"].get(str(instance["resource"]), {})
        locator = resource.get("collision")
        if locator is not None:
            yield instance, locator


def parts(archive, index, placements):
    identities = set()
    for instance, locator in placements:
        meta = index["meshes"][locator]
        rows = archive.read(f"collision/{locator}.bin")
        shift, count = meta["shift"], meta["triangles"]
        identity = instance["instance"]
        if identity in identities or not (0 <= identity < 65536 and 0 <= shift <= 12 and 0 < count < 65536):
            raise ValueError(f"Unsupported authored collision placement at {locator}")
        if len(rows) != count * 24:
            raise ValueError(f"Invalid packed triangles at {locator}")
        identities.add(identity)
        # The bytes remain in the game's integer scale. The first and last
        # vertex words bind the native placement to this baked resource.
        yield pack(PART_HEADER, identity, shift, count) + rows[:8] + rows[-24:-16] + rows


def catalog(archive, installed, legacy, all_scenes=False, required=(), only=()):
    index = json.loads(archive.read("scene-index.json"))
    if index["format"] not in {"DQIX scene collision 3", "DQIX scene collision 4"} or index["cartridge"] != "YDQE":
        raise ValueError("Expected the US scene component archive")
    matched = qualified_meshes(archive, index, read_bake(installed))
    if legacy[:4] != b"DQ9C":
        raise ValueError("Expected the baseline DQ9C room overrides")
    count, = unpack_from("<I", legacy, 4)
    records = {}
    for i in range(count):
        name, offset, size = unpack_from(LEGACY_ENTRY, legacy, 8 + 16 * i)
        length = size & ~VARIANT
        if not length or offset < 8 + 16 * count or offset + length > len(legacy) or name in records:
            raise ValueError("Expected intact baseline room overrides")
        records[name] = size, legacy[offset:offset + length]

    compiled = set()
    for locator, scene in index["scenes"].items():
        name = registered_scene(locator)
        if not SCENE.fullmatch(name) or (only and name not in only):
            continue
        asset_name = name[:3] + "A" + name[4:]
        asset = asset_name.encode("ascii")
        if asset in records:
            continue
        placements = tuple(collision_placements(scene))
        if len(placements) == 1 and not all_scenes and name not in required and name not in only:
            instance, collision = placements[0]
            # Matching bytes for the root resource establish complete collision
            # only when that resource is the entire untransformed scene.
            if (matched.get(name) == asset_name == PurePosixPath(collision).stem
                    and instance["parent"] is None and tuple(instance["translation"]) == (0, 0, 0)):
                continue
        components = tuple(parts(archive, index, placements))
        if not components:
            continue
        if len(components) > MAX_COMPONENTS:
            raise ValueError(f"Too many authored components at {locator}")
        raw = pack("<H", len(components)) + b"".join(components)
        if len(raw) > 2 * 1024 * 1024:
            raise ValueError(f"Authored collision exceeds the route input bound at {locator}")
        records[asset] = VARIANT | len(raw), raw
        compiled.add(name)
    if missing := set(only) - compiled:
        raise ValueError(f"No new collision entry for {sorted(missing)}")

    offset = 8 + 16 * len(records)
    entries, data = [], []
    for name, (size, raw) in sorted(records.items()):
        entries.append(pack(LEGACY_ENTRY, name, offset, size))
        data.append(raw)
        offset += len(raw)
        if size & VARIANT:
            print(f"{name.decode()}: {unpack_from('<H', raw)[0]} selectable components")
    return b"DQ9C" + pack("<I", len(records)) + b"".join(entries + data)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("components", type=Path)
    parser.add_argument("installed", type=Path, help="Baseline DQ9N bake")
    parser.add_argument("legacy", type=Path, help="Baseline DQ9C room overrides")
    parser.add_argument("output", type=Path)
    parser.add_argument("--verify", action="store_true",
                        help="Compare the staged catalog with a fresh build without overwriting it")
    parser.add_argument("--all-scenes", action="store_true", help="Include base rooms for the native geometry audit")
    parser.add_argument("--include", nargs="+", default=(), help="Include qualified scenes with verified live component gates")
    parser.add_argument("--only", nargs="+", default=(), help="Append only these scenes to the baseline catalog")
    args = parser.parse_args()
    path = args.output.resolve()
    if any((parent / ".git").exists() for parent in path.parents):
        parser.error("Cartridge-derived bakes belong outside Git checkouts")
    with ZipFile(args.components) as archive:
        data = catalog(archive, args.installed.read_bytes(), args.legacy.read_bytes(), args.all_scenes,
                       args.include, args.only)
    if args.verify:
        if path.read_bytes() != data:
            raise ValueError("The staged collision catalog differs from the scoped build")
        print("Staged catalog matches the scoped build")
    else:
        with path.open("xb") as output:
            output.write(data)


if __name__ == "__main__":
    main()
