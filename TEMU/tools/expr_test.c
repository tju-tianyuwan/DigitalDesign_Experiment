/* 表达式模块单元测试（不需要等 B/C/D 完成就能跑）
 *
 * 放在 TEMU 根目录下任意位置，例如 TEMU/tools/expr_test.c
 * 编译（在 TEMU 目录下）：
 *   gcc -I temu/include -I temu/include/cpu -I temu/include/memory \
 *       -I temu/include/monitor temu/src/monitor/expr.c tools/expr_test.c -o expr_test
 *   ./expr_test
 *
 * 注意：不要和 reg.c、memory.c 一起链接，否则和这里的 cpu、log_fp 重复定义。
 */
#include <stdio.h>
#include <stdlib.h>

#include "expr.h"
#include "reg.h"
#include "debug.h"

/* 这里自己提供 expr.c 依赖的全局量，方便脱机测试 */
CPU_state cpu;
FILE *log_fp = NULL;

void init_regex();

static int failed = 0;

static void check(const char *text, uint32_t want, bool want_ok) {
	bool ok = false;
	uint32_t got = expr((char *)text, &ok);

	if (ok != want_ok || (want_ok && got != want)) {
		printf("FAIL  %-24s got 0x%08x ok=%d, want 0x%08x ok=%d\n",
				text, got, ok, want, want_ok);
		failed ++;
	}
	else {
		printf("ok    %-24s = 0x%08x ok=%d\n", text, got, ok);
	}
}

int main(void) {
	log_fp = fopen("expr_test.log", "w");
	if (log_fp == NULL) log_fp = stdout;

	init_regex();

	cpu.gpr[12]._32 = 0x12345678;	/* $t0 */
	cpu.gpr[4]._32  = 0x10;			/* $a0 */
	cpu.pc          = 0x80000000;	/* $pc */

	/* 基本运算与优先级 */
	check("1+2*3", 7, true);
	check("(1+2)*3", 9, true);
	check("2*3+4*5", 26, true);
	check("100/7", 14, true);
	check("10-3-2", 5, true);
	check("  7  ", 7, true);

	/* 进制 */
	check("0x80000000+4", 0x80000004u, true);
	check("0x10", 16, true);

	/* 寄存器 */
	check("$t0", 0x12345678, true);
	check("$t0+$a0", 0x12345688u, true);
	check("$pc", 0x80000000u, true);

	/* 比较与逻辑 */
	check("1==1", 1, true);
	check("1!=1", 0, true);
	check("1&&0", 0, true);
	check("1||0", 1, true);
	check("!0", 1, true);
	check("!5", 0, true);
	check("(1+1)==2&&3>0", 0, false);	/* 不支持 > ，必须报错 */

	/* 单目负号 */
	check("-(2+3)", 0xfffffffbu, true);
	check("3*-2", 0xfffffffa, true);

	/* 错误用例 */
	check("(1+2", 0, false);
	check("1+2)", 0, false);
	check("1/0", 0, false);
	check("", 0, false);
	check("   ", 0, false);
	check("1+*2", 0, false);
	check("$bad", 0, false);

	printf("\n%s: %d failed\n", failed == 0 ? "ALL PASS" : "SOME FAILED", failed);
	return failed == 0 ? 0 : 1;
}