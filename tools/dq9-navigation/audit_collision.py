"""Compare the navigation bake with collision assets in an owned US DQIX ROM."""

import argparse
from collections import defaultdict
import mmap
from pathlib import Path
from struct import unpack_from


def nitro_files(data, table, file_table):
    def folder(folder_id, prefix):
        offset, file_id, _ = unpack_from('<IHH', data, table + (folder_id & 4095) * 8)
        position = table + offset
        while (size := data[position]):
            position += 1
            name = data[position:position + (size & 127)].decode('ascii')
            position += size & 127
            if size & 128:
                child, = unpack_from('<H', data, position)
                position += 2
                yield from folder(child, prefix + name + '/')
            else:
                start, end = unpack_from('<II', data, file_table + file_id * 8)
                yield prefix + name, (start, end)
                file_id += 1

    return folder(0xF000, '')


def archive_members(data):
    if data[:4] != b'NARC':
        raise ValueError('Expected a NARC archive')
    sections = {}
    position = 16
    while position < len(data):
        name, size = unpack_from('<4sI', data, position)
        if size < 8 or position + size > len(data):
            raise ValueError('Invalid NARC block')
        sections[name] = position + 8
        position += size
    content = sections[b'GMIF']
    for name, (start, end) in nitro_files(data, sections[b'BTNF'], sections[b'BTAF'] + 4):
        yield name, data[content + start:content + end]


def decompress(data):
    if data[0] != 16:
        return data
    length = int.from_bytes(data[1:4], 'little')
    output, position = bytearray(), 4
    while len(output) < length:
        flags = data[position]
        position += 1
        for bit in range(7, -1, -1):
            if flags & (1 << bit):
                backref = int.from_bytes(data[position:position + 2], 'big')
                position += 2
                distance = (backref & 4095) + 1
                for _ in range((backref >> 12) + 3):
                    output.append(output[-distance])
            else:
                output.append(data[position])
                position += 1
            if len(output) >= length:
                return bytes(output[:length])
    return bytes(output)


def pack_collision_rows(rows):
    """Retain vertices, the vertical normal and collision flags."""
    if len(rows) % 28:
        raise ValueError("Invalid COL2 triangle stride")
    return b"".join(rows[i:i + 18] + rows[i + 20:i + 22] + rows[i + 24:i + 28]
                    for i in range(0, len(rows), 28))


def native_collision(data):
    raw = decompress(data)
    scale, = unpack_from('<I', raw, 4)
    count, = unpack_from('<I', raw, 20)
    offset, = unpack_from('<I', raw, 36)
    if offset < 40 or offset + count * 28 > len(raw):
        raise ValueError('Invalid COL2 triangle table')
    rows = pack_collision_rows(raw[offset:offset + count * 28])
    return scale, count, rows


def audit(rom, bake, prefixes):
    if rom[12:16] != b'YDQE' or bake[:4] != b'DQ9N':
        raise ValueError('Expected a US DQIX ROM and a DQ9N collision bake')
    entry_count, = unpack_from('<I', bake, 4)
    entries = {}
    for i in range(entry_count):
        raw_name, offset, count, scale = unpack_from('<8sIHH', bake, 8 + 16 * i)
        name = raw_name.decode('ascii')
        if prefixes and not name.startswith(prefixes):
            continue
        if name in entries or offset < 8 + 16 * entry_count or offset + count * 24 > len(bake):
            raise ValueError(f'Invalid bake entry {name}')
        entries[name] = (scale, count, bake[offset:offset + count * 24])
    fnt, _, fat, _ = unpack_from('<IIII', rom, 0x40)
    candidates = defaultdict(list)
    for path, (start, end) in nitro_files(rom, fnt, fat):
        if not path.startswith('data/map/') or not path.endswith('.amdj'):
            continue
        for member, blob in archive_members(rom[start:end]):
            key = member.removesuffix('.col2')
            if key != member and key in entries:
                candidates[key].append((path, native_collision(blob)))
    failures = 0
    for name, baked in entries.items():
        sources = candidates[name]
        matches = [path for path, decoded in sources if decoded == baked]
        alternatives = [path for path, decoded in sources if decoded != baked]
        if matches:
            if alternatives:
                print(f'{name}: identical in {", ".join(matches)}. Different in {", ".join(alternatives)}.')
            continue
        failures += 1
        native = ', '.join(f'{count} triangles, shift {scale} in {path}' for path, (scale, count, _) in sources)
        print(f'{name}: bake {baked[1]} triangles, shift {baked[0]}. Native {native or "asset missing"}.')
    print(f'{len(entries) - failures} of {len(entries)} collision entries match.')
    return failures


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('rom', type=Path)
    parser.add_argument('--bake', type=Path, default=Path(__file__).resolve().parents[1] / 'mod/dq9-access-maps.bin')
    parser.add_argument('--prefix', nargs='+', default=[])
    args = parser.parse_args()
    with args.rom.open('rb') as source, mmap.mmap(source.fileno(), 0, access=mmap.ACCESS_READ) as rom:
        return int(audit(rom, args.bake.read_bytes(), tuple(args.prefix)) != 0)


if __name__ == '__main__':
    raise SystemExit(main())
