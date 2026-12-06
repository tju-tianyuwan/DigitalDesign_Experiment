#include "golden-trace.h"

#include <stdio.h>

namespace {
	FILE *trace_file = NULL;
	bool instruction_active = false;
	bool has_register_write = false;
	uint32_t instruction_pc = 0;
	uint32_t written_register = 0;
	uint32_t written_value = 0;
}

extern "C" int golden_trace_open(const char *path) {
	if(path == NULL) { return false; }

	if(trace_file != NULL) {
		if(fclose(trace_file) != 0) {
			trace_file = NULL;
			instruction_active = false;
			return false;
		}
		trace_file = NULL;
	}

	trace_file = fopen(path, "w");
	instruction_active = false;
	has_register_write = false;
	return trace_file != NULL;
}

extern "C" int golden_trace_close(void) {
	if(trace_file == NULL) { return true; }

	bool ok = (fflush(trace_file) == 0);
	if(fclose(trace_file) != 0) { ok = false; }
	trace_file = NULL;
	instruction_active = false;
	has_register_write = false;
	return ok;
}

extern "C" void golden_trace_begin_instruction(uint32_t pc) {
	instruction_pc = pc;
	has_register_write = false;
	instruction_active = (trace_file != NULL);
}

extern "C" void golden_trace_record_reg_write(uint32_t index, uint32_t value) {
	if(!instruction_active || index == 0 || index >= 32) { return; }

	// LoongArch integer instructions write at most one general-purpose register.
	has_register_write = true;
	written_register = index;
	written_value = value;
}

extern "C" int golden_trace_commit_instruction(void) {
	if(!instruction_active) { return trace_file == NULL; }

	bool ok = true;
	if(has_register_write) {
		// Format: eight-digit virtual PC, register index, eight-digit value.
		ok = fprintf(trace_file, "%08x r%u %08x\n",
				instruction_pc, written_register, written_value) >= 0;
		if(ok && fflush(trace_file) != 0) { ok = false; }
	}

	instruction_active = false;
	has_register_write = false;
	return ok;
}
