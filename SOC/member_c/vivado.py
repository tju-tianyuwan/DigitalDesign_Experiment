"""Stage a standalone Vivado run without modifying the shared XPR files."""
import argparse
import os
from pathlib import Path
import shutil
import subprocess
import tempfile

from images import convert

HERE = Path(__file__).resolve().parent
ROOT = HERE.parents[1]
SOC = ROOT / "SOC/Loongarch32_Lite_FullSyS.srcs/sources_1/new"
MCPU = ROOT / "CPU/Mcpu/Loongarch32_Lite.srcs/sources_1"
WRAPPER = "Loongarch32_Lite_FullSyS.sv"
BUS = ["BaudTickGen.sv", "async_receiver.sv", "async_transmitter.sv", "soc_bus.sv"]
BOARD = ["x7seg.sv", WRAPPER, "top.v"]


def tool(name, *args):
    binary = name + (".bat" if os.name == "nt" else "")
    if options.bin:
        binary = str(options.bin.resolve() / binary)
    print("Running", name, flush=True)
    with (out / (name + ".txt")).open("wb") as log:
        subprocess.run([binary, *args], cwd=out, stdout=log, stderr=subprocess.STDOUT,
                       check=True, timeout=600)


def stage(src, names):
    for name in names:
        shutil.copyfile(src / name, out / name)


def check():
    # Only the isolated board test gets the CPU bus driver.
    stage(HERE, ["tb_soc_bus.sv"])
    tool("xvlog", "-sv", *BUS, "soc_system.sv", *BOARD, "tb_soc_bus.sv")
    tool("xelab", "tb_soc_bus", "-s", "test_c", "-timescale", "1ns/1ps", "-debug", "typical")
    (out / "wave.tcl").write_text(
        "log_wave -r /tb_soc_bus/board/Loongarch32_Lite_FullSyS0/system0/bus/*\n"
        "run all\nquit\n", encoding="ascii")
    tool("xsim", "test_c", "-tclbatch", "wave.tcl")
    if "PASS: member C SoC" not in (out / "xsim.txt").read_text(errors="replace"):
        raise RuntimeError("SoC test did not finish successfully. Check xsim.txt")
    print("PASS: member C SoC", flush=True)
    (out / "synth.tcl").write_text(
        "read_verilog -sv {" + " ".join(BUS) + "}\n"
        "synth_design -top soc_bus -mode out_of_context -part xc7z020clg400-1\n"
        "report_utilization -file util.rpt\n", encoding="ascii")
    tool("vivado", "-mode", "batch", "-source", "synth.tcl")
    if not (out / "util.rpt").exists():
        raise RuntimeError("Missing synthesis report")
    print("PASS: soc_bus synthesis")


def project():
    # Project snapshots for combined testing once A/B expose the MEM ports.
    cpu = MCPU / "new"
    for file in cpu.iterdir():
        if file.suffix in (".sv", ".v", ".svh", ".vh") and file.name not in (WRAPPER, "top.v"):
            shutil.copyfile(file, out / file.name)
    if options.mode == "mcpu":
        stage(cpu, [WRAPPER])
        stage(MCPU / "ip/clkdiv", ["clkdiv.v", "clkdiv_clk_wiz.v"])
        top = "Loongarch32_Lite_FullSyS"
    else:
        top = "top"
    (out / "project.tcl").write_text(
        "create_project c_system ./project -part xc7z020clg400-1\n"
        "add_files [glob *.sv *.v *.mem]\n"
        "set_property top " + top + " [current_fileset]\n"
        "update_compile_order -fileset sources_1\n"
        "close_project\n", encoding="ascii")
    tool("vivado", "-mode", "batch", "-source", "project.tcl")
    print(out / "project/c_system.xpr")


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("mode", choices=["check", "board", "mcpu"])
    parser.add_argument("inst", type=Path)
    parser.add_argument("data", type=Path)
    parser.add_argument("--bin", type=Path, help="Vivado bin directory if not on PATH")
    parser.add_argument("--out", type=Path, help="New directory for the run")
    options = parser.parse_args()
    if options.out:
        out = options.out.resolve()
        out.mkdir(parents=True, exist_ok=False)
    else:
        out = Path(tempfile.mkdtemp(prefix="soc4_"))
    print("Run directory:", out, flush=True)
    convert(options.inst, options.data, out)
    stage(SOC, BUS + ["soc_system.sv"])
    if options.mode != "mcpu":
        stage(SOC, BOARD)
    if options.mode == "check":
        check()
    else:
        project()
