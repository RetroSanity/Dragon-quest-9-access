from pathlib import Path
import argparse
import json
import re


def install(output, regions):
    """Add Access-owned observer calls to locally generated translation units."""
    if regions != "YDQE":
        return
    tools = Path(__file__).resolve().parent
    manifest_paths = sorted((tools / "dq9-observers").glob("*.json"))
    units = {}
    for manifest in manifest_paths:
        specification = json.loads(manifest.read_text(encoding="utf-8"))
        for unit, changes in specification.items():
            if not re.fullmatch(r"(ov\d{3}|main)_\d{2}\.c", unit):
                raise ValueError(f"Unexpected translation unit: {unit}")
            units.setdefault(unit, []).extend(changes)
    staged = {}
    for unit, changes in units.items():
        path = output / unit
        code = path.read_bytes()
        prefix = b"/* DQ9 Access observer declarations */\n"
        if code.startswith(prefix):
            continue
        declarations = dict((change["function"], change["parameters"]) for change in changes)
        header = "".join(f"void {name}({params});\n" for name, params in declarations.items())
        for change in changes:
            anchor = change["address"]
            if not re.fullmatch(r"02[0-9a-f]{6}", anchor):
                raise ValueError(f"Unexpected observer address: {anchor}")
            pattern = rb"(?m)^(    /\* " + anchor.encode() + rb" [^\r\n]+)(?=\r?$)"
            call = ("    " + change["call"] + "\n").encode("ascii")
            code, count = re.subn(pattern, lambda match: (match[0] + b"\n" + call.rstrip(b"\n"))
                                  if change.get("after") else (call + match[0]), code)
            if count != 1:
                raise ValueError(f"{unit}: expected one observer site at {anchor}, found {count}")
        includes = re.search(rb"(?m)^#include [^\r\n]+", code)
        if includes is None:
            raise ValueError(f"{unit}: missing generated includes")
        # The generated header supplies the integer types used by the observer ABI.
        staged[path] = prefix + b"#include <stdint.h>\n" + header.encode() + code
    for path, content in staged.items():
        path.write_bytes(content)


if __name__ == "__main__":
    cli = argparse.ArgumentParser(description=__doc__)
    cli.add_argument("generated", type=Path)
    cli.add_argument("game_code")
    arguments = cli.parse_args()
    install(arguments.generated, arguments.game_code)
