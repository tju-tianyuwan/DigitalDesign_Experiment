#include "trap.h"

/* 文件位置：TEMU/loongarch_sc/src/instr_b.S
 * B 组指令测试用例：or、ori、andi、xor（覆盖上界/零立即数、写 $zero 等场景）
 * 用法：把 loongarch_sc/src/Makefile.testcase 里的 USER_PROGRAM 改成 instr_b，
 *       进入 loongarch_sc 执行 make，再回上一级 make run。
 *       用 si N 单步 + info r 对照下面注释里的期望值。
 *
 * 寄存器编号：#define name 对应 regdef.h（t0..t8 = r12..r20，s0..s8 = r23..r31）
 */

	.org 0x0
	.text
	.global _start
_start:

	/* ---- 0) 准备操作数 ---- */
	lu12i.w		$t0, 0x12345		# t0 = 0x12345000
	ori		$t1, $t0, 0xfff		# t1 = 0x12345fff

	/* ---- 1) ori：rd = rj | zero_ext(ui12) ---- */
	ori		$t2, $zero, 0xfff	# t2 = 0x00000fff（ui12 上界）
	ori		$t3, $zero, 0x000	# t3 = 0x00000000（ui12 下界）
	ori		$t4, $t0, 0x000		# t4 = 0x12345000（立即数为 0，原样保留）
	ori		$t5, $t1, 0x000		# t5 = 0x12345fff
	ori		$t6, $t0, 0xabc		# t6 = 0x12345abc

	/* ---- 2) andi：rd = rj & zero_ext(ui12) ---- */
	andi		$t7, $t1, 0xfff		# t7 = 0x00000fff（ui12 上界，只留低 12 位）
	andi		$t8, $t1, 0x000		# t8 = 0x00000000（ui12 下界，全清 0）
	andi		$s0, $t1, 0xabc		# s0 = 0x00000abc（0xfff & 0xabc = 0xabc）
	andi		$s1, $t1, 0x555		# s1 = 0x00000555（0xfff & 0x555 = 0x555）
	andi		$s2, $t1, 0x800		# s2 = 0x00000800（最高位不扩展符号）
	andi		$s3, $t0, 0xfff		# s3 = 0x00000000（低 12 位本来是 0）
	andi		$s4, $zero, 0xfff	# s4 = 0x00000000（r0 读出来恒为 0）

	/* ---- 3) or：rd = rj | rk ---- */
	or		$s5, $t0, $t2		# s5 = 0x12345fff（0x12345000 | 0x00000fff）
	or		$s6, $t0, $t0		# s6 = 0x12345000（自己或自己）
	or		$s7, $zero, $zero	# s7 = 0x00000000
	or		$s8, $t1, $t0		# s8 = 0x12345fff

	/* ---- 4) xor：rd = rj ^ rk ---- */
	xor		$ra, $t1, $t1		# ra = 0x00000000（相同数异或为 0）
	xor		$t0, $t1, $t0		# t0 = 0x00000fff（0x12345fff ^ 0x12345000）
	xor		$t1, $zero, $t1		# t1 = 0x12345fff（与 0 异或保持原值）
	xor		$t2, $t1, $s0		# t2 = 0x12345543（0x12345fff ^ 0x00000abc = 0x12345543）

	/* ---- 5) 写 $zero 必须被忽略：执行完 $zero 仍为 0 ---- */
	or		$zero, $t1, $t1
	andi		$zero, $t1, 0xfff
	xor		$zero, $t1, $zero

	HIT_GOOD_TRAP