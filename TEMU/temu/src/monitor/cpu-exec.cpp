#include "cpp-abi.h"
#include "debug.h"

#include <stdio.h>
#include <string.h>

extern "C" {
	int temu_state = TEMU_STOP;
	char assembly[80] = {};
	char asm_buf[128] = {};
	uint8_t wp_check(void) __attribute__((weak));
}

namespace {
	const uint32_t kPhysicalAddressMask = 0x7fffffffu;
	const uint32_t kMaxInstructionsToPrint = 10;
}

extern "C" void print_bin_instr(uint32_t pc) {
	snprintf(asm_buf, sizeof(asm_buf), "%08x: %02x %02x %02x %02x        ",
			pc, mem_read(pc + 3, 1), mem_read(pc + 2, 1),
			mem_read(pc + 1, 1), mem_read(pc, 1));
}

extern "C" void cpu_exec(uint32_t count) {
	if(temu_state == TEMU_END) {
		printf("Program execution has ended. To restart the program, exit TEMU and run again.\n");
		return;
	}

	temu_state = TEMU_RUNNING;
	uint32_t total = count;

	for(uint32_t executed = 0; executed < total; ++executed) {
		uint32_t virtual_pc = cpu.pc;
		uint32_t physical_pc = virtual_pc & kPhysicalAddressMask;

		assembly[0] = '\0';
		golden_trace_begin_instruction(virtual_pc);
		exec(physical_pc);
		cpu.pc += 4;

		if(temu_state != TEMU_END && !golden_trace_commit_instruction()) {
			fprintf(stderr, "Failed to write Golden Trace.\n");
			temu_state = TEMU_STOP;
			return;
		}

		print_bin_instr(physical_pc);
		int used = static_cast<int>(strlen(asm_buf));
		if(used < static_cast<int>(sizeof(asm_buf))) {
			snprintf(asm_buf + used, sizeof(asm_buf) - used, "%s", assembly);
		}
		Log_write("%s\n", asm_buf);
		if(total < kMaxInstructionsToPrint) { printf("%s\n", asm_buf); }

		if(temu_state == TEMU_RUNNING && wp_check != NULL && wp_check()) {
			temu_state = TEMU_STOP;
			return;
		}

		if(temu_state != TEMU_RUNNING) { return; }
	}

	if(temu_state == TEMU_RUNNING) { temu_state = TEMU_STOP; }
}
