
#include <stddef.h>
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>

#include "cpp-abi.h"
#include "load-store.h"

static inline void check_load_store_access(uint32_t addr, size_t len,
                                          size_t memory_size) {
    if ((len != 1 && len != 4) || len > memory_size ||
        addr > memory_size - len) {
        fprintf(stderr, "Invalid memory access: address 0x%08x, size %zu\n",
                (unsigned int)addr, len);
        abort();
    }
    if (len == 4 && (addr & 3u) != 0) {
        fprintf(stderr, "Unaligned word access: address 0x%08x\n",
                (unsigned int)addr);
        abort();
    }
}

namespace {
	uint32_t effective_address(uint32_t insn) {
		uint32_t base = (insn >> 5) & 0x1fu;
		int32_t offset = static_cast<int32_t>((insn >> 10) & 0xfffu);
		if((offset & 0x800) != 0) { offset -= 0x1000; }
		return (cpu.gpr[base]._32 + static_cast<uint32_t>(offset)) & 0x7fffffffu;
	}

	uint32_t data_register(uint32_t insn) {
		return insn & 0x1fu;
	}

	void format_memory_asm(const char *name, uint32_t insn) {
		uint32_t rd = data_register(insn);
		uint32_t rj = (insn >> 5) & 0x1fu;
		int32_t offset = static_cast<int32_t>((insn >> 10) & 0xfffu);
		if((offset & 0x800) != 0) { offset -= 0x1000; }
		snprintf(assembly, sizeof(assembly), "%s\t%s,\t%s,\t%d",
				name, regfile[rd], regfile[rj], offset);
	}

	void store(uint32_t insn, size_t width, const char *name) {
		uint32_t address = effective_address(insn);
		check_load_store_access(address, width, 128u * 1024u * 1024u);
		mem_write(address, width, cpu.gpr[data_register(insn)]._32);
		format_memory_asm(name, insn);
	}

	void load(uint32_t insn, size_t width, const char *name, bool sign_extend) {
		uint32_t address = effective_address(insn);
		check_load_store_access(address, width, 128u * 1024u * 1024u);
		uint32_t value = mem_read(address, width);
		if(sign_extend && width == 1 && (value & 0x80u)) { value |= 0xffffff00u; }
		reg_write(data_register(insn), value);
		format_memory_asm(name, insn);
	}
}

extern "C" void ld_b(uint32_t) { load(instr, 1, "ld.b", true); }
extern "C" void ld_w(uint32_t) { load(instr, 4, "ld.w", false); }
extern "C" void st_b(uint32_t) { store(instr, 1, "st.b"); }
extern "C" void st_w(uint32_t) { store(instr, 4, "st.w"); }
