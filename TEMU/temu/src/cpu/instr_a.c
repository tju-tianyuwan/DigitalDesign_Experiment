/* 实验三 A 组指令实现（addi.w、add.w、pcaddu12i）
 * 文件位置：TEMU/temu/src/cpu/instr_a.c
 * 负责指令：addi.w、add.w、pcaddu12i
 *
 * 说明：
 * 1) Makefile 用 wildcard 收集 temu/src/cpu 下的 .c，新增本文件不需要改 Makefile。
 * 2) 写寄存器统一走 D 提供的 reg_write()，由它忽略 r0 并记录 Golden Trace。
 * 3) lu12i.w 框架 i20-type.c 已实现，不要在本文件重复定义，否则链接报 multiple definition。
 */
#include "helper.h"
#include "reg-write.h"
#include "reg.h"

extern uint32_t instr;
extern char assembly[80];

/* 2RI12 型译码：opcode[31:22] si12[21:10] rj[9:5] rd[4:0]，si12 有符号 */
static void decode_si12(uint32_t instr) {
	uint32_t si12 = (instr >> 10) & 0x00000FFF;

	op_src1->type = OP_TYPE_REG;
	op_src1->reg  = (instr >> 5) & 0x0000001F;
	op_src1->val  = reg_w(op_src1->reg);

	op_src2->type = OP_TYPE_IMM;
	op_src2->imm  = si12;
	op_src2->simm = ((int32_t)(si12 << 20)) >> 20;	/* 12 位符号扩展 */
	op_src2->val  = (uint32_t)op_src2->simm;

	op_dest->type = OP_TYPE_REG;
	op_dest->reg  = instr & 0x0000001F;
}

/* addi.w rd, rj, si12        rd = rj + sext(si12) */
make_helper(addi_w) {
	decode_si12(instr);
	reg_write(op_dest->reg, op_src1->val + op_src2->val);
	sprintf(assembly, "addi.w\t%s,\t%s,\t%d",
			REG_NAME(op_dest->reg), REG_NAME(op_src1->reg), op_src2->simm);
}

/* 3R 型译码：opcode[31:15] rk[14:10] rj[9:5] rd[4:0] */
static void decode_3r(uint32_t instr) {
	op_src1->type = OP_TYPE_REG;
	op_src1->reg  = (instr >> 5) & 0x0000001F;
	op_src1->val  = reg_w(op_src1->reg);

	op_src2->type = OP_TYPE_REG;
	op_src2->reg  = (instr >> 10) & 0x0000001F;
	op_src2->val  = reg_w(op_src2->reg);

	op_dest->type = OP_TYPE_REG;
	op_dest->reg  = instr & 0x0000001F;
}

/* add.w rd, rj, rk           rd = rj + rk（32 位自然溢出，不做饱和） */
make_helper(add_w) {
	decode_3r(instr);
	reg_write(op_dest->reg, op_src1->val + op_src2->val);
	sprintf(assembly, "add.w\t%s,\t%s,\t%s",
			REG_NAME(op_dest->reg), REG_NAME(op_src1->reg), REG_NAME(op_src2->reg));
}

/* 1RI20 型译码：opcode[31:25] si20[24:5] rd[4:0]，si20 有符号 */
static void decode_i20(uint32_t instr) {
	uint32_t si20 = (instr >> 5) & 0x000FFFFF;

	op_src2->type = OP_TYPE_IMM;
	op_src2->imm  = si20;
	op_src2->simm = ((int32_t)(si20 << 12)) >> 12;	/* 20 位符号扩展 */
	op_src2->val  = si20 << 12;						/* si20 左移 12 位 */

	op_dest->type = OP_TYPE_REG;
	op_dest->reg  = instr & 0x0000001F;
}

/* pcaddu12i rd, si20       rd = PC + (si20 << 12)
 * PC 用 CPU 的虚拟地址 cpu.pc：cpu_exec 是执行后统一 pc += 4，
 * 所以此刻 cpu.pc 正好是当前这条指令的地址。 */
make_helper(pcaddu12i) {
	decode_i20(instr);
	reg_write(op_dest->reg, cpu.pc + op_src2->val);
	sprintf(assembly, "pcaddu12i\t%s,\t0x%05x",
			REG_NAME(op_dest->reg), (instr >> 5) & 0x000FFFFF);
}

/* C-linkage bridges used by the C++ instruction dispatcher. */
void instr_addi_w(uint32_t pc) { addi_w(pc); }
void instr_add_w(uint32_t pc) { add_w(pc); }
void instr_pcaddu12i(uint32_t pc) { pcaddu12i(pc); }
