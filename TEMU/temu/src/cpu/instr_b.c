/* 实验三 B 组指令实现（andi、xor）
 * 文件位置：TEMU/temu/src/cpu/instr_b.c
 * 负责指令：andi、xor
 *
 * 说明：
 * 1) or（3r-type.c）、ori（i12-type.c）框架已实现，这里不重复定义，避免链接报
 *    multiple definition。
 * 2) Makefile 用 wildcard 收集 temu/src/cpu 下的 .c，新增本文件不需要改 Makefile。
 * 3) 写寄存器统一走 reg_write()（由 D 提供，负责忽略 r0 并记录 Golden Trace）。
 *    若 D 的接口还没合进来，就不要定义 HAVE_REG_WRITE，本文件会用下面的兜底实现。
 */
#include "helper.h"
#include "reg.h"

extern uint32_t instr;
extern char assembly[80];

#ifndef HAVE_REG_WRITE
static inline void reg_write(uint32_t index, uint32_t value) {
	if (index != 0) {
		reg_w(index) = value;
	}
}
#endif

/* I12 型（无符号立即数）：opcode[31:22] ui12[21:10] rj[9:5] rd[4:0] */
static void decode_ui12_b(uint32_t insn) {
	op_src1->type = OP_TYPE_REG;
	op_src1->reg  = (insn >> 5) & 0x0000001F;
	op_src1->val  = reg_w(op_src1->reg);

	op_src2->type = OP_TYPE_IMM;
	op_src2->imm  = (insn >> 10) & 0x00000FFF;
	op_src2->val  = op_src2->imm;				/* 12 位无符号立即数，零扩展 */

	op_dest->type = OP_TYPE_REG;
	op_dest->reg  = insn & 0x0000001F;
}

/* andi rd, rj, ui12       rd = rj & zero_ext(ui12)，高 20 位保留 */
make_helper(andi) {
	decode_ui12_b(instr);
	reg_write(op_dest->reg, op_src1->val & op_src2->val);
	sprintf(assembly, "andi\t%s,\t%s,\t0x%03x",
			REG_NAME(op_dest->reg), REG_NAME(op_src1->reg), op_src2->imm);
}

/* 3R 型：opcode[31:15] rk[14:10] rj[9:5] rd[4:0] */
static void decode_3r_b(uint32_t insn) {
	op_src1->type = OP_TYPE_REG;
	op_src1->reg  = (insn >> 5) & 0x0000001F;
	op_src1->val  = reg_w(op_src1->reg);

	op_src2->type = OP_TYPE_REG;
	op_src2->reg  = (insn >> 10) & 0x0000001F;
	op_src2->val  = reg_w(op_src2->reg);

	op_dest->type = OP_TYPE_REG;
	op_dest->reg  = insn & 0x0000001F;
}

/* xor rd, rj, rk          rd = rj ^ rk */
make_helper(xor) {
	decode_3r_b(instr);
	reg_write(op_dest->reg, op_src1->val ^ op_src2->val);
	sprintf(assembly, "xor\t%s,\t%s,\t%s",
			REG_NAME(op_dest->reg), REG_NAME(op_src1->reg), REG_NAME(op_src2->reg));
}

/* C++ 侧（D 的 exec.cpp）调用入口 */
void instr_andi(uint32_t pc) { andi(pc); }
void instr_xor(uint32_t pc) { xor(pc); }