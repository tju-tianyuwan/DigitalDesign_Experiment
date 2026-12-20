# 实验三 · LoongArch32 Lite 指令集仿真器

TEMU 在 Linux 上模拟 32 位 LoongArch 程序的执行过程。C/C++ 后端实现 17 条指令、32 个通用寄存器和小端访存。控制台和 Python 图形界面共用同一个后端，可单步执行、查看寄存器与内存、计算表达式、设置监视点，并输出 Golden Trace 供后续 CPU 实验比对。

[环境准备](#环境准备) · [编译与启动](#编译与启动) · [调试示例](#调试示例) · [测试与验证](#测试与验证) · [指令与源码](#指令与源码) · [输出与清理](#输出与清理)

## 环境准备

在 Ubuntu 或 Debian 上可用以下命令安装宿主机依赖。图形界面需要桌面环境和 Tkinter。

```bash
sudo apt install build-essential libreadline-dev python3 python3-tk
```

仅编译 TEMU 并运行 17 条指令的集成测试时，可以跳过交叉工具链，直接看[测试与验证](#测试与验证)。

编译 `.S` 汇编程序需要课程提供的 **LoongArch32 交叉工具链**。从智慧树课程资源的「实验工具 → MIPS32/LA32 编译环境」获取 LA32 版本。在存放 `.tar.gz` 的目录中执行以下命令。

```bash
mkdir -p "$HOME/loongarch-tools"
tar -xzf loongarch32r-linux-gnusf-2022-05-20-x86.tar.gz -C "$HOME/loongarch-tools"
export PATH="$HOME/loongarch-tools/loongarch32r-linux-gnusf-2022-05-20/bin:$PATH"
loongarch32r-linux-gnusf-gcc --version
loongarch32r-linux-gnusf-ld --version
```

本项目用课程版 GCC 8.3.0 验证过。要让新终端也能找到工具链，将上面的 `export PATH=...` 一行加入 `~/.bashrc` 即可。已经配置过的机器只需检查版本。

## 编译与启动

**从仓库根目录进入 `TEMU/`**。后续命令都在此目录或下述临时工作目录内执行。

```bash
cd TEMU
```

> **仓库位于 VFAT 移动盘时**，如果执行 `./convert` 或 `./build/temu` 提示 `Permission denied`，请先运行下面这段命令。它把构建所需文件复制到临时目录，编译产物和日志都留在那里。普通 Linux 文件系统可直接跳到下一段。

```bash
run=$(mktemp -d /tmp/temu.XXXXXXXX)
cp -r Makefile gui loongarch_sc temu tests tools "$run/"
cd "$run"
```

临时目录是源码快照。修改仓库中的代码后，需要从仓库的 `TEMU/` 重新复制。可用 `pwd` 查看当前工作目录。

### 运行图形界面

```bash
make -j4
make -B -C loongarch_sc USER_PROGRAM=logic
python3 gui/temu_gui.py logic
```

第一条命令编译仿真器，第二条将 [logic.S](loongarch_sc/src/logic.S) 编译成 `inst.bin` 和 `data.bin`，第三条启动图形界面。再次运行同一程序时，只需执行最后一条。

1. 点击 **单步 si 1**。左侧寄存器表中 `a0` 应为 `0x80400000`，`$pc` 应为 `0x80000004`。
2. 在监视点表达式框填入 `$a1`，点击 **添加 w**，再点击 **继续 c**。第二条指令写入 `0x80400100` 时，仿真器暂停并显示新旧值。
3. 按监视点编号点击 **删除 d**，再点 **继续 c**。运行输出应出现 `HIT GOOD TRAP`，结束指令地址为 `0x80000010`。点击 **重启/加载** 可从头运行。

### 运行控制台

生成镜像后，在同一目录执行以下命令。控制台和 GUI 会写入同名日志，建议一次只启动一个实例。

```bash
make run USER_PROGRAM=logic
```

## 调试示例

在刚启动的 `(temu)` 提示符下逐行输入下列命令。首次创建的监视点编号为 0，其他情况下以 `info w` 显示的编号为准。

```text
si
info r
p $pc + 4
x 2 $pc
w $a1
info w
c
d 0
c
q
```

| 命令                           | 作用和示例结果                                                 |
| ------------------------------ | -------------------------------------------------------------- |
| `help`、`help x`           | 列出全部命令或查询单条命令                                     |
| `si [N]`、`info r`         | 默认执行 1 条，也可指定条数。用 `info r` 查看通用寄存器和 PC |
| `p $pc + 4`                  | 单步后求值，结果为 `0x80000008`                              |
| `x 2 $pc`                    | 从当前 PC 开始读取两个 4 字节的字，地址相差 4                  |
| `w $a1`、`info w`、`d 0` | 监视表达式的值、查看监视点列表、删除编号 0 的监视点            |
| `c`、`q`                   | 继续执行到监视点触发或程序结束，使用 `q` 退出控制台          |

## 测试与验证

### 17 条指令的集成测试

从 `TEMU/` 或临时工作目录执行。测试自行生成镜像并在独立临时目录运行，不会覆盖当前调试程序和日志。

```bash
make -j4
python3 tests/dispatch_integration.py
```

[集成测试](tests/dispatch_integration.py) 会核对寄存器、分支路径、字和字节访存、`ld.b` 符号扩展、零寄存器保护与 Golden Trace。通过时输出以下消息。

```text
All 17 instruction dispatch, register, memory, branch, and trace checks passed.
```

### 切换汇编程序

**切换程序时要重新生成镜像。** TEMU 始终读取运行目录里的 `inst.bin` 和 `data.bin`。只改 GUI 里的程序名或 `make run` 的参数，不会重新编译汇编文件。

```bash
program=instr_b
make -B -C loongarch_sc USER_PROGRAM="$program"
python3 gui/temu_gui.py "$program"
```

控制台可将最后一行换成 `make run USER_PROGRAM="$program"`。程序运行结束后检查下表中的值。到达结束指令只能说明程序跑到了末尾，还要核对寄存器或运行集成测试。

| 程序                                 | 主要检查点                                           | 结束指令地址   |
| ------------------------------------ | ---------------------------------------------------- | -------------- |
| [logic](loongarch_sc/src/logic.S)     | 基本执行流程，`$s0 = 0x804001ff`                   | `0x80000010` |
| [instr_a](loongarch_sc/src/instr_a.S) | 立即数边界、加法和 PC 相对寻址，`$s3 = 0x80001030` | `0x80000038` |
| [instr_b](loongarch_sc/src/instr_b.S) | 逻辑运算和写零寄存器，`$t2 = 0x12345543`           | `0x80000064` |

### 模块测试

```bash
# 表达式求值，包括括号、优先级、寄存器、非法输入和除零
mkdir -p build
gcc -std=gnu11 -Itemu/include -Itemu/include/cpu -Itemu/include/memory \
    -Itemu/include/monitor temu/src/monitor/expr.c tools/expr_test.c -o build/expr_test
./build/expr_test

# 控制台命令解析及五个汇编用例，需要交叉工具链
python3 tests/member_c/test.py
```

表达式测试应显示 `ALL PASS: 0 failed`。第二组测试应显示 `UI checks passed` 及五条指令各自的 `passed`。它使用独立测试框架检查控制台和指令函数，完整仿真器的指令分派由上面的集成测试验证。

## 指令与源码

实验三采用 Level 2 的 LoongArch32 Lite 子集，共 14 条必做指令和 3 条选定指令。下表按当前构建实际调用的文件列出实现位置。

| 类别                   | 指令                                   | 实现文件                                     |
| ---------------------- | -------------------------------------- | -------------------------------------------- |
| 算术与 PC 相对寻址     | `addi.w`、`add.w`、`pcaddu12i`   | [instr_a.c](temu/src/cpu/instr_a.c)           |
| 高位立即数与逻辑运算   | `lu12i.w`、`or`、`ori`           | [exec.cpp](temu/src/cpu/exec.cpp)             |
| 逻辑运算               | `andi`、`xor`                      | [instr_b.c](temu/src/cpu/instr_b.c)           |
| 条件分支               | `beq`、`bne`                       | [instr_c.c](temu/src/cpu/instr_c.c)           |
| 访存                   | `st.w`、`ld.w`、`st.b`、`ld.b` | [load-store.cpp](temu/src/cpu/load-store.cpp) |
| 选定的比较、移位与分支 | `slti`、`sll.w`、`bgeu`          | [instr_c.c](temu/src/cpu/instr_c.c)           |

[Makefile](Makefile) 在正式构建中选用 `monitor.cpp`、`cpu-exec.cpp` 和 `exec.cpp`，排除同名的旧版 `.c` 文件。修改执行流程时请从以下入口查找。

| 功能                       | 源码入口                                                                                                                           |
| -------------------------- | ---------------------------------------------------------------------------------------------------------------------------------- |
| 镜像加载、复位与执行循环   | [monitor.cpp](temu/src/monitor/monitor.cpp)、[cpu-exec.cpp](temu/src/monitor/cpu-exec.cpp)                                           |
| 译码分派、寄存器写回与记录 | [exec.cpp](temu/src/cpu/exec.cpp)、[reg-write.cpp](temu/src/cpu/reg-write.cpp)、[golden-trace.cpp](temu/src/monitor/golden-trace.cpp) |
| 控制台、表达式与监视点     | [ui.c](temu/src/monitor/ui.c)、[expr.c](temu/src/monitor/expr.c)、[watchpoint.c](temu/src/monitor/watchpoint.c)                       |
| 图形界面                   | [temu_gui.py](gui/temu_gui.py) 通过标准输入和输出与 TEMU 交互                                                                       |

## 输出与清理

[链接脚本](loongarch_sc/default.ld) 将指令段放在 `0x80000000`，数据段放在 `0x80010000`。复位时 PC 指向指令段起始地址。加载器为每段预留 64 KiB。`logic.S` 没有初始化数据，因此 `data.bin` 可以是空文件，但加载时仍须存在。

- `log.txt` 保存执行日志。单步反汇编显示物理地址，首条指令地址为 `00000000`。
- `golden_trace.txt` 每行依次记录虚拟 PC、目标寄存器编号和写回值。PC 和写回值均为 8 位十六进制数。分支、存储、写入零寄存器和结束指令不会产生写回记录。

完整运行 `logic` 后，`golden_trace.txt` 应有以下四行。

```text
80000000 r4 80400000
80000004 r5 80400100
80000008 r12 000000ff
8000000c r23 804001ff
```

每次启动后端或在 GUI 中重启都会覆盖这两个日志文件。需要与 CPU 比对时，请先另存 Golden Trace。

`make clean-temu` 清理仿真器构建目录。`make clean` 还会清理汇编构建目录、运行目录下的 `.bin` 文件和 `log.txt`，保留 `golden_trace.txt`。重新运行前按上面的步骤构建所需文件。

构建产物、镜像和运行日志由 [.gitignore](.gitignore) 忽略。交叉工具链放在仓库外。提交前可用 `git status --short` 核对变更。
