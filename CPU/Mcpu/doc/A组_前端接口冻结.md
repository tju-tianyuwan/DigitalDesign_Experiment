# 实验四 A 组（前端与控制）接口冻结说明

对应文档：《实验四流水线处理器开发接口对齐文档》。本文是 A 侧的端口清单与时序说明，B/C/D 按此接入，不需要再读前端源码。

## 一、职责与文件边界

| 文件 | 归属 | 说明 |
|---|---|---|
| `if_stage.sv` | A | PC 更新、取指地址、分支重定向、暂停保持 |
| `ifid_reg.sv` | A | IF/ID 级间寄存器，带 valid、flush、stall |
| `id_stage.sv` | A | 17 条指令译码、立即数生成、操作数选择、分支目标 |
| `idexe_reg.sv` | A | ID/EXE 级间寄存器，带 valid、flush、全部控制位 |
| `ctrl.v` | A（新增） | 分支决策、load-use 暂停、冲刷与重定向生成 |
| `defines.v` | 公共 | 新增 `MEMW_BUS`、`MW_NONE/BYTE/WORD`；原 GBK 注释已转 UTF-8 |
| `Loongarch32_Lite.sv` | 公共 | 只改了前端连接与 `ctrl0` 例化，后端例化原样保留 |
| `sim_1/new/tb_{if_stage,id_stage,ctrl,cpu_front}.sv` | A | 模块级 + 前端回归测试 |

## 二、CPU 顶层接口

现状保留老师骨架的端口：`cpu_clk_50M`、`cpu_rst_n`、`iaddr`、`inst`、`debug_wb_pc`、`debug_wb_rf_wen`、`debug_wb_rf_wnum`、`debug_wb_rf_wdata`。

按对齐文档第二节，还需要增加数据访存端口 `daddr/dread/dwrite/dwdata/dsel/drdata`。**这组端口跨 MEM 级与 SoC，属 C 的集成范围**，A 未擅自加，避免与 B 的 MEM 级改动冲突。C 加端口时 A 侧无需改动（`exe_mem_read/exe_mem_write/exe_mem_width` 已经在 ID/EXE 接口里备好）。

## 三、IF 级时序约定（与老师骨架有一处差异，务必看）

```text
本拍：pc = P，iaddr = P，指令存储器返回 inst = I[P]
时钟沿：IF/ID 锁存 (if_pc = P, inst = I[P])，pc 更新为 P+4
```

- **`iaddr` 与本拍 `pc` 同拍**，指令存储器必须在本拍返回 `inst`。老师的骨架是 `iaddr = pc+4` 而 `if_pc = pc`，两者配对会差一条指令，A 已改为同拍。
- 若 C 用同步读的 BRAM（读数据晚一拍），需要在 IF/ID 前加一级取指寄存器，否则整条流水线错位一拍。这一点在接口冻结阶段要确认。
- 复位时 `pc = iaddr = 0x80000000`，复位期间不前进。

优先级：`复位 > pc_redirect > stall > 正常 +4`。

## 四、端口清单

### IF 级 `if_stage`

| 端口 | 方向 | 位宽 | 说明 |
|---|---|---|---|
| `pc_redirect` | in | 1 | 1：PC 取 `pc_target`（分支成立） |
| `pc_target` | in | 32 | 分支目标虚拟地址 |
| `stall` | in | 1 | 1：PC 保持 |
| `pc` | out | 32 | 当前取指 PC，与 `iaddr` 同拍 |
| `iaddr` | out | 32 | 送指令存储器 |

### IF/ID `ifid_reg`

`if_valid`（in）、`flush`（in）、`stall`（in）、`if_pc`/`inst`（in）→ `id_valid`、`id_pc`、`id_inst`（out）。
`flush` 优先于 `stall`；`flush` 时 `id_valid=0`、`id_inst=0`。

### ID 级 `id_stage`

输入：`id_valid_i`、`id_pc_i`、`id_inst_i`、`rd1`、`rd2`。

| 输出 | 位宽 | 含义 |
|---|---|---|
| `id_valid_o` | 1 | 有效指令（未知指令自动置 0，等价气泡） |
| `id_alutype_o` | 3 | NOP/ARITH/LOGIC/MOVE/SHIFT |
| `id_aluop_o` | 8 | 内部操作码，见第五节 |
| `id_src1_o` / `id_src2_o` | 32 | 已选好的两个源操作数 |
| `id_wa_o` / `id_wreg_o` | 5 / 1 | 目的寄存器与写使能 |
| `id_mem_read_o` / `id_mem_write_o` | 1 | 访存请求 |
| `id_mem_width_o` | 2 | 00 无 / 01 字节 / 10 字 |
| `id_wb_sel_o` | 1 | 1：写回取存储器数据（load） |
| `id_branch_o` / `id_beq_o` | 1 / 1 | 是否分支 / 是否 beq（区分 bne） |
| `id_branch_target_o` | 32 | 分支目标（非分支指令保持本条 PC） |
| `ra1` / `ra2` | 5 | 读寄存器堆地址（未用到时给 0） |
| `id_use_rs1_o` / `id_use_rs2_o` | 1 | 冒险检测用 |

### ID/EXE `idexe_reg`

在骨架上补齐：`valid`、`pc`、`rs1`、`rs2`、`mem_read`、`mem_write`、`mem_width`、`wb_sel`、`branch`、`beq`、`branch_target`。
`flush=1` 时写气泡：`valid=0`、`wreg=0`、`mem_read=0`、`mem_write=0`、`branch=0`。

### ctrl `ctrl.v`

输入：`id_valid`、`id_use_rs1/2`、`id_rs1/2`、`exe_valid`、`exe_mem_read`、`exe_wa`、`exe_branch`、`exe_beq`、`exe_alu_result`、`exe_branch_target`。
输出：`stall_ifid`、`flush_ifid`、`flush_idexe`、`pc_redirect`、`pc_target`。

## 五、译码对照表（17 条）

14 条必做 + 3 条自选（**slt / sltu / sll.w，待组内确认后可换**，只需改 `id_stage` 识别条件与 `defines.v` 的 aluop）。

| 指令 | ISA 操作码字段 | 内部 aluop | alutype | 写回 | 访存 |
|---|---|---|---|---|---|
| `addi.w` | `[31:22]=0x00A` | `0x19` | ARITH | 1 | - |
| `add.w` | `[31:15]=0x00020` | `0x18` | ARITH | 1 | - |
| `lu12i.w` | `[31:25]=0x0A` | `0x05` | MOVE | 1 | - |
| `pcaddu12i` | `[31:25]=0x0E` | `0x9B` | ARITH | 1 | - |
| `or` | `[31:15]=0x0002A` | `0x1A` | LOGIC | 1 | - |
| `xor` | `[31:15]=0x0002B` | `0x1E` | LOGIC | 1 | - |
| `andi` | `[31:22]=0x00D` | `0x1C` | LOGIC | 1 | - |
| `ori` | `[31:22]=0x00E` | `0x1D` | LOGIC | 1 | - |
| `slt` | `[31:15]=0x00024` | `0x26` | ARITH | 1 | - |
| `sltu` | `[31:15]=0x00025` | `0x27` | ARITH | 1 | - |
| `sll.w` | `[31:15]=0x0002E` | `0x11` | SHIFT | 1 | - |
| `ld.w` | `[31:22]=0x0A2` | `0x92` | ARITH | 1 | 读/字 |
| `ld.b` | `[31:22]=0x0A0` | `0x90` | ARITH | 1 | 读/字节 |
| `st.w` | `[31:22]=0x0A6` | `0x9A` | ARITH | 0 | 写/字 |
| `st.b` | `[31:22]=0x0A4` | `0x98` | ARITH | 0 | 写/字节 |
| `beq` | `[31:26]=0x16` | `0x1B`(SUBU) | ARITH | 0 | - |
| `bne` | `[31:26]=0x17` | `0x1B`(SUBU) | ARITH | 0 | - |

立即数规则：`addi.w`/load/store 用 si12 符号扩展；`andi`/`ori` 用 imm12 **零**扩展；`lu12i.w`/`pcaddu12i` 用 si20 左移 12。分支偏移 `offs16<<2` 符号扩展后与本条 PC 相加。`pcaddu12i` 的源操作数 1 直接取本条 PC。

## 六、冒险与冲刷规则

- **分支在 EXE 决策**：`beq` 用 ALU 减法结果是否为 0 判断，成立则 `pc_redirect=1`，同时冲刷 IF/ID 与 ID/EXE，代价 2 拍。分支不成立不冲刷。
- **load-use**：EXE 是 load、目的寄存器非 0、且被 ID 级用到时，暂停 1 拍：PC 与 IF/ID 保持，ID/EXE 写气泡，后面靠旁路补数据。
- **ALU 相关不能用暂停解决**：必须由 B 在 EXE 级做旁路（EXE/MEM 优先，其次 MEM/WB）。`exe_rs1`/`exe_rs2` 已随 ID/EXE 传出，直接拿来和写回目的寄存器比较。
- 分支成立与 load-use 同时出现时，分支优先。

## 七、给其他成员的工作项

**给 B（后端）**
1. EXE 级必须支持 `aluop` 全表；分支指令（`0x1B`）要输出 `src1 - src2` 到 `exe_wd_o`——顶层现在把它接到 `ctrl0.exe_alu_result`。
2. `lu12i.w`（`0x05`，MOVE）输出 `src2`；`pcaddu12i`（`0x9B`）输出 `src1 + src2`（src1 已是 PC）。
3. EXE 级旁路：按 `exe_rs1/exe_rs2` 与 EXE/MEM、MEM/WB 的目的寄存器比较，选择旁路数据；load 的值从 MEM/WB 段取。
4. 访存端口按 `exe_mem_read/exe_mem_write/exe_mem_width` 生成 `daddr/dwrite/dwdata/dsel`；`ld.b` 读回后做符号扩展到 32 位。
5. `wb_stage` 的 `debug_wb_rf_wen` 目前等于 `wb_wreg`，**写 r0 也会报写回**，Golden Trace 要求排除 r0，需加 `& (wa != 0)`。

**给 C（SoC）**
1. `iaddr` 与 `inst` **同拍**，指令存储器要在本拍返回数据；同步 BRAM 需加一级取指寄存器。
2. CPU 顶层的 `daddr/dread/dwrite/dwdata/dsel/drdata` 由你添加并接 MEM 级。
3. 地址映射按对齐文档第六节；`daddr` 为虚拟地址，物理转换在 SoC 侧完成。

**给 D（验证）**
1. `sim_1/new/` 已有 4 个 A 侧测试，可直接加进 Vivado 仿真集。
2. Golden Trace 字段顺序：PC、目的寄存器号、写回值；只记 `valid & wreg & rd != 0`。
3. 分支用例至少要覆盖成立与不成立两条路径，并检查冲刷后没有多写回。

## 八、已验证结果

仿真器：Icarus Verilog 12（`iverilog -g2012`），命令见 `sim_1/new/` 中各 TB。

| 测试 | 覆盖 | 结果 |
|---|---|---|
| `tb_if_stage` | 复位、顺序 +4、暂停保持、分支重定向、复位优先级 | ALL PASS |
| `tb_id_stage` | 17 条指令逐条比对 aluop/alutype/写使能/访存/寄存器号/立即数/分支目标 + 未知指令 | ALL PASS |
| `tb_ctrl` | beq/bne 成立与不成立、气泡中的分支、load-use 四种组合、分支优先级 | ALL PASS |
| `tb_cpu_front` | 整核三条 `andi` 连续写回，校 PC 与写回值 | ALL PASS |

`tb_cpu_front` 的写回记录：

```text
WB  pc=0x80000000  r5 <- 0x00000001
WB  pc=0x80000004  r6 <- 0x00000101
WB  pc=0x80000008  r7 <- 0x00000101
```

分支路径在整核里暂时跑不起来：EXE 还没实现 `SUBU`，`exe_wd_o` 恒 0，所以 `ctrl` 收到的差值不可信。等 B 补完 ALU 就能直接验证。
