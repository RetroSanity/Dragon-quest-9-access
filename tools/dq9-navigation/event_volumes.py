"""Export numeric event volume metadata from a qualified local Access script.

The source is read as data and never executed. A room is exported when at least one
row has measured height bounds. Keep both the qualified input and output outside Git.
"""
import argparse
from pathlib import Path
import re


NUMBER = re.compile(r"-?(?:0x[0-9a-fA-F]+|\d+(?:\.\d*)?|\.\d+)")


def volumes(source):
    table = re.search(r"(?ms)^EVENT_SPOTS = \{\s*(.*?)^\}", source)
    if not table:
        raise ValueError("The supplied local script does not contain an event table.")
    body = re.sub(r"--[^\r\n]*", "", table.group(1))
    for room, groups in re.findall(r"\[(\d+)\]\s*=\s*\{((?:[\s,]*\{[^{}]*\})+)[\s,]*\}", body):
        rows = []
        qualified = False
        for group in re.findall(r"\{([^{}]*)\}", groups):
            fields = []
            for token in group.strip().rstrip(",").split(","):
                token = token.strip()
                explicit = re.fullmatch(r"\[(\d+)\]\s*=\s*(.*)", token)
                if explicit:
                    index = int(explicit[1])
                    if not len(fields) < index <= 16:
                        raise ValueError(f"Unexpected event column in room {room}.")
                    fields.extend(["nil"] * (index - 1 - len(fields)))
                    token = explicit[2]
                fields.append(token)
            if not 9 <= len(fields) <= 16 or any(
                field not in {"nil", "true", "false"} and not NUMBER.fullmatch(field) for field in fields
            ):
                raise ValueError(f"Invalid numeric event row for room {room}.")
            if len(fields) >= 11 and all(NUMBER.fullmatch(field) for field in fields[:11]):
                qualified = True
            values = {"nil": "-", "true": "T", "false": "F"}
            rows.append(room + " " + " ".join(values.get(value, value) for value in fields))
        if qualified:
            yield from rows


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("qualified_script", type=Path)
    parser.add_argument("output", type=Path)
    args = parser.parse_args()
    if any((parent / ".git").exists() for parent in args.output.resolve().parents):
        parser.error("Keep generated event metadata outside Git.")
    rows = list(volumes(args.qualified_script.read_text(encoding="utf-8", errors="replace")))
    if not rows:
        parser.error("No fully qualified room event volumes were found.")
    with args.output.open("x", encoding="ascii", newline="\n") as stream:
        stream.write("\n".join(rows) + "\n")
    print(f"Exported {len(rows)} local event volumes.")


if __name__ == "__main__":
    main()
