#include "reg-write.h"
#include "golden-trace.h"
#include "reg.h"

extern "C" void reg_write(uint32_t index, uint32_t value) {
	if(index >= 32) {
		assert(index < 32);
		return;
	}

	// r0 is architecturally constant and does not count as an effective write.
	if(index == 0) { return; }

	cpu.gpr[index]._32 = value;
	golden_trace_record_reg_write(index, value);
}
