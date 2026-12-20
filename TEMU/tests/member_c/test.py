"""Run from any directory under Linux with GCC, readline and LA32 tools."""
import os
from pathlib import Path
import subprocess
from tempfile import TemporaryDirectory

HERE = Path(__file__).resolve().parent
ROOT = HERE.parents[1]
CROSS = os.environ.get("CROSS_COMPILE", "loongarch32r-linux-gnusf-")


def run(*args, stdin=None):
    return subprocess.run(args, cwd=ROOT, input=stdin, text=True, check=True,
                          stdout=subprocess.PIPE, timeout=15).stdout


def check_ui(exe):
    commands = [
        ("  si  \ninfo r", "0x80000004"),
        ("si 3\ninfo r", "0x8000000c"),
        ("help x", "x N EXPR"),
        ("p  $t0 + 4  ", "0x80010004 (2147549188)"),
        ("x 2 $t0 + 4", "0x80010004: 0x00010004\n0x80010008: 0x00010008"),
        ("w $t0 == 1", "Watchpoint 0 created"),
        ("info w", "watchpoint list"),
        ("d 0", "Watchpoint 0 deleted"),
        ("d 7", "No watchpoint 7"),
        ("w bad", "Cannot create watchpoint"),
        ("x 1 bad", "Invalid address expression"),
        ("p bad", "Invalid expression"),
        ("x 4294967295 $t0 + 4", "Memory range out of bounds"),
        ("unknown", "Unknown command"),
    ]
    for cmd in ("si 0", "si -1", "si 4294967296", "si 1 2", "info", "info z",
                "p", "x", "x 1", "x 0 1", "x 2z 1", "w", "d", "d -1", "d 1x"):
        commands.append((cmd, "Usage: " + cmd.split()[0]))
    for cmd, expected in commands:
        out = run(exe, stdin=cmd + "\n")
        assert expected in out, (cmd, out)
    assert "Unknown command" not in run(exe, stdin="q\nunknown\n")
    print("UI checks passed")


def check_asm(exe, tmp):
    for name in ("slti", "sll_w", "beq", "bne", "bgeu"):
        obj, elf, binary = (tmp / (name + ext) for ext in (".o", ".elf", ".bin"))
        run(CROSS + "gcc", "-mabi=ilp32s", "-Iloongarch_sc/include", "-c",
            HERE / (name + ".S"), "-o", obj)
        run(CROSS + "ld", "-T", "loongarch_sc/default.ld", obj, "-o", elf)
        run(CROSS + "objcopy", "-O", "binary", "-j", ".text", elf, binary)
        expected = {"slti": (1, 0, 1, 0), "sll_w": (0x80000000, 1, 2, 0)}
        values = expected.get(name, (1, 0, 0, 0))
        out = run(exe, binary).strip()
        assert out == "result " + " ".join(f"{x:08x}" for x in values), (name, out)
        print(name, "passed")


if __name__ == "__main__":
    with TemporaryDirectory() as directory:
        tmp = Path(directory)
        exe = tmp / "test_c"
        includes = ["-Itemu/include/" + d for d in ("", "cpu", "monitor", "memory")]
        run("gcc", "-std=gnu11", "-Wall", "-Werror", *includes, HERE / "harness.c",
            "temu/src/cpu/instr_c.c", "temu/src/cpu/reg.c",
            "temu/src/monitor/ui.c", "temu/src/monitor/cpu-exec.c",
            "-lreadline", "-o", exe)
        check_ui(exe)
        check_asm(exe, tmp)
