#include "helper.h"

extern uint32_t instr;
extern char assembly[80];

/* D supplies the writeback/trace hook when registering these helpers. */
extern void reg_write(uint32_t index, uint32_t value);
#pragma weak reg_write

make_helper(slti) {
	uint32_t rd = instr & 31;
	uint32_t rj = (instr >> 5) & 31;
	int32_t imm = (int32_t)((instr >> 10) & 0xfff);
	if (imm & 0x800) imm -= 0x1000;

	Assert(reg_write != NULL, "slti requires reg_write");
	reg_write(rd, (int32_t)reg_w(rj) < imm);
	print_asm("slti\t%s, %s, %d", REG_NAME(rd), REG_NAME(rj), imm);
}

make_helper(sll_w) {
	uint32_t rd = instr & 31;
	uint32_t rj = (instr >> 5) & 31;
	uint32_t rk = (instr >> 10) & 31;

	Assert(reg_write != NULL, "sll.w requires reg_write");
	reg_write(rd, reg_w(rj) << (reg_w(rk) & 31));
	print_asm("sll.w\t%s, %s, %s", REG_NAME(rd), REG_NAME(rj), REG_NAME(rk));
}

static void branch(const char *name, uint32_t rj, uint32_t rd, bool taken) {
	int32_t offset = (int32_t)((instr >> 10) & 0xffff);
	if (offset & 0x8000) offset -= 0x10000;

	/* cpu.pc is virtual. cpu_exec adds four after the helper returns. */
	uint32_t target = cpu.pc + (uint32_t)(offset * 4);
	if (taken) cpu.pc = target - 4;
	print_asm("%s\t%s, %s, 0x%08x", name, REG_NAME(rj), REG_NAME(rd), target);
}

make_helper(beq) {
	uint32_t rj = (instr >> 5) & 31, rd = instr & 31;
	branch("beq", rj, rd, reg_w(rj) == reg_w(rd));
}

make_helper(bne) {
	uint32_t rj = (instr >> 5) & 31, rd = instr & 31;
	branch("bne", rj, rd, reg_w(rj) != reg_w(rd));
}

make_helper(bgeu) {
	uint32_t rj = (instr >> 5) & 31, rd = instr & 31;
	branch("bgeu", rj, rd, reg_w(rj) >= reg_w(rd));
}

/* C-linkage bridges used by the C++ instruction dispatcher. */
void instr_slti(uint32_t pc) { slti(pc); }
void instr_sll_w(uint32_t pc) { sll_w(pc); }
void instr_beq(uint32_t pc) { beq(pc); }
void instr_bne(uint32_t pc) { bne(pc); }
void instr_bgeu(uint32_t pc) { bgeu(pc); }
