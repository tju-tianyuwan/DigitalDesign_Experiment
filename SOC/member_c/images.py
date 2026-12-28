"""Convert TEMU COE files into readmemh images for soc_bus."""
import argparse
from pathlib import Path
import re


def words(path):
    header, sep, data = Path(path).read_text(encoding="utf-8-sig").lower().partition(
        "memory_initialization_vector")
    if not sep or not re.search(r"memory_initialization_radix\s*=\s*16\s*;", header):
        raise ValueError(f"Expected radix 16 COE: {path}")
    data = data.strip()
    if not data.startswith("="):
        raise ValueError(f"Missing vector assignment: {path}")
    result = data[1:].rstrip(";").replace(",", " ").split()
    if len(result) > 16384 or any(not re.fullmatch("[0-9a-f]{8}", x) for x in result):
        raise ValueError(f"Expected at most 16384 four-byte words: {path}")
    return result + ["00000000"] * (16384 - len(result))


def convert(inst, data, output):
    code, ram = words(inst), words(data)
    output.mkdir(parents=True, exist_ok=True)
    (output / "inst.mem").write_text("\n".join(code) + "\n", encoding="ascii")
    for n in range(4):
        lines = (word[n*2:n*2+2] for word in ram)
        (output / f"data{n}.mem").write_text("\n".join(lines) + "\n", encoding="ascii")


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("inst")
    parser.add_argument("data")
    parser.add_argument("output", type=Path)
    args = parser.parse_args()
    convert(args.inst, args.data, args.output)
