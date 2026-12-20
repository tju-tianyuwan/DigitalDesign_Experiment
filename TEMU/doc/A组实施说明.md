# 实验三（LoongArch32 Lite）A 组实施说明

分工表里 A 的独立模块是**表达式求值**，指令任务按颜色划分，负责**黄色 4 条**：`addi.w`、`add.w`、`lu12i.w`、`pcaddu12i`。其中 `lu12i.w` 框架已实现，实际动手写 3 条。

## 已完成内容

| 提交 | 日期 | 内容 |
|---|---|---|
| `3fb743f` | 12/11 | 新增 `instr_a.c` / `instr_a.h`，实现 `addi.w` |
| `9c7e145` | 12/14 | `decode_3r` + `add.w` |
| `2ccd39e` | 12/17 | `decode_i20` + `pcaddu12i` |
| `d4fe544` | 12/17 | `expr.c` 完整实现 + `tools/expr_test.c` |
| 本提交 | 12/17 | 汇编用例 `instr_a.S`、本说明、`.gitignore` |

分支：`feature/a-expr-instr`。

## 一、环境基线

```bash
cd TEMU/loongarch_sc && make      # 生成 ../inst.bin、../data.bin
cd .. && make                     # 编译 temu
printf 'c\nq\n' | ./build/temu logic
```

必须看到 `temu: HIT GOOD TRAP at $pc = 0x80000010`。框架自带 `logic.S` 用的是 `lu12i.w + ori + or`，能跑通说明交叉编译器、译码表、访存、trap 全链路正常。

交叉编译器验证：`loongarch32r-linux-gnusf-gcc -v` 末行应为 `gcc version 8.3.0 (GCC)`。

## 二、表达式求值模块（占分 15）

文件 `temu/src/monitor/expr.c`，头文件框架已给 `uint32_t expr(char *, bool *)`，不用改。

实现三步：

1. **词法**：`rules[]` 补齐 15 条规则，顺序**先长后短**（`!=` 在 `!` 前，`0x..` 在 `[0-9]+` 前）。`make_token()` 里 `NOTYPE`（空格）丢弃，其余写进 `tokens[]`。
2. **递归求值**：`eval(p, q)` 四段式——`p > q` 报错；`p == q` 取数字或寄存器；`check_parentheses` 成立则剥括号；否则找 **dominant operator**（括号外、优先级最低、同级取最右），拆两半递归。
3. **错误处理**：非法 token、括号不匹配、除零、空表达式统一置 `*success = false` 返回 0，**不要 `assert(0)`**，否则 `p` 命令输错会让整个 TEMU 崩。

容易踩的点：

- `regfile[]` 命名不统一（`"ra"` 无 `$`、`"$x"` 是占位），另建 32 项标准表；`$pc` 用特殊下标 32，取 `cpu.pc`（虚拟地址）。
- 中间结果一律 `uint32_t`，减法和单目负号按无符号回绕。
- `strtoul(str, NULL, 0)` 同时吃十进制和 `0x` 十六进制。

配套单测 `tools/expr_test.c`，不依赖 B/C/D：

```bash
gcc -I temu/include -I temu/include/cpu -I temu/include/memory -I temu/include/monitor \
    temu/src/monitor/expr.c tools/expr_test.c -o expr_test && ./expr_test
```

25 条用例，覆盖优先级、嵌套括号、十六进制、寄存器、`== != && || !`、单目负号、空表达式、括号错、除零、未知寄存器，结果 `ALL PASS: 0 failed`。

## 三、3 条指令（占分 35 里自己那份）

文件 `temu/src/cpu/instr_a.c` + `temu/include/cpu/instr_a.h`。Makefile 用 `wildcard` 收 `src/cpu/*.c`，加文件不改 Makefile。

| 指令 | 格式 | opcode | 语义 | 谁实现 |
|---|---|---|---|---|
| `addi.w` | 2RI12 | `0000 0000 1010` (0x00A) | rd = rj + sext12(si12) | 自己写 |
| `add.w` | 3R | 3R 子操作码 `0x20` | rd = rj + rk | 自己写 |
| `lu12i.w` | 1RI20 | `0001 010` (0x05) | rd = si20 << 12 | **框架 `i20-type.c` 已有** |
| `pcaddu12i` | 1RI20 | `0001 110` (0x07) | rd = PC + (si20 << 12) | 自己写 |

`lu12i.w` 是框架给的示例（`logic.S` 就靠它），**不要再写一份**，否则链接报 `multiple definition of 'lu12i_w'`。要用自己的实现必须先删 `i20-type.c` 那份，那是公共文件，需 D 同意。

译码槽位（`exec.c` 分层查表）：

- `_2byte_opcode_table[16]` 索引 **10**（`/* 0x08 */` 行第三个）→ `addi_w`
- `_group1_3R` 第 **32** 项（`/* 0x20 */` 行首）→ `add_w`
- `opcode_table[64]` 索引 **7**（`/* 0x04 */` 行第四个）→ `pcaddu12i`；索引 5 原本就是 `lu12i_w`

```c
/* opcode_table[64] */
/* 0x04 */	inv, lu12i_w, inv, pcaddu12i,

/* _2byte_opcode_table[16] */
/* 0x08 */	inv, inv, addi_w, inv,

/* _group1_3R */
/* 0x20 */	add_w, inv, inv, inv,
```

另需在 `temu/include/cpu/all-instr.h` 加 `#include "instr_a.h"`。

两个实现细节：

- 写寄存器走 D 的 `reg_write(index, value)`（负责忽略 r0、记 Golden Trace）。`instr_a.c` 里有 `#ifndef HAVE_REG_WRITE` 兜底，D 的接口合入后加 `#define HAVE_REG_WRITE` 或删掉该段。
- `pcaddu12i` 用 `cpu.pc`（虚拟地址），不要用 `exec()` 传入的物理 `pc`；`cpu_exec` 是执行完统一 `+4`，此刻 `cpu.pc` 正是本条指令地址。

## 四、验证方法（三层）

**第 1 层 编码**——用真实汇编器对照，别手算：

```bash
loongarch32r-linux-gnusf-gcc -nostdinc -nostdlib -fno-builtin -mabi=ilp32s -Iinclude -c src/instr_a.S -o /tmp/a.o
loongarch32r-linux-gnusf-objdump -d /tmp/a.o
```

`addi.w $r15,$r0,100` 应为 `0281900f`（`instr>>22 == 0x00A`、`si12 == 0x64`、`rj == 0`、`rd == 15`）；
`add.w $r20,$r15,$r16` 应为 `001041f4`（`(instr>>15)&0x7f == 32`）；
`pcaddu12i $r25,0` 应为 `1c000019`。

**第 2 层 数值**——`log.txt` 看指令流，寄存器真值靠临时插桩（跑完必须还原）：

```c
if (getenv("A_DEBUG")) fprintf(stderr, "[dbg] r%u <- 0x%08x\n", op_dest->reg, reg_w(op_dest->reg));
```

实测结果：`addi.w` 五条 (100 / -100 / +2047 / -1 / -2048) 分别为 `0x64 / 0xffffff9c / 0x863 / 0x63 / 0xfffff800`；`add.w` 三条为 `0x0 / 0xc8 / 0xffffff38`；`pcaddu12i` 三条为 `0x80000004 / 0x80001008 / 0x7ffff00c`；写 `$zero` 全部保持 0。

**第 3 层 回归**——`./build/temu logic` 仍须 `HIT GOOD TRAP at 0x80000010`，确认没改坏公共译码表。

注意原始框架只实现 `help`/`c`/`q`，`si`、`info r`、`x` 还是 Unknown command（属 C 的任务）。

## 五、接口对齐

- 给 **B**：`expr()` 能吃 `$t0`、十六进制、逻辑运算，做监视点直接调。
- 给 **C**：`p EXPR` 用 `expr()`；`x N EXPR` 把结果当地址，记得 `addr & 0x7fffffff` 再喂 `mem_read`；错误提示由 C 负责，`expr` 失败只返回 `success=false`。
- 给 **D**：上面的注册信息 + `instr_a.h`。另外 `3r-type.c` 里 `op_src2->imm = (instr >> 10) & 0x1F;` 靠 union 才碰巧能跑，建议改成 `->reg`。
- 全员：访存地址统一 `vaddr & 0x7fffffff`；PC 相对运算用虚拟 PC；分支指令写 `cpu.pc = target - 4`。

**注意**：D 的 `feature/temu-stage3-d-module` 把 `exec.c` 换成了 `exec.cpp`（if/switch 硬编码分派，不再查表）。合并时 `instr_a.c` 能编过但不会被调用，需要他在 `exec.cpp` 里补两个分支：`addi.w` 判 `(instr>>22) == 0x00A`，`add.w` 判 `(instr>>15)&0x7f == 0x20`，`pcaddu12i` 判 `(instr>>25) == 0x07`。该分支另有 `common.h` 里 `typedef uint8_t bool;` 与 C++ 冲突（`redeclaration of C++ built-in type 'bool'`），需先修。

## 六、git 规范

- 远程仓库全课程共用，不要另起仓库；在自己的 `feature/*` 分支开发。
- 至少每 3 天推一次：`git commit -m "..."` → `git push`。
- 关键节点打 tag：`git tag -a v0.2-expr-done -m "表达式求值完成，含单测" && git push origin v0.2-expr-done`。
- 节奏：`v0.1` 基线跑通 → `v0.2` expr 完成 → `v0.3` 三条指令 + 汇编用例 → 最后由 D 合并出 `v1.0`。
