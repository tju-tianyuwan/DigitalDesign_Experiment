/* Test-only implementations of the pending group interfaces. */
#include "helper.h"
#include "monitor.h"
#include "expr.h"
#include "watchpoint.h"

make_helper(slti);
make_helper(sll_w);
make_helper(beq);
make_helper(bne);
make_helper(bgeu);
void ui_mainloop(void);
void cpu_exec(uint32_t n);

FILE *log_fp;
uint32_t instr;
static uint32_t code[64];
static size_t words;

void reg_write(uint32_t index, uint32_t value) {
	if (index) reg_w(index) = value;
}

uint32_t expr(char *text, bool *ok) {
	*ok = !strcmp(text, "$t0 + 4");
	return 0x80010004;
}

int wp_add(char *text) { return !strcmp(text, "$t0 == 1") ? 0 : -1; }
bool wp_delete(int id) { return id == 0; }
void wp_print(void) { puts("watchpoint list"); }

uint32_t mem_read(uint32_t addr, size_t len) {
	if (len == 1 && addr < sizeof(code)) return ((uint8_t *)code)[addr];
	assert(len == 4 && (addr == 0x10004 || addr == 0x10008));
	return addr;
}

/* Keep the real cpu_exec loop. Only dispatch and fixture setup are local. */
make_helper(exec) {
	if (!words) return; /* UI test counts instructions via the resulting PC. */
	assert(pc % 4 == 0 && pc / 4 < words);
	instr = code[pc / 4];
	if (instr == 0x80000000) temu_state = END;
	else if ((instr >> 26) == 0x16) beq(pc);
	else if ((instr >> 26) == 0x17) bne(pc);
	else if ((instr >> 26) == 0x1b) bgeu(pc);
	else if ((instr >> 22) == 8) slti(pc);
	else if ((instr >> 15) == 0x2e) sll_w(pc);
	else if ((instr >> 25) == 0xa)
		reg_w(instr & 31) = (instr >> 5) << 12;
	else if ((instr >> 22) == 0xe)
		reg_w(instr & 31) = reg_w((instr >> 5) & 31) | ((instr >> 10) & 4095);
	else assert(0 && "unexpected instruction or branch path");
}

int main(int argc, char **argv) {
	log_fp = tmpfile();
	assert(log_fp);
	cpu.pc = 0x80000000;
	if (argc == 1) {
		ui_mainloop();
		return 0;
	}
	FILE *in = fopen(argv[1], "rb");
	assert(in);
	words = fread(code, sizeof(*code), 64, in);
	fclose(in);
	assert(words && words < 64);
	cpu_exec(64);
	assert(temu_state == END && cpu.zero == 0);
	printf("result %08x %08x %08x %08x\n", cpu.a0, cpu.a1, cpu.a2, cpu.a3);
	return 0;
}
