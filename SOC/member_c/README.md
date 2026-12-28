# 实验四 · C 的 SoC 集成与验证

组内合并前请先看 [第 15 组联调清单](INTEGRATION.md)，其中列出了 A、B、D 的接入事项和首轮波形检查点。

## 连接与时序

板级路径为 `top → Loongarch32_Lite_FullSyS → soc_system → CPU / soc_bus`。Mcpu 仿真顶层复用 soc_system，保留 clkdiv 和 D 使用的 cpu_clk、cpu_rst_n、debug_wb_* 层次名，RX 固定空闲。两份 FullSyS 同名，每次只编译一份。板级串口交互使用 SOC 版本。

- 时钟为 50 MHz。locked 拉低时异步复位，恢复后经两级触发器同步释放。CPU 负责将 PC 复位到 `0x80000000`。复位清除 LED 和接收有效位，不重载 RAM。
- A 每周期给出与当前 PC 对应的 iaddr。ROM 组合读，inst 保持 COE 文件字节顺序，沿用 id_stage 的一次重排。第 15 组入口应看到 inst 为 `00200058`，译码为 `58002000`。原始 if_stage 在复位释放后给出 pc_next，接入时 A 需核对首条指令与 PC 对齐。
- B 在 MEM 同周期提供 daddr、dread、dwrite、dwdata、dsel。读写互斥，读组合返回，写在上升沿生效，气泡时两种请求均无效。字访问按四字节对齐，dsel 为 1111。字节访问用 `0001 << daddr[1:0]`。st.b 的源为 dwdata 低八位，ld.b 在总线端选字节并符号扩展，B 直接使用 drdata。空闲和未映射读返回零。
- 指令 ROM 双读口共用同一镜像。MEM 读 .text 时优先占主口，IF 使用第二读口。两路同周期各有返回值，无需额外暂停端口。数据 RAM 按四个独立字节存储，组合读以满足 MEM 当拍返回。
- CPU 顶层需提供上述六个访存端口以及原有调试端口。未修改共享的 Loongarch32_Lite.sv、defines.v、工程文件、流水线或统一 testbench。

## 地址表

| 虚拟地址 | 功能 |
| --- | --- |
| 0x80000000–0x8000FFFF | 64 KiB ROM，IF 取指与 MEM 读取，写入无效 |
| 0x80010000–0x8001FFFF | 64 KiB RAM，支持字及字节读写 |
| 0x80400000–0x8040FFFF | 同一 RAM 的别名。课程 benchtest.asm 在 PC 0x80000028、0x800000AC 生成此基址 |
| 0xBFD003F8 | UART 数据，读取消费一个接收字节，空读为零。发送就绪时写低八位启动发送，忙时忽略写 |
| 0xBFD003FC | UART 只读状态，bit0 可发送，bit1 有未读数据。读状态不会清除接收标志 |
| 0xBFD00400–0xBFD00403 | LED 32 位可读写，bit n 对应 led[n]，支持单字节更新，数码管同步显示 |

串口使用原有 9600 波特率收发器，8 位数据、无校验、1 位停止位。单字节缓冲区保留最早未读数据，缓冲满时丢弃后来的字节。同时读出和接收则保留新字节。D 的自编程序可轮询状态，收一个字节后用 st.b 写 LED 低八位，再用串口返回确认。

## 复现 C 的独立检查

在仓库根目录用 PowerShell 运行。示例使用本机 Vivado 2018.3 和课程第 15 组镜像。其他目录可直接替换输入路径。

```powershell
$v = 'D:/vivado/vi/Vivado/2018.3/bin'
$i = (Get-Item '../实验4/综合*/Level2/inst_rom.coe').FullName
$a = (Get-Item '../实验4/综合*/data*/data_ram_15.coe').FullName
python -B SOC/member_c/vivado.py check $i $a --bin $v
```

命令打印独立运行目录，保留 xsim.txt、test_c.wdb、vivado.txt 和 util.rpt。可用 `--out` 指定新的英文路径。images.py 按课程 convert.c 写入顺序生成 inst.mem 和四个数据字节文件，空余空间补零。仅在 check 中编译 tb_soc_bus.sv，其中的 CPU 同名驱动不能加入真实 CPU 工程。

本次检查结果如下。

- XSim 在 1120901 ns 输出 `PASS: member C SoC`。验证入口取指、并发读字符串、ROM 写保护、第 15 组掩码 0x814、RAM 别名及边界、字节符号扩展、未映射地址、UART 物理引脚回环和 LED 复位。
- xc7z020clg400-1 的 soc_bus 独立综合通过，11425 个 LUT（其中存储用 8192 个），132 个寄存器。0 错误、0 严重警告。普通警告涉及按字取指忽略低两位和布局规划。未做全系统时序收敛或上板验证。
- 另用临时行为级指令模型驱动第 15 组镜像，串口收到 `Fib Finish.`，发送 `T` 后收到 `All PASS!`。大小写与镜像一致。该试验独立于 check，不能代替真实流水线验收。

## A、B 合并后联调

把 check 换成 board 或 mcpu，可生成独立 Vivado 工程快照。board 使用 SOC/top.v 与真实 CPU，mcpu 使用 CPU/Mcpu 中的仿真包装和时钟模块。脚本输出新工程路径，源文件或镜像变化后重新生成。原始共享 XPR 不会自动包含新增文件。若手动集成，请加入 soc_bus.sv、soc_system.sv、BaudTickGen.sv、async_receiver.sv、async_transmitter.sv 和五个 .mem 文件，保留对应系统顶层。

先检查复位释放后首个 PC 与指令字，再由 D 做 CPU 写回 Trace 对照。板级使用第 15 组镜像检查串口流程和 UART + LED 自编程序。重点复核 PC 0x8000003C 的 RAM 写、0x80000040 的读回，以及 0x80400404 的掩码读取。
