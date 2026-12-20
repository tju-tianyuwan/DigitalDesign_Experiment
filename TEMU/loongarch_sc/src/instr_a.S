#include "trap.h"

/* 文件位置：TEMU/loongarch_sc/src/instr_a.S
 * 用法：把 loongarch_sc/src/Makefile.testcase 里的 USER_PROGRAM 改成 instr_a，
 *       进入 loongarch_sc 执行 make，再回上一级 make run。
 * 跑完后用 si 单步 + info r 对照下面的期望值。
 */

	.org 0x0
	.text
	.global _start
_start:

	/* ---- 1) lu12i.w：rd = si20 << 12 ----
	 * 注意 si20 是有符号的，写 0x80000 汇编器会报 Immediate overflow，
	 * 必须写成负数（-0x80000 的 20 位补码就是 0x80000）。 */
	lu12i.w		$t0, -0x80000		# t0 = 0x80000000
	lu12i.w		$t1, 0x12345		# t1 = 0x12345000
	lu12i.w		$t2, -1				# t2 = 0xfffff000  (si20 = 0xfffff)

	/* ---- 2) addi.w：rd = rj + sext(si12) ---- */
	addi.w		$t3, $zero, 100		# t3 = 0x00000064
	addi.w		$t4, $zero, -100	# t4 = 0xffffff9c
	addi.w		$t5, $t0, 0x7ff		# t5 = 0x800007ff  (si12 正上界)
	addi.w		$t6, $t0, -1		# t6 = 0x7fffffff  (最高位借位)
	addi.w		$t7, $zero, -2048	# t7 = 0xfffff800  (si12 负下界)

	/* ---- 3) add.w：rd = rj + rk ---- */
	add.w		$t8, $t3, $t4		# t8 = 0x00000000
	add.w		$s0, $t3, $t3		# s0 = 0x000000c8
	add.w		$s1, $t0, $t0		# s1 = 0x00000000  (溢出截断)

	/* ---- 4) pcaddu12i：rd = PC + (si20 << 12) ---- */
	pcaddu12i	$s2, 0				# s2 = 本条指令的虚拟地址，形如 0x80000028
	pcaddu12i	$s3, 1				# s3 = s2 + 0x1000

	/* ---- 5) 写 r0 必须被忽略 ---- */
	addi.w		$zero, $zero, 0x55	# $zero 仍然必须是 0

	HIT_GOOD_TRAP