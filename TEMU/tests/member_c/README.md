# 成员 C 的测试与接入说明

在 Linux 下配置好 GCC、readline 开发包、Python 3 和课程提供的 LA32 交叉工具链后，从 TEMU 目录运行 `python3 tests/member_c/test.py`。默认工具前缀为 `loongarch32r-linux-gnusf-`，也可用环境变量 `CROSS_COMPILE` 指定含路径的前缀。

测试使用工程的 ui.c、instr_c.c、reg.c 和 cpu-exec.c。harness.c 只参与独立测试，模拟表达式、监视点、内存、分派及写回接口。测试脚本在临时目录中汇编、链接并运行每个用例，核对到达结束指令时的寄存器。不要把 harness.c 加入正式构建。

| 用例 | 覆盖场景 | 预期 a0、a1、a2、a3（十六进制） |
| --- | --- | --- |
| slti.S | 负数、立即数上下界、相等、写零寄存器 | 1、0、1、0，r0 仍为 0 |
| sll_w.S | 移位量 31、32、33 和高位溢出 | 80000000、1、2、0 |
| beq.S | 不等顺序执行，相等跳转 | 1、0、0、0 |
| bne.S | 相等顺序执行，不等前跳和回跳 | 1、0、0、0 |
| bgeu.S | 最高位为 1 的无符号数、相等、不成立 | 1、0、0、0 |

## D 接入时需要登记的函数

在公共指令头中用 `make_helper(函数名);` 声明，按下表替换 exec.c 对应的 inv 项。

| 指令 | 函数名 | 分派表 | 下标 |
| --- | --- | --- | --- |
| beq | beq | opcode_table | 0x16 |
| bne | bne | opcode_table | 0x17 |
| bgeu | bgeu | opcode_table | 0x1b |
| slti | slti | _2byte_opcode_table | 0x08 |
| sll.w | sll_w | _group1_3R 的 make_group 参数 | 0x2e |

当前 cpu_exec 在 exec 返回后统一执行 `cpu.pc += 4`。分支成立时 helper 将虚拟 PC 设为目标地址减 4，否则保持不变。若更改执行循环，需同步调整 instr_c.c 的 branch。slti 和 sll.w 依赖 D 提供 `void reg_write(uint32_t index, uint32_t value)`，注册前应先接入该接口。

## 合并后的检查

启动框架可以独立链接。B 的 wp_add、wp_delete、wp_print 和 D 的 reg_write 暂用弱引用。未接入 B 时监视点命令提示不可用。原始 expr.c 仍有 panic 占位逻辑，接入 A 后再在正式程序中验证 p、x。独立测试通过后，仍需在合并版本中检查以下行为。

- 用 `si` 和 `info r` 核对 PC，再用 `p $pc + 4`、`x 2 $pc` 检查表达式和地址映射。
- 用 `w $pc`、`info w`、`c` 检查暂停，用 `d N` 删除实际返回的编号。
- 跑五个汇编用例，按表核对寄存器。确认分支和写 r0 不产生 Trace 写回记录。
