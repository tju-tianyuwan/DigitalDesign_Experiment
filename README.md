# 数字系统设计实验 · LoongArch32 Lite

本仓库包含指令集仿真器、处理器核心和片上系统工程。

| 目录 | 内容 |
| --- | --- |
| [TEMU/](TEMU/) | 实验三的指令集仿真器、汇编示例与自动化测试 |
| [CPU/](CPU/) | LoongArch32 Lite 单周期与流水线处理器框架 |
| [SOC/](SOC/) | 基于 LoongArch32 Lite 处理器的 SoC 工程 |

## 实验三 · TEMU 指令集仿真器

TEMU 用 C/C++ 模拟 LoongArch32 Lite 程序的执行，支持 32 个通用寄存器、小端访存和 **17 条指令**，包括 14 条必做指令和本组选定的 `slti`、`sll.w`、`bgeu`。

- **控制台和 Python 图形界面**均支持单步执行、查看寄存器与内存、表达式求值和监视点。监视的表达式值发生变化时，程序会暂停。
- **Golden Trace** 将指令地址、目标寄存器和写回值记录到 `golden_trace.txt`，供后续 CPU 实验比对。

### 快速验证

在 Linux 上安装 GCC、G++、Make、Readline 开发包和 Python 3 后，从仓库根目录执行以下命令。集成测试会自行生成镜像，无需交叉编译器。

```bash
cd TEMU
make -j4
python3 tests/dispatch_integration.py
```

配置好 LoongArch32 交叉工具链和 Tkinter 后，可在同一目录启动图形界面。点击 **继续 c**，示例程序应在 `0x80000010` 输出 `HIT GOOD TRAP`。

```bash
make -B -C loongarch_sc USER_PROGRAM=logic
python3 gui/temu_gui.py logic
```

**[查看实验三完整指南](TEMU/README.md)** · [环境配置](TEMU/README.md#环境准备) · [移动盘运行与控制台启动](TEMU/README.md#编译与启动) · [指令与源码对照](TEMU/README.md#指令与源码)
