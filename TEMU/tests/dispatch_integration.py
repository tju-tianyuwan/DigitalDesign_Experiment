#!/usr/bin/env python3
"""Exercise all 17 stage-three instructions through the real TEMU front end."""

from pathlib import Path
import re
import shutil
import struct
import subprocess
import sys
from tempfile import TemporaryDirectory


TEMU_ROOT = Path(__file__).resolve().parents[1]
DEFAULT_SIMULATOR = TEMU_ROOT / "build" / "temu"


def i12(opcode, rd, rj, immediate):
    return (opcode << 22) | ((immediate & 0xFFF) << 10) | (rj << 5) | rd


def i20(primary, rd, immediate):
    return (primary << 26) | ((immediate & 0xFFFFF) << 5) | rd


def r17(opcode, rd, rj, rk):
    return (opcode << 15) | (rk << 10) | (rj << 5) | rd


def branch(primary, rd, rj, offset):
    return (primary << 26) | ((offset & 0xFFFF) << 10) | (rj << 5) | rd


def main():
    simulator = Path(sys.argv[1]).resolve() if len(sys.argv) > 1 else DEFAULT_SIMULATOR
    if not simulator.is_file():
        raise SystemExit(f"TEMU executable not found: {simulator}")

    # Register numbers follow TEMU's LoongArch regfile table.
    t0, t1, t2, t3, t4, t5, t6, t7, t8, x = range(12, 22)
    s0, s1, s2, s3, s4, s5, s6, s7 = range(23, 31)

    words = [
        i20(0x05, t0, 0x12345),               # lu12i.w
        i12(0x00E, t1, t0, 0xFFF),            # ori
        i12(0x00D, t2, t1, 0xABC),            # andi
        i12(0x00A, t3, 0, -1),                # addi.w with signed si12
        r17(0x20, t4, t2, t3),                # add.w
        r17(0x2B, t5, t1, t0),                # xor $t5, $t1, $t0 (0x0015b1b1)
        r17(0x2A, t6, t2, t5),                # or
        i12(0x008, t7, t3, 0),                # slti
        r17(0x2E, t8, t2, t7),                # sll.w
        i20(0x07, s0, 0),                     # pcaddu12i
        i20(0x05, x, 0x10),                   # data base 0x10000
        i12(0x00A, 0, 0, 123),                # write to r0 is ignored
        i12(0x0A6, t1, x, 0),                 # st.w
        i12(0x0A2, s1, x, 0),                 # ld.w
        i12(0x0A4, t2, x, 0),                 # st.b
        i12(0x0A0, s2, x, 0),                 # ld.b sign extension
        branch(0x16, 0, t7, 2),               # beq not taken
        i12(0x00A, s3, 0, 99),                # executes after not-taken beq
        branch(0x16, t7, t7, 2),              # beq taken
        i12(0x00A, s4, 0, 99),                # skipped
        branch(0x17, t7, 0, 2),               # bne taken
        i12(0x00A, s5, 0, 99),                # skipped
        branch(0x1B, t7, 0, 2),               # bgeu not taken
        i12(0x00A, s6, 0, 88),                # executes after not-taken bgeu
        branch(0x1B, 0, t7, 2),               # bgeu taken
        i12(0x00A, s7, 0, 99),                # skipped
        0x80000000,                            # HIT_GOOD_TRAP
    ]

    expected_regs = {
        "$zero": 0,
        "$t0": 0x12345000,
        "$t1": 0x12345FFF,
        "$t2": 0x00000ABC,
        "$t3": 0xFFFFFFFF,
        "$t4": 0x00000ABB,
        "$t5": 0x00000FFF,
        "$t6": 0x00000FFF,
        "$t7": 1,
        "$t8": 0x00001578,
        "$x": 0x00010000,
        "$s0": 0x80000024,
        "$s1": 0x12345FFF,
        "$s2": 0xFFFFFFBC,
        "$s3": 99,
        "$s4": 0,
        "$s5": 0,
        "$s6": 88,
        "$s7": 0,
    }

    with TemporaryDirectory(prefix="temu-dispatch-") as directory:
        work = Path(directory)
        runnable_simulator = work / "temu"
        shutil.copyfile(simulator, runnable_simulator)
        runnable_simulator.chmod(0o755)
        (work / "inst.bin").write_bytes(struct.pack("<" + "I" * len(words), *words))
        (work / "data.bin").write_bytes(bytes(4))
        run = subprocess.run(
            [str(runnable_simulator), "dispatch-integration"],
            cwd=work,
            input="c\ninfo r\nx 1 0x80010000\nq\n",
            text=True,
            capture_output=True,
            timeout=20,
            check=True,
        )

        registers = {
            name: int(value, 16)
            for name, value in re.findall(r"^(\S+)\s+0x([0-9a-fA-F]{8})", run.stdout, re.MULTILINE)
        }
        for name, expected in expected_regs.items():
            actual = registers.get(name)
            assert actual == expected, f"{name}: expected 0x{expected:08x}, got {actual!r}"

        assert "0x80010000: 0x12345fbc" in run.stdout, run.stdout
        assert "HIT GOOD TRAP" in run.stdout, run.stdout

        trace = (work / "golden_trace.txt").read_text().splitlines()
        actual_trace = [
            (int(fields[0], 16) - 0x80000000, int(fields[1][1:]), int(fields[2], 16))
            for fields in (line.split() for line in trace)
        ]
        expected_trace = [
            (0, 12, 0x12345000),
            (4, 13, 0x12345FFF),
            (8, 14, 0x00000ABC),
            (12, 15, 0xFFFFFFFF),
            (16, 16, 0x00000ABB),
            (20, 17, 0x00000FFF),
            (24, 18, 0x00000FFF),
            (28, 19, 1),
            (32, 20, 0x00001578),
            (36, 23, 0x80000024),
            (40, 21, 0x00010000),
            (52, 24, 0x12345FFF),
            (60, 25, 0xFFFFFFBC),
            (68, 26, 99),
            (92, 29, 88),
        ]
        assert actual_trace == expected_trace, (actual_trace, expected_trace)

    print("All 17 instruction dispatch, register, memory, branch, and trace checks passed.")


if __name__ == "__main__":
    main()
