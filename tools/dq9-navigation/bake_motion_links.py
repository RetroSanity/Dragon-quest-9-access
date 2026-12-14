"""Index measured movement records by native room without changing their contents."""

import argparse
from collections import Counter, defaultdict
from pathlib import Path
import re


V1 = b"DQ9-MOTION-LINKS 1"
V2 = b"DQ9-MOTION-LINKS 2"
MAX_DIRECTORY = 8192
MAX_ROOM_BYTES = 65536
ROOM = re.compile(rb"^(?:[ACDEHRVW] )?([0-9]+) ")


def record_room(line):
    match = ROOM.match(line)
    if not match or not 0 <= (room := int(match[1])) < 65536:
        raise ValueError("A motion record is missing its native room ID")
    return room


def read_records(data):
    if data.partition(b"\n")[0].rstrip(b"\r") == V1:
        if len(data) > MAX_ROOM_BYTES:
            raise ValueError("The original motion catalog exceeds its read limit")
        return data.splitlines()[1:]
    directory, separator, records = data.partition(b"\n\n")
    header, _, entries = directory.partition(b"\n")
    if header != V2 or not separator or not entries or len(directory) + len(separator) > MAX_DIRECTORY:
        raise ValueError("Invalid motion catalog directory")
    read, seen, offset = [], set(), 0
    for line in entries.splitlines():
        room, length = map(int, line.split())
        if room in seen or not 1 <= length <= MAX_ROOM_BYTES or offset + length > len(records):
            raise ValueError("Invalid motion catalog room size")
        chunk = records[offset:offset + length]
        lines = chunk.splitlines()
        if not chunk.endswith(b"\n") or any(record_room(line) != room for line in lines):
            raise ValueError("A motion record is indexed under the wrong room")
        read.extend(lines)
        seen.add(room)
        offset += length
    if offset != len(records):
        raise ValueError("Motion catalog contains unindexed bytes")
    return read



def share_layout_keys(records, selected_rooms):
    """Share repeated layout signatures without moving any route within a room."""
    revision_index = {b"A": 6, b"C": 5, b"D": 2, b"E": 3, b"H": 10, b"W": 10}
    expanded = re.compile(rb"(?:[0-9a-fA-F]{28})+(?:,(?:[0-9a-fA-F]{28})+)*")
    lines = list(records)
    fields = [line.split() for line in lines]
    counts, reserved = defaultdict(Counter), defaultdict(set)
    for row in fields:
        if row[0] == b"R":
            reserved[int(row[1])].add(int(row[2]))
        elif row[0] in revision_index and int(row[1]) in selected_rooms:
            key = row[revision_index[row[0]]]
            if len(key) <= 128 * 28 and expanded.fullmatch(key):
                counts[int(row[1])][key] += 1

    definitions, references = [], {}
    for room, layouts in sorted(counts.items()):
        available = iter(key for key in range(1, 129) if key not in reserved[room])
        for revision, count in layouts.most_common():
            if count < 2:
                continue
            number = next(available, None)
            if number is None:
                break
            row = f"R {room} {number} ".encode("ascii") + revision
            alias = f"@{number}".encode("ascii")
            if (len(revision) - len(alias)) * count > len(row) + 1:
                definitions.append(row)
                references[room, revision] = alias

    compacted = list(definitions)
    for line, row in zip(lines, fields, strict=True):
        index = revision_index.get(row[0])
        alias = references.get((int(row[1]), row[index])) if index is not None else None
        if alias:
            row[index] = alias
            line = b" ".join(row)
        compacted.append(line)
    return compacted


def pack_records(records):
    rooms = defaultdict(list)
    for line in records:
        rooms[record_room(line)].append(line)
    directory, chunks = [V2], []
    for room, lines in sorted(rooms.items()):
        chunk = b"\n".join(lines) + b"\n"
        if len(chunk) > MAX_ROOM_BYTES:
            raise ValueError(f"Room {room} exceeds the bounded motion-record read size")
        directory.append(f"{room} {len(chunk)}".encode("ascii"))
        chunks.append(chunk)
    header = b"\n".join(directory) + b"\n\n"
    if not rooms or len(header) > MAX_DIRECTORY:
        raise ValueError("The motion catalog directory is empty or exceeds its read limit")
    return header + b"".join(chunks)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("source", type=Path)
    parser.add_argument("output", type=Path)
    parser.add_argument("--add", type=Path, action="append", default=[])
    args = parser.parse_args()
    output = args.output.resolve()
    if any((parent / ".git").exists() for parent in output.parents):
        parser.error("Keep original route data outside Git checkouts")
    lines = read_records(args.source.read_bytes())
    for path in args.add:
        lines.extend(path.read_bytes().splitlines())
    packed = pack_records(lines)
    if pack_records(read_records(packed)) != packed:
        raise ValueError("The packed motion catalog could not be read back")
    with output.open("xb") as file:
        file.write(packed)
    print(f"Indexed {len(lines)} verified motion records in {len(packed)} bytes")


if __name__ == "__main__":
    main()
