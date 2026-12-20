#ifndef __TEMU_CPP_ABI_H__
#define __TEMU_CPP_ABI_H__

#include <stddef.h>
#include <stdint.h>
#include <stdio.h>

typedef union {
	uint32_t _32;
	uint16_t _16;
	uint8_t _8;
} TEMU_GPR;

typedef struct {
	TEMU_GPR gpr[32];
	uint32_t pc;
} TEMU_CPU_state;

typedef struct {
	uint32_t type;
	union {
		uint32_t reg;
		uint32_t imm;
		int32_t simm;
		int32_t instr_index;
	};
	uint32_t val;
} TEMU_Operand;

typedef struct {
	uint32_t opcode1;
	uint32_t opcode2;
	uint32_t opcode3;
	TEMU_Operand src1;
	TEMU_Operand src2;
	TEMU_Operand dest;
} TEMU_Operands;

enum { TEMU_STOP, TEMU_RUNNING, TEMU_END };

#ifdef __cplusplus
extern "C" {
#endif

extern TEMU_CPU_state cpu;
extern TEMU_Operands ops_decoded;
extern uint32_t instr;
extern uint8_t *hw_mem;
extern const char *regfile[];
extern FILE *log_fp;
extern int temu_state;
extern char assembly[80];
extern char asm_buf[128];

uint32_t mem_read(uint32_t addr, size_t len);
void mem_write(uint32_t addr, size_t len, uint32_t data);
void init_regex(void);
void init_wp_pool(void);
void init_ddr3(void);
void inv(uint32_t pc);
void temu_trap(uint32_t pc);
void reg_write(uint32_t index, uint32_t value);
void instr_addi_w(uint32_t pc);
void instr_add_w(uint32_t pc);
void instr_pcaddu12i(uint32_t pc);
void instr_andi(uint32_t pc);
void instr_xor(uint32_t pc);
void instr_slti(uint32_t pc);
void instr_sll_w(uint32_t pc);
void instr_beq(uint32_t pc);
void instr_bne(uint32_t pc);
void instr_bgeu(uint32_t pc);
int golden_trace_open(const char *path);
int golden_trace_close(void);
void golden_trace_begin_instruction(uint32_t pc);
void golden_trace_record_reg_write(uint32_t index, uint32_t value);
int golden_trace_commit_instruction(void);
void exec(uint32_t pc);
void cpu_exec(uint32_t count);
void init_monitor(int argc, char *argv[]);
void restart(void);

#ifdef __cplusplus
}
#endif

#endif
