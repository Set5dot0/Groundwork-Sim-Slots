"""Mark the cabinet shell mesh for the Paydirt-only visual rig hook."""
import argparse
import json
from pathlib import Path
import struct

MARKER = "Paydirt Cabinet Shell No Tow"


def mark(source: Path, output: Path) -> None:
    payload = source.read_bytes()
    magic, version, total, length, chunk = struct.unpack_from("<4sIII4s", payload)
    if (magic, version, total, chunk) != (b"glTF", 2, len(payload), b"JSON"):
        raise ValueError(f"{source} is not a GLB 2.0 asset")
    model = json.loads(payload[20:20 + length])
    cabinet = [node for node in model["nodes"] if node.get("name") == "SlotCabinet"]
    if len(cabinet) != 1:
        raise ValueError("Expected one Paydirt cabinet group")
    shell = [
        model["nodes"][i] for i in cabinet[0]["children"]
        if model["nodes"][i].get("name") in ("CabinetShell", MARKER)
        and "mesh" in model["nodes"][i]
    ]
    if len(shell) != 1:
        raise ValueError("Expected one named Paydirt cabinet shell mesh")
    if shell[0]["name"] == MARKER:
        output.write_bytes(payload)
        return
    shell[0]["name"] = MARKER
    data = json.dumps(model, separators=(",", ":"), ensure_ascii=False).encode()
    data += b" " * (-len(data) % 4)
    tail = payload[20 + length:]
    output.write_bytes(struct.pack("<4sIII4s", magic, version, 20 + len(data) + len(tail),
                                   len(data), chunk) + data + tail)


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("source", type=Path)
    parser.add_argument("output", type=Path)
    args = parser.parse_args()
    mark(args.source, args.output)
