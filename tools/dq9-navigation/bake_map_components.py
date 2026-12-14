"""Bake the owned US cartridge's scene collision inventory for offline routing work."""

import argparse
from collections import Counter
import json
import mmap
from pathlib import Path
import re
from struct import Struct, unpack_from
import tempfile
import zipfile

from audit_collision import archive_members, decompress, native_collision, nitro_files


TABLE_HEADER = Struct("<4I")
RECORD_HEADER = Struct("<HBB")
RESOURCE = 0x6C
PLACEMENT = 0x6F
MAP_CODE = re.compile(r"[A-Z][0-9]{2}(?:M[0-9]{2}(?:[0-9]{2})?)?")


def table_records(data):
    _, strings, strings_size, _ = TABLE_HEADER.unpack_from(data)
    end = strings + strings_size
    if not TABLE_HEADER.size <= strings <= end <= len(data):
        raise ValueError("Invalid scene string table")

    offset = TABLE_HEADER.size
    while offset + RECORD_HEADER.size <= strings:
        tag, count, types = RECORD_HEADER.unpack_from(data, offset)
        if tag == 0xFFFF:
            offset += RECORD_HEADER.size
            continue
        if tag == 0x6E and types == 0xFF:
            break
        # The header carries the first four type bits pairs. Additional pairs
        # are padded to a word before the argument values.
        arguments = offset + ((6 + (count + 3) // 4) & ~3)
        next_record = arguments + 4 * count
        if next_record > strings:
            raise ValueError("Invalid scene record length")
        yield offset, tag, count, arguments
        offset = next_record


def table_data(data):
    # A bare table can start with 0x10 and three zero bytes.
    return decompress(data) if data[0] == 16 and any(data[1:4]) else data


def table_string(data, index):
    _, strings, length, _ = TABLE_HEADER.unpack_from(data)
    end = data.find(b"\0", strings + index, strings + length)
    return None if end < 0 else data[strings + index:end].decode("ascii")


def manifest(blob):
    data = table_data(blob)
    resources, placements = {}, []
    for _, tag, count, arguments in table_records(data):
        if tag == RESOURCE:
            if count not in (3, 4):
                raise ValueError("Unknown scene resource width")
            resource, name, flags = unpack_from("<3I", data, arguments)
            name = table_string(data, name)
            if resource in resources or not name:
                raise ValueError("Invalid scene resource identity")
            stem = name.rsplit(".", 1)[0]
            resources[resource] = {"stem": stem, "flags": flags}
        elif tag == PLACEMENT:
            if count not in (7, 13, 14):
                raise ValueError("Unknown scene placement width")
            instance, resource = unpack_from("<2I", data, arguments)
            parent, = unpack_from("<I", data, arguments + 20)
            # Keep the authored transform and selector words. An attached
            # collider's effective pose and enabled state belong to the game.
            placements.append({
                "instance": instance,
                "resource": resource,
                "parent": None if parent == 0xFFFFFFFF else parent,
                "translation": unpack_from("<3f", data, arguments + 8),
                "fields": unpack_from(f"<{count - 6}I", data, arguments + 24),
            })
    return resources, placements


def transitions(blob):
    data = table_data(blob)
    previous = None
    result = []
    ladders = []
    for offset, tag, count, arguments in table_records(data):
        placement = None
        if tag == 0x72 and count >= 15:
            volume, destination, arrival = arguments, 8, 11
        elif tag == 0x74 and previous:
            placement, volume, heading = previous
            if placement == 9 and count >= 4:
                identity, peer, _, flags = unpack_from("<4I", data, arguments)
                ladders.append({
                    "offset": offset, "id": identity, "peer": peer, "flags": flags,
                    "volume": unpack_from("<7f", data, volume), "heading": heading,
                })
            if count < 11:
                previous = None
                continue
            destination, arrival = 4, 7
        else:
            previous = None
            if tag == 0x73 and count >= 8:
                kind, = unpack_from("<i", data, arguments)
                heading = unpack_from("<f", data, arguments + 32)[0] if count >= 9 else 0
                previous = kind, arguments + 4, heading
            continue
        previous = None
        dest_kind = (data[offset + 3 + destination // 4] >> ((destination % 4) * 2)) & 3
        if dest_kind != 0:
            continue
        name, = unpack_from("<I", data, arguments + destination * 4)
        name = table_string(data, name)
        if not name or not MAP_CODE.fullmatch(name):
            continue
        link = {
            "command": tag,
            "offset": offset,
            "destination": name,
            "volume": unpack_from("<7f", data, volume),
            "arrival": unpack_from("<4f", data, arguments + arrival * 4),
        }
        if placement is not None:
            link["placement"] = placement
            link["heading"] = heading
        else:
            link["activation"] = unpack_from("<I", data, arguments + 7 * 4)[0]
        result.append(link)
    return result, ladders


def bake(rom, output):
    if rom[12:16] != b"YDQE":
        raise ValueError("Expected the US Dragon Quest IX cartridge")
    fnt, _, fat, _ = unpack_from("<4I", rom, 0x40)
    counts = Counter()
    scenes, collisions, links, ladders = {}, {}, {}, {}
    for path, (start, end) in nitro_files(rom, fnt, fat):
        if not path.startswith("data/map/"):
            continue
        if path.endswith(".ambl"):
            for name, data in archive_members(rom[start:end]):
                if name.endswith(".bmbl"):
                    locator = f"{path}/{name}"
                    links[locator], endpoints = transitions(data)
                    if endpoints:
                        ladders[locator] = endpoints
            continue
        if not path.endswith(".amdj"):
            continue
        files = dict(archive_members(rom[start:end]))
        meshes = {}
        for name, data in files.items():
            if not name.endswith(".col2"):
                continue
            scale, triangles, rows = native_collision(data)
            counts["archives with collision"] += not meshes
            mesh_key = f"{path}/{name}"
            meshes[name.removesuffix(".col2")] = mesh_key
            collisions[mesh_key] = {"shift": scale, "triangles": triangles}
            write_member(output, f"collision/{mesh_key}.bin", rows)

        for name, data in files.items():
            if not name.endswith(".bmdj"):
                continue
            resources, placements = manifest(data)
            for resource in resources.values():
                stem = resource["stem"]
                if stem[3:4] == "A":
                    if stem not in meshes:
                        raise ValueError(f"{path}/{name} refers to missing collision {stem}")
                    resource["collision"] = meshes[stem]
                    counts["scene collision references"] += 1
                    collisions[meshes[stem]]["referenced"] = True
            scenes[f"{path}/{name}"] = {"resources": resources, "placements": placements}

    counts["scenes"] = len(scenes)
    counts["collision meshes"] = len(collisions)
    counts["referenced collision meshes"] = sum("referenced" in mesh for mesh in collisions.values())
    counts["link tables"] = len(links)
    counts["authored map links"] = sum(map(len, links.values()))
    counts["ladder markers"] = sum(map(len, ladders.values()))
    write_member(output, "scene-index.json", json.dumps({
        "format": "DQIX scene collision 4", "cartridge": "YDQE",
        "scenes": scenes, "meshes": collisions, "links": links, "ladders": ladders,
    }, allow_nan=False, separators=(",", ":")))
    return counts


def write_member(output, name, data):
    output.writestr(zipfile.ZipInfo(name), data, zipfile.ZIP_DEFLATED, compresslevel=1)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("rom", type=Path)
    parser.add_argument("output", type=Path, help="New bake archive outside a Git checkout")
    args = parser.parse_args()
    path = args.output.resolve()
    if any((parent / ".git").exists() for parent in path.parents):
        parser.error("Cartridge-derived bakes belong outside Git checkouts")
    if path.exists():
        parser.error("Choose a new output path")

    # Only a completely validated bake appears at the requested path.
    with tempfile.TemporaryDirectory(dir=path.parent, prefix="dqix-bake-") as work:
        generated = Path(work) / "bake.zip"
        with args.rom.open("rb") as source, mmap.mmap(source.fileno(), 0, access=mmap.ACCESS_READ) as rom:
            with zipfile.ZipFile(generated, "w", zipfile.ZIP_DEFLATED, compresslevel=1) as output:
                counts = bake(rom, output)
        generated.rename(path)
    for label, value in counts.items():
        print(f"{label}: {value}")


if __name__ == "__main__":
    main()
