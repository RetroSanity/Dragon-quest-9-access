"""Shared parsers for the local Access map bake tools."""

from collections import defaultdict
from pathlib import PurePosixPath
import re
from struct import unpack_from


MAIN_MESH = re.compile(r"[A-Z][0-9]{2}A[0-9]{4}")


def scene_code(code):
    # The root cabin registration omits the scene suffix. Its archive
    # uses M0100, except for the tree in the lake (H07).
    if re.fullmatch(r"H\d\d", code) and code != "H07":
        return code + "M0100"
    # The 23 special guest registrations share one physical inn scene.
    if re.fullmatch(r"R05M01[a-v]?", code):
        return "R05M0100"
    return code + ("M0000" if len(code) == 3 else "00" if len(code) == 6 else "")


def registered_scene(locator):
    path = PurePosixPath(locator)
    name, archive = path.stem, path.parent.stem
    if archive == "S07M07" and name == "S07M0000":
        return scene_code(archive)
    if archive == "H07" and name == "H07M0100":
        return scene_code(archive)
    if archive == "R05M01" and name == "R01M1100":
        return scene_code(archive)
    if (archive, name) in (("O00b", "O00b"), ("O00", "O00")):
        return scene_code("O00")
    if name in {"F38M00000", "F44M00000"} and archive == name[:3]:
        return name[:-1]
    return name


def read_bake(bake):
    if bake[:4] != b"DQ9N":
        raise ValueError("Expected a DQ9N collision bake")
    count, = unpack_from("<I", bake, 4)
    shipped = {}
    for i in range(count):
        name, offset, triangles, shift = unpack_from("<8sIHH", bake, 8 + 16 * i)
        shipped[name.decode("ascii")] = shift, triangles, bake[offset:offset + triangles * 24]

    return shipped


def read_overrides(data):
    if data[:4] != b"DQ9C":
        raise ValueError("Expected a DQ9C component bake")
    count, = unpack_from("<I", data, 4)
    rooms = {}
    for slot in range(count):
        name, offset, length = unpack_from("<8sII", data, 8 + 16 * slot)
        if length & 0x80000000:
            continue
        parts = []
        end = offset + length
        while offset < end:
            shift, triangles = unpack_from("<HH", data, offset)
            offset += 4
            parts.append((shift, triangles, data[offset:offset + triangles * 24]))
            offset += triangles * 24
        if offset != end:
            raise ValueError("Invalid room component length")
        rooms[name.decode("ascii")] = tuple(parts)
    return rooms


def qualified_meshes(archive, index, shipped):
    """Check named root resource bytes independently of their scene placements."""
    selected = defaultdict(set)
    for locator, scene in index["scenes"].items():
        name = registered_scene(locator)
        meshes = {resource["collision"] for resource in scene["resources"].values()
                  if "collision" in resource and MAIN_MESH.fullmatch(resource["stem"])}
        # A scene with several base meshes requires assembly before the
        # existing single-mesh route can be evaluated reliably.
        if len(meshes) != 1:
            continue
        mesh, = meshes
        stem = PurePosixPath(mesh).stem
        selected[name].add(stem)
        proof = index["meshes"][mesh]
        expected = (proof["shift"], proof["triangles"], archive.read(f"collision/{mesh}.bin"))
        if expected != shipped.get(stem):
            selected[name].add(None)

    result = {}
    for scene, names in selected.items():
        if len(names) == 1 and None not in names:
            result[scene], = names
    return result
