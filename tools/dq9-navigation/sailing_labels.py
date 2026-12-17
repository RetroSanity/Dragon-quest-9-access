"""Write local labels for an existing verified sailing chart and owned US ROM."""
import argparse
import mmap
from pathlib import Path
import re
from struct import unpack_from

from audit_collision import nitro_files
from bake_map_components import table_data, table_records, table_string


def map_registrations(rom_path, rooms, area_names=()):
    """Read the room, scene, and developer label from each native registration."""
    with rom_path.open("rb") as file, mmap.mmap(file.fileno(), 0, access=mmap.ACCESS_READ) as rom:
        if rom[0x0C:0x10] != b"YDQE":
            raise ValueError("Expected the supported US Dragon Quest IX cartridge")
        fnt, _, fat, _ = unpack_from("<4I", rom, 0x40)
        start, end = dict(nitro_files(rom, fnt, fat))["data/map/maplist9.bin"]
        data = table_data(rom[start:end])

    # The US registry uses a full-width space in one sky-region name.
    # Keep the byte offsets of all registered names intact.
    strings, = unpack_from("<I", data, 4)
    data = data[:strings] + data[strings:].replace(b"\x81\x40", b"  ")

    for _, tag, count, arguments in table_records(data):
        if (tag, count) == (0x67, 22):
            room = unpack_from("<I", data, arguments)[0]
            if room not in rooms:
                continue
            scene_offset, label_offset = unpack_from("<2I", data, arguments + 16)
            if room in area_names:
                label_offset = unpack_from("<I", data, arguments + 8)[0]
            yield room, table_string(data, scene_offset), table_string(data, label_offset)


def sailing_landing_labels(rom_path, chart_path):
    chart, boundary, _ = chart_path.read_bytes().partition(b"\0")
    regions = {int(region) for region in re.findall(rb"(?m)^[AL] (\d+) ", chart)}
    if not boundary or not chart.startswith(b"DQ9-SAILING 2\n") or not regions:
        raise ValueError("Expected a verified sailing chart with shore approaches")
    # Native shore contact 20000 hands off to the Bloomingdale town dock,
    # which is registered as room 1900 in maplist9.
    destinations = {region: 1900 if region == 20000 else region for region in regions}
    wanted = set(destinations.values())
    names = {}
    for room, _, name in map_registrations(rom_path, wanted, area_names={1900}):
        if room in names or not name or not name.strip() or re.fullmatch(r"[A-Z]\d+", name):
            raise ValueError(f"Invalid sailing destination name for {room}")
        names[room] = name
    if names.keys() != wanted:
        raise ValueError(f"Missing native sailing map names for {sorted(wanted - names.keys())}")
    return {region: names[room] for region, room in destinations.items()}


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("rom", type=Path)
    parser.add_argument("chart", type=Path)
    parser.add_argument("output", type=Path)
    args = parser.parse_args()
    if any((directory / ".git").exists() for directory in args.output.resolve().parents):
        parser.error("Generated names belong in a local output folder outside Git.")
    labels = sailing_landing_labels(args.rom, args.chart)
    with args.output.open("x", encoding="utf-8", newline="\n") as result:
        for region, name in sorted(labels.items()):
            if "\n" in name or "\r" in name:
                name = " ".join(name.split())
            print(region, name, file=result)


if __name__ == "__main__":
    main()
