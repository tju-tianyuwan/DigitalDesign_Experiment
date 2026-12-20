#include "cpp-abi.h"
#include "load-store.h"

#include <stdio.h>

extern "C" {
	TEMU_Operands ops_decoded = {};
	uint32_t instr = 0;
}

namespace {
	void format_reg_imm(const char *name, uint32_t rd, uint32_t rj,
			uint32_t immediate) {
		snprintf(assembly, sizeof(assembly), "%s\t%s,\t%s,\t0x%x",
				name, regfile[rd], regfile[rj], immediate);
	}

	void execute_ori() {
		uint32_t rd = instr & 0x1fu;
		uint32_t rj = (instr >> 5) & 0x1fu;
		uint32_t immediate = (instr >> 10) & 0xfffu;
		reg_write(rd, cpu.gpr[rj]._32 | immediate);
		format_reg_imm("ori", rd, rj, immediate);
	}

	void execute_lu12i_w() {
		uint32_t rd = instr & 0x1fu;
		uint32_t immediate = (instr >> 5) & 0xfffffu;
		reg_write(rd, immediate << 12);
		snprintf(assembly, sizeof(assembly), "lu12i.w\t%s,\t0x%x",
				regfile[rd], immediate);
	}

	void execute_or() {
		uint32_t rd = instr & 0x1fu;
		uint32_t rj = (instr >> 5) & 0x1fu;
		uint32_t rk = (instr >> 10) & 0x1fu;
		reg_write(rd, cpu.gpr[rj]._32 | cpu.gpr[rk]._32);
		snprintf(assembly, sizeof(assembly), "or\t%s,\t%s,\t%s",
				regfile[rd], regfile[rj], regfile[rk]);
	}

	void execute_invalid(uint32_t pc) {
		inv(pc);
	}
}

extern "C" void exec(uint32_t pc) {
	instr = mem_read(pc, 4);
	uint32_t primary = instr >> 26;

	if(primary == 0x05u) {
		execute_lu12i_w();
		return;
	}
	if(primary == 0x07u) {
		instr_pcaddu12i(pc);
		return;
	}
	if(primary == 0x16u) {
		instr_beq(pc);
		return;
	}
	if(primary == 0x17u) {
		instr_bne(pc);
		return;
	}
	if(primary == 0x1bu) {
		instr_bgeu(pc);
		return;
	}

	if(primary == 0x20u && instr == 0x80000000u) {
		temu_trap(pc);
		return;
	}

	uint32_t op10 = instr >> 22;
	switch(op10) {
		case 0x008: instr_slti(pc); return;
		case 0x00a: instr_addi_w(pc); return;
		case 0x00d: instr_andi(pc); return;
		case 0x00e: execute_ori(); return;
		case 0x0a0: ld_b(pc); return;
		case 0x0a2: ld_w(pc); return;
		case 0x0a4: st_b(pc); return;
		case 0x0a6: st_w(pc); return;
		default: break;
	}

	if(primary == 0x00u) {
		uint32_t opcode17 = (instr >> 15) & 0x1ffffu;
		switch(opcode17) {
			case 0x00020: instr_add_w(pc); return;
			case 0x0002a: execute_or(); return;
			case 0x0002e: instr_sll_w(pc); return;
			case 0x0002b: instr_xor(pc); return;
			default: break;
		}
	}

	execute_invalid(pc);
}
