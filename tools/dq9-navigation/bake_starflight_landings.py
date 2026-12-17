"""Extract named Starflight landing approaches from the local US sky mesh."""

from collections import Counter, defaultdict
from heapq import heappop, heappush
import argparse
from pathlib import Path
from math import hypot
import mmap
from struct import unpack_from

from audit_collision import archive_members, decompress, nitro_files
from bake_map_components import manifest
from sailing_labels import map_registrations


def sky_mesh(rom_path):
    with rom_path.open("rb") as file, mmap.mmap(file.fileno(), 0, access=mmap.ACCESS_READ) as rom:
        if rom[12:16] != b"YDQE":
            raise ValueError("Expected the supported US Dragon Quest IX cartridge")
        fnt, _, fat, _ = unpack_from("<4I", rom, 0x40)
        start, end = dict(nitro_files(rom, fnt, fat))["data/map/O01b.amdj"]
        archive = dict(archive_members(rom[start:end]))
        resources, placements = manifest(archive["O01b.bmdj"])
        collision = [p for p in placements if resources[p["resource"]]["stem"] == "O01A0000"]
        if len(collision) != 1 or collision[0]["translation"] != (0, 0, 0) or collision[0]["parent"] is not None:
            raise ValueError("Unexpected placement of the native sky collision")
        return decompress(archive["O01A0000.col2"])


def sky_faces(rom_path):
    raw = sky_mesh(rom_path)
    form, shift = unpack_from("<2I", raw)
    count, = unpack_from("<I", raw, 20)
    first, = unpack_from("<I", raw, 36)
    entries, metadata = unpack_from("<2I", raw, 52)
    if form != 3 or shift > 12 or first + count * 28 > len(raw) or metadata + entries * 8 > len(raw):
        raise ValueError("Invalid sky collision table")
    scale = 2 ** (12 - shift)
    for index in range(count):
        offset = first + index * 28
        contact = raw[offset + 27] >> 1
        if contact >= entries:
            raise ValueError("Invalid sky contact record")
        region, flags = unpack_from("<2H", raw, metadata + contact * 8)
        # This is the criterion used by the native Starflight landing task.
        room = 20000 + (region & 31) * 100 + ((region >> 5) & 31) * 10 + ((region >> 10) & 31)
        vertices = unpack_from("<9h", raw, offset)
        points = tuple((vertices[i] / scale, vertices[i + 2] / scale) for i in (0, 3, 6))
        yield (room if flags & 0x3E0 else None), points


def incenter(points):
    lengths = [hypot(p[0] - q[0], p[1] - q[1]) for p, q in
               ((points[1], points[2]), (points[2], points[0]), (points[0], points[1]))]
    perimeter = sum(lengths)
    (ax, az), (bx, bz), (cx, cz) = points
    area_twice = abs((bx - ax) * (cz - az) - (cx - ax) * (bz - az))
    if not area_twice:
        return 0, 0, 0
    x, z = (sum(weight * point[axis] for weight, point in zip(lengths, points)) / perimeter
            for axis in (0, 1))
    return area_twice / perimeter, x, z


def landing_components(faces):
    """Index every edge-connected landing by its original collision faces."""
    parents = list(range(len(faces)))

    def root(index):
        while parents[index] != index:
            index = parents[index]
        return index

    edge_owners = {}
    for index, (room, points) in enumerate(faces):
        if room is None:
            continue
        for a, b in zip(points, points[1:] + points[:1]):
            edge = room, *sorted((a, b))
            owner = edge_owners.setdefault(edge, index)
            parents[root(index)] = root(owner)

    components = defaultdict(list)
    for index, (room, _) in enumerate(faces):
        if room is None:
            continue
        components[room, root(index)].append(index)
    return components


def approaches(faces):
    # Preserve the original label order for separate landings in one region.
    entries = []
    for (room, _), indices in landing_components(faces).items():
        triangles = [faces[index][1] for index in indices]
        seed = max(map(incenter, triangles))
        if seed[0] <= 0:
            raise ValueError(f"Degenerate landing in {room}")
        counts = Counter(tuple(sorted(edge)) for points in triangles for edge in zip(points, points[1:] + points[:1]))
        edges = [(a, b) for (a, b), count in counts.items() if count == 1 and a != b]
        margin, x, z = landing_disk(seed, edges)
        entries.append(((room, seed[1], seed[2]), (room, x, z, margin, edges)))
    return [entry for _, entry in sorted(entries)]


def boundary_clearance(x, z, edges):
    inside, distance = False, float("inf")
    for (ax, az), (bx, bz) in edges:
        dx, dz = bx - ax, bz - az
        if (az > z) != (bz > z) and x < ax + (z - az) * dx / dz:
            inside = not inside
        t = min(1, max(0, ((x - ax) * dx + (z - az) * dz) / (dx * dx + dz * dz)))
        distance = min(distance, hypot(x - ax - t * dx, z - az - t * dz))
    return distance if inside else -distance


def landing_disk(seed, edges):
    """Find an interior course target from the whole component, including concave sites."""
    if not edges:
        raise ValueError("Missing landing boundary")
    xs, zs = zip(*(point for edge in edges for point in edge))
    x, z = (min(xs) + max(xs)) / 2, (min(zs) + max(zs)) / 2
    half = max(max(xs) - min(xs), max(zs) - min(zs)) / 2
    best = (boundary_clearance(seed[1], seed[2], edges), seed[1], seed[2])
    if best[0] <= 0:
        raise ValueError("Landing seed is outside its component")
    cells = []

    def sample(x, z, half):
        distance = boundary_clearance(x, z, edges)
        heappush(cells, (-(distance + half * 2**0.5), x, z, half, distance))

    sample(x, z, half)
    while cells:
        bound, x, z, half, distance = heappop(cells)
        if distance > best[0]:
            best = distance, x, z
        if -bound <= best[0] + 1 / 16:
            break
        half /= 2
        for dx in (-half, half):
            for dz in (-half, half):
                sample(x + dx, z + dz, half)
    return best



def write_landings(rom_path, output):
    landings = approaches(list(sky_faces(rom_path)))
    if sum(room == 20043 for room, *_ in landings) != 1:
        raise ValueError("Expected one connected Slime Hill landing")
    rooms = {room for room, *_ in landings}
    names = {room: " ".join(name.split()) for room, _, name in map_registrations(rom_path, rooms) if name}
    if names.keys() != rooms or names[20043] != "Angel Falls Region (train)":
        raise ValueError("The expected Starflight map registrations are missing")
    names[20043] = "Slime Hill, Angel Falls Region"
    totals = Counter(names[room] for room, *_ in landings)
    positions = defaultdict(int)
    with output.open("x", encoding="utf-8", newline="\n") as f:
        f.write("DQ9-STARFLIGHT 1\n")
        for room, x, z, margin, edges in landings:
            name = names[room]
            positions[name] += 1
            label = name if totals[name] == 1 else f"{name}, landing {positions[name]}"
            boundary = ",".join(f"{coordinate:.8f}" for edge in edges for point in edge for coordinate in point)
            f.write(f"{room}\t{label}\t{x:.8f}\t{z:.8f}\t{margin:.8f}\t{boundary}\n")
    return len(landings)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("rom", type=Path)
    parser.add_argument("output", type=Path)
    args = parser.parse_args()
    if any((directory / ".git").exists() for directory in args.output.resolve().parents):
        parser.error("Write generated landing data to a local folder outside Git.")
    print(f"{write_landings(args.rom, args.output)} Starflight landings")


if __name__ == "__main__":
    main()
